module Again exposing (Choice, choices, comesBack, cookieOf, finish, give, parse, promise, rhythms, words)

{-| Thoughts that come back after they are done (OML0107), as org writes them: a
repeater after the day, like `DEADLINE: <2027-01-03 Sun .+1w>`.

  - `.+1w` a week after it was done
  - `++1w` the next one that is still to come, never the missed ones
  - `+1w` exactly one week on, which Emacs knows too

Finishing such a thought moves its day and leaves it to do. There is always one of it.

@docs Choice, choices, comesBack, cookieOf, finish, give, parse, promise, rhythms, words

-}

import Due
import Outline exposing (Item)


type alias Repeat =
    { kind : Kind
    , count : Int
    , unit : Unit
    }


type Kind
    = AfterDone
    | NextOne
    | EachOne


type Unit
    = Day
    | Week
    | Month
    | Year



-- READING AND WRITING


{-| Change what stands between `marker` and `>` on a planning line.
-}
mapStamps : String -> (String -> String) -> String -> String
mapStamps marker change line =
    if not (Due.isPlanning line) then
        line

    else
        case String.split marker line of
            first :: stamps ->
                first
                    :: List.map
                        (\piece ->
                            case String.split ">" piece of
                                inside :: ((_ :: _) as rest) ->
                                    String.join ">" (change inside :: rest)

                                _ ->
                                    piece
                        )
                        stamps
                    |> String.join marker

            [] ->
                line


stamps_ : String -> String -> List String
stamps_ marker keep =
    String.split "\n" keep
        |> List.filter Due.isPlanning
        |> List.concatMap (String.split marker >> List.drop 1)
        |> List.filter (String.contains ">")
        |> List.filterMap (String.split ">" >> List.head)


deadline : String
deadline =
    "DEADLINE: <"


{-| A word like `.+2w`. A habit's `.+2d/4d` repeats like `.+2d`. Hours are left to Emacs.
-}
readCookie : String -> Maybe Repeat
readCookie word =
    let
        body =
            String.split "/" word |> List.head |> Maybe.withDefault ""

        read kind marks =
            let
                rest =
                    String.dropLeft (String.length marks) body
            in
            case ( String.toInt (String.dropRight 1 rest), unitOf (String.right 1 rest) ) of
                ( Just count, Just unit ) ->
                    if count > 0 && count < 1000 && String.all Char.isDigit (String.dropRight 1 rest) then
                        Just { kind = kind, count = count, unit = unit }

                    else
                        Nothing

                _ ->
                    Nothing
    in
    if String.startsWith ".+" body then
        read AfterDone ".+"

    else if String.startsWith "++" body then
        read NextOne "++"

    else if String.startsWith "+" body then
        read EachOne "+"

    else
        Nothing


unitOf : String -> Maybe Unit
unitOf letter =
    case letter of
        "d" ->
            Just Day

        "w" ->
            Just Week

        "m" ->
            Just Month

        "y" ->
            Just Year

        _ ->
            Nothing


inStamp : String -> Maybe ( String, Repeat )
inStamp stamp =
    String.words stamp
        |> List.filterMap (\word -> readCookie word |> Maybe.map (Tuple.pair word))
        |> List.head


{-| The repeater beside a thought's day, as org writes it, or "" when it has none.
-}
cookieOf : String -> String
cookieOf keep =
    stamps_ deadline keep
        |> List.filterMap inStamp
        |> List.head
        |> Maybe.map Tuple.first
        |> Maybe.withDefault ""


{-| Let a thought come back in this rhythm, or just once with "". One without a day
begins today. Its time and its warning days stay.
-}
give : String -> String -> String -> String
give today cookie keep =
    let
        dated =
            if Due.of_ keep == Nothing && cookie /= "" then
                Due.set (Just today) keep

            else
                keep

        change stamp =
            let
                others =
                    List.filter (\word -> readCookie word == Nothing) (String.words stamp)

                ( warnings, before ) =
                    List.partition (\word -> String.startsWith "-" word) others
            in
            String.join " " (List.filter ((/=) "") (before ++ cookie :: warnings))
    in
    String.split "\n" dated
        |> List.map (mapStamps deadline change)
        |> String.join "\n"



-- FINISHING


{-| The kept lines after the thought was done today, and the day it comes back.
Nothing when it does not. A repeating `SCHEDULED:` day moves too, as in Emacs.
-}
comesBack : String -> String -> Maybe ( String, String )
comesBack today keep =
    let
        dateOf stamp =
            Due.parse "" (String.left 10 stamp) |> Maybe.andThen identity

        moved stamp =
            Maybe.map2 (\date ( _, by ) -> next today by date) (dateOf stamp) (inStamp stamp)

        change stamp =
            case moved stamp of
                Just date ->
                    String.join " "
                        (date
                            :: String.left 3 (Due.weekdayName date)
                            :: (String.words stamp |> List.drop 1 |> List.filter (not << String.all Char.isAlpha))
                        )

                Nothing ->
                    stamp
    in
    (stamps_ deadline keep ++ stamps_ "<" keep)
        |> List.filterMap moved
        |> List.head
        |> Maybe.map
            (Tuple.pair
                (String.split "\n" keep
                    |> List.map (mapStamps "<" change)
                    |> String.join "\n"
                )
            )


next : String -> Repeat -> String -> String
next today by date =
    let
        step times from =
            case by.unit of
                Day ->
                    Due.addDays (times * by.count) from

                Week ->
                    Due.addDays (7 * times * by.count) from

                Month ->
                    Due.addMonths (times * by.count) from

                Year ->
                    Due.addMonths (12 * times * by.count) from

        firstAfterToday times =
            if step times date > today then
                step times date

            else
                firstAfterToday (times + 1)
    in
    case by.kind of
        AfterDone ->
            step 1 today

        EachOne ->
            step 1 date

        NextOne ->
            firstAfterToday 1


{-| Finish the item at `index` when it comes back: its day moves, and it and its steps
are to do again. A step with a rhythm of its own moves along when its day has come.
Also what to say about it. Nothing when it stays done.
-}
finish : String -> Int -> List Item -> Maybe ( String, List Item )
finish today index items =
    let
        end =
            Outline.subtreeEnd index items

        renewed at item =
            if at < index || at >= end || (Outline.isNote item && at /= index) then
                item

            else
                { item
                    | keyword = Outline.Todo
                    , word = ""
                    , keep =
                        if at == index || (Due.of_ item.keep |> Maybe.map (\day -> day <= today) |> Maybe.withDefault False) then
                            comesBack today item.keep |> Maybe.map Tuple.first |> Maybe.withDefault item.keep

                        else
                            item.keep
                }
    in
    List.drop index items
        |> List.head
        |> Maybe.andThen (\item -> comesBack today item.keep)
        |> Maybe.map (\( _, day ) -> ( farewell today day, List.indexedMap renewed items ))


farewell : String -> String -> String
farewell today day =
    if day <= today then
        "Done. The next one is from " ++ Due.dayMonth today day

    else if day == Due.addDays 1 today then
        "Done. It comes back tomorrow"

    else if day < Due.addDays 7 today then
        "Done. It comes back on " ++ Due.weekdayName day

    else
        "Done. It comes back on " ++ Due.dayMonth today day



-- WORDS


{-| A thought's day and its rhythm: "today, then a week after you do it".
-}
words : String -> String -> String -> String
words today day keep =
    case readCookie (cookieOf keep) of
        Nothing ->
            Due.words today day

        Just by ->
            let
                when =
                    if Due.isPast today day then
                        "from " ++ Due.dayMonth today day ++ ", still here"

                    else if String.startsWith "by " (Due.words today day) then
                        String.dropLeft 3 (Due.words today day)

                    else
                        Due.words today day
            in
            when
                ++ (if by.kind == AfterDone then
                        ", then "

                    else
                        ", "
                   )
                ++ rhythm by


rhythm : Repeat -> String
rhythm by =
    let
        ( one, many ) =
            case by.unit of
                Day ->
                    ( "day", "days" )

                Week ->
                    ( "week", "weeks" )

                Month ->
                    ( "month", "months" )

                Year ->
                    ( "year", "years" )
    in
    case ( by.kind, by.count ) of
        ( AfterDone, 1 ) ->
            "a " ++ one ++ " after you do it"

        ( AfterDone, count ) ->
            String.fromInt count ++ " " ++ many ++ " after you do it"

        ( _, 1 ) ->
            "every " ++ one

        ( _, 2 ) ->
            "every second " ++ one

        ( _, count ) ->
            "every " ++ String.fromInt count ++ " " ++ many


{-| What was just chosen: "It comes back every Sunday".
-}
promise : String -> String -> String
promise day cookie =
    case readCookie cookie of
        Nothing ->
            "Just this once"

        Just by ->
            "It comes back "
                ++ (if by.kind /= AfterDone && by.unit == Week && by.count == 1 then
                        "every " ++ Due.weekdayName day

                    else
                        rhythm by
                   )



-- CHOOSING


type alias Choice =
    { words : String, hint : String, cookie : String }


{-| The first choices, for a thought on this day.
-}
choices : String -> List Choice
choices day =
    [ Choice "Just this once" "then it is done" ""
    , Choice "A week after I do it" "early or late, both are fine" ".+1w"
    , Choice ("Every " ++ Due.weekdayName day) "the next one, never the missed ones" "++1w"
    ]


{-| And the other rhythms. One written in Emacs, or typed, stands with them.
-}
rhythms : String -> String -> List Choice
rhythms day cookie =
    let
        others =
            [ Choice "A day after I do it" "" ".+1d"
            , Choice "Two weeks after I do it" "" ".+2w"
            , Choice "A month after I do it" "" ".+1m"
            , Choice "Every day" "" "++1d"
            , Choice "Every second week" "" "++2w"
            , Choice "Every month" "" "++1m"
            , Choice "Every year" "" "++1y"
            ]

        known =
            List.map .cookie (choices day ++ others)
    in
    case ( List.member cookie known, readCookie cookie ) of
        ( False, Just by ) ->
            Choice (capital (rhythm by)) "as it is now" cookie :: others

        _ ->
            others


capital : String -> String
capital text =
    String.toUpper (String.left 1 text) ++ String.dropLeft 1 text


{-| What was typed after `:again`: `week`, `2 weeks`, `every 2 weeks`, `sunday`, `none`,
or a repeater as org writes it. A weekday also says which day it begins on.
-}
parse : String -> Maybe { cookie : String, weekday : Maybe Int }
parse typed =
    let
        text =
            String.toLower (String.trim typed)

        ( kind, said ) =
            if String.startsWith "every " text then
                ( "++", String.dropLeft 6 text )

            else
                ( ".+", text )

        plain cookie =
            { cookie = cookie, weekday = Nothing }

        counted count unit =
            let
                singular =
                    if String.endsWith "s" unit then
                        String.dropRight 1 unit

                    else
                        unit

                cookie =
                    kind ++ count ++ String.left 1 singular
            in
            if List.member singular [ "day", "week", "month", "year" ] && readCookie cookie /= Nothing then
                Just (plain cookie)

            else
                Nothing
    in
    if List.member text [ "none", "no", "once" ] then
        Just (plain "")

    else if readCookie text /= Nothing then
        Just (plain text)

    else
        case ( Due.weekdayNamed said, String.words said ) of
            ( Just weekday, _ ) ->
                Just { cookie = "++1w", weekday = Just weekday }

            ( _, [ unit ] ) ->
                counted "1" unit

            ( _, [ "second", unit ] ) ->
                counted "2" unit

            ( _, [ count, unit ] ) ->
                counted count unit

            _ ->
                Nothing
