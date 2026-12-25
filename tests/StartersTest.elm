module StartersTest exposing (suite)

{-| Gentle starters for an empty page (OML0079).
-}

import Expect
import Fixtures exposing (modelWith)
import Main
import Model exposing (Mode(..), Model, Msg(..))
import Test exposing (Test, describe, test)


run : Msg -> Model -> Model
run msg model =
    Tuple.first (Main.update msg model)


blank : Model
blank =
    let
        model =
            modelWith 0 []
    in
    { model | capturing = True, tending = False, mode = Insert }


suite : Test
suite =
    describe "gentle starters"
        [ test "a starter leaves the page empty, changes what it asks, and typing goes on" <|
            \_ ->
                blank
                    |> run (ShowStarters True)
                    |> run (PickStarter "Full, half or low?")
                    |> (\model -> ( ( model.items, model.starter ), ( model.choosingStarter, model.mode ) ))
                    |> Expect.equal ( ( [], Just "Full, half or low?" ), ( False, Insert ) )
        , test "the chooser stays open until something is chosen" <|
            \_ ->
                blank
                    |> run (ShowStarters True)
                    |> run (KeyPressed "j")
                    |> .choosingStarter
                    |> Expect.equal True
        , test "Esc goes back to the empty page" <|
            \_ ->
                blank
                    |> run (ShowStarters True)
                    |> run (KeyPressed "Escape")
                    |> (\model -> ( model.choosingStarter, model.starter, model.mode ))
                    |> Expect.equal ( False, Nothing, Insert )
        ]
