module SharedGardenTest exposing (suite)

import Expect
import Json.Decode as Decode
import SharedGarden
import Store exposing (Stored)
import Test exposing (Test, describe, test)


file : String -> String -> String -> Stored
file name keyword title =
    "{\"file\":\""
        ++ name
        ++ "\",\"savedAt\":null,\"preamble\":\"\",\"folded\":[],\"links\":[],\"dried\":[],\"items\":[{\"id\":1,\"title\":\""
        ++ title
        ++ "\",\"description\":\"\",\"keyword\":\""
        ++ keyword
        ++ "\",\"level\":1,\"orgId\":\"ml-"
        ++ title
        ++ "\"}]}"
        |> Decode.decodeString Store.storedDecoder
        |> Result.withDefault (Stored "broken" Nothing [] Store.noLinks "" [] [])


day : String
day =
    "2026-12-24 thoughts.org"


names : List Stored -> List String
names =
    List.map .file


both : { garden : List Stored, save : List Stored }
both =
    SharedGarden.plan [ file day "TODO" "mac" ] [ file day "TODO" "phone" ]


suite : Test
suite =
    describe "Joining the garden"
        [ test "an empty garden takes what the device has, and the device keeps it" <|
            \_ ->
                SharedGarden.plan [] [ file day "TODO" "phone" ]
                    |> (\found -> ( names found.garden, names found.save ))
                    |> Expect.equal ( [ day ], [] )
        , test "two first pages of a day are both kept" <|
            \_ -> names both.garden |> Expect.equal [ day, "2026-12-24 thoughts 2.org" ]
        , test "the device's page gets its new name before the garden's takes the old" <|
            \_ -> names both.save |> Expect.equal [ "2026-12-24 thoughts 2.org", day ]
        , test "joining again adds nothing" <|
            \_ ->
                SharedGarden.plan both.garden both.garden
                    |> (\found -> ( names found.garden, names found.save ))
                    |> Expect.equal ( names both.garden, [] )
        , test "a thought finished on one side only is kept in both states" <|
            \_ ->
                SharedGarden.plan [ file day "TODO" "fern" ] [ file day "DONE" "fern" ]
                    |> .garden
                    |> List.length
                    |> Expect.equal 2
        ]
