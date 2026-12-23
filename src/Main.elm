module Main exposing (main, update)

{-| Mental log: an org-mode style outline you drive with vim keys.

    j / k         move down / up
    G / gg        last / first
    o / O         new task below / above, at the same level
    s             new subtask under the selected task
    > / <         indent / outdent the selected task and its subtree
    e / E         edit the title / the description of the selected task
    Enter         TODO, DOING, DONE (a parent sets its whole subtree)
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
import Browser
import Browser.Events
import Dict
import Commands
import Editor
import History
import Http
import Jmap.Client
import Jmap.Task exposing (TaskGet)
import File
import Json.Decode as Decode
import Load
import Model exposing (DebugPanel(..), Filter(..), Mode(..), Model, Msg(..), Part(..), initialModel)
import Org
import Outline
import Ports
import Selection exposing (moveCursor, visible)
import Store
import Sync
import Task
import Time
import Timestamp
import Vim
import View


main : Program () Model Msg
main =
    Browser.document
        { init = \_ -> ( initialModel, Task.perform Tick Time.now )
        , view = \model -> { title = "Mental log", body = [ View.view model ] }
        , update = update
        , subscriptions = subscriptions
        }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onKeyDown (Decode.map KeyPressed keyDecoder)
        , Ports.itemsLoaded ItemsLoaded
        , Ports.debugLoaded DebugLoaded
        , Ports.filesLoaded FilesLoaded
        , Time.every 200 Tick
        ]


{-| Handle a message, and save the outline whenever its items change.
-}
update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    if blockedBySync msg model then
        ( { model | status = "Syncing... edits wait until it is done" }, Cmd.none )

    else
        let
            ( next, cmd ) =
                updateNow msg model
        in
        -- Every thought gets its lasting org id as soon as it exists, whatever made it.
        ( { next | items = Outline.giveIds next.nowMillis next.items }, cmd )


{-| While a sync runs, the file's outline must not change under it, so edits and
file loads wait. Switching files is allowed; the sync then notices and stops.
-}
blockedBySync : Msg -> Model -> Bool
blockedBySync msg model =
    case ( model.syncing, msg ) of
        ( Just _, KeyPressed _ ) ->
            True

        ( Just _, ClickedNew ) ->
            True

        ( Just _, FileChosen _ ) ->
            True

        _ ->
            False


updateNow : Msg -> Model -> ( Model, Cmd Msg )
updateNow msg model =
    let
        ( stepped, cmd ) =
            step msg model

        recorded =
            listFile msg (track msg model stepped)

        next =
            if editsOutline msg then
                { recorded | links = Sync.touch model.clock model.items recorded.items recorded.links }

            else
                recorded
    in
    if needsSave msg model next then
        ( next, Cmd.batch [ cmd, Ports.saveItems (Store.encodeSave next.fileName next.preamble next.items next.links) ] )

    else
        ( next, cmd )


{-| A change to the outline, or to the file name, is saved. A saved copy that
was just read is not: it is already saved.
-}
needsSave : Msg -> Model -> Model -> Bool
needsSave msg before after =
    case msg of
        ItemsLoaded _ ->
            False

        _ ->
            after.items /= before.items || after.links /= before.links || after.fileName /= before.fileName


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

        FileRead _ ->
            History.clear after

        KeyPressed key ->
            if before.mode == Normal && (key == "u" || key == "Ctrl-r") then
                after

            else
                History.recordChange before after

        ClickedNew ->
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
        ItemsLoaded value ->
            loadedSaved value model

        KeyPressed key ->
            handleKey key model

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

        FileRead contents ->
            let
                loaded =
                    Load.fromOrgText contents model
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
            ( { model | clock = Timestamp.fromPosix posix, nowMillis = Time.posixToMillis posix }, Cmd.none )

        SyncFetched result ->
            case result of
                Ok ( session, response ) ->
                    if not (syncingHere model) then
                        ( { model | syncing = Nothing, status = "Sync stopped: you switched files, so nothing was sent" }, Cmd.none )

                    else
                        let
                            plan =
                                Sync.plan { nextId = model.nextId, listId = Jmap.Client.listIdOf model.fileName } model.items model.links response.tasks
                        in
                        if List.isEmpty plan.writes then
                            ( finishSync plan Nothing model, Cmd.none )

                        else
                            ( { model | status = "Sending " ++ String.fromInt (List.length plan.writes) ++ " change(s) to the JMAP stub..." }
                            , Task.attempt (SyncWritten plan) (Jmap.Client.setTasks session plan.writes)
                            )

                Err error ->
                    ( { model | syncing = Nothing, status = "JMAP: " ++ Jmap.Client.describeError error }, Cmd.none )

        SyncWritten plan result ->
            case result of
                Ok written ->
                    if syncingHere model then
                        ( finishSync plan (Just written) model, Cmd.none )

                    else
                        ( { model
                            | syncing = Nothing
                            , status = "Changes were sent, but you switched files before they were recorded. Run :jmap in that file again."
                          }
                        , Cmd.none
                        )

                Err error ->
                    ( { model | syncing = Nothing, status = "JMAP: " ++ Jmap.Client.describeError error ++ " (nothing changed here)" }, Cmd.none )


handleKey : String -> Model -> ( Model, Cmd Msg )
handleKey key model =
    case model.mode of
        Normal ->
            normalKey key model

        Insert ->
            ( Editor.fieldKey key model, Cmd.none )

        Editing _ _ ->
            ( Editor.fieldKey key model, Cmd.none )

        Command line ->
            commandKey key line model


normalKey : String -> Model -> ( Model, Cmd Msg )
normalKey key model =
    let
        ( pending, action ) =
            Vim.normal model.pending key

        base =
            { model | pending = pending }
    in
    case action of
        Nothing ->
            ( base, Cmd.none )

        Just act ->
            ( runAction act base, Cmd.none )


runAction : Vim.Action -> Model -> Model
runAction action model =
    case action of
        Vim.Move delta ->
            moveCursor delta model

        Vim.Top ->
            moveCursor (-(List.length (visible model))) model

        Vim.Bottom ->
            moveCursor (List.length (visible model)) model

        Vim.CycleState ->
            Actions.cycleSelected model

        Vim.Undo ->
            History.undo model

        Vim.Redo ->
            History.redo model

        Vim.Delete ->
            Actions.deleteSelected model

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

        Vim.OpenCommand ->
            { model | mode = Command "" }

        Vim.TabIndent ->
            Actions.tabIndent model

        Vim.Help ->
            { model | status = Commands.helpText }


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
                    ( { left | status = "Saved " ++ model.fileName }
                    , Ports.download { name = model.fileName, content = Org.toOrg (Sync.filePreamble model.links model.items model.preamble) (Sync.fileItems model.links model.items) }
                    )

                Commands.ShowDebug ->
                    ( { left | debug = Loading, status = "Reading the store..." }, Ports.requestDebug () )

                Commands.Jmap ->
                    ( { left | status = "Syncing tasks with the JMAP stub...", syncing = Just model.fileName }
                    , Task.attempt SyncFetched (syncRequest Jmap.Client.stubUrl model.fileName (Dict.values model.links |> List.filterMap .remoteId))
                    )

                command ->
                    ( Commands.run command left, Cmd.none )

        "Backspace" ->
            ( { model | mode = Command (String.dropRight 1 line) }, Cmd.none )

        _ ->
            if String.length key == 1 then
                ( { model | mode = Command (line ++ key) }, Cmd.none )

            else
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
                ( model, Task.perform FileRead (File.toString opening.file) )

        ( Just opening, Err _ ) ->
            ( { model | status = "Could not read the saved copy, opening the file" }
            , Task.perform FileRead (File.toString opening.file)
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


{-| Connect to the server, then read the file's task list, and the tasks it
already links to (which may be in another list). The session goes with the
tasks, so that the writes can be sent to the same account.
-}
syncRequest : String -> String -> List String -> Task.Task Http.Error ( Jmap.Client.Session, TaskGet )
syncRequest base file linkedIds =
    Jmap.Client.connect base
        |> Task.andThen
            (\connected ->
                let
                    session =
                        Jmap.Client.inTaskList (Jmap.Client.listIdOf file) connected

                    linked =
                        if List.isEmpty linkedIds then
                            Task.succeed []

                        else
                            Jmap.Client.getTasksByIds session linkedIds |> Task.map .tasks
                in
                Task.map2
                    (\listed known ->
                        ( session
                        , { listed
                            | tasks = listed.tasks ++ List.filter (\task -> not (List.any (\seen -> seen.id == task.id) listed.tasks)) known
                          }
                        )
                    )
                    (Jmap.Client.getTasks session)
                    linked
            )


{-| Whether the file being edited is the one the running sync started on.
-}
syncingHere : Model -> Bool
syncingHere model =
    model.syncing == Just model.fileName


{-| Apply a sync plan to the model, with the server's answer to its writes if
there were any. The status line says what changed.
-}
finishSync : Sync.Plan -> Maybe Jmap.Client.SetResult -> Model -> Model
finishSync plan written model =
    let
        links =
            case written of
                Just result ->
                    Sync.applyResult plan.creates result plan.links

                Nothing ->
                    plan.links

        sent =
            List.length plan.writes

        refused =
            Maybe.map .refused written |> Maybe.withDefault 0

        note =
            if refused == 0 then
                ""

            else
                ", " ++ String.fromInt refused ++ " refused"
    in
    Selection.moveCursor 0
        { model
            | items = plan.items
            , links = links
            , nextId = plan.nextId
            , syncing = Nothing
            , status =
                "Synced: " ++ String.fromInt sent ++ " sent, " ++ String.fromInt plan.pulled ++ " pulled, " ++ String.fromInt plan.dropped ++ " removed" ++ note
        }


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
