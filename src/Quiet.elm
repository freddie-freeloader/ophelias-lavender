module Quiet exposing (dayLine, heading, shortDay)

{-| The words the quiet screens use for days and pages.

@docs dayLine, heading, shortDay

-}

import Model exposing (Model)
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
