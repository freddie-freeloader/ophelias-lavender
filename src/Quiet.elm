module Quiet exposing (earlierView, heading)

{-| The quiet screens that are not the garden or the book.

@docs earlierView, heading

-}

import Flowers.Button as Button
import Html exposing (Html, div, h2, h3, li, p, section, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Model exposing (Model, Msg(..))
import Rooms
import Time
import Timestamp


{-| The garden's title: today's page is "Thoughts from today", another page is named.
-}
heading : Model -> String
heading model =
    let
        today =
            Timestamp.localDate model.zone (Time.millisToPosix model.nowMillis)
    in
    if model.fileName == "" || String.startsWith today model.fileName then
        "Thoughts from today"

    else
        String.replace ".org" "" model.fileName


pageButton : String -> String -> Html Msg
pageButton name label_ =
    li [] [ Button.view Button.Plain [ Events.onClick (OpenPage name) ] [ text label_ ] ]


{-| Earlier pages, newest day first, and then the files. No counts, and empty days
are simply not there.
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

        pageLabel name =
            case String.trim (String.replace ".org" "" (String.dropLeft 19 name)) of
                "" ->
                    "First page"

                number ->
                    "Page " ++ number

        list title buttons =
            section []
                [ h3 [] [ text title ]
                , ul [ Attr.class "earlier-list", Attr.attribute "aria-label" title ] buttons
                ]
    in
    div [ Attr.class "earlier" ]
        [ h2 [ Attr.class "rest-title" ] [ text "Earlier pages" ]
        , if List.isEmpty dated && List.isEmpty named then
            p [ Attr.class "empty" ] [ text "Nothing here yet. Your first thought starts a page." ]

          else
            div []
                (List.map (\( day, names ) -> list day (List.map (\name -> pageButton name (pageLabel name)) names)) days
                    ++ (if List.isEmpty named then
                            []

                        else
                            [ list "Your files" (List.map (\name -> pageButton name (String.replace ".org" "" name)) named) ]
                       )
                )
        , div [ Attr.class "rest-choices" ]
            [ Button.view Button.Ghost [ Events.onClick LeaveRoom ] [ text "Back" ]
            , Button.view Button.Plain [ Events.onClick OpenBook ] [ text "Book" ]
            , Button.view Button.Plain [ Events.onClick GoToFiles ] [ text "Files" ]
            ]
        ]
