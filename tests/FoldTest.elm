module FoldTest exposing (suite)

import Expect
import Fixtures exposing (item, modelWith)
import Model exposing (Model)
import Selection
import Set
import Test exposing (Test, describe, test)


titles : Model -> List String
titles model =
    List.map .title (Selection.visible model)


{-| Two top-level branches. "Work" has "Email" and "Plan" (with "Draft" under it).
-}
outline : Model
outline =
    modelWith 0
        [ item 1 1 "Work"
        , item 2 2 "Email"
        , item 3 2 "Plan"
        , item 4 3 "Draft"
        , item 5 1 "Home"
        , item 6 2 "Shopping"
        ]


suite : Test
suite =
    describe "Folding and zooming"
        [ test "with nothing folded, everything shows" <|
            \_ ->
                titles outline
                    |> Expect.equal [ "Work", "Email", "Plan", "Draft", "Home", "Shopping" ]
        , test "a folded branch hides everything under it and keeps its title" <|
            \_ ->
                titles { outline | folded = Set.fromList [ 1 ] }
                    |> Expect.equal [ "Work", "Home", "Shopping" ]
        , test "folding a nested branch hides only what is under it" <|
            \_ ->
                titles { outline | folded = Set.fromList [ 3 ] }
                    |> Expect.equal [ "Work", "Email", "Plan", "Home", "Shopping" ]
        , test "moving skips what is folded" <|
            \_ ->
                let
                    folded =
                        { outline | folded = Set.fromList [ 1 ], cursor = 0 }
                in
                Selection.moveCursor 1 folded
                    |> Selection.selectedItem
                    |> Maybe.map .title
                    |> Expect.equal (Just "Home")
        , test "zooming shows only that branch" <|
            \_ ->
                titles { outline | zoomed = Just 1 }
                    |> Expect.equal [ "Work", "Email", "Plan", "Draft" ]
        , test "zooming into a nested branch shows its own part" <|
            \_ ->
                titles { outline | zoomed = Just 3 }
                    |> Expect.equal [ "Plan", "Draft" ]
        , test "a branch with nothing under it has no children" <|
            \_ ->
                Selection.hasChildren outline (item 2 2 "Email")
                    |> Expect.equal False
        , test "a branch with children has children" <|
            \_ ->
                Selection.hasChildren outline (item 1 1 "Work")
                    |> Expect.equal True
        ]
