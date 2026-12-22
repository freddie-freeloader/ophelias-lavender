module OrgTest exposing (suite)

import Expect
import Json.Decode as Decode
import Org
import Outline exposing (Item)
import Test exposing (Test, describe, test)


item : Int -> Int -> Bool -> String -> Item
item id level done text =
    { id = id, text = text, done = done, level = level }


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
            ]
        , describe "headlinesDecoder"
            [ test "reads the headline JSON from the glue" <|
                \_ ->
                    Decode.decodeString Org.headlinesDecoder
                        """[{"level":1,"keyword":"DONE","title":"Alpha","tags":["home"],"done":true},{"level":2,"keyword":null,"title":"Plain","tags":[],"done":false}]"""
                        |> Expect.equal
                            (Ok
                                [ { level = 1, title = "Alpha", done = True }
                                , { level = 2, title = "Plain", done = False }
                                ]
                            )
            ]
        , describe "toItems"
            [ test "gives each headline an id from the given start, and returns the next free id" <|
                \_ ->
                    let
                        headlines =
                            [ { level = 1, title = "Alpha", done = True }
                            , { level = 2, title = "Beta", done = False }
                            ]

                        ( items, nextId ) =
                            Org.toItems 10 headlines
                    in
                    Expect.equal ( items, nextId )
                        ( [ item 10 1 True "Alpha", item 11 2 False "Beta" ], 12 )
            ]
        ]
