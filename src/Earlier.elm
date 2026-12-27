module Earlier exposing (earlierView, daysOf, beside)

{-| Earlier pages as little garden beds, after mockup 10: each page shows its
flowers and its first thought, newest day first, and then the files. One day can be
opened, and turned to the day before or after it (mockup 58).

@docs earlierView, daysOf, beside

-}

import Due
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
import Rooms
import Store


{-| The thoughts to draw a page from: the open page's own, which are the newest,
or what the store sent. Nothing while the store has not answered.
-}
thoughtsOf : Model -> String -> Maybe (List Store.Preview)
thoughtsOf model name =
    if name == model.fileName then
        Just (List.map preview model.items)

    else
        Maybe.map
            (List.filter (\page -> page.file == name) >> List.concatMap .thoughts)
            model.previews


preview : Item -> Store.Preview
preview item =
    { title = item.title, orgId = item.orgId, id = item.id, tags = item.tags, keyword = item.keyword }


bed : Model -> String -> Html Msg
bed model name =
    let
        ( flowers, words ) =
            case thoughtsOf model name of
                Nothing ->
                    ( [], "…" )

                Just [] ->
                    ( [], "Nothing growing here now" )

                Just (first :: rest) ->
                    ( List.map (\thought -> Flora.flower False (Garden.flowerOf thought.orgId)) (List.take 3 (first :: rest))
                    , Links.display first.title
                    )
    in
    li []
        [ button [ Attr.class "bed", Attr.type_ "button", Events.onClick (OpenPage name) ]
            [ span [ Attr.class "bed-flowers" ] flowers
            , span [ Attr.class "bed-words" ] [ text words ]
            ]
        ]


{-| The dated pages by day, newest day first, each day's pages in the order they were begun.
-}
daysOf : List String -> List ( String, List String )
daysOf files =
    let
        pageOrder name =
            ( String.left 10 name, String.toInt (String.trim (String.replace ".org" "" (String.dropLeft 19 name))) |> Maybe.withDefault 1 )

        add name groups =
            case groups of
                ( day, members ) :: others ->
                    if day == String.left 10 name then
                        ( day, name :: members ) :: others

                    else
                        ( String.left 10 name, [ name ] ) :: groups

                [] ->
                    [ ( String.left 10 name, [ name ] ) ]
    in
    -- From the right, so each day's pages keep their order. The days then come out oldest first.
    List.sortBy pageOrder (List.filter Rooms.isDatedPage files)
        |> List.foldr add []
        |> List.reverse


{-| The nearest day with pages before this one, and the nearest after it.
-}
beside : String -> List String -> ( Maybe String, Maybe String )
beside day files =
    let
        days =
            List.map Tuple.first (daysOf files)
    in
    ( List.filter (\other -> other < day) days |> List.maximum
    , List.filter (\other -> other > day) days |> List.minimum
    )


{-| The list of days, or the one that is open.
-}
earlierView : Model -> Html Msg
earlierView model =
    case model.turnedTo of
        Just day ->
            dayView model day

        Nothing ->
            listView model


dayView : Model -> String -> Html Msg
dayView model day =
    let
        today =
            Due.today model.zone model.nowMillis

        ( before, after ) =
            beside day model.files

        pages =
            daysOf model.files |> List.filter (Tuple.first >> (==) day) |> List.concatMap Tuple.second

        turn name drawing target =
            button
                (Attr.class "turn"
                    :: Attr.type_ "button"
                    :: Attr.attribute "aria-label" name
                    :: (case target of
                            Just other ->
                                [ Events.onClick (TurnToDay other) ]

                            Nothing ->
                                [ Attr.disabled True ]
                       )
                )
                [ Flora.icon drawing ]
    in
    div [ Attr.class "earlier" ]
        [ backButton
        , div [ Attr.class "turning" ]
            [ turn "Earlier day" "M14 6l-6 6 6 6" before
            , h2 [ Attr.class "rest-title", Attr.attribute "aria-live" "polite" ]
                [ text
                    (if day == today then
                        "Today"

                     else
                        Due.weekdayName day
                    )
                , span [ Attr.class "turning-date" ] [ text (Due.dayMonth today day) ]
                ]
            , turn "Later day" "M10 6l6 6-6 6" after
            ]
        , div [ Attr.class "earlier-days" ]
            (List.indexedMap (dayPage model (List.length pages > 1)) pages)
        , case List.reverse pages of
            newest :: _ ->
                div [ Attr.class "rest-choices" ]
                    [ Button.view Button.Primary [ Events.onClick (WriteOn newest) ] [ text "Keep writing here" ] ]

            [] ->
                p [ Attr.class "empty" ] [ text "Nothing here now." ]
        ]


{-| The thoughts of one page. Its number is said only when the day has more pages.
-}
dayPage : Model -> Bool -> Int -> String -> Html Msg
dayPage model several at name =
    let
        title =
            "Page " ++ String.fromInt (at + 1)

        thought found =
            li [ Attr.class "soon-thought" ]
                [ button
                    [ Attr.type_ "button"
                    , Events.onClick (GoToThought { file = name, id = found.id, title = found.title, keyword = found.keyword, dried = False })
                    ]
                    [ Flora.state found.keyword, span [ Attr.class "soon-words" ] [ text (Links.display found.title) ] ]
                ]
    in
    section []
        [ if several then
            h3 [] [ text title ]

          else
            text ""
        , case thoughtsOf model name of
            Nothing ->
                p [ Attr.class "empty", Attr.attribute "role" "status" ] [ text "Gathering..." ]

            Just [] ->
                p [ Attr.class "empty" ] [ text "Nothing growing here now" ]

            Just found ->
                ul [ Attr.class "day-thoughts", Attr.attribute "aria-label" title ] (List.map thought found)
        ]


backButton : Html Msg
backButton =
    div [ Attr.class "flower-nav" ]
        [ Button.view Button.Plain [ Events.onClick LeaveRoom ] [ Flora.icon "M14 6l-6 6 6 6", text "Back" ] ]


{-| No counts, and days without a page are simply not there.
-}
listView : Model -> Html Msg
listView model =
    let
        ( dated, named ) =
            List.partition Rooms.isDatedPage (List.filter ((/=) "") model.files)

        days =
            daysOf model.files

        today =
            Due.today model.zone model.nowMillis

        dayTitle day =
            if day == today then
                "Today"

            else
                Quiet.dayLine day

        group title_ class_ entries =
            section []
                [ h3 [] [ text title_ ]
                , ul [ Attr.class class_, Attr.attribute "aria-label" title_ ] entries
                ]

        fileButton name =
            li []
                [ Button.view Button.Ghost
                    [ Events.onClick (OpenPage name) ]
                    [ Flora.icon "M4 8h16l-2 11H6zM8 8l3-4M16 8l-3-4", text (String.replace ".org" "" name) ]
                ]
    in
    div [ Attr.class "earlier" ]
        [ backButton
        , h2 [ Attr.class "rest-title" ] [ text "Earlier pages" ]
        , if List.isEmpty dated && List.isEmpty named then
            p [ Attr.class "empty" ] [ text "Nothing here yet. Your first thought starts a page." ]

          else
            div [ Attr.class "earlier-days" ]
                (List.map
                    (\( day, names ) ->
                        section []
                            [ h3 []
                                [ button [ Attr.class "day-door", Attr.type_ "button", Events.onClick (TurnToDay day) ]
                                    [ text (dayTitle day), Flora.icon "M10 6l6 6-6 6" ]
                                ]
                            , ul [ Attr.class "beds", Attr.attribute "aria-label" (dayTitle day) ] (List.map (bed model) (List.reverse names))
                            ]
                    )
                    days
                    ++ (if List.isEmpty named then
                            []

                        else
                            [ group "Your files" "earlier-list" (List.map fileButton named) ]
                       )
                )
        , Html.nav [ Attr.class "doors", Attr.attribute "aria-label" "Other rooms" ]
            [ Button.view Button.Plain [ Events.onClick OpenSoon ] [ Flora.icon "M19 14.5A8 8 0 0 1 9.5 5a7.5 7.5 0 1 0 9.500 9.500z", text "Soon" ]
            , Button.view Button.Plain [ Events.onClick OpenBook ] [ Flora.icon "M12 6c-2-2-5-2-8-1v13c3-1 6-1 8 1 2-2 5-2 8-1V5c-3-1-6-1-8 1zM12 6v13", text "Book" ]
            , Button.view Button.Plain [ Events.onClick GoToFiles ] [ Flora.icon "M4 8h16l-2 11H6zM8 8l3-4M16 8l-3-4", text "Files" ]
            ]
        ]
