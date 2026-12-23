module OrgTest exposing (suite)

import Expect
import Json.Decode as Decode
import Org
import Outline exposing (Item)
import Test exposing (Test, describe, test)


item : Int -> Int -> Bool -> String -> Item
item id level isDone title =
    { id = id, title = title, description = "", keyword = if isDone then Outline.Done else Outline.Todo, level = level }


withDescription : String -> Item -> Item
withDescription description found =
    { found | description = description }


withKeyword : Outline.Keyword -> Item -> Item
withKeyword keyword found =
    { found | keyword = keyword }


{-| The keyword line that every written file starts with.
-}
header : String
header =
    "#+TODO: TODO DOING | DONE\n\n"


suite : Test
suite =
    describe "Org"
        [ describe "toOrg"
            [ test "an empty outline is just the keyword line" <|
                \_ -> Org.toOrg [] |> Expect.equal header
            , test "writes one headline per item, with its keyword and level" <|
                \_ ->
                    Org.toOrg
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
                    Org.toOrg [ withKeyword Outline.Doing (item 1 1 False "Build") ]
                        |> Expect.equal (header ++ "* DOING Build\n")
            , test "writes a description as a body line under its headline" <|
                \_ ->
                    Org.toOrg [ withDescription "Call them after lunch" (item 1 1 False "Call Sam") ]
                        |> Expect.equal (header ++ "* TODO Call Sam\nCall them after lunch\n")
            , test "writes every line of a multi-line description under the headline" <|
                \_ ->
                    Org.toOrg [ withDescription "first line\nsecond line" (item 1 1 False "Notes") ]
                        |> Expect.equal (header ++ "* TODO Notes\nfirst line\nsecond line\n")
            , test "leaves out the body line when the description is empty" <|
                \_ ->
                    Org.toOrg [ item 1 1 False "Plain" ]
                        |> Expect.equal (header ++ "* TODO Plain\n")
            ]
        , describe "headlinesDecoder"
            [ test "reads the headline JSON from the glue, with descriptions" <|
                \_ ->
                    Decode.decodeString Org.headlinesDecoder
                        """[{"level":1,"keyword":"DONE","title":"Alpha","description":"first thing","tags":["home"]},{"level":2,"keyword":null,"title":"Plain","description":"","tags":[]}]"""
                        |> Expect.equal
                            (Ok
                                [ { level = 1, title = "Alpha", description = "first thing", keyword = Outline.Done }
                                , { level = 2, title = "Plain", description = "", keyword = Outline.Todo }
                                ]
                            )
            , test "reads DOING, and treats other keywords as TODO" <|
                \_ ->
                    Decode.decodeString Org.headlinesDecoder
                        """[{"level":1,"keyword":"DOING","title":"Build","description":"","tags":[]},{"level":1,"keyword":"NEXT","title":"Later","description":"","tags":[]}]"""
                        |> Result.map (List.map .keyword)
                        |> Expect.equal (Ok [ Outline.Doing, Outline.Todo ])
            ]
        , describe "toItems"
            [ test "gives each headline an id from the given start, and returns the next free id" <|
                \_ ->
                    let
                        headlines =
                            [ { level = 1, title = "Alpha", description = "", keyword = Outline.Done }
                            , { level = 2, title = "Beta", description = "details", keyword = Outline.Todo }
                            ]

                        ( items, nextId ) =
                            Org.toItems 10 headlines
                    in
                    Expect.equal ( items, nextId )
                        ( [ item 10 1 True "Alpha", withDescription "details" (item 11 2 False "Beta") ], 12 )
            ]
        , describe "round trip"
            [ test "an outline written and read back keeps titles, descriptions and states" <|
                \_ ->
                    let
                        original =
                            [ item 1 1 False "Project"
                            , withDescription "one line of notes" (item 2 2 True "Research")
                            ]

                        headlines =
                            Org.toOrg original
                                |> String.lines
                                |> List.filter (\line -> line /= "" && not (String.startsWith "#+" line))
                                |> List.foldl readLine []
                                |> List.reverse
                    in
                    Org.toItems 1 headlines
                        |> Tuple.first
                        |> Expect.equal original
            ]
        ]


{-| Read one org line the way the glue does: a headline starts a new entry,
and a body line sets the description of the entry before it. Newest first.
-}
readLine : String -> List Org.Headline -> List Org.Headline
readLine line found =
    case found of
        latest :: earlier ->
            if String.startsWith "*" line then
                headlineOf line :: found

            else
                { latest | description = line } :: earlier

        [] ->
            headlineOf line :: []


headlineOf : String -> Org.Headline
headlineOf line =
    let
        -- The stars come before the first space, so their count is that position.
        level =
            String.indexes " " line
                |> List.head
                |> Maybe.withDefault 0

        rest =
            String.dropLeft (level + 1) line

        word =
            String.words rest
                |> List.head
                |> Maybe.withDefault ""

        title =
            String.dropLeft (String.length word + 1) rest
    in
    { level = level, title = title, description = "", keyword = Outline.keywordFromName word }
