module Load exposing (fromJmap, fromOrg, fromStore, savedIsNewer, useSaved)

{-| Putting the outline back from the two sources the app reads: the saved
database on page start, and an org file the user opened. Tasks from a JMAP
server are added to the end of the outline.

@docs fromStore, useSaved, savedIsNewer, fromOrg, fromJmap

-}

import Json.Decode as Decode
import Jmap.Task exposing (TaskGet)
import Model exposing (Model)
import Outline exposing (Keyword(..))
import Org
import Selection
import Store


{-| The saved outline of the default file, when the page starts. An empty copy keeps the current outline.
-}
fromStore : Decode.Value -> Model -> Model
fromStore value model =
    case Decode.decodeValue Store.storedDecoder value of
        Ok stored ->
            if List.isEmpty stored.items then
                { model | fileName = stored.file }

            else
                useSaved stored model

        Err _ ->
            { model | status = "Could not read the saved outline" }


{-| Take the outline and file name from a saved copy.
-}
useSaved : Store.Stored -> Model -> Model
useSaved stored model =
    Selection.moveCursor 0
        { model
            | items = stored.items
            , nextId = Store.nextIdAfter stored.items
            , cursor = 0
            , fileName = stored.file
            , status = "Restored " ++ String.fromInt (List.length stored.items) ++ " item(s) from " ++ stored.file
        }


{-| Whether the saved copy of a file was saved after the file was last changed.
The times are milliseconds since the epoch. A file that was never saved is not newer.
-}
savedIsNewer : Store.Stored -> Int -> Bool
savedIsNewer stored modified =
    case stored.savedAt of
        Just saved ->
            saved > modified

        Nothing ->
            False


{-| Replace the outline with the headlines the glue read from an org file.
-}
fromOrg : Decode.Value -> Model -> Model
fromOrg value model =
    case Decode.decodeValue Org.headlinesDecoder value of
        Ok headlines ->
            let
                ( items, nextId ) =
                    Org.toItems model.nextId headlines
            in
            Selection.moveCursor 0
                { model
                    | items = items
                    , nextId = nextId
                    , cursor = 0
                    , filter = Model.All
                    , status = "Opened " ++ String.fromInt (List.length items) ++ " item(s)"
                }

        Err _ ->
            { model | status = "Could not read that org file" }


{-| Add the tasks from a JMAP `Task/get` response to the end of the outline,
each as a top-level task. The server's progress becomes the keyword. This
mapping is provisional until it is decided how JMAP progress should read.
-}
fromJmap : TaskGet -> Model -> Model
fromJmap response model =
    let
        added =
            List.indexedMap
                (\offset task ->
                    { id = model.nextId + offset
                    , title = task.title
                    , description = task.description
                    , keyword = keywordOfProgress task.progress
                    , level = 1
                    }
                )
                response.tasks

        missing =
            List.length response.notFound

        note =
            if missing == 0 then
                ""

            else
                " (" ++ String.fromInt missing ++ " not found)"
    in
    { model
        | items = model.items ++ added
        , nextId = model.nextId + List.length added
        , status = "Added " ++ String.fromInt (List.length added) ++ " task(s) from JMAP" ++ note
    }


keywordOfProgress : String -> Keyword
keywordOfProgress progress =
    case progress of
        "in-process" ->
            Doing

        "completed" ->
            Done

        _ ->
            Todo
