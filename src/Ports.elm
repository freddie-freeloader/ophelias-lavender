port module Ports exposing
    ( debugLoaded
    , download
    , itemsLoaded
    , orgParsed
    , parseOrg
    , requestDebug
    , saveItems
    )

{-| Everything the app sends to or receives from the page's JavaScript.

The glue in index.html answers each request: org parsing (orgize), the saved
outline (DuckDB in OPFS), and the store's state for the debug panel.

@docs parseOrg, orgParsed, download, saveItems, itemsLoaded, requestDebug, debugLoaded

-}

import Json.Decode as Decode
import Json.Encode as Encode


{-| Hand the text to the orgize glue; it answers on `orgParsed`.
-}
port parseOrg : String -> Cmd msg


{-| The glue's answer: the headlines of the text that was sent to `parseOrg`.
-}
port orgParsed : (Decode.Value -> msg) -> Sub msg


{-| Ask the page to download a file.
-}
port download : { name : String, content : String } -> Cmd msg


{-| Save the whole outline to the browser's database.
-}
port saveItems : Encode.Value -> Cmd msg


{-| The outline the database held when the page started.
-}
port itemsLoaded : (Decode.Value -> msg) -> Sub msg


{-| Ask the glue for the store's state, for the debug panel.
-}
port requestDebug : () -> Cmd msg


{-| The store's state, as the glue reports it after `requestDebug`.
-}
port debugLoaded : (Decode.Value -> msg) -> Sub msg
