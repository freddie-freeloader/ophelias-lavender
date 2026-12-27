module MsgKind exposing (isKey, isWriting, leavesMenu, leavesThought, leavesTyping, editsOutline, needsSave)

{-| Questions about a message: does it close the menu, end the typing, change the
outline? A new message that does one of these is added to the list here.

@docs isKey, isWriting, leavesMenu, leavesThought, leavesTyping, editsOutline, needsSave

-}

import MailboxRoom
import Model exposing (Mode(..), Model, Msg(..))


{-| A key that was pressed anywhere on the page.
-}
isKey : Msg -> Bool
isKey msg =
    case msg of
        KeyPressed _ ->
            True

        _ ->
            False


{-| Whether a thought is being written or edited.
-}
isWriting : Model -> Bool
isWriting model =
    case model.mode of
        Insert ->
            True

        Editing _ _ ->
            True

        _ ->
            False


{-| What the menu offers: choosing any of it closes the menu.
-}
leavesMenu : Msg -> Bool
leavesMenu msg =
    case msg of
        SelectFile _ ->
            True

        NewPage ->
            True

        ClickedNewFile ->
            True

        FileChosen _ ->
            True

        OpenGarden ->
            True

        OpenServer ->
            True

        Mailbox MailboxRoom.Open ->
            True

        OpenSoon ->
            True

        OpenFolder ->
            True

        SaveBackup ->
            True

        BackupChosen _ ->
            True

        ClickedDone ->
            True

        _ ->
            False


{-| Choices beside the outline that leave the thought being written.
-}
leavesThought : Msg -> Bool
leavesThought msg =
    case msg of
        ShowMenu _ ->
            True

        SelectFile _ ->
            True

        NewPage ->
            True

        ClickedNewFile ->
            True

        FileChosen _ ->
            True

        OpenGarden ->
            True

        OpenFolder ->
            True

        OpenServer ->
            True

        Mailbox MailboxRoom.Open ->
            True

        WriteUnder _ ->
            True

        MakeToDo _ ->
            True

        SaveBackup ->
            True

        BackupChosen _ ->
            True

        _ ->
            False


{-| Esc at the end of writing or editing a thought settles its tags and links.
-}
leavesTyping : Msg -> Model -> Bool
leavesTyping msg before =
    let
        typingNow =
            case before.mode of
                Insert ->
                    True

                Editing _ _ ->
                    True

                _ ->
                    False
    in
    case msg of
        StopTyping ->
            typingNow

        ClickedDone ->
            typingNow

        -- The thumb bar ends a thought too, and so does Enter in Files.
        Thumb Model.Finish ->
            typingNow

        Thumb Model.Next ->
            typingNow

        Thumb (Model.Tap _) ->
            typingNow

        KeyPressed "Enter" ->
            typingNow && before.tending

        KeyPressed "Escape" ->
            case before.mode of
                Insert ->
                    True

                Editing _ _ ->
                    True

                _ ->
                    False

        _ ->
            False


{-| The messages that change the outline by hand. Only these stamp the items
with the time of the change; loading and syncing bring their own times.
-}
editsOutline : Msg -> Bool
editsOutline msg =
    case msg of
        KeyPressed _ ->
            True

        ClickedNew ->
            True

        Thumb _ ->
            True

        StopTyping ->
            True

        ClickedDone ->
            True

        ChoosePick _ _ _ ->
            True

        ConnectThought _ _ ->
            True

        ConnectNote _ _ ->
            True

        ConnectMail _ _ ->
            True

        ConnectSearch _ _ ->
            True

        MakeToDo _ ->
            True

        Mailbox (MailboxRoom.PutIn _) ->
            True

        Mailbox MailboxRoom.TakeBack ->
            True

        _ ->
            False


{-| A change to the outline, or to the file name, is saved. A saved copy that
was just read is not: it is already saved.
-}
needsSave : Msg -> Model -> Model -> Bool
needsSave msg before after =
    case msg of
        ItemsLoaded _ ->
            False

        _ ->
            -- A page with no name yet has nothing to save.
            after.fileName /= "" && (after.items /= before.items || after.links /= before.links || after.preamble /= before.preamble || after.fileName /= before.fileName || after.folded /= before.folded || after.dried /= before.dried)
