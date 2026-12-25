module SelectionTest exposing (suite)

import Expect
import Fixtures exposing (item, modelWith, sample)
import Model exposing (Filter(..))
import Outline exposing (Item)
import Selection
import Test exposing (Test, describe, test)


titles : List Item -> List String
titles =
    List.map .title


suite : Test
suite =
    describe "Selection"
        [ describe "visible"
            [ test "shows every item with the All filter" <|
                \_ -> Selection.visible (modelWith 0 sample) |> List.length |> Expect.equal 5
            , test "the Open filter hides done items, keeping their open children" <|
                \_ ->
                    let
                        model =
                            modelWith 0
                                (List.map
                                    (\x ->
                                        if x.id == 1 then
                                            { x | keyword = Outline.Done }

                                        else
                                            x
                                    )
                                    sample
                                )
                    in
                    Selection.visible { model | filter = Open } |> titles |> Expect.equal [ "A", "A1", "A1a", "A2", "B" ]
            , test "the Open filter keeps DOING items, since they are still open work" <|
                \_ ->
                    let
                        model =
                            modelWith 0
                                (List.map
                                    (\x ->
                                        if x.id == 2 then
                                            { x | keyword = Outline.Doing }

                                        else
                                            x
                                    )
                                    sample
                                )
                    in
                    Selection.visible { model | filter = Open } |> titles |> Expect.equal [ "A", "A1", "A1a", "A2", "B" ]
            , test "the Done filter keeps done items and the ancestors they need" <|
                \_ ->
                    let
                        model =
                            modelWith 0
                                (List.map
                                    (\x ->
                                        if x.id == 3 then
                                            { x | keyword = Outline.Done }

                                        else
                                            x
                                    )
                                    sample
                                )
                    in
                    Selection.visible { model | filter = Done } |> titles |> Expect.equal [ "A", "A1", "A1a" ]
            ]
        , describe "selectedItem"
            [ test "is the visible item at the cursor" <|
                \_ -> Selection.selectedItem (modelWith 2 sample) |> Maybe.map .title |> Expect.equal (Just "A1a")
            , test "is Nothing for an empty outline" <|
                \_ -> Selection.selectedItem (modelWith 0 []) |> Expect.equal Nothing
            ]
        , describe "moveCursor"
            [ test "moves by the delta" <|
                \_ -> (modelWith 0 sample |> Selection.moveCursor 2).cursor |> Expect.equal 2
            , test "stops at the top" <|
                \_ -> (modelWith 1 sample |> Selection.moveCursor -5).cursor |> Expect.equal 0
            , test "stops at the bottom" <|
                \_ -> (modelWith 3 sample |> Selection.moveCursor 9).cursor |> Expect.equal 4
            , test "an empty outline keeps the cursor at 0" <|
                \_ -> (modelWith 0 [] |> Selection.moveCursor 3).cursor |> Expect.equal 0
            ]
        , describe "selectById"
            [ test "puts the cursor on a visible item" <|
                \_ -> (modelWith 0 sample |> Selection.selectById 4).cursor |> Expect.equal 3
            , test "leaves the cursor in range when the item is not visible" <|
                \_ -> (modelWith 3 sample |> Selection.selectById 99).cursor |> Expect.equal 3
            ]
        , describe "fullIndexOf"
            [ test "is the position in the whole outline, even when filtered" <|
                \_ ->
                    let
                        model =
                            modelWith 0
                                (List.map
                                    (\x ->
                                        if x.id == 1 then
                                            { x | keyword = Outline.Done }

                                        else
                                            x
                                    )
                                    sample
                                )
                    in
                    Selection.fullIndexOf (item 5 1 "B") model |> Expect.equal 4
            ]
        , describe "filters"
            [ test "cycle all, open, done, all" <|
                \_ ->
                    [ Selection.nextFilter All, Selection.nextFilter Open, Selection.nextFilter Done ]
                        |> Expect.equal [ Open, Done, All ]
            , test "names are lowercase" <|
                \_ -> List.map Selection.filterName [ All, Open, Done ] |> Expect.equal [ "all", "open", "done" ]
            ]
        ]
