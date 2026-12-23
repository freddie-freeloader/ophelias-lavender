module Main exposing (main)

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
import Commands
import Editor
import History
import Jmap.Client
import File
import Json.Decode as Decode
import Load
import Model exposing (DebugPanel(..), Filter(..), Mode(..), Model, Msg(..), Part(..), initialModel)
import Org
import Outline
import Ports
import Selection exposing (moveCursor, visible)
import Store
import Task
import Time
import Vim
import View


main : Program () Model Msg
main =
    Browser.document
        { init = \_ -> ( initialModel, Cmd.none )
        , view = \model -> { title = "Mental log", body = [ View.view model ] }
        , update = update
        , subscriptions = subscriptions
        }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onKeyDown (Decode.map KeyPressed keyDecoder)
        , Ports.orgParsed OrgParsed
        , Ports.itemsLoaded ItemsLoaded
        , Ports.debugLoaded DebugLoaded
        ]


{-| Handle a message, and save the outline whenever its items change.
-}
update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    let
        ( stepped, cmd ) =
            step msg model

        next =
            track msg model stepped
    in
    if needsSave msg model next then
        ( next, Cmd.batch [ cmd, Ports.saveItems (Store.encodeSave next.fileName next.items) ] )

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
            after.items /= before.items || after.fileName /= before.fileName


{-| Keep the undo history: a change to the outline is recorded, an undo or redo
is not (it is the history itself), and a loaded file starts a new history.
-}
track : Msg -> Model -> Model -> Model
track msg before after =
    case msg of
        ItemsLoaded _ ->
            History.clear after

        OrgParsed _ ->
            History.clear after

        KeyPressed key ->
            if before.mode == Normal && (key == "u" || key == "Ctrl-r") then
                after

            else
                recordIfChanged before after

        ClickedNew ->
            recordIfChanged before after

        JmapFetched _ ->
            recordIfChanged before after

        _ ->
            after


recordIfChanged : Model -> Model -> Model
recordIfChanged before after =
    if after.items == before.items then
        after

    else
        History.record before after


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
            ( model, Ports.parseOrg contents )

        OrgParsed value ->
            let
                loaded =
                    Load.fromOrg value model
            in
            ( { loaded
                | fileName = openedName model
                , pendingOpen = Nothing
              }
            , Cmd.none
            )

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

        JmapFetched result ->
            case result of
                Ok response ->
                    ( Load.fromJmap response model, Cmd.none )

                Err error ->
                    ( { model | status = "JMAP: " ++ Jmap.Client.describeError error }, Cmd.none )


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
                    , Ports.download { name = model.fileName, content = Org.toOrg model.items }
                    )

                Commands.ShowDebug ->
                    ( { left | debug = Loading, status = "Reading the store..." }, Ports.requestDebug () )

                Commands.Jmap ->
                    ( { left | status = "Fetching tasks from the JMAP stub..." }
                    , Task.attempt JmapFetched (Jmap.Client.fetchTasks Jmap.Client.stubUrl)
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
