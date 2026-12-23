module Book exposing (bookView, months)

{-| The pressed-flower book: the thoughts dried in this file, kept by the month they
were dried. It opens only when asked, and shows no counts or reminders.

@docs bookView, months

-}

import Flowers.Button as Button
import Garden
import Html exposing (Html, button, div, h2, h3, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Links
import Model exposing (Model, Msg(..))
import Outline exposing (Item)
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


flowerItem : String -> DriedBatch -> Html Msg
flowerItem file batch =
    li []
        [ button
            [ Attr.class "book-flower"
            , Attr.type_ "button"
            , Events.onClick (OpenShelved file batch.driedAt)
            ]
            [ span [ Attr.class "flower flower-soft", Attr.attribute "aria-hidden" "true" ]
                [ text (rootOf batch |> Maybe.map (\root -> Garden.flowerOf root.orgId) |> Maybe.withDefault "🌸") ]
            , span [ Attr.class "flower-title" ]
                [ text
                    (if batch.folded then
                        "A folded thought"

                     else
                        titleOf batch
                    )
                ]
            ]
        ]


listView : Model -> Html Msg
listView model =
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
    in
    if List.isEmpty batchesAll && model.shelf == Nothing then
        p [ Attr.class "empty" ] [ text "Opening the book\u{2026}" ]

    else if List.isEmpty batchesAll then
        p [ Attr.class "empty" ] [ text "Nothing has been dried yet. Dry a flower from the garden, and it waits here." ]

    else
        div []
            (List.map
                (\( key, batches ) ->
                    section [ Attr.class "book-month" ]
                        [ h3 [] [ text (monthLabel key) ]
                        , ul [ Attr.class "book-list", Attr.attribute "aria-label" (monthLabel key) ]
                            (List.map (\batch -> flowerItem (fileOf batch) batch) batches)
                        ]
                )
                (months model.zone batchesAll)
            )


batchView : Model -> DriedBatch -> Html Msg
batchView model batch =
    let
        plantedBelow =
            batch.items
                |> List.drop 1
                |> List.map (\item -> li [] [ text (if batch.folded then "" else Links.display item.title) ])

        linkedTo =
            batch.items
                |> List.concatMap (\item -> Links.targetIds (item.title ++ " " ++ item.description))
                |> List.filterMap
                    (\orgId ->
                        model.items
                            |> List.filter (\item -> item.orgId == orgId)
                            |> List.head
                    )
    in
    div [ Attr.class "book-open" ]
        [ div [ Attr.class "flower-nav" ]
            [ Button.view Button.Ghost [ Events.onClick CloseBatch ] [ text "Back to the book" ] ]
        , div [ Attr.class "flower-head" ]
            [ span [ Attr.class "flower flower-soft", Attr.attribute "aria-hidden" "true" ]
                [ text (rootOf batch |> Maybe.map (\root -> Garden.flowerOf root.orgId) |> Maybe.withDefault "🌸") ]
            ]
        , if batch.folded then
            p [ Attr.class "flower-words" ] [ text "This thought is folded shut. Its words are kept in the archive, but not shown here." ]

          else
            div []
                [ h2 [ Attr.class "flower-big" ] [ text (titleOf batch) ]
                , ul [ Attr.class "flower-list" ] plantedBelow
                ]
        , section []
            [ h3 [] [ text "Connected to" ]
            , if List.isEmpty linkedTo then
                p [ Attr.class "empty" ] [ text "Nothing yet." ]

              else
                ul [ Attr.class "flower-list" ]
                    (List.map (\item -> li [] [ text (Links.display item.title) ]) linkedTo)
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


actions : DriedBatch -> Html Msg
actions batch =
    div [ Attr.class "rest-choices" ]
        [ Button.view Button.Primary [ Events.onClick (PlantBatch batch.driedAt) ] [ text "Plant it again" ]
        , Button.view Button.Ghost [ Events.onClick (FoldBatch batch.driedAt) ]
            [ text
                (if batch.folded then
                    "Unfold"

                 else
                    "Fold shut"
                )
            ]
        , Button.view Button.Plain [ Events.onClick (ForgetAsk batch.driedAt) ] [ text "Delete for good" ]
        ]


{-| The book: the list of months, or one dried thought open.
-}
bookView : Model -> Html Msg
bookView model =
    let
        opened =
            model.bookOpen
                |> Maybe.andThen (\stamp -> List.filter (\batch -> batch.driedAt == stamp) model.dried |> List.head)
    in
    div [ Attr.class "book" ]
        [ h2 [ Attr.class "rest-title" ] [ text "The pressed-flower book" ]
        , case opened of
            Just batch ->
                batchView model batch

            Nothing ->
                div []
                    [ listView model
                    , div [ Attr.class "rest-choices" ]
                        [ Button.view Button.Ghost [ Events.onClick CloseBook ] [ text "Back" ] ]
                    ]
        ]
