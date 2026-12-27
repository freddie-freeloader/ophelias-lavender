module WhereWasITest exposing (suite)

import Expect
import Outline
import Test exposing (Test, describe, test)
import WhereWasI


thought : Int -> String -> String -> { title : String, orgId : String, id : Int, tags : String, keyword : Outline.Keyword }
thought id title tagged =
    { title = title, orgId = "", id = id, tags = tagged, keyword = Outline.Note }


pages : List { file : String, thoughts : List { title : String, orgId : String, id : Int, tags : String, keyword : Outline.Keyword } }
pages =
    [ { file = "2026-12-20 thoughts.org", thoughts = [ thought 1 "Old" ":sleep:fern:" ] }
    , { file = "2026-12-21 thoughts 2.org", thoughts = [ thought 1 "Warm bulb" ":light:", thought 2 "Last one #tea" "" ] }
    , { file = "2026-12-21 thoughts.org", thoughts = [ thought 1 "Morning" ":sleep:" ] }
    , { file = "shopping.org", thoughts = [ thought 1 "Milk" ":shop:" ] }
    ]


suite : Test
suite =
    describe "Where was I?"
        [ test "goes to the last thought of the newest dated page" <|
            \_ ->
                WhereWasI.latest pages
                    |> Maybe.map .title
                    |> Expect.equal (Just "Last one #tea")
        , test "offers up to three tags, newest first, and none from named files" <|
            \_ ->
                WhereWasI.tags pages
                    |> List.map Tuple.first
                    |> Expect.equal [ "tea", "light", "sleep" ]
        , test "says how long it has been without counting far" <|
            \_ ->
                [ "2026-12-25", "2026-12-26", "2026-12-29", "2027-01-20" ]
                    |> List.map (\today -> WhereWasI.said today "2026-12-25 thoughts.org" |> Tuple.first)
                    |> Expect.equal [ "You were here today.", "You were here yesterday.", "It has been four days.", "It has been a while." ]
        ]
