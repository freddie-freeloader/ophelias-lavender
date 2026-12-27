module Main exposing (main, update)

{-| Mental log: an org-mode style outline you drive with vim keys.

    j / k         move down / up
    G / gg        last / first
    o / O         new task below / above, at the same level
    s             new subtask under the selected task
    > / <         indent / outdent the selected task and its subtree
    e / E         edit the title / the description of the selected task
    Enter         TODO, DOING, DONE (a parent sets its whole subtree)
    n             turn the task into a note, or a note into a TODO (this item only)
    u, Ctrl-r     undo, redo the last change
    x or dd       delete the task and its subtree (pushed onto a stack)
    p / P         paste the most recently deleted subtree below / above the selected task
    f             cycle filter (all, open, done)
    :clear        remove finished subtrees
    :w            save as mental-log.org
    :debug        show the state of the DuckDB store
    :             command line (Esc cancels)
    ?             key help

The add and edit field has its own vim modes; see Editor and FieldVim.

This module only wires the pieces together: keys go to the right module, and
the outline is saved whenever its items change.

-}

import Actions
import Archive
import Arrive
import Book
import Browser
import Browser.Events
import Buffer
import Commands
import Complete
import Dry
import Editor
import FieldCursor
import File
import FileActions
import Files
import FolderRoom
import GardenRoom
import History
import Json.Decode as Decode
import Keys
import Links
import Load
import Model exposing (DebugPanel(..), Filter(..), Mode(..), Model, Msg(..), Part(..), Show(..), initialModel)
import Notes
import Org
import Outline
import Ports
import ReadBack
import Refile
import Rooms
import Selection exposing (moveCursor, visible)
import ServerScreen
import Set
import SharedGarden
import Store
import Sync
import Syncing
import Task
import Thumb
import Time
import Timestamp
import Trail
import View
import Vim


type alias Flags =
    { garden : String
    , suggest : String
    , notNow : String
    , side : String
    , jmap : String
    , jmapUser : String
    , jmapAuth : String
    }


main : Program Flags Model Msg
main =
    Browser.document
        { init =
            \flags ->
                ( Rooms.arrive
                    { initialModel
                        | gardenFlowers = flags.garden /= "list"
                        , suggestOn = flags.suggest /= "off"
                        , sideFolded = flags.side == "folded"
                        , jmapUrl =
                            if flags.jmap == "" then
                                initialModel.jmapUrl

                            else
                                flags.jmap
                        , jmapAuth = flags.jmapAuth
                        , serverForm = { address = "", user = flags.jmapUser, password = "" }
                        , notNow = Set.fromList (List.filter (not << String.isEmpty) (String.split "," flags.notNow))
                    }
                , Cmd.batch [ Task.perform Tick Time.now, Task.perform GotZone Time.here ]
                )
        , view = \model -> { title = "Mental log", body = [ View.view model ] }
        , update = update
        , subscriptions = subscriptions
        }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onKeyDown (Decode.map KeyPressed keyDecoder)
        , Ports.itemsLoaded ItemsLoaded
        , Ports.serverStored ServerStored
        , Ports.draftLoaded DraftLoaded
        , Ports.debugLoaded DebugLoaded
        , Ports.searchResults SearchResults
        , Ports.threadFound ThreadFound
        , Ports.soonFound SoonFound
        , Ports.backlinksFound BacklinksFound
        , Ports.linkedFound LinkedFound
        , Ports.bookLoaded BookLoaded
        , Ports.pagesLoaded PagesLoaded
        , Ports.filesLoaded FilesLoaded
        , Ports.folderState FolderChanged
        , Ports.notesRead NotesRead
        , Ports.filesGathered FilesGathered
        , Ports.incomingWanted IncomingWanted
        , Ports.gardenState GardenChanged
        , Ports.gardenGathered GardenGathered
        , Ports.syncGathered SyncGathered
        , Ports.syncApply SyncApply
        , Ports.composeWanted ComposeWanted
        , Time.every 200 Tick
        ]


{-| Show the rest screen: the page's thoughts, and the choices for them. Needs a thought first.
-}
restPage : Model -> Model
restPage model =
    if List.isEmpty model.items then
        { model | status = "Nothing to rest on yet: type a thought first" }

    else
        { model | resting = True, picking = False, status = "" }


{-| The cursor goes to the thought an opened search result points at, once its file has loaded.
-}
selectPending : Model -> Model
selectPending model =
    case model.pendingSelect of
        Just id ->
            Selection.selectById id { model | pendingSelect = Nothing }

        Nothing ->
            model


openSoon : Model -> ( Model, Cmd Msg )
openSoon model =
    ( { model | soon = Just Nothing, thumb = Nothing, thumbDone = Nothing }, Ports.findSoon () )


{-| From a thread to the thought itself. A dried one opens in the book.
-}
goToThought : Store.ThreadHit -> Model -> ( Model, Cmd Msg )
goToThought hit model =
    if hit.dried then
        if hit.file == model.fileName then
            ( Rooms.openShelved hit.id { model | resting = True } |> Maybe.withDefault model, Cmd.none )

        else
            ( { model | pendingShow = Just (ShowFlower hit.id) }, Ports.loadStored hit.file )

    else
        updateShown (OpenHit hit.file hit.id) model


{-| A saved file has loaded, to be shown.
-}
itemsArrived : Decode.Value -> Model -> ( Model, Cmd Msg )
itemsArrived value model =
    let
        ( loaded, cmd ) =
            loadedSaved value model
    in
    case model.pendingShow of
        Just show ->
            let
                shown =
                    Rooms.showLoaded show loaded
            in
            case shown.flower of
                Just id ->
                    Trail.openFlowerAt id shown

                Nothing ->
                    ( shown, cmd )

        Nothing ->
            ( selectPending loaded, Cmd.batch [ cmd, Ports.loadDraft loaded.fileName ] )


{-| `:find text`: search every saved file. The hits arrive on `SearchResults`.
-}
findAcross : String -> Model -> ( Model, Cmd Msg )
findAcross raw model =
    let
        text =
            String.trim raw
    in
    if text == "" then
        ( { model | status = "Search for what? Like :find milk" }, Cmd.none )

    else
        ( { model | results = Just { query = text, hits = Nothing }, status = "Searching all files..." }
        , Ports.searchAll text
        )


{-| The Book's plant: the dried thoughts come back to the end of the page, at the top level.
-}
plant : Int -> Model -> Model
plant stamp model =
    case List.filter (\batch -> batch.driedAt == stamp) model.dried |> List.head of
        Nothing ->
            model

        Just batch ->
            let
                placed =
                    Outline.rebase 1 batch.items

                root =
                    List.head batch.items |> Maybe.map .id |> Maybe.withDefault -1
            in
            Selection.selectById root
                { model
                    | items = model.items ++ placed
                    , dried = List.filter (\other -> other.driedAt /= stamp) model.dried
                    , bookOpen = Nothing
                    , book = False
                    , resting = False
                    , status = "Planted it again at the end of the page"
                }


{-| `z`, or the fold mark on a branch: close the branch, or open it again.
-}
foldItem : Outline.Item -> Model -> Model
foldItem item model =
    if not (Selection.hasChildren model item) then
        { model | status = "Nothing under " ++ item.title ++ " to fold" }

    else if Set.member item.id model.folded then
        { model | folded = Set.remove item.id model.folded, status = "Opened " ++ item.title }

    else
        { model | folded = Set.insert item.id model.folded, status = "Folded " ++ item.title ++ ". Its branch is closed" }


{-| `Z`: fill the page with the selected branch. Esc, or the "Whole file" button, goes back.
-}
zoomInto : Outline.Item -> Model -> Model
zoomInto item model =
    Selection.selectById item.id
        { model | zoomed = Just item.id, status = "Zoomed into " ++ item.title ++ ". Esc goes back to the whole file" }


zoomOut : Model -> Model
zoomOut model =
    case model.zoomed of
        Nothing ->
            model

        Just id ->
            Selection.selectById id { model | zoomed = Nothing, status = "Showing the whole file" }


{-| `/text`: search the file. The cursor goes to the first match after it, and the
matches are highlighted until the search is cleared.
-}
searchFor : String -> Model -> Model
searchFor text model =
    if text == "" then
        { model | search = Nothing, status = "Search cleared" }

    else
        let
            hits =
                List.length (List.filter (Selection.matchesText text) (Selection.visible model))

            next =
                Selection.stepToMatch 1 { model | search = Just text }
        in
        { next
            | status =
                if hits == 0 then
                    "No matches for " ++ text

                else
                    String.fromInt hits
                        ++ " match"
                        ++ (if hits == 1 then
                                ""

                            else
                                "es"
                           )
                        ++ " for "
                        ++ text
                        ++ ". n and N move between them"
        }


{-| `u`: undo the latest edit. When there is none left, take back the latest append to a file.
-}
undoOrTakeBack : Model -> ( Model, Cmd Msg )
undoOrTakeBack model =
    case model.appended of
        Just record ->
            if List.isEmpty model.undo then
                ( Load.takeBack record model
                , Ports.saveItems (Store.encodeSave record.target record.targetPreamble (Set.fromList record.targetFolded) record.targetDried record.targetItems record.targetLinks)
                )

            else
                ( History.undo model, Cmd.none )

        Nothing ->
            ( History.undo model, Cmd.none )


{-| An append can be taken back only until the outline or its file changes some other way.
-}
keepAppend : Model -> Model -> Model
keepAppend before after =
    if (after.items /= before.items || after.fileName /= before.fileName) && after.appended == before.appended then
        { after | appended = Nothing }

    else
        after


{-| Handle a message, and save the outline whenever its items change.
-}
update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    if model.thread /= Nothing && isKey msg then
        -- The keys wait while a thread is open; Esc closes it.
        ( if msg == KeyPressed "Escape" then
            { model | thread = Nothing }

          else
            model
        , Cmd.none
        )

    else if model.soon /= Nothing && isKey msg then
        ( if msg == KeyPressed "Escape" then
            { model | soon = Nothing }

          else
            model
        , Cmd.none
        )

    else if model.menuOpen && isKey msg then
        -- The keys wait while the menu is open; only Esc closes it.
        ( { model | menuOpen = msg /= KeyPressed "Escape" }, Cmd.none )

    else if leavesMenu msg then
        updateShown msg { model | menuOpen = False }

    else
        updateShown msg model


isKey : Msg -> Bool
isKey msg =
    case msg of
        KeyPressed _ ->
            True

        _ ->
            False


{-| What the menu offers: choosing any of it closes the menu.
-}
leavesMenu : Msg -> Bool
leavesMenu msg =
    case msg of
        SelectFile _ ->
            True

        NewPage ->
            True

        ClickedNewFile ->
            True

        FileChosen _ ->
            True

        OpenGarden ->
            True

        OpenServer ->
            True

        OpenSoon ->
            True

        OpenFolder ->
            True

        SaveBackup ->
            True

        BackupChosen _ ->
            True

        ClickedDone ->
            True

        _ ->
            False


updateShown : Msg -> Model -> ( Model, Cmd Msg )
updateShown msg model =
    if Syncing.blocks msg model then
        ( { model | status = "Syncing... edits wait until it is done" }, Cmd.none )

    else if msg == KeyPressed "Enter" || msg == KeyPressed "Escape" || msg == KeyPressed "ArrowUp" || msg == KeyPressed "ArrowDown" then
        case ( Complete.offer model, msg ) of
            ( Just offer, KeyPressed "Enter" ) ->
                writeName (List.head (List.drop offer.at offer.names) |> Maybe.withDefault "") offer model

            ( Just offer, KeyPressed "Escape" ) ->
                ( { model | namesClosed = Just offer.start }, Cmd.none )

            ( Just offer, KeyPressed key ) ->
                ( { model
                    | nameAt =
                        offer.at
                            + (if key == "ArrowUp" then
                                -1

                               else
                                1
                              )
                  }
                , Cmd.none
                )

            _ ->
                dispatch msg model

    else
        case ( msg, Complete.offer model ) of
            ( PickName name, Just offer ) ->
                writeName name offer model

            _ ->
                dispatch msg model


{-| Put the chosen name in the field, as if it had been typed, and move the caret after it.
-}
writeName : String -> Complete.Offer -> Model -> ( Model, Cmd Msg )
writeName name offer model =
    let
        ( text, caret ) =
            Complete.accept name offer.start (Buffer.caret model.field) (Buffer.toString model.field)

        ( next, cmd ) =
            dispatch (FieldTyped text caret) model
    in
    -- At the end, the browser leaves the caret there itself. Moving it a moment later
    -- would jump back over whatever was typed meanwhile.
    if caret == String.length text then
        ( next, cmd )

    else
        ( next, Cmd.batch [ cmd, Ports.fieldCursor { caret = caret, focus = True } ] )


{-| Every other message.
-}
dispatch : Msg -> Model -> ( Model, Cmd Msg )
dispatch msg model =
    if inField model && leavesThought msg then
        -- The side stays in reach while writing, so what is typed is kept first.
        let
            ( kept, keepCmd ) =
                update StopTyping model

            -- `applyMsg`, not `update`: an empty page is still in its field after stopping.
            ( left, leaveCmd ) =
                applyMsg msg kept
        in
        ( left, Cmd.batch [ keepCmd, leaveCmd ] )

    else
        applyMsg msg model


{-| One message, and the tidying that follows each one.
-}
applyMsg : Msg -> Model -> ( Model, Cmd Msg )
applyMsg msg model =
    let
        ( next, cmd ) =
            updateNow msg model
    in
    -- Every thought gets its lasting org id as soon as it exists, whatever made it.
    let
        stamped =
            { next | items = Outline.giveIds next.nowMillis next.items }
    in
    let
        settledIn =
            Rooms.keepCatching stamped
    in
    ( keepAppend model settledIn
    , Cmd.batch [ cmd, FieldCursor.fieldCursorFor msg model settledIn ]
    )


inField : Model -> Bool
inField model =
    case model.mode of
        Insert ->
            True

        Editing _ _ ->
            True

        _ ->
            False


{-| Choices beside the outline that leave the thought being written.
-}
leavesThought : Msg -> Bool
leavesThought msg =
    case msg of
        ShowMenu _ ->
            True

        SelectFile _ ->
            True

        NewPage ->
            True

        ClickedNewFile ->
            True

        FileChosen _ ->
            True

        OpenGarden ->
            True

        OpenFolder ->
            True

        OpenServer ->
            True

        SaveBackup ->
            True

        BackupChosen _ ->
            True

        _ ->
            False


{-| Leaving the garden screen. On the writing page, `Rooms.keepCatching` then opens the field.
-}
closeGarden : Model -> Model
closeGarden model =
    { model | gardenOpen = False }


updateNow : Msg -> Model -> ( Model, Cmd Msg )
updateNow msg model =
    let
        ( stepped, cmd ) =
            step msg model

        recorded =
            listFile msg (track msg model stepped)

        -- Esc after writing a thought shows the garden of the page's thoughts.
        settled =
            if leavesTyping msg model then
                let
                    tidied =
                        settleAll recorded
                in
                if model.mode == Insert && not model.tending && not (List.isEmpty tidied.items) then
                    { tidied | resting = True, picking = False }

                else
                    tidied

            else
                recorded

        next =
            if editsOutline msg then
                { settled | links = Sync.touch model.clock model.items recorded.items recorded.links }

            else
                settled
    in
    let
        unstamped =
            Files.nameUnnamedPage next.zone (Time.millisToPosix next.nowMillis) next

        -- Ids are given before the save, so the newest thought is stored with one.
        named =
            { unstamped | items = Outline.giveIds unstamped.nowMillis unstamped.items }
    in
    askForBookLinks model
        (if needsSave msg model named then
            ( named, Cmd.batch [ cmd, Ports.saveItems (Store.encodeSave named.fileName named.preamble named.folded named.dried named.items named.links) ] )

         else
            ( named, cmd )
        )


{-| When a dried thought is opened in the book, ask where the thoughts it links to are.
-}
askForBookLinks : Model -> ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
askForBookLinks before ( after, cmd ) =
    let
        onShow model =
            if model.book then
                Book.opened model |> Maybe.map (\batch -> ( model.fileName, batch.driedAt ))

            else
                Nothing
    in
    case ( onShow before == onShow after, Book.opened after ) of
        ( False, Just batch ) ->
            if after.book then
                ( { after | linkedAway = [] }
                , case Book.targets batch of
                    [] ->
                        cmd

                    ids ->
                        Cmd.batch [ cmd, Ports.linkedTo ids ]
                )

            else
                ( after, cmd )

        _ ->
            ( after, cmd )


{-| A change to the outline, or to the file name, is saved. A saved copy that
was just read is not: it is already saved.
-}
needsSave : Msg -> Model -> Model -> Bool
needsSave msg before after =
    case msg of
        ItemsLoaded _ ->
            False

        _ ->
            -- A page with no name yet has nothing to save.
            after.fileName /= "" && (after.items /= before.items || after.links /= before.links || after.preamble /= before.preamble || after.fileName /= before.fileName || after.folded /= before.folded || after.dried /= before.dried)


{-| Esc at the end of writing or editing a thought settles its tags and links.
-}
leavesTyping : Msg -> Model -> Bool
leavesTyping msg before =
    let
        typingNow =
            case before.mode of
                Insert ->
                    True

                Editing _ _ ->
                    True

                _ ->
                    False
    in
    case msg of
        StopTyping ->
            typingNow

        ClickedDone ->
            typingNow

        -- The thumb bar ends a thought too, and so does Enter in Files.
        Thumb Model.Finish ->
            typingNow

        Thumb Model.Next ->
            typingNow

        Thumb (Model.Tap _) ->
            typingNow

        KeyPressed "Enter" ->
            typingNow && before.tending

        KeyPressed "Escape" ->
            case before.mode of
                Insert ->
                    True

                Editing _ _ ->
                    True

                _ ->
                    False

        _ ->
            False


{-| Settle every thought: its `#tags` become tags, its `[[names]]` become links.
Names that are shared become picks, which are added once.
-}
settleAll : Model -> Model
settleAll model =
    let
        results =
            List.map (Links.settle model.items) model.items

        fresh =
            List.concatMap Tuple.second results
                |> List.filter (\found -> not (List.any (\pick -> pick.itemId == found.itemId && pick.name == found.name) model.picks))
    in
    { model
        | items = List.map Tuple.first results
        , picks = model.picks ++ fresh
    }


{-| The messages that change the outline by hand. Only these stamp the items
with the time of the change; loading and syncing bring their own times.
-}
editsOutline : Msg -> Bool
editsOutline msg =
    case msg of
        KeyPressed _ ->
            True

        ClickedNew ->
            True

        Thumb _ ->
            True

        StopTyping ->
            True

        ClickedDone ->
            True

        ChoosePick _ _ _ ->
            True

        ConnectThought _ _ ->
            True

        _ ->
            False


{-| Keep the undo history: a change to the outline is recorded, an undo or redo
is not (it is the history itself), and a loaded file starts a new history.
-}
track : Msg -> Model -> Model -> Model
track msg before after =
    case msg of
        ItemsLoaded _ ->
            History.clear after

        FileRead _ _ ->
            History.clear after

        KeyPressed key ->
            if before.mode == Normal && (key == "u" || key == "Ctrl-r") then
                after

            else
                History.recordChange before after

        ClickedNew ->
            History.recordChange before after

        Thumb Model.Undo ->
            after

        Thumb _ ->
            History.recordChange before after

        StopTyping ->
            History.recordChange before after

        ClickedDone ->
            History.recordChange before after

        SyncFetched _ ->
            History.clear after

        SyncWritten _ _ ->
            History.clear after

        _ ->
            after


step : Msg -> Model -> ( Model, Cmd Msg )
step msg model =
    case msg of
        KeepFocus ->
            ( model, Cmd.none )

        -- Arrows, taps and other keys of the browser move its caret while typing.
        CaretMoved at ->
            if model.fieldInsert then
                ( { model | field = Buffer.replaceText (Buffer.toString model.field) at model.field }, Cmd.none )

            else
                ( model, Cmd.none )

        -- Handled before this, while the names are open.
        PickName _ ->
            ( model, Cmd.none )

        ItemsLoaded value ->
            case ( model.pendingRefile, model.pendingMerge ) of
                ( Nothing, Nothing ) ->
                    case model.pendingBring of
                        Just ( source, id ) ->
                            Refile.finishBring source id value model

                        Nothing ->
                            itemsArrived value model

                ( Just ( target, id ), _ ) ->
                    Refile.finishRefile target id value model

                ( Nothing, Just target ) ->
                    FileActions.finishMerge target value model

        -- After a move to another file, the way back is the one `u` takes.
        Thumb Model.Undo ->
            let
                ( undone, cmd ) =
                    undoOrTakeBack model
            in
            ( { undone | thumb = Nothing, thumbDone = Nothing }, cmd )

        Thumb action ->
            ( Thumb.act action model, Cmd.none )

        GiveDay id day ->
            ( History.recordChange model (Thumb.giveDay id day model), Cmd.none )

        MoveToFile name ->
            Refile.refileTo name { model | thumb = Nothing, thumbDone = Nothing }

        ShowMenu open ->
            ( { model | menuOpen = open, thumb = Nothing, thumbDone = Nothing }, Cmd.none )

        FoldClicked id ->
            ( case Trail.itemById id model of
                Just item ->
                    foldItem item model

                Nothing ->
                    model
            , Cmd.none
            )

        ZoomClicked id ->
            ( case Trail.itemById id model of
                Just item ->
                    zoomInto item model

                Nothing ->
                    model
            , Cmd.none
            )

        ClearZoom ->
            ( zoomOut model, Cmd.none )

        OpenFlower id ->
            Trail.openFlower id { model | readingNote = Nothing }

        ConnectThought itemId otherId ->
            case List.filter (\item -> item.id == otherId) model.items of
                other :: _ ->
                    let
                        connected =
                            { model
                                | items =
                                    List.map
                                        (\item ->
                                            if item.id == itemId then
                                                Links.connect other.orgId other.title item

                                            else
                                                item
                                        )
                                        model.items
                                , noteQuery = Nothing
                                , status = "Connected"
                            }
                    in
                    ( History.recordChange model connected, Cmd.none )

                [] ->
                    ( model, Cmd.none )

        ChooseSuggestion id ->
            Trail.openFlower id model

        BackFlower ->
            Trail.backFlower { model | picking = False, noteQuery = Nothing, readingNote = Nothing }

        BacklinksFound value ->
            case Decode.decodeValue Store.hitsDecoder value of
                Ok hits ->
                    ( { model | backlinks = hits }, Cmd.none )

                Err _ ->
                    ( { model | status = "Could not find the links" }, Cmd.none )

        LinkedFound value ->
            case Decode.decodeValue Store.hitsDecoder value of
                Ok hits ->
                    ( { model | linkedAway = hits }, Cmd.none )

                Err _ ->
                    ( { model | status = "Could not find the links" }, Cmd.none )

        FoldSide folded ->
            ( { model | sideFolded = folded }
            , Ports.saveSetting
                { name = "side"
                , value =
                    if folded then
                        "folded"

                    else
                        "open"
                }
            )

        ShowStarters on ->
            ( { model | choosingStarter = on, mode = Normal, field = Buffer.empty }, Cmd.none )

        PickStarter asks ->
            ( { model | choosingStarter = False, starter = Just asks }, Cmd.none )

        ShowWhereWasI on ->
            ( { model | whereWasI = on, previews = Nothing, mode = Normal, field = Buffer.empty }
            , if on then
                Ports.requestPages ()

              else
                Cmd.none
            )

        PickUp file id ->
            if file == model.fileName then
                Trail.openFlower id { model | whereWasI = False, resting = True }

            else
                ( { model | whereWasI = False, pendingShow = Just (ShowFlower id) }, Ports.loadStored file )

        NotesRead value ->
            ( { model | notes = Result.withDefault model.notes (Decode.decodeValue Notes.decoder value) }, Cmd.none )

        ReadNote noteId ->
            ( { model | readingNote = noteId, picking = False, noteQuery = Nothing }, Cmd.none )

        NoteSearch query ->
            ( { model | noteQuery = query, picking = False }, Cmd.none )

        ConnectNote itemId noteId ->
            case List.filter (\note -> note.id == noteId) model.notes of
                note :: _ ->
                    let
                        connected =
                            { model
                                | items =
                                    List.map
                                        (\item ->
                                            if item.id == itemId then
                                                Links.connect note.id note.title item

                                            else
                                                item
                                        )
                                        model.items
                                , noteQuery = Nothing
                                , status = "Connected"
                            }
                    in
                    ( History.recordChange model connected, Cmd.none )

                [] ->
                    ( model, Cmd.none )

        Wandering on ->
            ( { model | wandering = on, picking = False }, Cmd.none )

        WanderAsList on ->
            ( { model | wanderList = on }, Cmd.none )

        DryFlower id ->
            ( History.recordChange model (Dry.branch id model), Cmd.none )

        DryVersion id ->
            ( History.recordChange model (Dry.alone id model), Cmd.none )

        EditFlower id ->
            ( Editor.startEdit TitlePart (Selection.selectById id { model | tending = True, flower = Nothing, flowerTrail = [], backlinks = [], linkedAway = [], resting = False, picking = False }), Cmd.none )

        -- The list of files opens under the thought itself, so the room stays quiet.
        RefileFlower _ ->
            ( { model | picking = True, pickedFile = "", noteQuery = Nothing, status = "" }, Cmd.none )

        PutFlowerIn raw ->
            let
                target =
                    Files.normalizeName raw
            in
            case model.flower of
                Just id ->
                    if target == "" then
                        ( { model | status = "Type a name first" }, Cmd.none )

                    else if target == model.fileName then
                        ( { model | status = "That is the file it is in already" }, Cmd.none )

                    else
                        ( { model | pendingRefile = Just ( target, id ), status = "Moving it to " ++ target ++ "..." }, Ports.loadStored target )

                Nothing ->
                    ( model, Cmd.none )

        NotNowSuggestion key ->
            let
                notNow =
                    Set.insert key model.notNow
            in
            ( { model | notNow = notNow, status = "Not now. This pair will not be suggested again" }
            , Ports.saveSetting { name = "notNow", value = String.join "," (Set.toList notNow) }
            )

        OpenBatch stamp ->
            ( { model | bookOpen = Just stamp, forgetting = Nothing }, Cmd.none )

        CloseBatch ->
            ( { model | bookOpen = Nothing, forgetting = Nothing }, Cmd.none )

        CloseBook ->
            leaveBook model

        TurnTo month ->
            ( { model | bookMonth = Just month }, Cmd.none )

        LeaveRoom ->
            leaveRest model

        LookBack ->
            ( { model | resting = True, looking = True, mode = Normal, field = Buffer.empty, status = "" }, Ports.requestPages () )

        OpenPage name ->
            if name == model.fileName then
                ( { model | looking = False, resting = not (List.isEmpty model.items) }, Cmd.none )

            else
                ( { model | pendingShow = Just ShowGarden }, Ports.loadStored name )

        OpenBook ->
            openBook model

        PagesLoaded value ->
            case Decode.decodeValue Store.previewsDecoder value of
                Ok previews ->
                    ( { model | previews = Just previews }, Cmd.none )

                Err _ ->
                    ( { model | status = "Could not look at the pages" }, Cmd.none )

        BookLoaded value ->
            case Decode.decodeValue Store.shelfDecoder value of
                Ok shelf ->
                    ( { model | shelf = Just shelf }, Cmd.none )

                Err _ ->
                    ( { model | status = "Could not open the book" }, Cmd.none )

        OpenShelved file stamp ->
            if file == model.fileName then
                ( { model | bookOpen = Just stamp, forgetting = Nothing }, Cmd.none )

            else
                ( { model | pendingShow = Just (ShowBatch stamp) }, Ports.loadStored file )

        GoToFiles ->
            ( { model | tending = True, resting = False, looking = False, book = False, flower = Nothing, flowerTrail = [], mode = Normal, field = Buffer.empty }, Cmd.none )

        NewPage ->
            ( Rooms.newPage model, Ports.loadDraft "" )

        StopTyping ->
            case model.mode of
                Command _ ->
                    ( { model | mode = Normal }, Cmd.none )

                Normal ->
                    ( model, Cmd.none )

                _ ->
                    ( Editor.submitField model, Cmd.none )

        UndoDry ->
            if Rooms.canUndoDry model then
                ( History.undo model, Cmd.none )

            else
                undoOrTakeBack model

        PlantBatch stamp ->
            ( History.recordChange model (plant stamp model), Cmd.none )

        FoldBatch stamp ->
            ( { model
                | dried =
                    List.map
                        (\batch ->
                            if batch.driedAt == stamp then
                                { batch | folded = not batch.folded }

                            else
                                batch
                        )
                        model.dried
              }
            , Cmd.none
            )

        ForgetAsk stamp ->
            ( { model | forgetting = Just stamp }, Cmd.none )

        ForgetNo ->
            ( { model | forgetting = Nothing }, Cmd.none )

        ForgetYes stamp ->
            ( { model
                | dried = List.filter (\batch -> batch.driedAt /= stamp) model.dried
                , bookOpen = Nothing
                , forgetting = Nothing
                , status = "Deleted for good. The next sync removes its server task"
              }
            , Cmd.none
            )

        ChoosePick itemId name orgId ->
            let
                linked =
                    { model
                        | items =
                            List.map
                                (\item ->
                                    if item.id == itemId then
                                        Links.applyPick orgId name item

                                    else
                                        item
                                )
                                model.items
                        , picks = List.filter (\pick -> not (pick.itemId == itemId && pick.name == name)) model.picks
                        , status = "Linked " ++ name
                    }
            in
            ( History.recordChange model linked, Cmd.none )

        KeepPick itemId name ->
            ( { model | picks = List.filter (\pick -> not (pick.itemId == itemId && pick.name == name)) model.picks }, Cmd.none )

        SearchResults value ->
            case Decode.decodeValue Store.hitsDecoder value of
                Ok hits ->
                    ( { model
                        | results = Maybe.map (\found -> { found | hits = Just hits }) model.results
                        , status = String.fromInt (List.length hits) ++ " found in all files"
                      }
                    , Cmd.none
                    )

                Err _ ->
                    ( { model | results = Nothing, status = "Could not search the files" }, Cmd.none )

        OpenHit file id ->
            if model.resting then
                if file == model.fileName then
                    case Rooms.openShelved id model of
                        Just opened ->
                            ( opened, Cmd.none )

                        Nothing ->
                            -- A card in the book leads out of it, to the thought on its page.
                            Trail.openFlower id { model | book = False, bookOpen = Nothing, forgetting = Nothing }

                else
                    ( { model | pendingShow = Just (ShowOnTrail id (Trail.trailFrom model)) }, Ports.loadStored file )

            else if file == model.fileName then
                ( Selection.selectById id { model | results = Nothing }, Cmd.none )

            else
                ( { model | results = Nothing, pendingSelect = Just id, status = "Opening " ++ file ++ "..." }
                , Ports.loadStored file
                )

        CloseResults ->
            ( { model | results = Nothing }, Cmd.none )

        OpenThread tag ->
            ( { model | thread = Just { tag = tag, hits = Nothing, chosen = Nothing, before = Nothing }, thumb = Nothing, thumbDone = Nothing }
            , Ports.findThread tag
            )

        ThreadFound value ->
            case Decode.decodeValue Store.threadDecoder value of
                Ok hits ->
                    ( { model | thread = Maybe.map (\thread -> { thread | hits = Just hits }) model.thread }, Cmd.none )

                Err _ ->
                    ( { model | thread = Nothing, status = "Could not gather the thread" }, Cmd.none )

        ChooseInThread chosen ->
            ( { model | thread = Maybe.map (\thread -> { thread | chosen = chosen }) model.thread }, Cmd.none )

        CloseThread ->
            ( { model | thread = Nothing }, Cmd.none )

        OpenSoon ->
            openSoon model

        SoonFound value ->
            case Decode.decodeValue Store.soonDecoder value of
                Ok hits ->
                    ( { model | soon = Maybe.map (\_ -> Just hits) model.soon }, Cmd.none )

                Err _ ->
                    ( { model | soon = Nothing, status = "Could not gather the days" }, Cmd.none )

        CloseSoon ->
            ( { model | soon = Nothing }, Cmd.none )

        GoToThought hit ->
            goToThought hit { model | thread = Nothing, soon = Nothing }

        BringThought file id ->
            ( { model
                | pendingBring = Just ( file, id )
                , thread = Maybe.map (\thread -> { thread | chosen = Nothing }) model.thread
              }
            , Ports.loadStored file
            )

        UndoBring ->
            let
                ( undone, cmd ) =
                    undoOrTakeBack model
            in
            ( { undone | thread = Maybe.map (\thread -> { thread | hits = thread.before, before = Nothing }) model.thread }, cmd )

        ClickedDone ->
            case model.mode of
                Insert ->
                    ( restPage (Editor.submitField model), Cmd.none )

                _ ->
                    ( restPage model, Cmd.none )

        KeepWriting ->
            if model.tending then
                ( Editor.addBelow { model | resting = False }, Cmd.none )

            else
                ( { model | resting = False, looking = False }, Ports.loadDraft model.fileName )

        StartAddToFile ->
            ( { model | picking = True, pickedFile = "" }, Cmd.none )

        PickFile name ->
            ( { model | pickedFile = name }, Cmd.none )

        CancelAddToFile ->
            ( { model | picking = False, pickedFile = "" }, Cmd.none )

        AddPageTo raw ->
            let
                name =
                    Files.normalizeName raw
            in
            if model.fileName == "" then
                ( { model | status = "Type a thought first, then add it to a file" }, Cmd.none )

            else if name == "" || name == model.fileName then
                ( { model | status = "Choose a file, or type a name for a new one" }, Cmd.none )

            else if List.member name model.files then
                ( { model | pendingMerge = Just name, status = "Adding to " ++ name ++ "..." }
                , Ports.loadStored name
                )

            else
                FileActions.keepAs name { model | picking = False, pickedFile = "" }

        KeyPressed key ->
            if model.choosingStarter || model.whereWasI then
                if key == "Escape" then
                    ( { model | choosingStarter = False, whereWasI = False }, Cmd.none )

                else
                    ( model, Cmd.none )

            else if model.readingNote /= Nothing then
                if key == "Escape" then
                    ( { model | readingNote = Nothing }, Cmd.none )

                else
                    ( model, Cmd.none )

            else if model.serverOpen then
                if key == "Escape" then
                    ( { model | serverOpen = False }, Cmd.none )

                else
                    ( model, Cmd.none )

            else if model.gardenOpen then
                if key == "Escape" then
                    ( closeGarden model, Cmd.none )

                else
                    ( model, Cmd.none )

            else if not model.folderOpen then
                handleKey key model

            else if key == "Escape" then
                ( { model | folderOpen = False }, Cmd.none )

            else
                ( model, Cmd.none )

        SaveBackup ->
            ( { model | status = "Saving a backup of everything here" }, Ports.saveBackup () )

        BackupChosen file ->
            ( model, Task.perform BackupRead (File.toString file) )

        BackupRead text ->
            ( { model | backup = Just text, status = "Reading the backup..." }, Ports.gatherFiles () )

        FilesGathered value ->
            FileActions.readBackup value model

        IncomingWanted value ->
            case ReadBack.readBack value model of
                Just ( next, saves, reply ) ->
                    ( next, Cmd.batch (Ports.incomingDone reply :: List.map FileActions.saveStored saves) )

                Nothing ->
                    ( model, Cmd.none )

        TakeBackIncoming ->
            ReadBack.takeBack model
                |> Tuple.mapSecond (List.map FileActions.saveStored >> Cmd.batch)

        OpenGarden ->
            ( { model | gardenOpen = True, mode = Normal }, Ports.gardenDo "look" )

        CloseGarden ->
            ( closeGarden model, Cmd.none )

        OpenServer ->
            ( ServerScreen.open model, Cmd.none )

        CloseServer ->
            ( { model | serverOpen = False }, Cmd.none )

        ServerAddress typed ->
            ( ServerScreen.typed (\form -> { form | address = typed }) model, Cmd.none )

        ServerUser typed ->
            ( ServerScreen.typed (\form -> { form | user = typed }) model, Cmd.none )

        ServerPassword typed ->
            ( ServerScreen.typed (\form -> { form | password = typed }) model, Cmd.none )

        SaveServer ->
            ServerScreen.save model

        ForgetServer ->
            ( model, Ports.forgetServer () )

        ServerStored value ->
            ServerScreen.stored value model

        ServerTried result ->
            ( ServerScreen.tried result model, Cmd.none )

        GardenDo action ->
            ( model, Ports.gardenDo action )

        GardenChanged value ->
            ( { model | garden = Result.withDefault model.garden (Decode.decodeValue GardenRoom.stateDecoder value) }, Cmd.none )

        GardenGathered value ->
            ( model, SharedGarden.join value |> Maybe.map Ports.joinGarden |> Maybe.withDefault (Ports.gardenDo "failed") )

        SyncGathered value ->
            ( model, Ports.syncPlanned (Arrive.gathered value model) )

        SyncApply value ->
            case Arrive.apply value model of
                Just ( next, saves, deletes ) ->
                    ( next, Cmd.batch (Ports.syncApplied True :: List.map FileActions.saveStored saves ++ List.map Ports.deleteFile deletes) )

                Nothing ->
                    ( model, Ports.syncApplied False )

        OpenFolder ->
            ( { model | folderOpen = True, mode = Normal }, Cmd.none )

        CloseFolder ->
            ( { model | folderOpen = False }, Cmd.none )

        FolderDo action path ->
            ( model, Ports.folderDo { action = action, path = path } )

        FolderChanged value ->
            ( { model | folder = Result.withDefault model.folder (Decode.decodeValue FolderRoom.stateDecoder value) }, Cmd.none )

        ComposeWanted value ->
            ( model, FolderRoom.compose value |> Maybe.map Ports.composed |> Maybe.withDefault Cmd.none )

        SetFilter filter ->
            ( moveCursor 0 { model | filter = filter, cursor = 0 }, Cmd.none )

        ClickedNew ->
            ( Editor.addBelow model, Cmd.none )

        ClickedNewFile ->
            ( { model | mode = Command "new " }, Cmd.none )

        FileChosen file ->
            let
                name =
                    File.name file

                opening =
                    { file = file, name = name, modified = Time.posixToMillis (File.lastModified file) }
            in
            ( { model | pendingOpen = Just opening, status = "Checking the saved copy of " ++ name ++ "..." }
            , Ports.loadStored name
            )

        FileRead dried contents ->
            let
                -- The book is the opened file's own, never that of the page on screen.
                loaded =
                    Load.fromOrgText contents
                        { model
                            | dried = dried
                            , folded = Set.empty
                            , nextId = max model.nextId (Store.nextIdAfter (Store.driedItems dried))
                        }
            in
            ( { loaded | fileName = openedName model, pendingOpen = Nothing }, Cmd.none )

        DebugLoaded value ->
            case Decode.decodeValue Store.debugDecoder value of
                Ok info ->
                    ( { model | debug = Shown info, status = "Store state read" }, Cmd.none )

                Err _ ->
                    ( { model | debug = Hidden, status = "Could not read the store state" }, Cmd.none )

        DebugRefresh ->
            ( { model | debug = Loading }, Ports.requestDebug () )

        DebugClosed ->
            ( { model | debug = Hidden }, Cmd.none )

        FilesLoaded value ->
            case Decode.decodeValue Store.filesDecoder value of
                Ok names ->
                    ( { model | files = names }, Cmd.none )

                Err _ ->
                    ( model, Cmd.none )

        SelectFile name ->
            if name == model.fileName then
                ( model, Cmd.none )

            else
                ( { model | pendingOpen = Nothing, status = "Opening " ++ name ++ "..." }
                , Ports.loadStored name
                )

        Tick posix ->
            let
                ticked =
                    { model | clock = Timestamp.fromPosix posix, nowMillis = Time.posixToMillis posix }
            in
            -- The thought being typed is kept on its page, a tick at a time, so a
            -- reload does not lose it. Typing is saved on the current page; leaving
            -- typing clears the draft on the page it was typed on.
            case Rooms.draftWrites model of
                [] ->
                    ( ticked, Cmd.none )

                writes ->
                    ( { ticked
                        | draftFile =
                            if model.mode == Insert then
                                model.fileName

                            else
                                model.draftFile
                        , draftText =
                            if model.mode == Insert then
                                Buffer.toString model.field

                            else
                                ""
                      }
                    , Cmd.batch (List.map Ports.saveDraft writes)
                    )

        FieldTyped text at ->
            case model.mode of
                Command _ ->
                    ( { model | mode = Command text }, Cmd.none )

                _ ->
                    let
                        typed =
                            Editor.typedText text at model
                    in
                    -- A closed list stays closed for its `[[`, and the keys start at the top.
                    ( { typed
                        | nameAt = 0
                        , namesClosed =
                            if Maybe.map .start (Complete.opening at text) == model.namesClosed then
                                model.namesClosed

                            else
                                Nothing
                      }
                    , Cmd.none
                    )

        DraftLoaded value ->
            case Decode.decodeValue draftDecoder value of
                Ok draft ->
                    let
                        free =
                            model.mode == Normal || (model.mode == Insert && Buffer.toString model.field == "")
                    in
                    if draft.file == model.fileName && not (String.isEmpty draft.text) && free && not model.resting then
                        let
                            typing =
                                Editor.addBelow model
                        in
                        ( { typing | field = Buffer.fromString draft.text, draftFile = draft.file, draftText = draft.text, status = "Restored the thought you were typing" }
                        , Cmd.none
                        )

                    else
                        ( model, Cmd.none )

                Err _ ->
                    ( model, Cmd.none )

        GotZone zone ->
            ( { model | zone = zone }, Cmd.none )

        SyncFetched result ->
            Syncing.fetched result model

        SyncWritten plan result ->
            ( Syncing.written plan result model, Cmd.none )


{-| Esc on the rest screen: an open thought in the book closes first, then the book,
then an open flower, and then the rest screen itself.
-}
leaveRest : Model -> ( Model, Cmd Msg )
leaveRest model =
    if model.looking then
        ( { model | looking = False, resting = not (List.isEmpty model.items) }, Cmd.none )

    else
        case ( model.bookOpen, model.book, model.flower ) of
            ( Just _, True, _ ) ->
                ( { model | bookOpen = Nothing, forgetting = Nothing }, Cmd.none )

            ( _, True, _ ) ->
                leaveBook model

            ( _, False, Just _ ) ->
                Trail.backFlower model

            ( _, False, Nothing ) ->
                ( { model | resting = False, picking = False }, Cmd.none )


openBook : Model -> ( Model, Cmd Msg )
openBook model =
    ( { model | resting = True, book = True, bookOpen = Nothing, bookMonth = Nothing, picking = False, looking = False, flower = Nothing, flowerTrail = [], bookHome = model.fileName, status = "" }
    , Ports.requestBook ()
    )


{-| Close the book and go back to the page it was opened from, which may not be the
one a dried thought was read from.
-}
leaveBook : Model -> ( Model, Cmd Msg )
leaveBook model =
    let
        closed =
            { model | book = False, bookOpen = Nothing, forgetting = Nothing }
    in
    if model.fileName == model.bookHome then
        ( { closed | resting = not (List.isEmpty model.items) }, Cmd.none )

    else if model.bookHome == "" then
        ( Rooms.newPage closed, Ports.loadDraft "" )

    else
        ( { closed | pendingShow = Just ShowGarden }, Ports.loadStored model.bookHome )


{-| On the rest screen only Esc does anything: it goes back to the page. Otherwise keys go by mode.
-}
handleKey : String -> Model -> ( Model, Cmd Msg )
handleKey key model =
    if model.resting && (model.picking || (model.flower /= Nothing && model.noteQuery /= Nothing)) then
        if key == "Escape" then
            ( { model | picking = False, pickedFile = "", noteQuery = Nothing }, Cmd.none )

        else
            ( model, Cmd.none )

    else if model.resting then
        if key == "Escape" then
            leaveRest model

        else if key == "u" && not model.book && Rooms.canUndoDry model then
            ( History.undo model, Cmd.none )

        else if key == "u" && not model.book && Rooms.canTakeBack model then
            undoOrTakeBack model

        else
            ( model, Cmd.none )

    else if model.confirmDelete then
        FileActions.answerDelete key model

    else
        handleTypedKey key model


handleTypedKey : String -> Model -> ( Model, Cmd Msg )
handleTypedKey key model =
    case model.mode of
        Normal ->
            normalKey key model

        Insert ->
            ( Editor.fieldKey key model, Cmd.none )

        Editing _ _ ->
            ( Editor.fieldKey key model, Cmd.none )

        Command line ->
            commandKey key line model


{-| While a search is on, `n` and `N` move between its matches, and Esc clears it.
Otherwise the keys mean what they always mean.
-}
normalKey : String -> Model -> ( Model, Cmd Msg )
normalKey key model =
    if key == "Escape" && model.results /= Nothing then
        ( { model | results = Nothing }, Cmd.none )

    else if key == "Escape" && model.zoomed /= Nothing then
        ( zoomOut model, Cmd.none )

    else
        normalSearchKey key model


normalSearchKey : String -> Model -> ( Model, Cmd Msg )
normalSearchKey key model =
    case ( model.search, key ) of
        ( Just _, "n" ) ->
            ( Selection.stepToMatch 1 model, Cmd.none )

        ( Just _, "N" ) ->
            ( Selection.stepToMatch -1 model, Cmd.none )

        ( Just _, "Escape" ) ->
            ( { model | search = Nothing, status = "Search cleared" }, Cmd.none )

        _ ->
            normalAction key model


normalAction : String -> Model -> ( Model, Cmd Msg )
normalAction key model =
    let
        ( pending, action ) =
            Vim.normal model.pending key

        base =
            { model | pending = pending }
    in
    case action of
        Nothing ->
            ( base, Cmd.none )

        Just Vim.Undo ->
            undoOrTakeBack base

        Just act ->
            ( runAction act base, Cmd.none )


runAction : Vim.Action -> Model -> Model
runAction action model =
    case action of
        Vim.Move delta ->
            moveCursor delta model

        Vim.Top ->
            moveCursor -(List.length (visible model)) model

        Vim.Bottom ->
            moveCursor (List.length (visible model)) model

        Vim.CycleState ->
            Actions.cycleSelected model

        Vim.ToggleNote ->
            Actions.toggleNote model

        Vim.Undo ->
            History.undo model

        Vim.Redo ->
            History.redo model

        Vim.Delete ->
            Actions.deleteSelected model

        Vim.ToggleFold ->
            case Selection.selectedItem model of
                Just item ->
                    foldItem item model

                Nothing ->
                    { model | status = "Nothing to fold" }

        Vim.Zoom ->
            case Selection.selectedItem model of
                Just item ->
                    zoomInto item model

                Nothing ->
                    { model | status = "Nothing to zoom into" }

        Vim.Paste ->
            Actions.pasteDeleted False model

        Vim.PasteAbove ->
            Actions.pasteDeleted True model

        Vim.Edit ->
            Editor.startEdit TitlePart model

        Vim.EditDescription ->
            Editor.startEdit DescriptionPart model

        Vim.Add Vim.Below ->
            Editor.addBelow model

        Vim.Add Vim.Above ->
            Editor.addAbove model

        Vim.Subtask ->
            Editor.addSubtask model

        Vim.Indent ->
            Actions.shiftSelected Outline.demote "Indented" model

        Vim.Outdent ->
            Actions.shiftSelected Outline.promote "Outdented" model

        Vim.CycleFilter ->
            Actions.cycleFilter model

        Vim.Rest ->
            restPage model

        Vim.OpenCommand ->
            { model | mode = Command "" }

        Vim.OpenSearch ->
            { model | mode = Command "/" }

        Vim.TabIndent ->
            Actions.tabIndent model

        Vim.Help ->
            { model | status = Keys.helpText }


commandKey : String -> String -> Model -> ( Model, Cmd Msg )
commandKey key line model =
    case key of
        "Escape" ->
            ( { model | mode = Normal }, Cmd.none )

        "Enter" ->
            let
                left =
                    { model | mode = Normal }
            in
            case Commands.parse line of
                Commands.Save ->
                    if model.fileName == "" then
                        ( { left | status = "Nothing to save yet: type a thought first" }, Cmd.none )

                    else
                        ( { left | status = "Saved " ++ model.fileName }
                        , Ports.download { name = model.fileName, content = Org.toOrg (Sync.filePreamble model.links (model.items ++ Store.driedItems model.dried) model.preamble) (Sync.fileItems model.links model.items) }
                        )

                Commands.ShowDebug ->
                    ( { left | debug = Loading, status = "Reading the store..." }, Ports.requestDebug () )

                Commands.Jmap ->
                    Syncing.start left

                Commands.Server ->
                    ( ServerScreen.open left, Cmd.none )

                Commands.Append name ->
                    FileActions.appendTo name left

                Commands.Keep name ->
                    FileActions.keepAs name left

                Commands.Rename name ->
                    FileActions.renameFileTo name left

                Commands.Delete ->
                    FileActions.askDelete left

                Commands.Search text ->
                    ( searchFor text left, Cmd.none )

                Commands.Find text ->
                    findAcross text left

                Commands.Archive ->
                    ( { left | status = "Downloaded the archive of the dried thoughts" }
                    , if model.fileName == "" then
                        Cmd.none

                      else
                        Ports.download { name = model.fileName ++ "_archive", content = Archive.text model.zone model.fileName model.dried }
                    )

                Commands.Book ->
                    openBook left

                Commands.Garden setting ->
                    if setting == "list" || setting == "flowers" then
                        ( { left
                            | gardenFlowers = setting == "flowers"
                            , status =
                                "The garden shows "
                                    ++ (if setting == "flowers" then
                                            "flowers"

                                        else
                                            "a plain list"
                                       )
                          }
                        , Ports.saveSetting { name = "garden", value = setting }
                        )

                    else
                        ( { left | status = "Say :garden flowers or :garden list" }, Cmd.none )

                Commands.Suggest setting ->
                    if setting == "on" || setting == "off" then
                        ( { left | suggestOn = setting == "on", status = "Suggestions are " ++ setting }
                        , Ports.saveSetting { name = "suggest", value = setting }
                        )

                    else
                        ( { left | status = "Say :suggest on or :suggest off" }, Cmd.none )

                Commands.Soon ->
                    openSoon left

                Commands.Tag tag ->
                    if tag == "" then
                        ( { left | status = "Which tag? Like :tag home" }, Cmd.none )

                    else
                        ( { left | results = Just { query = "#" ++ tag, hits = Nothing }, status = "Searching the tags..." }, Ports.findTag tag )

                Commands.Refile name ->
                    Refile.refileTo name left

                command ->
                    ( Commands.run command left, Cmd.none )

        _ ->
            -- Typing and Backspace are the command field's own; only Esc and Enter come here.
            ( model, Cmd.none )


{-| The key that was pressed. Ctrl is kept as a prefix, so Ctrl-r can redo.
-}
keyDecoder : Decode.Decoder String
keyDecoder =
    Decode.map2
        (\ctrl key ->
            if ctrl then
                "Ctrl-" ++ key

            else
                key
        )
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "key" Decode.string)


{-| The saved outline that the database sent. If it is for the file being
opened, the newer of it and the file is used. Otherwise it is the outline of
the default file, sent when the page started.
-}
loadedSaved : Decode.Value -> Model -> ( Model, Cmd Msg )
loadedSaved value model =
    case ( model.pendingOpen, Decode.decodeValue Store.storedDecoder value ) of
        ( Just opening, Ok stored ) ->
            if stored.file /= opening.name then
                ( Load.fromStore value model, Cmd.none )

            else if Load.savedIsNewer stored opening.modified then
                let
                    restored =
                        Load.useSaved stored { model | pendingOpen = Nothing }
                in
                ( { restored | status = "Opened the saved copy of " ++ opening.name ++ ", newer than the file" }
                , Cmd.none
                )

            else
                ( model, Task.perform (FileRead stored.dried) (File.toString opening.file) )

        ( Just opening, Err _ ) ->
            ( { model | status = "Could not read the saved copy, opening the file" }
            , Task.perform (FileRead []) (File.toString opening.file)
            )

        ( Nothing, _ ) ->
            ( Load.fromStore value model, Cmd.none )


{-| The name of the file being opened, or the current name when none is.
-}
openedName : Model -> String
openedName model =
    case model.pendingOpen of
        Just opening ->
            opening.name

        Nothing ->
            model.fileName


{-| A thought saved on a page: the page's file name, and the text.
-}
draftDecoder : Decode.Decoder { file : String, text : String }
draftDecoder =
    Decode.map2 (\file text -> { file = file, text = text })
        (Decode.field "file" Decode.string)
        (Decode.field "text" Decode.string)


{-| Keep the list of files up to date with the file being edited. The list
itself comes from the store when the page starts, so that message is left alone.
-}
listFile : Msg -> Model -> Model
listFile msg model =
    case msg of
        FilesLoaded _ ->
            model

        _ ->
            { model | files = Load.addFile model.fileName model.files }
