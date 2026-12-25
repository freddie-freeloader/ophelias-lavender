module NoteTest exposing (suite)

import Actions
import Dict
import Editor
import Expect
import Fixtures exposing (item, modelWith, typeText)
import Model
import Outline exposing (Keyword(..))
import Selection
import Set
import Sync
import Test exposing (Test, describe, test)
import Vim


{-| The item with its keyword changed.
-}
withKeyword : Keyword -> Outline.Item -> Outline.Item
withKeyword keyword it =
    { it | keyword = keyword }


{-| A task with a note and a finished task under it.
-}
withNote : List Outline.Item
withNote =
    [ item 1 1 "Parent"
    , withKeyword Note (item 2 2 "Thought")
    , withKeyword Done (item 3 2 "Done child")
    ]


suite : Test
suite =
    describe "Notes"
        [ describe "thoughts on the capture page"
            [ test "a thought typed on the capture page starts as a note" <|
                \_ ->
                    let
                        base =
                            modelWith 0 []

                        capture =
                            { base | capturing = True, fileName = "" }

                        typed =
                            Editor.addBelow capture
                                |> typeText "x"
                                |> Editor.fieldKey "Escape"
                    in
                    List.map .keyword typed.items |> Expect.equal [ Note ]
            , test "a thought typed on a saved page starts with no status either" <|
                \_ ->
                    let
                        typed =
                            Editor.addBelow (modelWith 0 [])
                                |> typeText "x"
                                |> Editor.fieldKey "Enter"
                    in
                    List.map .keyword typed.items |> Expect.equal [ Note ]
            ]
        , describe "states"
            [ test "Enter turns a note into a TODO" <|
                \_ ->
                    Outline.nextKeyword Note |> Expect.equal Todo
            , test "n turns a task into a note, and a note back into a TODO" <|
                \_ ->
                    let
                        toNote =
                            Actions.toggleNote (modelWith 0 [ item 1 1 "Task" ])

                        back =
                            Actions.toggleNote toNote
                    in
                    ( List.map .keyword toNote.items, List.map .keyword back.items )
                        |> Expect.equal ( [ Note ], [ Todo ] )
            , test "n changes only the selected item, not its subtree" <|
                \_ ->
                    Outline.toggleNote 0 withNote
                        |> List.map .keyword
                        |> Expect.equal [ Note, Note, Done ]
            , test "the n key is the toggle" <|
                \_ ->
                    Vim.normal Nothing "n" |> Tuple.second |> Expect.equal (Just Vim.ToggleNote)
            , test "Enter on a parent leaves the notes under it as they are" <|
                \_ ->
                    Outline.cycle 0 withNote
                        |> List.map .keyword
                        |> Expect.equal [ Doing, Note, Doing ]
            ]
        , describe "filters and counts"
            [ test "the Open filter leaves notes out" <|
                \_ ->
                    withNote
                        |> List.filter (Selection.matchesFilter Model.Open)
                        |> List.map .title
                        |> Expect.equal [ "Parent" ]
            , test "the All filter shows notes" <|
                \_ ->
                    withNote
                        |> List.filter (Selection.matchesFilter Model.All)
                        |> List.length
                        |> Expect.equal 3
            , test "the Done filter leaves notes out" <|
                \_ ->
                    withNote
                        |> List.filter (Selection.matchesFilter Model.Done)
                        |> List.map .title
                        |> Expect.equal [ "Done child" ]
            , test "the progress count ignores notes" <|
                \_ ->
                    Outline.progress 0 withNote |> Expect.equal (Just ( 1, 1 ))
            ]
        , describe "sync"
            [ test "a note is not sent to the server" <|
                \_ ->
                    let
                        planned =
                            Sync.plan { nextId = 1, listId = "list-a", kept = Set.empty } [ withKeyword Note (item 1 1 "Thought") ] Dict.empty []
                    in
                    planned.writes |> Expect.equal []
            , test "a task turned into a note is kept locally, not deleted on the server" <|
                \_ ->
                    let
                        link : Sync.Link
                        link =
                            { modified = "2026-01-01T00:00:00Z", remoteId = Just "t-1", remoteUpdated = "" }

                        plan_ =
                            Sync.plan { nextId = 2, listId = "list-a", kept = Set.empty } [ withKeyword Note (item 1 1 "Thought") ] (Dict.fromList [ ( 1, link ) ]) []
                    in
                    ( plan_.writes, List.map .keyword plan_.items ) |> Expect.equal ( [], [ Note ] )
            ]
        ]
