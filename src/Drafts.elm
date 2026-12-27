module Drafts exposing (tick, typed, loaded)

{-| The thought being typed: kept a moment at a time, and put back after a reload.

@docs tick, typed, loaded

-}

import Buffer
import Complete
import Editor
import Json.Decode as Decode
import Model exposing (Mode(..), Model, Msg)
import Ports
import Rooms
import Time
import Timestamp


{-| The clock moves on, and the thought being typed is kept.
-}
tick : Time.Posix -> Model -> ( Model, Cmd Msg )
tick posix model =
    let
        ticked =
            { model | clock = Timestamp.fromPosix posix, nowMillis = Time.posixToMillis posix }
    in
    -- The thought being typed is kept on its page, a tick at a time, so a
    -- reload does not lose it. Typing is saved on the current page; leaving
    -- typing clears the draft on the page it was typed on.
    case Rooms.draftWrites model of
        [] ->
            ( ticked, Cmd.none )

        writes ->
            ( { ticked
                | draftFile =
                    if model.mode == Insert then
                        model.fileName

                    else
                        model.draftFile
                , draftText =
                    if model.mode == Insert then
                        Buffer.toString model.field

                    else
                        ""
              }
            , Cmd.batch (List.map Ports.saveDraft writes)
            )


{-| The field holds this text now, with the caret here.
-}
typed : String -> Int -> Model -> Model
typed text at model =
    case model.mode of
        Command _ ->
            { model | mode = Command text }

        _ ->
            let
                inField =
                    Editor.typedText text at model
            in
            -- A closed list stays closed for its `[[`, and the keys start at the top.
            { inField
                | nameAt = 0
                , namesClosed =
                    if Maybe.map .start (Complete.opening at text) == model.namesClosed then
                        model.namesClosed

                    else
                        Nothing
            }


{-| A draft from the store: it goes back in the field when the page is free for it.
-}
loaded : Decode.Value -> Model -> ( Model, Cmd Msg )
loaded value model =
    case Decode.decodeValue draftDecoder value of
        Ok draft ->
            let
                free =
                    model.mode == Normal || (model.mode == Insert && Buffer.toString model.field == "")
            in
            if draft.file == model.fileName && not (String.isEmpty draft.text) && free && not model.resting then
                let
                    typing =
                        Editor.addBelow model
                in
                ( { typing | field = Buffer.fromString draft.text, draftFile = draft.file, draftText = draft.text, status = "Restored the thought you were typing" }
                , Cmd.none
                )

            else
                ( model, Cmd.none )

        Err _ ->
            ( model, Cmd.none )


{-| A thought saved on a page: the page's file name, and the text.
-}
draftDecoder : Decode.Decoder { file : String, text : String }
draftDecoder =
    Decode.map2 (\file text -> { file = file, text = text })
        (Decode.field "file" Decode.string)
        (Decode.field "text" Decode.string)
