module MailboxScreen exposing (act, arrived, escape, stopChoosing)

{-| What happens in your mailbox. The screen is `MailboxRoom`. Mail is only read; what
changes is the file a mail's link is put in.

@docs act, arrived, escape, stopChoosing

-}

import Dict
import Files
import History
import Http
import Jmap.Client exposing (Session)
import Jmap.Mail as Mail
import Json.Decode as Decode
import Links
import Load
import MailScreen
import MailboxRoom exposing (Action(..), Change(..), Folders(..), Reading(..), State)
import Model exposing (Model, Msg(..))
import Outline exposing (Item)
import Ports
import Set
import Store
import Task exposing (Task)


set : (State -> State) -> Model -> Model
set by model =
    { model | mailbox = by model.mailbox }


ask : Model -> (Session -> Task Http.Error a) -> (Result (Maybe Http.Error) ( Session, a ) -> Action) -> Cmd Msg
ask model use came =
    MailScreen.withSession model use |> Task.attempt (came >> Mailbox)


{-| Keep the session that answered, or ask anew after one that did not.
-}
heard : Result x ( Session, a ) -> Model -> Model
heard result model =
    let
        mail =
            model.mail
    in
    { model | mail = { mail | session = Result.toMaybe result |> Maybe.map Tuple.first } }


act : Action -> Model -> ( Model, Cmd Msg )
act action model =
    case action of
        Open ->
            ( set (\state -> { shut | open = True, pending = state.pending }) { model | thumb = Nothing, thumbDone = Nothing, picking = False, pickedFile = "" }
            , ask model Mail.folders FoldersCame
            )

        Close ->
            ( close model, Cmd.none )

        FoldersCame result ->
            foldersCame result (heard result model)

        ToggleFolder id ->
            if Dict.member id model.mailbox.shown then
                ( set (\state -> { state | shown = Dict.remove id state.shown }) model, Cmd.none )

            else
                openFolder id model

        Older id ->
            case Dict.get id model.mailbox.shown of
                Just shown ->
                    ( set (\state -> { state | shown = Dict.insert id { shown | reading = Looks } state.shown }) model
                    , ask model (Mail.page id shown.count) (PageCame id shown.count)
                    )

                Nothing ->
                    ( model, Cmd.none )

        PageCame id position result ->
            ( set (\state -> { state | shown = Dict.update id (Maybe.map (addPage position result)) state.shown }) (heard result model), Cmd.none )

        ToggleLetter place mail ->
            if Dict.member place model.mailbox.letters then
                -- What was open under it folds with it.
                ( set (\state -> { state | letters = Dict.filter (\other _ -> not (String.startsWith place other)) state.letters }) (stopChoosing model), Cmd.none )

            else
                ( set (\state -> { state | letters = Dict.insert place { letter = Nothing, answers = [], all = False } state.letters }) model
                , ask model (Mail.open mail) (LetterCame place)
                )

        LetterCame place result ->
            let
                answered letters =
                    { letters
                        | letter = Just (Result.mapError MailScreen.why result |> Result.map (Tuple.second >> Maybe.map Tuple.first))
                        , answers = Result.toMaybe result |> Maybe.andThen Tuple.second |> Maybe.map Tuple.second |> Maybe.withDefault []
                    }
            in
            ( set (\state -> { state | letters = Dict.update place (Maybe.map answered) state.letters }) (heard result model), Cmd.none )

        ShowAll place ->
            ( set (\state -> { state | letters = Dict.update place (Maybe.map (\letters -> { letters | all = True })) state.letters }) model, Cmd.none )

        ChooseFile place link ->
            ( set (\state -> { state | choosing = Just { place = place, link = link, todo = False, words = False }, put = Nothing }) { model | pickedFile = "" }, Cmd.none )

        SetToDo on ->
            ( set (\state -> { state | choosing = Maybe.map (\choice -> { choice | todo = on }) state.choosing }) model, Cmd.none )

        SetWords on ->
            ( set (\state -> { state | choosing = Maybe.map (\choice -> { choice | words = on }) state.choosing }) model, Cmd.none )

        PutIn raw ->
            case ( model.mailbox.choosing, Files.normalizeName raw ) of
                ( Just choice, file ) ->
                    if file == "" then
                        ( model, Cmd.none )

                    else
                        change { file = file, place = choice.place, change = Adding { link = choice.link, todo = choice.todo, words = wordsFor choice model } } (stopChoosing model)

                ( Nothing, _ ) ->
                    ( model, Cmd.none )

        TakeBack ->
            case model.mailbox.put of
                Just put ->
                    change { file = put.file, place = put.place, change = Removing put.orgId } model

                Nothing ->
                    ( model, Cmd.none )


shut : State
shut =
    MailboxRoom.closed


{-| Closing forgets every mail that was open. A link on its way still arrives.
-}
close : Model -> Model
close =
    set (\state -> { shut | pending = state.pending }) >> (\model -> { model | pickedFile = "" })


{-| No file after all.
-}
stopChoosing : Model -> Model
stopChoosing model =
    if model.mailbox.choosing == Nothing then
        model

    else
        set (\state -> { state | choosing = Nothing }) { model | pickedFile = "" }


{-| Esc leaves the choice of a file first, and then the mailbox.
-}
escape : Model -> Model
escape model =
    if model.mailbox.choosing /= Nothing then
        stopChoosing model

    else
        close model


foldersCame : Result (Maybe Http.Error) ( Session, List Mail.Folder ) -> Model -> ( Model, Cmd Msg )
foldersCame result model =
    if not model.mailbox.open then
        ( model, Cmd.none )

    else
        case result of
            Ok ( _, folders ) ->
                let
                    ready =
                        set (\state -> { state | folders = These folders }) model
                in
                -- The first inbox is open from the start.
                MailboxRoom.shelves folders
                    |> List.concatMap Tuple.second
                    |> List.filter (.role >> (==) "inbox")
                    |> List.head
                    |> Maybe.map (\inbox -> openFolder inbox.id ready)
                    |> Maybe.withDefault ( ready, Cmd.none )

            Err Nothing ->
                ( set (\state -> { state | folders = NoMail }) model, Cmd.none )

            Err error ->
                ( set (\state -> { state | folders = NotThisTime (MailScreen.why error) }) model, Cmd.none )


openFolder : String -> Model -> ( Model, Cmd Msg )
openFolder id model =
    ( set (\state -> { state | shown = Dict.insert id { mails = [], count = 0, more = False, reading = Looks } state.shown }) model
    , ask model (Mail.page id 0) (PageCame id 0)
    )


{-| An answer to an earlier question, from before the folder was shut, is left alone.
-}
addPage : Int -> Result (Maybe Http.Error) ( Session, List Mail.Mail ) -> MailboxRoom.Shown -> MailboxRoom.Shown
addPage position result shown =
    if position /= shown.count then
        shown

    else
        case result of
            Ok ( _, mails ) ->
                { mails = shown.mails ++ List.filter (\mail -> not (List.any (.id >> (==) mail.id) shown.mails)) mails
                , count = shown.count + List.length mails
                , more = List.length mails == Mail.pageSize
                , reading = Rests
                }

            Err error ->
                { shown | reading = Failed (MailScreen.why error), more = shown.count > 0 }



-- INTO A FILE


{-| The words of the open mail as a quote, when they are wanted. A mail that was cut off
ends in dots.
-}
wordsFor : MailboxRoom.Choice -> Model -> String
wordsFor choice model =
    case ( choice.words, Dict.get choice.place model.mailbox.letters |> Maybe.andThen .letter ) of
        ( True, Just (Ok (Just letter)) ) ->
            if letter.words == "" then
                ""

            else if letter.whole then
                Links.quoteOf letter.words

            else
                Links.quoteOf (letter.words ++ "\n…")

        _ ->
            ""


{-| The open file changes right here. Another one is loaded first, and `arrived` goes on.
-}
change : { file : String, place : String, change : Change } -> Model -> ( Model, Cmd Msg )
change wanted model =
    if wanted.file == model.fileName then
        let
            ( items, put ) =
                changed model.nowMillis model.nextId wanted model.items
        in
        ( History.recordChange model { model | items = items, nextId = model.nextId + 1 }
            |> set (\state -> { state | put = put })
        , Cmd.none
        )

    else
        ( set (\state -> { state | pending = Just wanted, put = Nothing }) model, Ports.loadStored wanted.file )


{-| A file that was loaded for a mail. Nothing when it was loaded for something else.
-}
arrived : Decode.Value -> Model -> Maybe ( Model, Cmd Msg )
arrived value model =
    case ( model.mailbox.pending, Decode.decodeValue Store.storedDecoder value ) of
        ( Just wanted, Ok stored ) ->
            if stored.file /= wanted.file || stored.file == model.fileName then
                Nothing

            else
                let
                    ( items, put ) =
                        changed model.nowMillis (Store.nextIdAfter (stored.items ++ Store.driedItems stored.dried)) wanted stored.items
                in
                Just
                    ( set (\state -> { state | pending = Nothing, put = put }) { model | files = Load.addFile stored.file model.files }
                    , Ports.saveItems (Store.encodeSave stored.file stored.preamble (Set.fromList stored.folded) stored.dried items stored.links)
                    )

        _ ->
            Nothing


{-| The outline with the mail's thought at its end, or without it again.
-}
changed : Int -> Int -> { file : String, place : String, change : Change } -> List Item -> ( List Item, Maybe { file : String, place : String, orgId : String } )
changed now nextId wanted items =
    case wanted.change of
        Adding { link, todo, words } ->
            let
                added =
                    Outline.giveIds now
                        [ { id = nextId
                          , title = Links.mailText link
                          , description = words
                          , keyword =
                                if todo then
                                    Outline.Todo

                                else
                                    Outline.Note
                          , level = 1
                          , tags = ""
                          , keep = ""
                          , word = ""
                          , orgId = ""
                          }
                        ]
            in
            ( items ++ added
            , List.head added |> Maybe.map (\item -> { file = wanted.file, place = wanted.place, orgId = item.orgId })
            )

        Removing orgId ->
            ( List.indexedMap Tuple.pair items
                |> List.filter (Tuple.second >> .orgId >> (==) orgId)
                |> List.head
                |> Maybe.map (\( index, _ ) -> Outline.deleteSubtree index items)
                |> Maybe.withDefault items
            , Nothing
            )
