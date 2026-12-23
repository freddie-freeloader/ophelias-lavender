module CaptureTest exposing (suite)

import Buffer
import Editor
import Expect
import Json.Encode as Encode
import Files
import Fixtures exposing (modelWith, sample, typeText)
import Main
import Model exposing (Mode(..), Model, Msg(..))
import View
import Test exposing (Test, describe, test)
import Time
import Timestamp


{-| An empty page with no name yet, as the app starts: the capture page.
-}
unnamed : Model
unnamed =
    let
        base =
            modelWith 0 []
    in
    { base | fileName = "", files = [ "old.org" ], capturing = True }


{-| 1999-12-31T23:30:00Z: still the last day of the year in UTC.
-}
lateUtc : Time.Posix
lateUtc =
    Time.millisToPosix (946684800000 - 1800000)



suite : Test
suite =
    describe "Capture"
        [ typingSuite
        , describe "localDate"
            [ test "gives the date in the zone given, not in UTC" <|
                \_ ->
                    Timestamp.localDate (Time.customZone 60 []) (Time.millisToPosix (946684800000 - 1800000))
                        |> Expect.equal "2000-01-01"
            , test "the same moment is still the day before in UTC" <|
                \_ ->
                    Timestamp.localDate Time.utc (Time.millisToPosix (946684800000 - 1800000))
                        |> Expect.equal "1999-12-31"
            ]
        , describe "nameNewPage"
            [ test "a first page of the day is named by its date" <|
                \_ ->
                    Files.nameNewPage Time.utc lateUtc []
                        |> Expect.equal "1999-12-31 thoughts.org"
            , test "a second page that day gets its own name, and a third another" <|
                \_ ->
                    ( Files.nameNewPage Time.utc lateUtc [ "1999-12-31 thoughts.org" ]
                    , Files.nameNewPage Time.utc lateUtc [ "1999-12-31 thoughts.org", "1999-12-31 thoughts 2.org" ]
                    )
                        |> Expect.equal ( "1999-12-31 thoughts 2.org", "1999-12-31 thoughts 3.org" )
            , test "a page named on another day does not block today's name" <|
                \_ ->
                    Files.nameNewPage Time.utc lateUtc [ "1999-12-30 thoughts.org" ]
                        |> Expect.equal "1999-12-31 thoughts.org"
            ]
        , describe "an unnamed page"
            [ test "an empty page keeps no name, so nothing is saved" <|
                \_ ->
                    (Files.nameUnnamedPage Time.utc lateUtc unnamed).fileName
                        |> Expect.equal ""
            , test "the first thought names the page and adds it to the list" <|
                \_ ->
                    let
                        withThought =
                            { unnamed | items = sample }

                        named =
                            Files.nameUnnamedPage Time.utc lateUtc withThought
                    in
                    ( named.fileName, named.files )
                        |> Expect.equal ( "1999-12-31 thoughts.org", [ "1999-12-31 thoughts.org", "old.org" ] )
            ]
        , describe "starting the app"
            [ test "the page starts empty and unnamed" <|
                \_ ->
                    ( Model.initialModel.fileName, Model.initialModel.items )
                        |> Expect.equal ( "", [] )
            , test "any change on a page with thoughts names it, so the first save has a name" <|
                \_ ->
                    let
                        withThought =
                            { unnamed | items = sample }

                        after =
                            Tuple.first (Main.update (KeyPressed "j") withThought)
                    in
                    String.isEmpty after.fileName |> Expect.equal False
            , test "a change on an empty unnamed page leaves it unnamed" <|
                \_ ->
                    let
                        after =
                            Tuple.first (Main.update (KeyPressed "j") unnamed)
                    in
                    after.fileName |> Expect.equal ""
            ]
        , describe "typing on the capture page"
            [ test "Enter saves the thought and opens a fresh line below it" <|
                \_ ->
                    let
                        typing =
                            Editor.addBelow unnamed
                                |> typeText "first"
                                |> Editor.fieldKey "Enter"
                    in
                    ( typing.mode, List.map .title typing.items, Buffer.toString (typing |> .field) )
                        |> Expect.equal ( Insert, [ "first" ], "" )
            , test "Enter on an empty line adds nothing and keeps typing" <|
                \_ ->
                    let
                        typing =
                            Editor.addBelow unnamed |> Editor.fieldKey "Enter"
                    in
                    ( typing.mode, typing.items ) |> Expect.equal ( Insert, [] )
            , test "Esc saves a half-typed thought and stops, with no question" <|
                \_ ->
                    let
                        stopped =
                            Editor.addBelow unnamed
                                |> typeText "half"
                                |> Editor.fieldKey "Escape"
                    in
                    ( stopped.mode, List.map .title stopped.items ) |> Expect.equal ( Normal, [ "half" ] )
            , test "on a saved file, Enter still saves and leaves typing" <|
                \_ ->
                    let
                        saved =
                            { unnamed | capturing = False }

                        typed =
                            Editor.addBelow saved
                                |> typeText "one"
                                |> Editor.fieldKey "Enter"
                    in
                    typed.mode |> Expect.equal Normal
            ]
        , describe "a half-typed thought"
            [ test "a reload brings the thought back on the same page" <|
                \_ ->
                    let
                        restored =
                            Tuple.first
                                (Main.update
                                    (DraftLoaded (Encode.object [ ( "file", Encode.string "" ), ( "text", Encode.string "half a thou" ) ]))
                                    unnamed
                                )
                    in
                    ( restored.mode, Buffer.toString restored.field ) |> Expect.equal ( Insert, "half a thou" )
            , test "a draft for another page is not restored here" <|
                \_ ->
                    let
                        other =
                            Tuple.first
                                (Main.update
                                    (DraftLoaded (Encode.object [ ( "file", Encode.string "old.org" ), ( "text", Encode.string "nope" ) ]))
                                    unnamed
                                )
                    in
                    other.mode |> Expect.equal Normal
            , test "an empty draft restores nothing" <|
                \_ ->
                    let
                        none =
                            Tuple.first
                                (Main.update
                                    (DraftLoaded (Encode.object [ ( "file", Encode.string "" ), ( "text", Encode.string "" ) ]))
                                    unnamed
                                )
                    in
                    none.mode |> Expect.equal Normal
            , test "typing while a draft is restored carries on from it" <|
                \_ ->
                    let
                        restored =
                            Tuple.first
                                (Main.update
                                    (DraftLoaded (Encode.object [ ( "file", Encode.string "" ), ( "text", Encode.string "half" ) ]))
                                    unnamed
                                )

                        more =
                            typeText "x" restored
                    in
                    Buffer.toString more.field |> Expect.equal "halfx"
            , test "Esc then a tick clears the draft on the page it was typed on" <|
                \_ ->
                    let
                        ticked m =
                            Tuple.first (Main.update (Tick (Time.millisToPosix 0)) m)

                        typing =
                            Editor.addBelow unnamed |> typeText "half" |> ticked

                        stopped =
                            Tuple.first (Main.update (KeyPressed "Escape") typing) |> ticked
                    in
                    ( typing.draftText, stopped.mode, stopped.draftText ) |> Expect.equal ( "half", Normal, "" )
            ]
        ]


typingSuite : Test
typingSuite =
    describe "The toolbar and hints step aside while typing"
        [ test "typing in a field hides them" <|
            \_ -> View.typing { unnamed | mode = Insert } |> Expect.equal True
        , test "editing an existing thought hides them" <|
            \_ -> View.typing { unnamed | mode = Editing 1 Model.TitlePart } |> Expect.equal True
        , test "the command line hides them" <|
            \_ -> View.typing { unnamed | mode = Command "" } |> Expect.equal True
        , test "normal mode shows them" <|
            \_ -> View.typing { unnamed | mode = Normal } |> Expect.equal False
        ]
