module MoveTest exposing (suite)

{-| A thought moved to another file stays moved: here, in a downloaded `.org` file,
and at the next sync.
-}

import Dict
import Expect
import Fixtures exposing (item, modelWith)
import Jmap.Task exposing (Task)
import Json.Encode as Encode
import Main
import Model exposing (Model, Msg(..))
import Set
import Sync
import Test exposing (Test, describe, test)


run : Msg -> Model -> Model
run msg model =
    Tuple.first (Main.update msg model)


synced : Sync.Link
synced =
    { modified = "2026-01-01T00:00:00.000Z", remoteId = Just "t1", remoteUpdated = "2026-01-01T00:00:00.000Z" }


task : String -> Task
task list =
    { id = "t1", title = "tea shelf", description = "", progress = "needs-action", percentComplete = Nothing, due = Nothing, updated = "2026-01-01T00:00:00.000Z", listId = list, uid = "" }


emptyShelf : Encode.Value
emptyShelf =
    Encode.object
        [ ( "file", Encode.string "shelf.org" )
        , ( "savedAt", Encode.null )
        , ( "items", Encode.list identity [] )
        , ( "links", Encode.list identity [] )
        ]


moved : Model
moved =
    let
        start =
            modelWith 0 [ item 1 1 "tea shelf" ]
    in
    { start | fileName = "home.org", files = [ "home.org" ], links = Dict.fromList [ ( 1, synced ) ], resting = True }
        |> run (OpenFlower 1)
        |> run (PutFlowerIn "shelf")
        |> run (ItemsLoaded emptyShelf)


plan : String -> Model -> List Task -> Sync.Plan
plan list model tasks =
    Sync.plan { nextId = model.nextId, listId = list, kept = Set.empty } model.items model.links tasks


suite : Test
suite =
    describe "a synced thought put in another file"
        [ test "does not come back to the old file, and is not destroyed" <|
            \_ ->
                let
                    after =
                        plan "home" moved [ task "home" ]
                in
                ( after.items, after.writes )
                    |> Expect.equal ( [], [] )
        , test "stays away after the old file is downloaded and opened again" <|
            \_ ->
                let
                    links =
                        Sync.tombstonesOf (Sync.filePreamble moved.links moved.items moved.preamble)

                    after =
                        plan "home" { moved | links = links } [ task "home" ]
                in
                ( after.items, after.writes )
                    |> Expect.equal ( [], [] )
        , test "is forgotten by the old file once the server task has moved" <|
            \_ ->
                let
                    after =
                        plan "home" moved [ task "shelf" ]
                in
                ( after.items, after.writes, Dict.toList after.links )
                    |> Expect.equal ( [], [], [] )
        , test "has its server task moved to the new file's list" <|
            \_ ->
                let
                    there =
                        modelWith 0 [ item 1 1 "tea shelf" ]

                    after =
                        plan "shelf" { there | links = Dict.fromList [ ( 1, synced ) ] } [ task "home" ]
                in
                List.length after.writes
                    |> Expect.equal 1
        ]
