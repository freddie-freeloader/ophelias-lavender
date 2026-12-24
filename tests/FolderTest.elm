module FolderTest exposing (suite)

import Expect
import FolderRoom
import Json.Decode as Decode
import Json.Encode as Encode
import Test exposing (Test, describe, test)


item : String -> Encode.Value
item title =
    Encode.object
        [ ( "id", Encode.int 1 )
        , ( "title", Encode.string title )
        , ( "description", Encode.string "" )
        , ( "keyword", Encode.string "TODO" )
        , ( "level", Encode.int 1 )
        ]


textFor : { date : String, existing : String, addOnly : Bool } -> List ( String, List String ) -> Maybe String
textFor request pages =
    Encode.object
        [ ( "key", Encode.int 7 )
        , ( "date", Encode.string request.date )
        , ( "existing", Encode.string request.existing )
        , ( "addOnly", Encode.bool request.addOnly )
        , ( "pages"
          , Encode.list
                (\( name, titles ) ->
                    Encode.object
                        [ ( "name", Encode.string name )
                        , ( "preamble", Encode.string "" )
                        , ( "items", Encode.list item titles )
                        ]
                )
                pages
          )
        ]
        |> FolderRoom.compose
        |> Maybe.andThen (Decode.decodeValue (Decode.field "text" Decode.string) >> Result.toMaybe)


new : { date : String, existing : String, addOnly : Bool }
new =
    { date = "2026-12-24", existing = "", addOnly = False }


one : String
one =
    "2026-12-24 thoughts.org"


suite : Test
suite =
    describe "Files for the org-roam folder"
        [ test "a day with no thoughts is not written" <|
            \_ -> textFor new [ ( one, [] ) ] |> Expect.equal (Just "")
        , test "adding to a day leaves the pages already there as they are" <|
            \_ ->
                let
                    edited =
                        textFor new [ ( one, [ "Old words" ] ) ]
                            |> Maybe.map (String.replace "Old words" "Changed in Emacs")
                            |> Maybe.withDefault ""
                in
                textFor { new | existing = edited, addOnly = True }
                    [ ( one, [ "Old words" ] ), ( "2026-12-24 thoughts 2.org", [ "New words" ] ) ]
                    |> Maybe.map (\text -> List.map (\part -> String.contains part text) [ "Changed in Emacs", "Old words", "New words" ])
                    |> Expect.equal (Just [ True, False, True ])
        , test "a named file is plain org" <|
            \_ ->
                textFor { new | date = "" } [ ( "shopping.org", [ "Oat milk" ] ) ]
                    |> Maybe.map (String.contains "* TODO Oat milk")
                    |> Expect.equal (Just True)
        ]
