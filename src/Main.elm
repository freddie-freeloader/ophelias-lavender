module Main exposing (main)

{-| Mental log: a todo list you drive with vim keys.

    j / k         move down / up
    G / gg        last / first
    o / O         new todo below / above (Enter adds and returns to normal mode)
    e             edit the selected todo (Enter saves, Esc cancels)
    x or Space    toggle done
    dd            delete
    f             cycle filter (all, open, done)
    :clear        remove done todos
    :             command line (Esc cancels)

-}

import Browser
import Browser.Dom
import Browser.Events
import Flowers.Button as Button
import Flowers.Choice as Choice
import Flowers.Field as Field
import Flowers.TopBar as TopBar
import Html exposing (Html, div, kbd, li, p, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Process
import Task
import Vim


type alias Todo =
    { id : Int
    , text : String
    , done : Bool
    }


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
    { todos : List Todo
    , nextId : Int
    , cursor : Int
    , mode : Mode
    , filter : Filter
    , draft : String
    , anchor : Maybe Int
    , pending : Maybe String
    , status : String
    }


type Msg
    = KeyPressed String
    | DraftChanged String
    | SetFilter Filter
    | ClickedNew
    | Focused (Result Browser.Dom.Error ())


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
    { todos = []
    , nextId = 1
    , cursor = 0
    , mode = Normal
    , filter = All
    , draft = ""
    , anchor = Nothing
    , pending = Nothing
    , status = "Press ? for help"
    }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Browser.Events.onKeyDown (Decode.map KeyPressed (Decode.field "key" Decode.string))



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
            startInsert (selectedId model) model

        Focused _ ->
            ( model, Cmd.none )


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

        Vim.Edit ->
            startEdit model

        Vim.Add Vim.Below ->
            startInsert (selectedId model) model

        Vim.Add Vim.Above ->
            startInsert (aboveId model) model

        Vim.CycleFilter ->
            ( moveCursor 0 { model | filter = nextFilter model.filter, cursor = 0, status = "filter: " ++ filterName (nextFilter model.filter) }, Cmd.none )

        Vim.OpenCommand ->
            ( { model | mode = Command "" }, Cmd.none )

        Vim.Help ->
            ( { model | status = helpText }, Cmd.none )


startInsert : Maybe Int -> Model -> ( Model, Cmd Msg )
startInsert anchor model =
    ( { model
        | mode = Insert
        , filter = All
        , draft = ""
        , anchor = anchor
        , status = "-- INSERT -- Enter adds, Esc leaves"
      }
    , focusDraft
    )


startEdit : Model -> ( Model, Cmd Msg )
startEdit model =
    case selected model of
        Nothing ->
            ( { model | status = "Nothing to edit" }, Cmd.none )

        Just todo ->
            ( { model
                | mode = Editing todo.id
                , draft = todo.text
                , status = "-- EDIT -- Enter saves, Esc cancels"
              }
            , focusDraft
            )


{-| Focus the draft input once it has been rendered.
-}
focusDraft : Cmd Msg
focusDraft =
    Process.sleep 10
        |> Task.andThen (\_ -> Browser.Dom.focus "draft")
        |> Task.attempt Focused


editKey : String -> Int -> Model -> ( Model, Cmd Msg )
editKey key todoId model =
    case key of
        "Escape" ->
            ( leaveInsert model, Cmd.none )

        "Enter" ->
            let
                trimmed =
                    String.trim model.draft

                renamed t =
                    if t.id == todoId then
                        { t | text = trimmed }

                    else
                        t
            in
            let
                left =
                    leaveInsert model
            in
            if String.isEmpty trimmed then
                ( { left | status = "Edit cancelled: text was empty" }, Cmd.none )

            else
                ( { left | todos = List.map renamed model.todos, status = "Saved" }, Cmd.none )

        _ ->
            ( model, Cmd.none )


insertKey : String -> Model -> ( Model, Cmd Msg )
insertKey key model =
    case key of
        "Escape" ->
            ( leaveInsert model, Cmd.none )

        "Enter" ->
            let
                trimmed =
                    String.trim model.draft
            in
            if String.isEmpty trimmed then
                ( leaveInsert model, Cmd.none )

            else
                let
                    newTodo =
                        { id = model.nextId, text = trimmed, done = False }

                    todos =
                        insertTodo model.anchor newTodo model.todos
                in
                let
                    left =
                        leaveInsert model
                in
                ( { left
                    | todos = todos
                    , nextId = model.nextId + 1
                    , cursor = indexOfId newTodo.id todos
                    , status = "Added: " ++ trimmed
                  }
                , Cmd.none
                )

        _ ->
            ( model, Cmd.none )


leaveInsert : Model -> Model
leaveInsert model =
    moveCursor 0 { model | mode = Normal, draft = "", status = "" }


commandKey : String -> String -> Model -> ( Model, Cmd Msg )
commandKey key line model =
    case key of
        "Escape" ->
            ( { model | mode = Normal }, Cmd.none )

        "Enter" ->
            ( runCommand (String.trim line) { model | mode = Normal }, Cmd.none )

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

        "w" ->
            { model | status = "Nothing to save yet: todos live in memory." }

        "q" ->
            { model | status = "Nothing to quit here. Close the tab when you're done." }

        "clear" ->
            let
                cleared =
                    List.length (List.filter .done model.todos)
            in
            moveCursor 0
                { model
                    | todos = List.filter (\t -> not t.done) model.todos
                    , status = "Cleared " ++ String.fromInt cleared ++ " done"
                }

        "help" ->
            { model | status = helpText }

        _ ->
            { model | status = "Unknown command: :" ++ line }



-- TODO OPERATIONS


toggleSelected : Model -> Model
toggleSelected model =
    case selected model of
        Nothing ->
            { model | status = "Nothing here yet. Press o to add one." }

        Just todo ->
            let
                flip t =
                    if t.id == todo.id then
                        { t | done = not t.done }

                    else
                        t
            in
            moveCursor 0
                { model
                    | todos = List.map flip model.todos
                    , status = if todo.done then "Reopened: " ++ todo.text else "Done: " ++ todo.text
                }


deleteSelected : Model -> Model
deleteSelected model =
    case selected model of
        Nothing ->
            { model | status = "Nothing to delete" }

        Just todo ->
            moveCursor 0
                { model
                    | todos = List.filter (\t -> t.id /= todo.id) model.todos
                    , status = "Deleted: " ++ todo.text
                }



-- HELPERS


visible : Model -> List Todo
visible model =
    case model.filter of
        All ->
            model.todos

        Open ->
            List.filter (\t -> not t.done) model.todos

        Done ->
            List.filter .done model.todos


selected : Model -> Maybe Todo
selected model =
    visible model
        |> List.drop model.cursor
        |> List.head


selectedId : Model -> Maybe Int
selectedId model =
    Maybe.map .id (selected model)


aboveId : Model -> Maybe Int
aboveId model =
    if model.cursor <= 0 then
        Nothing

    else
        visible model
            |> List.drop (model.cursor - 1)
            |> List.head
            |> Maybe.map .id


{-| Move the cursor by a delta, keeping it inside the visible list.
-}
moveCursor : Int -> Model -> Model
moveCursor delta model =
    let
        lastIndex =
            max 0 (List.length (visible model) - 1)
    in
    { model | cursor = max 0 (min lastIndex (model.cursor + delta)) }


insertTodo : Maybe Int -> Todo -> List Todo -> List Todo
insertTodo anchor todo todos =
    case anchor of
        Nothing ->
            todo :: todos

        Just anchorId ->
            insertAfter anchorId todo todos


insertAfter : Int -> Todo -> List Todo -> List Todo
insertAfter anchorId todo todos =
    case todos of
        [] ->
            [ todo ]

        first :: rest ->
            if first.id == anchorId then
                first :: todo :: rest

            else
                first :: insertAfter anchorId todo rest


indexOfId : Int -> List Todo -> Int
indexOfId targetId todos =
    indexHelp 0 targetId todos


indexHelp : Int -> Int -> List Todo -> Int
indexHelp i targetId todos =
    case todos of
        [] ->
            -1

        first :: rest ->
            if first.id == targetId then
                i

            else
                indexHelp (i + 1) targetId rest


{-| Where the input row sits: right after the anchor todo, or at the top.
-}
insertionIndex : Maybe Int -> List Todo -> Int
insertionIndex anchor todos =
    case anchor of
        Nothing ->
            0

        Just anchorId ->
            max 0 (indexOfId anchorId todos + 1)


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
    "j/k move  o/O add  e edit  x done  dd delete  f filter  : command  ? help"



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
                [ Button.view Button.Primary [ Events.onClick ClickedNew ] [ text "New todo" ]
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
                    let
                        pos =
                            insertionIndex model.anchor items
                    in
                    List.take pos rows ++ [ inputRow model ] ++ List.drop pos rows

                _ ->
                    rows
    in
    if List.isEmpty withInput then
        p [ Attr.class "empty" ] [ text "Nothing here yet. Press o to add a todo." ]

    else
        ul [ Attr.class "todo-list" ] withInput


{-| The row for a todo: the input itself while that todo is being edited.
-}
rowFor : Model -> Int -> Todo -> Html Msg
rowFor model index todo =
    case model.mode of
        Editing todoId ->
            if todoId == todo.id then
                inputRow model

            else
                todoRow model index todo

        _ ->
            todoRow model index todo


todoRow : Model -> Int -> Todo -> Html Msg
todoRow model index todo =
    li
        [ Attr.classList
            [ ( "todo-item", True )
            , ( "is-cursor", index == model.cursor && model.mode /= Insert )
            , ( "is-done", todo.done )
            ]
        ]
        [ span [ Attr.class "todo-mark" ] [ text (if todo.done then "[x]" else "[ ]") ]
        , span [ Attr.class "todo-text" ] [ text todo.text ]
        ]


inputRow : Model -> Html Msg
inputRow model =
    li [ Attr.class "todo-item todo-input" ]
        [ Field.input
            [ Attr.id "draft"
            , Attr.value model.draft
            , Attr.placeholder "What needs doing?"
            , Attr.autocomplete False
            , Events.onInput DraftChanged
            ]
        ]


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
        , hint "x" "done"
        , hint "dd" "delete"
        , hint "f" "filter"
        , hint ":" "command"
        ]


hint : String -> String -> Html msg
hint key label =
    span [ Attr.class "hint" ] [ kbd [] [ text key ], text (" " ++ label) ]
