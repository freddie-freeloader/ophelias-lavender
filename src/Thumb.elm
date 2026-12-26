module Thumb exposing (act, sheet, bar, done, row)

{-| Editing by touch (mockups 39 to 41): a tapped thought gets a bar under the
thumb, and writing keeps the same places just above the keyboard. Each button does
what a key already does, so a file is changed in one way only.

@docs act, sheet, bar, done, row

-}

import Actions
import Buffer
import Editor
import Flora
import History
import Html exposing (Html, button, div, p, span, text)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Model exposing (Mode(..), Model, Msg(..), Part(..), Sheet(..), ThumbAction(..))
import Outline exposing (Item, Keyword(..))
import Selection exposing (fullIndexOf, selectById, selectedItem)



-- What the buttons do


act : ThumbAction -> Model -> Model
act action model =
    case action of
        Tap id ->
            let
                again =
                    model.thumb == Just ( id, Closed ) && selected model == Just id && model.mode == Normal

                kept =
                    selectById id (finish model)
            in
            { kept
                | thumb =
                    if again then
                        Nothing

                    else
                        Just ( id, Closed )
                , thumbDone = Nothing
            }

        Show which ->
            onSelected which (finish model)

        Indent ->
            shift 1 model

        Outdent ->
            shift -1 model

        SetState keyword ->
            noted (stateName keyword)
                model
                (case selectedItem model of
                    Just item ->
                        { model | items = Outline.setKeyword (fullIndexOf item model) keyword model.items }

                    Nothing ->
                        model
                )
                |> onSelected Closed

        Write ->
            writing (Editor.startEdit TitlePart model)

        WriteMore ->
            writing (Editor.startEdit DescriptionPart model)

        Step ->
            writing (Editor.addSubtask model)

        Delete ->
            let
                deleted =
                    Actions.deleteSelected model
            in
            noted "Deleted" model { deleted | thumb = Nothing }

        Undo ->
            let
                undone =
                    History.undo model
            in
            onSelected Closed { undone | thumbDone = Nothing }

        Next ->
            if model.mode == Insert && isBlank model then
                model

            else
                writing (Editor.addBelow (Editor.submitField model))

        Finish ->
            onSelected Closed (finish model)


{-| Keep what is in the field, when there is one.
-}
finish : Model -> Model
finish model =
    case model.mode of
        Insert ->
            Editor.submitField model

        Editing _ _ ->
            Editor.submitField model

        _ ->
            { model | mode = Normal }


isBlank : Model -> Bool
isBlank model =
    String.isEmpty (String.trim (Buffer.toString model.field))


writing : Model -> Model
writing model =
    onSelected Closed { model | thumbDone = Nothing }


selected : Model -> Maybe Int
selected model =
    Maybe.map .id (selectedItem model)


onSelected : Sheet -> Model -> Model
onSelected which model =
    { model | thumb = Maybe.map (\id -> ( id, which )) (selected model) }


{-| Move in or out. A thought still being typed has no place in the list yet, so
only its level moves: one deeper than the thought above it, at the most.
-}
shift : Int -> Model -> Model
shift by model =
    case model.mode of
        Insert ->
            let
                above =
                    List.drop (model.insertAt - 1) model.items
                        |> List.head
                        |> Maybe.map .level
                        |> Maybe.withDefault 0

                deepest =
                    if model.insertAt == 0 then
                        1

                    else
                        min Actions.maxLevel (above + 1)
            in
            { model | insertLevel = clamp Actions.minLevel deepest (model.insertLevel + by) }

        _ ->
            let
                ( change, label ) =
                    if by > 0 then
                        ( Outline.demote, "Moved in" )

                    else
                        ( Outline.promote, "Moved out" )

                moved =
                    Actions.shiftSelected change label model
            in
            noted label model moved


{-| Offer to undo a change, as long as the list stays as this change left it.
-}
noted : String -> Model -> Model -> Model
noted label before after =
    if shape before.items == shape after.items then
        after

    else
        { after | thumbDone = Just { label = label, shape = shape after.items } }


shape : List Item -> List ( ( Int, Int ), ( String, String ) )
shape =
    List.map (\item -> ( ( item.id, item.level ), ( Outline.keywordName item.keyword, item.title ) ))


stateName : Keyword -> String
stateName keyword =
    case keyword of
        Note ->
            "Just a thought"

        Todo ->
            "To do"

        Doing ->
            "Doing"

        Outline.Done ->
            "Done"



-- What is drawn


{-| The words of a row, tapped to choose it. Keys go where they went before, so a
click with a mouse leaves them working.
-}
row : Item -> List (Html Msg) -> Html Msg
row item content =
    button
        [ Attr.class "todo-body"
        , Attr.type_ "button"
        , Attr.tabindex -1
        , keepFocus
        , onTap (Thumb (Tap item.id))
        ]
        content


keepFocus : Html.Attribute Msg
keepFocus =
    Events.preventDefaultOn "mousedown" (Decode.succeed ( KeepFocus, True ))


{-| Drawn at once, inside the tap, so that a phone opens its keyboard for a new field.
-}
onTap : Msg -> Html.Attribute Msg
onTap msg =
    Events.custom "click" (Decode.succeed { message = msg, stopPropagation = True, preventDefault = True })


{-| One line that says what just changed, with the way back.
-}
done : Model -> Html Msg
done model =
    case model.thumbDone of
        Just change ->
            if change.shape == shape model.items && model.mode == Normal then
                div [ Attr.class "thumb-done", Attr.attribute "role" "status" ]
                    [ span [] [ text change.label ]
                    , button [ Attr.type_ "button", keepFocus, onTap (Thumb Undo) ] [ text "Undo" ]
                    ]

            else
                text ""

        Nothing ->
            text ""


{-| The bar under the thumb: for the chosen thought, or for the one being written.
-}
bar : Model -> Html Msg
bar model =
    case model.mode of
        Insert ->
            writingBar model

        Editing _ _ ->
            writingBar model

        Normal ->
            case model.thumb of
                Just ( id, Closed ) ->
                    if selected model == Just id then
                        nav "This thought"
                            (places model
                                ++ [ place "M4 20l4-1 11-11-3-3L5 16z" "Write" (Thumb Write)
                                   , place "M5 12h.01M12 12h.01M19 12h.01" "More" (Thumb (Show MoreSheet))
                                   ]
                            )

                    else
                        text ""

                _ ->
                    text ""

        Command _ ->
            text ""


writingBar : Model -> Html Msg
writingBar model =
    nav "While writing"
        (places model
            ++ [ place "M12 5v14M5 12h14" "Next" (Thumb Next)
               , place "M5 12l5 5 9-10" "Done" (Thumb Finish)
               ]
        )


places : Model -> List (Html Msg)
places _ =
    [ place "M11 6h9M11 12h9M11 18h9M7 8l-4 4 4 4" "Out" (Thumb Outdent)
    , place "M11 6h9M11 12h9M11 18h9M3 8l4 4-4 4" "In" (Thumb Indent)
    , place "M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16M8.5 12l2.5 2.5 4.5-5" "State" (Thumb (Show StateSheet))
    ]


nav : String -> List (Html Msg) -> Html Msg
nav label =
    Html.nav [ Attr.class "thumb-bar", Attr.attribute "aria-label" label ]


place : String -> String -> Msg -> Html Msg
place drawing label msg =
    button [ Attr.type_ "button", keepFocus, onTap msg ] [ Flora.icon drawing, span [] [ text label ] ]


{-| The choices that rise from the bottom: a state, or the rest.
-}
sheet : Model -> Html Msg
sheet model =
    case ( model.thumb, selectedItem model, model.mode ) of
        ( Just ( id, which ), Just item, Normal ) ->
            if id /= item.id then
                text ""

            else
                case which of
                    StateSheet ->
                        panel "State"
                            item
                            (List.map (stateChoice item)
                                [ Note, Todo, Doing, Outline.Done ]
                            )

                    MoreSheet ->
                        panel "More"
                            item
                            [ choice "Add a step under it" (Thumb Step)
                            , choice "Write more about it" (Thumb WriteMore)
                            , choice "Delete this thought" (Thumb Delete)
                            ]

                    Closed ->
                        text ""

        _ ->
            text ""


panel : String -> Item -> List (Html Msg) -> Html Msg
panel label item choices =
    div [ Attr.class "thumb-sheet", Attr.attribute "role" "dialog", Attr.attribute "aria-label" label ]
        (p [] [ text item.title ]
            :: choices
            ++ [ button [ Attr.class "thumb-close", Attr.type_ "button", keepFocus, onTap (Thumb (Show Closed)) ] [ text "Close" ] ]
        )


stateChoice : Item -> Keyword -> Html Msg
stateChoice item keyword =
    button
        [ Attr.type_ "button"
        , Attr.attribute "aria-pressed"
            (if item.keyword == keyword then
                "true"

             else
                "false"
            )
        , keepFocus
        , onTap (Thumb (SetState keyword))
        ]
        [ Html.span [ Attr.attribute "aria-hidden" "true" ] [ Flora.state keyword ]
        , span [] [ text (stateName keyword) ]
        ]


choice : String -> Msg -> Html Msg
choice label msg =
    button [ Attr.type_ "button", keepFocus, onTap msg ] [ text label ]
