module Connecting exposing (connectThought, connectNote, choosePick, keepPick, settleAll)

{-| Links made by hand, and the ones written as `[[a name]]`.

@docs connectThought, connectNote, choosePick, keepPick, settleAll

-}

import History
import Links
import Model exposing (Model)
import Outline exposing (Item)
import Trail


connect : Int -> { target | title : String } -> String -> Model -> Model
connect itemId target orgId model =
    let
        connected =
            { model
                | items = onItem itemId (Links.connect orgId target.title) model
                , noteQuery = Nothing
                , status = "Connected"
            }
    in
    History.recordChange model connected


{-| `[[a name]]` that several thoughts share: this one was meant.
-}
choosePick : Int -> String -> String -> Model -> Model
choosePick itemId name orgId model =
    let
        linked =
            keepPick itemId name { model | items = onItem itemId (Links.applyPick orgId name) model, status = "Linked " ++ name }
    in
    History.recordChange model linked


{-| Leave the shared name as it was written.
-}
keepPick : Int -> String -> Model -> Model
keepPick itemId name model =
    { model | picks = List.filter (\pick -> not (pick.itemId == itemId && pick.name == name)) model.picks }


onItem : Int -> (Item -> Item) -> Model -> List Item
onItem id change model =
    List.map
        (\item ->
            if item.id == id then
                change item

            else
                item
        )
        model.items


{-| Connect a thought to another on the same page.
-}
connectThought : Int -> Int -> Model -> Model
connectThought itemId otherId model =
    case Trail.itemById otherId model of
        Just other ->
            connect itemId other other.orgId model

        Nothing ->
            model


{-| Connect a thought to a note in the Emacs folder.
-}
connectNote : Int -> String -> Model -> Model
connectNote itemId noteId model =
    case List.filter (\note -> note.id == noteId) model.notes of
        note :: _ ->
            connect itemId note note.id model

        [] ->
            model


{-| Settle every thought: its `#tags` become tags, its `[[names]]` become links.
Names that are shared become picks, which are added once.
-}
settleAll : Model -> Model
settleAll model =
    let
        results =
            List.map (Links.settle model.items) model.items

        fresh =
            List.concatMap Tuple.second results
                |> List.filter (\found -> not (List.any (\pick -> pick.itemId == found.itemId && pick.name == found.name) model.picks))
    in
    { model
        | items = List.map Tuple.first results
        , picks = model.picks ++ fresh
    }
