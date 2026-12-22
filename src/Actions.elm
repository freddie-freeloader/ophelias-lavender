module Actions exposing
    ( clearDone
    , cycleFilter
    , deleteSelected
    , pasteDeleted
    , shiftSelected
    , toggleSelected
    )

{-| Changes to the selected task and its subtree: done, delete, paste, indent,
and the filter. Each takes the model and returns the model.

@docs toggleSelected, deleteSelected, pasteDeleted, shiftSelected
@docs clearDone, cycleFilter

-}

import Model exposing (Filter(..), Model)
import Outline exposing (Item)
import Selection exposing (filterName, fullIndexOf, moveCursor, nextFilter, selectById, selectedItem)


{-| Mark the selected task done or open, with its whole subtree.
-}
toggleSelected : Model -> Model
toggleSelected model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing here yet. Press o to add one." }

        Just item ->
            selectById item.id
                { model
                    | items = Outline.toggle (fullIndexOf item model) model.items
                    , status = (if item.done then "Reopened: " else "Done: ") ++ item.title
                }


{-| Delete the selected task and its subtree. The deleted block goes on a stack for `p` and `P`.
-}
deleteSelected : Model -> Model
deleteSelected model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing to delete" }

        Just item ->
            let
                index =
                    fullIndexOf item model

                block =
                    Outline.subtree index model.items

                extra =
                    if List.length block > 1 then
                        " (and " ++ String.fromInt (List.length block - 1) ++ " inside)"

                    else
                        ""
            in
            moveCursor 0
                { model
                    | items = Outline.deleteSubtree index model.items
                    , deleted = block :: model.deleted
                    , status = "Deleted: " ++ item.title ++ extra ++ " (p/P pastes it back)"
                }


{-| Paste the most recently deleted subtree at the level of the selected task:
below its subtree (`p`), or directly above it (`P`, when `above` is True).
Pops the stack, so each paste brings back the next one.
-}
pasteDeleted : Bool -> Model -> Model
pasteDeleted above model =
    case model.deleted of
        [] ->
            { model | status = "Nothing to paste" }

        block :: rest ->
            let
                ( position, level ) =
                    case selectedItem model of
                        Nothing ->
                            ( 0, 1 )

                        Just item ->
                            if above then
                                ( fullIndexOf item model, item.level )

                            else
                                ( Outline.subtreeEnd (fullIndexOf item model) model.items, item.level )

                moved =
                    Outline.rebase level block

                items =
                    List.take position model.items ++ moved ++ List.drop position model.items

                pasted =
                    { model | items = items, deleted = rest, filter = All }
            in
            case moved of
                root :: _ ->
                    selectById root.id { pasted | status = "Pasted: " ++ root.title }

                [] ->
                    pasted


{-| Indent or outdent the selected subtree with `change`. `label` names the action in the status line.
-}
shiftSelected : (Int -> List Item -> List Item) -> String -> Model -> Model
shiftSelected change label model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing selected" }

        Just item ->
            let
                items =
                    change (fullIndexOf item model) model.items
            in
            if items == model.items then
                { model | status = "No further " ++ String.toLower label ++ " possible here" }

            else
                selectById item.id { model | items = items, status = label ++ ": " ++ item.title }


{-| Remove finished subtrees: an item goes when it and everything under it is done.
-}
clearDone : List Item -> List Item
clearDone items =
    clearFrom 0 items


clearFrom : Int -> List Item -> List Item
clearFrom index items =
    case List.drop index items of
        [] ->
            items

        first :: _ ->
            let
                block =
                    Outline.subtree index items
            in
            if first.done && List.all .done block then
                clearFrom index (Outline.deleteSubtree index items)

            else
                clearFrom (index + 1) items


{-| Move to the next filter: all, open, done, all.
-}
cycleFilter : Model -> Model
cycleFilter model =
    let
        next =
            nextFilter model.filter
    in
    moveCursor 0 { model | filter = next, cursor = 0, status = "filter: " ++ filterName next }
