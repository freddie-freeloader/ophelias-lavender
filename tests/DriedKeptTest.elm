module DriedKeptTest exposing (suite)

{-| Dried thoughts are never lost when their file goes away: `:delete` keeps them
under a name of their own, and `:append` takes them to the file.
-}

import Expect
import Files
import Fixtures exposing (item, modelWith)
import Json.Encode as Encode
import Main
import Model exposing (Model, Msg(..))
import Test exposing (Test, describe, test)


run : Msg -> Model -> Model
run msg model =
    Tuple.first (Main.update msg model)


home : Model
home =
    let
        start =
            modelWith 0 [ item 1 1 "tea shelf" ]
    in
    { start | fileName = "home.org", files = [ "home.org" ], dried = [ { driedAt = 1000, folded = False, items = [ item 2 1 "old kettle" ] } ] }


deleted : Model -> Model
deleted model =
    { model | confirmDelete = True } |> run (KeyPressed "y")


emptyShelf : Encode.Value
emptyShelf =
    Encode.object
        [ ( "file", Encode.string "shelf.org" )
        , ( "savedAt", Encode.null )
        , ( "items", Encode.list identity [] )
        , ( "links", Encode.list identity [] )
        ]


titles : Model -> List String
titles model =
    List.concatMap (.items >> List.map .title) model.dried


suite : Test
suite =
    describe "dried thoughts whose file goes away"
        [ test "a new file starts with an empty book" <|
            \_ -> Files.create "desk" home |> titles |> Expect.equal []
        , test "a file read from disk keeps its own book, not the open one" <|
            \_ ->
                run (FileRead [ { driedAt = 2000, folded = False, items = [ item 7 1 "old lamp" ] } ] "* a chair\n") home
                    |> Expect.all
                        [ titles >> Expect.equal [ "old lamp" ]
                        , \model -> List.all (\thought -> thought.id > 7) model.items |> Expect.equal True
                        ]
        , test "delete keeps them under a name of their own" <|
            \_ ->
                List.filter ((/=) "") (deleted home).files
                    |> Expect.equal [ "home (deleted).org" ]
        , test "a second delete of the same name does not write over the first" <|
            \_ ->
                (deleted { home | files = [ "home (deleted).org", "home.org" ] }).files
                    |> List.member "home (deleted 2).org"
                    |> Expect.equal True
        , test "the next page does not take the deleted file's dried thoughts" <|
            \_ ->
                titles (deleted home)
                    |> Expect.equal []
        , test "append takes them to the file" <|
            \_ ->
                { home | pendingMerge = Just "shelf.org" }
                    |> run (ItemsLoaded emptyShelf)
                    |> titles
                    |> Expect.equal [ "old kettle" ]
        ]
