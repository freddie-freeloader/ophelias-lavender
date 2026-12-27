module Actions exposing
    ( cycleSelected, finishing, deleteSelected, pasteDeleted, shiftSelected
    , clearDone, cycleFilter, tabIndent, minLevel, maxLevel
    , foldItem, toggleNote, zoomInto, zoomOut
    )

{-| Changes to the selected task and its subtree: state, delete, paste, indent,
and the filter. Each takes the model and returns the model.

@docs cycleSelected, finishing, deleteSelected, pasteDeleted, shiftSelected
@docs clearDone, cycleFilter, tabIndent, minLevel, maxLevel

-}

import Again
import Due
import Model exposing (Filter(..), Model, Step(..))
import Outline exposing (Item)
import Selection exposing (filterName, fullIndexOf, moveCursor, nextFilter, selectById, selectedItem)
import Set


{-| Move the selected task to its next keyword (TODO, DOING, DONE), with its whole subtree.
-}
cycleSelected : Model -> Model
cycleSelected model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing here yet. Press o to add one." }

        Just item ->
            let
                next =
                    Outline.nextKeyword item.keyword
            in
            case finishing next item model of
                Just ( said, items ) ->
                    selectById item.id { model | items = items, status = said }

                Nothing ->
                    selectById item.id
                        { model
                            | items = Outline.cycle (fullIndexOf item model) model.items
                            , status = Outline.keywordName next ++ ": " ++ item.title
                        }


{-| What becomes of a thought that gets this state and comes back (`Again`): what to
say, and the items. Nothing when it simply keeps the state.
-}
finishing : Outline.Keyword -> Item -> Model -> Maybe ( String, List Item )
finishing keyword item model =
    if keyword == Outline.Done then
        Again.finish (Due.today model.zone model.nowMillis) (fullIndexOf item model) model.items

    else
        Nothing


{-| Turn the selected task into a note, or a note into a TODO. Its subtree stays as it is.
-}
toggleNote : Model -> Model
toggleNote model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing here yet. Press o to add one." }

        Just item ->
            let
                next =
                    if Outline.isNote item then
                        Outline.Todo

                    else
                        Outline.Note

                label =
                    if next == Outline.Note then
                        "note: "

                    else
                        "task: "
            in
            selectById item.id
                { model
                    | items = Outline.toggleNote (fullIndexOf item model) model.items
                    , status = label ++ item.title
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
            if Outline.isDone first && List.all Outline.isDone block then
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


{-| The shallowest and deepest level a task can be indented to.
-}
minLevel : Int
minLevel =
    1


maxLevel : Int
maxLevel =
    5


{-| Tab: indent the selected subtree, or outdent it, depending on the model's step.

Indenting goes one level deeper per press, until the deepest level; the press that
reaches it flips the step, so the next Tab goes back out. Outdenting works the same
way towards the shallowest level.

-}
tabIndent : Model -> Model
tabIndent model =
    case ( model.tabStep, selectedItem model ) of
        ( _, Nothing ) ->
            { model | status = "Nothing selected" }

        ( Increment, Just item ) ->
            if item.level >= maxLevel then
                { model | tabStep = Decrement, status = "Deepest level: Tab now moves back out" }

            else
                let
                    moved =
                        shiftSelected Outline.demote "Indented" model

                    level =
                        selectedLevel moved item.level
                in
                { moved | tabStep = nextStep Increment item.level level }

        ( Decrement, Just item ) ->
            if item.level <= minLevel then
                { model | tabStep = Increment, status = "Top level: Tab now indents again" }

            else
                let
                    moved =
                        shiftSelected Outline.promote "Outdented" model

                    level =
                        selectedLevel moved item.level
                in
                { moved | tabStep = nextStep Decrement item.level level }


selectedLevel : Model -> Int -> Int
selectedLevel model fallback =
    selectedItem model
        |> Maybe.map .level
        |> Maybe.withDefault fallback


{-| The step after a press that moved the task from `before` to `level`. A step flips when
it reaches its end, or when it could not move the task at all: a task can only nest one level
under the task above it, so the deepest level may be out of reach.
-}
nextStep : Step -> Int -> Int -> Step
nextStep step before level =
    case step of
        Increment ->
            if level >= maxLevel || level == before then
                Decrement

            else
                Increment

        Decrement ->
            if level <= minLevel || level == before then
                Increment

            else
                Decrement


{-| `z`, or the fold mark on a branch: close the branch, or open it again.
-}
foldItem : Outline.Item -> Model -> Model
foldItem item model =
    if not (Selection.hasChildren model item) then
        { model | status = "Nothing under " ++ item.title ++ " to fold" }

    else if Set.member item.id model.folded then
        { model | folded = Set.remove item.id model.folded, status = "Opened " ++ item.title }

    else
        { model | folded = Set.insert item.id model.folded, status = "Folded " ++ item.title ++ ". Its branch is closed" }


{-| `Z`: fill the page with the selected branch. Esc, or the "Whole file" button, goes back.
-}
zoomInto : Outline.Item -> Model -> Model
zoomInto item model =
    Selection.selectById item.id
        { model | zoomed = Just item.id, status = "Zoomed into " ++ item.title ++ ". Esc goes back to the whole file" }


{-| Back to the whole file, with the cursor on the branch that filled the page.
-}
zoomOut : Model -> Model
zoomOut model =
    case model.zoomed of
        Nothing ->
            model

        Just id ->
            Selection.selectById id { model | zoomed = Nothing, status = "Showing the whole file" }
