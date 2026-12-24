module NoteKeptTest exposing (suite)

{-| A note stored in the browser comes back as a note, not as a TODO.
-}

import Expect
import Fixtures exposing (item)
import Json.Decode as Decode
import Outline exposing (Keyword(..))
import Store
import Test exposing (Test, test)


suite : Test
suite =
    test "every state survives the browser store" <|
        \_ ->
            let
                states =
                    [ Note, Todo, Doing, Done ]

                items =
                    List.indexedMap
                        (\i state ->
                            let
                                one =
                                    item (i + 1) 1 "a thought"
                            in
                            { one | keyword = state }
                        )
                        states
            in
            Decode.decodeValue Store.itemsDecoder (Store.encodeItems items)
                |> Result.map (List.map .keyword)
                |> Expect.equal (Ok states)
