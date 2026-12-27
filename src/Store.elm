module Store exposing
    ( SoonHit, soonDecoder, ThreadHit, Thread, threadDecoder, encodeStored, noLinks, PagePreview, Preview, previewsDecoder, Shelf, shelfDecoder, encodeItems, encodeSave, foldedIn, itemsDecoder, storedDecoder, filesDecoder, nextIdAfter, debugDecoder
    , DebugInfo, Stored, TableRow, StoredFile
    , DriedBatch, Hit, Results, driedItems, hitsDecoder, linksDecoder
    )

{-| Turning the outline into JSON for the DuckDB store, and back.

The browser side (glue/src/store.ts) keeps the rows in DuckDB-WASM, which is
persisted in OPFS. Elm only needs the JSON shape.

@docs SoonHit, soonDecoder, ThreadHit, Thread, threadDecoder, encodeStored, noLinks, PagePreview, Preview, previewsDecoder, Shelf, shelfDecoder, encodeItems, encodeSave, foldedIn, itemsDecoder, storedDecoder, filesDecoder, nextIdAfter, debugDecoder
@docs DebugInfo, Stored, TableRow, StoredFile

-}

import Dict exposing (Dict)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Outline exposing (Item, Keyword, keywordFromName, keywordName)
import Set exposing (Set)
import Sync exposing (Link)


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
        , ( "tags", Encode.string item.tags )
        , ( "keep", Encode.string item.keep )
        , ( "word", Encode.string item.word )
        , ( "orgId", Encode.string item.orgId )
        ]


{-| Decode the rows the store sends back, in order.
-}
itemsDecoder : Decoder (List Item)
itemsDecoder =
    Decode.list itemDecoder


itemDecoder : Decoder Item
itemDecoder =
    Decode.succeed Item
        |> andMap (Decode.field "id" Decode.int)
        |> andMap (Decode.field "title" Decode.string)
        |> andMap (Decode.field "description" Decode.string)
        |> andMap (Decode.field "keyword" keywordDecoder)
        |> andMap (Decode.field "level" Decode.int)
        |> andMap (optionalString "tags")
        |> andMap (optionalString "keep")
        |> andMap (optionalString "word")
        |> andMap (optionalString "orgId")


{-| A text field that a row saved before it existed does not have: it reads as empty.
-}
optionalString : String -> Decoder String
optionalString name =
    Decode.oneOf [ Decode.field name Decode.string, Decode.succeed "" ]


keywordDecoder : Decoder Keyword
keywordDecoder =
    -- A note is stored with no keyword, and must come back as a note.
    Decode.map
        (\name ->
            if name == "" then
                Outline.Note

            else
                keywordFromName name
        )
        Decode.string


{-| What a save sends: the file name, its items, and the link of each item to the server.
-}
encodeSave : String -> String -> Set Int -> List DriedBatch -> List Item -> Dict Int Link -> Encode.Value
encodeSave file preamble folded dried items links =
    Encode.object
        [ ( "file", Encode.string file )
        , ( "preamble", Encode.string preamble )
        , ( "folded", Encode.list Encode.int (foldedIn items folded) )
        , ( "dried", Encode.list encodeDriedBatch dried )
        , ( "items", encodeItems items )
        , ( "links", Encode.list encodeLink (Dict.toList links) )
        ]


{-| A file with no sync links.
-}
noLinks : Dict Int Link
noLinks =
    Dict.empty


{-| A whole saved file, in the shape `storedDecoder` reads.
-}
encodeStored : Stored -> Encode.Value
encodeStored stored =
    Encode.object
        [ ( "file", Encode.string stored.file )
        , ( "savedAt", Maybe.withDefault Encode.null (Maybe.map Encode.int stored.savedAt) )
        , ( "preamble", Encode.string stored.preamble )
        , ( "folded", Encode.list Encode.int stored.folded )
        , ( "dried", Encode.list encodeDriedBatch stored.dried )
        , ( "items", encodeItems stored.items )
        , ( "links", Encode.list encodeLink (Dict.toList stored.links) )
        ]


{-| A branch dried out of a file: the thoughts it held, and when it was dried.
`driedAt` is the time in milliseconds. A folded batch shows only its flower.
-}
type alias DriedBatch =
    { driedAt : Int
    , folded : Bool
    , items : List Item
    }


encodeDriedBatch : DriedBatch -> Encode.Value
encodeDriedBatch batch =
    Encode.object
        [ ( "batch", Encode.int batch.driedAt )
        , ( "folded", Encode.bool batch.folded )
        , ( "items", encodeItems batch.items )
        ]


driedDecoder : Decoder (List DriedBatch)
driedDecoder =
    Decode.list
        (Decode.map3 DriedBatch
            (Decode.field "batch" Decode.int)
            (Decode.field "folded" Decode.bool)
            (Decode.field "items" itemsDecoder)
        )


{-| Every thought that has been dried, in the order they were dried.
-}
driedItems : List DriedBatch -> List Item
driedItems batches =
    List.concatMap .items batches


{-| The folded ids that are still items of the outline, in order.
-}
foldedIn : List Item -> Set Int -> List Int
foldedIn items folded =
    List.filter (\id -> List.any (\item -> item.id == id) items) (Set.toList folded)


encodeLink : ( Int, Link ) -> Encode.Value
encodeLink ( id, link ) =
    Encode.object
        [ ( "id", Encode.int id )
        , ( "modified", Encode.string link.modified )
        , ( "remoteId", Maybe.withDefault Encode.null (Maybe.map Encode.string link.remoteId) )
        , ( "remoteUpdated", Encode.string link.remoteUpdated )
        ]


{-| The links saved with a file. A file saved before links existed has none.
-}
linksDecoder : Decoder (Dict Int Link)
linksDecoder =
    Decode.oneOf
        [ Decode.field "links" (Decode.list linkDecoder |> Decode.map Dict.fromList)
        , Decode.succeed Dict.empty
        ]


linkDecoder : Decoder ( Int, Link )
linkDecoder =
    Decode.map4 (\id modified remoteId remoteUpdated -> ( id, { modified = modified, remoteId = remoteId, remoteUpdated = remoteUpdated } ))
        (Decode.field "id" Decode.int)
        (Decode.field "modified" Decode.string)
        (Decode.field "remoteId" (Decode.nullable Decode.string))
        (Decode.field "remoteUpdated" Decode.string)


{-| A file's saved outline. `savedAt` is null when the file has never been saved,
and otherwise the time in milliseconds since the epoch.
-}
type alias Stored =
    { file : String
    , savedAt : Maybe Int
    , items : List Item
    , links : Dict Int Link
    , preamble : String
    , folded : List Int
    , dried : List DriedBatch
    }


{-| Decode what the page sends after a `loadItems` call.
-}
storedDecoder : Decoder Stored
storedDecoder =
    Decode.map7 Stored
        (Decode.field "file" Decode.string)
        (Decode.field "savedAt" (Decode.nullable Decode.int))
        (Decode.field "items" itemsDecoder)
        linksDecoder
        (optionalString "preamble")
        (Decode.oneOf [ Decode.field "folded" (Decode.list Decode.int), Decode.succeed [] ])
        -- Only a missing list is empty. One that cannot be read fails the load, so that
        -- the next save cannot write over it.
        (Decode.maybe (Decode.field "dried" Decode.value)
            |> Decode.andThen
                (\found ->
                    if found == Nothing then
                        Decode.succeed []

                    else
                        Decode.field "dried" driedDecoder
                )
        )


{-| The id to use for the next new item, so that it does not clash with the loaded ones.
-}
nextIdAfter : List Item -> Int
nextIdAfter items =
    1 + List.foldl (\item largest -> max item.id largest) 0 items


{-| A thought found by a search over every saved file.
-}
type alias Hit =
    { file : String
    , id : Int
    , title : String
    , folded : Bool
    , dried : Bool
    }


{-| A thought that may have a day; its kept lines say which.
-}
type alias SoonHit =
    { file : String
    , id : Int
    , title : String
    , keyword : Keyword
    , keep : String
    }


soonDecoder : Decoder (List SoonHit)
soonDecoder =
    Decode.list
        (Decode.map5 SoonHit
            (Decode.field "file" Decode.string)
            (Decode.field "id" Decode.int)
            (Decode.field "title" Decode.string)
            (Decode.field "keyword" keywordDecoder)
            (Decode.field "keep" Decode.string)
        )


{-| A thought on a tag's thread.
-}
type alias ThreadHit =
    { file : String
    , id : Int
    , title : String
    , keyword : Keyword
    , dried : Bool
    }


{-| The page of one tag. `hits` is Nothing while they are looked for, and `before`
keeps them as they were when a thought was brought to this page, for Undo.
-}
type alias Thread =
    { tag : String
    , hits : Maybe (List ThreadHit)
    , chosen : Maybe ( String, Int )
    , before : Maybe (List ThreadHit)
    }


threadDecoder : Decoder (List ThreadHit)
threadDecoder =
    Decode.list
        (Decode.map5 ThreadHit
            (Decode.field "file" Decode.string)
            (Decode.field "id" Decode.int)
            (Decode.field "title" Decode.string)
            (Decode.field "keyword" keywordDecoder)
            (Decode.field "dried" Decode.bool)
        )


{-| A search over every saved file. `hits` is Nothing while they are looked for.
-}
type alias Results =
    { query : String
    , hits : Maybe (List Hit)
    }


hitsDecoder : Decoder (List Hit)
hitsDecoder =
    Decode.list
        (Decode.map5 Hit
            (Decode.field "file" Decode.string)
            (Decode.field "id" Decode.int)
            (Decode.field "title" Decode.string)
            (Decode.oneOf [ Decode.field "folded" Decode.bool, Decode.succeed False ])
            (Decode.oneOf [ Decode.field "dried" Decode.bool, Decode.succeed False ])
        )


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


{-| Decode the names of the files that have a saved outline.
-}
filesDecoder : Decoder (List String)
filesDecoder =
    Decode.list Decode.string


{-| The dried thoughts of one file, for the book.
-}
type alias Shelf =
    { file : String
    , dried : List DriedBatch
    }


{-| What the store answers when the book is opened.
-}
shelfDecoder : Decode.Decoder (List Shelf)
shelfDecoder =
    Decode.list (Decode.map2 Shelf (Decode.field "file" Decode.string) (Decode.field "dried" driedDecoder))


{-| As much of a thought as a garden bed needs.
-}
type alias Preview =
    { title : String, orgId : String, id : Int, tags : String, keyword : Keyword }


{-| A saved file's thoughts, in order.
-}
type alias PagePreview =
    { file : String, thoughts : List Preview }


{-| What `pagesLoaded` sends: every file that has thoughts.
-}
previewsDecoder : Decode.Decoder (List PagePreview)
previewsDecoder =
    Decode.list
        (Decode.map2 PagePreview
            (Decode.field "file" Decode.string)
            (Decode.field "thoughts"
                (Decode.list
                    (Decode.map5 Preview
                        (Decode.field "title" Decode.string)
                        (Decode.field "orgId" Decode.string)
                        (Decode.field "id" Decode.int)
                        (Decode.field "tags" Decode.string)
                        (Decode.field "keyword" keywordDecoder)
                    )
                )
            )
        )
