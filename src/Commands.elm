module Commands exposing (Command(..), helpText, parse, run)

{-| The `:` command line. `parse` says what was typed; `run` does the
commands that only change the model. Saving and the debug panel need the
page, so the app handles those itself.

@docs Command, parse, run, helpText

-}

import Dry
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
    | Append String
    | Keep String
    | Rename String
    | Delete
    | Search String
    | Find String
    | Archive
    | Book
    | Garden String
    | Suggest String
    | Tag String
    | Refile String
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

        "append" ->
            Append ""

        "keep" ->
            Keep ""

        "rename" ->
            Rename ""

        "delete" ->
            Delete

        "find" ->
            Find ""

        "archive" ->
            Archive

        "book" ->
            Book

        "q" ->
            Quit

        other ->
            if String.startsWith "/" other then
                Search (String.dropLeft 1 other |> String.trim)

            else if String.startsWith "new " other then
                New (String.dropLeft 4 other |> String.trim)

            else if String.startsWith "append " other then
                Append (String.dropLeft 7 other |> String.trim)

            else if String.startsWith "keep " other then
                Keep (String.dropLeft 5 other |> String.trim)

            else if String.startsWith "find " other then
                Find (String.dropLeft 5 other |> String.trim)

            else if String.startsWith "garden " other then
                Garden (String.dropLeft 7 other |> String.trim)

            else if String.startsWith "suggest " other then
                Suggest (String.dropLeft 8 other |> String.trim)

            else if String.startsWith "tag " other then
                Tag (String.dropLeft 4 other |> String.trim)

            else if String.startsWith "refile " other then
                Refile (String.dropLeft 7 other |> String.trim)

            else if String.startsWith "rename " other then
                Rename (String.dropLeft 7 other |> String.trim)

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

        Append _ ->
            -- Needs the saved outline of the file, so the app does it (see Main.appendTo).
            model

        Keep _ ->
            -- Changes the file the page is saved as, so the app does it (see Main.keepAs).
            model

        Rename _ ->
            -- Changes the saved file's name, so the app does it (see Main.renameFileTo).
            model

        Delete ->
            -- Asks first, and removes the file, so the app does it (see Main.askDelete).
            model

        Search _ ->
            -- Moves the cursor, so the app does it (see Main.searchFor).
            model

        Find _ ->
            -- Searches every file, so the app does it (see Main.findAcross).
            model

        Clear ->
            -- Dries the finished branches, so they are kept in the book (see Dry.finished).
            Dry.finished model

        Archive ->
            -- Downloads the archive, so the app does it (see Main.downloadArchive).
            model

        Book ->
            -- Opens the book, so the app does it.
            model

        Garden _ ->
            -- Changes how the garden shows, so the app does it.
            model

        Suggest _ ->
            -- Changes whether suggestions show, so the app does it.
            model

        Tag _ ->
            -- Gathers the thoughts with a tag, so the app does it (see Main.findTag).
            model

        Refile _ ->
            -- Moves the selected thought to another file, so the app does it (see Main.refileTo).
            model

        Help ->
            { model | status = helpText }

        Quit ->
            { model | status = "Nothing to quit here. Close the tab when you're done." }

        Unknown line ->
            { model | status = "Unknown command: :" ++ line }


helpText : String
helpText =
    "j/k move  o/O add  s subtask  > < indent  e title  E description  Enter state  u undo  Ctrl-r redo  x delete  p/P paste  f filter  :new name  new file  :append name  add this page to a file  :keep name  keep this page as a file  / text  search this file  :find text  search every file  z fold  Z zoom  :archive  download the dried thoughts  :book  the pressed flowers  :garden list  plain list instead of flowers  :suggest on  or off  :tag name  thoughts with a tag  :refile name  move this thought to a file  n N next and previous match  :rename name  rename this file  :delete  delete this file, after asking  : command"

