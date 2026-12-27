module Opening exposing (selectFile, fileChosen, fileRead, itemsArrived)

{-| Opening a file: from the list, from a page or a link, or from an `.org` on disk.

@docs selectFile, fileChosen, fileRead, itemsArrived

-}

import File exposing (File)
import Json.Decode as Decode
import Load
import Model exposing (Model, Msg(..), Show(..))
import Ports
import Rooms
import Selection
import Set
import Store
import Task
import Time
import Trail


{-| Open a file from the list.
-}
selectFile : String -> Model -> ( Model, Cmd Msg )
selectFile name model =
    if name == model.fileName then
        ( model, Cmd.none )

    else
        ( { model | pendingOpen = Nothing, status = "Opening " ++ name ++ "..." }
        , Ports.loadStored name
        )


{-| An `.org` file was chosen on disk: ask for the saved copy first, which may be newer.
-}
fileChosen : File -> Model -> ( Model, Cmd Msg )
fileChosen file model =
    let
        name =
            File.name file

        opening =
            { file = file, name = name, modified = Time.posixToMillis (File.lastModified file) }
    in
    ( { model | pendingOpen = Just opening, status = "Checking the saved copy of " ++ name ++ "..." }
    , Ports.loadStored name
    )


{-| The chosen file's text has been read.
-}
fileRead : List Store.DriedBatch -> String -> Model -> Model
fileRead dried contents model =
    let
        -- The book is the opened file's own, never that of the page on screen.
        loaded =
            Load.fromOrgText contents
                { model
                    | dried = dried
                    , folded = Set.empty
                    , nextId = max model.nextId (Store.nextIdAfter (Store.driedItems dried))
                }
    in
    { loaded | fileName = openedName model, pendingOpen = Nothing }


{-| A saved file has loaded, to be shown.
-}
itemsArrived : Decode.Value -> Model -> ( Model, Cmd Msg )
itemsArrived value model =
    let
        ( loaded, cmd ) =
            loadedSaved value model
    in
    case model.pendingShow of
        Just show ->
            let
                shown =
                    Rooms.showLoaded show loaded
            in
            case shown.flower of
                Just id ->
                    Trail.openFlowerAt id shown

                Nothing ->
                    ( shown
                    , if show == ShowWriting then
                        Cmd.batch [ cmd, Ports.loadDraft shown.fileName ]

                      else
                        cmd
                    )

        Nothing ->
            ( selectPending loaded, Cmd.batch [ cmd, Ports.loadDraft loaded.fileName ] )


{-| The cursor goes to the thought an opened search result points at, once its file has loaded.
-}
selectPending : Model -> Model
selectPending model =
    case model.pendingSelect of
        Just id ->
            Selection.selectById id { model | pendingSelect = Nothing }

        Nothing ->
            model


{-| The saved outline that the database sent. If it is for the file being
opened, the newer of it and the file is used. Otherwise it is the outline of
the default file, sent when the page started.
-}
loadedSaved : Decode.Value -> Model -> ( Model, Cmd Msg )
loadedSaved value model =
    case ( model.pendingOpen, Decode.decodeValue Store.storedDecoder value ) of
        ( Just opening, Ok stored ) ->
            if stored.file /= opening.name then
                ( Load.fromStore value model, Cmd.none )

            else if Load.savedIsNewer stored opening.modified then
                let
                    restored =
                        Load.useSaved stored { model | pendingOpen = Nothing }
                in
                ( { restored | status = "Opened the saved copy of " ++ opening.name ++ ", newer than the file" }
                , Cmd.none
                )

            else
                ( model, Task.perform (FileRead stored.dried) (File.toString opening.file) )

        ( Just opening, Err _ ) ->
            ( { model | status = "Could not read the saved copy, opening the file" }
            , Task.perform (FileRead []) (File.toString opening.file)
            )

        ( Nothing, _ ) ->
            ( Load.fromStore value model, Cmd.none )


{-| The name of the file being opened, or the current name when none is.
-}
openedName : Model -> String
openedName model =
    case model.pendingOpen of
        Just opening ->
            opening.name

        Nothing ->
            model.fileName
