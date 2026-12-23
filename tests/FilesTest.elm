module FilesTest exposing (suite)

import Commands
import Expect
import Files
import Fixtures exposing (modelWith, sample)
import Model exposing (Model)
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Files"
        [ describe "normalizeName"
            [ test "adds .org when it is missing" <|
                \_ -> Files.normalizeName "notes" |> Expect.equal "notes.org"
            , test "keeps a name that already ends in .org" <|
                \_ -> Files.normalizeName " notes.org " |> Expect.equal "notes.org"
            , test "an empty name stays empty" <|
                \_ -> Files.normalizeName "   " |> Expect.equal ""
            ]
        , describe "create"
            [ test "switches to an empty file with the given name" <|
                \_ ->
                    let
                        model =
                            Files.create "foo" (modelWith 3 sample)
                    in
                    ( model.fileName, model.items, model.files )
                        |> Expect.equal ( "foo.org", [], [ "foo.org" ] )
            , test "refuses a name that is already in the list" <|
                \_ ->
                    let
                        base =
                            modelWith 0 sample

                        model =
                            Files.create "notes.org" { base | files = [ "notes.org" ] }
                    in
                    ( model.fileName, model.items == sample )
                        |> Expect.equal ( "mental-log.org", True )
                        |> always (Expect.equal model.status "notes.org already exists; pick it from the list")
            , test "an empty name is refused" <|
                \_ ->
                    (Files.create "  " (modelWith 0 sample)).status
                        |> Expect.equal "Give the file a name, like :new notes.org"
            ]
        , describe "command"
            [ test ":new takes the rest of the line as the name" <|
                \_ -> Commands.parse "new  foo.org " |> Expect.equal (Commands.New "foo.org")
            , test ":new alone has no name" <|
                \_ -> Commands.parse "new" |> Expect.equal (Commands.New "")
            ]
        ]
