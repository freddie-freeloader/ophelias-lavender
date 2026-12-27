module Aftermath exposing (record, tidy)

{-| What follows every message, whatever it was: undo history, tags and links, lasting
ids, the save, and the caret.

@docs record, tidy

-}

import BookRoom
import Connecting
import FieldCursor
import Files
import History
import Load
import MailScreen
import Model exposing (Mode(..), Model, Msg(..))
import MsgKind
import Outline
import Ports
import Rooms
import Store
import Sync
import Time


{-| What a message leaves behind is recorded for undo, settled, given its ids and saved.
-}
record : Msg -> Model -> ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
record msg model ( stepped, cmd ) =
    let
        recorded =
            listFile msg (track msg model stepped)

        -- Esc after writing a thought shows the garden of the page's thoughts.
        settled =
            if MsgKind.leavesTyping msg model then
                let
                    tidied =
                        Connecting.settleAll recorded
                in
                if model.mode == Insert && not model.tending && not (List.isEmpty tidied.items) then
                    { tidied | resting = True, picking = False }

                else
                    tidied

            else
                recorded

        next =
            if MsgKind.editsOutline msg then
                { settled | links = Sync.touch model.clock model.items recorded.items recorded.links }

            else
                settled
    in
    let
        unstamped =
            Files.nameUnnamedPage next.zone (Time.millisToPosix next.nowMillis) next

        -- Ids are given before the save, so the newest thought is stored with one.
        named =
            { unstamped | items = Outline.giveIds unstamped.nowMillis unstamped.items }
    in
    BookRoom.askForLinks model
        (if MsgKind.needsSave msg model named then
            ( named, Cmd.batch [ cmd, Ports.saveItems (Store.encodeSave named.fileName named.preamble named.folded named.dried named.items named.links) ] )

         else
            ( named, cmd )
        )


{-| The last touches after any message, saved or not.
-}
tidy : Msg -> Model -> ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
tidy msg model ( next, cmd ) =
    let
        -- Every thought gets its lasting org id as soon as it exists, whatever made it.
        settledIn =
            Rooms.keepCatching { next | items = Outline.giveIds next.nowMillis next.items }
                |> MailScreen.follow model
    in
    ( keepAppend model settledIn
    , Cmd.batch [ cmd, FieldCursor.fieldCursorFor msg model settledIn ]
    )


{-| Keep the undo history: a change to the outline is recorded, an undo or redo
is not (it is the history itself), and a loaded file starts a new history.
-}
track : Msg -> Model -> Model -> Model
track msg before after =
    case msg of
        ItemsLoaded _ ->
            -- A file loaded for a mail stays in the background, and this page keeps its history.
            if before.mailbox.pending /= after.mailbox.pending then
                after

            else
                History.clear after

        FileRead _ _ ->
            History.clear after

        KeyPressed key ->
            if before.mode == Normal && (key == "u" || key == "Ctrl-r") then
                after

            else
                History.recordChange before after

        ClickedNew ->
            History.recordChange before after

        Thumb Model.Undo ->
            after

        Thumb _ ->
            History.recordChange before after

        StopTyping ->
            History.recordChange before after

        ClickedDone ->
            History.recordChange before after

        SyncFetched _ ->
            History.clear after

        SyncWritten _ _ ->
            History.clear after

        _ ->
            after


{-| Keep the list of files up to date with the file being edited. The list
itself comes from the store when the page starts, so that message is left alone.
-}
listFile : Msg -> Model -> Model
listFile msg model =
    case msg of
        FilesLoaded _ ->
            model

        _ ->
            { model | files = Load.addFile model.fileName model.files }


{-| An append can be taken back only until the outline or its file changes some other way.
-}
keepAppend : Model -> Model -> Model
keepAppend before after =
    if (after.items /= before.items || after.fileName /= before.fileName) && after.appended == before.appended then
        { after | appended = Nothing }

    else
        after
