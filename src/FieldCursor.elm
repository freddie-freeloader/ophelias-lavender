module FieldCursor exposing (fieldCursorFor)

{-| Keeping the browser's field and caret in step with the model.

@docs fieldCursorFor

-}

import Buffer
import Model exposing (Mode(..), Model, Msg(..))
import Ports


{-| After typing, the browser's field already holds the text and caret, so nothing is sent
back: a late caret would jump the cursor during fast typing.
-}
fieldCursorFor : Msg -> Model -> Model -> Cmd Msg
fieldCursorFor msg before after =
    case msg of
        FieldTyped _ _ ->
            Cmd.none

        -- The browser's caret is already there.
        CaretMoved _ ->
            Cmd.none

        _ ->
            fieldCursorCmd before after


{-| Keep the browser's field in step: its caret follows the model, and it takes focus
when a field is opened for typing. Only sent when the field's state changed.
-}
isCommand : Model -> Bool
isCommand model =
    case model.mode of
        Command _ ->
            True

        _ ->
            False


fieldCursorCmd : Model -> Model -> Cmd Msg
fieldCursorCmd before after =
    let
        shown m =
            case m.mode of
                Insert ->
                    True

                Editing _ _ ->
                    True

                Command _ ->
                    True

                _ ->
                    False

        caretOf m =
            case m.mode of
                Command line ->
                    String.length line

                _ ->
                    Buffer.caret m.field

        -- A new session is a new field element: after Enter adds a thought, or when a mode opens one.
        opened =
            before.mode /= after.mode || not before.fieldInsert || before.nextId /= after.nextId

        changed =
            (before.mode /= after.mode)
                || (before.fieldInsert /= after.fieldInsert)
                || (caretOf before /= caretOf after)
                || (Buffer.toString before.field /= Buffer.toString after.field)
    in
    if shown after && changed then
        Ports.fieldCursor { caret = caretOf after, focus = opened && (after.fieldInsert || isCommand after) }

    else
        Cmd.none
