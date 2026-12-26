module TaskListTest exposing (suite)

import Expect
import Jmap.Client as Client
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "task lists"
        [ test "a file's list has the file's name" <|
            \_ ->
                Client.listNameOf "tea shelf.org" |> Expect.equal "tea shelf"
        , describe "safeId"
            [ test "keeps letters and digits, and escapes the other characters by code point" <|
                \_ ->
                    Client.safeId "a.org" |> Expect.equal "a_00002eorg"
            , test "the escape is not confused with a following letter" <|
                \_ ->
                    Client.safeId "a.b" |> Expect.notEqual (Client.safeId "a_00002eb")
            , test "every id uses only characters a JMAP id allows" <|
                \_ ->
                    Client.safeId "tea shelf, ünïcode.org"
                        |> String.all (\char -> Char.isAlphaNum char || char == '_' || char == '-')
                        |> Expect.equal True
            ]
        ]
