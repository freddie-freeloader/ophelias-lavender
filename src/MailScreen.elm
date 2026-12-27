module MailScreen exposing (search, ask, found, connect, open, opened, toggle, toggleAll, unfolded, showAll, follow, withSession, why)

{-| What happens with the mails beside a thought. The screen is `MailRoom`.

@docs search, ask, found, connect, open, opened, toggle, toggleAll, unfolded, showAll, follow, withSession, why

-}

import Connecting
import Http
import Jmap.Client exposing (Session)
import Jmap.Mail as Mail exposing (Letter, Mail)
import Links exposing (MailLink)
import MailRoom exposing (Found(..), State)
import Model exposing (Model, Msg(..))
import Outline exposing (Item)
import Process
import Selection
import Task exposing (Task)


setMail : (State -> State) -> Model -> Model
setMail change model =
    { model | mail = change model.mail }


{-| Typed in the search, or closed it. The server is asked once the typing rests.
-}
search : Maybe String -> Model -> ( Model, Cmd Msg )
search query model =
    case query of
        Nothing ->
            ( setMail (\mail -> { mail | query = Nothing, found = Quiet }) model, Cmd.none )

        Just words ->
            let
                rest =
                    if model.mail.query == Nothing then
                        0

                    else
                        300
            in
            ( setMail (\mail -> { mail | query = query, found = Looking }) { model | noteQuery = Nothing, picking = False }
            , Process.sleep rest |> Task.perform (\_ -> MailAsk words)
            )


{-| Ask, unless something else has been typed since.
-}
ask : String -> Model -> ( Model, Cmd Msg )
ask words model =
    if model.mail.query == Just words then
        ( model, withSession model (Mail.search words) |> Task.attempt (MailFound words) )

    else
        ( model, Cmd.none )


{-| With the session there is, or a new one. A failed `connect` is told apart from
a server that has mail but did not answer this time.
-}
withSession : Model -> (Session -> Task Http.Error a) -> Task (Maybe Http.Error) ( Session, a )
withSession model use =
    (case model.mail.session of
        Just session ->
            Task.succeed session

        Nothing ->
            Mail.connect { base = model.jmapUrl, authorization = model.jmapAuth }
                |> Task.mapError (\_ -> Nothing)
    )
        |> Task.andThen (\session -> use session |> Task.mapError Just |> Task.map (Tuple.pair session))


found : String -> Result (Maybe Http.Error) ( Session, List Mail ) -> Model -> Model
found words result model =
    if model.mail.query /= Just words then
        model

    else
        setMail
            (\mail ->
                case result of
                    Ok ( session, mails ) ->
                        { mail | found = These mails, session = Just session }

                    Err Nothing ->
                        { mail | found = NoMail, session = Nothing }

                    Err (Just error) ->
                        { mail | found = NotThisTime (describe error), session = Nothing }
            )
            model


{-| An answer that is no list of mails is a "no" from the server; its details help nobody here.
-}
describe : Http.Error -> String
describe error =
    case error of
        Http.BadBody _ ->
            "the server could not look for that"

        _ ->
            Jmap.Client.describeError error


connect : Int -> Mail -> Model -> Model
connect itemId mail model =
    Connecting.connectMail itemId mail model
        |> setMail (\state -> { state | query = Nothing, found = Quiet })


{-| Open a linked mail, or close it.
-}
open : Maybe { messageId : String, label : String } -> Model -> ( Model, Cmd Msg )
open link model =
    case link of
        Nothing ->
            ( setMail (\mail -> { mail | reading = Nothing }) model, Cmd.none )

        Just { messageId, label } ->
            ( setMail (\mail -> { mail | reading = Just { messageId = messageId, label = label, letter = Nothing }, query = Nothing, found = Quiet })
                { model | noteQuery = Nothing, picking = False }
            , withSession model (Mail.read messageId) |> Task.attempt (MailOpened messageId)
            )


opened : String -> Result (Maybe Http.Error) ( Session, Maybe Letter ) -> Model -> Model
opened messageId result model =
    setMail
        (\mail ->
            case mail.reading of
                Just reading ->
                    if reading.messageId /= messageId then
                        mail

                    else
                        case result of
                            Ok ( session, letter ) ->
                                { mail | reading = Just { reading | letter = Just (Ok letter) }, session = Just session }

                            Err error ->
                                { mail | reading = Just { reading | letter = Just (Err (why error)) }, session = Nothing }

                Nothing ->
                    mail
        )
        model


{-| Why there is no mail, in a few words.
-}
why : Maybe Http.Error -> String
why =
    Maybe.map describe >> Maybe.withDefault "no mail is offered here right now"


{-| Unfold a mail under its thought, or fold it away. Its words are asked for each
time it unfolds, and are kept nowhere.
-}
toggle : String -> MailLink -> Model -> ( Model, Cmd Msg )
toggle orgId link model =
    let
        others =
            List.filter (not << isIt orgId link.messageId) model.mail.unfolded
    in
    if List.length others < List.length model.mail.unfolded then
        ( setMail (\mail -> { mail | unfolded = others }) model, Cmd.none )

    else
        ( setMail (\mail -> { mail | unfolded = { orgId = orgId, messageId = link.messageId, letter = Nothing, all = False } :: others }) model
        , withSession model (Mail.read link.messageId) |> Task.attempt (MailUnfolded orgId link.messageId)
        )


isIt : String -> String -> { a | orgId : String, messageId : String } -> Bool
isIt orgId messageId mail =
    mail.orgId == orgId && mail.messageId == messageId


{-| The `m` key: every mail of the chosen thought, all unfolded or all folded.
-}
toggleAll : Model -> ( Model, Cmd Msg )
toggleAll model =
    let
        linked item =
            Links.mails (item.title ++ "\n" ++ item.description)

        isOpen item link =
            List.any (isIt item.orgId link.messageId) model.mail.unfolded

        go : Item -> ( Model, Cmd Msg )
        go item =
            let
                some =
                    List.filter (isOpen item) (linked item)
            in
            List.foldl
                (\link ( now, cmds ) -> toggle item.orgId link now |> Tuple.mapSecond (\cmd -> Cmd.batch [ cmds, cmd ]))
                ( model, Cmd.none )
                (if List.isEmpty some then
                    linked item

                 else
                    some
                )
    in
    case Selection.selectedItem model |> Maybe.map (\item -> ( item, linked item )) of
        Just ( item, _ :: _ ) ->
            go item

        _ ->
            ( { model | status = "No mail is linked here" }, Cmd.none )


unfolded : String -> String -> Result (Maybe Http.Error) ( Session, Maybe Letter ) -> Model -> Model
unfolded orgId messageId result =
    setMail
        (\mail ->
            { mail
                | unfolded =
                    List.map
                        (\one ->
                            if isIt orgId messageId one then
                                { one | letter = Just (Result.mapError why result |> Result.map Tuple.second) }

                            else
                                one
                        )
                        mail.unfolded
                , session = Result.toMaybe result |> Maybe.map Tuple.first
            }
        )


{-| The rest of a long mail.
-}
showAll : String -> MailLink -> Model -> Model
showAll orgId link =
    setMail
        (\mail ->
            { mail
                | unfolded =
                    List.map
                        (\one ->
                            if isIt orgId link.messageId one then
                                { one | all = True }

                            else
                                one
                        )
                        mail.unfolded
            }
        )


{-| The mails belong to the open thought, so they close when it is left, and make
way when a note is looked for or a file is chosen. Those unfolded in a file fold when
another file is opened. A changed server is asked anew.
-}
follow : Model -> Model -> Model
follow before after =
    let
        mail =
            if after.fileName == before.fileName then
                after.mail

            else
                closeUnfolded after.mail

        left =
            after.flower /= before.flower || after.fileName /= before.fileName || after.resting /= before.resting

        elsewhere =
            left || after.noteQuery /= Nothing || after.picking

        kept =
            if elsewhere && (mail.query /= Nothing || mail.reading /= Nothing) then
                { mail
                    | query = Nothing
                    , found = Quiet
                    , reading =
                        if left then
                            Nothing

                        else
                            mail.reading
                }

            else
                mail
    in
    if after.jmapUrl /= before.jmapUrl || after.jmapAuth /= before.jmapAuth then
        { after | mail = { kept | session = Nothing } }

    else if kept == after.mail then
        after

    else
        { after | mail = kept }


closeUnfolded : State -> State
closeUnfolded mail =
    { mail | unfolded = [] }
