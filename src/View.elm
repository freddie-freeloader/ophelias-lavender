module View exposing (typing, view)

{-| Drawing the app: toolbar, the outline, the add and edit field, the debug panel, the status line.

@docs view

-}

import DebugView
import Editor
import File
import Flowers.Button as Button
import Flowers.Choice as Choice
import Flowers.TopBar as TopBar
import Buffer
import Html exposing (Html, div, input, kbd, label, li, option, p, select, span, text, ul)
import Html.Attributes as Attr
import Html.Keyed as Keyed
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
        , if model.resting then
            Html.main_ [ Attr.class "todo-panel" ] [ restView model, statusBar model ]

          else if typing model then
            Html.main_ [ Attr.class "todo-panel" ]
                [ viewList model
                , DebugView.view model
                , statusBar model
                ]

          else
            Html.main_ [ Attr.class "todo-panel" ]
                [ toolbar model
                , viewList model
                , DebugView.view model
                , statusBar model
                , hints
                ]
        ]


{-| True while a field or the command line is open for typing. The toolbar and the key
hints step aside then, so the page is just the thoughts and the place to type.
-}
typing : Model -> Bool
typing model =
    case model.mode of
        Insert ->
            True

        Editing _ _ ->
            True

        Command _ ->
            True

        Normal ->
            False


{-| The calm stop: this page's thoughts, and three choices for them. The page is already saved.
-}
restView : Model -> Html Msg
restView model =
    div [ Attr.class "rest" ]
        [ Html.h2 [ Attr.class "rest-title" ] [ text "Thoughts from today" ]
        , ul [ Attr.class "rest-list" ]
            (List.map (\item -> li [] [ text item.title ]) model.items)
        , if model.picking then
            pickView model

          else
            div [ Attr.class "rest-choices" ]
                [ Button.view Button.Primary [ Events.onClick KeepWriting ] [ text "Keep writing" ]
                , Button.view Button.Ghost [ Events.onClick StartAddToFile ] [ text "Add to a file" ]
                , Button.view Button.Ghost [ Events.onClick MakeNewFile ] [ text "Make it a new file" ]
                ]
        , p [ Attr.class "rest-saved" ] [ text "Or close the tab. This page is already saved." ]
        ]


pickView : Model -> Html Msg
pickView model =
    let
        others =
            List.filter (\name -> name /= "" && name /= model.fileName) model.files
    in
    div [ Attr.class "rest-pick" ]
        [ label [ Attr.class "rest-pick-label", Attr.for "rest-file" ] [ text "Add to which file?" ]
        , select
            [ Attr.id "rest-file"
            , Attr.class "file-select"
            , Attr.value model.pickedFile
            , Events.onInput PickFile
            ]
            (option [ Attr.value "" ] [ text "Choose a file" ]
                :: List.map (\name -> option [ Attr.value name ] [ text name ]) others
            )
        , div [ Attr.class "rest-choices" ]
            [ Button.view Button.Primary [ Events.onClick ConfirmAddToFile ] [ text "Add these thoughts" ]
            , Button.view Button.Plain [ Events.onClick CancelAddToFile ] [ text "Cancel" ]
            ]
        ]


toolbar : Model -> Html Msg
toolbar model =
    div [ Attr.class "toolbar" ]
        [ Button.view Button.Primary [ Events.onClick ClickedNew ] [ text "New item" ]
        , Button.view Button.Ghost [ Events.onClick ClickedNewFile ] [ text "New file" ]
        , Button.view Button.Ghost [ Events.onClick ClickedDone ] [ text "Done for now" ]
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
        , select
            [ Attr.class "file-select"
            , Attr.value model.fileName
            , Events.onInput SelectFile
            , Attr.attribute "aria-label" "Choose a file"
            ]
            (if model.fileName == "" then
                option [ Attr.value "", Attr.selected True ] [ text "new page" ] :: List.map (fileOption model.fileName) model.files

             else
                List.map (fileOption model.fileName) model.files
            )
        , filterChoices model
        ]


filterChoices : Model -> Html Msg
filterChoices model =
    div
        [ Attr.class "choices"
        , Attr.attribute "role" "group"
        , Attr.attribute "aria-label" "Show"
        ]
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
        -- Focusable, so Tab can reach the outline from the toolbar. Tab indents here.
        ul
            [ Attr.class "todo-list"
            , Attr.id "outline"
            , Attr.tabindex 0
            , Attr.attribute "aria-label" "Thoughts and tasks"
            ]
            withInput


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


{-| The field the text is typed into: a real input (a textarea for a description),
so phone keyboards, paste, dictation and accents work. Outside insert mode it is
read-only, and its keys are vim's. The caret is put in place by the page (see Ports).
-}
fieldView : Model -> Html Msg
fieldView model =
    let
        attributes =
            [ Attr.id "field"
            , Attr.class "vim-field"
            , Attr.classList [ ( "is-normal", not model.fieldInsert ) ]
            , Attr.value (Buffer.toString model.field)
            , Attr.readonly (not model.fieldInsert)
            , Attr.placeholder (placeholder model)
            , Attr.attribute "aria-label" (fieldLabel model)
            , Events.on "input" (Decode.map2 FieldTyped (Decode.at [ "target", "value" ] Decode.string) (Decode.at [ "target", "selectionStart" ] Decode.int))
            ]
    in
    -- Keyed by the session, so each new field starts as a fresh element with the
    -- model's text, rather than reusing one that still shows the last thought.
    Keyed.node "span"
        [ Attr.class "field-wrap" ]
        [ ( fieldKeyOf model
          , case model.mode of
                Editing _ DescriptionPart ->
                    Html.textarea (attributes ++ [ Attr.rows 3 ]) []

                _ ->
                    input (attributes ++ [ Attr.type_ "text", Attr.autocomplete False ]) []
          )
        ]


{-| Names the field's session: an edit of one task part, or a new thought numbered by the next id.
-}
fieldKeyOf : Model -> String
fieldKeyOf model =
    case model.mode of
        Editing todoId TitlePart ->
            "edit-" ++ String.fromInt todoId ++ "-title"

        Editing todoId DescriptionPart ->
            "edit-" ++ String.fromInt todoId ++ "-description"

        _ ->
            "new-" ++ String.fromInt model.nextId


{-| What a screen reader says the field is.
-}
fieldLabel : Model -> String
fieldLabel model =
    case model.mode of
        Editing _ DescriptionPart ->
            "Description"

        Editing _ TitlePart ->
            "Title"

        _ ->
            "New thought"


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
                    ( "COMMAND", line )

                _ ->
                    ( Editor.modeLabel model, model.status )
    in
    div [ Attr.class "statusbar" ]
        [ span [ Attr.class "mode-pill" ] [ text label_ ]
        , case model.mode of
            Command _ ->
                -- A real field, so a phone keyboard can type the command.
                span [ Attr.class "status-text command-line" ]
                    [ text ":"
                    , input
                        [ Attr.id "field"
                        , Attr.class "command-input"
                        , Attr.value detail
                        , Attr.attribute "aria-label" "Command"
                        , Attr.autocomplete False
                        , Attr.type_ "text"
                        , Events.on "input" (Decode.map2 FieldTyped (Decode.at [ "target", "value" ] Decode.string) (Decode.at [ "target", "selectionStart" ] Decode.int))
                        ]
                        []
                    ]

            _ ->
                span [ Attr.class "status-text", Attr.attribute "aria-live" "polite" ] [ text detail ]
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
