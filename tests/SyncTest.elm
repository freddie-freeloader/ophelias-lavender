module SyncTest exposing (suite)

import Dict
import Expect
import Jmap.Client exposing (SetResult, Stamped, Write(..))
import Jmap.Task exposing (Task)
import Outline exposing (Item, Keyword(..))
import Sync exposing (Link, plan)
import Test exposing (Test, describe, test)


item : Int -> String -> Keyword -> Item
item id title keyword =
    { id = id, title = title, description = "", keyword = keyword, level = 1 }


remote : String -> String -> String -> String -> Task
remote id title progress updated =
    { id = id
    , title = title
    , description = ""
    , progress = progress
    , percentComplete = Nothing
    , due = Nothing
    , updated = updated
    }


link : String -> String -> Maybe String -> Link
link modified updated remoteId =
    { modified = modified, remoteId = remoteId, remoteUpdated = updated }


run : List Item -> List (Int, Link) -> List Task -> Sync.Plan
run items links tasks =
    plan { nextId = 1 } items (Dict.fromList links) tasks


suite : Test
suite =
    describe "Sync"
        [ describe "touch"
            [ test "stamps the items that changed or are new, and no others" <|
                \_ ->
                    let
                        before =
                            [ item 1 "Kept" Todo, item 2 "Edited" Todo ]

                        after =
                            [ item 1 "Kept" Todo, item 2 "Edited now" Todo, item 3 "New" Todo ]

                        links =
                            Sync.touch "2026-01-02T00:00:00.000Z" before after Dict.empty
                    in
                    Dict.keys links |> Expect.equal [ 2, 3 ]
            ]
        , describe "plan"
            [ test "an item never sent is created, under its own id" <|
                \_ ->
                    (run [ item 1 "Local" Todo ] [] []).writes
                        |> Expect.equal [ Create "1" { title = "Local", description = "", progress = "needs-action" } ]
            , test "a local change newer than the server's copy is sent as an update" <|
                \_ ->
                    (run [ item 1 "Changed here" Todo ] [ ( 1, link "2026-02-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Old" "needs-action" "2026-01-01T00:00:00.000Z" ]).writes
                        |> Expect.equal [ Update "t1" { title = "Changed here", description = "", progress = "needs-action" } ]
            , test "a server change newer than the local one replaces the item" <|
                \_ ->
                    let
                        result =
                            run [ item 1 "Local" Todo ] [ ( 1, link "2026-01-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "From server" "in-process" "2026-03-01T00:00:00.000Z" ]
                    in
                    ( List.map (\i -> ( i.title, i.keyword )) result.items, result.writes, result.pulled )
                        |> Expect.equal ( [ ( "From server", Doing ) ], [], 1 )
            , test "when both changed, the newer change wins: the server here" <|
                \_ ->
                    let
                        result =
                            run [ item 1 "Local" Todo ] [ ( 1, link "2026-02-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Server" "completed" "2026-03-01T00:00:00.000Z" ]
                    in
                    ( List.map .title result.items, result.writes ) |> Expect.equal ( [ "Server" ], [] )
            , test "when both changed, the newer change wins: the local one" <|
                \_ ->
                    (run [ item 1 "Local" Todo ] [ ( 1, link "2026-04-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Server" "completed" "2026-03-01T00:00:00.000Z" ]).writes
                        |> Expect.equal [ Update "t1" { title = "Local", description = "", progress = "needs-action" } ]
            , test "an unchanged pair is left alone" <|
                \_ ->
                    let
                        result =
                            run [ item 1 "Same" Todo ] [ ( 1, link "2026-01-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Same" "needs-action" "2026-01-01T00:00:00.000Z" ]
                    in
                    ( result.writes, result.pulled, result.dropped ) |> Expect.equal ( [], 0, 0 )
            , test "a task only on the server is added to the outline after the others" <|
                \_ ->
                    let
                        result =
                            run [ item 1 "Mine" Todo ] [] [ remote "t9" "Theirs" "needs-action" "2026-01-01T00:00:00.000Z" ]
                    in
                    ( List.map (\i -> ( i.id, i.title )) result.items, result.nextId ) |> Expect.equal ( [ ( 1, "Mine" ), ( 2, "Theirs" ) ], 3 )
            , test "an item deleted here destroys its server task" <|
                \_ ->
                    let
                        result =
                            run [] [ ( 1, link "2026-01-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Gone here" "needs-action" "2026-01-01T00:00:00.000Z" ]
                    in
                    ( result.writes, result.items ) |> Expect.equal ( [ Destroy "t1" ], [] )
            , test "a server task removed on the server is removed here, if unchanged here" <|
                \_ ->
                    let
                        result =
                            run [ item 1 "Removed there" Todo ] [ ( 1, link "2026-01-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] []
                    in
                    ( result.items, result.dropped, result.writes ) |> Expect.equal ( [], 1, [] )
            , test "a server task removed on the server but changed here is sent again as new" <|
                \_ ->
                    (run [ item 1 "Changed" Todo ] [ ( 1, link "2026-02-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] []).writes
                        |> Expect.equal [ Create "1" { title = "Changed", description = "", progress = "needs-action" } ]
            ]
        , describe "applyResult"
            [ test "a created task gets its server id and time; an updated one its new time" <|
                \_ ->
                    let
                        result : SetResult
                        result =
                            { created = Dict.fromList [ ( "7", { id = "t42", updated = "2026-05-01T00:00:00.000Z" } ) ]
                            , updated = Dict.fromList [ ( "t1", "2026-05-02T00:00:00.000Z" ) ]
                            , destroyed = []
                            , refused = 0
                            }

                        links =
                            Sync.applyResult result
                                (Dict.fromList
                                    [ ( 7, link "2026-04-01T00:00:00.000Z" "" Nothing )
                                    , ( 1, link "2026-04-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") )
                                    ]
                                )
                    in
                    Dict.toList links
                        |> Expect.equal
                            [ ( 1, link "2026-04-01T00:00:00.000Z" "2026-05-02T00:00:00.000Z" (Just "t1") )
                            , ( 7, link "2026-04-01T00:00:00.000Z" "2026-05-01T00:00:00.000Z" (Just "t42") )
                            ]
            ]
        ]
