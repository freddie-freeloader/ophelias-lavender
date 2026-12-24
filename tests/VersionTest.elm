module VersionTest exposing (suite)

{-| A thought changed in two places can be settled on one version (OML0071).
-}

import Dry
import Expect
import Fixtures exposing (item, modelWith)
import Main
import Model exposing (Model, Msg(..))
import Outline exposing (Item)
import Test exposing (Test, describe, test)


named : String -> Item -> Item
named orgId one =
    { one | orgId = orgId }


both : Model
both =
    modelWith 0
        [ named "a" (item 1 1 "vet on Monday")
        , named "a-2" (item 2 1 "vet, ask about ears")
        , named "c" (item 3 2 "bring the card")
        ]


run : Msg -> Model -> Model
run msg model =
    Tuple.first (Main.update msg model)


titles : List Item -> List ( String, Int )
titles =
    List.map (\one -> ( one.title, one.level ))


suite : Test
suite =
    describe "two versions of one thought"
        [ test "each finds the other, and a lone thought has none" <|
            \_ ->
                ( List.map (\one -> Dry.twin one both.items |> Maybe.map .id) both.items
                , Dry.twin (item 9 1 "no id") both.items
                )
                    |> Expect.equal ( [ Just 2, Just 1, Nothing ], Nothing )
        , test "letting one go leaves what is under it with the kept one" <|
            \_ ->
                let
                    after =
                        run (DryVersion 2) both
                in
                ( titles after.items, List.map (.items >> titles) after.dried )
                    |> Expect.equal
                        ( [ ( "vet on Monday", 1 ), ( "bring the card", 2 ) ]
                        , [ [ ( "vet, ask about ears", 1 ) ] ]
                        )
        , test "with nothing beside it, what was under moves up" <|
            \_ ->
                run (DryVersion 1) (modelWith 0 [ named "a" (item 1 1 "old"), named "c" (item 3 2 "under") ])
                    |> .items
                    |> titles
                    |> Expect.equal [ ( "under", 1 ) ]
        , test "the open flower moves to the kept version, and undo brings both back" <|
            \_ ->
                let
                    open =
                        { both | flower = Just 1, resting = True }

                    after =
                        run (DryVersion 1) open
                in
                ( after.flower, titles (run UndoDry after).items )
                    |> Expect.equal ( Just 2, titles both.items )
        ]
