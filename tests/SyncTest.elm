module SyncTest exposing (suite)

import Dict
import Due
import Expect
import Jmap.Client exposing (SetResult, Stamped, Write(..))
import Jmap.Task exposing (Task)
import Org
import Outline exposing (Item, Keyword(..))
import Set
import Sync exposing (Link, plan)
import Test exposing (Test, describe, test)


item : Int -> String -> Keyword -> Item
item id title keyword =
    { id = id, title = title, description = "", keyword = keyword, level = 1, tags = "", keep = "", word = "", orgId = "" }


remote : String -> String -> String -> String -> Task
remote id title progress updated =
    { id = id
    , title = title
    , description = ""
    , progress = progress
    , percentComplete = Nothing
    , due = Nothing
    , updated = updated
    , listId = ""
    , uid = ""
    }


link : String -> String -> Maybe String -> Link
link modified updated remoteId =
    { modified = modified, remoteId = remoteId, remoteUpdated = updated }


run : List Item -> List ( Int, Link ) -> List Task -> Sync.Plan
run items links tasks =
    plan { nextId = 1, listId = "list-a", kept = Set.empty } items (Dict.fromList links) tasks


dated : String -> String -> Item
dated day base =
    let
        plain =
            item 1 "Tea" Todo
    in
    { plain | keep = Org.setProperties [ ( "JMAP_DUE", base ) ] (Due.set (Just day |> Maybe.andThen nonEmpty) "") }


nonEmpty : String -> Maybe String
nonEmpty text =
    if text == "" then
        Nothing

    else
        Just text


withDue : String -> Task -> Task
withDue due task =
    { task | due = nonEmpty due }


{-| One thought synced at `updated`, against its task with this `due`.
-}
days : Item -> String -> Sync.Plan
days thought due =
    run [ thought ]
        [ ( 1, link "2026-01-01" "2026-01-01" (Just "t1") ) ]
        [ remote "t1" "Tea" "needs-action" "2026-01-01" |> withDue due ]


sentDue : Sync.Plan -> List (Maybe (Maybe String))
sentDue made =
    List.filterMap
        (\write ->
            case write of
                Update _ fields ->
                    Just fields.due

                _ ->
                    Nothing
        )
        made.writes


shownDay : Sync.Plan -> List (Maybe String)
shownDay made =
    List.map (.keep >> Due.of_) made.items


daySuite : Test
daySuite =
    describe "a thought's day"
        [ test "a day the server has never had is sent" <|
            \_ -> days (dated "2026-12-31" "") "" |> sentDue |> Expect.equal [ Just (Just "2026-12-31T00:00:00") ]
        , test "a day changed here keeps the server's time" <|
            \_ ->
                days (dated "2026-12-31" "2026-12-30") "2026-12-30T17:00:00"
                    |> sentDue
                    |> Expect.equal [ Just (Just "2026-12-31T17:00:00") ]
        , test "a day taken away here is taken away there" <|
            \_ -> days (dated "" "2026-12-30") "2026-12-30T00:00:00" |> sentDue |> Expect.equal [ Just Nothing ]
        , test "a day set there arrives here, and nothing is sent" <|
            \_ ->
                days (item 1 "Tea" Todo) "2026-12-30T09:00:00"
                    |> Expect.all [ shownDay >> Expect.equal [ Just "2026-12-30" ], .writes >> Expect.equal [] ]
        , test "a day taken away there is taken away here" <|
            \_ -> days (dated "2026-12-30" "2026-12-30") "" |> shownDay |> Expect.equal [ Nothing ]
        , test "the same day on both sides sends nothing" <|
            \_ -> days (dated "2026-12-30" "2026-12-30") "2026-12-30T00:00:00" |> .writes |> Expect.equal []
        , test "a day is remembered once the server has stored it" <|
            \_ ->
                Sync.confirmDue { created = Dict.empty, updated = Dict.singleton "t1" "later", destroyed = [], refused = 0 }
                    (Dict.fromList [ ( 1, link "" "" (Just "t1") ) ])
                    [ dated "2026-12-31" "" ]
                    |> List.map (.keep >> Org.propertyOf "JMAP_DUE")
                    |> Expect.equal [ Just "2026-12-31" ]
        ]


suite : Test
suite =
    describe "Sync"
        [ daySuite
        , describe "touch"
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
            , test "a change after a sync counts, even when the server's clock is ahead" <|
                \_ ->
                    let
                        synced =
                            link "2026-01-02T00:01:00.000Z" "2026-01-02T00:01:00.000Z" (Just "t1")

                        links =
                            Sync.touch "2026-01-02T00:00:00.000Z" [ item 1 "Old" Todo ] [ item 1 "New" Todo ] (Dict.fromList [ ( 1, synced ) ])
                    in
                    run [ item 1 "New" Todo ] (Dict.toList links) [ remote "t1" "Old" "needs-action" "2026-01-02T00:01:00.000Z" ]
                        |> .writes
                        |> List.length
                        |> Expect.equal 1
            , test "what was sent is not sent again when the server's clock is behind" <|
                \_ ->
                    let
                        result : SetResult
                        result =
                            { created = Dict.empty
                            , updated = Dict.fromList [ ( "t1", "2026-01-01T00:00:00.000Z" ) ]
                            , destroyed = []
                            , refused = 0
                            }

                        links =
                            Sync.applyResult Dict.empty result (Dict.fromList [ ( 1, link "2026-01-02T00:00:00.000Z" "2025-12-31T00:00:00.000Z" (Just "t1") ) ])
                    in
                    run [ item 1 "Sent" Todo ] (Dict.toList links) [ remote "t1" "Sent" "needs-action" "2026-01-01T00:00:00.000Z" ]
                        |> .writes
                        |> Expect.equal []
            ]
        , describe "plan"
            [ test "an item never sent is created, under a client id" <|
                \_ ->
                    (run [ item 1 "Local" Todo ] [] []).writes
                        |> Expect.equal [ Create (Sync.clientIdOf "list-a" 1) (Sync.clientIdOf "list-a" 1) { title = "Local", description = "", progress = "needs-action", due = Nothing } ]
            , test "a local change newer than the server's copy is sent as an update" <|
                \_ ->
                    (run [ item 1 "Changed here" Todo ] [ ( 1, link "2026-02-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Old" "needs-action" "2026-01-01T00:00:00.000Z" ]).writes
                        |> Expect.equal [ Update "t1" { title = "Changed here", description = "", progress = "needs-action", due = Nothing } ]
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
                        |> Expect.equal [ Update "t1" { title = "Local", description = "", progress = "needs-action", due = Nothing } ]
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
                        |> Expect.equal [ Create (Sync.clientIdOf "list-a" 1) (Sync.clientIdOf "list-a" 1) { title = "Changed", description = "", progress = "needs-action", due = Nothing } ]
            ]
        , describe "another server"
            [ test "links are kept for the account they were made with, and for the stub before accounts" <|
                \_ ->
                    let
                        links =
                            Dict.fromList [ ( 1, link "a" "a" (Just "t1") ) ]
                    in
                    ( Sync.linksFor "K1" "#+JMAP_ACCOUNT: K1\n" links |> Dict.size
                    , Sync.linksFor (Sync.accountName "http://here" "A13824") "" links |> Dict.size
                    , Sync.linksFor "K2" "#+JMAP_ACCOUNT: K1\n" links |> Dict.size
                    )
                        |> Expect.equal ( 1, 1, 0 )
            , test "a file with no links takes the account of the thoughts that move in" <|
                \_ ->
                    Sync.carried { from = "#+JMAP_ACCOUNT: K1\n", to = "" } (Dict.fromList [ ( 1, link "a" "a" (Just "t1") ) ]) Dict.empty
                        |> Tuple.mapSecond Dict.size
                        |> Expect.equal ( Sync.recordAccount "K1" "", 1 )
            , test "links do not move into a file that syncs elsewhere" <|
                \_ ->
                    Sync.carried { from = "#+JMAP_ACCOUNT: K1\n", to = "#+JMAP_ACCOUNT: K2\n" } (Dict.fromList [ ( 1, link "a" "a" (Just "t1") ) ]) Dict.empty
                        |> Tuple.second
                        |> Expect.equal Dict.empty
            ]
        , describe "client ids"
            [ test "a retry of a create sends the same client id, even after the item changed" <|
                \_ ->
                    case (run [ item 1 "Changed again" Todo ] [] []).writes of
                        [ Create clientId _ _ ] ->
                            Expect.equal (Sync.clientIdOf "list-a" 1) clientId

                        _ ->
                            Expect.fail "expected one create"
            , test "a thought's lasting id is the task's uid, so a second create is refused" <|
                \_ ->
                    let
                        thought =
                            item 1 "Named" Todo
                    in
                    (run [ { thought | orgId = "abc" } ] [] []).writes
                        |> Expect.equal [ Create (Sync.clientIdOf "list-a" 1) "abc" { title = "Named", description = "", progress = "needs-action", due = Nothing } ]
            , test "a change the server already had is not sent again" <|
                \_ ->
                    let
                        result : SetResult
                        result =
                            { created = Dict.empty, updated = Dict.fromList [ ( "t1", "" ) ], destroyed = [], refused = 0 }
                    in
                    Sync.applyResult Dict.empty result (Dict.fromList [ ( 1, link "2026-02-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ])
                        |> Dict.get 1
                        |> Expect.equal (Just (link "2026-01-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1")))
            , test "a thought whose answer was lost is linked to its task, not pulled in twice" <|
                \_ ->
                    let
                        thought =
                            item 1 "Sent" Todo

                        sent =
                            remote "t1" "Sent" "needs-action" "2026-01-01T00:00:00.000Z"

                        result =
                            run [ { thought | orgId = "abc" } ] [] [ { sent | uid = "abc" } ]
                    in
                    ( List.length result.items, Dict.get 1 result.links |> Maybe.andThen .remoteId )
                        |> Expect.equal ( 1, Just "t1" )
            , test "the same item in another file gets another client id" <|
                \_ ->
                    (plan { nextId = 1, listId = "list-b", kept = Set.empty } [ item 1 "Local" Todo ] Dict.empty []).writes
                        |> Expect.notEqual (run [ item 1 "Local" Todo ] [] []).writes
            ]
        , describe "applyResult"
            [ test "a created task gets its server id and time; an updated one its new time" <|
                \_ ->
                    let
                        result : SetResult
                        result =
                            { created = Dict.fromList [ ( "c7", { id = "t42", updated = "2026-05-01T00:00:00.000Z" } ) ]
                            , updated = Dict.fromList [ ( "t1", "2026-05-02T00:00:00.000Z" ) ]
                            , destroyed = []
                            , refused = 0
                            }

                        links =
                            Sync.applyResult (Dict.fromList [ ( "c7", 7 ) ])
                                result
                                (Dict.fromList
                                    [ ( 7, link "2026-04-01T00:00:00.000Z" "" Nothing )
                                    , ( 1, link "2026-04-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") )
                                    ]
                                )
                    in
                    Dict.toList links
                        |> Expect.equal
                            [ ( 1, link "2026-05-02T00:00:00.000Z" "2026-05-02T00:00:00.000Z" (Just "t1") )
                            , ( 7, link "2026-05-01T00:00:00.000Z" "2026-05-01T00:00:00.000Z" (Just "t42") )
                            ]
            ]
        , describe "lost replies, deletes and files"
            [ test "a create whose reply was lost is sent again under the same id, so the server can match it" <|
                \_ ->
                    let
                        first =
                            run [ item 1 "Local" Todo ] [] []

                        retry =
                            run [ item 1 "Local" Todo ] [] []
                    in
                    retry.writes |> Expect.equal first.writes
            , test "a retried create whose reply arrives links the task it made" <|
                \_ ->
                    let
                        first =
                            run [ item 1 "Local" Todo ] [] []

                        result : SetResult
                        result =
                            { created = Dict.fromList [ ( Sync.clientIdOf "list-a" 1, { id = "t9", updated = "2026-05-01T00:00:00.000Z" } ) ]
                            , updated = Dict.empty
                            , destroyed = []
                            , refused = 0
                            }

                        links =
                            Sync.applyResult first.creates result Dict.empty
                    in
                    Dict.get 1 links |> Maybe.andThen .remoteId |> Expect.equal (Just "t9")
            , test "an item deleted here before the server changed its task is restored from the server, not destroyed" <|
                \_ ->
                    let
                        result =
                            run [] [ ( 1, link "2026-01-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Changed there" "completed" "2026-02-01T00:00:00.000Z" ]
                    in
                    ( result.writes, List.map .title result.items ) |> Expect.equal ( [], [ "Changed there" ] )
            , test "an item deleted here after the server last changed its task destroys that task" <|
                \_ ->
                    let
                        result =
                            run [] [ ( 1, link "2026-03-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ] [ remote "t1" "Old" "needs-action" "2026-02-01T00:00:00.000Z" ]
                    in
                    result.writes |> Expect.equal [ Destroy "t1" ]
            , test "removing a linked item stamps its link with the time of removal" <|
                \_ ->
                    Sync.touch "2026-05-01T00:00:00.000Z" [ item 1 "Gone" Todo ] [] (Dict.fromList [ ( 1, link "2026-01-01T00:00:00.000Z" "2026-01-01T00:00:00.000Z" (Just "t1") ) ])
                        |> Dict.get 1
                        |> Maybe.map .modified
                        |> Expect.equal (Just "2026-05-01T00:00:00.000Z")
            , test "two files that share an item's number never share a create id" <|
                \_ ->
                    let
                        inA =
                            plan { nextId = 1, listId = "list-a", kept = Set.empty } [ item 1 "Same" Todo ] Dict.empty []

                        inB =
                            plan { nextId = 1, listId = "list-b", kept = Set.empty } [ item 1 "Same" Todo ] Dict.empty []
                    in
                    inA.writes |> Expect.notEqual inB.writes
            ]
        ]
