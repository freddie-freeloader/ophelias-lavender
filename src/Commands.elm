module Commands exposing (Command(..), parse, run)

{-| The `:` command line. `parse` says what was typed; `run` does the
commands that only change the model. Saving and the debug panel need the
page, so the app handles those itself.

@docs Command, parse, run

-}

import Again
import Dry
import Due
import Files
import History
import Keys
import Model exposing (Model)
import Selection
import Thumb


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
    | DueDay String
    | ComesAgain String
    | Book
    | Garden String
    | Server
    | Suggest String
    | Tag String
    | Soon
    | Mail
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

        "due" ->
            DueDay ""

        "again" ->
            ComesAgain ""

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

            else if String.startsWith "due " other then
                DueDay (String.dropLeft 4 other |> String.trim)

            else if String.startsWith "again " other then
                ComesAgain (String.dropLeft 6 other |> String.trim)

            else if String.startsWith "find " other then
                Find (String.dropLeft 5 other |> String.trim)

            else if other == "server" then
                Server

            else if String.startsWith "garden " other then
                Garden (String.dropLeft 7 other |> String.trim)

            else if String.startsWith "suggest " other then
                Suggest (String.dropLeft 8 other |> String.trim)

            else if other == "soon" then
                Soon

            else if other == "mail" then
                Mail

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

        Soon ->
            -- Gathers the days from every file, so the app does it (see Main.openSoon).
            model

        Mail ->
            -- Opens your mailbox, so the app does it.
            model

        Tag _ ->
            -- Gathers the thoughts with a tag, so the app does it (see Main.findTag).
            model

        DueDay typed ->
            due typed model

        ComesAgain typed ->
            again typed model

        Refile _ ->
            -- Moves the selected thought to another file, so the app does it (see Main.refileTo).
            model

        Server ->
            -- Opens the task server's screen, so the app does it.
            model

        Help ->
            { model | status = Keys.helpText }

        Quit ->
            { model | status = "Nothing to quit here. Close the tab when you're done." }

        Unknown line ->
            { model | status = "Unknown command: :" ++ line }


{-| `:again week`: let the selected thought come back, or `:again none`.
-}
again : String -> Model -> Model
again typed model =
    case ( Selection.selectedItem model, Again.parse typed ) of
        ( Nothing, _ ) ->
            { model | status = "No thought is chosen" }

        ( _, Nothing ) ->
            { model | status = "How often? Like :again week, :again every 2 weeks, :again sunday or :again none" }

        ( Just item, Just { cookie, weekday } ) ->
            let
                now =
                    Due.today model.zone model.nowMillis

                -- "sunday" keeps a day that is one, and else begins on the next.
                begins wanted =
                    let
                        before =
                            Due.addDays -1 (Due.of_ item.keep |> Maybe.withDefault now)
                    in
                    if Due.nextWeekday wanted before == Due.addDays 1 before then
                        identity

                    else
                        Due.set (Just (Due.nextWeekday wanted now))

                dated other =
                    if other.id == item.id then
                        { other | keep = (weekday |> Maybe.map begins |> Maybe.withDefault identity) other.keep }

                    else
                        other

                changed =
                    Thumb.giveAgain item.id cookie { model | items = List.map dated model.items }
            in
            History.recordChange model { changed | thumbDone = Nothing }


{-| `:due friday`: give the selected thought a day, or `:due none`.
-}
due : String -> Model -> Model
due typed model =
    let
        now =
            Due.today model.zone model.nowMillis
    in
    case ( Selection.selectedItem model, Due.parse now typed ) of
        ( Nothing, _ ) ->
            { model | status = "No thought is chosen" }

        ( _, Nothing ) ->
            { model | status = "Which day? Like :due friday, :due 2027-01-05 or :due none" }

        ( Just item, Just day ) ->
            let
                changed =
                    History.recordChange model
                        { model
                            | items =
                                List.map
                                    (\other ->
                                        if other.id == item.id then
                                            { other | keep = Due.set day other.keep }

                                        else
                                            other
                                    )
                                    model.items
                        }
            in
            { changed
                | status =
                    case day of
                        Just date ->
                            "For " ++ Due.dayMonth now date

                        Nothing ->
                            "No day"
            }
