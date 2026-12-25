module SideTest exposing (suite)

{-| The side of Files stays put while writing, and only its button folds it.
-}

import Expect
import Fixtures exposing (modelWith, sample, typeText)
import Main
import Model exposing (Mode(..), Model, Msg(..))
import Test exposing (Test, describe, test)


run : Msg -> Model -> Model
run msg model =
    Tuple.first (Main.update msg model)


suite : Test
suite =
    describe "the side of Files"
        [ test "folding stays through typing" <|
            \_ ->
                modelWith 0 sample
                    |> run (FoldSide True)
                    |> run ClickedNew
                    |> typeText "x"
                    |> run StopTyping
                    |> .sideFolded
                    |> Expect.equal True
        , test "choosing something beside the outline keeps what was being typed" <|
            \_ ->
                modelWith 0 sample
                    |> run ClickedNew
                    |> typeText "do not lose me"
                    |> run OpenFolder
                    |> (\model -> ( List.any (.title >> (==) "do not lose me") model.items, model.mode ))
                    |> Expect.equal ( True, Normal )
        ]
