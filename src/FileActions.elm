module FileActions exposing (appendTo, addPageTo, askDelete, answerDelete, renameFileTo, keepAs, finishMerge, readBackup, saveStored, undoOrTakeBack)

{-| What is done to whole files: append, keep, rename, delete and reading a backup.

@docs appendTo, addPageTo, askDelete, answerDelete, renameFileTo, keepAs, finishMerge, readBackup, saveStored, undoOrTakeBack

-}

import Backup
import Buffer
import Dict
import Files
import History
import Json.Decode as Decode
import Load
import Model exposing (Mode(..), Model, Msg)
import Ports
import Set
import Store


{-| `:append name`: ask for the file's saved outline. `finishMerge` adds the page to it once it arrives.
-}
appendTo : String -> Model -> ( Model, Cmd Msg )
appendTo raw model =
    let
        target =
            Files.normalizeName raw
    in
    if target == "" then
        ( { model | status = "Name the file to add to, like :append groceries" }, Cmd.none )

    else if model.fileName == "" || List.isEmpty model.items then
        ( { model | status = "Nothing to add yet: type a thought first" }, Cmd.none )

    else if target == model.fileName then
        ( { model | status = "This page is that file already" }, Cmd.none )

    else if not (List.member target model.files) then
        ( { model | status = "No file called " ++ target ++ "; pick it from the list" }, Cmd.none )

    else
        ( { model | pendingMerge = Just target, status = "Adding to " ++ target ++ "..." }, Ports.loadStored target )


{-| `:delete`: ask first. The next key answers: `y` deletes, any other key keeps the file.
-}
askDelete : Model -> ( Model, Cmd Msg )
askDelete model =
    if model.fileName == "" then
        ( { model | status = "Nothing to delete: this page is not saved yet" }, Cmd.none )

    else
        ( { model
            | confirmDelete = True
            , status =
                "Delete "
                    ++ model.fileName
                    ++ "? Its thoughts leave this browser; "
                    ++ (if List.isEmpty model.dried then
                            ""

                        else
                            "its dried thoughts stay in the book; "
                       )
                    ++ "its tasks on the server are kept. y deletes, any other key keeps it."
          }
        , Cmd.none
        )


answerDelete : String -> Model -> ( Model, Cmd Msg )
answerDelete key model =
    if key == "y" then
        deleteCurrent model

    else
        ( { model | confirmDelete = False, status = "Kept " ++ model.fileName }, Cmd.none )


{-| Remove the open file from this browser, then open the next file in the list. With no
file left, the page is empty and the next thought starts a new one. The page is emptied
first, so a later save cannot write the removed file back.
-}
deleteCurrent : Model -> ( Model, Cmd Msg )
deleteCurrent model =
    let
        gone =
            model.fileName

        others =
            List.filter (\file -> file /= gone && file /= "") model.files

        -- Dried thoughts stay in the book, under a name no file has, so that a new
        -- file with the old name cannot write over them.
        ( remaining, keepDried ) =
            if List.isEmpty model.dried then
                ( others, Cmd.none )

            else
                let
                    name =
                        keptName gone others

                    driedIds =
                        Set.fromList (List.map .id (Store.driedItems model.dried))
                in
                ( List.sort (name :: others)
                , Ports.saveItems (Store.encodeSave name "" Set.empty model.dried [] (Dict.filter (\id _ -> Set.member id driedIds) model.links))
                )

        emptied =
            History.clear
                { model
                    | fileName = ""
                    , items = []
                    , links = Dict.empty
                    , preamble = ""
                    , dried = []
                    , folded = Set.empty
                    , cursor = 0
                    , nextId = 1
                    , capturing = True
                    , mode = Normal
                    , confirmDelete = False
                    , appended = Nothing
                    , pendingOpen = Nothing
                    , files = remaining
                }
    in
    case others of
        [] ->
            ( { emptied | status = "Deleted " ++ gone ++ ". No files are left; type a thought to start one" }
            , Cmd.batch [ keepDried, Ports.deleteFile gone ]
            )

        next :: _ ->
            ( { emptied | status = "Deleted " ++ gone ++ "; opening " ++ next }
            , Cmd.batch [ keepDried, Ports.deleteFile gone, Ports.loadStored next ]
            )


{-| The name that holds a deleted file's dried thoughts: `home (deleted).org`,
with a number when that is taken.
-}
keptName : String -> List String -> String
keptName gone taken =
    let
        stem =
            if String.endsWith ".org" gone then
                String.dropRight 4 gone

            else
                gone

        try number =
            let
                name =
                    stem
                        ++ (if number == 1 then
                                " (deleted).org"

                            else
                                " (deleted " ++ String.fromInt number ++ ").org"
                           )
            in
            if List.member name taken then
                try (number + 1)

            else
                name
    in
    try 1


{-| `:rename name`: the saved file gets a new name, and keeps its thoughts, links and order.
The new name is saved by the usual change-of-name save; the old saved copy is removed.
-}
renameFileTo : String -> Model -> ( Model, Cmd Msg )
renameFileTo raw model =
    let
        name =
            Files.normalizeName raw
    in
    if name == "" then
        ( { model | status = "Name the file, like :rename ideas" }, Cmd.none )

    else if model.fileName == "" then
        ( { model | status = "Nothing to rename yet: type a thought first" }, Cmd.none )

    else if List.member name model.files then
        ( { model | status = name ++ " already exists; pick it from the list" }, Cmd.none )

    else
        renameFile name model


{-| Move the file to `name` (already checked): the list, the page name and the saved copy.
-}
renameFile : String -> Model -> ( Model, Cmd Msg )
renameFile name model =
    let
        oldName =
            model.fileName
    in
    ( { model
        | fileName = name
        , files = Load.addFile name (List.filter (\file -> file /= oldName) model.files)
        , status = "Renamed " ++ oldName ++ " to " ++ name
      }
    , Ports.deleteFile oldName
    )


{-| `:keep name`: the page becomes a saved file of its own, with all its thoughts. The dated
page leaves the file list, and its saved copy is removed. A name already in the list is
refused, with a hint to use `:append`. The change of name saves the new file.
-}
keepAs : String -> Model -> ( Model, Cmd Msg )
keepAs raw model =
    let
        name =
            Files.normalizeName raw

        oldName =
            model.fileName
    in
    if name == "" then
        ( { model | status = "Name the file to keep this page as, like :keep ideas" }, Cmd.none )

    else if oldName == "" || List.isEmpty model.items then
        ( { model | status = "Nothing to keep yet: type a thought first" }, Cmd.none )

    else if List.member name model.files then
        ( { model | status = name ++ " already exists; use :append " ++ name ++ " to add to it" }, Cmd.none )

    else
        let
            ( kept, cmd ) =
                renameFile name model
        in
        ( { kept | capturing = False, status = "Kept the page as " ++ name }, cmd )


{-| Add this page's thoughts to the end of a saved file, and open that file with them.
The page's own saved copy is removed, and the add is kept so that `u` can take it back
(see `undoOrTakeBack`). The file's saved outline arrives on `ItemsLoaded`.
-}
finishMerge : String -> Decode.Value -> Model -> ( Model, Cmd Msg )
finishMerge target value model =
    case Decode.decodeValue Store.storedDecoder value of
        Ok stored ->
            if stored.file /= target then
                ( model, Cmd.none )

            else
                let
                    count =
                        List.length model.items

                    oldName =
                        model.fileName

                    merged =
                        Load.mergeInto model.items stored

                    dried =
                        Load.mergeDried model.dried merged stored

                    ( preamble, links ) =
                        Load.appendedLinks merged dried stored model

                    opened =
                        History.clear
                            { model
                                | pendingMerge = Nothing
                                , resting = False
                                , picking = False
                                , pickedFile = ""
                                , fileName = target
                                , items = merged
                                , links = links
                                , preamble = preamble
                                , folded = Set.fromList stored.folded
                                , dried = dried
                                , zoomed = Nothing
                                , cursor = 0
                                , files = List.filter (\name -> name /= oldName) model.files
                                , capturing = False
                                , mode = Normal
                                , field = Buffer.empty
                                , appended = Just (Load.appendedFrom stored model)
                                , status =
                                    "Added "
                                        ++ String.fromInt count
                                        ++ (if count == 1 then
                                                " thought"

                                            else
                                                " thoughts"
                                           )
                                        ++ " to "
                                        ++ target
                                        ++ ". u takes them back out"
                            }
                in
                ( opened
                , Cmd.batch
                    [ Ports.saveItems (Store.encodeSave target preamble (Set.fromList stored.folded) dried merged links)
                    , Ports.deleteFile oldName
                    ]
                )

        Err _ ->
            ( { model | pendingMerge = Nothing, status = "Could not read " ++ target }, Cmd.none )


{-| Save what a backup holds and this browser does not, beside what is here.
-}
readBackup : Decode.Value -> Model -> ( Model, Cmd Msg )
readBackup value model =
    case ( model.backup, Decode.decodeValue (Decode.list Store.storedDecoder) value ) of
        ( Just text, Ok here ) ->
            case Backup.plan model.files here text of
                Ok found ->
                    ( { model
                        | backup = Nothing
                        , files = List.foldl (.file >> Load.addFile) model.files found
                        , status =
                            if List.isEmpty found then
                                "Everything in that backup is here already"

                            else
                                "Brought in " ++ String.fromInt (List.length found) ++ " from the backup"
                      }
                    , Cmd.batch (List.map saveStored found)
                    )

                Err why ->
                    ( { model | backup = Nothing, status = why }, Cmd.none )

        _ ->
            ( { model | backup = Nothing, status = "Could not read the backup" }, Cmd.none )


saveStored : Store.Stored -> Cmd Msg
saveStored stored =
    Ports.saveItems (Store.encodeSave stored.file stored.preamble (Set.fromList stored.folded) stored.dried stored.items stored.links)


{-| `u`: undo the latest edit. When there is none left, take back the latest append to a file.
-}
undoOrTakeBack : Model -> ( Model, Cmd Msg )
undoOrTakeBack model =
    case model.appended of
        Just record ->
            if List.isEmpty model.undo then
                ( Load.takeBack record model
                , Ports.saveItems (Store.encodeSave record.target record.targetPreamble (Set.fromList record.targetFolded) record.targetDried record.targetItems record.targetLinks)
                )

            else
                ( History.undo model, Cmd.none )

        Nothing ->
            ( History.undo model, Cmd.none )


{-| Add this page to the file whose name was chosen or typed, or keep it as a new one.
-}
addPageTo : String -> Model -> ( Model, Cmd Msg )
addPageTo raw model =
    let
        name =
            Files.normalizeName raw
    in
    if model.fileName == "" then
        ( { model | status = "Type a thought first, then add it to a file" }, Cmd.none )

    else if name == "" || name == model.fileName then
        ( { model | status = "Choose a file, or type a name for a new one" }, Cmd.none )

    else if List.member name model.files then
        ( { model | pendingMerge = Just name, status = "Adding to " ++ name ++ "..." }
        , Ports.loadStored name
        )

    else
        keepAs name { model | picking = False, pickedFile = "" }
