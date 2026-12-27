module MailRoomTest exposing (suite)

import Expect
import MailRoom
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "The beginning of a mail"
        [ test "a short mail is shown whole" <|
            \_ -> MailRoom.beginning "Hello,\n\nsee you soon." |> Expect.equal "Hello,\n\nsee you soon."
        , test "a mail of many lines is cut after twelve" <|
            \_ ->
                MailRoom.beginning (String.join "\n" (List.map String.fromInt (List.range 1 40)))
                    |> Expect.equal (String.join "\n" (List.map String.fromInt (List.range 1 12)) ++ "…")
        , test "one very long line is cut too" <|
            \_ -> MailRoom.beginning (String.repeat 2000 "a") |> String.length |> Expect.equal 701
        ]
