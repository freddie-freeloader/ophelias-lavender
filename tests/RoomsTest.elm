module RoomsTest exposing (putting, suite)

import Expect
import Fixtures exposing (item, modelWith, typeText)
import Json.Encode as Encode
import Main
import Model exposing (Mode(..), Model, Msg(..))
import Rooms
import Test exposing (Test, describe, test)


arrived : Model
arrived =
    Rooms.arrive Model.initialModel


run : Msg -> Model -> Model
run msg model =
    Tuple.first (Main.update msg model)


caught : Model
caught =
    typeText "tea shelf" arrived |> run (KeyPressed "Enter")


resting : Model
resting =
    run ClickedDone caught


dried : Model
dried =
    case resting.items of
        first :: _ ->
            run (DryFlower first.id) resting

        [] ->
            resting


suite : Test
suite =
    describe "Rooms"
        [ test "the app opens ready to type" <|
            \_ ->
                ( arrived.mode, arrived.tending, arrived.resting )
                    |> Expect.equal ( Insert, False, False )
        , test "Done for now keeps a half-typed thought and shows the garden" <|
            \_ ->
                let
                    done =
                        typeText "half" caught |> run ClickedDone
                in
                ( done.resting, List.map .title done.items )
                    |> Expect.equal ( True, [ "tea shelf", "half" ] )
        , test "Done for now on an empty page stays ready to type" <|
            \_ ->
                let
                    done =
                        run ClickedDone arrived
                in
                ( done.resting, done.mode ) |> Expect.equal ( False, Insert )
        , test "Esc on the garden goes back to the field" <|
            \_ ->
                let
                    back =
                        run (KeyPressed "Escape") resting
                in
                ( back.resting, back.mode ) |> Expect.equal ( False, Insert )
        , test "drying can be taken back with u, where it happened" <|
            \_ ->
                ( List.length dried.items, List.length (run (KeyPressed "u") dried).items )
                    |> Expect.equal ( 0, 1 )
        , test "drying can be taken back with a button" <|
            \_ ->
                ( List.length (run UndoDry dried).items, List.length (run UndoDry dried).dried )
                    |> Expect.equal ( 1, 0 )
        , test "u does nothing on the garden when nothing was just dried" <|
            \_ ->
                List.length (run (KeyPressed "u") resting).items
                    |> Expect.equal 1
        , test "Files is the outliner, and stays in normal mode" <|
            \_ ->
                let
                    files =
                        run GoToFiles resting
                in
                ( files.tending, files.mode ) |> Expect.equal ( True, Normal )
        , test "Back to writing leaves a file for a new empty page" <|
            \_ ->
                let
                    fresh =
                        run GoToFiles resting |> run NewPage
                in
                ( fresh.items, fresh.fileName, fresh.mode ) |> Expect.equal ( [], "", Insert )
        , test "Stop typing saves the thought in Files, where there may be no Esc key" <|
            \_ ->
                let
                    base =
                        modelWith 0 [ item 1 1 "A" ]

                    stopped =
                        run ClickedNew base |> typeText "B" |> run StopTyping
                in
                ( stopped.mode, List.map .title stopped.items ) |> Expect.equal ( Normal, [ "A", "B" ] )
        , test "closing the book returns to the garden it was opened from" <|
            \_ ->
                let
                    closed =
                        run OpenBook resting |> run CloseBook
                in
                ( closed.book, closed.resting ) |> Expect.equal ( False, True )
        , test "dated pages are told apart from named files" <|
            \_ ->
                List.map Rooms.isDatedPage [ "2026-12-23 thoughts.org", "2026-12-23 thoughts 2.org", "home.org" ]
                    |> Expect.equal [ True, True, False ]
        , test "a new name keeps the page as that file, and the garden stays" <|
            \_ ->
                let
                    kept =
                        run (AddPageTo "shelf") (run StartAddToFile resting)
                in
                ( kept.fileName, ( kept.resting, kept.tending, kept.picking ) )
                    |> Expect.equal ( "shelf.org", ( True, False, False ) )
        , test "a file that is there is read, to add the page to it" <|
            \_ ->
                (run (AddPageTo "home.org") { resting | files = "home.org" :: resting.files }).pendingMerge
                    |> Expect.equal (Just "home.org")
        ]


{-| What the store answers for a file that has nothing in it yet.
-}
emptyFile : String -> Encode.Value
emptyFile name =
    Encode.object
        [ ( "file", Encode.string name )
        , ( "savedAt", Encode.null )
        , ( "items", Encode.list identity [] )
        , ( "links", Encode.list identity [] )
        ]


choosing : Model
choosing =
    case resting.items of
        first :: _ ->
            resting |> run (OpenFlower first.id) |> run (RefileFlower first.id)

        [] ->
            resting


moved : Model
moved =
    choosing |> run (PutFlowerIn "shelf") |> run (ItemsLoaded (emptyFile "shelf.org"))


putting : Test
putting =
    describe "Putting one thought somewhere"
        [ test "the files open in the quiet room" <|
            \_ ->
                ( choosing.picking, choosing.resting, choosing.tending )
                    |> Expect.equal ( True, True, False )
        , test "a chosen file takes the thought, and the garden shows" <|
            \_ ->
                ( List.length moved.items, moved.flower, ( moved.resting, List.member "shelf.org" moved.files ) )
                    |> Expect.equal ( 0, Nothing, ( True, True ) )
        , test "u brings it back" <|
            \_ ->
                List.map .title (run (KeyPressed "u") moved).items
                    |> Expect.equal [ "tea shelf" ]
        , test "the button brings it back too" <|
            \_ ->
                List.map .title (run UndoDry moved).items
                    |> Expect.equal [ "tea shelf" ]
        ]
