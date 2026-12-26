module Outline exposing
    ( Item, Keyword(..), isDone, isNote, keywordName, keywordFromName, nextKeyword
    , subtreeEnd, insertAt, deleteSubtree, demote, promote, cycle, progress, visibleBy, giveIds
    , moveUp, moveDown, moveTo
    , rebase, setKeyword, subtree, toggleNote
    )

{-| An org-mode style outline, stored as a flat list.

Each item has a `level` (1 is top level). An item's subtree is the run of
items right after it whose level is deeper. Items are kept in that
depth-first order, so the list reads like an org file.

@docs Item, Keyword, isDone, isNote, keywordName, keywordFromName, nextKeyword
@docs subtreeEnd, insertAt, deleteSubtree, demote, promote, cycle, progress, visibleBy, giveIds
@docs moveUp, moveDown, moveTo

-}


{-| Where a task stands. The names are the org-mode TODO keywords, in the
sequence `#+TODO: TODO DOING | DONE`: DOING is open work, DONE is finished.
A `Note` has no keyword at all: it is a thought, not a task, so it is never
counted, filtered as open or done, or synced.
-}
type Keyword
    = Todo
    | Doing
    | Done
    | Note


{-| One task. `title` is its headline; `description` is the text under it
(empty when there is none).

The other fields keep what the app does not show, so that a file comes back
as it was read: `tags` are the headline's tags without the colons around them
(`work:home`, or empty), `keep` are the raw lines under the headline that are
not description (planning dates and property drawers, each ending in a newline),
and `word` is the keyword as written when it is not TODO, DOING or DONE
(empty otherwise). `orgId` is the thought's lasting id, written as `:ID:` in its
property drawer; it is empty until `giveIds` gives one.

-}
type alias Item =
    { id : Int
    , title : String
    , description : String
    , keyword : Keyword
    , level : Int
    , tags : String
    , keep : String
    , word : String
    , orgId : String
    }


{-| Give every item without an org id one, made from the time in milliseconds
and the item's own number. Ids already there are kept.
-}
giveIds : Int -> List Item -> List Item
giveIds millis items =
    List.map
        (\item ->
            if String.isEmpty item.orgId then
                { item | orgId = "ml-" ++ toBase36 millis ++ "-" ++ toBase36 item.id }

            else
                item
        )
        items


toBase36 : Int -> String
toBase36 number =
    if number < 36 then
        String.slice number (number + 1) "0123456789abcdefghijklmnopqrstuvwxyz"

    else
        -- Not `//`, which cuts to 32 bits: the time in milliseconds is larger than that.
        toBase36 (floor (toFloat number / 36)) ++ toBase36 (modBy 36 number)


{-| The org-mode spelling of a keyword, as written in a file.
-}
keywordName : Keyword -> String
keywordName keyword =
    case keyword of
        Todo ->
            "TODO"

        Doing ->
            "DOING"

        Done ->
            "DONE"

        Note ->
            ""


{-| The keyword for an org-mode spelling. Anything else, such as NEXT or
WAITING, is open work and reads as TODO.
-}
keywordFromName : String -> Keyword
keywordFromName name =
    case name of
        "DOING" ->
            Doing

        "DONE" ->
            Done

        _ ->
            Todo


{-| The keyword that Enter moves to: TODO, then DOING, then DONE, then TODO.
A note becomes a TODO.
-}
nextKeyword : Keyword -> Keyword
nextKeyword keyword =
    case keyword of
        Todo ->
            Doing

        Doing ->
            Done

        Done ->
            Todo

        Note ->
            Todo


isDone : Item -> Bool
isDone item =
    item.keyword == Done


isNote : Item -> Bool
isNote item =
    item.keyword == Note


{-| The index just after the subtree that starts at `index`.
-}
subtreeEnd : Int -> List Item -> Int
subtreeEnd index items =
    case List.drop index items of
        [] ->
            index

        first :: rest ->
            index + 1 + countDeeper first.level rest


countDeeper : Int -> List Item -> Int
countDeeper level items =
    case items of
        [] ->
            0

        x :: rest ->
            if x.level > level then
                1 + countDeeper level rest

            else
                0


{-| Insert an item so that it sits at `index`.
-}
insertAt : Int -> Item -> List Item -> List Item
insertAt index item items =
    List.take index items ++ [ item ] ++ List.drop index items


{-| Delete the item at `index` together with its subtree.
-}
deleteSubtree : Int -> List Item -> List Item
deleteSubtree index items =
    let
        end =
            subtreeEnd index items
    in
    items
        |> List.indexedMap Tuple.pair
        |> List.filter (\( i, _ ) -> i < index || i >= end)
        |> List.map Tuple.second


{-| Indent the subtree at `index` under the item above it.
Does nothing when the item above is shallower, so the structure stays valid.
-}
demote : Int -> List Item -> List Item
demote index items =
    if index <= 0 then
        items

    else
        case ( List.drop (index - 1) items, List.drop index items ) of
            ( above :: _, current :: _ ) ->
                if current.level <= above.level then
                    mapRange index (subtreeEnd index items) (\x -> { x | level = x.level + 1 }) items

                else
                    items

            _ ->
                items


{-| Outdent the subtree at `index`, never going above level 1.
-}
promote : Int -> List Item -> List Item
promote index items =
    case List.drop index items of
        current :: _ ->
            if current.level <= 1 then
                items

            else
                mapRange index (subtreeEnd index items) (\x -> { x | level = x.level - 1 }) items

        [] ->
            items


{-| Swap the subtree at `index` with the one before it at the same level.
Does nothing when there is none under the same parent.
-}
moveUp : Int -> List Item -> List Item
moveUp index items =
    case List.drop index items of
        current :: _ ->
            let
                before =
                    List.take index items
                        |> List.indexedMap Tuple.pair
                        |> List.filter (\( _, x ) -> x.level <= current.level)
                        |> List.reverse
                        |> List.head
            in
            case before of
                Just ( start, sibling ) ->
                    if sibling.level == current.level then
                        List.take start items
                            ++ subtree index items
                            ++ subtree start items
                            ++ List.drop (subtreeEnd index items) items

                    else
                        items

                Nothing ->
                    items

        [] ->
            items


{-| Swap the subtree at `index` with the one after it at the same level.
-}
moveDown : Int -> List Item -> List Item
moveDown index items =
    let
        next =
            subtreeEnd index items
    in
    case ( List.drop index items, List.drop next items ) of
        ( current :: _, sibling :: _ ) ->
            if sibling.level == current.level then
                moveUp next items

            else
                items

        _ ->
            items


{-| Put the branch of `id` right after the row of `above` (at the top for Nothing),
as near to `level` as the list around it allows. A folded row above keeps its own
branch: the moved one goes after it.
-}
moveTo : Int -> Maybe Int -> Bool -> Int -> List Item -> List Item
moveTo id above folded level items =
    let
        indexOf wanted list =
            list
                |> List.indexedMap Tuple.pair
                |> List.filter (\( _, x ) -> x.id == wanted)
                |> List.head
    in
    case indexOf id items of
        Nothing ->
            items

        Just ( from, _ ) ->
            let
                block =
                    subtree from items

                rest =
                    deleteSubtree from items

                place =
                    case above of
                        Nothing ->
                            Just ( 0, 1 )

                        Just other ->
                            indexOf other rest
                                |> Maybe.map
                                    (\( i, x ) ->
                                        if folded then
                                            ( subtreeEnd i rest, x.level )

                                        else
                                            ( i + 1, x.level + 1 )
                                    )
            in
            case place of
                Nothing ->
                    items

                Just ( at, deepest ) ->
                    let
                        shallowest =
                            List.drop at rest |> List.head |> Maybe.map .level |> Maybe.withDefault 1
                    in
                    List.take at rest
                        ++ rebase (max shallowest (min deepest level)) block
                        ++ List.drop at rest


{-| Turn the item at `index` into a note, or a note back into a TODO. Only that item changes.
-}
toggleNote : Int -> List Item -> List Item
toggleNote index items =
    case List.drop index items of
        current :: _ ->
            let
                keyword =
                    if isNote current then
                        Todo

                    else
                        Note
            in
            mapRange index (index + 1) (\x -> { x | keyword = keyword, word = "" }) items

        [] ->
            items


{-| Move the item at `index` to its next keyword, and set its whole subtree to match.
-}
cycle : Int -> List Item -> List Item
cycle index items =
    case List.drop index items of
        current :: _ ->
            setKeyword index (nextKeyword current.keyword) items

        [] ->
            items


{-| Give the item at `index` this keyword. A state goes to its whole subtree, but
notes below it keep theirs. A note is only the item itself.
-}
setKeyword : Int -> Keyword -> List Item -> List Item
setKeyword index keyword items =
    case List.drop index items of
        current :: _ ->
            mapRange index
                (if keyword == Note then
                    index + 1

                 else
                    subtreeEnd index items
                )
                (\x ->
                    if isNote x && x.id /= current.id then
                        x

                    else
                        { x | keyword = keyword, word = "" }
                )
                items

        [] ->
            items


{-| Done and total counts for the descendants of the item at `index`.
Nothing when the item has no children.
-}
progress : Int -> List Item -> Maybe ( Int, Int )
progress index items =
    let
        descendants =
            List.take (subtreeEnd index items - index - 1) (List.drop (index + 1) items)
    in
    if List.isEmpty descendants then
        Nothing

    else
        let
            tasks =
                List.filter (not << isNote) descendants
        in
        Just ( List.length (List.filter isDone tasks), List.length tasks )


{-| Keep the items that match, plus the ancestors of anything that matches.
-}
visibleBy : (Item -> Bool) -> List Item -> List Item
visibleBy matches items =
    items
        |> List.indexedMap Tuple.pair
        |> List.filter (\( i, _ ) -> List.any matches (subtree i items))
        |> List.map Tuple.second


{-| The item at `index` and everything under it.
-}
subtree : Int -> List Item -> List Item
subtree index items =
    List.take (subtreeEnd index items - index) (List.drop index items)


{-| Move a block (a subtree, root first) so its root sits at `level`.
The items under the root keep their depth relative to it.
-}
rebase : Int -> List Item -> List Item
rebase level block =
    case block of
        [] ->
            []

        root :: _ ->
            let
                shift =
                    level - root.level
            in
            List.map (\x -> { x | level = x.level + shift }) block


mapRange : Int -> Int -> (Item -> Item) -> List Item -> List Item
mapRange start end f items =
    List.indexedMap
        (\i x ->
            if i >= start && i < end then
                f x

            else
                x
        )
        items
