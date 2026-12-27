module DueTest exposing (suite)

{-| A thought's day is an org `DEADLINE:` line (OML0011).
-}

import Due
import Expect
import Org
import Test exposing (Test, describe, test)


sunday : String
sunday =
    "2026-12-27"


suite : Test
suite =
    describe "days"
        [ test "a day is written as org writes it, and read back" <|
            \_ ->
                Due.set (Just "2027-01-01") ""
                    |> Expect.all
                        [ Expect.equal "DEADLINE: <2027-01-01 Fri>\n"
                        , Due.of_ >> Expect.equal (Just "2027-01-01")
                        ]
        , test "it goes on the planning line, before the drawer" <|
            \_ ->
                Due.set (Just "2027-01-01") "SCHEDULED: <2026-12-30 Wed>\n:PROPERTIES:\n:ID: a\n:END:\n"
                    |> Expect.equal "SCHEDULED: <2026-12-30 Wed> DEADLINE: <2027-01-01 Fri>\n:PROPERTIES:\n:ID: a\n:END:\n"
        , test "a time and a repeater written in Emacs stay" <|
            \_ ->
                Due.set (Just "2027-01-05") "DEADLINE: <2027-01-01 Fri 10:00 +1w>\n"
                    |> Expect.equal "DEADLINE: <2027-01-05 Tue 10:00 +1w>\n"
        , test "taking the day away leaves the rest" <|
            \_ ->
                Due.set Nothing "CLOSED: [2026-12-01 Tue] DEADLINE: <2027-01-01 Fri>\n:PROPERTIES:\n:ID: a\n:END:\n"
                    |> Expect.equal "CLOSED: [2026-12-01 Tue]\n:PROPERTIES:\n:ID: a\n:END:\n"
        , test "a new id drawer goes after the planning line" <|
            \_ ->
                Org.parse 1 "* TODO call\nDEADLINE: <2027-01-01 Fri>\n"
                    |> .items
                    |> List.map (\item -> { item | orgId = "ml-1" })
                    |> Org.toOrg ""
                    |> String.contains "call\nDEADLINE: <2027-01-01 Fri>\n:PROPERTIES:"
                    |> Expect.equal True
        , test "the words never scold" <|
            \_ ->
                List.map (Due.words sunday) [ "2026-12-27", "2026-12-28", "2027-01-01", "2027-01-04", "2026-12-20" ]
                    |> Expect.equal
                        [ "today"
                        , "tomorrow"
                        , "by Friday"
                        , "by 4 January 2027"
                        , "from 20 December, still here when you're ready"
                        ]
        , test "what can be typed" <|
            \_ ->
                List.map (Due.parse sunday) [ "friday", "by Fri", "sunday", "next week", "2027-02-28", "2027-02-29", "none", "soon" ]
                    |> Expect.equal
                        [ Just (Just "2027-01-01")
                        , Just (Just "2027-01-01")
                        , Just (Just "2027-01-03")
                        , Just (Just "2027-01-04")
                        , Just (Just "2027-02-28")
                        , Nothing
                        , Just Nothing
                        , Nothing
                        ]
        ]
