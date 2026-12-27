module AgainTest exposing (suite)

{-| Thoughts that come back (OML0107), read and written as org does.
-}

import Again
import Due
import Expect
import Outline exposing (Keyword(..))
import Test exposing (Test, describe, test)


sunday : String
sunday =
    "2026-12-27"


back : String -> Maybe String
back stamp =
    Again.comesBack sunday ("DEADLINE: <" ++ stamp ++ ">\n") |> Maybe.map Tuple.first


item : Int -> Int -> Keyword -> String -> Outline.Item
item id level keyword keep =
    { id = id, title = "t", description = "", keyword = keyword, level = level, tags = "", keep = keep, word = "", orgId = String.fromInt id }


suite : Test
suite =
    describe "coming back"
        [ test "after it was done, from today, whether early or late" <|
            \_ ->
                List.map back [ "2026-12-01 Tue .+1w", "2027-01-20 Wed 10:00 .+1m -3d", "2026-12-27 Sun .+2d/4d" ]
                    |> Expect.equal
                        [ Just "DEADLINE: <2027-01-03 Sun .+1w>\n"
                        , Just "DEADLINE: <2027-01-27 Wed 10:00 .+1m -3d>\n"
                        , Just "DEADLINE: <2026-12-29 Tue .+2d/4d>\n"
                        ]
        , test "the next one, never the missed ones" <|
            \_ ->
                List.map back [ "2026-11-29 Sun ++1w", "2026-12-27 Sun ++1w", "2027-01-03 Sun ++1w", "2026-10-31 Sat ++1m" ]
                    |> Expect.equal
                        [ Just "DEADLINE: <2027-01-03 Sun ++1w>\n"
                        , Just "DEADLINE: <2027-01-03 Sun ++1w>\n"
                        , Just "DEADLINE: <2027-01-10 Sun ++1w>\n"
                        , Just "DEADLINE: <2026-12-31 Thu ++1m>\n"
                        ]
        , test "one step at a time, as Emacs does" <|
            \_ -> back "2026-12-01 Tue +1w" |> Expect.equal (Just "DEADLINE: <2026-12-08 Tue +1w>\n")
        , test "nothing else comes back" <|
            \_ ->
                List.filterMap back [ "2026-12-27 Sun", "2026-12-27 Sun -3d", "2026-12-27 Sun +0d", "2026-12-27 Sun +2h", "someday +1w" ]
                    |> Expect.equal []
        , test "a scheduled day comes back too, and the drawer is left alone" <|
            \_ ->
                Again.comesBack sunday "SCHEDULED: <2026-12-27 Sun +1w> DEADLINE: <2027-03-01 Mon>\n:PROPERTIES:\n:X: <2026-12-27 Sun +1w>\n:END:\n"
                    |> Expect.equal (Just ( "SCHEDULED: <2027-01-03 Sun +1w> DEADLINE: <2027-03-01 Mon>\n:PROPERTIES:\n:X: <2026-12-27 Sun +1w>\n:END:\n", "2027-01-03" ))
        , test "short months give their last day" <|
            \_ ->
                List.map2 Due.addMonths [ 1, 1, 12, 2, -1 ] [ "2027-01-31", "2026-12-31", "2028-02-29", "2026-12-31", "2027-01-15" ]
                    |> Expect.equal [ "2027-02-28", "2027-01-31", "2029-02-28", "2027-02-28", "2026-12-15" ]
        , test "a rhythm is given, changed and taken away, and the rest stays" <|
            \_ ->
                [ Again.give sunday ".+1w" ""
                , Again.give sunday "++2w" "DEADLINE: <2027-01-05 Tue 10:00 .+1w -3d>\n:PROPERTIES:\n:ID: a\n:END:\n"
                , Again.give sunday "" "DEADLINE: <2027-01-05 Tue 10:00 .+1w -3d>\n"
                , Again.give sunday "" ""
                ]
                    |> Expect.equal
                        [ "DEADLINE: <2026-12-27 Sun .+1w>\n"
                        , "DEADLINE: <2027-01-05 Tue 10:00 ++2w -3d>\n:PROPERTIES:\n:ID: a\n:END:\n"
                        , "DEADLINE: <2027-01-05 Tue 10:00 -3d>\n"
                        , ""
                        ]
        , test "finishing leaves it and its steps to do, and touches nothing else" <|
            \_ ->
                Again.finish sunday
                    1
                    [ item 1 1 Done ""
                    , item 2 1 Doing "DEADLINE: <2026-12-20 Sun .+1w>\n"
                    , item 3 2 Done ""
                    , item 4 2 Note ""
                    , item 5 2 Done "DEADLINE: <2027-01-10 Sun ++1w>\n"
                    , item 6 1 Done ""
                    ]
                    |> Maybe.map (Tuple.mapSecond (List.map (\one -> ( one.keyword, one.keep ))))
                    |> Expect.equal
                        (Just
                            ( "Done. It comes back on 3 January 2027"
                            , [ ( Done, "" )
                              , ( Todo, "DEADLINE: <2027-01-03 Sun .+1w>\n" )
                              , ( Todo, "" )
                              , ( Note, "" )
                              , ( Todo, "DEADLINE: <2027-01-10 Sun ++1w>\n" )
                              , ( Done, "" )
                              ]
                            )
                        )
        , test "the words" <|
            \_ ->
                List.map (\( day, cookie ) -> Again.words sunday day ("DEADLINE: <" ++ day ++ " x " ++ cookie ++ ">\n"))
                    [ ( "2026-12-27", ".+1w" ), ( "2027-01-02", "++2w" ), ( "2026-12-20", "+3m" ), ( "2027-01-02", "" ) ]
                    |> Expect.equal
                        [ "today, then a week after you do it"
                        , "Saturday, every second week"
                        , "from 20 December, still here, every 3 months"
                        , "by Saturday"
                        ]
        , test "what can be typed" <|
            \_ ->
                List.map (Again.parse >> Maybe.map (\said -> ( said.cookie, said.weekday )))
                    [ "week", "2 weeks", "every month", "every second week", "Sunday", "every fri", ".+3d", "none", "", "sometimes", "every 0 days" ]
                    |> Expect.equal
                        [ Just ( ".+1w", Nothing )
                        , Just ( ".+2w", Nothing )
                        , Just ( "++1m", Nothing )
                        , Just ( "++2w", Nothing )
                        , Just ( "++1w", Just 6 )
                        , Just ( "++1w", Just 4 )
                        , Just ( ".+3d", Nothing )
                        , Just ( "", Nothing )
                        , Nothing
                        , Nothing
                        , Nothing
                        ]
        ]
