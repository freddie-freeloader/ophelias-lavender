module MailScreen exposing (search, ask, found, connect, open, opened, toggle, toggleAll, unfolded, showAll, follow, withSession, why, toggleSearch, older, searched, keepSearch, isBeside, closeUnfolded)

{-| What happens with the mails beside a thought. The screen is `MailRoom`.

@docs search, ask, found, connect, open, opened, toggle, toggleAll, unfolded, showAll, follow, withSession, why, toggleSearch, older, searched, keepSearch, isBeside, closeUnfolded

-}

import Connecting
import Http
import Jmap.Client exposing (Session)
import Jmap.Mail as Mail exposing (Letter, Mail)
import Links exposing (MailLink, SearchLink)
import MailRoom exposing (Found(..), State)
import Model exposing (Model, Msg(..))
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
                { mail | found = outcome result, session = Result.toMaybe result |> Maybe.map Tuple.first }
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
        let
            kept =
                -- There is room for one beside the file.
                if isBeside model then
                    []

                else
                    others
        in
        ( setMail (\mail -> { mail | unfolded = { orgId = orgId, messageId = link.messageId, letter = Nothing, all = False } :: kept }) model
        , withSession model (Mail.read link.messageId) |> Task.attempt (MailUnfolded orgId link.messageId)
        )


isIt : String -> String -> { a | orgId : String, messageId : String } -> Bool
isIt orgId messageId mail =
    mail.orgId == orgId && mail.messageId == messageId


{-| The `m` key: every mail and search of the chosen thought, all unfolded or all folded.
Beside the file there is room for the first mail only.
-}
toggleAll : Model -> ( Model, Cmd Msg )
toggleAll model =
    case Selection.selectedItem model of
        Just item ->
            let
                words =
                    item.title ++ "\n" ++ item.description

                every =
                    List.map (\link -> ( List.any (isIt item.orgId link.messageId) model.mail.unfolded, toggle item.orgId link ))
                        (if isBeside model then
                            List.take 1 (Links.mails words)

                         else
                            Links.mails words
                        )
                        ++ List.map (\link -> ( List.any (isSearch item.orgId link.query) model.mail.searches, toggleSearch item.orgId link ))
                            (Links.searches words)

                open_ =
                    List.filter Tuple.first every
            in
            if List.isEmpty every then
                none model

            else
                List.foldl
                    (\( _, turn ) ( now, cmds ) -> turn now |> Tuple.mapSecond (\cmd -> Cmd.batch [ cmds, cmd ]))
                    ( model, Cmd.none )
                    (if List.isEmpty open_ then
                        every

                     else
                        open_
                    )

        Nothing ->
            none model


none : Model -> ( Model, Cmd Msg )
none model =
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


{-| Fold every mail and search away.
-}
closeUnfolded : State -> State
closeUnfolded mail =
    { mail | unfolded = [], searches = [] }


{-| Whether a mail opens beside the file: on a wide screen, in Files.
-}
isBeside : Model -> Bool
isBeside model =
    model.wide && model.tending && not model.resting


{-| Unfold a search under its thought, or fold it away. It looks anew each time.
-}
toggleSearch : String -> SearchLink -> Model -> ( Model, Cmd Msg )
toggleSearch orgId link model =
    if List.any (isSearch orgId link.query) model.mail.searches then
        ( setMail (\mail -> { mail | searches = List.filter (not << isSearch orgId link.query) mail.searches }) model, Cmd.none )

    else
        lookFor 3 orgId link model


{-| Ten more of a search.
-}
older : String -> SearchLink -> Model -> ( Model, Cmd Msg )
older orgId link model =
    case List.filter (isSearch orgId link.query) model.mail.searches of
        one :: _ ->
            lookFor (one.limit + 10) orgId link model

        [] ->
            ( model, Cmd.none )


lookFor : Int -> String -> SearchLink -> Model -> ( Model, Cmd Msg )
lookFor limit orgId link model =
    let
        show found_ =
            setMail
                (\mail ->
                    { mail
                        | searches =
                            { orgId = orgId, query = link.query, limit = limit, found = found_ }
                                :: List.filter (not << isSearch orgId link.query) mail.searches
                    }
                )
                model
    in
    case Mail.understood link.query of
        Just filter ->
            ( show Looking
            , withSession model (Mail.matching filter limit) |> Task.attempt (SearchCame orgId link.query limit)
            )

        Nothing ->
            ( show OnlyEmacs, Cmd.none )


{-| What a search found, unless it has been folded or asked for more since.
-}
searched : String -> String -> Int -> Result (Maybe Http.Error) ( Session, List Mail ) -> Model -> Model
searched orgId query limit result =
    setMail
        (\mail ->
            { mail
                | searches =
                    List.map
                        (\one ->
                            if isSearch orgId query one && one.limit == limit then
                                { one | found = outcome result }

                            else
                                one
                        )
                        mail.searches
                , session = Result.toMaybe result |> Maybe.map Tuple.first
            }
        )


isSearch : String -> String -> MailRoom.Search -> Bool
isSearch orgId query one =
    one.orgId == orgId && one.query == query


outcome : Result (Maybe Http.Error) ( Session, List Mail ) -> Found
outcome result =
    case result of
        Ok ( _, mails ) ->
            These mails

        Err Nothing ->
            NoMail

        Err (Just error) ->
            NotThisTime (describe error)


{-| Link what was typed as a search, to look again later.
-}
keepSearch : Int -> String -> Model -> Model
keepSearch itemId query model =
    Connecting.connectSearch itemId (String.trim query) model
        |> setMail (\state -> { state | query = Nothing, found = Quiet })
