module LoadTest exposing (suite)

import Dict
import Expect
import Fixtures exposing (modelWith, sample)
import Json.Decode as Decode
import Json.Encode as Encode
import Load
import Model exposing (Filter(..))
import Outline
import Store
import Test exposing (Test, describe, test)


fromSuite : Test
fromSuite =
    describe "Load"
        [ describe "fromStore"
            [ test "restores the saved items, with the next id after them" <|
                \_ ->
                    let
                        saved =
                            """{"file":"mental-log.org","savedAt":1700000000000,"items":[{"id":3,"title":"Kept","description":"notes","keyword":"DONE","level":1},{"id":7,"title":"Next","description":"","keyword":"TODO","level":2}]}"""

                        model =
                            Load.fromStore (decodeJson saved) (modelWith 0 [])
                    in
                    ( List.map .title model.items, model.nextId, model.status )
                        |> Expect.equal ( [ "Kept", "Next" ], 8, "Restored 2 item(s) from mental-log.org" )
            , test "an empty saved outline empties the outline" <|
                \_ ->
                    (Load.fromStore (decodeJson """{"file":"mental-log.org","savedAt":null,"items":[]}""") (modelWith 0 sample)).items
                        |> Expect.equal []
            , test "a store that cannot be read says so and keeps the outline" <|
                \_ ->
                    let
                        model =
                            Load.fromStore (decodeJson """{"oops":true}""") (modelWith 0 sample)
                    in
                    ( model.items, model.status ) |> Expect.equal ( sample, "Could not read the saved outline" )
            ]
        , describe "fromOrgText"
            [ test "replaces the outline with the headlines, titles and descriptions" <|
                \_ ->
                    let
                        base =
                            modelWith 0 sample

                        model =
                            Load.fromOrgText "* Project\nthe plan\n** DONE Step\n" { base | filter = Done }
                    in
                    ( model.items, model.nextId, model.filter )
                        |> Expect.equal
                            ( [ { id = 10, title = "Project", description = "the plan", keyword = Outline.Note, level = 1, tags = "", keep = "", word = "", orgId = "" }
                              , { id = 11, title = "Step", description = "", keyword = Outline.Done, level = 2, tags = "", keep = "", word = "", orgId = "" }
                              ]
                            , 12
                            , All
                            )
            , test "keeps the text before the first headline as the preamble" <|
                \_ ->
                    (Load.fromOrgText "#+TITLE: Work\n\n* A\n" (modelWith 0 sample)).preamble
                        |> Expect.equal "#+TITLE: Work\n\n"
            , test "forgets the server links of the outline it replaces, so no server task is destroyed" <|
                \_ ->
                    let
                        base =
                            let
                                outline =
                                    modelWith 0 sample
                            in
                            { outline
                                | links = Dict.fromList [ ( 1, { modified = "", remoteId = Just "t1", remoteUpdated = "" } ) ]
                            }
                    in
                    (Load.fromOrgText "* Fresh\n" base).links
                        |> Expect.equal Dict.empty
            ]
        ]


decodeJson : String -> Decode.Value
decodeJson text =
    case Decode.decodeString Decode.value text of
        Ok value ->
            value

        Err _ ->
            Encode.null


savedCopy : Maybe Int -> Store.Stored
savedCopy savedAt =
    { file = "notes.org", savedAt = savedAt, items = [], links = Dict.empty, preamble = "", folded = [], dried = [] }


newerSuite : Test
newerSuite =
    describe "Load.savedIsNewer"
        [ test "a copy saved after the file was changed is newer" <|
            \_ -> Load.savedIsNewer (savedCopy (Just 2000)) 1000 |> Expect.equal True
        , test "a copy saved before the file was changed is older" <|
            \_ -> Load.savedIsNewer (savedCopy (Just 500)) 1000 |> Expect.equal False
        , test "a file with no saved copy is never older than the file" <|
            \_ -> Load.savedIsNewer (savedCopy Nothing) 1000 |> Expect.equal False
        ]


suite : Test
suite =
    describe "load" [ fromSuite, newerSuite, addFileSuite ]


addFileSuite : Test
addFileSuite =
    describe "Load.addFile"
        [ test "adds a name once, in name order" <|
            \_ ->
                Load.addFile "notes.org" [ "mental-log.org", "work.org" ]
                    |> Expect.equal [ "mental-log.org", "notes.org", "work.org" ]
        , test "an existing name is not added twice" <|
            \_ ->
                Load.addFile "notes.org" [ "notes.org" ] |> Expect.equal [ "notes.org" ]
        ]
