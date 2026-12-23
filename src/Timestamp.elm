module Timestamp exposing (fromPosix, localDate)

{-| Timestamps as text, in UTC, in the form the JMAP server uses:
`2026-12-23T14:04:26.461Z`. Text in this form sorts in time order, so the
newer of two stamps is the greater string.

@docs fromPosix, localDate

-}

import Time


{-| The time as `YYYY-MM-DDTHH:MM:SS.mmmZ`.
-}
fromPosix : Time.Posix -> String
fromPosix posix =
    String.join ""
        [ pad 4 (Time.toYear Time.utc posix)
        , "-"
        , pad 2 (monthNumber (Time.toMonth Time.utc posix))
        , "-"
        , pad 2 (Time.toDay Time.utc posix)
        , "T"
        , pad 2 (Time.toHour Time.utc posix)
        , ":"
        , pad 2 (Time.toMinute Time.utc posix)
        , ":"
        , pad 2 (Time.toSecond Time.utc posix)
        , "."
        , pad 3 (Time.toMillis Time.utc posix)
        , "Z"
        ]


{-| The date in a time zone, as `YYYY-MM-DD`.
-}
localDate : Time.Zone -> Time.Posix -> String
localDate zone posix =
    String.join "-"
        [ pad 4 (Time.toYear zone posix)
        , pad 2 (monthNumber (Time.toMonth zone posix))
        , pad 2 (Time.toDay zone posix)
        ]


pad : Int -> Int -> String
pad width number =
    String.padLeft width '0' (String.fromInt number)


monthNumber : Time.Month -> Int
monthNumber month =
    case month of
        Time.Jan ->
            1

        Time.Feb ->
            2

        Time.Mar ->
            3

        Time.Apr ->
            4

        Time.May ->
            5

        Time.Jun ->
            6

        Time.Jul ->
            7

        Time.Aug ->
            8

        Time.Sep ->
            9

        Time.Oct ->
            10

        Time.Nov ->
            11

        Time.Dec ->
            12
