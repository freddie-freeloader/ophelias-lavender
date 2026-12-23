module TabIndentTest exposing (suite)

import Actions exposing (maxLevel, minLevel)
import Expect
import Fixtures exposing (item, modelWith, sample)
import Model exposing (Model, Step(..))
import Outline exposing (Item)
import Test exposing (Test, describe, test)


levelOf : Int -> List Item -> Maybe Int
levelOf id items =
    List.filter (\x -> x.id == id) items
        |> List.head
        |> Maybe.map .level


withStep : Step -> Model -> Model
withStep step model =
    { model | tabStep = step }


suite : Test
suite =
    describe "Tab indent cycle"
        [ test "the bounds are levels 1 and 5" <|
            \_ -> ( minLevel, maxLevel ) |> Expect.equal ( 1, 5 )
        , test "indenting goes one level deeper and stays in the increment step" <|
            \_ ->
                -- A2 (id 4) is at level 2 and sits under A1, so it can go deeper.
                let
                    model =
                        Actions.tabIndent (withStep Increment (modelWith 3 sample))
                in
                ( levelOf 4 model.items, model.tabStep ) |> Expect.equal ( Just 3, Increment )
        , test "the press that reaches the deepest level flips the step" <|
            \_ ->
                let
                    model =
                        Actions.tabIndent (withStep Increment (modelWith 1 [ item 1 4 "a", item 2 4 "b" ]))
                in
                ( levelOf 2 model.items, model.tabStep ) |> Expect.equal ( Just 5, Decrement )
        , test "a press that cannot move the task flips the step" <|
            \_ ->
                -- b is already one level under a, so it cannot go deeper.
                let
                    model =
                        Actions.tabIndent (withStep Increment (modelWith 1 [ item 1 1 "a", item 2 2 "b" ]))
                in
                ( levelOf 2 model.items, model.tabStep ) |> Expect.equal ( Just 2, Decrement )
        , test "at the deepest level, Tab only flips the step" <|
            \_ ->
                let
                    model =
                        Actions.tabIndent (withStep Increment (modelWith 0 [ item 1 5 "deep" ]))
                in
                ( levelOf 1 model.items, model.tabStep ) |> Expect.equal ( Just 5, Decrement )
        , test "outdenting goes one level shallower and stays in the decrement step" <|
            \_ ->
                let
                    model =
                        Actions.tabIndent (withStep Decrement (modelWith 2 [ item 1 1 "a", item 2 2 "b", item 3 3 "c" ]))
                in
                ( levelOf 3 model.items, model.tabStep ) |> Expect.equal ( Just 2, Decrement )
        , test "the press that reaches the shallowest level flips the step back" <|
            \_ ->
                let
                    model =
                        Actions.tabIndent (withStep Decrement (modelWith 1 [ item 1 1 "a", item 2 2 "b" ]))
                in
                ( levelOf 2 model.items, model.tabStep ) |> Expect.equal ( Just 1, Increment )
        , test "at the shallowest level, Tab only flips the step" <|
            \_ ->
                let
                    model =
                        Actions.tabIndent (withStep Decrement (modelWith 0 [ item 1 1 "a" ]))
                in
                ( levelOf 1 model.items, model.tabStep ) |> Expect.equal ( Just 1, Increment )
        , test "Tab with nothing in the outline says so" <|
            \_ ->
                (Actions.tabIndent (modelWith 0 [])).status |> Expect.equal "Nothing selected"
        , sequenceSuite
        ]


{-| The levels after each of several Tab presses, starting from the given model.
-}
levelsAfterPresses : Int -> Model -> List ( List Int, Step )
levelsAfterPresses count start =
    List.repeat count ()
        |> List.foldl
            (\_ ( model, seen ) ->
                let
                    next =
                        Actions.tabIndent model
                in
                ( next, seen ++ [ ( List.map .level next.items, next.tabStep ) ] )
            )
            ( start, [] )
        |> Tuple.second


sequenceSuite : Test
sequenceSuite =
    test "a Tab sequence turns around at a task that cannot go deeper" <|
        \_ ->
            levelsAfterPresses 6 (modelWith 1 [ item 1 1 "hello", item 2 2 "alpha", item 3 1 "gamma" ])
                |> Expect.equal
                    [ ( [ 1, 2, 1 ], Decrement )
                    , ( [ 1, 1, 1 ], Increment )
                    , ( [ 1, 2, 1 ], Increment )
                    , ( [ 1, 2, 1 ], Decrement )
                    , ( [ 1, 1, 1 ], Increment )
                    , ( [ 1, 2, 1 ], Increment )
                    ]
