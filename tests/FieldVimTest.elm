module FieldVimTest exposing (suite)

import Buffer exposing (Entry(..), Motion(..), Operator(..), Scope(..), Target(..))
import Expect
import FieldVim
import Test exposing (Test, describe, test)


{-| Press normal-mode keys one after another, and return what is pending and the last command.
-}
feed : List String -> ( List String, Maybe FieldVim.Command )
feed keys =
    List.foldl (\key ( pending, _ ) -> FieldVim.normalCommand pending key) ( [], Nothing ) keys


suite : Test
suite =
    describe "FieldVim"
        [ test "d i w is delete inner word" <|
            \_ -> feed [ "d", "i", "w" ] |> Expect.equal ( [], Just (FieldVim.Operate Delete (Word Inner)) )
        , test "d a w is delete around word" <|
            \_ -> feed [ "d", "a", "w" ] |> Expect.equal ( [], Just (FieldVim.Operate Delete (Word Around)) )
        , test "c i w is change inner word" <|
            \_ -> feed [ "c", "i", "w" ] |> Expect.equal ( [], Just (FieldVim.Operate Change (Word Inner)) )
        , test "d d deletes the whole line" <|
            \_ -> feed [ "d", "d" ] |> Expect.equal ( [], Just (FieldVim.Operate Delete WholeLine) )
        , test "d w deletes to the next word" <|
            \_ -> feed [ "d", "w" ] |> Expect.equal ( [], Just (FieldVim.Operate Delete (Over WordStart)) )
        , test "h moves left" <|
            \_ -> feed [ "h" ] |> Expect.equal ( [], Just (FieldVim.Move Left) )
        , test "l moves right" <|
            \_ -> feed [ "l" ] |> Expect.equal ( [], Just (FieldVim.Move Right) )
        , test "j moves down a line" <|
            \_ -> feed [ "j" ] |> Expect.equal ( [], Just (FieldVim.Move Down) )
        , test "k moves up a line" <|
            \_ -> feed [ "k" ] |> Expect.equal ( [], Just (FieldVim.Move Up) )
        , test "in insert mode the up and down arrows move a line" <|
            \_ ->
                ( FieldVim.insertCommand "ArrowUp", FieldVim.insertCommand "ArrowDown" )
                    |> Expect.equal ( Just (FieldVim.Vertical -1), Just (FieldVim.Vertical 1) )
        , test "i enters insert mode before the cursor" <|
            \_ -> feed [ "i" ] |> Expect.equal ( [], Just (FieldVim.EnterInsert Before) )
        , test "o submits and opens a new item below" <|
            \_ -> feed [ "o" ] |> Expect.equal ( [], Just FieldVim.OpenBelow )
        , test "O submits and opens a new item above" <|
            \_ -> feed [ "O" ] |> Expect.equal ( [], Just FieldVim.OpenAbove )
        , test "x deletes the character under the cursor" <|
            \_ -> feed [ "x" ] |> Expect.equal ( [], Just (FieldVim.Operate Delete (Over Right)) )
        , test "u undoes" <|
            \_ -> feed [ "u" ] |> Expect.equal ( [], Just FieldVim.Undo )
        , test "Escape cancels a pending operator without leaving the field" <|
            \_ -> feed [ "d", "Escape" ] |> Expect.equal ( [], Nothing )
        , test "Escape in field normal mode cancels the edit" <|
            \_ -> feed [ "Escape" ] |> Expect.equal ( [], Just FieldVim.Cancel )
        , test "Enter saves from normal mode" <|
            \_ -> feed [ "Enter" ] |> Expect.equal ( [], Just FieldVim.Submit )
        , test "in insert mode, Escape goes to field normal mode" <|
            \_ -> FieldVim.insertCommand "Escape" |> Expect.equal (Just FieldVim.LeaveInsert)
        , test "in insert mode, a letter is typed" <|
            \_ -> FieldVim.insertCommand "a" |> Expect.equal (Just (FieldVim.Typed "a"))
        , test "in insert mode, the arrows move the cursor" <|
            \_ -> FieldVim.insertCommand "ArrowLeft" |> Expect.equal (Just (FieldVim.Shift -1))
        , test "in insert mode, other named keys are ignored" <|
            \_ -> FieldVim.insertCommand "Shift" |> Expect.equal Nothing
        ]
