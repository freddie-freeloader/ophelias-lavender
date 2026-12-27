module EarlierTest exposing (suite)

import Earlier
import Expect
import Test exposing (Test, describe, test)


files : List String
files =
    [ "2026-12-20 thoughts.org", "2026-12-24 thoughts 10.org", "2026-12-24 thoughts 2.org", "2026-12-24 thoughts.org", "2026-12-27 thoughts.org", "shopping.org", "" ]


suite : Test
suite =
    describe "Earlier pages by day"
        [ test "newest day first, a day's pages in the order they were begun, and no named files" <|
            \_ ->
                Earlier.daysOf files
                    |> Expect.equal
                        [ ( "2026-12-27", [ "2026-12-27 thoughts.org" ] )
                        , ( "2026-12-24", [ "2026-12-24 thoughts.org", "2026-12-24 thoughts 2.org", "2026-12-24 thoughts 10.org" ] )
                        , ( "2026-12-20", [ "2026-12-20 thoughts.org" ] )
                        ]
        , test "turning skips the days without a page" <|
            \_ -> Earlier.beside "2026-12-24" files |> Expect.equal ( Just "2026-12-20", Just "2026-12-27" )
        , test "there is nothing before the first day or after the last" <|
            \_ ->
                ( Tuple.first (Earlier.beside "2026-12-20" files), Tuple.second (Earlier.beside "2026-12-27" files) )
                    |> Expect.equal ( Nothing, Nothing )
        ]
