port module Ports exposing
    ( saveBackup, gatherFiles, filesGathered, incomingWanted, incomingDone, gardenDo, gardenState, gardenGathered, joinGarden, syncGathered, syncPlanned, syncApply, syncApplied, folderDo, folderState, composeWanted, composed, bookLoaded, requestBook, pagesLoaded, requestPages, download, saveItems, loadStored, itemsLoaded, filesLoaded, requestDebug, debugLoaded
    , saveDraft, loadDraft, draftLoaded, fieldCursor, linkedTo, linkedFound
    , backlinksFound, backlinksOf, deleteFile, findSoon, findTag, findThread, forgetServer, notesRead, saveServer, saveSetting, searchAll, searchResults, serverStored, soonFound, threadFound
    )

{-| Everything the app sends to or receives from the page's JavaScript.

The glue in index.html answers each request: the saved outline (DuckDB in OPFS),
and the store's state for the debug panel. Org files are read in Elm (see Org).

@docs saveBackup, gatherFiles, filesGathered, incomingWanted, incomingDone, gardenDo, gardenState, gardenGathered, joinGarden, syncGathered, syncPlanned, syncApply, syncApplied, folderDo, folderState, composeWanted, composed, bookLoaded, requestBook, pagesLoaded, requestPages, download, saveItems, loadStored, itemsLoaded, filesLoaded, requestDebug, debugLoaded
@docs saveDraft, loadDraft, draftLoaded, fieldCursor, linkedTo, linkedFound

-}

import Json.Decode as Decode
import Json.Encode as Encode


{-| Download everything saved in this browser as one file.
-}
port saveBackup : () -> Cmd msg


{-| Ask for every saved outline. It answers on `filesGathered`.
-}
port gatherFiles : () -> Cmd msg


{-| Every saved outline.
-}
port filesGathered : (Decode.Value -> msg) -> Sub msg


{-| A file in the folder changed, and its edits may be read in.
-}
port incomingWanted : (Decode.Value -> msg) -> Sub msg


{-| What became of them.
-}
port incomingDone : Encode.Value -> Cmd msg


{-| `join`, `leave` or `look` at the shared garden.
-}
port gardenDo : String -> Cmd msg


{-| Whether this device has joined, and what happened last.
-}
port gardenState : (Decode.Value -> msg) -> Sub msg


{-| What the Mac holds and what is saved here, to be joined.
-}
port gardenGathered : (Decode.Value -> msg) -> Sub msg


{-| What the garden becomes, and what to save here.
-}
port joinGarden : Encode.Value -> Cmd msg


{-| What the Mac, this device and their last agreement hold.
-}
port syncGathered : (Decode.Value -> msg) -> Sub msg


{-| What the garden should be, and what has to change here.
-}
port syncPlanned : Encode.Value -> Cmd msg


{-| The garden is written; make the changes here.
-}
port syncApply : (Decode.Value -> msg) -> Sub msg


{-| Whether they were made.
-}
port syncApplied : Bool -> Cmd msg


{-| Ask for something to be done with the org-roam folder.
-}
port folderDo : { action : String, path : String } -> Cmd msg


{-| Whether a folder is connected, and what was held back.
-}
port folderState : (Decode.Value -> msg) -> Sub msg


{-| The files of the org-roam folder that may be notes, as `{ path, text }`.
-}
port notesRead : (Decode.Value -> msg) -> Sub msg


{-| A request for the text of a file in the folder.
-}
port composeWanted : (Decode.Value -> msg) -> Sub msg


{-| The answer to `composeWanted`.
-}
port composed : Encode.Value -> Cmd msg


{-| Ask the page to download a file.
-}
port download : { name : String, content : String } -> Cmd msg


{-| Save the whole outline of a file to the browser's database. The value holds
`file` (the file name) and `items`.
-}
port saveItems : Encode.Value -> Cmd msg


{-| A saved outline, with its file name and the time it was saved: the one the
database held when the page started, or the one asked for with `loadStored`.
-}
port itemsLoaded : (Decode.Value -> msg) -> Sub msg


{-| Ask the database for the saved outline of a file name. It answers on `itemsLoaded`.
-}
port loadStored : String -> Cmd msg


{-| Put the caret in the browser's field at a character count, and focus it when
`focus` is set (on entering insert mode). The page sets it after the view is drawn.
-}
port fieldCursor : { caret : Int, focus : Bool } -> Cmd msg


{-| Every thought that carries this tag, in every file, as hits on `searchResults`.
-}
port findTag : String -> Cmd msg


{-| Thoughts that link to the thought with this org id. The hits come back on `backlinksFound`.
-}
port backlinksOf : String -> Cmd msg


{-| The hits that link to a thought, as the glue reports them.
-}
port backlinksFound : (Decode.Value -> msg) -> Sub msg


{-| Where the thoughts with these org ids are. The hits come back on `linkedFound`.
-}
port linkedTo : List String -> Cmd msg


{-| The thoughts a thought links to, as the glue reports them.
-}
port linkedFound : (Decode.Value -> msg) -> Sub msg


{-| Keep a setting in this browser, under a name, so it holds on the next visit.
-}
port saveSetting : { name : String, value : String } -> Cmd msg


{-| Keep how to reach the task server in this browser. An empty password keeps
the stored one, when the address is the same.
-}
port saveServer : { address : String, user : String, password : String } -> Cmd msg


{-| Forget the task server and its password on this device.
-}
port forgetServer : () -> Cmd msg


{-| What is stored now: the address, the mail address and the `Authorization` header.
-}
port serverStored : (Decode.Value -> msg) -> Sub msg


{-| The thread of a tag, dried thoughts too, answered on `threadFound`.
-}
port findThread : String -> Cmd msg


port threadFound : (Decode.Value -> msg) -> Sub msg


{-| Search every saved file for a text. The hits come back on `searchResults`.
-}
port searchAll : String -> Cmd msg


{-| The hits of a search over every saved file, as the glue reports them.
-}
port searchResults : (Decode.Value -> msg) -> Sub msg


{-| Remove a file's saved outline, its drafts and its place in the list, from the browser's database.
-}
port deleteFile : String -> Cmd msg


{-| Keep the thought being typed on a page, so a reload does not lose it. An
empty text clears it. The page is the file name, or "" for the capture page.
-}
port saveDraft : { file : String, text : String } -> Cmd msg


{-| Ask for the thought saved on a page. It answers on `draftLoaded`.
-}
port loadDraft : String -> Cmd msg


{-| The thought saved on a page, as `{ file, text }`.
-}
port draftLoaded : (Decode.Value -> msg) -> Sub msg


{-| Ask the glue for the store's state, for the debug panel.
-}
port requestDebug : () -> Cmd msg


{-| The store's state, as the glue reports it after `requestDebug`.
-}
port debugLoaded : (Decode.Value -> msg) -> Sub msg


{-| The names of the files that have a saved outline, sent when the page starts.
-}
port filesLoaded : (Decode.Value -> msg) -> Sub msg


{-| Ask the store for the dried thoughts of every file.
-}
port requestBook : () -> Cmd msg


{-| The dried thoughts of every file.
-}
port bookLoaded : (Decode.Value -> msg) -> Sub msg


{-| Ask for every file's thoughts, for the earlier pages. It answers on `pagesLoaded`.
-}
port requestPages : () -> Cmd msg


{-| The thoughts of every file, as `[{ file, thoughts }]`.
-}
port pagesLoaded : (Decode.Value -> msg) -> Sub msg


{-| The thoughts with a day, from every file, answered on `soonFound`.
-}
port findSoon : () -> Cmd msg


port soonFound : (Decode.Value -> msg) -> Sub msg
