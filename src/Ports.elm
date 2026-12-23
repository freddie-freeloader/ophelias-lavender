port module Ports exposing
    ( debugLoaded
    , download
    , itemsLoaded
    , filesLoaded
    , loadStored
    , requestDebug
    , saveItems
    )

{-| Everything the app sends to or receives from the page's JavaScript.

The glue in index.html answers each request: the saved outline (DuckDB in OPFS),
and the store's state for the debug panel. Org files are read in Elm (see Org).

@docs download, saveItems, loadStored, itemsLoaded, filesLoaded, requestDebug, debugLoaded

-}

import Json.Decode as Decode
import Json.Encode as Encode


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


{-| Ask the glue for the store's state, for the debug panel.
-}
port requestDebug : () -> Cmd msg


{-| The store's state, as the glue reports it after `requestDebug`.
-}
port debugLoaded : (Decode.Value -> msg) -> Sub msg


{-| The names of the files that have a saved outline, sent when the page starts.
-}
port filesLoaded : (Decode.Value -> msg) -> Sub msg
