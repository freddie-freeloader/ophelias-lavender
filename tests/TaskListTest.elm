module TaskListTest exposing (suite)

import Expect
import Jmap.Client as Client
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "task lists"
        [ describe "listIdOf"
            [ test "keeps letters and digits, and escapes the other characters by code point" <|
                \_ ->
                    Client.listIdOf "a.org" |> Expect.equal "list-a_00002eorg"
            , test "two different file names never give the same list" <|
                \_ ->
                    Client.listIdOf "a_b.org" |> Expect.notEqual (Client.listIdOf "a.b.org")
            , test "the escape is not confused with a following letter" <|
                \_ ->
                    Client.listIdOf "a.b" |> Expect.notEqual (Client.listIdOf "a_00002eb")
            , test "every id uses only characters a JMAP id allows" <|
                \_ ->
                    Client.listIdOf "tea shelf, ünïcode.org"
                        |> String.all (\char -> Char.isAlphaNum char || char == '_' || char == '-')
                        |> Expect.equal True
            ]
        , test "inTaskList sets the list the session works on" <|
            \_ ->
                let
                    session =
                        { accountId = "A1", apiUrl = "http://x/jmap", listId = "" }
                in
                (Client.inTaskList "list-home" session).listId
                    |> Expect.equal "list-home"
        ]
