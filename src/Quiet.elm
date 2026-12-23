module Quiet exposing (dayLine, earlierView, heading, shortDay)

{-| The quiet screens that are not the garden or the book.

@docs dayLine, earlierView, heading, shortDay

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


monthNames : List String
monthNames =
    [ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" ]


{-| "23 December", from a name that starts `YYYY-MM-DD`.
-}
shortDay : String -> String
shortDay name =
    case List.map String.toInt (String.split "-" (String.left 10 name)) of
        [ Just _, Just month, Just day ] ->
            String.fromInt day ++ " " ++ (List.head (List.drop (month - 1) monthNames) |> Maybe.withDefault "")

        _ ->
            ""


{-| "Wednesday 23 December" for a dated page, and nothing for a named file.
-}
dayLine : String -> String
dayLine name =
    case List.map String.toInt (String.split "-" (String.left 10 name)) of
        [ Just year, Just month, Just day ] ->
            let
                -- Sakamoto's method: 0 is Sunday.
                y =
                    if month < 3 then
                        year - 1

                    else
                        year

                offset =
                    List.head (List.drop (month - 1) [ 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 ]) |> Maybe.withDefault 0

                weekday =
                    modBy 7 (y + y // 4 - y // 100 + y // 400 + offset + day)

                word =
                    List.head (List.drop weekday [ "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" ]) |> Maybe.withDefault ""
            in
            word ++ " " ++ shortDay name

        _ ->
            ""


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
