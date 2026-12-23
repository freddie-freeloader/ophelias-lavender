module StoreTest exposing (suite)

import Expect
import Json.Decode as Decode
import Outline exposing (Item)
import Store
import Test exposing (Test, describe, test)


sample : List Item
sample =
    [ { id = 1, title = "Project", description = "the big one", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" }
    , { id = 2, title = "Research", description = "", keyword = Outline.Done, level = 2, tags = "", keep = "", word = "", orgId = "" }
    , { id = 5, title = "Alpha", description = "", keyword = Outline.Done, level = 1, tags = "", keep = "", word = "", orgId = "" }
    ]


suite : Test
suite =
    describe "Store"
        [ test "tags, kept lines and an unknown keyword survive the store's JSON" <|
            \_ ->
                let
                    found =
                        { id = 1, title = "Ask", description = "notes", keyword = Outline.Todo, level = 2, tags = "work:home", keep = "SCHEDULED: <2026-01-05 Mon>\n", word = "WAITING", orgId = "" }
                in
                Decode.decodeValue Store.itemsDecoder (Store.encodeItems [ found ])
                    |> Expect.equal (Ok [ found ])
        , test "a row saved before these fields existed reads them as empty" <|
            \_ ->
                Decode.decodeString Store.itemsDecoder """[{"id":1,"title":"Old","description":"","keyword":"TODO","level":1}]"""
                    |> Expect.equal (Ok [ { id = 1, title = "Old", description = "", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ])
        , test "items survive encode then decode" <|
            \_ ->
                Decode.decodeValue Store.itemsDecoder (Store.encodeItems sample)
                    |> Expect.equal (Ok sample)
        , test "an empty list round trips" <|
            \_ ->
                Decode.decodeValue Store.itemsDecoder (Store.encodeItems [])
                    |> Expect.equal (Ok [])
        , test "an item's description is kept, even when empty" <|
            \_ ->
                Decode.decodeValue Store.itemsDecoder
                    (Store.encodeItems [ { id = 3, title = "T", description = "", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" } ])
                    |> Result.map (List.map .description)
                    |> Expect.equal (Ok [ "" ])
        , test "nextIdAfter is one past the largest id" <|
            \_ -> Store.nextIdAfter sample |> Expect.equal 6
        , test "nextIdAfter starts at 1 for an empty list" <|
            \_ -> Store.nextIdAfter [] |> Expect.equal 1
        , test "debugDecoder reads the store state the glue reports" <|
            \_ ->
                Decode.decodeString Store.debugDecoder
                    """{"opened":true,"path":"opfs://mental-log.duckdb","duckdbVersion":"v1.2.0","bundle":"mvp","rows":2,"columns":["id","title","description"],"table":[{"pos":0,"id":1,"title":"Project","description":"the big one","keyword":"TODO","level":1},{"pos":1,"id":2,"title":"Research","description":"","keyword":"DONE","level":2}],"saves":3,"lastSaveAt":"2026-12-22T22:00:00.000Z","lastError":null,"files":[{"name":"mental-log.duckdb","size":12288}]}"""
                    |> Result.map (\info -> { rows = info.rows, columns = info.columns, table = info.table, files = info.files })
                    |> Expect.equal
                        (Ok
                            { rows = Just 2
                            , columns = [ "id", "title", "description" ]
                            , table =
                                [ { pos = 0, id = 1, title = "Project", description = "the big one", keyword = Outline.Todo, level = 1 }
                                , { pos = 1, id = 2, title = "Research", description = "", keyword = Outline.Done, level = 2 }
                                ]
                            , files = [ { name = "mental-log.duckdb", size = 12288 } ]
                            }
                        )
        ]
