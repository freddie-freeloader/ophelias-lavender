module MovedTest exposing (suite)

{-| A thought moved in Emacs is followed (OML0084).
-}

import Day exposing (Page)
import Dict
import Expect
import Fixtures exposing (modelWith)
import Json.Encode as Encode
import Model exposing (Model)
import Org
import ReadBack
import Store exposing (Stored)
import Sync
import Test exposing (Test, describe, test)


first : String
first =
    "2026-12-24 thoughts.org"


second : String
second =
    "2026-12-24 thoughts 2.org"


page : String -> String -> Page
page name text =
    { name = name, preamble = "", items = (Org.parse 1 text).items }


fern : String
fern =
    "* Water the fern\n:PROPERTIES:\n:ID: a\n:END:\n"


oat : String
oat =
    "* Buy oat milk\n:PROPERTIES:\n:ID: b\n:END:\n"


tulip : String
tulip =
    "* Tulip bulbs\n:PROPERTIES:\n:ID: c\n:END:\n"


day : List Page -> String
day =
    Day.toDay "2026-12-24" ""


link : Sync.Link
link =
    { modified = "then", remoteId = Just "T1", remoteUpdated = "then" }


stored : String -> String -> Stored
stored name text =
    Stored name Nothing (page name text).items Store.noLinks "" [] []


linked : Stored -> Stored
linked file =
    { file | links = Dict.singleton 2 link }


read : { base : String, existing : String, files : List Stored, homes : List Stored } -> Maybe ( Model, List Stored )
read request =
    let
        model =
            modelWith 0 []
    in
    ReadBack.readBack
        (Encode.object
            [ ( "key", Encode.int 1 )
            , ( "date", Encode.string "2026-12-24" )
            , ( "base", Encode.string request.base )
            , ( "existing", Encode.string request.existing )
            , ( "others", Encode.list Encode.string [ day [ page "other" oat ] ] )
            , ( "files", Encode.list Store.encodeStored request.files )
            , ( "homes", Encode.list Store.encodeStored request.homes )
            ]
        )
        { model | fileName = "elsewhere.org" }
        |> Maybe.map (\( next, saves, _ ) -> ( next, saves ))


titles : Stored -> ( String, List String )
titles file =
    ( file.file, List.map .title file.items )


remotes : Stored -> List ( Bool, Maybe String )
remotes file =
    Dict.toList file.links |> List.map (\( id, found ) -> ( id > 0, found.remoteId ))


betweenPages : Maybe ( Model, List Stored )
betweenPages =
    read
        { base = day [ page first (fern ++ oat), page second tulip ]
        , existing = day [ page first fern, page second (tulip ++ oat) ]
        , files = [ linked (stored first (fern ++ oat)), stored second tulip ]
        , homes = []
        }


toAnotherFile : List Stored -> Maybe (List Stored)
toAnotherFile homes =
    read
        { base = day [ page first (fern ++ oat) ]
        , existing = day [ page first fern ]
        , files = [ linked (stored first (fern ++ oat)) ]
        , homes = homes
        }
        |> Maybe.map Tuple.second


suite : Test
suite =
    describe "A thought moved in Emacs"
        [ test "to another page of the day is there once, and nothing is dried" <|
            \_ ->
                betweenPages
                    |> Maybe.map (Tuple.second >> List.map (\file -> ( titles file, List.length file.dried )))
                    |> Expect.equal
                        (Just
                            [ ( ( first, [ "Water the fern" ] ), 0 )
                            , ( ( second, [ "Tulip bulbs", "Buy oat milk" ] ), 0 )
                            ]
                        )
        , test "to another page takes its server task along" <|
            \_ ->
                betweenPages
                    |> Maybe.map (Tuple.second >> List.map remotes)
                    |> Expect.equal (Just [ [ ( False, Just "T1" ) ], [ ( True, Just "T1" ) ] ])
        , test "to another file of the app leaves this one, without being dried" <|
            \_ ->
                toAnotherFile [ stored "home.org" oat ]
                    |> Maybe.map (List.map (\file -> ( titles file, List.length file.dried, remotes file )))
                    |> Expect.equal (Just [ ( ( first, [ "Water the fern" ] ), 0, [ ( False, Just "T1" ) ] ) ])
        , test "to a file the app has not read it from stays" <|
            \_ -> toAnotherFile [] |> Expect.equal (Just [])
        , test "into this file brings the server task along" <|
            \_ ->
                read
                    { base = day [ page first fern ]
                    , existing = day [ page first (fern ++ oat) ]
                    , files = [ stored first fern ]
                    , homes = [ linked (stored "home.org" (fern ++ oat)) ]
                    }
                    |> Maybe.map (Tuple.second >> List.map remotes)
                    |> Expect.equal (Just [ [ ( True, Just "T1" ) ] ])
        ]
