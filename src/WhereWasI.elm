module WhereWasI exposing (Spot, latest, said, tags, view)

{-| "Where was I?": a soft way back to the last thing written, after mockup 31
(OML0083). It is shown only when asked for.

@docs Spot, latest, said, tags, view

-}

import Flora
import Flowers.Button as Button
import Garden
import Html exposing (Html, button, div, h2, h3, p, span, text)
import Html.Attributes as Attr
import Html.Events as Events
import Links
import Quiet
import Store


{-| One thought to go back to: its page, and what is said about it.
-}
type alias Spot =
    { file : String
    , id : Int
    , title : String
    , orgId : String
    }


{-| The dated pages, newest first. Named files have no day, so they are left out.
-}
newestFirst : List Store.PagePreview -> List Store.PagePreview
newestFirst pages =
    let
        number name =
            String.words (String.replace ".org" "" name)
                |> List.drop 2
                |> List.head
                |> Maybe.andThen String.toInt
                |> Maybe.withDefault 1

        dated page =
            daysOf page.file /= Nothing
    in
    List.filter dated pages
        |> List.sortBy (\page -> ( String.left 10 page.file, number page.file ))
        |> List.reverse


spot : String -> Store.Preview -> Spot
spot file thought =
    { file = file, id = thought.id, title = thought.title, orgId = thought.orgId }


{-| The last thought of the newest page.
-}
latest : List Store.PagePreview -> Maybe Spot
latest pages =
    newestFirst pages
        |> List.concatMap (\page -> List.map (spot page.file) (List.reverse page.thoughts))
        |> List.head


{-| Up to three tags from the newest pages, each with the last thought that has it.
-}
tags : List Store.PagePreview -> List ( String, Spot )
tags pages =
    newestFirst pages
        |> List.concatMap (\page -> List.map (\thought -> ( page.file, thought )) (List.reverse page.thoughts))
        |> List.foldl
            (\( file, thought ) found ->
                List.foldl
                    (\tag kept ->
                        if tag == "" || List.length kept >= 3 || List.any (Tuple.first >> (==) tag) kept then
                            kept

                        else
                            kept ++ [ ( tag, spot file thought ) ]
                    )
                    found
                    -- A tag typed and not yet settled is still in the words.
                    (String.split ":" thought.tags ++ Tuple.second (Links.takeTags thought.title))
            )
            []


{-| Days since 1 March of year 0, for the date a name starts with.
-}
daysOf : String -> Maybe Int
daysOf name =
    case List.map String.toInt (String.split "-" (String.left 10 name)) of
        [ Just year, Just month, Just day ] ->
            let
                y =
                    if month < 3 then
                        year - 1

                    else
                        year

                m =
                    modBy 12 (month + 9)
            in
            Just (365 * y + y // 4 - y // 100 + y // 400 + (153 * m + 2) // 5 + day - 1)

        _ ->
            Nothing


{-| How long it has been, and when the thought was written.
-}
said : String -> String -> ( String, String )
said today file =
    let
        apart =
            Maybe.map2 (-) (daysOf today) (daysOf file) |> Maybe.withDefault 0

        word n =
            List.head (List.drop (n - 2) [ "two", "three", "four", "five", "six" ])
                |> Maybe.withDefault "some"
    in
    if apart <= 0 then
        ( "You were here today.", "You wrote this today" )

    else if apart == 1 then
        ( "You were here yesterday.", "You wrote this yesterday" )

    else if apart < 7 then
        ( "It has been " ++ word apart ++ " days."
        , "You wrote this on " ++ (Quiet.dayLine file |> String.words |> List.head |> Maybe.withDefault "")
        )

    else
        ( "It has been a while.", "You wrote this on " ++ Quiet.shortDay file )


view : { pick : String -> Int -> msg, fresh : msg } -> String -> Maybe (List Store.PagePreview) -> Html msg
view on today loaded =
    let
        fresh kind =
            Button.view kind [ Events.onClick on.fresh ] [ text "Start fresh" ]

        choices =
            div [ Attr.class "rest-choices" ]
    in
    div [ Attr.class "rest where-was-i" ]
        (case loaded of
            Nothing ->
                [ choices [ fresh Button.Plain ] ]

            Just pages ->
                case latest pages of
                    Nothing ->
                        [ h2 [ Attr.class "rest-title" ] [ text "Welcome" ]
                        , p [] [ text "There is nothing to pick up yet." ]
                        , choices [ fresh Button.Primary ]
                        ]

                    Just found ->
                        let
                            ( since, wrote ) =
                                said today found.file
                        in
                        [ h2 [ Attr.class "rest-title" ] [ text "Welcome back" ]
                        , p [ Attr.class "rest-day" ] [ text (since ++ " Nothing is overdue here.") ]
                        , h3 [] [ text "You were in the middle of" ]
                        , button [ Attr.class "flower-card", Attr.type_ "button", Events.onClick (on.pick found.file found.id) ]
                            [ Flora.flower False
                                (if found.orgId == "" then
                                    Flora.Sprout

                                 else
                                    Garden.flowerOf found.orgId
                                )
                            , span [ Attr.class "card-text" ]
                                [ span [ Attr.class "card-words" ] [ text (Links.display (Tuple.first (Links.takeTags found.title))) ]
                                , span [ Attr.class "card-place" ] [ text wrote ]
                                ]
                            ]
                        , case tags pages of
                            [] ->
                                text ""

                            some ->
                                div []
                                    [ h3 [] [ text "Lately on your mind" ]
                                    , div [ Attr.class "lately" ]
                                        (List.map
                                            (\( tag, at ) ->
                                                Button.view Button.Plain [ Events.onClick (on.pick at.file at.id) ] [ text tag ]
                                            )
                                            some
                                        )
                                    ]
                        , choices
                            [ Button.view Button.Primary [ Events.onClick (on.pick found.file found.id) ] [ text "Pick it up" ]
                            , fresh Button.Ghost
                            ]
                        ]
        )
