module Book exposing (bookView, months, turnTo, opened, targets)

{-| The pressed-flower book: the thoughts dried in every file, a month to a pair of
paper pages, after mockup 11. It opens only when asked, and shows no counts or reminders.

@docs bookView, months, turnTo, opened, targets

-}

import Flora
import Flowers.Button as Button
import Garden
import Html exposing (Html, button, div, h2, h3, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Links
import Model exposing (Model, Msg(..))
import Outline exposing (Item)
import Quiet
import Store exposing (DriedBatch)
import Time
import Timestamp


monthNames : List String
monthNames =
    [ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" ]


{-| `2026-12` becomes `December 2026`.
-}
monthLabel : String -> String
monthLabel key =
    let
        year =
            String.left 4 key

        month =
            String.toInt (String.dropLeft 5 key) |> Maybe.withDefault 1
    in
    (monthNames |> List.drop (month - 1) |> List.head |> Maybe.withDefault "") ++ " " ++ year


{-| The batches by month, newest month first. Months without any are not there.
-}
months : Time.Zone -> List DriedBatch -> List ( String, List DriedBatch )
months zone batches =
    batches
        |> List.sortBy (\batch -> negate batch.driedAt)
        |> List.foldl
            (\batch groups ->
                let
                    key =
                        String.left 7 (Timestamp.localDate zone (Time.millisToPosix batch.driedAt))
                in
                case groups of
                    ( current, members ) :: others ->
                        if current == key then
                            ( current, members ++ [ batch ] ) :: others

                        else
                            ( key, [ batch ] ) :: groups

                    [] ->
                        [ ( key, [ batch ] ) ]
            )
            []
        |> List.reverse


rootOf : DriedBatch -> Maybe Item
rootOf batch =
    List.head batch.items


titleOf : DriedBatch -> String
titleOf batch =
    rootOf batch
        |> Maybe.map (\root -> Links.display root.title)
        |> Maybe.withDefault ""


kindOf : DriedBatch -> Flora.Kind
kindOf batch =
    rootOf batch |> Maybe.map (\root -> Garden.flowerOf root.orgId) |> Maybe.withDefault Flora.Daisy


{-| One pressed flower on its page. A folded one lies beside a shut note, and can be
unfolded here when it belongs to the open file.
-}
pressed : Model -> String -> DriedBatch -> Html Msg
pressed model file batch =
    let
        open =
            Events.onClick (OpenShelved file batch.driedAt)

        date =
            "Dried " ++ Quiet.shortDay (Timestamp.localDate model.zone (Time.millisToPosix batch.driedAt))

        taped =
            span [ Attr.class "pressed-flower" ]
                [ Flora.flower True (kindOf batch)
                , span [ Attr.class "tape", Attr.attribute "aria-hidden" "true" ] []
                ]
    in
    li []
        [ if batch.folded then
            div [ Attr.class "pressed" ]
                [ button [ Attr.class "pressed-open", Attr.type_ "button", Attr.attribute "aria-label" "Open this folded thought", open ] [ taped ]
                , div [ Attr.class "folded-note" ]
                    [ Flora.envelope
                    , if file == model.fileName then
                        button [ Attr.class "unfold", Attr.type_ "button", Events.onClick (FoldBatch batch.driedAt) ] [ text "Unfold" ]

                      else
                        -- Another file's note has to be opened before it can be unfolded.
                        button [ Attr.class "unfold", Attr.type_ "button", open ] [ text "Open" ]
                    ]
                ]

          else
            button [ Attr.class "pressed pressed-open", Attr.type_ "button", open ]
                [ taped
                , span [ Attr.class "pressed-text" ]
                    [ span [ Attr.class "pressed-words" ] [ text (titleOf batch) ]
                    , span [ Attr.class "pressed-date" ] [ text date ]
                    ]
                ]
        ]


{-| The month on screen, with the months on either side. `keys` are newest first, and
the newest is shown when nothing was chosen or the chosen month is now empty.
-}
turnTo : Maybe String -> List String -> { shown : Maybe String, older : Maybe String, newer : Maybe String }
turnTo chosen keys =
    let
        shown =
            case chosen of
                Just key ->
                    if List.member key keys then
                        Just key

                    else
                        List.head keys

                Nothing ->
                    List.head keys

        beside pick =
            shown |> Maybe.andThen (\key -> pick (List.filter (\other -> other /= key) keys) key)
    in
    { shown = shown
    , older = beside (\others key -> List.head (List.filter (\other -> other < key) others))
    , newer = beside (\others key -> List.head (List.reverse (List.filter (\other -> other > key) others)))
    }


{-| "December", or "December 2025" for a month of another year.
-}
pageTitle : Model -> String -> String
pageTitle model key =
    let
        year =
            String.left 4 (Timestamp.localDate model.zone (Time.millisToPosix model.nowMillis))
    in
    if String.startsWith year key then
        String.replace (" " ++ year) "" (monthLabel key)

    else
        monthLabel key


turnButton : Model -> Bool -> String -> Html Msg
turnButton model back key =
    Button.view Button.Ghost
        [ Events.onClick (TurnTo key) ]
        (if back then
            [ Flora.icon "M14 6l-6 6 6 6", text (pageTitle model key) ]

         else
            [ text (pageTitle model key), Flora.icon "M10 6l6 6-6 6" ]
        )


spreadView : Model -> Html Msg
spreadView model =
    let
        -- This page as it is now, and every other file as the store has it.
        shelves =
            { file = model.fileName, dried = model.dried }
                :: List.filter (\shelf -> shelf.file /= model.fileName) (Maybe.withDefault [] model.shelf)

        batchesAll =
            List.concatMap .dried shelves

        fileOf batch =
            shelves
                |> List.filter (\shelf -> List.any (\other -> other.driedAt == batch.driedAt) shelf.dried)
                |> List.head
                |> Maybe.map .file
                |> Maybe.withDefault model.fileName

        byMonth =
            months model.zone batchesAll

        turn =
            turnTo model.bookMonth (List.map Tuple.first byMonth)
    in
    case turn.shown of
        Nothing ->
            p [ Attr.class "empty" ]
                [ text
                    (if model.shelf == Nothing then
                        "Opening the book…"

                     else
                        "Nothing has been dried yet. Dry a flower from the garden, and it waits here."
                    )
                ]

        Just key ->
            let
                -- Read like a diary: the first dried is at the top of the left page.
                batches =
                    byMonth
                        |> List.filter (\( other, _ ) -> other == key)
                        |> List.concatMap Tuple.second
                        |> List.sortBy .driedAt

                ( left, right ) =
                    ( List.take ((List.length batches + 1) // 2) batches, List.drop ((List.length batches + 1) // 2) batches )

                leaf side heading entries =
                    section [ Attr.class ("leaf leaf-" ++ side) ]
                        [ heading
                        , ul [ Attr.class "leaf-list" ] (List.map (\batch -> pressed model (fileOf batch) batch) entries)
                        ]
            in
            div []
                [ div [ Attr.class "spread", Attr.attribute "aria-label" (monthLabel key) ]
                    [ leaf "left" (h3 [] [ text (pageTitle model key) ]) left
                    , leaf "right" (text "") right
                    ]
                , div [ Attr.class "turns" ]
                    [ Maybe.withDefault (span [] []) (Maybe.map (turnButton model True) turn.older)
                    , Maybe.withDefault (span [] []) (Maybe.map (turnButton model False) turn.newer)
                    ]
                ]


batchView : Model -> DriedBatch -> Html Msg
batchView model batch =
    let
        plantedBelow =
            batch.items
                |> List.drop 1
                |> List.map
                    (\item ->
                        li []
                            (text
                                (if batch.folded then
                                    ""

                                 else
                                    Links.display item.title
                                )
                                :: said item
                            )
                    )

        said item =
            if batch.folded || Links.onlyLinks item.description then
                []

            else
                [ p [ Attr.class "flower-words" ] [ text (Links.display item.description) ] ]

        connected =
            connections model batch
    in
    div [ Attr.class "book-open" ]
        [ div [ Attr.class "flower-nav" ]
            [ Button.view Button.Ghost [ Events.onClick CloseBatch ] [ text "Back to the book" ] ]
        , div [ Attr.class "flower-head" ]
            [ Flora.flower True (rootOf batch |> Maybe.map (\root -> Garden.flowerOf root.orgId) |> Maybe.withDefault Flora.Daisy)
            ]
        , if batch.folded then
            p [ Attr.class "flower-words" ] [ text "This thought is folded shut. Its words are kept in the archive, but not shown here." ]

          else
            div []
                (h2 [ Attr.class "flower-big" ] [ text (titleOf batch) ]
                    :: (rootOf batch |> Maybe.map said |> Maybe.withDefault [])
                    ++ [ ul [ Attr.class "flower-list" ] plantedBelow ]
                )
        , section []
            [ h3 [] [ text "Connected to" ]
            , if List.isEmpty connected then
                p [ Attr.class "empty" ] [ text "Nothing yet." ]

              else
                ul [ Attr.class "flower-list" ] connected
            ]
        , case model.forgetting of
            Just stamp ->
                if stamp == batch.driedAt then
                    div [ Attr.class "rest-choices" ]
                        [ p [] [ text "Delete this for good? Its words are gone from this browser, and its server task is removed at the next sync." ]
                        , Button.view Button.Primary [ Events.onClick (ForgetYes batch.driedAt) ] [ text "Yes, delete for good" ]
                        , Button.view Button.Plain [ Events.onClick ForgetNo ] [ text "No, keep it" ]
                        ]

                else
                    actions batch

            Nothing ->
                actions batch
        ]


{-| The org ids a dried thought links to.
-}
targets : DriedBatch -> List String
targets batch =
    List.concatMap (\item -> Links.targetIds (item.title ++ " " ++ item.description)) batch.items


{-| A card for each thought it links to: on its page, in its book, or in another file.
-}
connections : Model -> DriedBatch -> List (Html Msg)
connections model batch =
    let
        ids =
            targets batch

        linked item =
            List.member item.orgId ids

        planted item =
            Garden.card (Garden.flowerOf item.orgId)
                (Links.display item.title)
                (String.replace ".org" "" model.fileName)
                (OpenHit model.fileName item.id)

        dried =
            model.dried
                |> List.filter (\other -> other.driedAt /= batch.driedAt)
                |> List.concatMap (\other -> List.map (Tuple.pair other.folded) other.items)
                |> List.filter (Tuple.second >> linked)
    in
    List.map planted (List.filter linked model.items)
        ++ List.map (Garden.driedCard model) dried
        -- The open file is read as it is now; the store answers for the others.
        ++ List.map Garden.awayCard (List.filter (\hit -> hit.file /= model.fileName) model.linkedAway)


actions : DriedBatch -> Html Msg
actions batch =
    div [ Attr.class "rest-choices" ]
        [ Button.view Button.Primary [ Events.onClick (PlantBatch batch.driedAt) ] [ text "Plant it again" ]
        , Button.view Button.Ghost
            [ Events.onClick (FoldBatch batch.driedAt) ]
            [ text
                (if batch.folded then
                    "Unfold"

                 else
                    "Fold shut"
                )
            ]
        , Button.view Button.Plain [ Events.onClick (ForgetAsk batch.driedAt) ] [ text "Delete for good" ]
        ]


{-| The dried thought that is open in the book.
-}
opened : Model -> Maybe DriedBatch
opened model =
    model.bookOpen
        |> Maybe.andThen (\stamp -> List.filter (\batch -> batch.driedAt == stamp) model.dried |> List.head)


{-| The book: a month's two pages, or one dried thought open.
-}
bookView : Model -> Html Msg
bookView model =
    div [ Attr.class "book" ]
        (case opened model of
            Just batch ->
                [ batchView model batch ]

            Nothing ->
                [ div [ Attr.class "flower-nav" ]
                    [ Button.view Button.Plain [ Events.onClick CloseBook ] [ Flora.icon "M14 6l-6 6 6 6", text "Back" ] ]
                , h2 [ Attr.class "sr-only" ] [ text "The pressed-flower book" ]
                , spreadView model
                ]
        )
