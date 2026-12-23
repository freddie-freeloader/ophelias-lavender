module View exposing (view)

{-| Drawing the app: toolbar, the outline, the add and edit field, the debug panel, the status line.

@docs view

-}

import DebugView
import Editor
import File
import Flowers.Button as Button
import Flowers.Choice as Choice
import Flowers.TopBar as TopBar
import Html exposing (Html, div, input, kbd, label, li, option, p, select, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Model exposing (Filter(..), Mode(..), Model, Msg(..), Part(..))
import Outline exposing (Item, isDone, keywordName)
import Selection exposing (fullIndexOf, visible)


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
            [ toolbar model
            , viewList model
            , DebugView.view model
            , statusBar model
            , hints
            ]
        ]


toolbar : Model -> Html Msg
toolbar model =
    div [ Attr.class "toolbar" ]
        [ Button.view Button.Primary [ Events.onClick ClickedNew ] [ text "New item" ]
        , Button.view Button.Ghost [ Events.onClick ClickedNewFile ] [ text "New file" ]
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
        , select [ Attr.class "file-select", Attr.value model.fileName, Events.onInput SelectFile ]
            (List.map (fileOption model.fileName) model.files)
        , filterChoices model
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
        rows =
            List.indexedMap (rowFor model) (visible model)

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


{-| The row for an item: the field itself while that item is being edited.
-}
rowFor : Model -> Int -> Item -> Html Msg
rowFor model index item =
    case model.mode of
        Editing todoId _ ->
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
            , ( "is-done", isDone item )
            , ( "is-doing", item.keyword == Outline.Doing )
            ]
        , Attr.style "padding-left" (indent item.level)
        ]
        [ span [ Attr.class "todo-stars" ] [ text (String.repeat item.level "*") ]
        , span [ Attr.class "todo-mark" ] [ text (keywordName item.keyword) ]
        , progressBadge model item
        , div [ Attr.class "todo-body" ]
            (span [ Attr.class "todo-text" ] [ text item.title ] :: descriptionLines item)
        ]


descriptionLines : Item -> List (Html Msg)
descriptionLines item =
    if String.isEmpty item.description then
        []

    else
        [ div [ Attr.class "todo-description" ] [ text item.description ] ]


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
        [ Attr.classList
            [ ( "todo-item", True )
            , ( "todo-input", True )
            , ( "is-normal", not model.fieldInsert )
            ]
        , Attr.style "padding-left" (indent (max 1 (inputLevel model)))
        ]
        [ fieldView model ]


{-| The field's text with its cursor: a bar in insert mode, a block on the character in normal mode.
-}
fieldView : Model -> Html Msg
fieldView model =
    let
        chars =
            model.field.chars

        cursor =
            model.field.cursor

        before =
            String.fromList (List.take cursor chars)

        rest =
            String.fromList (List.drop cursor chars)

        under =
            List.drop cursor chars
                |> List.head
                |> Maybe.map String.fromChar
                |> Maybe.withDefault " "
    in
    if model.fieldInsert then
        div [ Attr.class "vim-field" ]
            [ text before
            , span [ Attr.class "vim-bar" ] []
            , if List.isEmpty chars then
                span [ Attr.class "vim-placeholder" ] [ text (placeholder model) ]

              else
                text rest
            ]

    else
        div [ Attr.class "vim-field" ]
            [ text before
            , span [ Attr.class "vim-block" ] [ text under ]
            , text (String.fromList (List.drop (cursor + 1) chars))
            ]


placeholder : Model -> String
placeholder model =
    case model.mode of
        Editing _ DescriptionPart ->
            "Describe it..."

        _ ->
            "What needs doing?"


{-| The indent the field is drawn at: the new level while adding, the item's own level while editing.
-}
inputLevel : Model -> Int
inputLevel model =
    case model.mode of
        Editing todoId _ ->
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
        ( label_, detail ) =
            case model.mode of
                Normal ->
                    ( "NORMAL", model.status )

                Command line ->
                    ( "COMMAND", ":" ++ line )

                _ ->
                    ( Editor.modeLabel model, model.status )
    in
    div [ Attr.class "statusbar" ]
        [ span [ Attr.class "mode-pill" ] [ text label_ ]
        , span [ Attr.class "status-text" ] [ text detail ]
        ]


hints : Html msg
hints =
    p [ Attr.class "hints" ]
        [ hint "j k" "move"
        , hint "o O" "add"
        , hint "s" "subtask"
        , hint "> <" "indent"
        , hint "Tab" "indent cycle"
        , hint "u" "undo"
        , hint "Ctrl-r" "redo"
        , hint "Enter" "state"
        , hint "x" "delete"
        , hint "p P" "paste"
        , hint "e E" "title / description"
        , hint "f" "filter"
        , hint ":" "command"
        ]


hint : String -> String -> Html msg
hint key label_ =
    span [ Attr.class "hint" ] [ kbd [] [ text key ], text (" " ++ label_) ]



fileOption : String -> String -> Html Msg
fileOption current name =
    option [ Attr.value name, Attr.selected (name == current) ] [ text name ]
