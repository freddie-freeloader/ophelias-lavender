module SoonTest exposing (suite)

import Due
import Expect
import Outline exposing (Keyword(..))
import Soon
import Store exposing (SoonHit)
import Test exposing (Test, describe, test)


hit : String -> Keyword -> String -> SoonHit
hit title keyword day =
    { file = "home.org", id = 1, title = title, keyword = keyword, keep = Due.set (Just day) "" }


{-| 27 December 2026 is a Sunday.
-}
headings : List SoonHit -> List ( String, List String )
headings =
    Soon.groups "2026-12-27" >> List.map (Tuple.mapSecond (List.map (Tuple.first >> .title)))


suite : Test
suite =
    describe "Soon"
        [ test "groups by how near the day is, soonest first, without empty headings" <|
            \_ ->
                headings
                    [ hit "bulbs" Todo "2027-01-15"
                    , hit "form" Doing "2027-01-02"
                    , hit "library" Todo "2026-12-20"
                    , hit "fern" Note "2026-12-27"
                    , hit "seventh" Todo "2027-01-03"
                    ]
                    |> Expect.equal
                        [ ( "Still here", [ "library" ] )
                        , ( "Today", [ "fern" ] )
                        , ( "This week", [ "form" ] )
                        , ( "Later", [ "seventh", "bulbs" ] )
                        ]
        , test "leaves out what is done, and a deadline the app cannot read" <|
            \_ ->
                let
                    plain =
                        hit "odd" Todo "2026-12-27"
                in
                headings [ hit "done" Done "2026-12-27", { plain | keep = "DEADLINE: <soon>\n" } ]
                    |> Expect.equal []
        ]
