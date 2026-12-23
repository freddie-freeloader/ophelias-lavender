module LoadTest exposing (suite)

import Expect
import Fixtures exposing (modelWith, sample)
import Json.Decode as Decode
import Json.Encode as Encode
import Load
import Model exposing (Filter(..))
import Outline
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Load"
        [ describe "fromStore"
            [ test "restores the saved items, with the next id after them" <|
                \_ ->
                    let
                        saved =
                            """[{"id":3,"title":"Kept","description":"notes","keyword":"DONE","level":1},{"id":7,"title":"Next","description":"","keyword":"TODO","level":2}]"""

                        model =
                            Load.fromStore (decodeJson saved) (modelWith 0 [])
                    in
                    ( List.map .title model.items, model.nextId, model.status )
                        |> Expect.equal ( [ "Kept", "Next" ], 8, "Restored 2 item(s)" )
            , test "an empty store keeps the outline that is already there" <|
                \_ ->
                    (Load.fromStore (decodeJson "[]") (modelWith 0 sample)).items
                        |> Expect.equal sample
            , test "a store that cannot be read says so and keeps the outline" <|
                \_ ->
                    let
                        model =
                            Load.fromStore (decodeJson """{"oops":true}""") (modelWith 0 sample)
                    in
                    ( model.items, model.status ) |> Expect.equal ( sample, "Could not read the saved outline" )
            ]
        , describe "fromOrg"
            [ test "replaces the outline with the headlines, titles and descriptions" <|
                \_ ->
                    let
                        org =
                            """[{"level":1,"title":"Project","description":"the plan","keyword":null},{"level":2,"title":"Step","description":"","keyword":"DONE"}]"""

                        base =
                            modelWith 0 sample

                        model =
                            Load.fromOrg (decodeJson org) { base | filter = Done }
                    in
                    ( model.items, model.nextId, model.filter )
                        |> Expect.equal
                            ( [ { id = 10, title = "Project", description = "the plan", keyword = Outline.Todo, level = 1 }
                              , { id = 11, title = "Step", description = "", keyword = Outline.Done, level = 2 }
                              ]
                            , 12
                            , All
                            )
            , test "a file that cannot be read says so and keeps the outline" <|
                \_ ->
                    let
                        model =
                            Load.fromOrg (decodeJson "42") (modelWith 0 sample)
                    in
                    ( model.items, model.status ) |> Expect.equal ( sample, "Could not read that org file" )
            ]
        ]


decodeJson : String -> Decode.Value
decodeJson text =
    case Decode.decodeString Decode.value text of
        Ok value ->
            value

        Err _ ->
            Encode.null
