module TogetherTest exposing (suite)

import Expect
import Json.Decode as Decode
import Store exposing (Stored)
import Test exposing (Test, describe, test)
import Together


day : String
day =
    "2026-12-24 thoughts.org"


{-| A page of thoughts given as (id, title).
-}
page : String -> List ( String, String ) -> Stored
page name thoughts =
    let
        item index ( id, title ) =
            "{\"id\":" ++ String.fromInt (index + 1) ++ ",\"title\":\"" ++ title ++ "\",\"description\":\"\",\"keyword\":\"TODO\",\"level\":1,\"orgId\":\"" ++ id ++ "\"}"
    in
    "{\"file\":\""
        ++ name
        ++ "\",\"savedAt\":null,\"preamble\":\"\",\"folded\":[],\"links\":[],\"dried\":[],\"items\":["
        ++ String.join "," (List.indexedMap item thoughts)
        ++ "]}"
        |> Decode.decodeString Store.storedDecoder
        |> Result.withDefault (Stored "broken" Nothing [] Store.noLinks "" [] [])


fern : ( String, String )
fern =
    ( "a", "fern" )


milk : ( String, String )
milk =
    ( "b", "milk" )


titles : List Stored -> List ( String, List String )
titles =
    List.map (\stored -> ( stored.file, List.map .title stored.items ))


run : List Stored -> List Stored -> List Stored -> List ( String, List String )
run base here garden =
    Together.plan { base = base, here = here, garden = garden } |> .garden |> titles


base_ : List Stored
base_ =
    [ page day [ fern, milk ] ]


suite : Test
suite =
    describe "Staying together"
        [ test "nothing changed saves and removes nothing" <|
            \_ ->
                Together.plan { base = base_, here = base_, garden = base_ }
                    |> (\found -> ( found.save, found.delete ))
                    |> Expect.equal ( [], [] )
        , test "a change on one side reaches the other" <|
            \_ ->
                run base_ base_ [ page day [ fern, milk, ( "c", "vet" ) ] ]
                    |> Expect.equal [ ( day, [ "fern", "milk", "vet" ] ) ]
        , test "additions on both sides are both there" <|
            \_ ->
                run base_ [ page day [ fern, milk, ( "c", "vet" ) ] ] [ page day [ fern, milk, ( "d", "lamp" ) ] ]
                    |> List.concatMap Tuple.second
                    |> List.sort
                    |> Expect.equal [ "fern", "lamp", "milk", "vet" ]
        , test "a removed page stays removed when the other side only holds a folded id of no thought" <|
            \_ ->
                let
                    attic =
                        page "attic.org" [ ( "c", "postcards" ) ]

                    opened =
                        { attic | folded = [ 0 ] }
                in
                run (attic :: base_) base_ (opened :: base_)
                    |> Expect.equal [ ( day, [ "fern", "milk" ] ) ]
        , test "a removal travels when the other side did not touch it" <|
            \_ ->
                run base_ [ page day [ fern ] ] base_
                    |> Expect.equal [ ( day, [ "fern" ] ) ]
        , test "changed on both sides keeps both, once" <|
            \_ ->
                let
                    here =
                        [ page day [ ( "a", "big fern" ), milk ] ]

                    garden =
                        [ page day [ ( "a", "old fern" ), milk ] ]

                    first =
                        Together.plan { base = base_, here = here, garden = garden }

                    -- The same round again, as after an interrupted save.
                    again =
                        Together.plan { base = base_, here = here, garden = first.garden }
                in
                ( titles first.garden, titles again.garden )
                    |> Expect.equal ( [ ( day, [ "old fern", "big fern", "milk" ] ) ], [ ( day, [ "old fern", "big fern", "milk" ] ) ] )
        , test "two new pages with one name are both kept" <|
            \_ ->
                run [] [ page day [ fern ] ] [ page day [ milk ] ]
                    |> Expect.equal [ ( "2026-12-24 thoughts 2.org", [ "fern" ] ), ( day, [ "milk" ] ) ]
        , test "a page removed here is removed, unless it changed there" <|
            \_ ->
                let
                    two =
                        base_ ++ [ page "shop.org" [ ( "s", "soap" ) ] ]
                in
                ( run two base_ two |> List.map Tuple.first
                , run two base_ (base_ ++ [ page "shop.org" [ ( "s", "soap" ), ( "t", "tea" ) ] ]) |> List.map Tuple.first
                )
                    |> Expect.equal ( [ day ], [ day, "shop.org" ] )
        , test "an emptied device or garden removes nothing" <|
            \_ ->
                ( run base_ [] base_, run base_ base_ [] )
                    |> Expect.equal ( titles base_, titles base_ )
        ]
