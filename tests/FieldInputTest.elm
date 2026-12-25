module FieldInputTest exposing (suite)

import Buffer
import Editor
import Expect
import Fixtures exposing (modelWith, typeText)
import Main
import Model exposing (Mode(..), Model, Msg(..))
import Test exposing (Test, describe, test)


{-| A model typing a new thought, with the field holding `text`, its caret after `at` characters.
-}
opened : String -> Model
opened text =
    let
        base =
            Editor.addBelow (modelWith 0 [])
    in
    Editor.typedText text (String.length text) base


suite : Test
suite =
    describe "The browser's text field"
        [ test "the text the browser holds becomes the field, with its caret" <|
            \_ ->
                let
                    model =
                        Editor.typedText "hello" 2 (opened "")
                in
                ( Buffer.toString model.field, Buffer.caret model.field ) |> Expect.equal ( "hello", 2 )
        , test "paste and dictation, a whole run at once, is one field" <|
            \_ ->
                Buffer.toString (opened "pasted words").field |> Expect.equal "pasted words"
        , test "accented characters arrive as they are typed" <|
            \_ ->
                Buffer.toString (opened "café naïve").field |> Expect.equal "café naïve"
        , test "typing in the middle of the text puts it where the caret is" <|
            \_ ->
                let
                    model =
                        typeText "b" (Editor.typedText "ac" 1 (opened ""))
                in
                ( Buffer.toString model.field, Buffer.caret model.field ) |> Expect.equal ( "abc", 2 )
        , test "a printable key pressed in insert mode is left to the browser" <|
            \_ ->
                let
                    model =
                        Editor.fieldKey "x" (opened "")
                in
                Buffer.toString model.field |> Expect.equal ""
        , test "Esc leaves insert mode and keeps the text" <|
            \_ ->
                let
                    model =
                        Editor.fieldKey "Escape" (opened "kept")
                in
                ( model.fieldInsert, Buffer.toString model.field ) |> Expect.equal ( False, "kept" )
        , test "in field normal mode, text the browser holds does not change the field" <|
            \_ ->
                let
                    stopped =
                        Editor.fieldKey "Escape" (opened "kept")

                    model =
                        Editor.typedText "changed" 7 stopped
                in
                Buffer.toString model.field |> Expect.equal "kept"
        , test "text the browser holds on the command line becomes the command" <|
            \_ ->
                let
                    base =
                        modelWith 0 []

                    typing =
                        { base | mode = Command "" }

                    model =
                        Tuple.first (Main.update (FieldTyped "new page" 8) typing)
                in
                model.mode |> Expect.equal (Command "new page")
        , test "a printable key on the command line is left to the browser" <|
            \_ ->
                let
                    base =
                        modelWith 0 []

                    typing =
                        { base | mode = Command "w" }

                    model =
                        Tuple.first (Main.update (KeyPressed "x") typing)
                in
                model.mode |> Expect.equal (Command "w")
        , test "a colon from the keyboard still opens the command line" <|
            \_ ->
                let
                    model =
                        Tuple.first (Main.update (KeyPressed ":") (modelWith 0 []))
                in
                model.mode |> Expect.equal (Command "")
        ]
