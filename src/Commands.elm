module Commands exposing (Command(..), helpText, parse, run)

{-| The `:` command line. `parse` says what was typed; `run` does the
commands that only change the model. Saving and the debug panel need the
page, so the app handles those itself.

@docs Command, parse, run, helpText

-}

import Actions
import Files
import Model exposing (Model)
import Selection


type Command
    = Save
    | ShowDebug
    | Clear
    | Help
    | Jmap
    | New String
    | Quit
    | Unknown String
    | Empty


parse : String -> Command
parse line =
    case String.trim line of
        "" ->
            Empty

        "w" ->
            Save

        "debug" ->
            ShowDebug

        "clear" ->
            Clear

        "help" ->
            Help

        "jmap" ->
            Jmap

        "new" ->
            New ""

        "q" ->
            Quit

        other ->
            if String.startsWith "new " other then
                New (String.dropLeft 4 other |> String.trim)

            else
                Unknown other


{-| Run a command that only changes the model. `Save` and `ShowDebug` are returned unchanged.
-}
run : Command -> Model -> Model
run command model =
    case command of
        Empty ->
            model

        Save ->
            model

        ShowDebug ->
            model

        Jmap ->
            model

        New name ->
            Files.create name model

        Clear ->
            let
                cleaned =
                    Actions.clearDone model.items

                cleared =
                    List.length model.items - List.length cleaned
            in
            Selection.moveCursor 0
                { model
                    | items = cleaned
                    , status = "Cleared " ++ String.fromInt cleared ++ " finished item(s)"
                }

        Help ->
            { model | status = helpText }

        Quit ->
            { model | status = "Nothing to quit here. Close the tab when you're done." }

        Unknown line ->
            { model | status = "Unknown command: :" ++ line }


helpText : String
helpText =
    "j/k move  o/O add  s subtask  > < indent  e title  E description  Enter state  u undo  Ctrl-r redo  x delete  p/P paste  f filter  :new name  new file  : command"

