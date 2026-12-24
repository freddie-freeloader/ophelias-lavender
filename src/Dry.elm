module Dry exposing (alone, branch, finished, indexOf, stampFor, twin)

{-| Drying: a thought, and everything under it, leaves the outline and is kept
in the file's book. Its links stay, so its server task is not destroyed by a sync.
`u` brings it back, because drying is a change the history records.

@docs alone, branch, finished, indexOf, stampFor, twin

-}

import Model exposing (Model)
import Outline exposing (Item)
import Selection
import Store exposing (DriedBatch)


{-| A time for a new batch: now, or just after the last batch dried, so that
every batch has a time of its own (the book and the archive key on it).
-}
stampFor : Int -> List DriedBatch -> Int
stampFor now batches =
    let
        latest =
            List.foldl (\batch acc -> max batch.driedAt acc) 0 batches
    in
    max now (latest + 1)


indexOf : Int -> List Item -> Int
indexOf id items =
    List.indexedMap Tuple.pair items
        |> List.filter (\( _, item ) -> item.id == id)
        |> List.head
        |> Maybe.map Tuple.first
        |> Maybe.withDefault -1


{-| Dry the thought with this id, and everything under it.
-}
branch : Int -> Model -> Model
branch id model =
    let
        index =
            indexOf id model.items
    in
    if index < 0 then
        model

    else
        let
            block =
                Outline.subtree index model.items

            title =
                List.head block |> Maybe.map .title |> Maybe.withDefault ""

            batch =
                { driedAt = stampFor model.nowMillis model.dried
                , folded = False
                , items = block
                }

            flower =
                case model.flower of
                    Just open ->
                        if List.any (\item -> item.id == open) block then
                            Nothing

                        else
                            Just open

                    Nothing ->
                        Nothing
        in
        Selection.moveCursor 0
            { model
                | items = Outline.deleteSubtree index model.items
                , dried = model.dried ++ [ batch ]
                , flower = flower
                , status = "Dried " ++ title ++ ". The book keeps it"
            }


{-| The other version of a thought that was changed in two places. `Together`
gives the second one the first one's id with `-2` after it.
-}
twin : Item -> List Item -> Maybe Item
twin item items =
    let
        other =
            if String.endsWith "-2" item.orgId && List.any (\one -> one.orgId == String.dropRight 2 item.orgId) items then
                String.dropRight 2 item.orgId

            else
                item.orgId ++ "-2"
    in
    if item.orgId == "" then
        Nothing

    else
        List.filter (\one -> one.orgId == other) items |> List.head


{-| Dry one version of a thought and nothing else. What is under it stays for the
version that is kept, moved up a level if there is no version beside it to take it.
-}
alone : Int -> Model -> Model
alone id model =
    case List.filter (\one -> one.id == id) model.items of
        [ gone ] ->
            let
                index =
                    indexOf id model.items

                before =
                    List.take index model.items

                under =
                    List.drop 1 (Outline.subtree index model.items)

                adopted =
                    List.reverse before |> List.head |> Maybe.map (\one -> one.level >= gone.level) |> Maybe.withDefault False

                stays =
                    if adopted then
                        under

                    else
                        List.map (\one -> { one | level = one.level - 1 }) under

                batch =
                    { driedAt = stampFor model.nowMillis model.dried, folded = False, items = [ gone ] }

                other =
                    twin gone model.items
            in
            Selection.moveCursor 0
                { model
                    | items = before ++ stays ++ List.drop (index + 1 + List.length under) model.items
                    , dried = model.dried ++ [ batch ]
                    , flower =
                        if model.flower == Just id then
                            Maybe.map .id other

                        else
                            model.flower
                    , status = "The other version is pressed into the book"
                }

        _ ->
            model


{-| Split off the finished branches: a Done thought with everything under it.
Returns what stays, and the finished branches in order.
-}
splitFinished : List Item -> ( List Item, List (List Item) )
splitFinished items =
    case items of
        [] ->
            ( [], [] )

        item :: rest ->
            if Outline.isDone item then
                let
                    ( under, after ) =
                        splitBranch item.level rest

                    ( kept, blocks ) =
                        splitFinished after
                in
                ( kept, (item :: under) :: blocks )

            else
                let
                    ( kept, blocks ) =
                        splitFinished rest
                in
                ( item :: kept, blocks )


splitBranch : Int -> List Item -> ( List Item, List Item )
splitBranch level items =
    case items of
        [] ->
            ( [], [] )

        item :: rest ->
            if item.level > level then
                let
                    ( under, after ) =
                        splitBranch level rest
                in
                ( item :: under, after )

            else
                ( [], items )


{-| `:clear`: dry every finished branch, instead of removing it.
-}
finished : Model -> Model
finished model =
    let
        ( kept, blocks ) =
            splitFinished model.items

        base =
            stampFor model.nowMillis model.dried

        batches =
            List.indexedMap (\i block -> { driedAt = base + i, folded = False, items = block }) blocks

        thoughts =
            List.sum (List.map List.length blocks)
    in
    Selection.moveCursor 0
        { model
            | items = kept
            , dried = model.dried ++ batches
            , status = "Dried " ++ String.fromInt thoughts ++ " finished thought(s). The book keeps them"
        }
