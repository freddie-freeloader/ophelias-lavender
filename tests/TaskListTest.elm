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
        , test "a password goes over https or to this machine, and nowhere else" <|
            \_ ->
                List.map Client.safeForPassword
                    [ "https://mail.example.org", "http://127.0.0.1:8090", "http://localhost:8080", "http://mail.example.org", "http://127.0.0.1.example.org", "mail.example.org" ]
                    |> Expect.equal [ True, True, True, False, False, False ]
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
