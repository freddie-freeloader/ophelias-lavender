module BufferLinesTest exposing (suite)

import Buffer exposing (Buffer, Entry(..), Motion(..))
import Expect
import Test exposing (Test, describe, test)


{-| A buffer holding `text`, with the cursor at `cursor`.
-}
at : String -> Int -> Buffer
at text cursor =
    let
        buffer =
            Buffer.fromString text
    in
    { buffer | cursor = cursor }


suite : Test
suite =
    describe "Buffer lines"
        [ describe "Down and Up (normal mode)"
            [ test "down keeps the column on the next line" <|
                \_ -> (Buffer.move Down (at "ab\ncde" 1)).cursor |> Expect.equal 4
            , test "up keeps the column on the previous line" <|
                \_ -> (Buffer.move Up (at "ab\ncde" 4)).cursor |> Expect.equal 1
            , test "down goes to the end of a shorter line" <|
                \_ -> (Buffer.move Down (at "abcd\nx" 3)).cursor |> Expect.equal 5
            , test "up goes to the end of a shorter line" <|
                \_ -> (Buffer.move Up (at "x\nabcd" 4)).cursor |> Expect.equal 1
            , test "down on the last line stays put" <|
                \_ -> (Buffer.move Down (at "ab\ncd" 4)).cursor |> Expect.equal 4
            , test "up on the first line stays put" <|
                \_ -> (Buffer.move Up (at "ab\ncd" 1)).cursor |> Expect.equal 1
            , test "down across an empty line" <|
                \_ -> (Buffer.move Down (at "ab\n\ncd" 1)).cursor |> Expect.equal 3
            ]
        , describe "Down and Up (insert mode)"
            [ test "moveLines lets the cursor sit past the last character" <|
                \_ -> (Buffer.moveLines 1 (at "ab\ncd" 1)).cursor |> Expect.equal 4
            , test "moveLines -1 goes up a line" <|
                \_ -> (Buffer.moveLines -1 (at "ab\ncd" 4)).cursor |> Expect.equal 1
            ]
        , describe "LineStart and LineEnd"
            [ test "0 goes to the start of the current line, not the whole text" <|
                \_ -> (Buffer.move LineStart (at "ab\ncde" 4)).cursor |> Expect.equal 3
            , test "$ goes to the last character of the current line" <|
                \_ -> (Buffer.move LineEnd (at "ab\ncde" 3)).cursor |> Expect.equal 5
            , test "$ on a one-line text still goes to its last character" <|
                \_ -> (Buffer.move LineEnd (at "abc" 0)).cursor |> Expect.equal 2
            ]
        , describe "I and A on the current line"
            [ test "I goes to the start of the current line" <|
                \_ -> (Buffer.enterInsert FirstColumn (at "ab\ncde" 4)).cursor |> Expect.equal 3
            , test "A goes to the end of the current line" <|
                \_ -> (Buffer.enterInsert LastColumn (at "ab\ncde" 3)).cursor |> Expect.equal 6
            , test "A on a one-line text goes to its end" <|
                \_ -> (Buffer.enterInsert LastColumn (at "abc" 0)).cursor |> Expect.equal 3
            ]
        , describe "openLine (o and O in a description)"
            [ test "below opens an empty line under the cursor's line" <|
                \_ ->
                    let
                        opened =
                            Buffer.openLine True (at "ab\ncd" 1)
                    in
                    ( Buffer.toString opened, opened.cursor ) |> Expect.equal ( "ab\n\ncd", 3 )
            , test "above opens an empty line over the cursor's line" <|
                \_ ->
                    let
                        opened =
                            Buffer.openLine False (at "ab\ncd" 4)
                    in
                    ( Buffer.toString opened, opened.cursor ) |> Expect.equal ( "ab\n\ncd", 3 )
            , test "below on the last line adds a line at the end" <|
                \_ ->
                    let
                        opened =
                            Buffer.openLine True (at "ab\ncd" 4)
                    in
                    ( Buffer.toString opened, opened.cursor ) |> Expect.equal ( "ab\ncd\n", 6 )
            ]
        ]
