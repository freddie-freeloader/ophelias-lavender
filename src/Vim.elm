module Vim exposing (Action(..), Direction(..), normal)

{-| Normal-mode key handling, as pure data.

`normal` takes the pending prefix (for two-key sequences like `dd` and `gg`)
and the key just pressed, and says what to do next.

@docs Action, Direction, normal

-}


{-| Where a new todo goes, relative to the cursor.
-}
type Direction
    = Above
    | Below


{-| What a normal-mode key asks the app to do.
-}
type Action
    = Move Int
    | Top
    | Bottom
    | CycleState
    | ToggleNote
    | Undo
    | Redo
    | Delete
    | Edit
    | EditDescription
    | Subtask
    | Paste
    | PasteAbove
    | Indent
    | Outdent
    | Add Direction
    | CycleFilter
    | OpenCommand
    | OpenSearch
    | ToggleFold
    | Zoom
    | UnfoldMail
    | Rest
    | Help
    | TabIndent


{-| Given the pending prefix and a key, return the new pending prefix and an
optional action.
-}
normal : Maybe String -> String -> ( Maybe String, Maybe Action )
normal pending key =
    case ( pending, key ) of
        ( Just "d", "d" ) ->
            ( Nothing, Just Delete )

        ( Just "g", "g" ) ->
            ( Nothing, Just Top )

        ( Nothing, "Escape" ) ->
            ( Nothing, Just Rest )

        _ ->
            single key


single : String -> ( Maybe String, Maybe Action )
single key =
    case key of
        "j" ->
            ( Nothing, Just (Move 1) )

        "ArrowDown" ->
            ( Nothing, Just (Move 1) )

        "k" ->
            ( Nothing, Just (Move -1) )

        "ArrowUp" ->
            ( Nothing, Just (Move -1) )

        "G" ->
            ( Nothing, Just Bottom )

        "g" ->
            ( Just "g", Nothing )

        "d" ->
            ( Just "d", Nothing )

        "x" ->
            ( Nothing, Just Delete )

        "Enter" ->
            ( Nothing, Just CycleState )

        "z" ->
            ( Nothing, Just ToggleFold )

        "Z" ->
            ( Nothing, Just Zoom )

        "m" ->
            ( Nothing, Just UnfoldMail )

        "n" ->
            ( Nothing, Just ToggleNote )

        "u" ->
            ( Nothing, Just Undo )

        "Ctrl-r" ->
            ( Nothing, Just Redo )

        "e" ->
            ( Nothing, Just Edit )

        "E" ->
            ( Nothing, Just EditDescription )

        "s" ->
            ( Nothing, Just Subtask )

        "p" ->
            ( Nothing, Just Paste )

        "P" ->
            ( Nothing, Just PasteAbove )

        ">" ->
            ( Nothing, Just Indent )

        "<" ->
            ( Nothing, Just Outdent )

        "o" ->
            ( Nothing, Just (Add Below) )

        "O" ->
            ( Nothing, Just (Add Above) )

        "f" ->
            ( Nothing, Just CycleFilter )

        ":" ->
            ( Nothing, Just OpenCommand )

        "/" ->
            ( Nothing, Just OpenSearch )

        "?" ->
            ( Nothing, Just Help )

        "Tab" ->
            ( Nothing, Just TabIndent )

        _ ->
            ( Nothing, Nothing )
