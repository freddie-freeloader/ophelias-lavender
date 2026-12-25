module CompleteTest exposing (suite)

{-| The drop-down of thought names that opens at `[[`.
-}

import Buffer
import Complete
import Editor
import Expect
import Fixtures exposing (item, modelWith)
import Main
import Model exposing (Mode(..), Model, Msg(..))
import Test exposing (Test, describe, test)


titles : List String
titles =
    [ "Tea shelf", "Water the fern", "Steam the teapot", "Tea shelf", "See [[cups]]", "" ]


typing : String -> Model
typing text =
    let
        model =
            Editor.addBelow (modelWith 0 [ item 1 1 "Tea shelf", item 2 1 "Teapot" ])
    in
    send (FieldTyped text (String.length text)) model


send : Msg -> Model -> Model
send msg =
    Main.update msg >> Tuple.first


field : Model -> String
field =
    .field >> Buffer.toString


offered : Model -> List String
offered =
    Complete.offer >> Maybe.map .names >> Maybe.withDefault []


suite : Test
suite =
    describe "Completing a link"
        [ test "opens at [[, with names that start with it first, each once" <|
            \_ ->
                Complete.matches "tea" titles |> Expect.equal [ "Tea shelf", "Steam the teapot" ]
        , test "is closed without [[, after ]], and inside a finished link" <|
            \_ ->
                [ "tea", "[[tea]] and", "[[id:ab" ]
                    |> List.map (\text -> Complete.opening (String.length text) text)
                    |> Expect.equal [ Nothing, Nothing, Nothing ]
        , test "finds the name being typed before the caret" <|
            \_ ->
                Complete.opening 10 "See [[tea more" |> Expect.equal (Just { start = 4, query = "tea " })
        , test "offers the thoughts of the page" <|
            \_ -> typing "Sort [[tea" |> offered |> Expect.equal [ "Tea shelf", "Teapot" ]
        , test "Enter writes the chosen name, and does not keep the thought yet" <|
            \_ ->
                let
                    model =
                        typing "Sort [[tea" |> send (KeyPressed "Enter")
                in
                ( field model, Buffer.caret model.field, List.length model.items )
                    |> Expect.equal ( "Sort [[Tea shelf]]", 18, 2 )
        , test "arrows choose" <|
            \_ ->
                typing "[[tea"
                    |> send (KeyPressed "ArrowDown")
                    |> send (KeyPressed "Enter")
                    |> field
                    |> Expect.equal "[[Teapot]]"
        , test "Escape closes the list and stays in the field" <|
            \_ ->
                let
                    model =
                        typing "[[tea" |> send (KeyPressed "Escape")
                in
                ( offered model, field model, model.mode ) |> Expect.equal ( [], "[[tea", Insert )
        , test "a choice can be tapped" <|
            \_ -> typing "[[pot" |> send (PickName "Teapot") |> field |> Expect.equal "[[Teapot]]"
        ]
