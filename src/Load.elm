module Load exposing (addFile, fromOrgText, fromStore, savedIsNewer, useSaved)

{-| Putting the outline back from the two sources the app reads: the saved
database on page start, and an org file the user opened.

@docs fromStore, useSaved, savedIsNewer, fromOrgText, addFile

-}

import Dict
import Json.Decode as Decode
import Model exposing (Model)
import Org
import Sync
import Selection
import Store


{-| A saved outline, read when the page starts or another file is chosen from the list.
An empty saved outline empties the outline.
-}
fromStore : Decode.Value -> Model -> Model
fromStore value model =
    case Decode.decodeValue Store.storedDecoder value of
        Ok stored ->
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
            , links = stored.links
            , preamble = stored.preamble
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


{-| Replace the outline with the items of an org file. The file's text before
its first headline is kept, so that saving writes it back.
-}
fromOrgText : String -> Model -> Model
fromOrgText text model =
    let
        parsed =
            Org.parse model.nextId text
    in
    Selection.moveCursor 0
        { model
            | items = parsed.items
            , nextId = parsed.nextId
            , preamble = parsed.preamble
            , links = Dict.union (Sync.linksOf parsed.items) (Sync.tombstonesOf parsed.preamble)
            , cursor = 0
            , filter = Model.All
            , status = "Opened " ++ String.fromInt (List.length parsed.items) ++ " item(s)"
        }



{-| Add a file name to the list of files, once, in name order.
-}
addFile : String -> List String -> List String
addFile name names =
    if List.member name names then
        names

    else
        List.sort (name :: names)
