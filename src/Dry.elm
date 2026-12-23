module Dry exposing (branch, finished, indexOf, stampFor)

{-| Drying: a thought, and everything under it, leaves the outline and is kept
in the file's book. Its links stay, so its server task is not destroyed by a sync.
`u` brings it back, because drying is a change the history records.

@docs branch, finished, indexOf, stampFor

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
                , status = "Dried " ++ title ++ ". The book keeps it; u brings it back"
            }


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
