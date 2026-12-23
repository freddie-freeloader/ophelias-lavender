module HistoryTest exposing (suite)

import Expect
import Fixtures exposing (modelWith, sample)
import History
import Model exposing (Model)
import Test exposing (Test, describe, test)


{-| The model after a change that keeps only the first two items and moves the cursor to the second.
-}
changed : Model -> Model
changed model =
    { model | items = List.take 2 sample, cursor = 1 }


{-| One change, recorded: from the sample outline to its first two items.
-}
recorded : Model
recorded =
    let
        start =
            modelWith 0 sample
    in
    History.record start (changed start)


suite : Test
suite =
    describe "History"
        [ describe "undo"
            [ test "puts back the items and the cursor from before the change" <|
                \_ ->
                    History.undo recorded
                        |> (\model -> ( model.items, model.cursor ))
                        |> Expect.equal ( sample, 0 )
            , test "says so when there is nothing to undo" <|
                \_ ->
                    History.undo (modelWith 0 sample)
                        |> (\model -> ( model.items, model.status ))
                        |> Expect.equal ( sample, "Nothing to undo" )
            ]
        , describe "redo"
            [ test "puts back the change that undo took away" <|
                \_ ->
                    History.redo (History.undo recorded)
                        |> (\model -> ( model.items, model.cursor ))
                        |> Expect.equal ( List.take 2 sample, 1 )
            , test "says so when there is nothing to redo" <|
                \_ ->
                    History.redo recorded
                        |> .status
                        |> Expect.equal "Nothing to redo"
            ]
        , describe "a new change"
            [ test "clears the redo stack" <|
                \_ ->
                    let
                        undone =
                            History.undo recorded

                        newer =
                            History.record undone { undone | items = [] }
                    in
                    newer.redo |> Expect.equal []
            ]
        , describe "clear"
            [ test "forgets the history, so there is nothing to undo" <|
                \_ ->
                    History.clear recorded
                        |> History.undo
                        |> .status
                        |> Expect.equal "Nothing to undo"
            ]
        ]
