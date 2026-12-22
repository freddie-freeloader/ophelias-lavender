module BufferTest exposing (suite)

import Buffer exposing (Buffer, Entry(..), Motion(..), Operator(..), Scope(..), Target(..))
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


{-| The text left after an operator, starting from `text` with the cursor at `cursor`.
-}
after : Operator -> Target -> String -> Int -> String
after operator target text cursor =
    Buffer.operate operator target (at text cursor)
        |> Tuple.first
        |> Buffer.toString


suite : Test
suite =
    describe "Buffer"
        [ test "diw removes the word under the cursor" <|
            \_ -> after Delete (Word Inner) "hello big world" 7 |> Expect.equal "hello  world"
        , test "daw takes the word and the space after it" <|
            \_ -> after Delete (Word Around) "hello big world" 7 |> Expect.equal "hello world"
        , test "daw at the end takes the space before the word" <|
            \_ -> after Delete (Word Around) "hello world" 10 |> Expect.equal "hello"
        , test "dw deletes up to the next word" <|
            \_ -> after Delete (Over WordStart) "hello world" 0 |> Expect.equal "world"
        , test "de deletes to the end of the word" <|
            \_ -> after Delete (Over WordEnd) "hello world" 0 |> Expect.equal " world"
        , test "db deletes back to the start of the word" <|
            \_ -> after Delete (Over WordBack) "hello world" 6 |> Expect.equal "world"
        , test "x deletes the character under the cursor" <|
            \_ -> after Delete (Over Right) "abc" 1 |> Expect.equal "ac"
        , test "D deletes to the end of the line" <|
            \_ -> after Delete (Over LineEnd) "hello world" 5 |> Expect.equal "hello"
        , test "dd empties the buffer" <|
            \_ -> after Delete WholeLine "hello world" 3 |> Expect.equal ""
        , test "cc empties the buffer and starts insert mode" <|
            \_ ->
                Buffer.operate Change WholeLine (at "abc" 1)
                    |> Tuple.second
                    |> Expect.equal True
        , test "a delete leaves the cursor on a character" <|
            \_ ->
                Buffer.operate Delete (Over LineEnd) (at "hello" 2)
                    |> Tuple.first
                    |> .cursor
                    |> Expect.equal 1
        , test "w moves to the start of the next word" <|
            \_ ->
                Buffer.move WordStart (at "hello big world" 0)
                    |> .cursor
                    |> Expect.equal 6
        , test "e moves to the end of the word" <|
            \_ ->
                Buffer.move WordEnd (at "hello big world" 0)
                    |> .cursor
                    |> Expect.equal 4
        , test "b moves back to the start of the previous word" <|
            \_ ->
                Buffer.move WordBack (at "hello big world" 12)
                    |> .cursor
                    |> Expect.equal 10
        , test "moves stay on a character in normal mode" <|
            \_ ->
                Buffer.move Right (at "ab" 1)
                    |> .cursor
                    |> Expect.equal 1
        , test "$ lands on the last character" <|
            \_ ->
                Buffer.move LineEnd (at "abc" 0)
                    |> .cursor
                    |> Expect.equal 2
        , test "i starts insert mode before the cursor, and typing goes there" <|
            \_ ->
                Buffer.enterInsert Before (at "ac" 1)
                    |> Buffer.insert "b"
                    |> Buffer.toString
                    |> Expect.equal "abc"
        , test "A starts insert mode at the end of the line" <|
            \_ ->
                Buffer.enterInsert LastColumn (at "ab" 0)
                    |> Buffer.insert "c"
                    |> Buffer.toString
                    |> Expect.equal "abc"
        , test "backspace removes the character before the cursor" <|
            \_ ->
                Buffer.backspace (at "abc" 2)
                    |> Buffer.toString
                    |> Expect.equal "ac"
        , test "undo brings back the text from before the last change" <|
            \_ ->
                Buffer.enterInsert LastColumn (at "abc" 3)
                    |> Buffer.insert "X"
                    |> Buffer.undo
                    |> Buffer.toString
                    |> Expect.equal "abc"
        ]
