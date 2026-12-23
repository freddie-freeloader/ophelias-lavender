module DriedStoreTest exposing (suite)

import Expect
import Json.Decode as Decode
import Store
import Test exposing (Test, describe, test)


{-| What the browser store sends back for a file with one dried thought.
-}
saved : String
saved =
    """{"file":"a.org","savedAt":1,"items":[],"links":[],"preamble":"","folded":[],
        "dried":[{"batch":1000,"folded":false,"items":[{"id":3,"title":"pressed","description":"","keyword":"","level":1,"tags":"","keep":"","word":"","orgId":"ml-x"}]}]}"""


suite : Test
suite =
    describe "Dried thoughts in a stored file"
        [ test "reopening a file keeps what was dried in it" <|
            \_ ->
                Decode.decodeString Store.storedDecoder saved
                    |> Result.map (\stored -> List.map .title (Store.driedItems stored.dried))
                    |> Expect.equal (Ok [ "pressed" ])
        ]
