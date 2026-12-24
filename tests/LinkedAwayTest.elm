module LinkedAwayTest exposing (suite)

{-| A link to a thought in another file can be followed, and Back returns.
-}

import Expect
import Fixtures exposing (item)
import Main
import Model exposing (Msg(..), Show(..), initialModel)
import Test exposing (Test, describe, test)


open =
    let
        one =
            item 1 1 "Tea shelf"
    in
    { initialModel | resting = True, fileName = "home.org", items = [ one ], flower = Just 1 }


suite : Test
suite =
    describe "links across files"
        [ test "following one remembers where you were" <|
            \_ ->
                Main.update (OpenHit "garden.org" 4) open
                    |> Tuple.first
                    |> .pendingShow
                    |> Expect.equal (Just (ShowOnTrail 4 [ ( "home.org", 1 ) ]))
        , test "Back goes to the file you came from" <|
            \_ ->
                Main.update BackFlower { open | fileName = "garden.org", flowerTrail = [ ( "home.org", 1 ) ] }
                    |> Tuple.first
                    |> .pendingShow
                    |> Expect.equal (Just (ShowOnTrail 1 []))
        ]
