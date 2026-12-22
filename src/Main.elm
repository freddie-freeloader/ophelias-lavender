port module Main exposing (main)

{-| Mental log: an org-mode style outline you drive with vim keys.

    j / k         move down / up
    G / gg        last / first
    o / O         new item below / above, at the same level
    s             new subtask under the selected item
    > / <         indent / outdent the selected item and its subtree
    e             edit the selected item (Enter saves, Esc cancels)
    Enter         toggle done (a parent marks its whole subtree)
    x or dd       delete the item and its subtree (pushed onto a stack)
    p / P         paste the most recently deleted subtree below / above the selected item
    f             cycle filter (all, open, done)
    :clear        remove finished subtrees
    :             command line (Esc cancels)
    ?             key help

Insert mode: Enter adds the item and returns to normal mode, Esc leaves.

-}

import Browser
import Browser.Dom
import Browser.Events
import Flowers.Button as Button
import Flowers.Choice as Choice
import Flowers.Field as Field
import Flowers.TopBar as TopBar
import File exposing (File)
import Html exposing (Html, div, input, kbd, label, li, p, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Org
import Outline exposing (Item)
import Process
import Task
import Vim


{-| Hand the text to the orgize glue; it answers on `orgParsed`.
-}
port parseOrg : String -> Cmd msg


{-| The glue's answer: the headlines of the text that was sent to `parseOrg`.
-}
port orgParsed : (Decode.Value -> msg) -> Sub msg


{-| Ask the page to download a file.
-}
port download : { name : String, content : String } -> Cmd msg


type Filter
    = All
    | Open
    | Done


type Mode
    = Normal
    | Insert
    | Editing Int
    | Command String


type alias Model =
    { items : List Item
    , nextId : Int
    , cursor : Int
    , mode : Mode
    , filter : Filter
    , draft : String
    , insertAt : Int
    , insertLevel : Int
    , pending : Maybe String
    , deleted : List (List Item)
    , status : String
    }


type Msg
    = KeyPressed String
    | DraftChanged String
    | SetFilter Filter
    | ClickedNew
    | Focused (Result Browser.Dom.Error ())
    | FileChosen File
    | FileRead String
    | OrgParsed Decode.Value


main : Program () Model Msg
main =
    Browser.document
        { init = \_ -> ( initialModel, Cmd.none )
        , view = \model -> { title = "Mental log", body = [ view model ] }
        , update = update
        , subscriptions = subscriptions
        }


initialModel : Model
initialModel =
    { items = []
    , nextId = 1
    , cursor = 0
    , mode = Normal
    , filter = All
    , draft = ""
    , insertAt = 0
    , insertLevel = 1
    , pending = Nothing
    , deleted = []
    , status = "Press ? for help"
    }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onKeyDown (Decode.map KeyPressed (Decode.field "key" Decode.string))
        , orgParsed OrgParsed
        ]



-- UPDATE


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        KeyPressed key ->
            handleKey key model

        DraftChanged value ->
            ( { model | draft = value }, Cmd.none )

        SetFilter filter ->
            ( moveCursor 0 { model | filter = filter, cursor = 0 }, Cmd.none )

        ClickedNew ->
            addBelow model

        Focused _ ->
            ( model, Cmd.none )

        FileChosen file ->
            ( { model | status = "Reading " ++ File.name file ++ "..." }
            , Task.perform FileRead (File.toString file)
            )

        FileRead contents ->
            ( model, parseOrg contents )

        OrgParsed value ->
            ( openOrg value model, Cmd.none )


handleKey : String -> Model -> ( Model, Cmd Msg )
handleKey key model =
    case model.mode of
        Normal ->
            normalKey key model

        Insert ->
            insertKey key model

        Editing todoId ->
            editKey key todoId model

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
            runAction act base


runAction : Vim.Action -> Model -> ( Model, Cmd Msg )
runAction action model =
    case action of
        Vim.Move delta ->
            ( moveCursor delta model, Cmd.none )

        Vim.Top ->
            ( moveCursor (-(List.length (visible model))) model, Cmd.none )

        Vim.Bottom ->
            ( moveCursor (List.length (visible model)) model, Cmd.none )

        Vim.Toggle ->
            ( toggleSelected model, Cmd.none )

        Vim.Delete ->
            ( deleteSelected model, Cmd.none )

        Vim.Paste ->
            ( pasteDeleted False model, Cmd.none )

        Vim.PasteAbove ->
            ( pasteDeleted True model, Cmd.none )

        Vim.Edit ->
            startEdit model

        Vim.Add Vim.Below ->
            addBelow model

        Vim.Add Vim.Above ->
            addAbove model

        Vim.Subtask ->
            addSubtask model

        Vim.Indent ->
            ( shiftSelected Outline.demote "Indented" model, Cmd.none )

        Vim.Outdent ->
            ( shiftSelected Outline.promote "Outdented" model, Cmd.none )

        Vim.CycleFilter ->
            let
                next =
                    nextFilter model.filter
            in
            ( moveCursor 0 { model | filter = next, cursor = 0, status = "filter: " ++ filterName next }, Cmd.none )

        Vim.OpenCommand ->
            ( { model | mode = Command "" }, Cmd.none )

        Vim.Help ->
            ( { model | status = helpText }, Cmd.none )



-- ADDING


addBelow : Model -> ( Model, Cmd Msg )
addBelow model =
    case selectedItem model of
        Nothing ->
            startInsert 0 1 model

        Just item ->
            startInsert (Outline.subtreeEnd (fullIndexOf item model) model.items) item.level model


addAbove : Model -> ( Model, Cmd Msg )
addAbove model =
    case selectedItem model of
        Nothing ->
            startInsert 0 1 model

        Just item ->
            startInsert (fullIndexOf item model) item.level model


addSubtask : Model -> ( Model, Cmd Msg )
addSubtask model =
    case selectedItem model of
        Nothing ->
            startInsert 0 1 model

        Just item ->
            startInsert (Outline.subtreeEnd (fullIndexOf item model) model.items) (item.level + 1) model


startInsert : Int -> Int -> Model -> ( Model, Cmd Msg )
startInsert position level model =
    ( { model
        | mode = Insert
        , filter = All
        , draft = ""
        , insertAt = position
        , insertLevel = level
        , status = "-- INSERT -- Enter adds, Esc leaves"
      }
    , focusDraft
    )


insertKey : String -> Model -> ( Model, Cmd Msg )
insertKey key model =
    case key of
        "Escape" ->
            ( leaveInsert model, Cmd.none )

        "Enter" ->
            let
                trimmed =
                    String.trim model.draft

                left =
                    leaveInsert model
            in
            if String.isEmpty trimmed then
                ( left, Cmd.none )

            else
                let
                    newItem =
                        { id = model.nextId, text = trimmed, done = False, level = model.insertLevel }

                    items =
                        Outline.insertAt model.insertAt newItem model.items
                in
                ( selectById newItem.id
                    { left
                        | items = items
                        , nextId = model.nextId + 1
                        , status = "Added: " ++ trimmed
                    }
                , Cmd.none
                )

        _ ->
            ( model, Cmd.none )


leaveInsert : Model -> Model
leaveInsert model =
    moveCursor 0 { model | mode = Normal, draft = "", status = "" }



-- EDITING


startEdit : Model -> ( Model, Cmd Msg )
startEdit model =
    case selectedItem model of
        Nothing ->
            ( { model | status = "Nothing to edit" }, Cmd.none )

        Just item ->
            ( { model
                | mode = Editing item.id
                , draft = item.text
                , status = "-- EDIT -- Enter saves, Esc cancels"
              }
            , focusDraft
            )


editKey : String -> Int -> Model -> ( Model, Cmd Msg )
editKey key todoId model =
    case key of
        "Escape" ->
            ( leaveInsert model, Cmd.none )

        "Enter" ->
            let
                trimmed =
                    String.trim model.draft

                renamed item =
                    if item.id == todoId then
                        { item | text = trimmed }

                    else
                        item

                left =
                    leaveInsert model
            in
            if String.isEmpty trimmed then
                ( { left | status = "Edit cancelled: text was empty" }, Cmd.none )

            else
                ( { left | items = List.map renamed model.items, status = "Saved" }, Cmd.none )

        _ ->
            ( model, Cmd.none )


{-| Focus the draft input once it has been rendered.
-}
focusDraft : Cmd Msg
focusDraft =
    Process.sleep 10
        |> Task.andThen (\_ -> Browser.Dom.focus "draft")
        |> Task.attempt Focused



-- TODO OPERATIONS


toggleSelected : Model -> Model
toggleSelected model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing here yet. Press o to add one." }

        Just item ->
            selectById item.id
                { model
                    | items = Outline.toggle (fullIndexOf item model) model.items
                    , status = if item.done then "Reopened: " ++ item.text else "Done: " ++ item.text
                }


deleteSelected : Model -> Model
deleteSelected model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing to delete" }

        Just item ->
            let
                index =
                    fullIndexOf item model

                block =
                    Outline.subtree index model.items

                items =
                    Outline.deleteSubtree index model.items

                extra =
                    if List.length block > 1 then
                        " (and " ++ String.fromInt (List.length block - 1) ++ " inside)"

                    else
                        ""
            in
            moveCursor 0
                { model
                    | items = items
                    , deleted = block :: model.deleted
                    , status = "Deleted: " ++ item.text ++ extra ++ " (p/P pastes it back)"
                }


{-| Paste the most recently deleted subtree at the same level as the selected item,
either below its whole subtree (`p`) or directly above it (`P`).
Pops it off the stack, so each paste brings back the next one.
-}
pasteDeleted : Bool -> Model -> Model
pasteDeleted above model =
    case model.deleted of
        [] ->
            { model | status = "Nothing to paste" }

        block :: rest ->
            let
                ( position, level ) =
                    case selectedItem model of
                        Nothing ->
                            ( 0, 1 )

                        Just item ->
                            if above then
                                ( fullIndexOf item model, item.level )

                            else
                                ( Outline.subtreeEnd (fullIndexOf item model) model.items, item.level )

                moved =
                    Outline.rebase level block

                items =
                    List.take position model.items ++ moved ++ List.drop position model.items

                pasted =
                    { model | items = items, deleted = rest, filter = All }
            in
            case moved of
                root :: _ ->
                    selectById root.id { pasted | status = "Pasted: " ++ root.text }

                [] ->
                    pasted


shiftSelected : (Int -> List Item -> List Item) -> String -> Model -> Model
shiftSelected change label model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing selected" }

        Just item ->
            let
                items =
                    change (fullIndexOf item model) model.items
            in
            if items == model.items then
                { model | status = "No further " ++ String.toLower label ++ " possible here" }

            else
                selectById item.id { model | items = items, status = label ++ ": " ++ item.text }


{-| Remove finished subtrees: an item goes when it and everything under it is done.
-}
clearDone : List Item -> List Item
clearDone items =
    clearFrom 0 items


clearFrom : Int -> List Item -> List Item
clearFrom index items =
    case List.drop index items of
        [] ->
            items

        first :: _ ->
            let
                block =
                    List.take (Outline.subtreeEnd index items - index) (List.drop index items)
            in
            if first.done && List.all .done block then
                clearFrom index (Outline.deleteSubtree index items)

            else
                clearFrom (index + 1) items



-- CURSOR AND SELECTION


visible : Model -> List Item
visible model =
    Outline.visibleBy (matchesFilter model.filter) model.items


matchesFilter : Filter -> Item -> Bool
matchesFilter filter item =
    case filter of
        All ->
            True

        Open ->
            not item.done

        Done ->
            item.done


selectedItem : Model -> Maybe Item
selectedItem model =
    visible model
        |> List.drop model.cursor
        |> List.head


{-| Index of an item in the full outline, which is what the Outline functions take.
-}
fullIndexOf : Item -> Model -> Int
fullIndexOf item model =
    indexWhere (\x -> x.id == item.id) model.items


{-| Move the cursor onto an item by id, if it is visible.
-}
selectById : Int -> Model -> Model
selectById id model =
    let
        position =
            indexWhere (\x -> x.id == id) (visible model)
    in
    if position < 0 then
        moveCursor 0 model

    else
        { model | cursor = position }


{-| Move the cursor by a delta, keeping it inside the visible list.
-}
moveCursor : Int -> Model -> Model
moveCursor delta model =
    let
        lastIndex =
            max 0 (List.length (visible model) - 1)
    in
    { model | cursor = max 0 (min lastIndex (model.cursor + delta)) }


indexWhere : (Item -> Bool) -> List Item -> Int
indexWhere predicate items =
    indexHelp 0 predicate items


indexHelp : Int -> (Item -> Bool) -> List Item -> Int
indexHelp i predicate items =
    case items of
        [] ->
            -1

        first :: rest ->
            if predicate first then
                i

            else
                indexHelp (i + 1) predicate rest


nextFilter : Filter -> Filter
nextFilter filter =
    case filter of
        All ->
            Open

        Open ->
            Done

        Done ->
            All


filterName : Filter -> String
filterName filter =
    case filter of
        All ->
            "all"

        Open ->
            "open"

        Done ->
            "done"


helpText : String
helpText =
    "j/k move  o/O add  s subtask  > < indent  e edit  Enter done  x delete  p/P paste  f filter  : command"



-- COMMANDS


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
            if String.trim line == "w" then
                ( { left | status = "Saved mental-log.org" }
                , download { name = "mental-log.org", content = Org.toOrg model.items }
                )

            else
                ( runCommand (String.trim line) left, Cmd.none )

        "Backspace" ->
            ( { model | mode = Command (String.dropRight 1 line) }, Cmd.none )

        _ ->
            if String.length key == 1 then
                ( { model | mode = Command (line ++ key) }, Cmd.none )

            else
                ( model, Cmd.none )


runCommand : String -> Model -> Model
runCommand line model =
    case line of
        "" ->
            model

        "q" ->
            { model | status = "Nothing to quit here. Close the tab when you're done." }

        "clear" ->
            let
                cleaned =
                    clearDone model.items

                cleared =
                    List.length model.items - List.length cleaned
            in
            moveCursor 0
                { model
                    | items = cleaned
                    , status = "Cleared " ++ String.fromInt cleared ++ " finished item(s)"
                }

        "help" ->
            { model | status = helpText }

        _ ->
            { model | status = "Unknown command: :" ++ line }



-- IMPORT


{-| Replace the outline with the headlines the glue read.
-}
openOrg : Decode.Value -> Model -> Model
openOrg value model =
    case Decode.decodeValue Org.headlinesDecoder value of
        Ok headlines ->
            let
                ( items, nextId ) =
                    Org.toItems model.nextId headlines
            in
            moveCursor 0
                { model
                    | items = items
                    , nextId = nextId
                    , cursor = 0
                    , filter = All
                    , status = "Opened " ++ String.fromInt (List.length items) ++ " item(s)"
                }

        Err _ ->
            { model | status = "Could not read that org file" }



-- VIEW


view : Model -> Html Msg
view model =
    div [ Attr.class "app" ]
        [ TopBar.view []
            [ div [ Attr.class "brand" ]
                [ div [ Attr.class "brand-copy" ]
                    [ span [ Attr.class "brand-kicker" ] [ text "Ophelia's" ]
                    , span [ Attr.class "brand-title" ] [ text "Mental log" ]
                    ]
                ]
            ]
        , Html.main_ [ Attr.class "todo-panel" ]
            [ div [ Attr.class "toolbar" ]
                [ Button.view Button.Primary [ Events.onClick ClickedNew ] [ text "New item" ]
                , label [ Attr.class "btn btn-plain file-pick" ]
                    [ text "Open .org"
                    , input
                        [ Attr.type_ "file"
                        , Attr.accept ".org"
                        , Attr.class "file-input"
                        , Events.on "change" (Decode.map FileChosen (Decode.at [ "target", "files", "0" ] File.decoder))
                        ]
                        []
                    ]
                , filterChoices model
                ]
            , viewList model
            , statusBar model
            , hints
            ]
        ]


filterChoices : Model -> Html Msg
filterChoices model =
    div [ Attr.class "choices" ]
        [ Choice.view { label = "All", pressed = model.filter == All, onPress = SetFilter All }
        , Choice.view { label = "Open", pressed = model.filter == Open, onPress = SetFilter Open }
        , Choice.view { label = "Done", pressed = model.filter == Done, onPress = SetFilter Done }
        ]


viewList : Model -> Html Msg
viewList model =
    let
        items =
            visible model

        rows =
            List.indexedMap (rowFor model) items

        withInput =
            case model.mode of
                Insert ->
                    List.take model.insertAt rows ++ [ inputRow model ] ++ List.drop model.insertAt rows

                _ ->
                    rows
    in
    if List.isEmpty withInput then
        p [ Attr.class "empty" ] [ text "Nothing here yet. Press o to add an item." ]

    else
        ul [ Attr.class "todo-list" ] withInput


{-| The row for an item: the input itself while that item is being edited.
-}
rowFor : Model -> Int -> Item -> Html Msg
rowFor model index item =
    case model.mode of
        Editing todoId ->
            if todoId == item.id then
                inputRow model

            else
                todoRow model index item

        _ ->
            todoRow model index item


todoRow : Model -> Int -> Item -> Html Msg
todoRow model index item =
    li
        [ Attr.classList
            [ ( "todo-item", True )
            , ( "is-cursor", index == model.cursor && model.mode /= Insert )
            , ( "is-done", item.done )
            ]
        , Attr.style "padding-left" (indent item.level)
        ]
        [ span [ Attr.class "todo-stars" ] [ text (String.repeat item.level "*") ]
        , span [ Attr.class "todo-mark" ] [ text (if item.done then "DONE" else "TODO") ]
        , progressBadge model item
        , span [ Attr.class "todo-text" ] [ text item.text ]
        ]


indent : Int -> String
indent level =
    String.fromFloat (toFloat (level - 1) * 1.5) ++ "rem"


progressBadge : Model -> Item -> Html Msg
progressBadge model item =
    case Outline.progress (fullIndexOf item model) model.items of
        Nothing ->
            text ""

        Just ( done, total ) ->
            span [ Attr.class "todo-progress" ]
                [ text ("[" ++ String.fromInt done ++ "/" ++ String.fromInt total ++ "]") ]


inputRow : Model -> Html Msg
inputRow model =
    li
        [ Attr.class "todo-item todo-input"
        , Attr.style "padding-left" (indent (max 1 (inputLevel model)))
        ]
        [ Field.input
            [ Attr.id "draft"
            , Attr.value model.draft
            , Attr.placeholder "What needs doing?"
            , Attr.autocomplete False
            , Events.onInput DraftChanged
            ]
        ]


{-| The level the input row is drawn at: the new level while adding, the item's own level while editing.
-}
inputLevel : Model -> Int
inputLevel model =
    case model.mode of
        Editing todoId ->
            case List.filter (\x -> x.id == todoId) model.items of
                item :: _ ->
                    item.level

                [] ->
                    1

        _ ->
            model.insertLevel


statusBar : Model -> Html Msg
statusBar model =
    let
        ( label, detail ) =
            case model.mode of
                Normal ->
                    ( "NORMAL", model.status )

                Insert ->
                    ( "INSERT", model.status )

                Editing _ ->
                    ( "EDIT", model.status )

                Command line ->
                    ( "COMMAND", ":" ++ line )
    in
    div [ Attr.class "statusbar" ]
        [ span [ Attr.class "mode-pill" ] [ text label ]
        , span [ Attr.class "status-text" ] [ text detail ]
        ]


hints : Html msg
hints =
    p [ Attr.class "hints" ]
        [ hint "j k" "move"
        , hint "o O" "add"
        , hint "s" "subtask"
        , hint "> <" "indent"
        , hint "Enter" "done"
        , hint "x" "delete"
        , hint "p P" "paste"
        , hint "e" "edit"
        , hint "f" "filter"
        , hint ":" "command"
        ]


hint : String -> String -> Html msg
hint key label =
    span [ Attr.class "hint" ] [ kbd [] [ text key ], text (" " ++ label) ]
