module Thumb exposing (act, sheet, bar, done, sent, row, dropped, giveDay, giveAgain)

{-| Editing by touch (mockups 39 to 41): a tapped thought gets a bar under the
thumb, and writing keeps the same places just above the keyboard. Each button does
what a key already does, or what dragging does: a thought can also be held and dragged
(mockup 42). The page script draws that and says where it was let go.

@docs act, sheet, bar, done, sent, row, dropped, giveDay, giveAgain

-}

import Actions
import Again
import Buffer
import Due
import Editor
import Flora
import Html exposing (Html, button, div, p, span, text)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Model exposing (Mode(..), Model, Msg(..), Part(..), Sheet(..), ThumbAction(..))
import Outline exposing (Item, Keyword(..))
import Selection exposing (fullIndexOf, selectById, selectedItem)
import Set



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

        Up ->
            reorder "up" Outline.moveUp model

        Down ->
            reorder "down" Outline.moveDown model

        Drop id above level ->
            drop id above level (finish model)

        SetState keyword ->
            (case selectedItem model of
                Just item ->
                    case Actions.finishing keyword item model of
                        Just ( said, items ) ->
                            noted said model { model | items = items }

                        Nothing ->
                            noted (stateName keyword)
                                model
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

        -- Handled by Main, which can also take a move to a file back.
        Undo ->
            model

        Next ->
            if model.mode == Insert && isBlank model then
                model

            else
                writing (Editor.addBelow (Editor.submitField model))

        Finish ->
            onSelected Closed (finish model)


reorder : String -> (Int -> List Item -> List Item) -> Model -> Model
reorder way change model =
    onSelected Closed
        (case selectedItem model of
            Just item ->
                let
                    items =
                        change (fullIndexOf item model) model.items
                in
                if items == model.items then
                    { model | status = "No further " ++ way ++ " possible here" }

                else
                    noted ("Moved " ++ way)
                        model
                        (selectById item.id { model | items = items, status = "Moved " ++ way ++ ": " ++ item.title })

            Nothing ->
                model
        )


{-| A dragged branch was let go. While one branch fills the page, it stays inside it.
-}
drop : Int -> Maybe Int -> Int -> Model -> Model
drop id above level model =
    let
        root =
            model.zoomed
                |> Maybe.andThen (\zoomed -> List.head (List.filter (\item -> item.id == zoomed) model.items))

        outside =
            root /= Nothing && (above == Nothing || Maybe.map .id root == Just id)

        folded =
            Maybe.map (\other -> Set.member other model.folded) above |> Maybe.withDefault False

        deeper =
            Maybe.map (\item -> item.level + 1) root |> Maybe.withDefault Actions.minLevel

        items =
            if outside then
                model.items

            else
                Outline.moveTo id above folded (clamp deeper Actions.maxLevel level) model.items

        chosen =
            selectById id { model | items = items }
    in
    noted "Moved" model { chosen | thumb = Just ( id, Closed ), thumbDone = Nothing }


{-| Give a thought a day, or take it away, and offer the way back.
-}
giveDay : Int -> Maybe String -> Model -> Model
giveDay id day model =
    let
        items =
            List.map
                (\item ->
                    if item.id == id then
                        { item | keep = Due.set day item.keep }

                    else
                        item
                )
                model.items

        label =
            case day of
                Just date ->
                    "For " ++ Due.dayMonth (Due.today model.zone model.nowMillis) date

                Nothing ->
                    "No day"
    in
    noted label model { model | items = items, thumb = Maybe.map (\( chosen, _ ) -> ( chosen, Closed )) model.thumb }


{-| Let a thought come back in this rhythm (`Again`), or just once. One without a state
becomes something to do, since it could not be finished otherwise.
-}
giveAgain : Int -> String -> Model -> Model
giveAgain id cookie model =
    let
        now =
            Due.today model.zone model.nowMillis

        given item =
            if item.id /= id then
                item

            else
                { item
                    | keep = Again.give now cookie item.keep
                    , keyword =
                        if cookie /= "" && item.keyword == Note then
                            Todo

                        else
                            item.keyword
                }

        items =
            List.map given model.items

        day =
            List.filter (\item -> item.id == id) items
                |> List.head
                |> Maybe.andThen (.keep >> Due.of_)
                |> Maybe.withDefault now

        label =
            Again.promise day cookie
    in
    noted label
        model
        { model | items = items, status = label, thumb = Maybe.map (\( chosen, _ ) -> ( chosen, Closed )) model.thumb }


{-| Say that the chosen branch went to another file, with the way back.
-}
sent : String -> Model -> Model
sent label model =
    { model | thumb = Nothing, thumbDone = Just { label = label, shape = shape model.items } }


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


shape : List Item -> List ( ( Int, Int ), ( String, String ), String )
shape =
    List.map (\item -> ( ( item.id, item.level ), ( Outline.keywordName item.keyword, item.title ), item.keep ))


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


{-| The page script's word that a held branch was let go (see index.html).
-}
dropped : Html.Attribute Msg
dropped =
    Events.on "thoughtdrop"
        (Decode.map3 (\id above level -> Thumb (Drop id above level))
            (Decode.at [ "detail", "id" ] Decode.int)
            (Decode.at [ "detail", "above" ] (Decode.nullable Decode.int))
            (Decode.at [ "detail", "level" ] Decode.int)
        )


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
                                ++ [ place "M19 14.5A8 8 0 0 1 9.5 5a7.5 7.5 0 1 0 9.5 9.5z" "Day" (Thumb (Show DaySheet))
                                   , place "M4 20l4-1 11-11-3-3L5 16z" "Write" (Thumb Write)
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
                            [ choice "Move up" (Thumb Up)
                            , choice "Move down" (Thumb Down)
                            , choice "Add a step under it" (Thumb Step)
                            , choice "Write more about it" (Thumb WriteMore)
                            , choice "Move to a file" (Thumb (Show FileSheet))
                            , choice "Delete this thought" (Thumb Delete)
                            ]

                    DaySheet ->
                        panel "A day"
                            item
                            (dayChoices model item)

                    AgainSheet ->
                        asking "Should it come back?" ("Should “" ++ item.title ++ "” come back?") (againChoices model item)

                    RhythmSheet ->
                        panel "Another rhythm" item (rhythmChoices model item)

                    FileSheet ->
                        panel "Move to a file"
                            item
                            (case List.filter ((/=) model.fileName) model.files of
                                [] ->
                                    [ p [] [ text "There is no other file yet. Make one first, with New file." ] ]

                                others ->
                                    List.map (\name -> choice name (MoveToFile name)) others
                            )

                    Closed ->
                        text ""

        _ ->
            text ""


panel : String -> Item -> List (Html Msg) -> Html Msg
panel label item =
    asking label item.title


asking : String -> String -> List (Html Msg) -> Html Msg
asking label words choices =
    div [ Attr.class "thumb-sheet", Attr.attribute "role" "dialog", Attr.attribute "aria-label" label ]
        (p [] [ text words ]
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


{-| The days within reach, any other from the phone's own picker, or none.
-}
dayChoices : Model -> Item -> List (Html Msg)
dayChoices model item =
    let
        now =
            Due.today model.zone model.nowMillis

        day label date hint =
            button [ Attr.type_ "button", keepFocus, onTap (GiveDay item.id (Just date)) ]
                [ span [ Attr.class "day-name" ] [ text label ], span [ Attr.class "day-hint" ] [ text hint ] ]

        tomorrow =
            Due.addDays 1 now

        friday =
            Due.nextWeekday 4 now

        monday =
            Due.nextWeek now
    in
    [ day "Today" now (Due.weekdayName now)
    , day "Tomorrow" tomorrow (Due.weekdayName tomorrow)
    , day "By Friday" friday (Due.dayMonth now friday)
    , day "Next week" monday (Due.dayMonth now monday)
    , Html.label [ Attr.class "day-pick" ]
        [ span [] [ text "Pick a day" ]
        , Html.input
            [ Attr.type_ "date"
            , Events.on "change" (Decode.map (pickDay item.id) Events.targetValue)
            ]
            []
        ]
    , choice "Should it come back?" (Thumb (Show AgainSheet))
    , choice "No day" (GiveDay item.id Nothing)
    ]


againChoices : Model -> Item -> List (Html Msg)
againChoices model item =
    let
        first =
            Again.choices (dayOr model item)

        cookie =
            Again.cookieOf item.keep

        other =
            not (List.member cookie (List.map .cookie first))
    in
    List.map (againChoice item) first
        ++ [ twoLines other
                (Thumb (Show RhythmSheet))
                "Another rhythm…"
                (if other then
                    Again.promise (dayOr model item) cookie

                 else
                    "days, weeks or months"
                )
           , p [] [ text "It rests in between. Nothing piles up, and nobody keeps score." ]
           ]


rhythmChoices : Model -> Item -> List (Html Msg)
rhythmChoices model item =
    List.map (againChoice item) (Again.rhythms (dayOr model item) (Again.cookieOf item.keep))


againChoice : Item -> Again.Choice -> Html Msg
againChoice item one =
    twoLines (Again.cookieOf item.keep == one.cookie) (ComeBack item.id one.cookie) one.words one.hint


twoLines : Bool -> Msg -> String -> String -> Html Msg
twoLines on msg words hint =
    button
        [ Attr.type_ "button"
        , Attr.class "again-choice"
        , Attr.attribute "aria-pressed"
            (if on then
                "true"

             else
                "false"
            )
        , keepFocus
        , onTap msg
        ]
        [ span [ Attr.class "again-words" ]
            [ span [] [ text words ]
            , if hint == "" then
                text ""

              else
                span [ Attr.class "again-hint" ] [ text hint ]
            ]
        , if on then
            Flora.icon "M5 13l4 4 10-11"

          else
            text ""
        ]


dayOr : Model -> Item -> String
dayOr model item =
    Due.of_ item.keep |> Maybe.withDefault (Due.today model.zone model.nowMillis)


{-| What the date picker answered. An emptied field takes the day away.
-}
pickDay : Int -> String -> Msg
pickDay id value =
    GiveDay id (Due.parse "1970-01-01" value |> Maybe.withDefault Nothing)


choice : String -> Msg -> Html Msg
choice label msg =
    button [ Attr.type_ "button", keepFocus, onTap msg ] [ text label ]
