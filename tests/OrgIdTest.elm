module OrgIdTest exposing (suite)

import Expect
import Org
import Outline exposing (Item)
import Test exposing (Test, describe, test)


plain : Int -> String -> Item
plain id title =
    { id = id, title = title, description = "", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "", orgId = "" }


setOrgId : String -> Item -> Item
setOrgId orgId found =
    { found | orgId = orgId }


setKeep : String -> Item -> Item
setKeep keep found =
    { found | keep = keep }


suite : Test
suite =
    describe "org ids"
        [ describe "giveIds"
            [ test "gives every item without an id one, made from the time and its number" <|
                \_ ->
                    Outline.giveIds 1000 [ plain 1 "A" ]
                        |> List.map .orgId
                        |> Expect.equal [ "ml-rs-1" ]
            , test "holds the whole of a time today, which is more than 32 bits" <|
                \_ ->
                    Outline.giveIds 1798108000000 [ plain 1 "A" ]
                        |> List.map .orgId
                        |> Expect.equal [ "ml-my1f2scg-1" ]
            , test "keeps an id that is already there" <|
                \_ ->
                    Outline.giveIds 1000 [ setOrgId "ml-old-1" (plain 1 "A") ]
                        |> List.map .orgId
                        |> Expect.equal [ "ml-old-1" ]
            , test "different items get different ids" <|
                \_ ->
                    Outline.giveIds 1000 [ plain 1 "A", plain 2 "B" ]
                        |> List.map .orgId
                        |> Expect.notEqual [ "", "" ]
            ]
        , describe "writing the id"
            [ test "an id goes in a new property drawer, under the headline" <|
                \_ ->
                    Org.toOrg "" [ setOrgId "ml-abc-1" (plain 1 "Call") ]
                        |> Expect.equal "#+TODO: TODO DOING | DONE\n\n* TODO Call\n:PROPERTIES:\n:ID: ml-abc-1\n:END:\n"
            , test "an id goes into a drawer that already exists, after its first line" <|
                \_ ->
                    Org.toOrg ""
                        [ setKeep ":PROPERTIES:\n:CREATED: today\n:END:\n" (setOrgId "ml-abc-1" (plain 1 "Call")) ]
                        |> Expect.equal "#+TODO: TODO DOING | DONE\n\n* TODO Call\n:PROPERTIES:\n:ID: ml-abc-1\n:CREATED: today\n:END:\n"
            , test "an id already in the file is not written twice" <|
                \_ ->
                    Org.toOrg ""
                        [ setKeep ":PROPERTIES:\n:ID: ml-abc-1\n:END:\n" (setOrgId "ml-abc-1" (plain 1 "Call")) ]
                        |> Expect.equal "#+TODO: TODO DOING | DONE\n\n* TODO Call\n:PROPERTIES:\n:ID: ml-abc-1\n:END:\n"
            ]
        , describe "reading the id"
            [ test "the id is read from the drawer and kept in the file" <|
                \_ ->
                    let
                        text =
                            "* TODO Call\n:PROPERTIES:\n:ID: 3f2a-1\n:END:\nNotes\n"

                        parsed =
                            Org.parse 1 text
                    in
                    ( List.map .orgId parsed.items, Org.toOrg parsed.preamble parsed.items )
                        |> Expect.equal ( [ "3f2a-1" ], "#+TODO: TODO DOING | DONE\n\n" ++ text )
            , test "the id survives an edit of the title, and the id line is not part of the title" <|
                \_ ->
                    let
                        parsed =
                            Org.parse 1 "* TODO Call\n:PROPERTIES:\n:ID: 3f2a-1\n:END:\n"

                        renamed =
                            List.map (\found -> { found | title = "Ring" }) parsed.items
                    in
                    ( List.map .title renamed, Org.toOrg parsed.preamble renamed )
                        |> Expect.equal ( [ "Ring" ], "#+TODO: TODO DOING | DONE\n\n* TODO Ring\n:PROPERTIES:\n:ID: 3f2a-1\n:END:\n" )
            ]
        ]
