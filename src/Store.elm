module Store exposing (DebugInfo, Stored, StoredFile, TableRow, debugDecoder, encodeItems, encodeSave, itemsDecoder, nextIdAfter, storedDecoder)

{-| Turning the outline into JSON for the DuckDB store, and back.

The browser side (glue/src/store.ts) keeps the rows in DuckDB-WASM, which is
persisted in OPFS. Elm only needs the JSON shape.

@docs encodeItems, encodeSave, itemsDecoder, storedDecoder, nextIdAfter, debugDecoder
@docs DebugInfo, Stored, TableRow, StoredFile

-}

import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Outline exposing (Item, Keyword, keywordFromName, keywordName)


{-| An outline as a JSON list, in order. Order is the list position.
-}
encodeItems : List Item -> Encode.Value
encodeItems items =
    Encode.list encodeItem items


encodeItem : Item -> Encode.Value
encodeItem item =
    Encode.object
        [ ( "id", Encode.int item.id )
        , ( "title", Encode.string item.title )
        , ( "description", Encode.string item.description )
        , ( "keyword", Encode.string (keywordName item.keyword) )
        , ( "level", Encode.int item.level )
        ]


{-| Decode the rows the store sends back, in order.
-}
itemsDecoder : Decoder (List Item)
itemsDecoder =
    Decode.list itemDecoder


itemDecoder : Decoder Item
itemDecoder =
    Decode.map5 Item
        (Decode.field "id" Decode.int)
        (Decode.field "title" Decode.string)
        (Decode.field "description" Decode.string)
        (Decode.field "keyword" keywordDecoder)
        (Decode.field "level" Decode.int)


keywordDecoder : Decoder Keyword
keywordDecoder =
    Decode.map keywordFromName Decode.string


{-| What a save sends: the file name and its items.
-}
encodeSave : String -> List Item -> Encode.Value
encodeSave file items =
    Encode.object
        [ ( "file", Encode.string file )
        , ( "items", encodeItems items )
        ]


{-| A file's saved outline. `savedAt` is null when the file has never been saved,
and otherwise the time in milliseconds since the epoch.
-}
type alias Stored =
    { file : String
    , savedAt : Maybe Int
    , items : List Item
    }


{-| Decode what the page sends after a `loadItems` call.
-}
storedDecoder : Decoder Stored
storedDecoder =
    Decode.map3 Stored
        (Decode.field "file" Decode.string)
        (Decode.field "savedAt" (Decode.nullable Decode.int))
        (Decode.field "items" itemsDecoder)


{-| The id to use for the next new item, so that it does not clash with the loaded ones.
-}
nextIdAfter : List Item -> Int
nextIdAfter items =
    1 + List.foldl (\item largest -> max item.id largest) 0 items


{-| What the debug panel shows about the store. Mirrors `DebugInfo` in glue/src/store.ts.
-}
type alias DebugInfo =
    { opened : Bool
    , path : String
    , duckdbVersion : Maybe String
    , bundle : Maybe String
    , rows : Maybe Int
    , columns : List String
    , table : List TableRow
    , saves : Int
    , lastSaveAt : Maybe String
    , lastError : Maybe String
    , files : List StoredFile
    }


{-| One stored row of the `items` table, with its position in the list.
-}
type alias TableRow =
    { pos : Int
    , id : Int
    , title : String
    , description : String
    , keyword : Keyword
    , level : Int
    }


{-| A file in the browser's OPFS storage, with its size in bytes.
-}
type alias StoredFile =
    { name : String
    , size : Int
    }


debugDecoder : Decoder DebugInfo
debugDecoder =
    Decode.succeed DebugInfo
        |> andMap (Decode.field "opened" Decode.bool)
        |> andMap (Decode.field "path" Decode.string)
        |> andMap (Decode.field "duckdbVersion" (Decode.nullable Decode.string))
        |> andMap (Decode.field "bundle" (Decode.nullable Decode.string))
        |> andMap (Decode.field "rows" (Decode.nullable Decode.int))
        |> andMap (Decode.field "columns" (Decode.list Decode.string))
        |> andMap (Decode.field "table" (Decode.list tableRowDecoder))
        |> andMap (Decode.field "saves" Decode.int)
        |> andMap (Decode.field "lastSaveAt" (Decode.nullable Decode.string))
        |> andMap (Decode.field "lastError" (Decode.nullable Decode.string))
        |> andMap (Decode.field "files" (Decode.list storedFileDecoder))


tableRowDecoder : Decoder TableRow
tableRowDecoder =
    Decode.map6 TableRow
        (Decode.field "pos" Decode.int)
        (Decode.field "id" Decode.int)
        (Decode.field "title" Decode.string)
        (Decode.field "description" Decode.string)
        (Decode.field "keyword" keywordDecoder)
        (Decode.field "level" Decode.int)


storedFileDecoder : Decoder StoredFile
storedFileDecoder =
    Decode.map2 StoredFile
        (Decode.field "name" Decode.string)
        (Decode.field "size" Decode.int)


andMap : Decoder a -> Decoder (a -> b) -> Decoder b
andMap value fn =
    Decode.map2 (|>) value fn
