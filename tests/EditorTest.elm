module EditorTest exposing (suite)

import Buffer
import Editor
import Expect
import Fixtures exposing (item, modelWith, sample)
import Model exposing (Mode(..), Model, Part(..))
import Outline exposing (Item)
import Test exposing (Test, describe, test)


{-| Type each character of the text into the field.
-}
typeText : String -> Model -> Model
typeText text model =
    List.foldl Editor.fieldKey model (List.map String.fromChar (String.toList text))


pressEnter : Model -> Model
pressEnter =
    Editor.fieldKey "Enter"


find : Int -> List Item -> Maybe Item
find id items =
    List.filter (\x -> x.id == id) items |> List.head


suite : Test
suite =
    describe "Editor"
        [ describe "adding"
            [ test "addBelow on an empty outline opens a top-level field" <|
                \_ ->
                    let
                        model =
                            Editor.addBelow (modelWith 0 [])
                    in
                    ( model.mode, model.insertAt, model.insertLevel ) |> Expect.equal ( Insert, 0, 1 )
            , test "addBelow goes after the selected subtree, at its level" <|
                \_ ->
                    let
                        model =
                            Editor.addBelow (modelWith 1 sample)
                    in
                    ( model.insertAt, model.insertLevel ) |> Expect.equal ( 3, 2 )
            , test "addAbove goes before the selected item, at its level" <|
                \_ ->
                    let
                        model =
                            Editor.addAbove (modelWith 1 sample)
                    in
                    ( model.insertAt, model.insertLevel ) |> Expect.equal ( 1, 2 )
            , test "addSubtask goes at the end of the selected subtree, one level deeper" <|
                \_ ->
                    let
                        model =
                            Editor.addSubtask (modelWith 0 sample)
                    in
                    ( model.insertAt, model.insertLevel ) |> Expect.equal ( 4, 2 )
            , test "submitting a title adds an item with an empty description" <|
                \_ ->
                    let
                        model =
                            Editor.addBelow (modelWith 0 sample)
                                |> typeText "New thing"
                                |> pressEnter
                    in
                    ( find 10 model.items, model.mode, model.nextId )
                        |> Expect.equal
                            ( Just { id = 10, title = "New thing", description = "", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" }
                            , Normal
                            , 11
                            )
            , test "the new item is placed where the field was opened" <|
                \_ ->
                    let
                        model =
                            Editor.addBelow (modelWith 0 sample)
                                |> typeText "New"
                                |> pressEnter
                    in
                    List.map .id model.items |> Expect.equal [ 1, 2, 3, 4, 10, 5 ]
            , test "an empty title adds nothing" <|
                \_ ->
                    let
                        model =
                            Editor.addBelow (modelWith 0 sample)
                                |> typeText "   "
                                |> pressEnter
                    in
                    ( List.length model.items, model.mode ) |> Expect.equal ( 5, Normal )
            ]
        , describe "editing the title"
            [ test "startEdit TitlePart puts the title in the field" <|
                \_ ->
                    let
                        model =
                            Editor.startEdit TitlePart (modelWith 1 sample)
                    in
                    ( model.mode, model.field.chars ) |> Expect.equal ( Editing 2 TitlePart, String.toList "A1" )
            , test "submitting saves the new title and keeps the description" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "notes", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit TitlePart described
                                |> Editor.fieldKey "Backspace"
                                |> typeText "Renamed"
                                |> pressEnter
                    in
                    find 1 model.items
                        |> Maybe.map (\x -> ( x.title, x.description ))
                        |> Expect.equal (Just ( "Renamed", "notes" ))
            , test "an empty title is not saved" <|
                \_ ->
                    let
                        model =
                            Editor.startEdit TitlePart (modelWith 0 sample)
                                |> Editor.fieldKey "Backspace"
                                |> pressEnter
                    in
                    find 1 model.items |> Maybe.map .title |> Expect.equal (Just "A")
            ]
        , describe "editing the description"
            [ test "startEdit DescriptionPart puts the description in the field" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "notes", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                    in
                    ( model.mode, Editor.modeLabel model ) |> Expect.equal ( Editing 1 DescriptionPart, "DESCRIBE" )
            , test "an empty description clears it" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "notes", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Escape"
                                |> pressEnter
                    in
                    find 1 model.items |> Maybe.map .description |> Expect.equal (Just "")
            , test "a description may be left empty when it was empty already" <|
                \_ ->
                    let
                        model =
                            Editor.startEdit DescriptionPart (modelWith 0 sample)
                                |> Editor.fieldKey "Escape"
                                |> pressEnter
                    in
                    find 1 model.items |> Maybe.map .description |> Expect.equal (Just "")
            , test "a new description replaces the old one and leaves the title alone" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "old", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Backspace"
                                |> Editor.fieldKey "Backspace"
                                |> typeText "new"
                                |> Editor.fieldKey "Escape"
                                |> pressEnter
                    in
                    find 1 model.items
                        |> Maybe.map (\x -> ( x.title, x.description ))
                        |> Expect.equal (Just ( "A", "new" ))
            ]
        , describe "field vim keys"
            [ test "Escape leaves insert, and i goes back into it" <|
                \_ ->
                    let
                        model =
                            Editor.addBelow (modelWith 0 sample)
                                |> typeText "ab"
                                |> Editor.fieldKey "Escape"
                    in
                    ( model.fieldInsert, Editor.modeLabel model ) |> Expect.equal ( False, "FIELD" )
            , test "Enter in a description's insert mode adds a line instead of saving" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "one", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                                |> pressEnter
                                |> typeText "two"
                    in
                    ( model.mode, Buffer.toString model.field ) |> Expect.equal ( Editing 1 DescriptionPart, "one\ntwo" )
            , test "Esc then Enter saves a multi-line description" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "one", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                                |> pressEnter
                                |> typeText "two"
                                |> Editor.fieldKey "Escape"
                                |> pressEnter
                    in
                    ( model.mode, find 1 model.items |> Maybe.map .description ) |> Expect.equal ( Normal, Just "one\ntwo" )
            , test "k in field normal mode moves up a line and keeps the column" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "one\ntwo", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                                |> Editor.fieldKey "Escape"
                                |> Editor.fieldKey "k"
                                |> Editor.fieldKey "i"
                                |> typeText "Y"
                    in
                    Buffer.toString model.field |> Expect.equal "onYe\ntwo"
            , test "o in a description opens a new line in the same field" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "one\ntwo", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                                |> Editor.fieldKey "Escape"
                                |> Editor.fieldKey "o"
                                |> typeText "x"
                    in
                    ( model.mode, model.items |> List.map .description, Buffer.toString model.field )
                        |> Expect.equal ( Editing 1 DescriptionPart, [ "one\ntwo" ], "one\ntwo\nx" )
            , test "O in a description opens a line above the current one" <|
                \_ ->
                    let
                        described =
                            modelWith 0 [ { id = 1, title = "A", description = "one\ntwo", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ]

                        model =
                            Editor.startEdit DescriptionPart described
                                |> Editor.fieldKey "Escape"
                                |> Editor.fieldKey "O"
                    in
                    ( model.fieldInsert, Buffer.toString model.field ) |> Expect.equal ( True, "one\n\ntwo" )
            , test "o on a title still opens a new task" <|
                \_ ->
                    let
                        model =
                            Editor.startEdit TitlePart (modelWith 0 sample)
                                |> Editor.fieldKey "Escape"
                                |> Editor.fieldKey "o"
                    in
                    ( model.mode, model.insertLevel ) |> Expect.equal ( Insert, 1 )
            , test "Enter in a title still saves" <|
                \_ ->
                    let
                        model =
                            Editor.startEdit TitlePart (modelWith 0 sample)
                                |> typeText "x"
                                |> pressEnter
                    in
                    model.mode |> Expect.equal Normal
            , test "dd in field normal mode clears the field" <|
                \_ ->
                    let
                        model =
                            Editor.addBelow (modelWith 0 sample)
                                |> typeText "hello"
                                |> Editor.fieldKey "Escape"
                                |> Editor.fieldKey "d"
                                |> Editor.fieldKey "d"
                    in
                    Editor.submitField model |> .items |> List.length |> Expect.equal 5
            ]
        , describe "modeLabel"
            [ test "adding in insert is INSERT" <|
                \_ -> Editor.modeLabel (Editor.addBelow (modelWith 0 sample)) |> Expect.equal "INSERT"
            , test "editing a title in insert is EDIT" <|
                \_ -> Editor.modeLabel (Editor.startEdit TitlePart (modelWith 0 sample)) |> Expect.equal "EDIT"
            ]
        ]
