module FolderRoomTest exposing (suite)

import Expect
import FolderRoom
import Json.Decode as Decode
import Json.Encode as Encode
import Test exposing (Test, describe, test)


state : List ( String, String ) -> Encode.Value
state files =
    Encode.object
        [ ( "supported", Encode.bool True )
        , ( "name", Encode.string "roam" )
        , ( "paused", Encode.bool False )
        , ( "held", Encode.list identity [] )
        , ( "message", Encode.string "" )
        , ( "preview"
          , Encode.list
                (\( path, content ) -> Encode.object [ ( "path", Encode.string path ), ( "text", Encode.string content ) ])
                files
          )
        ]


look : List ( String, String ) -> Maybe FolderRoom.Preview
look files =
    Decode.decodeValue FolderRoom.stateDecoder (state files)
        |> Result.toMaybe
        |> Maybe.andThen .preview


suite : Test
suite =
    describe "Looking through a chosen folder"
        [ test "lists notes first, then earlier days, and says when a file has no id" <|
            \_ ->
                look
                    [ ( "daily/2026-12-22.org", "* A thought\n" )
                    , ( "home.org", ":PROPERTIES:\n:ID: h\n:END:\n#+title: Softer evenings\n" )
                    , ( "loose.org", "no id here\n" )
                    ]
                    |> Expect.equal
                        (Just
                            { found =
                                [ { path = "home.org", title = "Softer evenings", kind = "Note" }
                                , { path = "daily/2026-12-22.org", title = "2026-12-22", kind = "Earlier page" }
                                ]
                            , unlinked = True
                            }
                        )
        ]
