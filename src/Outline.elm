module Outline exposing
    ( Item
    , insertAt
    , deleteSubtree
    , demote
    , promote
    , toggle
    , progress
    , subtree
    , rebase
    , subtreeEnd
    , visibleBy
    )

{-| An org-mode style outline, stored as a flat list.

Each item has a `level` (1 is top level). An item's subtree is the run of
items right after it whose level is deeper. Items are kept in that
depth-first order, so the list reads like an org file.

@docs Item, subtreeEnd, insertAt, deleteSubtree, demote, promote, toggle, progress, visibleBy

-}


{-| One task. `title` is its headline; `description` is an optional line under it
(empty when there is none).
-}
type alias Item =
    { id : Int
    , title : String
    , description : String
    , done : Bool
    , level : Int
    }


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


{-| Toggle the item at `index`, and set its whole subtree to match.
-}
toggle : Int -> List Item -> List Item
toggle index items =
    case List.drop index items of
        current :: _ ->
            let
                done =
                    not current.done
            in
            mapRange index (subtreeEnd index items) (\x -> { x | done = done }) items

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
        Just ( List.length (List.filter .done descendants), List.length descendants )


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
