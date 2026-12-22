module OrgTest exposing (suite)

import Expect
import Json.Decode as Decode
import Org
import Outline exposing (Item)
import Test exposing (Test, describe, test)


item : Int -> Int -> Bool -> String -> Item
item id level done title =
    { id = id, title = title, description = "", done = done, level = level }


withDescription : String -> Item -> Item
withDescription description found =
    { found | description = description }


suite : Test
suite =
    describe "Org"
        [ describe "toOrg"
            [ test "an empty outline is an empty file" <|
                \_ -> Org.toOrg [] |> Expect.equal ""
            , test "writes one headline per item, with its level and state" <|
                \_ ->
                    Org.toOrg
                        [ item 1 1 False "Project"
                        , item 2 2 True "Research"
                        , item 3 3 False "Read paper"
                        , item 4 2 False "Shopping"
                        , item 5 1 True "Alpha"
                        ]
                        |> Expect.equal
                            "* TODO Project\n** DONE Research\n*** TODO Read paper\n** TODO Shopping\n* DONE Alpha\n"
            , test "writes a description as a body line under its headline" <|
                \_ ->
                    Org.toOrg [ withDescription "Call them after lunch" (item 1 1 False "Call Sam") ]
                        |> Expect.equal "* TODO Call Sam\nCall them after lunch\n"
            , test "writes every line of a multi-line description under the headline" <|
                \_ ->
                    Org.toOrg [ withDescription "first line\nsecond line" (item 1 1 False "Notes") ]
                        |> Expect.equal "* TODO Notes\nfirst line\nsecond line\n"
            , test "leaves out the body line when the description is empty" <|
                \_ ->
                    Org.toOrg [ item 1 1 False "Plain" ]
                        |> Expect.equal "* TODO Plain\n"
            ]
        , describe "headlinesDecoder"
            [ test "reads the headline JSON from the glue, with descriptions" <|
                \_ ->
                    Decode.decodeString Org.headlinesDecoder
                        """[{"level":1,"keyword":"DONE","title":"Alpha","description":"first thing","tags":["home"],"done":true},{"level":2,"keyword":null,"title":"Plain","description":"","tags":[],"done":false}]"""
                        |> Expect.equal
                            (Ok
                                [ { level = 1, title = "Alpha", description = "first thing", done = True }
                                , { level = 2, title = "Plain", description = "", done = False }
                                ]
                            )
            ]
        , describe "toItems"
            [ test "gives each headline an id from the given start, and returns the next free id" <|
                \_ ->
                    let
                        headlines =
                            [ { level = 1, title = "Alpha", description = "", done = True }
                            , { level = 2, title = "Beta", description = "details", done = False }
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
                                |> List.filter (\line -> line /= "")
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

        done =
            String.startsWith "DONE " rest

        title =
            String.dropLeft 5 rest
    in
    { level = level, title = title, description = "", done = done }
