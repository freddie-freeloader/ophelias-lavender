module Selection exposing
    ( filterName
    , fullIndexOf
    , indexWhere
    , matchesFilter
    , moveCursor
    , nextFilter
    , selectById
    , selectedItem
    , visible
    )

{-| Which items are on screen, and where the cursor is among them.

The cursor is an index into the visible items, not into the whole outline.
Every function here takes the model and gives back the model (or what it asks for).

@docs visible, selectedItem, fullIndexOf, selectById, moveCursor
@docs matchesFilter, nextFilter, filterName, indexWhere

-}

import Model exposing (Filter(..), Model)
import Outline exposing (Item)


visible : Model -> List Item
visible model =
    Outline.visibleBy (matchesFilter model.filter) model.items


matchesFilter : Filter -> Item -> Bool
matchesFilter filter item =
    case filter of
        All ->
            True

        Open ->
            not (Outline.isDone item) && not (Outline.isNote item)

        Done ->
            Outline.isDone item


selectedItem : Model -> Maybe Item
selectedItem model =
    visible model
        |> List.drop model.cursor
        |> List.head


{-| Index of an item in the full outline, which is what the Outline functions take.
-}
fullIndexOf : Item -> Model -> Int
fullIndexOf item model =
    indexWhere (\x -> x.id == item.id) model.items


{-| Move the cursor onto an item by id, if it is visible.
-}
selectById : Int -> Model -> Model
selectById id model =
    let
        position =
            indexWhere (\x -> x.id == id) (visible model)
    in
    if position < 0 then
        moveCursor 0 model

    else
        { model | cursor = position }


{-| Move the cursor by a delta, keeping it inside the visible list.
-}
moveCursor : Int -> Model -> Model
moveCursor delta model =
    let
        lastIndex =
            max 0 (List.length (visible model) - 1)
    in
    { model | cursor = max 0 (min lastIndex (model.cursor + delta)) }


{-| Position of the first item that matches, or -1.
-}
indexWhere : (Item -> Bool) -> List Item -> Int
indexWhere predicate items =
    indexHelp 0 predicate items


indexHelp : Int -> (Item -> Bool) -> List Item -> Int
indexHelp i predicate items =
    case items of
        [] ->
            -1

        first :: rest ->
            if predicate first then
                i

            else
                indexHelp (i + 1) predicate rest


nextFilter : Filter -> Filter
nextFilter filter =
    case filter of
        All ->
            Open

        Open ->
            Done

        Done ->
            All


filterName : Filter -> String
filterName filter =
    case filter of
        All ->
            "all"

        Open ->
            "open"

        Done ->
            "done"
