module SearchTest exposing (suite)

import Expect
import Fixtures exposing (item, modelWith)
import Model exposing (Model)
import Selection
import Test exposing (Test, describe, test)


searching : String -> Model -> Model
searching text model =
    { model | search = Just text }


{-| Apple, banana, apple pie: matches at 0 and 2.
-}
fruit : Model
fruit =
    modelWith 0 [ item 1 1 "Apple", item 2 1 "Banana", item 3 1 "Apple pie" ]


suite : Test
suite =
    describe "Search in the file"
        [ test "matches the title, ignoring case" <|
            \_ ->
                Selection.matchesText "APPLE" (item 1 1 "apple pie")
                    |> Expect.equal True
        , test "matches the description too" <|
            \_ ->
                let
                    shop =
                        item 1 1 "Shop"

                    withNote =
                        { shop | description = "buy apples" }
                in
                Selection.matchesText "apple" withNote
                    |> Expect.equal True
        , test "the cursor goes to the next match" <|
            \_ ->
                Selection.stepToMatch 1 (searching "apple" fruit)
                    |> .cursor
                    |> Expect.equal 2
        , test "the cursor wraps round to the first match" <|
            \_ ->
                let
                    atLast =
                        { fruit | cursor = 2, search = Just "apple" }
                in
                Selection.stepToMatch 1 atLast
                    |> .cursor
                    |> Expect.equal 0
        , test "the cursor goes back to the previous match, wrapping" <|
            \_ ->
                let
                    atFirst =
                        { fruit | cursor = 0, search = Just "apple" }
                in
                Selection.stepToMatch (-1) atFirst
                    |> .cursor
                    |> Expect.equal 2
        , test "with no search, the cursor stays" <|
            \_ ->
                Selection.stepToMatch 1 { fruit | cursor = 1 }
                    |> .cursor
                    |> Expect.equal 1
        ]
