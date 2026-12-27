module VimTest exposing (suite)

import Expect
import Test exposing (Test, describe, test)
import Vim exposing (Action(..), Direction(..))


{-| The action a single key gives, from a fresh start.
-}
press : String -> Maybe Action
press key =
    Vim.normal Nothing key |> Tuple.second


suite : Test
suite =
    describe "Vim"
        [ describe "single keys"
            [ test "j and k move down and up" <|
                \_ -> [ press "j", press "k" ] |> Expect.equal [ Just (Move 1), Just (Move -1) ]
            , test "e edits the title" <|
                \_ -> press "e" |> Expect.equal (Just Edit)
            , test "E edits the description" <|
                \_ -> press "E" |> Expect.equal (Just EditDescription)
            , test "o and O add below and above" <|
                \_ -> [ press "o", press "O" ] |> Expect.equal [ Just (Add Below), Just (Add Above) ]
            , test "Enter cycles TODO, DOING, DONE" <|
                \_ -> press "Enter" |> Expect.equal (Just CycleState)
            , test "u undoes and Ctrl-r redoes" <|
                \_ -> [ press "u", press "Ctrl-r" ] |> Expect.equal [ Just Undo, Just Redo ]
            , test "m unfolds the mails" <|
                \_ -> press "m" |> Expect.equal (Just UnfoldMail)
            , test "an unknown key does nothing" <|
                \_ -> press "q" |> Expect.equal Nothing
            ]
        , describe "two-key sequences"
            [ test "dd deletes" <|
                \_ ->
                    let
                        ( pending, first ) =
                            Vim.normal Nothing "d"

                        ( after, second ) =
                            Vim.normal pending "d"
                    in
                    ( ( pending, first ), ( after, second ) )
                        |> Expect.equal ( ( Just "d", Nothing ), ( Nothing, Just Delete ) )
            , test "gg goes to the top" <|
                \_ ->
                    let
                        ( pending, _ ) =
                            Vim.normal Nothing "g"
                    in
                    Vim.normal pending "g" |> Expect.equal ( Nothing, Just Top )
            , test "a second key that is not part of a sequence starts over" <|
                \_ ->
                    Vim.normal (Just "d") "j" |> Expect.equal ( Nothing, Just (Move 1) )
            ]
        ]
