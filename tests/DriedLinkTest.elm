module DriedLinkTest exposing (suite)

{-| A link to a dried thought still leads to it, in the book (OML0047).
-}

import Expect
import Fixtures exposing (item, modelWith)
import Main
import Model exposing (Model, Msg(..))
import Test exposing (Test, describe, test)


home : Model
home =
    let
        start =
            modelWith 0 [ item 1 1 "tea shelf" ]
    in
    { start
        | fileName = "home.org"
        , resting = True
        , flower = Just 1
        , dried = [ { driedAt = 1000, folded = False, items = [ item 2 1 "old kettle", item 3 2 "its lid" ] } ]
    }


open : Int -> Model
open id =
    Tuple.first (Main.update (OpenHit "home.org" id) home)


suite : Test
suite =
    describe "links to dried thoughts"
        [ test "a dried thought, or one under it, opens its branch in the book" <|
            \_ ->
                List.map (open >> (\model -> ( model.book, model.bookOpen, model.flower ))) [ 2, 3 ]
                    |> Expect.equal (List.repeat 2 ( True, Just 1000, Nothing ))
        , test "a thought still on the page opens as a flower" <|
            \_ ->
                open 1
                    |> (\model -> ( model.book, model.flower ))
                    |> Expect.equal ( False, Just 1 )
        ]
