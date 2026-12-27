module Syncing exposing (start, fetched, written, blocks)

{-| Talking to the JMAP server: `:jmap`, what comes back, and what waits meanwhile.

@docs start, fetched, written, blocks

-}

import Dict
import Http
import Jmap.Client
import Jmap.Task exposing (TaskGet)
import MailboxRoom
import Model exposing (Model, Msg(..))
import Selection
import ServerRoom
import Set
import Store
import Sync
import Task


{-| `:jmap`: ask the server for the file's tasks. They arrive on `SyncFetched`.
-}
start : Model -> ( Model, Cmd Msg )
start model =
    if model.fileName == "" then
        ( { model | status = "This page is not saved yet: type a thought first, then sync" }, Cmd.none )

    else
        ( { model | status = "Syncing tasks with the server...", syncing = Just model.fileName }
        , Task.attempt SyncFetched (syncRequest { base = model.jmapUrl, authorization = model.jmapAuth } model.fileName (Dict.values model.links |> List.filterMap .remoteId))
        )


{-| The server's tasks have arrived: plan the sync, and send this side's changes.
-}
fetched : Result Http.Error ( Jmap.Client.Session, TaskGet ) -> Model -> ( Model, Cmd Msg )
fetched result model =
    case result of
        Ok ( session, response ) ->
            if not (syncingHere model) then
                ( { model | syncing = Nothing, status = "Sync stopped: you switched files, so nothing was sent" }, Cmd.none )

            else
                let
                    planned =
                        Sync.plan { nextId = model.nextId, listId = session.listId, kept = Set.fromList (List.map .id (Store.driedItems model.dried)) } model.items (Sync.linksFor (Sync.accountName model.jmapUrl session.accountId) model.preamble model.links) response.tasks

                    plan =
                        { planned | account = Sync.accountName model.jmapUrl session.accountId }
                in
                if List.isEmpty plan.writes then
                    ( finishSync plan Nothing model, Cmd.none )

                else
                    ( { model | status = "Sending " ++ String.fromInt (List.length plan.writes) ++ " change(s) to the server..." }
                    , Task.attempt (SyncWritten plan) (Jmap.Client.setTasks session plan.writes)
                    )

        Err error ->
            ( answered (ServerRoom.NotThisTime (soft error)) { model | syncing = Nothing, status = "JMAP: " ++ Jmap.Client.describeError error }, Cmd.none )


{-| The server has answered the writes: record what it stored.
-}
written : Sync.Plan -> Result Http.Error Jmap.Client.SetResult -> Model -> Model
written plan result model =
    case result of
        Ok stored ->
            if syncingHere model then
                finishSync plan (Just stored) model

            else
                { model
                    | syncing = Nothing
                    , status = "Changes were sent, but you switched files before they were recorded. Run :jmap in that file again."
                }

        Err error ->
            answered (ServerRoom.NotThisTime (soft error)) { model | syncing = Nothing, status = "JMAP: " ++ Jmap.Client.describeError error ++ " (nothing changed here)" }


{-| While a sync runs, the file's outline must not change under it, so edits and
file loads wait. Switching files is allowed; the sync then notices and stops.
-}
blocks : Msg -> Model -> Bool
blocks msg model =
    case ( model.syncing, msg ) of
        ( Just _, KeyPressed _ ) ->
            True

        ( Just _, Thumb _ ) ->
            True

        ( Just _, MoveToFile _ ) ->
            True

        ( Just _, GiveDay _ _ ) ->
            True

        ( Just _, ComeBack _ _ ) ->
            True

        ( Just _, BringThought _ _ ) ->
            True

        ( Just _, ConnectMail _ _ ) ->
            True

        ( Just _, ConnectSearch _ _ ) ->
            True

        ( Just _, WriteUnder _ ) ->
            True

        ( Just _, MakeToDo _ ) ->
            True

        ( Just _, Mailbox (MailboxRoom.PutIn _) ) ->
            True

        ( Just _, Mailbox MailboxRoom.TakeBack ) ->
            True

        ( Just _, UndoBring ) ->
            True

        ( Just _, ClickedNew ) ->
            True

        ( Just _, FileChosen _ ) ->
            True

        ( Just _, FieldTyped _ _ ) ->
            True

        _ ->
            False


{-| Connect to the server, open the file's task list, then read its tasks and
the tasks the file already links to (which may be in another list). The session
goes with the tasks, so that the writes can be sent to the same account and list.
-}
syncRequest : { base : String, authorization : String } -> String -> List String -> Task.Task Http.Error ( Jmap.Client.Session, TaskGet )
syncRequest server file linkedIds =
    Jmap.Client.connect server
        |> Task.andThen (Jmap.Client.openTaskList (Jmap.Client.listNameOf file))
        |> Task.andThen
            (\session ->
                Jmap.Client.getTasks session linkedIds
                    |> Task.map (Tuple.pair session)
            )


{-| Whether the file being edited is the one the running sync started on.
-}
syncingHere : Model -> Bool
syncingHere model =
    model.syncing == Just model.fileName


{-| Apply a sync plan to the model, with the server's answer to its writes if
there were any. The status line says what changed.
-}
finishSync : Sync.Plan -> Maybe Jmap.Client.SetResult -> Model -> Model
finishSync plan answer model =
    let
        links =
            case answer of
                Just result ->
                    Sync.applyResult plan.creates result plan.links

                Nothing ->
                    plan.links

        items =
            case answer of
                Just result ->
                    Sync.confirmDue result links plan.items

                Nothing ->
                    plan.items

        sent =
            List.length plan.writes

        refused =
            Maybe.map .refused answer |> Maybe.withDefault 0

        note =
            if refused == 0 then
                ""

            else
                ", " ++ String.fromInt refused ++ " refused"
    in
    (Selection.moveCursor 0 >> answered ServerRoom.Connected)
        { model
            | items = items
            , links = links
            , preamble = Sync.recordAccount plan.account model.preamble
            , nextId = plan.nextId
            , syncing = Nothing
            , status =
                "Synced: " ++ String.fromInt sent ++ " sent, " ++ String.fromInt plan.pulled ++ " pulled, " ++ String.fromInt plan.dropped ++ " removed" ++ note
        }


{-| The server's screen shows what came of it, when it was asked from there.
-}
answered : ServerRoom.Answer -> Model -> Model
answered answer model =
    if model.serverAnswer == ServerRoom.Asking then
        { model | serverAnswer = answer }

    else
        model


{-| An error as a sentence for the server's screen.
-}
soft : Http.Error -> String
soft error =
    let
        said =
            Jmap.Client.describeError error
    in
    String.toUpper (String.left 1 said) ++ String.dropLeft 1 said ++ ". Nothing changed here."
