module IncomingTest exposing (suite)

import Day exposing (Page)
import Expect
import Incoming
import Org
import Set
import Test exposing (Test, describe, test)


name : String
name =
    "2026-12-24 thoughts.org"


app : Page
app =
    let
        parsed =
            Org.parse 1 "* TODO Water the fern\n:PROPERTIES:\n:ID: a\n:ML_KEEP: rose\n:END:\n* Buy oat milk :home:\n:PROPERTIES:\n:ID: b\n:END:\nTwo cartons.\n"
    in
    { name = name, preamble = parsed.preamble, items = parsed.items }


file : String
file =
    Day.toDay "2026-12-24" "" [ app ]


pageIn : String -> Page
pageIn text =
    Day.pagesOf text |> List.head |> Maybe.withDefault { app | items = [] }


read : Page -> String -> Incoming.Merged
read ours emacs =
    Incoming.merge { millis = 1000, nextId = 10, elsewhere = Set.empty, stillThere = ids emacs, movedTo = Set.empty }
        { base = pageIn file, ours = ours, theirs = pageIn emacs }


ids : String -> Set.Set String
ids text =
    Org.parse 1 text |> .items |> List.map .orgId |> Set.fromList


withoutOatMilk : String
withoutOatMilk =
    String.split "** Buy" file |> List.head |> Maybe.withDefault ""


titles : Incoming.Merged -> List String
titles merged =
    List.map .title merged.page.items


counts : Incoming.Merged -> ( Int, Int, Int )
counts merged =
    ( merged.changed, merged.added, merged.clashes )


edit : String -> String -> String
edit from to =
    String.replace from to file


suite : Test
suite =
    describe "Reading Emacs edits back"
        [ test "an untouched file changes nothing" <|
            \_ -> read app file |> counts |> Expect.equal ( 0, 0, 0 )
        , test "an edited thought is taken, and keeps its number and flower" <|
            \_ ->
                let
                    merged =
                        read app (edit "Water the fern" "Water the big fern")
                in
                ( titles merged, List.map .id merged.page.items, List.map (.keep >> Org.propertyOf "ML_KEEP") merged.page.items )
                    |> Expect.equal ( [ "Water the big fern", "Buy oat milk" ], [ 1, 2 ], [ Just "rose", Nothing ] )
        , test "a headline typed in Emacs joins the page, once" <|
            \_ ->
                let
                    emacs =
                        file ++ "** Call the garden centre\n"

                    first =
                        read app emacs

                    again =
                        read first.page emacs
                in
                ( counts first, counts again, titles again )
                    |> Expect.equal ( ( 0, 1, 0 ), ( 0, 0, 0 ), [ "Water the fern", "Buy oat milk", "Call the garden centre" ] )
        , test "a thought moved in Emacs stays the same thought" <|
            \_ ->
                let
                    parts =
                        String.split "** " file

                    emacs =
                        case parts of
                            [ head, a, b ] ->
                                head ++ "** " ++ b ++ "** " ++ a

                            _ ->
                                file

                    merged =
                        read app emacs
                in
                ( titles merged, List.map .id merged.page.items, counts merged )
                    |> Expect.equal ( [ "Buy oat milk", "Water the fern" ], [ 2, 1 ], ( 0, 0, 0 ) )
        , test "changed in both places keeps both, side by side, without asking" <|
            \_ ->
                let
                    ours =
                        { app | items = List.map (\item -> { item | title = item.title ++ " (here)" }) app.items }

                    merged =
                        read ours (edit "Water the fern" "Water the big fern")
                in
                ( titles merged, List.map .orgId merged.page.items, counts merged )
                    |> Expect.equal
                        ( [ "Water the fern (here)", "Water the big fern", "Buy oat milk (here)" ], [ "a", "a-2", "b" ], ( 0, 1, 0 ) )
        , test "reading the same edit again adds no third version" <|
            \_ ->
                let
                    ours =
                        { app | items = List.map (\item -> { item | title = item.title ++ " (here)" }) app.items }

                    emacs =
                        edit "Water the fern" "Water the big fern"

                    again =
                        read (read ours emacs).page emacs
                in
                ( List.length again.page.items, counts again )
                    |> Expect.equal ( 3, ( 0, 0, 0 ) )
        , test "removed in Emacs is to be dried" <|
            \_ ->
                let
                    merged =
                        read app withoutOatMilk
                in
                ( titles merged, List.map (List.map .title) merged.dried, merged.clashes )
                    |> Expect.equal ( [ "Water the fern" ], [ [ "Buy oat milk" ] ], 0 )
        , test "removed in Emacs but changed here stays" <|
            \_ ->
                let
                    merged =
                        read { app | items = List.map (\item -> { item | title = item.title ++ "!" }) app.items } withoutOatMilk
                in
                ( titles merged, merged.dried, merged.clashes )
                    |> Expect.equal ( [ "Water the fern!", "Buy oat milk!" ], [], 0 )
        , test "moved to another file of the folder is not dried" <|
            \_ ->
                let
                    merged =
                        Incoming.merge { millis = 1000, nextId = 10, elsewhere = Set.empty, stillThere = Set.fromList [ "a", "b" ], movedTo = Set.empty }
                            { base = pageIn file, ours = app, theirs = pageIn withoutOatMilk }
                in
                ( titles merged, merged.dried, merged.clashes )
                    |> Expect.equal ( [ "Water the fern", "Buy oat milk" ], [], 1 )
        , test "a thought whose id was removed in Emacs is not dried" <|
            \_ ->
                let
                    merged =
                        read app (edit ":ID: b\n" "")
                in
                merged.dried |> Expect.equal []
        , test "deleted here stays deleted" <|
            \_ ->
                let
                    merged =
                        read { app | items = List.take 1 app.items } file
                in
                ( titles merged, counts merged )
                    |> Expect.equal ( [ "Water the fern" ], ( 0, 0, 0 ) )
        ]
