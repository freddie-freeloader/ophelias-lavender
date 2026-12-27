module Sync exposing
    ( Link, Plan, touch, plan, applyResult, progressOf, keywordOfProgress
    , fileItems, linksOf, filePreamble, tombstonesOf, movedAway, appendLinks
    , accountName, linksFor, recordAccount, carried, confirmDue
    , clientIdOf
    )

{-| Two-way sync of the outline with a JMAP task server.

Each local item may be linked to one server task. A link remembers the server
id, the time the server last stored the task (`remoteUpdated`), and the time
the item was last changed here (`modified`). Both are text timestamps, which
compare in time order.

When both sides change the same task, the newer change wins: the local item
when its `modified` is later than the server's `updated`, the server's task
otherwise. A side that did not change since the last sync is never written
over.

A thought's day is the task's `due`, and is compared on its own: the drawer's
`:JMAP_DUE:` is the day both sides last had, so whichever side differs from it is
the one that changed. A time the server has for the day is kept.

Tasks removed here are destroyed on the server; tasks removed on the
server are removed here, unless they were changed here since, in which case
the local item is sent again as a new task.

@docs Link, Plan, touch, plan, applyResult, progressOf, keywordOfProgress
@docs fileItems, linksOf, filePreamble, tombstonesOf, movedAway, appendLinks
@docs accountName, linksFor, recordAccount, carried, confirmDue

-}

import Dict exposing (Dict)
import Due
import Jmap.Client as Client exposing (SetResult, Write(..))
import Jmap.Task exposing (Task)
import Org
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
    , creates : Dict String Int

    -- The server account the links are with. Empty until the caller says.
    , account : String
    }


{-| The mark on a link whose thought was put in another file. Its server task is
neither destroyed nor pulled back here; the other file moves it to its own list.
-}
movedMark : String
movedMark =
    "moved"


isMoved : Link -> Bool
isMoved link =
    link.remoteUpdated == movedMark


{-| The links of a file after the thoughts with these links have left it for
another: each server task is remembered under a negative id.
-}
movedAway : List Link -> Dict Int Link -> Dict Int Link
movedAway gone links =
    let
        lowest =
            List.foldl min 0 (Dict.keys links)
    in
    List.filterMap .remoteId gone
        |> List.indexedMap
            (\offset remoteId ->
                ( lowest - offset - 1, { modified = "", remoteId = Just remoteId, remoteUpdated = movedMark } )
            )
        |> Dict.fromList
        |> Dict.union links


{-| The links of a file after a page is added to it. `ids` pairs each of the
page's thoughts, dried ones too, with its new id in the file. Each keeps its server
task, and tasks deleted on the page are still to be destroyed.
-}
appendLinks : List ( Int, Int ) -> Dict Int Link -> Dict Int Link -> Dict Int Link
appendLinks ids page file =
    let
        arriving =
            List.filterMap (\( old, new ) -> Dict.get old page |> Maybe.map (Tuple.pair new)) ids

        onPage =
            Set.fromList (List.map Tuple.first ids)

        removed =
            Dict.toList page
                |> List.filter (\( id, link ) -> not (Set.member id onPage || isMoved link))
                |> List.map Tuple.second

        coming =
            List.filterMap (Tuple.second >> .remoteId) arriving |> Set.fromList

        -- A thought coming back is no longer remembered as gone.
        kept =
            Dict.filter (\id link -> id >= 0 || not (Set.member (Maybe.withDefault "" link.remoteId) coming)) file

        lowest =
            List.foldl min 0 (Dict.keys file)
    in
    List.indexedMap (\offset link -> ( lowest - offset - 1, link )) removed
        |> (++) arriving
        |> Dict.fromList
        |> (\added -> Dict.union added kept)


{-| The stub's account: links saved before accounts were written down are its.
-}
stubAccount : String
stubAccount =
    "A13824"


accountKeyword : String
accountKeyword =
    "#+JMAP_ACCOUNT:"


accountOf : String -> String
accountOf preamble =
    Org.preambleKeywordValues accountKeyword preamble |> List.head |> Maybe.withDefault ""


{-| What a file records about where its tasks are. An account's id is only its
own on one server, so the address is part of the name.
-}
accountName : String -> String -> String
accountName address accountId =
    accountId ++ "@" ++ address


{-| The links that mean something to this account. Another server knows none of
the tasks, and to read that as "removed there" would remove the thoughts here, so
those links are forgotten and the thoughts are sent as new.
-}
linksFor : String -> String -> Dict Int Link -> Dict Int Link
linksFor account preamble links =
    let
        recorded =
            accountOf preamble
    in
    if recorded == account || (recorded == "" && String.startsWith (stubAccount ++ "@") account) then
        links

    else
        Dict.empty


{-| The preamble of a file whose links are with this account.
-}
recordAccount : String -> String -> String
recordAccount account preamble =
    Org.setPreambleKeyword accountKeyword [ account ] preamble


{-| What goes along when thoughts move from a file with preamble `from` to one
with `to` and `links`: the other file's preamble, and which of the moved links it
can use. A file with no links takes the account of the thoughts that arrive.
-}
carried : { from : String, to : String } -> Dict Int Link -> Dict Int Link -> ( String, Dict Int Link )
carried preambles moved links =
    if accountOf preambles.from == accountOf preambles.to then
        ( preambles.to, moved )

    else if accountOf preambles.to == "" && Dict.isEmpty links then
        ( recordAccount (accountOf preambles.from) preambles.to, moved )

    else
        ( preambles.to, Dict.empty )


{-| The client id of a create: the same for every retry of it, and different
for every other item, in any file. It is made from the file's list and the
item's id. A retry that finds its task already made updates that task.
-}
clientIdOf : String -> Int -> String
clientIdOf listId itemId =
    "create-" ++ Client.safeId (listId ++ " " ++ String.fromInt itemId)


{-| The properties that keep a link in an `.org` file, next to the item's `:ID:`:
the server's id of the task, when the server stored it, and when it was modified.
-}
linkProperties : Maybe Link -> List ( String, String )
linkProperties link =
    case link of
        Just found ->
            case found.remoteId of
                Just remoteId ->
                    [ ( "JMAP_ID", remoteId )
                    , ( "JMAP_UPDATED", found.remoteUpdated )
                    , ( "JMAP_MODIFIED", found.modified )
                    ]

                Nothing ->
                    noLinkProperties

        Nothing ->
            noLinkProperties


noLinkProperties : List ( String, String )
noLinkProperties =
    [ ( "JMAP_ID", "" ), ( "JMAP_UPDATED", "" ), ( "JMAP_MODIFIED", "" ) ]


{-| The items as they are written to a file: each linked item carries its link
in its property drawer, and an item with no link carries none.
-}
fileItems : Dict Int Link -> List Item -> List Item
fileItems links items =
    List.map
        (\item ->
            { item | keep = Org.setProperties (linkProperties (Dict.get item.id links)) item.keep }
        )
        items


{-| The preamble of a file, with a `#+JMAP_DELETED:` line for each task that was
removed here and not yet destroyed on the server: its id and the time it was removed.
The line is a comment to Emacs, so the file stays valid org.
-}
filePreamble : Dict Int Link -> List Item -> String -> String
filePreamble links items preamble =
    let
        itemIds =
            Set.fromList (List.map .id items)

        removed =
            Dict.toList links
                |> List.filter (\( id, link ) -> not (Set.member id itemIds || isMoved link))
                |> List.filterMap
                    (\( _, link ) ->
                        link.remoteId
                            |> Maybe.map (\remoteId -> String.trim (remoteId ++ " " ++ link.modified))
                    )

        moved =
            Dict.values links |> List.filter isMoved |> List.filterMap .remoteId
    in
    preamble
        |> Org.setPreambleKeyword "#+JMAP_DELETED:" removed
        |> Org.setPreambleKeyword "#+JMAP_MOVED:" moved


{-| The removed and moved tasks a file's preamble remembers, as links with
negative ids, so that they never clash with the items' ids.
-}
tombstonesOf : String -> Dict Int Link
tombstonesOf preamble =
    let
        removed =
            Org.preambleKeywordValues "#+JMAP_DELETED:" preamble
                |> List.filterMap
                    (\value ->
                        case String.words value of
                            remoteId :: rest ->
                                Just { modified = String.join " " rest, remoteId = Just remoteId, remoteUpdated = "" }

                            [] ->
                                Nothing
                    )

        moved =
            Org.preambleKeywordValues "#+JMAP_MOVED:" preamble
                |> List.map (\value -> { modified = "", remoteId = Just (String.trim value), remoteUpdated = movedMark })
    in
    (removed ++ moved)
        |> List.indexedMap (\offset link -> ( -(offset + 1), link ))
        |> Dict.fromList


{-| The links that a file's items carry in their property drawers. Items with no
server id have no link.
-}
linksOf : List Item -> Dict Int Link
linksOf items =
    items
        |> List.filterMap
            (\item ->
                Org.propertyOf "JMAP_ID" item.keep
                    |> Maybe.andThen
                        (\remoteId ->
                            if String.isEmpty remoteId then
                                Nothing

                            else
                                Just
                                    ( item.id
                                    , { modified = Maybe.withDefault "" (Org.propertyOf "JMAP_MODIFIED" item.keep)
                                      , remoteId = Just remoteId
                                      , remoteUpdated = Maybe.withDefault "" (Org.propertyOf "JMAP_UPDATED" item.keep)
                                      }
                                    )
                        )
            )
        |> Dict.fromList


unlinked : Link
unlinked =
    { modified = "", remoteId = Nothing, remoteUpdated = "" }


{-| Record that the items changed from `before` to `after` were changed now.
Items that are new, or differ from before, get `modified = now`.
-}
touch : String -> List Item -> List Item -> Dict Int Link -> Dict Int Link
touch now before after links =
    let
        -- `modified` is this device's time and `remoteUpdated` the server's. A change
        -- is marked as later than the last sync even when the server's clock is ahead.
        changedNow link =
            { link
                | modified =
                    if now > link.remoteUpdated || isMoved link then
                        now

                    else
                        link.remoteUpdated ++ "+"
            }

        previous =
            Dict.fromList (List.map (\item -> ( item.id, item )) before)

        afterIds =
            Set.fromList (List.map .id after)

        changed =
            List.filter (\item -> Dict.get item.id previous /= Just item) after

        stamp item acc =
            let
                link =
                    Dict.get item.id acc |> Maybe.withDefault unlinked
            in
            Dict.insert item.id (changedNow link) acc

        -- A linked item that was removed keeps its link, stamped with the time of
        -- removal, so that the sync can tell whether the server changed it since.
        markRemoved item acc =
            case Dict.get item.id acc of
                Just link ->
                    Dict.insert item.id (changedNow link) acc

                Nothing ->
                    acc

        removed =
            List.filter (\item -> not (Set.member item.id afterIds)) before
    in
    List.foldl markRemoved (List.foldl stamp links changed) removed


{-| The sync plan for the outline against the server's tasks. `nextId` is the
first free id in the outline; tasks that come in from the server take the ids after it.
-}
plan : { nextId : Int, listId : String, kept : Set Int } -> List Item -> Dict Int Link -> List Task -> Plan
plan config items links remote =
    let
        itemIds =
            Set.fromList (List.map .id items)

        -- Dried thoughts are not items, but their links stay: their server tasks are not
        -- destroyed and not pulled back in.
        present id =
            Set.member id itemIds || Set.member id config.kept

        remoteById =
            Dict.fromList (List.map (\task -> ( task.id, task )) remote)

        ( moved, own ) =
            Dict.partition (\_ link -> isMoved link) links

        orphans =
            Dict.filter (\id _ -> not (present id)) own

        ownIds =
            Dict.values own |> List.filterMap .remoteId |> Set.fromList

        movedIds =
            Dict.values moved |> List.filterMap .remoteId |> Set.fromList

        -- A moved task is remembered only while this file's list still holds it.
        stillHere =
            Dict.filter
                (\_ link ->
                    case Maybe.andThen (\remoteId -> Dict.get remoteId remoteById) link.remoteId of
                        Just task ->
                            task.listId == config.listId && not (Set.member task.id ownIds)

                        Nothing ->
                            False
                )
                moved

        -- A removed item's task is destroyed, unless the server changed it after the
        -- removal: then the newer server version wins and the task comes back as an item.
        destroyedIds =
            Dict.values orphans
                |> List.filterMap
                    (\link ->
                        case link.remoteId of
                            Just remoteId ->
                                if serverChangedAfter link (Dict.get remoteId remoteById) then
                                    Nothing

                                else
                                    Just remoteId

                            Nothing ->
                                Nothing
                    )

        excluded =
            Set.fromList destroyedIds

        start =
            { items = []
            , writes = []
            , links = Dict.filter (\id _ -> present id) own
            , pulled = 0
            , dropped = 0
            , creates = Dict.empty
            }

        -- A thought with no link whose own task is here: it was sent before and the
        -- answer was lost. It is linked again, and the newer of the two wins.
        ownTasks =
            List.filter (\task -> not (Set.member task.id ownIds || Set.member task.id movedIds) && task.uid /= "") remote
                |> List.map (\task -> ( task.uid, task.id ))
                |> Dict.fromList

        relinked =
            List.foldl
                (\item links_ ->
                    let
                        link =
                            Dict.get item.id links_ |> Maybe.withDefault unlinked
                    in
                    case ( link.remoteId, Dict.get item.orgId ownTasks ) of
                        ( Nothing, Just remoteId ) ->
                            if Outline.isNote item then
                                links_

                            else
                                Dict.insert item.id { link | remoteId = Just remoteId } links_

                        _ ->
                            links_
                )
                start.links
                items

        -- A thought with no task has no day in common with one, whatever its drawer says.
        unbased item =
            if Maybe.andThen .remoteId (Dict.get item.id links) == Nothing then
                basedOn Nothing item

            else
                item

        local =
            List.foldl (syncItem remoteById config.listId) { start | links = relinked } (List.map unbased items)

        linked =
            Dict.values local.links |> List.filterMap .remoteId |> Set.fromList

        fresh =
            List.filter (\task -> not (Set.member task.id linked || Set.member task.id excluded || Set.member task.id movedIds)) remote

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
                    , tags = ""
                    , keep = ""
                    , word = ""
                    , orgId = ""
                    }
                        |> givenDay (Maybe.withDefault Nothing (dayOf task))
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
    , links = Dict.union stillHere (Dict.union newLinks local.links)
    , writes = List.reverse local.writes ++ List.map Destroy destroyedIds
    , nextId = base + List.length newItems
    , pulled = local.pulled + List.length newItems
    , dropped = local.dropped
    , creates = local.creates
    , account = ""
    }


syncItem :
    Dict String Task
    -> String
    -> Item
    -> { items : List Item, writes : List Write, links : Dict Int Link, pulled : Int, dropped : Int, creates : Dict String Int }
    -> { items : List Item, writes : List Write, links : Dict Int Link, pulled : Int, dropped : Int, creates : Dict String Int }
syncItem remoteById listId item acc =
    if Outline.isNote item then
        -- A note stays local: it is not pushed or pulled. Its link, if any, is kept,
        -- so a note turned back into a TODO syncs as an update.
        { acc | items = item :: acc.items }

    else
        let
            link =
                Dict.get item.id acc.links |> Maybe.withDefault unlinked

            fields =
                { title = item.title
                , description = item.description
                , progress = progressOf item.keyword
                , due = Maybe.map (\day -> Just (dueOn Nothing day)) (Due.of_ item.keep)
                }

            clientId =
                clientIdOf listId item.id

            createItem =
                { acc
                    | items = item :: acc.items
                    , writes =
                        Create clientId
                            (if item.orgId == "" then
                                clientId

                             else
                                item.orgId
                            )
                            fields
                            :: acc.writes
                    , creates = Dict.insert clientId item.id acc.creates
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
                        let
                            -- The thought came from another file, whose list still holds its task.
                            elsewhere =
                                task.listId /= "" && task.listId /= listId

                            moving =
                                if elsewhere then
                                    Move remoteId Nothing :: acc.writes

                                else
                                    acc.writes

                            sends =
                                localChanged link && (not (remoteChanged link task) || link.modified > task.updated)

                            pulls =
                                not sends && remoteChanged link task

                            words =
                                if pulls then
                                    pulledItem item task

                                else
                                    item

                            day =
                                dayMove link item task

                            result =
                                case day of
                                    SendDay _ ->
                                        words

                                    PullDay theirs ->
                                        givenDay theirs words

                                    SameDay theirs ->
                                        basedOn theirs words

                            sentDay =
                                case day of
                                    SendDay mine ->
                                        Just (Maybe.map (dueOn task.due) mine)

                                    _ ->
                                        Nothing

                            -- When only the day is sent, the rest goes as the server has it.
                            written =
                                if sends then
                                    Just { fields | due = sentDay }

                                else if sentDay /= Nothing then
                                    Just
                                        { title = task.title
                                        , description = task.description
                                        , progress =
                                            if task.progress == "" then
                                                "needs-action"

                                            else
                                                task.progress
                                        , due = sentDay
                                        }

                                else
                                    Nothing

                            writes =
                                case written of
                                    Just changes ->
                                        (if elsewhere then
                                            Move remoteId (Just changes)

                                         else
                                            Update remoteId changes
                                        )
                                            :: acc.writes

                                    Nothing ->
                                        moving

                            pulledDay =
                                case day of
                                    PullDay _ ->
                                        True

                                    _ ->
                                        False
                        in
                        { acc
                            | items = result :: acc.items
                            , writes = writes
                            , pulled =
                                if pulls || pulledDay then
                                    acc.pulled + 1

                                else
                                    acc.pulled
                            , links =
                                if pulls then
                                    Dict.insert item.id { modified = task.updated, remoteId = Just remoteId, remoteUpdated = task.updated } acc.links

                                else
                                    acc.links
                        }


{-| What happens to a day: this side's is sent, the server's is taken, or both
have the same.
-}
type DayMove
    = SendDay (Maybe String)
    | PullDay (Maybe String)
    | SameDay (Maybe String)


dayMove : Link -> Item -> Task -> DayMove
dayMove link item task =
    let
        mine =
            Due.of_ item.keep

        base =
            Org.propertyOf "JMAP_DUE" item.keep
    in
    case dayOf task of
        -- A date the app cannot read is left as it is, on both sides.
        Nothing ->
            SameDay base

        Just theirs ->
            if mine == theirs then
                SameDay theirs

            else if theirs == base || (mine /= base && link.modified > task.updated) then
                SendDay mine

            else
                PullDay theirs


{-| The day of a task: Just Nothing when it has none, Nothing when it cannot be read.
-}
dayOf : Task -> Maybe (Maybe String)
dayOf task =
    case task.due of
        Nothing ->
            Just Nothing

        Just due ->
            Due.parse "" (String.left 10 due) |> Maybe.andThen (Maybe.map Just)


{-| A day as a `due`, at the time the server had, or at the start of the day.
-}
dueOn : Maybe String -> String -> String
dueOn before day =
    day
        ++ "T"
        ++ (case Maybe.map (String.dropLeft 11) before of
                Just time ->
                    if time == "" then
                        "00:00:00"

                    else
                        time

                Nothing ->
                    "00:00:00"
           )


basedOn : Maybe String -> Item -> Item
basedOn day item =
    { item | keep = Org.setProperties [ ( "JMAP_DUE", Maybe.withDefault "" day ) ] item.keep }


givenDay : Maybe String -> Item -> Item
givenDay day item =
    basedOn day { item | keep = Due.set day item.keep }


{-| After the server took the writes: the days of the tasks it stored are now the
same on both sides.
-}
confirmDue : SetResult -> Dict Int Link -> List Item -> List Item
confirmDue result links items =
    let
        stored =
            Set.fromList (Dict.keys result.updated ++ List.map .id (Dict.values result.created))

        confirm item =
            case Maybe.andThen .remoteId (Dict.get item.id links) of
                Just remoteId ->
                    if Set.member remoteId stored && not (Outline.isNote item) then
                        basedOn (Due.of_ item.keep) item

                    else
                        item

                Nothing ->
                    item
    in
    List.map confirm items


serverChangedAfter : Link -> Maybe Task -> Bool
serverChangedAfter link maybeTask =
    case maybeTask of
        Just task ->
            task.updated > link.modified

        Nothing ->
            False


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
applyResult : Dict String Int -> SetResult -> Dict Int Link -> Dict Int Link
applyResult creates result links =
    let
        withCreated =
            Dict.foldl
                (\key stamped acc ->
                    case Dict.get key creates of
                        Just id ->
                            -- A new item has no link yet; the server's reply makes one. What was
                            -- sent is what the server now has, so it is not a change here.
                            Dict.update id
                                (\found ->
                                    let
                                        link =
                                            Maybe.withDefault unlinked found
                                    in
                                    Just { link | modified = stamped.updated, remoteId = Just stamped.id, remoteUpdated = stamped.updated }
                                )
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
                                if updated == "" then
                                    -- The server had this already, and kept its time.
                                    { link | modified = link.remoteUpdated }

                                else
                                    { link | modified = updated, remoteUpdated = updated }

                            else
                                link
                        )
                        acc
                )
                withCreated
                result.updated
    in
    withUpdated


{-| The progress a keyword is written as on the server. A note is never sent,
so it has no progress; it reads as not started.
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

        Note ->
            "needs-action"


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
