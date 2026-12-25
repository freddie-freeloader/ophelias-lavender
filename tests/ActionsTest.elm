module ActionsTest exposing (suite)

import Actions
import Expect
import Fixtures exposing (item, modelWith, sample)
import Model exposing (Filter(..), Model)
import Outline exposing (Item)
import Test exposing (Test, describe, test)


titles : List Item -> List String
titles =
    List.map .title


levels : List Item -> List Int
levels =
    List.map .level


keywords : List Item -> List Outline.Keyword
keywords =
    List.map .keyword


suite : Test
suite =
    describe "Actions"
        [ describe "cycleSelected"
            [ test "moves the selected item and its subtree to DOING" <|
                \_ ->
                    (modelWith 0 sample |> Actions.cycleSelected).items
                        |> keywords
                        |> Expect.equal [ Outline.Doing, Outline.Doing, Outline.Doing, Outline.Doing, Outline.Todo ]
            , test "says which keyword it moved to" <|
                \_ -> (modelWith 0 sample |> Actions.cycleSelected).status |> Expect.equal "DOING: A"
            , test "reports nothing to cycle in an empty outline" <|
                \_ -> (modelWith 0 [] |> Actions.cycleSelected).status |> Expect.equal "Nothing here yet. Press o to add one."
            ]
        , describe "deleteSelected"
            [ test "removes the selected subtree" <|
                \_ ->
                    -- cursor on A1 (visible index 1)
                    (modelWith 1 sample |> Actions.deleteSelected).items
                        |> titles
                        |> Expect.equal [ "A", "A2", "B" ]
            , test "keeps the deleted block on the paste stack" <|
                \_ ->
                    (modelWith 1 sample |> Actions.deleteSelected).deleted
                        |> List.map titles
                        |> Expect.equal [ [ "A1", "A1a" ] ]
            , test "keeps the cursor inside the shorter list" <|
                \_ -> (modelWith 4 sample |> Actions.deleteSelected).cursor |> Expect.equal 3
            ]
        , describe "pasteDeleted"
            [ test "pastes the last deleted block below the selected subtree, at its level" <|
                \_ ->
                    -- Deleting A1 leaves the cursor on A2 (index 1), so the block goes below A2.
                    let
                        afterDelete =
                            modelWith 1 sample |> Actions.deleteSelected
                    in
                    Actions.pasteDeleted False afterDelete
                        |> (\model -> ( titles model.items, levels model.items ))
                        |> Expect.equal ( [ "A", "A2", "A1", "A1a", "B" ], [ 1, 2, 2, 3, 1 ] )
            , test "pastes above the selected item with P" <|
                \_ ->
                    let
                        afterDelete =
                            modelWith 1 sample |> Actions.deleteSelected
                    in
                    Actions.pasteDeleted True afterDelete
                        |> (\model -> titles model.items)
                        |> Expect.equal [ "A", "A1", "A1a", "A2", "B" ]
            , test "pops the stack, so the next paste brings back the one before" <|
                \_ ->
                    let
                        base =
                            modelWith 0 sample

                        model =
                            { base | deleted = [ [ item 7 1 "X" ], [ item 8 1 "Y" ] ] }
                    in
                    (Actions.pasteDeleted False model).deleted
                        |> List.map titles
                        |> Expect.equal [ [ "Y" ] ]
            , test "does nothing with an empty stack" <|
                \_ ->
                    let
                        model =
                            modelWith 0 sample
                    in
                    (Actions.pasteDeleted False model).items |> Expect.equal sample
            ]
        , describe "clearDone"
            [ test "removes finished subtrees and keeps open ones" <|
                \_ ->
                    let
                        items =
                            List.map
                                (\x ->
                                    if x.id == 1 || x.id == 2 || x.id == 3 || x.id == 4 then
                                        { x | keyword = Outline.Done }

                                    else
                                        x
                                )
                                sample
                    in
                    Actions.clearDone items |> titles |> Expect.equal [ "B" ]
            , test "keeps a finished parent whose child is still open" <|
                \_ ->
                    let
                        items =
                            List.map
                                (\x ->
                                    if x.id == 1 then
                                        { x | keyword = Outline.Done }

                                    else
                                        x
                                )
                                sample
                    in
                    Actions.clearDone items |> titles |> Expect.equal [ "A", "A1", "A1a", "A2", "B" ]
            ]
        , describe "cycleFilter"
            [ test "moves to the open filter and says so" <|
                \_ ->
                    let
                        model =
                            Actions.cycleFilter (modelWith 2 sample)
                    in
                    ( model.filter, model.cursor, model.status ) |> Expect.equal ( Open, 0, "filter: open" )
            ]
        ]
