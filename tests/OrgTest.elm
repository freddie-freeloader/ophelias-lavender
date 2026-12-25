module OrgTest exposing (suite)

import Expect
import Org
import Outline exposing (Item)
import Test exposing (Test, describe, test)


item : Int -> Int -> Bool -> String -> Item
item id level isDone title =
    { id = id
    , title = title
    , description = ""
    , keyword =
        if isDone then
            Outline.Done

        else
            Outline.Todo
    , level = level
    , tags = ""
    , keep = ""
    , word = ""
    , orgId = ""
    }


withDescription : String -> Item -> Item
withDescription description found =
    { found | description = description }


withTags : String -> Item -> Item
withTags tags found =
    { found | tags = tags }


withKeyword : Outline.Keyword -> Item -> Item
withKeyword keyword found =
    { found | keyword = keyword }


{-| The keyword line that every written file starts with.
-}
header : String
header =
    "#+TODO: TODO DOING | DONE\n\n"


{-| A file that uses everything the app does not show: a preamble with its own
`#+TODO` line that names an extra keyword, tags, a planning date, a property
drawer, an unknown keyword, a description and a second description.
-}
fixture : String
fixture =
    String.join "\n"
        [ "#+TITLE: Work"
        , "#+TODO: TODO DOING WAITING | DONE"
        , ""
        , "* TODO Project :work:home:"
        , "SCHEDULED: <2026-01-05 Mon>"
        , ":PROPERTIES:"
        , ":ID: 3f2a-1"
        , ":END:"
        , "Some notes"
        , "second line"
        , "** WAITING Ask Sam"
        , "** DOING Build"
        , "** DONE Alpha"
        , "Body of alpha"
        , ""
        ]


suite : Test
suite =
    describe "Org"
        [ describe "toOrg"
            [ test "an empty outline is just the keyword line" <|
                \_ -> Org.toOrg "" [] |> Expect.equal header
            , test "writes one headline per item, with its keyword and level" <|
                \_ ->
                    Org.toOrg ""
                        [ item 1 1 False "Project"
                        , item 2 2 True "Research"
                        , item 3 3 False "Read paper"
                        , item 4 2 False "Shopping"
                        , item 5 1 True "Alpha"
                        ]
                        |> Expect.equal
                            (header ++ "* TODO Project\n** DONE Research\n*** TODO Read paper\n** TODO Shopping\n* DONE Alpha\n")
            , test "writes DOING as its own keyword" <|
                \_ ->
                    Org.toOrg "" [ withKeyword Outline.Doing (item 1 1 False "Build") ]
                        |> Expect.equal (header ++ "* DOING Build\n")
            , test "writes a description as a body line under its headline" <|
                \_ ->
                    Org.toOrg "" [ withDescription "Call them after lunch" (item 1 1 False "Call Sam") ]
                        |> Expect.equal (header ++ "* TODO Call Sam\nCall them after lunch\n")
            , test "writes every line of a multi-line description under the headline" <|
                \_ ->
                    Org.toOrg "" [ withDescription "first line\nsecond line" (item 1 1 False "Notes") ]
                        |> Expect.equal (header ++ "* TODO Notes\nfirst line\nsecond line\n")
            , test "leaves out the body line when the description is empty" <|
                \_ ->
                    Org.toOrg "" [ item 1 1 False "Plain" ]
                        |> Expect.equal (header ++ "* TODO Plain\n")
            , test "writes the tags of a headline after its title" <|
                \_ ->
                    Org.toOrg "" [ withTags "work:home" (item 1 1 False "Errands") ]
                        |> Expect.equal (header ++ "* TODO Errands :work:home:\n")
            , test "keeps the file's own #+TODO line, and puts none in front of it" <|
                \_ ->
                    Org.toOrg "#+TITLE: Work\n#+TODO: TODO WAITING | DONE\n\n" [ item 1 1 False "Call" ]
                        |> Expect.equal "#+TITLE: Work\n#+TODO: TODO WAITING | DONE\n\n* TODO Call\n"
            , test "puts the #+TODO line in front of a preamble that has none" <|
                \_ ->
                    Org.toOrg "#+TITLE: Work\n\n" [ item 1 1 False "Call" ]
                        |> Expect.equal (header ++ "#+TITLE: Work\n\n* TODO Call\n")
            ]
        , describe "parse"
            [ test "reads each headline with its level, keyword, title and description" <|
                \_ ->
                    let
                        parsed =
                            Org.parse 1 "* DONE Alpha\nfirst thing\n** Plain\n"
                    in
                    parsed.items
                        |> Expect.equal
                            [ { id = 1, title = "Alpha", description = "first thing", keyword = Outline.Done, level = 1, tags = "", keep = "", word = "", orgId = "" }
                            , { id = 2, title = "Plain", description = "", keyword = Outline.Note, level = 2, tags = "", keep = "", word = "", orgId = "" }
                            ]
            , test "gives the ids from the first one, and returns the next free id" <|
                \_ ->
                    let
                        parsed =
                            Org.parse 10 "* A\n* B\n"
                    in
                    ( List.map .id parsed.items, parsed.nextId )
                        |> Expect.equal ( [ 10, 11 ], 12 )
            , test "a headline with no keyword reads as a note" <|
                \_ ->
                    Org.parse 1 "* Plain title\n"
                        |> .items
                        |> List.map .keyword
                        |> Expect.equal [ Outline.Note ]
            , test "a note is written without a keyword and reads back as a note" <|
                \_ ->
                    let
                        parsed =
                            Org.parse 1 "* Plain title\n"

                        written =
                            Org.toOrg parsed.preamble parsed.items
                    in
                    ( written, (Org.parse 1 written).items |> List.map .keyword )
                        |> Expect.equal ( header ++ "* Plain title\n", [ Outline.Note ] )
            , test "a word in a title is not taken for a keyword unless the file declares it" <|
                \_ ->
                    Org.parse 1 "* API design\n"
                        |> .items
                        |> List.map .title
                        |> Expect.equal [ "API design" ]
            , test "an unknown keyword the file declares is kept as written" <|
                \_ ->
                    Org.parse 1 "#+TODO: TODO WAITING | DONE\n* WAITING Ask\n"
                        |> .items
                        |> Expect.equal [ { id = 1, title = "Ask", description = "", keyword = Outline.Todo, level = 1, tags = "", keep = "", word = "WAITING", orgId = "" } ]
            , test "tags are read apart from the title" <|
                \_ ->
                    Org.parse 1 "* TODO Errands :work:home:\n"
                        |> .items
                        |> List.map (\found -> ( found.title, found.tags ))
                        |> Expect.equal [ ( "Errands", "work:home" ) ]
            , test "planning dates and property drawers are kept, not shown as description" <|
                \_ ->
                    Org.parse 1 "* TODO Project\nSCHEDULED: <2026-01-05 Mon>\n:PROPERTIES:\n:ID: 3f2a\n:END:\nNotes\n"
                        |> .items
                        |> List.map (\found -> ( found.description, found.keep ))
                        |> Expect.equal [ ( "Notes", "SCHEDULED: <2026-01-05 Mon>\n:PROPERTIES:\n:ID: 3f2a\n:END:\n" ) ]
            , test "text before the first headline is the preamble" <|
                \_ ->
                    Org.parse 1 "#+TITLE: Work\n\n* TODO A\n"
                        |> .preamble
                        |> Expect.equal "#+TITLE: Work\n\n"
            ]
        , describe "round trip"
            [ test "a file with everything the app does not show comes back exactly" <|
                \_ ->
                    let
                        parsed =
                            Org.parse 1 fixture
                    in
                    Org.toOrg parsed.preamble parsed.items
                        |> Expect.equal fixture
            , test "reading the same file twice gives the same items" <|
                \_ ->
                    Org.parse 1 fixture
                        |> .items
                        |> Expect.equal (Org.parse 1 (Org.toOrg (Org.parse 1 fixture).preamble (Org.parse 1 fixture).items) |> .items)
            , test "editing one task leaves the others as they were" <|
                \_ ->
                    let
                        parsed =
                            Org.parse 1 fixture

                        edited =
                            List.map
                                (\found ->
                                    if found.title == "Build" then
                                        { found | title = "Built" }

                                    else
                                        found
                                )
                                parsed.items
                    in
                    Org.toOrg parsed.preamble edited
                        |> Expect.equal (String.replace "** DOING Build" "** DOING Built" fixture)
            , test "a note stays without a keyword when it is saved" <|
                \_ ->
                    let
                        parsed =
                            Org.parse 1 "* Plain\n"
                    in
                    Org.toOrg parsed.preamble parsed.items
                        |> Expect.equal (header ++ "* Plain\n")
            ]
        ]
