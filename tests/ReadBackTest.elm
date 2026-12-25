module ReadBackTest exposing (suite)

{-| A thought removed in Emacs goes to the book (OML0064).
-}

import Day
import Expect
import Fixtures exposing (modelWith)
import Json.Encode as Encode
import Model exposing (Model)
import Org
import Outline exposing (Item)
import ReadBack
import Store exposing (Stored)
import Test exposing (Test, describe, test)


name : String
name =
    "2026-12-24 thoughts.org"


items : List Item
items =
    (Org.parse 1 "* Water the fern\n:PROPERTIES:\n:ID: a\n:END:\n* Buy oat milk\n:PROPERTIES:\n:ID: b\n:END:\n").items


base : String
base =
    Day.toDay "2026-12-24" "" [ { name = name, preamble = "", items = items } ]


existing : String
existing =
    String.split "** Buy" base |> List.head |> Maybe.withDefault ""


open : Model
open =
    let
        model =
            modelWith 0 items
    in
    { model | fileName = name, flower = Just 2 }


request : List String -> Encode.Value
request others =
    Encode.object
        [ ( "key", Encode.int 1 )
        , ( "date", Encode.string "2026-12-24" )
        , ( "base", Encode.string base )
        , ( "existing", Encode.string existing )
        , ( "others", Encode.list Encode.string others )
        , ( "files", Encode.list Store.encodeStored [ Stored name Nothing items Store.noLinks "" [] [] ] )
        ]


read : List String -> Maybe Model
read others =
    ReadBack.readBack (request others) open
        |> Maybe.map (\( model, _, _ ) -> model)


titles : List Item -> List String
titles =
    List.map .title


suite : Test
suite =
    describe "A thought removed in Emacs"
        [ test "is dried into the book, and its flower closes" <|
            \_ ->
                read []
                    |> Maybe.map (\model -> ( titles model.items, List.map (.items >> titles) model.dried, model.flower ))
                    |> Expect.equal (Just ( [ "Water the fern" ], [ [ "Buy oat milk" ] ], Nothing ))
        , test "comes back when what was read in is taken back" <|
            \_ ->
                read []
                    |> Maybe.map (ReadBack.takeBack >> Tuple.first >> (\model -> ( titles model.items, model.dried )))
                    |> Expect.equal (Just ( [ "Water the fern", "Buy oat milk" ], [] ))
        , test "is not dried when another file of the folder has it" <|
            \_ ->
                read [ "* Shopping\n:PROPERTIES:\n:ID: b\n:END:\n" ]
                    |> Maybe.map (\model -> ( List.length model.items, model.dried ))
                    |> Expect.equal (Just ( 2, [] ))
        ]
