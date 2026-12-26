module ReorderTest exposing (suite)

import Expect
import Outline exposing (Item, Keyword(..))
import Test exposing (Test, describe, test)


item : Int -> Int -> Item
item id level =
    { id = id, title = String.fromInt id, description = "", keyword = Note, level = level, tags = "", keep = "", word = "", orgId = "" }


{-| Two branches and a lone thought:
1 (with 2 under it), 3 (with 4 under it), 5.
-}
list : List Item
list =
    [ item 1 1, item 2 2, item 3 1, item 4 2, item 5 1 ]


shape : List Item -> List ( Int, Int )
shape =
    List.map (\x -> ( x.id, x.level ))


suite : Test
suite =
    describe "moving a branch up, down and by dragging"
        [ test "up takes its own thoughts past the branch above" <|
            \_ ->
                shape (Outline.moveUp 2 list)
                    |> Expect.equal [ ( 3, 1 ), ( 4, 2 ), ( 1, 1 ), ( 2, 2 ), ( 5, 1 ) ]
        , test "down does the same the other way" <|
            \_ ->
                shape (Outline.moveDown 0 list)
                    |> Expect.equal [ ( 3, 1 ), ( 4, 2 ), ( 1, 1 ), ( 2, 2 ), ( 5, 1 ) ]
        , test "a first child does not leave its parent" <|
            \_ ->
                ( Outline.moveUp 3 list, Outline.moveDown 1 list )
                    |> Expect.equal ( list, list )
        , test "the ends stay where they are" <|
            \_ ->
                ( Outline.moveUp 0 list, Outline.moveDown 4 list )
                    |> Expect.equal ( list, list )
        , test "a drop goes after the row above, at the asked level" <|
            \_ ->
                shape (Outline.moveTo 5 (Just 1) False 2 list)
                    |> Expect.equal [ ( 1, 1 ), ( 5, 2 ), ( 2, 2 ), ( 3, 1 ), ( 4, 2 ) ]
        , test "a drop never takes the thoughts below away from their parent" <|
            \_ ->
                shape (Outline.moveTo 5 (Just 1) False 1 list)
                    |> Expect.equal [ ( 1, 1 ), ( 5, 2 ), ( 2, 2 ), ( 3, 1 ), ( 4, 2 ) ]
        , test "a drop goes one level deeper than the row above at the most" <|
            \_ ->
                shape (Outline.moveTo 1 (Just 5) False 9 list)
                    |> Expect.equal [ ( 3, 1 ), ( 4, 2 ), ( 5, 1 ), ( 1, 2 ), ( 2, 3 ) ]
        , test "a drop at the top" <|
            \_ ->
                shape (Outline.moveTo 5 Nothing False 3 list)
                    |> Expect.equal [ ( 5, 1 ), ( 1, 1 ), ( 2, 2 ), ( 3, 1 ), ( 4, 2 ) ]
        , test "a drop after a folded row does not go inside it" <|
            \_ ->
                shape (Outline.moveTo 5 (Just 1) True 2 list)
                    |> Expect.equal [ ( 1, 1 ), ( 2, 2 ), ( 5, 1 ), ( 3, 1 ), ( 4, 2 ) ]
        , test "a branch cannot be dropped into itself" <|
            \_ ->
                Outline.moveTo 1 (Just 2) False 3 list
                    |> Expect.equal list
        ]
