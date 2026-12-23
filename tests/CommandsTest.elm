module CommandsTest exposing (suite)

import Commands exposing (Command(..))
import Expect
import Fixtures exposing (item, modelWith, sample)
import Outline exposing (Item)
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Commands"
        [ describe "parse"
            [ test "w saves" <|
                \_ -> Commands.parse "w" |> Expect.equal Save
            , test "debug shows the store" <|
                \_ -> Commands.parse "debug" |> Expect.equal ShowDebug
            , test "surrounding spaces are ignored" <|
                \_ -> Commands.parse "  clear  " |> Expect.equal Clear
            , test "an empty line does nothing" <|
                \_ -> Commands.parse "   " |> Expect.equal Empty
            , test "anything else is unknown, and keeps what was typed" <|
                \_ -> Commands.parse "nope" |> Expect.equal (Unknown "nope")
            ]
        , describe "run"
            [ test "clear removes finished subtrees and reports how many" <|
                \_ ->
                    let
                        items =
                            [ { id = 1, title = "Done", description = "", keyword = Outline.Done, level = 1, tags = "", keep = "", word = "", orgId = "" }
                            , { id = 2, title = "Open", description = "", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" }
                            ]

                        model =
                            Commands.run Clear (modelWith 0 items)
                    in
                    ( List.map .title model.items, model.status )
                        |> Expect.equal ( [ "Open" ], "Cleared 1 finished item(s)" )
            , test "unknown names the command in the status line" <|
                \_ ->
                    (Commands.run (Unknown "zz") (modelWith 0 sample)).status
                        |> Expect.equal "Unknown command: :zz"
            , test "Save and ShowDebug leave the model alone (the app handles them)" <|
                \_ ->
                    let
                        model =
                            modelWith 2 sample
                    in
                    ( Commands.run Save model == model, Commands.run ShowDebug model == model )
                        |> Expect.equal ( True, True )
            , test "help names the key for editing a description" <|
                \_ -> Commands.helpText |> String.contains "E description" |> Expect.equal True
            ]
        ]
