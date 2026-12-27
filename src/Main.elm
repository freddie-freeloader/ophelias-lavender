module Main exposing (main, update)

{-| Mental log: a quiet page for whatever is on your mind, and an org-mode outline
behind it.

This module only wires the pieces together. A message goes through these, in order:

1.  `update` and `updateShown`: a screen that is open, or a sync that runs, may hold it back.
2.  `step`: what the message does, mostly in the module of its room.
3.  `Aftermath`: undo history, tags and links, lasting ids, the save, and the caret.

`CONTRIBUTING.md` says where everything lives. The keys are listed in `Keys`.

-}

import Actions
import Aftermath
import Arrive
import BookRoom
import Browser
import Browser.Events
import Buffer
import Complete
import Connecting
import Drafts
import Dry
import Editor
import File
import FileActions
import Finding
import FolderRoom
import GardenRoom
import History
import Json.Decode as Decode
import Keyboard
import MailScreen
import MailboxScreen
import Model exposing (DebugPanel(..), Mode(..), Model, Msg(..), Part(..), Show(..), initialModel)
import MsgKind
import Notes
import Opening
import Outline
import Ports
import ReadBack
import Refile
import Resting
import Rooms
import Selection exposing (moveCursor)
import ServerScreen
import Set
import SharedGarden
import Store
import Syncing
import Task
import Thumb
import Time
import Trail
import View


type alias Flags =
    { garden : String
    , suggest : String
    , notNow : String
    , side : String
    , jmap : String
    , jmapUser : String
    , jmapAuth : String
    , width : Int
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
                        , wide = isWide flags.width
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
        [ Browser.Events.onKeyDown (Decode.map KeyPressed Keyboard.decoder)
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
        , Browser.Events.onResize (\width _ -> Resized width)
        , Time.every 200 Tick
        ]


{-| Handle a message, and save the outline whenever its items change.
-}
update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    if model.thread /= Nothing && MsgKind.isKey msg then
        -- The keys wait while a thread is open; Esc closes it.
        ( if msg == KeyPressed "Escape" then
            { model | thread = Nothing }

          else
            model
        , Cmd.none
        )

    else if model.soon /= Nothing && MsgKind.isKey msg then
        ( if msg == KeyPressed "Escape" then
            { model | soon = Nothing }

          else
            model
        , Cmd.none
        )

    else if model.mailbox.open && MsgKind.isKey msg then
        ( if msg == KeyPressed "Escape" then
            MailboxScreen.escape model

          else
            model
        , Cmd.none
        )

    else if model.menuOpen && MsgKind.isKey msg then
        -- The keys wait while the menu is open; only Esc closes it.
        ( { model | menuOpen = msg /= KeyPressed "Escape" }, Cmd.none )

    else if MsgKind.leavesMenu msg then
        updateShown msg { model | menuOpen = False }

    else
        updateShown msg model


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
    if MsgKind.isWriting model && MsgKind.leavesThought msg then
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


{-| One message, and what follows each one.
-}
applyMsg : Msg -> Model -> ( Model, Cmd Msg )
applyMsg msg model =
    step msg model
        |> Aftermath.record msg model
        |> Aftermath.tidy msg model


{-| What each message does. A branch that needs more than a few lines belongs in the
module of its room.
-}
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
            MailboxScreen.arrived value model
                |> Maybe.withDefault (itemsLoaded value model)

        -- After a move to another file, the way back is the one `u` takes.
        Thumb Model.Undo ->
            let
                ( undone, cmd ) =
                    FileActions.undoOrTakeBack model
            in
            ( { undone | thumb = Nothing, thumbDone = Nothing }, cmd )

        Thumb action ->
            ( Thumb.act action model, Cmd.none )

        GiveDay id day ->
            ( History.recordChange model (Thumb.giveDay id day model), Cmd.none )

        ComeBack id cookie ->
            ( History.recordChange model (Thumb.giveAgain id cookie model), Cmd.none )

        MoveToFile name ->
            Refile.refileTo name { model | thumb = Nothing, thumbDone = Nothing }

        ShowMenu open ->
            ( { model | menuOpen = open, thumb = Nothing, thumbDone = Nothing }, Cmd.none )

        FoldClicked id ->
            ( onItem Actions.foldItem id model, Cmd.none )

        ZoomClicked id ->
            ( onItem Actions.zoomInto id model, Cmd.none )

        ClearZoom ->
            ( Actions.zoomOut model, Cmd.none )

        OpenFlower id ->
            Trail.openFlower id { model | readingNote = Nothing }

        ConnectThought itemId otherId ->
            ( Connecting.connectThought itemId otherId model, Cmd.none )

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
            -- The side is folded while a mail is beside the file, so opening it makes room.
            ( { model | sideFolded = folded }
                |> (if folded then
                        identity

                    else
                        foldLetter
                   )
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
            ( Connecting.connectNote itemId noteId model, Cmd.none )

        MailSearch query ->
            MailScreen.search query model

        MailAsk query ->
            MailScreen.ask query model

        MailFound query result ->
            ( MailScreen.found query result model, Cmd.none )

        ConnectMail itemId mail ->
            ( MailScreen.connect itemId mail model, Cmd.none )

        ReadMail link ->
            MailScreen.open link model

        MailOpened messageId result ->
            ( MailScreen.opened messageId result model, Cmd.none )

        ToggleMail orgId link ->
            MailScreen.toggle orgId link model

        MailUnfolded orgId messageId result ->
            ( MailScreen.unfolded orgId messageId result model, Cmd.none )

        ShowAllOfMail orgId link ->
            ( MailScreen.showAll orgId link model, Cmd.none )

        ToggleSearch orgId link ->
            MailScreen.toggleSearch orgId link model

        OlderInSearch orgId link ->
            MailScreen.older orgId link model

        SearchCame orgId query limit result ->
            ( MailScreen.searched orgId query limit result model, Cmd.none )

        ConnectSearch itemId query ->
            ( MailScreen.keepSearch itemId query model, Cmd.none )

        CloseMails ->
            ( foldLetter model, Cmd.none )

        WriteUnder orgId ->
            ( withThought orgId (\item -> Selection.selectById item.id >> Editor.addSubtask) model, Cmd.none )

        MakeToDo orgId ->
            ( History.recordChange model (withThought orgId (\item now -> { now | items = Outline.setKeyword (Dry.indexOf item.id now.items) Outline.Todo now.items, status = "It is something to do now" }) model), Cmd.none )

        Resized width ->
            ( { model | wide = isWide width }, Cmd.none )

        Mailbox action ->
            MailboxScreen.act action model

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
            Refile.putFlowerIn raw model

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
            BookRoom.leave model

        TurnTo month ->
            ( { model | bookMonth = Just month }, Cmd.none )

        LeaveRoom ->
            Resting.leave model

        LookBack ->
            Resting.lookBack model

        TurnToDay day ->
            ( { model | turnedTo = Just day }, Cmd.none )

        WriteOn name ->
            Resting.writeOn name model

        OpenPage name ->
            Resting.openPage name model

        OpenBook ->
            BookRoom.open model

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
            BookRoom.openShelved file stamp model

        GoToFiles ->
            ( Resting.goToFiles model, Cmd.none )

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
                FileActions.undoOrTakeBack model

        PlantBatch stamp ->
            ( History.recordChange model (BookRoom.plant stamp model), Cmd.none )

        FoldBatch stamp ->
            ( BookRoom.foldBatch stamp model, Cmd.none )

        ForgetAsk stamp ->
            ( { model | forgetting = Just stamp }, Cmd.none )

        ForgetNo ->
            ( { model | forgetting = Nothing }, Cmd.none )

        ForgetYes stamp ->
            ( BookRoom.forget stamp model, Cmd.none )

        ChoosePick itemId name orgId ->
            ( Connecting.choosePick itemId name orgId model, Cmd.none )

        KeepPick itemId name ->
            ( Connecting.keepPick itemId name model, Cmd.none )

        SearchResults value ->
            Finding.resultsFound value model

        OpenHit file id ->
            Finding.openHit file id model

        CloseResults ->
            ( { model | results = Nothing }, Cmd.none )

        OpenThread tag ->
            Finding.openThread tag model

        ThreadFound value ->
            Finding.threadFound value model

        ChooseInThread chosen ->
            ( Finding.chooseInThread chosen model, Cmd.none )

        CloseThread ->
            ( Finding.closeThread model, Cmd.none )

        OpenSoon ->
            Finding.openSoon model

        SoonFound value ->
            Finding.soonFound value model

        CloseSoon ->
            ( { model | soon = Nothing }, Cmd.none )

        GoToThought hit ->
            Finding.goToThought hit { model | thread = Nothing, soon = Nothing }

        BringThought file id ->
            Finding.bringThought file id model

        UndoBring ->
            Finding.undoBring model

        ClickedDone ->
            case model.mode of
                Insert ->
                    ( Resting.rest (Editor.submitField model), Cmd.none )

                _ ->
                    ( Resting.rest model, Cmd.none )

        KeepWriting ->
            Resting.keepWriting model

        StartAddToFile ->
            ( { model | picking = True, pickedFile = "" }, Cmd.none )

        PickFile name ->
            ( { model | pickedFile = name }, Cmd.none )

        CancelAddToFile ->
            ( MailboxScreen.stopChoosing { model | picking = False, pickedFile = "" }, Cmd.none )

        AddPageTo raw ->
            FileActions.addPageTo raw model

        KeyPressed key ->
            Keyboard.press key model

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
            ( { model | gardenOpen = False }, Cmd.none )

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
            Opening.fileChosen file model

        FileRead dried contents ->
            ( Opening.fileRead dried contents model, Cmd.none )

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
            Opening.selectFile name model

        Tick posix ->
            Drafts.tick posix model

        FieldTyped text at ->
            ( Drafts.typed text at model, Cmd.none )

        DraftLoaded value ->
            Drafts.loaded value model

        GotZone zone ->
            ( { model | zone = zone }, Cmd.none )

        SyncFetched result ->
            Syncing.fetched result model

        SyncWritten plan result ->
            ( Syncing.written plan result model, Cmd.none )


{-| A stored file has arrived, for whatever asked for it.
-}
itemsLoaded : Decode.Value -> Model -> ( Model, Cmd Msg )
itemsLoaded value model =
    case ( model.pendingRefile, model.pendingMerge ) of
        ( Nothing, Nothing ) ->
            case model.pendingBring of
                Just ( source, id ) ->
                    Refile.finishBring source id value model

                Nothing ->
                    Opening.itemsArrived value model

        ( Just ( target, id ), _ ) ->
            Refile.finishRefile target id value model

        ( Nothing, Just target ) ->
            FileActions.finishMerge target value model


{-| Room for the file and a mail side by side.
-}
isWide : Int -> Bool
isWide width =
    width >= 1100


{-| Fold the mail beside the file away. Those under their lines on a narrow screen stay.
-}
foldLetter : Model -> Model
foldLetter model =
    let
        mail =
            model.mail
    in
    if MailScreen.isBeside model then
        { model | mail = { mail | unfolded = [] } }

    else
        model


withThought : String -> (Outline.Item -> Model -> Model) -> Model -> Model
withThought orgId change model =
    case List.filter (.orgId >> (==) orgId) model.items of
        item :: _ ->
            change item model

        [] ->
            model


onItem : (Outline.Item -> Model -> Model) -> Int -> Model -> Model
onItem change id model =
    Trail.itemById id model
        |> Maybe.map (\item -> change item model)
        |> Maybe.withDefault model
