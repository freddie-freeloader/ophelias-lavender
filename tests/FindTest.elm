module FindTest exposing (suite)

{-| `:find` says it is still looking until the files have answered.
-}

import Fixtures exposing (item, modelWith)
import Json.Encode as Encode
import Main
import Model exposing (Model, Msg(..))
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import View


asked : Model
asked =
    let
        model =
            modelWith 0 [ item 1 1 "milk" ]
    in
    { model | results = Just { query = "milk", hits = Nothing } }


answered : Encode.Value -> Model
answered hits =
    Tuple.first (Main.update (SearchResults hits) asked)


suite : Test
suite =
    describe "searching every file"
        [ test "says it is looking while there is no answer yet" <|
            \_ ->
                View.view asked
                    |> Query.fromHtml
                    |> Query.has [ Selector.text "Looking through your files..." ]
        , test "says nothing matches only once the answer is empty" <|
            \_ ->
                View.view (answered (Encode.list identity []))
                    |> Query.fromHtml
                    |> Query.has [ Selector.text "Nothing matches in any file." ]
        , test "puts the results away when the search fails" <|
            \_ ->
                View.view (answered Encode.null)
                    |> Query.fromHtml
                    |> Query.hasNot [ Selector.class "results" ]
        ]
