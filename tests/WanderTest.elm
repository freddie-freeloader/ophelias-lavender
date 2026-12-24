module WanderTest exposing (suite)

{-| The neighbours of a thought, in either direction.
-}

import Expect
import Fixtures exposing (item)
import Model exposing (initialModel)
import Test exposing (Test, describe, test)
import Wander


thought id orgId title =
    let
        one =
            item id 1 title
    in
    { one | orgId = orgId }


hit file id =
    { file = file, id = id, title = "Far away", folded = False, dried = False }


middle =
    thought 1 "ml-a" "Tea [[id:ml-b][shelf]]"


model =
    { initialModel
        | fileName = "home.org"
        , items = [ middle, thought 2 "ml-b" "Shelf", thought 3 "ml-c" "Near [[id:ml-a][tea]]", thought 4 "ml-d" "Alone" ]
        , dried = [ { driedAt = 1, folded = False, items = [ thought 5 "ml-e" "Old [[id:ml-a][tea]]" ] } ]
        , linkedAway = [ hit "plants.org" 7, hit "home.org" 2 ]
        , backlinks = [ hit "plants.org" 7, hit "home.org" 3 ]
    }


suite : Test
suite =
    describe "wandering"
        [ test "links in either direction, dried and other files, each once" <|
            \_ ->
                Wander.neighbours model middle
                    |> List.map (\n -> ( n.file, n.id, n.dried ))
                    |> Expect.equal
                        [ ( "home.org", 2, False )
                        , ( "home.org", 3, False )
                        , ( "home.org", 5, True )
                        , ( "plants.org", 7, False )
                        ]
        , test "a thought on its own has none" <|
            \_ ->
                Wander.neighbours { model | linkedAway = [], backlinks = [] } (thought 4 "ml-d" "Alone")
                    |> Expect.equal []
        , test "at most six are drawn" <|
            \_ ->
                Wander.neighbours { model | linkedAway = List.map (hit "plants.org") (List.range 10 20) } middle
                    |> Wander.drawn
                    |> List.length
                    |> Expect.equal 6
        ]
