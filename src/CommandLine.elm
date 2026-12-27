module CommandLine exposing (press)

{-| The `:` line: what each command does. `Commands` reads the line, and `Keys` lists them.

@docs press

-}

import Archive
import BookRoom
import Commands
import FileActions
import Finding
import MailboxRoom
import MailboxScreen
import Model exposing (DebugPanel(..), Mode(..), Model, Msg)
import Org
import Ports
import Refile
import ServerScreen
import Store
import Sync
import Syncing


{-| A key while the command line is open.
-}
press : String -> String -> Model -> ( Model, Cmd Msg )
press key line model =
    case key of
        "Escape" ->
            ( { model | mode = Normal }, Cmd.none )

        "Enter" ->
            run line { model | mode = Normal }

        _ ->
            -- Typing and Backspace are the command field's own; only Esc and Enter come here.
            ( model, Cmd.none )


run : String -> Model -> ( Model, Cmd Msg )
run line model =
    case Commands.parse line of
        Commands.Save ->
            if model.fileName == "" then
                ( { model | status = "Nothing to save yet: type a thought first" }, Cmd.none )

            else
                ( { model | status = "Saved " ++ model.fileName }
                , Ports.download { name = model.fileName, content = Org.toOrg (Sync.filePreamble model.links (model.items ++ Store.driedItems model.dried) model.preamble) (Sync.fileItems model.links model.items) }
                )

        Commands.ShowDebug ->
            ( { model | debug = Loading, status = "Reading the store..." }, Ports.requestDebug () )

        Commands.Jmap ->
            Syncing.start model

        Commands.Server ->
            ( ServerScreen.open model, Cmd.none )

        Commands.Append name ->
            FileActions.appendTo name model

        Commands.Keep name ->
            FileActions.keepAs name model

        Commands.Rename name ->
            FileActions.renameFileTo name model

        Commands.Delete ->
            FileActions.askDelete model

        Commands.Search text ->
            ( Finding.searchFor text model, Cmd.none )

        Commands.Find text ->
            Finding.findAcross text model

        Commands.Archive ->
            ( { model | status = "Downloaded the archive of the dried thoughts" }
            , if model.fileName == "" then
                Cmd.none

              else
                Ports.download { name = model.fileName ++ "_archive", content = Archive.text model.zone model.fileName model.dried }
            )

        Commands.Book ->
            BookRoom.open model

        Commands.Garden setting ->
            if setting == "list" || setting == "flowers" then
                ( { model
                    | gardenFlowers = setting == "flowers"
                    , status =
                        "The garden shows "
                            ++ (if setting == "flowers" then
                                    "flowers"

                                else
                                    "a plain list"
                               )
                  }
                , Ports.saveSetting { name = "garden", value = setting }
                )

            else
                ( { model | status = "Say :garden flowers or :garden list" }, Cmd.none )

        Commands.Suggest setting ->
            if setting == "on" || setting == "off" then
                ( { model | suggestOn = setting == "on", status = "Suggestions are " ++ setting }
                , Ports.saveSetting { name = "suggest", value = setting }
                )

            else
                ( { model | status = "Say :suggest on or :suggest off" }, Cmd.none )

        Commands.Soon ->
            Finding.openSoon model

        Commands.Mail ->
            MailboxScreen.act MailboxRoom.Open model

        Commands.Tag tag ->
            Finding.findTag tag model

        Commands.Refile name ->
            Refile.refileTo name model

        command ->
            ( Commands.run command model, Cmd.none )
