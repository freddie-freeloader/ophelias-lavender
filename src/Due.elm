module Due exposing (of_, set, isPlanning, words, isPast, parse, today, addDays, addMonths, nextWeekday, nextWeek, weekdayName, weekdayNamed, dayMonth)

{-| A thought's day, kept as an org `DEADLINE:` line among its kept lines, so it is
saved, exported and read back like the rest. Days are `YYYY-MM-DD`.

The words for it never scold: a day that has gone by is still here.

@docs of_, set, isPlanning, words, isPast, parse, today, addDays, addMonths, nextWeekday, nextWeek, weekdayName, weekdayNamed, dayMonth

-}

import Time
import Timestamp


marker : String
marker =
    "DEADLINE: <"


{-| Whether an org line holds a thought's dates.
-}
isPlanning : String -> Bool
isPlanning line =
    List.any (\word -> String.startsWith word (String.trim line)) [ "SCHEDULED:", "DEADLINE:", "CLOSED:" ]


{-| What stands between `DEADLINE: <` and `>` on a planning line.
-}
stampOf : String -> Maybe String
stampOf line =
    if not (isPlanning line) then
        Nothing

    else
        case String.indexes marker line of
            start :: _ ->
                let
                    rest =
                        String.dropLeft (start + String.length marker) line
                in
                String.indexes ">" rest
                    |> List.head
                    |> Maybe.map (\end -> String.left end rest)

            [] ->
                Nothing


{-| The day in a thought's kept lines, if it has one.
-}
of_ : String -> Maybe String
of_ keep =
    String.split "\n" keep
        |> List.filterMap stampOf
        |> List.head
        |> Maybe.map (String.left 10)
        |> Maybe.andThen valid


{-| The kept lines with this day, or with none. A time or a repeater written in
Emacs stays with the new day, and other planning dates are left as they are.
-}
set : Maybe String -> String -> String
set day keep =
    let
        lines =
            if keep == "" then
                []

            else
                String.split "\n" (dropFinalNewline keep)

        stamped date rest =
            marker ++ String.join " " (date :: String.left 3 (weekdayName date) :: rest) ++ ">"

        replace line =
            case stampOf line of
                Nothing ->
                    line

                Just old ->
                    let
                        -- After the date and the day's name: a time, a repeater.
                        rest =
                            String.words old
                                |> List.drop 1
                                |> List.filter (\word -> not (String.all Char.isAlpha word))

                        new =
                            case day of
                                Just date ->
                                    stamped date rest

                                Nothing ->
                                    ""
                    in
                    String.trim (String.replace (marker ++ old ++ ">") new line)

        changed =
            if List.any (\line -> stampOf line /= Nothing) lines then
                List.map replace lines |> List.filter (\line -> line /= "")

            else
                case ( day, lines ) of
                    ( Nothing, _ ) ->
                        lines

                    ( Just date, first :: others ) ->
                        if isPlanning first then
                            (first ++ " " ++ stamped date []) :: others

                        else
                            stamped date [] :: lines

                    ( Just date, [] ) ->
                        [ stamped date [] ]
    in
    String.concat (List.map (\line -> line ++ "\n") changed)


dropFinalNewline : String -> String
dropFinalNewline text =
    if String.endsWith "\n" text then
        String.dropRight 1 text

    else
        text



-- THE CALENDAR


{-| Today's date where the person is.
-}
today : Time.Zone -> Int -> String
today zone millis =
    Timestamp.localDate zone (Time.millisToPosix millis)


{-| Days since 1 January 1970.
-}
toNumber : String -> Int
toNumber date =
    case List.map String.toInt (String.split "-" date) of
        [ Just year, Just month, Just day ] ->
            let
                y =
                    if month <= 2 then
                        year - 1

                    else
                        year

                era =
                    y // 400

                yoe =
                    y - era * 400

                doy =
                    (153 * modBy 12 (month + 9) + 2) // 5 + day - 1

                doe =
                    yoe * 365 + yoe // 4 - yoe // 100 + doy
            in
            era * 146097 + doe - 719468

        _ ->
            0


fromNumber : Int -> String
fromNumber number =
    Timestamp.localDate Time.utc (Time.millisToPosix (number * 86400000))


{-| The text, when it is a date that exists, from 1970 on.
-}
valid : String -> Maybe String
valid text =
    if String.length text == 10 && toNumber text >= 0 && fromNumber (toNumber text) == text then
        Just text

    else
        Nothing


addDays : Int -> String -> String
addDays days date =
    fromNumber (toNumber date + days)


{-| The same day some months on. A month too short for it gives its last day.
-}
addMonths : Int -> String -> String
addMonths months date =
    case List.filterMap String.toInt (String.split "-" date) of
        [ year, month, day ] ->
            let
                all =
                    year * 12 + month - 1 + months

                first =
                    String.padLeft 4 '0' (String.fromInt (all // 12)) ++ "-" ++ String.padLeft 2 '0' (String.fromInt (modBy 12 all + 1)) ++ "-01"

                wanted =
                    addDays (day - 1) first
            in
            if String.left 7 wanted == String.left 7 first then
                wanted

            else
                -- It ran over into the next month.
                addDays -1 (String.left 8 wanted ++ "01")

        _ ->
            date


weekdays : List String
weekdays =
    [ "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" ]


{-| 0 is Monday. 1 January 1970 was a Thursday.
-}
weekday : String -> Int
weekday date =
    modBy 7 (toNumber date + 3)


weekdayName : String -> String
weekdayName date =
    List.drop (weekday date) weekdays |> List.head |> Maybe.withDefault ""


{-| "sunday" or "sun", as 6.
-}
weekdayNamed : String -> Maybe Int
weekdayNamed said =
    weekdays
        |> List.indexedMap Tuple.pair
        |> List.filter
            (\( _, name ) ->
                let
                    full =
                        String.toLower name
                in
                said == full || said == String.left 3 full
            )
        |> List.head
        |> Maybe.map Tuple.first


{-| The next such weekday after `date`, 0 for Monday.
-}
nextWeekday : Int -> String -> String
nextWeekday wanted date =
    addDays (modBy 7 (wanted - weekday date - 1) + 1) date


{-| Next Monday, but never tomorrow: on a Sunday it is the one after.
-}
nextWeek : String -> String
nextWeek date =
    let
        monday =
            nextWeekday 0 date
    in
    if monday == addDays 1 date then
        addDays 7 monday

    else
        monday


{-| "4 January", with the year when it is not this one.
-}
dayMonth : String -> String -> String
dayMonth now date =
    let
        months =
            [ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" ]

        month =
            String.toInt (String.slice 5 7 date) |> Maybe.withDefault 1

        day =
            String.toInt (String.right 2 date) |> Maybe.withDefault 1
    in
    String.fromInt day
        ++ " "
        ++ (List.drop (month - 1) months |> List.head |> Maybe.withDefault "")
        ++ (if String.left 4 now == String.left 4 date then
                ""

            else
                " " ++ String.left 4 date
           )



-- WORDS


isPast : String -> String -> Bool
isPast now date =
    toNumber date < toNumber now


{-| How a day is said, seen from `now`.
-}
words : String -> String -> String
words now date =
    let
        away =
            toNumber date - toNumber now
    in
    if away < 0 then
        "from " ++ dayMonth now date ++ ", still here when you're ready"

    else if away == 0 then
        "today"

    else if away == 1 then
        "tomorrow"

    else if away < 7 then
        "by " ++ weekdayName date

    else
        "by " ++ dayMonth now date


{-| What was typed after `:due`. `Just Nothing` takes the day away; `Nothing` is
a day that was not understood.
-}
parse : String -> String -> Maybe (Maybe String)
parse now typed =
    let
        text =
            String.toLower (String.trim typed)

        said =
            if String.startsWith "by " text then
                String.dropLeft 3 text

            else
                text

        named =
            weekdayNamed said
    in
    case ( said, named ) of
        ( "none", _ ) ->
            Just Nothing

        ( "today", _ ) ->
            Just (Just now)

        ( "tomorrow", _ ) ->
            Just (Just (addDays 1 now))

        ( "next week", _ ) ->
            Just (Just (nextWeek now))

        ( _, Just index ) ->
            Just (Just (nextWeekday index now))

        _ ->
            Maybe.map Just (valid said)
