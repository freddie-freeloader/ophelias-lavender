module NotesTest exposing (suite)

import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Links
import Notes
import Org
import Test exposing (Test, describe, test)


note : String
note =
    ":PROPERTIES:\n:ID: evenings\n:END:\n#+title: Make the evenings softer\n\nSee [[id:lamp][the lamp]] and [[id:tea]].\n"


thoughts : String
thoughts =
    "* The kitchen light is too bright\n:PROPERTIES:\n:ID: lamp\n:END:\n* Quiet corner\n:PROPERTIES:\n:ID: corner\n:END:\n"


suite : Test
suite =
    describe "Notes from the org-roam folder"
        [ test "a file with its own id is a note, with its links" <|
            \_ ->
                Notes.parse "home.org" note
                    |> Expect.equal (Just { id = "evenings", title = "Make the evenings softer", path = "home.org", links = [ "lamp", "tea" ], body = "See the lamp and (a link)." })
        , test "a note without a title goes by its file name" <|
            \_ ->
                Notes.parse "roam/sensory.org" ":PROPERTIES:\n:ID: s\n:END:\n"
                    |> Maybe.map .title
                    |> Expect.equal (Just "sensory")
        , test "a file without an id is left alone, though a headline in it has one" <|
            \_ ->
                Notes.parse "home.org" ("#+title: Home\n" ++ thoughts)
                    |> Expect.equal Nothing
        , test "a day saved by the app is not a note" <|
            \_ ->
                Notes.parse "daily/2026-12-25.org" ":PROPERTIES:\n:ID: ml-day-2026-12-25\n:END:\n"
                    |> Expect.equal Nothing
        , test "the files from the folder are read as notes, by title" <|
            \_ ->
                Encode.list
                    (\( path, text ) -> Encode.object [ ( "path", Encode.string path ), ( "text", Encode.string text ) ])
                    [ ( "home.org", note ), ( "plain.org", "no id" ), ( "a.org", ":PROPERTIES:\n:ID: a\n:END:\n#+title: apples" ) ]
                    |> Decode.decodeValue Notes.decoder
                    |> Result.map (List.map .id)
                    |> Expect.equal (Ok [ "a", "evenings" ])
        , test "a thought is linked with a note that names it, and can find others" <|
            \_ ->
                case ( (Org.parse 1 thoughts).items, Notes.parse "home.org" note ) of
                    ( [ lamp, corner ], Just home ) ->
                        ( ( Notes.linking [ home ] lamp, Notes.linking [ home ] corner )
                        , ( Notes.matching "soft" [ home ] corner, Notes.matching "soft" [ home ] lamp )
                        )
                            |> Expect.equal ( ( [ home ], [] ), ( [ home ], [] ) )

                    _ ->
                        Expect.fail "expected two thoughts and a note"
        , test "connecting writes an org id link, and the note is then linked" <|
            \_ ->
                case ( (Org.parse 1 thoughts).items, Notes.parse "home.org" note ) of
                    ( _ :: corner :: _, Just home ) ->
                        let
                            connected =
                                Links.connect home.id home.title corner
                        in
                        ( connected.description, Notes.linking [ home ] connected )
                            |> Expect.equal ( "[[id:evenings][Make the evenings softer]]", [ home ] )

                    _ ->
                        Expect.fail "expected two thoughts and a note"
        , test "a note is read without its drawers and #+ lines" <|
            \_ ->
                Notes.readable note
                    |> String.startsWith "See "
                    |> Expect.equal True
        ]
