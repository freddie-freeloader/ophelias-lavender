module Selection exposing
    ( visible, selectedItem, fullIndexOf, selectById, moveCursor
    , matchesFilter, nextFilter, filterName, indexWhere
    , hasChildren, matchesText, stepToMatch
    )

{-| Which items are on screen, and where the cursor is among them.

The cursor is an index into the visible items, not into the whole outline.
Every function here takes the model and gives back the model (or what it asks for).

@docs visible, selectedItem, fullIndexOf, selectById, moveCursor
@docs matchesFilter, nextFilter, filterName, indexWhere

-}

import Model exposing (Filter(..), Model)
import Outline exposing (Item)
import Set exposing (Set)


visible : Model -> List Item
visible model =
    model.items
        |> zoomedBy model.zoomed
        |> Outline.visibleBy (matchesFilter model.filter)
        |> hideFolded model.folded


{-| Only the branch of the zoomed item, when there is one.
-}
zoomedBy : Maybe Int -> List Item -> List Item
zoomedBy zoomed items =
    case zoomed of
        Nothing ->
            items

        Just id ->
            let
                index =
                    indexWhere (\x -> x.id == id) items
            in
            if index < 0 then
                items

            else
                Outline.subtree index items


{-| Whether an item has anything under it.
-}
hasChildren : Model -> Item -> Bool
hasChildren model item =
    List.length (Outline.subtree (fullIndexOf item model) model.items) > 1


{-| Leave out what sits under a folded branch. The branch's own line stays, with its title.
-}
hideFolded : Set Int -> List Item -> List Item
hideFolded folded items =
    hideBelow folded Nothing items


hideBelow : Set Int -> Maybe Int -> List Item -> List Item
hideBelow folded foldedLevel items =
    case items of
        [] ->
            []

        item :: rest ->
            case foldedLevel of
                Just level ->
                    if item.level > level then
                        hideBelow folded foldedLevel rest

                    else
                        showItem folded item rest

                Nothing ->
                    showItem folded item rest


showItem : Set Int -> Item -> List Item -> List Item
showItem folded item rest =
    item
        :: hideBelow folded
            (if Set.member item.id folded then
                Just item.level

             else
                Nothing
            )
            rest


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


{-| Whether a thought's title or description contains the text, ignoring case.
-}
matchesText : String -> Item -> Bool
matchesText text item =
    let
        needle =
            String.toLower text
    in
    String.contains needle (String.toLower item.title)
        || String.contains needle (String.toLower item.description)


{-| Move the cursor to the next (`1`) or previous (`-1`) visible match of the search,
wrapping at the ends. With no match, nothing moves.
-}
stepToMatch : Int -> Model -> Model
stepToMatch direction model =
    case model.search of
        Nothing ->
            model

        Just text ->
            let
                hits =
                    visible model
                        |> List.indexedMap Tuple.pair
                        |> List.filter (\( _, item ) -> matchesText text item)
                        |> List.map Tuple.first

                after =
                    List.filter (\i -> i > model.cursor) hits

                before =
                    List.filter (\i -> i < model.cursor) hits
            in
            case ( direction > 0, after, before ) of
                ( True, next :: _, _ ) ->
                    { model | cursor = next }

                ( True, [], first :: _ ) ->
                    { model | cursor = first }

                ( False, _, _ ) ->
                    case List.reverse before of
                        previous :: _ ->
                            { model | cursor = previous }

                        [] ->
                            case List.reverse hits of
                                last :: _ ->
                                    { model | cursor = last }

                                [] ->
                                    model

                _ ->
                    model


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
