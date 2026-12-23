module Editor exposing
    ( addAbove
    , addBelow
    , addSubtask
    , fieldKey
    , modeLabel
    , startEdit
    , startInsert
    , submitField
    )

{-| Adding and editing tasks through the vim field.

The field holds the text being typed. Insert mode types; field-normal mode
moves and edits with vim keys (see FieldVim). Enter saves a title or a new task;
in a description's insert mode Enter starts a new line, so Esc then Enter saves.
Everything here takes a model and gives back a model, so it can be tested directly.

@docs addBelow, addAbove, addSubtask, startInsert, startEdit
@docs fieldKey, submitField, modeLabel

-}

import Buffer
import FieldVim
import Model exposing (Filter(..), Mode(..), Model, Part(..))
import Outline exposing (Item)
import Selection exposing (fullIndexOf, moveCursor, selectById, selectedItem)


{-| Open a new task below the selected one, at its level.
-}
addBelow : Model -> Model
addBelow model =
    case selectedItem model of
        Nothing ->
            startInsert 0 1 model

        Just item ->
            startInsert (Outline.subtreeEnd (fullIndexOf item model) model.items) item.level model


{-| Open a new task above the selected one, at its level.
-}
addAbove : Model -> Model
addAbove model =
    case selectedItem model of
        Nothing ->
            startInsert 0 1 model

        Just item ->
            startInsert (fullIndexOf item model) item.level model


{-| Open a new task as the last subtask of the selected one.
-}
addSubtask : Model -> Model
addSubtask model =
    case selectedItem model of
        Nothing ->
            startInsert 0 1 model

        Just item ->
            startInsert (Outline.subtreeEnd (fullIndexOf item model) model.items) (item.level + 1) model


{-| Start typing a new task at `position`, at `level`.
-}
startInsert : Int -> Int -> Model -> Model
startInsert position level model =
    withStatus
        { model
            | mode = Insert
            , filter = All
            , field = Buffer.empty
            , fieldInsert = True
            , fieldPending = []
            , insertAt = position
            , insertLevel = level
        }


{-| Edit the title or the description of the selected task, with the field holding the current text.
-}
startEdit : Part -> Model -> Model
startEdit part model =
    case selectedItem model of
        Nothing ->
            { model | status = "Nothing to edit" }

        Just item ->
            withStatus
                { model
                    | mode = Editing item.id part
                    , field = Buffer.fromString (partText part item)
                    , fieldInsert = True
                    , fieldPending = []
                }


partText : Part -> Item -> String
partText part item =
    case part of
        TitlePart ->
            item.title

        DescriptionPart ->
            item.description


{-| Handle a key typed into the field, in whichever vim mode it is in.
-}
fieldKey : String -> Model -> Model
fieldKey key model =
    if model.fieldInsert then
        if key == "Enter" && isDescription model then
            applyField (FieldVim.Typed "\n") model

        else
            case FieldVim.insertCommand key of
                Just command ->
                    applyField command model

                Nothing ->
                    model

    else
        let
            ( pending, command ) =
                FieldVim.normalCommand model.fieldPending key

            base =
                { model | fieldPending = pending }
        in
        case command of
            Just action ->
                applyField action base

            Nothing ->
                base


applyField : FieldVim.Command -> Model -> Model
applyField command model =
    case command of
        FieldVim.Typed typed ->
            { model | field = Buffer.insert typed model.field }

        FieldVim.Backspace ->
            { model | field = Buffer.backspace model.field }

        FieldVim.Shift delta ->
            { model | field = Buffer.shift delta model.field }

        FieldVim.Vertical delta ->
            { model | field = Buffer.moveLines delta model.field }

        FieldVim.LeaveInsert ->
            withStatus { model | fieldInsert = False, field = Buffer.clampNormal model.field }

        FieldVim.Submit ->
            submitField model

        FieldVim.Cancel ->
            leaveInsert model

        FieldVim.Move motion ->
            { model | field = Buffer.move motion model.field }

        FieldVim.EnterInsert entry ->
            withStatus { model | field = Buffer.enterInsert entry model.field, fieldInsert = True }

        FieldVim.Operate operator target ->
            let
                ( edited, insertAfter ) =
                    Buffer.operate operator target model.field
            in
            withStatus { model | field = edited, fieldInsert = insertAfter }

        FieldVim.Undo ->
            { model | field = Buffer.clampNormal (Buffer.undo model.field) }

        FieldVim.OpenBelow ->
            if isDescription model then
                openLine True model

            else
                addBelow (submitField model)

        FieldVim.OpenAbove ->
            if isDescription model then
                openLine False model

            else
                addAbove (submitField model)


{-| Save what the field holds, and leave the field.

Adding needs a title; an empty title adds nothing. Editing a title needs one too.
An empty description is allowed, and clears it.
-}
submitField : Model -> Model
submitField model =
    let
        trimmed =
            String.trim (Buffer.toString model.field)

        left =
            leaveInsert model
    in
    case model.mode of
        Insert ->
            if String.isEmpty trimmed then
                left

            else
                let
                    newItem =
                        { id = model.nextId
                        , title = trimmed
                        , description = ""
                        , keyword = Outline.Todo
                        , level = model.insertLevel
                        , tags = ""
                        , keep = ""
                        , word = ""
                        , orgId = ""
                        }

                    items =
                        Outline.insertAt model.insertAt newItem model.items
                in
                selectById newItem.id
                    { left
                        | items = items
                        , nextId = model.nextId + 1
                        , status = "Added: " ++ trimmed
                    }

        Editing todoId TitlePart ->
            if String.isEmpty trimmed then
                { left | status = "Edit cancelled: title was empty" }

            else
                updateItem todoId (\item -> { item | title = trimmed }) "Saved" left

        Editing todoId DescriptionPart ->
            updateItem todoId (\item -> { item | description = trimmed }) "Description saved" left

        _ ->
            model


updateItem : Int -> (Item -> Item) -> String -> Model -> Model
updateItem todoId change status model =
    { model
        | items =
            List.map
                (\item ->
                    if item.id == todoId then
                        change item

                    else
                        item
                )
                model.items
        , status = status
    }


{-| The name of the mode, for the mode pill and the status line.
-}
modeLabel : Model -> String
modeLabel model =
    case model.mode of
        Insert ->
            if model.fieldInsert then
                "INSERT"

            else
                "FIELD"

        Editing _ TitlePart ->
            if model.fieldInsert then
                "EDIT"

            else
                "FIELD"

        Editing _ DescriptionPart ->
            if model.fieldInsert then
                "DESCRIBE"

            else
                "FIELD"

        _ ->
            "FIELD"


{-| In a description, `o` and `O` start a new line in the same field, not a new task.
-}
openLine : Bool -> Model -> Model
openLine below model =
    withStatus { model | field = Buffer.openLine below model.field, fieldInsert = True }


isDescription : Model -> Bool
isDescription model =
    case model.mode of
        Editing _ DescriptionPart ->
            True

        _ ->
            False


fieldStatus : Model -> String
fieldStatus model =
    let
        verb =
            case model.mode of
                Insert ->
                    "adds"

                _ ->
                    "saves"
    in
    if model.fieldInsert && isDescription model then
        "-- " ++ modeLabel model ++ " -- Enter new line, Esc then Enter saves"

    else if model.fieldInsert then
        "-- " ++ modeLabel model ++ " -- Enter " ++ verb ++ ", Esc to field normal"

    else
        "-- FIELD -- h l move, i a insert, dd cut, diw daw ciw, Enter " ++ verb ++ ", Esc cancels"


withStatus : Model -> Model
withStatus model =
    { model | status = fieldStatus model }


leaveInsert : Model -> Model
leaveInsert model =
    moveCursor 0
        { model
            | mode = Normal
            , field = Buffer.empty
            , fieldInsert = True
            , fieldPending = []
            , status = ""
        }
