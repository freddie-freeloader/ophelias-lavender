module OutlineTest exposing (suite)

import Expect
import Outline exposing (Item)
import Test exposing (Test, describe, test)


item : Int -> Int -> String -> Item
item id level title =
    { id = id, title = title, description = "", keyword = Outline.Todo, level = level, tags = "", keep = "", word = "", orgId = "" }


{-| Org-style outline:

    * A           (index 0)
    ** A1         (index 1)
    *** A1a       (index 2)
    ** A2         (index 3)
    * B           (index 4)

-}
sample : List Item
sample =
    [ item 1 1 "A"
    , item 2 2 "A1"
    , item 3 3 "A1a"
    , item 4 2 "A2"
    , item 5 1 "B"
    ]


ids : List Item -> List Int
ids =
    List.map .id


levels : List Item -> List Int
levels =
    List.map .level


dones : List Item -> List Bool
dones =
    List.map Outline.isDone


keywords : List Item -> List Outline.Keyword
keywords =
    List.map .keyword


suite : Test
suite =
    describe "Outline"
        [ describe "subtreeEnd"
            [ test "covers all descendants" <|
                \_ -> Outline.subtreeEnd 0 sample |> Expect.equal 4
            , test "covers a middle branch" <|
                \_ -> Outline.subtreeEnd 3 sample |> Expect.equal 4
            , test "is the next index for a leaf" <|
                \_ -> Outline.subtreeEnd 2 sample |> Expect.equal 3
            , test "is the length for the last top-level item" <|
                \_ -> Outline.subtreeEnd 4 sample |> Expect.equal 5
            ]
        , describe "deleteSubtree"
            [ test "removes the item and its children" <|
                \_ -> Outline.deleteSubtree 1 sample |> ids |> Expect.equal [ 1, 4, 5 ]
            , test "removing a leaf only removes that leaf" <|
                \_ -> Outline.deleteSubtree 2 sample |> ids |> Expect.equal [ 1, 2, 4, 5 ]
            ]
        , describe "demote (indent)"
            [ test "nests the subtree under the item above" <|
                \_ -> Outline.demote 3 sample |> levels |> Expect.equal [ 1, 2, 3, 3, 1 ]
            , test "is a no-op for the first item" <|
                \_ -> Outline.demote 0 sample |> levels |> Expect.equal [ 1, 2, 3, 2, 1 ]
            , test "is a no-op when the item above is shallower" <|
                \_ -> Outline.demote 1 sample |> levels |> Expect.equal [ 1, 2, 3, 2, 1 ]
            ]
        , describe "promote (outdent)"
            [ test "lifts the subtree one level" <|
                \_ -> Outline.promote 1 sample |> levels |> Expect.equal [ 1, 1, 2, 2, 1 ]
            , test "never goes below level 1" <|
                \_ -> Outline.promote 4 sample |> levels |> Expect.equal [ 1, 2, 3, 2, 1 ]
            ]
        , describe "cycle"
            [ test "moves the whole subtree from TODO to DOING" <|
                \_ -> Outline.cycle 0 sample |> keywords |> Expect.equal [ Outline.Doing, Outline.Doing, Outline.Doing, Outline.Doing, Outline.Todo ]
            , test "moves the whole subtree from DOING to DONE" <|
                \_ -> Outline.cycle 0 (Outline.cycle 0 sample) |> dones |> Expect.equal [ True, True, True, True, False ]
            , test "goes back to TODO after DONE" <|
                \_ -> Outline.cycle 0 (Outline.cycle 0 (Outline.cycle 0 sample)) |> keywords |> Expect.equal (List.map (\_ -> Outline.Todo) sample)
            , test "cycles only the subtree it is given" <|
                \_ -> Outline.cycle 1 sample |> keywords |> Expect.equal [ Outline.Todo, Outline.Doing, Outline.Doing, Outline.Todo, Outline.Todo ]
            ]
        , describe "progress"
            [ test "counts all descendants" <|
                \_ -> Outline.progress 0 sample |> Expect.equal (Just ( 0, 3 ))
            , test "is Nothing for a leaf" <|
                \_ -> Outline.progress 2 sample |> Expect.equal Nothing
            ]
        , describe "visibleBy"
            [ test "keeps ancestors of matching items" <|
                \_ ->
                    let
                        doneSome =
                            List.map
                                (\x ->
                                    if x.id == 3 then
                                        { x | keyword = Outline.Done }

                                    else
                                        x
                                )
                                sample
                    in
                    Outline.visibleBy Outline.isDone doneSome |> ids |> Expect.equal [ 1, 2, 3 ]
            , test "drops branches with no match" <|
                \_ -> Outline.visibleBy Outline.isDone sample |> Expect.equal []
            ]
        , describe "subtree"
            [ test "is the item and everything under it" <|
                \_ -> Outline.subtree 0 sample |> ids |> Expect.equal [ 1, 2, 3, 4 ]
            ]
        , describe "rebase"
            [ test "moves the root to the target level, keeping relative depths" <|
                \_ -> Outline.rebase 2 (Outline.subtree 0 sample) |> levels |> Expect.equal [ 2, 3, 4, 3 ]
            , test "leaves a block alone when its root is already at the target level" <|
                \_ -> Outline.rebase 1 (Outline.subtree 4 sample) |> levels |> Expect.equal [ 1 ]
            , test "is empty for an empty block" <|
                \_ -> Outline.rebase 3 [] |> Expect.equal []
            ]
        , describe "insertAt"
            [ test "inserts before the given index" <|
                \_ -> Outline.insertAt 1 (item 9 2 "new") sample |> ids |> Expect.equal [ 1, 9, 2, 3, 4, 5 ]
            ]
        ]
