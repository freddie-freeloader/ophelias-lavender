module MainTest exposing (suite)

import Dict
import Expect
import Fixtures exposing (modelWith, sample)
import Jmap.Client exposing (SetResult)
import Main
import Model exposing (Model, Msg(..))
import Outline
import Set
import Sync
import Test exposing (Test, describe, test)


noChanges : SetResult
noChanges =
    { created = Dict.empty, updated = Dict.empty, destroyed = [], refused = 0 }


{-| The sample outline, with a sync running on the given file.
-}
syncingOn : String -> Model
syncingOn file =
    let
        base =
            modelWith 0 sample
    in
    { base | syncing = Just file }


suite : Test
suite =
    describe "Main: sync and edits"
        [ test "an edit waits while a sync runs, so the outline cannot change under it" <|
            \_ ->
                let
                    model =
                        Tuple.first (Main.update (KeyPressed "x") (syncingOn "mental-log.org"))
                in
                ( List.map .title model.items, model.status )
                    |> Expect.equal ( List.map .title sample, "Syncing... edits wait until it is done" )
        , test "edits work again once the sync is done" <|
            \_ ->
                let
                    model =
                        Tuple.first (Main.update (KeyPressed "x") (modelWith 0 sample))
                in
                List.map .title model.items |> Expect.equal [ "B" ]
        , test "a sync that finishes after a switch to another file records nothing there" <|
            \_ ->
                let
                    base =
                        syncingOn "a.org"

                    start =
                        { base | fileName = "b.org" }

                    plan =
                        Sync.plan { nextId = 1, listId = "list-a", kept = Set.empty } [] Dict.empty []

                    model =
                        Tuple.first (Main.update (SyncWritten plan (Ok noChanges)) start)
                in
                ( model.items, model.syncing ) |> Expect.equal ( Outline.giveIds 0 sample, Nothing )
        , test "a sync that finishes in the same file is recorded and ends the wait" <|
            \_ ->
                let
                    plan =
                        Sync.plan { nextId = 10, listId = "list-a", kept = Set.empty } sample Dict.empty []

                    model =
                        Tuple.first (Main.update (SyncWritten plan (Ok noChanges)) (syncingOn "mental-log.org"))
                in
                ( model.items, model.syncing ) |> Expect.equal ( Outline.giveIds 0 sample, Nothing )
        ]
