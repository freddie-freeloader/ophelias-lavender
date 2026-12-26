module MergeTest exposing (suite)

import Commands
import Dict
import Expect
import Fixtures exposing (item, modelWith)
import Load
import Model exposing (Model)
import Outline exposing (Keyword(..))
import Store
import Test exposing (Test, describe, test)


{-| A saved file with two thoughts, ids 1 and 2, and no sync links.
-}
saved : Store.Stored
saved =
    { file = "work.org"
    , savedAt = Nothing
    , items = [ item 1 1 "Existing", item 2 2 "Under it" ]
    , links = Dict.empty
    , preamble = "#+TITLE: Work\n"
    , folded = []
    , dried = []
    }


suite : Test
suite =
    describe "Adding thoughts to a file"
        [ test "the thoughts go after the file's own, in order" <|
            \_ ->
                Load.mergeInto [ item 7 1 "Moved A", item 8 2 "Moved B" ] saved
                    |> List.map .title
                    |> Expect.equal [ "Existing", "Under it", "Moved A", "Moved B" ]
        , test "the thoughts get new ids after the file's own" <|
            \_ ->
                Load.mergeInto [ item 7 1 "Moved A", item 8 2 "Moved B" ] saved
                    |> List.map .id
                    |> Expect.equal [ 1, 2, 3, 4 ]
        , test "the levels of the moved thoughts are kept" <|
            \_ ->
                Load.mergeInto [ item 7 1 "Moved A", item 8 2 "Moved B" ] saved
                    |> List.map .level
                    |> Expect.equal [ 1, 2, 1, 2 ]
        , test "the moved thoughts keep their state" <|
            \_ ->
                let
                    finished =
                        item 9 1 "Finished"

                    done =
                        { finished | keyword = Done }
                in
                Load.mergeInto [ done ] saved
                    |> List.map .keyword
                    |> Expect.equal [ Todo, Todo, Done ]
        , test "an added thought keeps its server task, and a deleted one is still destroyed" <|
            \_ ->
                let
                    task name =
                        { modified = "", remoteId = Just name, remoteUpdated = "" }

                    from =
                        { page | links = Dict.fromList [ ( 5, task "kept" ), ( 6, task "deleted" ) ] }

                    merged =
                        Load.mergeInto from.items saved
                in
                Load.appendedLinks merged (Load.mergeDried from.dried merged saved) saved from
                    |> Tuple.second
                    |> Dict.toList
                    |> List.map (Tuple.mapSecond .remoteId)
                    |> Expect.equal [ ( -1, Just "deleted" ), ( 3, Just "kept" ) ]
        , appendSuite
        ]


{-| A page with one thought, named as a page is named by its first thought.
-}
page : Model
page =
    let
        base =
            modelWith 0 [ item 5 1 "Page thought" ]
    in
    { base | fileName = "2026-12-23 thoughts.org", capturing = True }


appendSuite : Test
appendSuite =
    describe "Appending a page to a file, and taking it back"
        [ test ":append names the file" <|
            \_ ->
                Commands.parse "append groceries"
                    |> Expect.equal (Commands.Append "groceries")
        , test "a bare :append names no file" <|
            \_ ->
                Commands.parse "append"
                    |> Expect.equal (Commands.Append "")
        , test ":keep names the new file" <|
            \_ ->
                Commands.parse "keep ideas"
                    |> Expect.equal (Commands.Keep "ideas")
        , test ":rename names the new name" <|
            \_ ->
                Commands.parse "rename shopping"
                    |> Expect.equal (Commands.Rename "shopping")
        , test ":delete asks for the file" <|
            \_ ->
                Commands.parse "delete"
                    |> Expect.equal Commands.Delete
        , test "taking back an append puts the page back as it was" <|
            \_ ->
                let
                    record =
                        Load.appendedFrom saved page

                    restored =
                        Load.takeBack record { page | fileName = "work.org", appended = Just record }
                in
                { fileName = restored.fileName, titles = List.map .title restored.items, capturing = restored.capturing, stillAppended = restored.appended /= Nothing }
                    |> Expect.equal { fileName = "2026-12-23 thoughts.org", titles = [ "Page thought" ], capturing = True, stillAppended = False }
        , test "the record keeps the file as it was before the append" <|
            \_ ->
                let
                    record =
                        Load.appendedFrom saved page
                in
                { target = record.target, titles = List.map .title record.targetItems }
                    |> Expect.equal { target = "work.org", titles = [ "Existing", "Under it" ] }
        ]
