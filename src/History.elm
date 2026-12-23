module History exposing (clear, record, recordChange, redo, undo)

{-| Undo and redo for the outline.

Each change keeps a snapshot of the items and cursor from before it. Undo
swaps the current state with the latest snapshot, and redo swaps back.
A new change clears the redo stack, as in any editor.

Snapshots are plain data, so this is not Elm's time-travelling debugger, which
replays messages and only works in debug builds.

@docs record, recordChange, undo, redo, clear

-}

import Model exposing (Model, Snapshot)
import Selection


{-| The most snapshots kept for undo.
-}
limit : Int
limit =
    100


{-| Record a change: `before` is the model before it, and `after` is the model after it.
-}
record : Model -> Model -> Model
record before after =
    { after
        | undo = List.take limit (snapshot before :: before.undo)
        , redo = []
    }


{-| Record a change the user made. A change of file starts a new history, so
undo cannot bring back the tasks of another file. A change that left the items
as they were is not recorded.
-}
recordChange : Model -> Model -> Model
recordChange before after =
    if before.fileName /= after.fileName then
        clear after

    else if after.items == before.items then
        after

    else
        record before after


{-| Go back to the state before the latest change.
-}
undo : Model -> Model
undo model =
    case model.undo of
        [] ->
            { model | status = "Nothing to undo" }

        latest :: older ->
            restore latest
                { model
                    | undo = older
                    , redo = snapshot model :: model.redo
                    , status = "Undone"
                }


{-| Put back the change that the latest undo took away.
-}
redo : Model -> Model
redo model =
    case model.redo of
        [] ->
            { model | status = "Nothing to redo" }

        next :: later ->
            restore next
                { model
                    | redo = later
                    , undo = snapshot model :: model.undo
                    , status = "Redone"
                }


{-| Forget the history, for example when a file is loaded.
-}
clear : Model -> Model
clear model =
    { model | undo = [], redo = [] }


snapshot : Model -> Snapshot
snapshot model =
    { items = model.items, cursor = model.cursor, dried = model.dried }


restore : Snapshot -> Model -> Model
restore saved model =
    Selection.moveCursor 0 { model | items = saved.items, cursor = saved.cursor, dried = saved.dried }
