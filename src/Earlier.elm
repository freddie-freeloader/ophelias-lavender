module Earlier exposing (earlierView)

{-| Earlier pages as little garden beds, after mockup 10: each page shows its
flowers and its first thought, newest day first, and then the files.

@docs earlierView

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
import Rooms
import Store
import Time
import Timestamp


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
    { title = item.title, orgId = item.orgId, id = item.id, tags = item.tags }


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


{-| No counts, and days without a page are simply not there.
-}
earlierView : Model -> Html Msg
earlierView model =
    let
        ( dated, named ) =
            List.partition Rooms.isDatedPage (List.filter ((/=) "") model.files)

        -- Oldest first, and a day's first page before its second; the fold turns this round.
        pageOrder name =
            ( String.left 10 name, String.toInt (String.trim (String.replace ".org" "" (String.dropLeft 19 name))) |> Maybe.withDefault 1 )

        days =
            List.foldl
                (\name groups ->
                    let
                        day =
                            String.left 10 name
                    in
                    case groups of
                        ( current, members ) :: others ->
                            if current == day then
                                ( current, name :: members ) :: others

                            else
                                ( day, [ name ] ) :: groups

                        [] ->
                            [ ( day, [ name ] ) ]
                )
                []
                (List.sortBy pageOrder dated)

        today =
            Timestamp.localDate model.zone (Time.millisToPosix model.nowMillis)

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
        [ div [ Attr.class "flower-nav" ]
            [ Button.view Button.Plain [ Events.onClick LeaveRoom ] [ Flora.icon "M14 6l-6 6 6 6", text "Back" ] ]
        , h2 [ Attr.class "rest-title" ] [ text "Earlier pages" ]
        , if List.isEmpty dated && List.isEmpty named then
            p [ Attr.class "empty" ] [ text "Nothing here yet. Your first thought starts a page." ]

          else
            div [ Attr.class "earlier-days" ]
                (List.map (\( day, names ) -> group (dayTitle day) "beds" (List.map (bed model) names)) days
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
