module Sync exposing (Link, Plan, applyResult, keywordOfProgress, plan, progressOf, touch)

{-| Two-way sync of the outline with a JMAP task server.

Each local item may be linked to one server task. A link remembers the server
id, the time the server last stored the task (`remoteUpdated`), and the time
the item was last changed here (`modified`). Both are text timestamps, which
compare in time order.

When both sides change the same task, the newer change wins: the local item
when its `modified` is later than the server's `updated`, the server's task
otherwise. A side that did not change since the last sync is never written
over. Tasks removed here are destroyed on the server; tasks removed on the
server are removed here, unless they were changed here since, in which case
the local item is sent again as a new task.

@docs Link, Plan, touch, plan, applyResult, progressOf, keywordOfProgress

-}

import Dict exposing (Dict)
import Jmap.Client as Client exposing (SetResult, Write(..))
import Jmap.Task exposing (Task)
import Outline exposing (Item, Keyword(..))
import Set exposing (Set)


{-| How one local item relates to the server. `remoteId` is Nothing until the
item has been created on the server.
-}
type alias Link =
    { modified : String
    , remoteId : Maybe String
    , remoteUpdated : String
    }


{-| What a sync will do: the outline to show, the links to keep, the writes to
send, the next free id, and how many tasks came in or were removed.
-}
type alias Plan =
    { items : List Item
    , links : Dict Int Link
    , writes : List Write
    , nextId : Int
    , pulled : Int
    , dropped : Int
    }


unlinked : Link
unlinked =
    { modified = "", remoteId = Nothing, remoteUpdated = "" }


{-| Record that the items changed from `before` to `after` were changed now.
Items that are new, or differ from before, get `modified = now`.
-}
touch : String -> List Item -> List Item -> Dict Int Link -> Dict Int Link
touch now before after links =
    let
        previous =
            Dict.fromList (List.map (\item -> ( item.id, item )) before)

        changed =
            List.filter (\item -> Dict.get item.id previous /= Just item) after

        stamp item acc =
            let
                link =
                    Dict.get item.id acc |> Maybe.withDefault unlinked
            in
            Dict.insert item.id { link | modified = now } acc
    in
    List.foldl stamp links changed


{-| The sync plan for the outline against the server's tasks. `nextId` is the
first free id in the outline; tasks that come in from the server take the ids after it.
-}
plan : { nextId : Int } -> List Item -> Dict Int Link -> List Task -> Plan
plan config items links remote =
    let
        itemIds =
            Set.fromList (List.map .id items)

        remoteById =
            Dict.fromList (List.map (\task -> ( task.id, task )) remote)

        orphans =
            Dict.filter (\id _ -> not (Set.member id itemIds)) links

        destroyedIds =
            Dict.values orphans |> List.filterMap .remoteId

        excluded =
            Set.fromList destroyedIds

        start =
            { items = []
            , writes = []
            , links = Dict.filter (\id _ -> Set.member id itemIds) links
            , pulled = 0
            , dropped = 0
            }

        local =
            List.foldl (syncItem remoteById) start items

        linked =
            Dict.values local.links |> List.filterMap .remoteId |> Set.fromList

        fresh =
            List.filter (\task -> not (Set.member task.id linked || Set.member task.id excluded)) remote

        base =
            max config.nextId (1 + List.foldl (\item largest -> max item.id largest) 0 items)

        newItems =
            List.indexedMap
                (\offset task ->
                    { id = base + offset
                    , title = task.title
                    , description = task.description
                    , keyword = keywordOfProgress task.progress
                    , level = 1
                    }
                )
                fresh

        newLinks =
            List.map2
                (\item task -> ( item.id, { modified = task.updated, remoteId = Just task.id, remoteUpdated = task.updated } ))
                newItems
                fresh
                |> Dict.fromList
    in
    { items = List.reverse local.items ++ newItems
    , links = Dict.union newLinks local.links
    , writes = List.reverse local.writes ++ List.map Destroy destroyedIds
    , nextId = base + List.length newItems
    , pulled = local.pulled + List.length newItems
    , dropped = local.dropped
    }


syncItem :
    Dict String Task
    -> Item
    -> { items : List Item, writes : List Write, links : Dict Int Link, pulled : Int, dropped : Int }
    -> { items : List Item, writes : List Write, links : Dict Int Link, pulled : Int, dropped : Int }
syncItem remoteById item acc =
    let
        link =
            Dict.get item.id acc.links |> Maybe.withDefault unlinked

        fields =
            { title = item.title, description = item.description, progress = progressOf item.keyword }

        createItem =
            { acc
                | items = item :: acc.items
                , writes = Create (String.fromInt item.id) fields :: acc.writes
            }
    in
    case link.remoteId of
        Nothing ->
            createItem

        Just remoteId ->
            case Dict.get remoteId remoteById of
                Nothing ->
                    if localChanged link then
                        { createItem | links = Dict.insert item.id { link | remoteId = Nothing, remoteUpdated = "" } acc.links }

                    else
                        { acc | dropped = acc.dropped + 1, links = Dict.remove item.id acc.links }

                Just task ->
                    if localChanged link && (not (remoteChanged link task) || link.modified > task.updated) then
                        { acc | items = item :: acc.items, writes = Update remoteId fields :: acc.writes }

                    else if remoteChanged link task then
                        { acc
                            | items = pulledItem item task :: acc.items
                            , pulled = acc.pulled + 1
                            , links = Dict.insert item.id { modified = task.updated, remoteId = Just remoteId, remoteUpdated = task.updated } acc.links
                        }

                    else
                        { acc | items = item :: acc.items }


localChanged : Link -> Bool
localChanged link =
    link.modified > link.remoteUpdated


remoteChanged : Link -> Task -> Bool
remoteChanged link task =
    task.updated > link.remoteUpdated


pulledItem : Item -> Task -> Item
pulledItem item task =
    { item
        | title = task.title
        , description = task.description
        , keyword = keywordOfProgress task.progress
    }


{-| Record what the server stored: the ids and times of created tasks, and the
new times of updated ones.
-}
applyResult : SetResult -> Dict Int Link -> Dict Int Link
applyResult result links =
    let
        withCreated =
            Dict.foldl
                (\key stamped acc ->
                    case String.toInt key of
                        Just id ->
                            Dict.update id
                                (Maybe.map (\link -> { link | remoteId = Just stamped.id, remoteUpdated = stamped.updated }))
                                acc

                        Nothing ->
                            acc
                )
                links
                result.created

        withUpdated =
            Dict.foldl
                (\remoteId updated acc ->
                    Dict.map
                        (\_ link ->
                            if link.remoteId == Just remoteId then
                                { link | remoteUpdated = updated }

                            else
                                link
                        )
                        acc
                )
                withCreated
                result.updated
    in
    withUpdated


{-| The progress a keyword is written as on the server.
-}
progressOf : Keyword -> String
progressOf keyword =
    case keyword of
        Todo ->
            "needs-action"

        Doing ->
            "in-process"

        Done ->
            "completed"


{-| The keyword a server progress reads as. Anything not listed is a TODO.
-}
keywordOfProgress : String -> Keyword
keywordOfProgress progress =
    case progress of
        "in-process" ->
            Doing

        "completed" ->
            Done

        _ ->
            Todo
