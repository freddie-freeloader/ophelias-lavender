module Keyboard exposing (press, decoder)

{-| Where a key goes: to an open screen, the quiet rooms, the field, the command line
or the outline. `Vim` says what a key means in the outline.

@docs press, decoder

-}

import Actions
import CommandLine
import Editor
import FileActions
import History
import Json.Decode as Decode
import Keys
import MailRoom
import MailScreen
import Model exposing (Mode(..), Model, Msg, Part(..))
import Outline
import Resting
import Rooms
import Selection exposing (moveCursor, visible)
import Vim


{-| A key was pressed. A screen that covers the page only takes Esc, which closes it.
-}
press : String -> Model -> ( Model, Cmd Msg )
press key model =
    let
        orClose closed =
            ( if key == "Escape" then
                closed

              else
                model
            , Cmd.none
            )
    in
    if model.choosingStarter || model.whereWasI then
        orClose { model | choosingStarter = False, whereWasI = False }

    else if model.readingNote /= Nothing then
        orClose { model | readingNote = Nothing }

    else if model.mail.reading /= Nothing then
        orClose { model | mail = closeMail model.mail }

    else if model.serverOpen then
        orClose { model | serverOpen = False }

    else if model.gardenOpen then
        orClose { model | gardenOpen = False }

    else if model.folderOpen then
        orClose { model | folderOpen = False }

    else
        handleKey key model


closeMail : MailRoom.State -> MailRoom.State
closeMail mail =
    { mail | query = Nothing, found = MailRoom.Quiet, reading = Nothing }


{-| On the rest screen only Esc does anything: it goes back to the page. Otherwise keys go by mode.
-}
handleKey : String -> Model -> ( Model, Cmd Msg )
handleKey key model =
    if model.resting && (model.picking || (model.flower /= Nothing && (model.noteQuery /= Nothing || model.mail.query /= Nothing))) then
        if key == "Escape" then
            ( { model | picking = False, pickedFile = "", noteQuery = Nothing, mail = closeMail model.mail }, Cmd.none )

        else
            ( model, Cmd.none )

    else if model.resting then
        if key == "Escape" then
            Resting.leave model

        else if key == "u" && not model.book && Rooms.canUndoDry model then
            ( History.undo model, Cmd.none )

        else if key == "u" && not model.book && Rooms.canTakeBack model then
            FileActions.undoOrTakeBack model

        else
            ( model, Cmd.none )

    else if model.confirmDelete then
        FileActions.answerDelete key model

    else
        handleTypedKey key model


handleTypedKey : String -> Model -> ( Model, Cmd Msg )
handleTypedKey key model =
    case model.mode of
        Normal ->
            normalKey key model

        Insert ->
            ( Editor.fieldKey key model, Cmd.none )

        Editing _ _ ->
            ( Editor.fieldKey key model, Cmd.none )

        Command line ->
            CommandLine.press key line model


{-| While a search is on, `n` and `N` move between its matches, and Esc clears it.
Otherwise the keys mean what they always mean.
-}
normalKey : String -> Model -> ( Model, Cmd Msg )
normalKey key model =
    if key == "Escape" && MailScreen.isBeside model && not (List.isEmpty model.mail.unfolded) then
        let
            mail =
                model.mail
        in
        ( { model | mail = { mail | unfolded = [] } }, Cmd.none )

    else if key == "Escape" && model.results /= Nothing then
        ( { model | results = Nothing }, Cmd.none )

    else if key == "Escape" && model.zoomed /= Nothing then
        ( Actions.zoomOut model, Cmd.none )

    else
        normalSearchKey key model


normalSearchKey : String -> Model -> ( Model, Cmd Msg )
normalSearchKey key model =
    case ( model.search, key ) of
        ( Just _, "n" ) ->
            ( Selection.stepToMatch 1 model, Cmd.none )

        ( Just _, "N" ) ->
            ( Selection.stepToMatch -1 model, Cmd.none )

        ( Just _, "Escape" ) ->
            ( { model | search = Nothing, status = "Search cleared" }, Cmd.none )

        _ ->
            normalAction key model


normalAction : String -> Model -> ( Model, Cmd Msg )
normalAction key model =
    let
        ( pending, action ) =
            Vim.normal model.pending key

        base =
            { model | pending = pending }
    in
    case action of
        Nothing ->
            ( base, Cmd.none )

        Just Vim.Undo ->
            FileActions.undoOrTakeBack base

        Just Vim.UnfoldMail ->
            MailScreen.toggleAll base

        Just act ->
            ( runAction act base, Cmd.none )


runAction : Vim.Action -> Model -> Model
runAction action model =
    case action of
        Vim.Move delta ->
            moveCursor delta model

        Vim.Top ->
            moveCursor -(List.length (visible model)) model

        Vim.Bottom ->
            moveCursor (List.length (visible model)) model

        Vim.CycleState ->
            Actions.cycleSelected model

        Vim.ToggleNote ->
            Actions.toggleNote model

        Vim.Undo ->
            History.undo model

        Vim.Redo ->
            History.redo model

        Vim.Delete ->
            Actions.deleteSelected model

        Vim.ToggleFold ->
            case Selection.selectedItem model of
                Just item ->
                    Actions.foldItem item model

                Nothing ->
                    { model | status = "Nothing to fold" }

        Vim.Zoom ->
            case Selection.selectedItem model of
                Just item ->
                    Actions.zoomInto item model

                Nothing ->
                    { model | status = "Nothing to zoom into" }

        -- It asks the server, so `normalAction` does it.
        Vim.UnfoldMail ->
            model

        Vim.Paste ->
            Actions.pasteDeleted False model

        Vim.PasteAbove ->
            Actions.pasteDeleted True model

        Vim.Edit ->
            Editor.startEdit TitlePart model

        Vim.EditDescription ->
            Editor.startEdit DescriptionPart model

        Vim.Add Vim.Below ->
            Editor.addBelow model

        Vim.Add Vim.Above ->
            Editor.addAbove model

        Vim.Subtask ->
            Editor.addSubtask model

        Vim.Indent ->
            Actions.shiftSelected Outline.demote "Indented" model

        Vim.Outdent ->
            Actions.shiftSelected Outline.promote "Outdented" model

        Vim.CycleFilter ->
            Actions.cycleFilter model

        Vim.Rest ->
            Resting.rest model

        Vim.OpenCommand ->
            { model | mode = Command "" }

        Vim.OpenSearch ->
            { model | mode = Command "/" }

        Vim.TabIndent ->
            Actions.tabIndent model

        Vim.Help ->
            { model | status = Keys.helpText }


{-| The key that was pressed. Ctrl is kept as a prefix, so Ctrl-r can redo.
-}
decoder : Decode.Decoder String
decoder =
    Decode.map2
        (\ctrl key ->
            if ctrl then
                "Ctrl-" ++ key

            else
                key
        )
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "key" Decode.string)
