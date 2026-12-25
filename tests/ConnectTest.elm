module ConnectTest exposing (pages, suite)

import Book
import Expect
import Fixtures exposing (item)
import Links
import Model exposing (Mode(..))
import Quiet
import Rooms
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Connecting thoughts and naming days"
        [ test "connecting adds a link to the other thought" <|
            \_ ->
                (Links.connect "ml-milk" "buy [oat] milk" (item 1 1 "tea")).description
                    |> Expect.equal "[[id:ml-milk][buy oat milk]]"
        , test "a description of only links has no words of its own" <|
            \_ ->
                ( Links.onlyLinks "[[id:a][b]]\n[[id:c][d]]", Links.onlyLinks "see [[id:a][b]]" )
                    |> Expect.equal ( True, False )
        , test "a dated page knows its weekday" <|
            \_ ->
                Quiet.dayLine "2026-12-23 thoughts 2.org"
                    |> Expect.equal "Wednesday 23 December"
        , test "naming a page clears the draft left under no name" <|
            \_ ->
                let
                    base =
                        Fixtures.modelWith 0 []
                in
                Rooms.draftWrites { base | mode = Insert, fileName = "today.org", draftFile = "", draftText = "first thought" }
                    |> Expect.equal [ { file = "", text = "" }, { file = "today.org", text = "" } ]
        , test "a named file has no day" <|
            \_ ->
                Quiet.dayLine "picnic.org"
                    |> Expect.equal ""
        ]


pages : Test
pages =
    describe "Turning the book's pages"
        [ test "the newest month is shown first, with the older one beside it" <|
            \_ ->
                Book.turnTo Nothing [ "2026-12", "2026-11", "2026-09" ]
                    |> Expect.equal { shown = Just "2026-12", older = Just "2026-11", newer = Nothing }
        , test "a middle month has a neighbour on each side" <|
            \_ ->
                Book.turnTo (Just "2026-11") [ "2026-12", "2026-11", "2026-09" ]
                    |> Expect.equal { shown = Just "2026-11", older = Just "2026-09", newer = Just "2026-12" }
        , test "a month that has emptied gives way to the newest" <|
            \_ ->
                (Book.turnTo (Just "2026-10") [ "2026-12" ]).shown
                    |> Expect.equal (Just "2026-12")
        ]
