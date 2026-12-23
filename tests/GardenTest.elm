module GardenTest exposing (suite)

import Archive
import Book
import Dict
import Dry
import Expect
import Fixtures exposing (item, modelWith)
import Garden
import Links
import Model exposing (Model)
import Outline exposing (Item)
import Set
import Store exposing (DriedBatch)
import Sync
import Test exposing (Test, describe, test)
import Time


withOrg : Int -> String -> String -> Item
withOrg id orgId title =
    let
        base =
            item id 1 title
    in
    { base | orgId = orgId }


tea : Item
tea =
    withOrg 1 "ml-tea" "tea shelf"


milk : Item
milk =
    withOrg 2 "ml-milk" "buy milk"


{-| Tea links to milk; the shelf and the wand are separate.
-}
linked : Item
linked =
    { tea | description = "[[id:ml-milk][buy milk]] too" }


titlesOf : List (List Item) -> List (List String)
titlesOf groups =
    List.map (List.map .title) groups


suite : Test
suite =
    describe "The garden, drying and the book"
        [ test "a thought keeps the same flower" <|
            \_ ->
                Garden.flowerOf "ml-tea"
                    |> Expect.equal (Garden.flowerOf "ml-tea")
        , test "linked thoughts stand in one group, in page order" <|
            \_ ->
                titlesOf (Garden.clusters [ linked, withOrg 3 "ml-other" "alone", milk ])
                    |> Expect.equal [ [ "tea shelf", "buy milk" ], [ "alone" ] ]
        , test "a pair is the same key whichever way round" <|
            \_ ->
                Garden.pairKey tea milk
                    |> Expect.equal (Garden.pairKey milk tea)
        , test "a linked thought is not suggested" <|
            \_ ->
                let
                    model =
                        settings True Set.empty (modelWith 0 [ linked, milk ])
                in
                Garden.suggest model linked
                    |> Expect.equal Nothing
        , test "a thought sharing words is suggested" <|
            \_ ->
                let
                    model =
                        settings True Set.empty (modelWith 0 [ withOrg 1 "ml-a" "garden flowers today", withOrg 2 "ml-b" "flowers in the garden" ])
                in
                Garden.suggest model (withOrg 1 "ml-a" "garden flowers today")
                    |> Maybe.map .title
                    |> Expect.equal (Just "flowers in the garden")
        , test "a pair set aside with Not now is not suggested again" <|
            \_ ->
                let
                    a =
                        withOrg 1 "ml-a" "garden flowers today"

                    b =
                        withOrg 2 "ml-b" "flowers in the garden"

                    model =
                        settings True (Set.singleton (Garden.pairKey a b)) (modelWith 0 [ a, b ])
                in
                Garden.suggest model a
                    |> Expect.equal Nothing
        , test "suggestions off means none" <|
            \_ ->
                let
                    a =
                        withOrg 1 "ml-a" "garden flowers today"

                    model =
                        settings False Set.empty (modelWith 0 [ a, withOrg 2 "ml-b" "flowers in the garden" ])
                in
                Garden.suggest model a
                    |> Expect.equal Nothing
        , test "drying takes the branch out and keeps it" <|
            \_ ->
                let
                    model =
                        Dry.branch 1 (stamped 1000 (modelWith 0 [ tea, withOrg 3 "ml-sub" "under tea" |> levelled 2, milk ]))
                in
                ( List.map .title model.items, List.map (\batch -> ( batch.driedAt, List.map .title batch.items )) model.dried )
                    |> Expect.equal ( [ "buy milk" ], [ ( 1000, [ "tea shelf", "under tea" ] ) ] )
        , test "two drying times never clash" <|
            \_ ->
                let
                    batch =
                        { driedAt = 5000, folded = False, items = [] }
                in
                Dry.stampFor 1000 [ batch ]
                    |> Expect.equal 5001
        , test "the archive keeps org's ARCHIVE properties" <|
            \_ ->
                let
                    batch =
                        { driedAt = 0, folded = False, items = [ tea ] }

                    text =
                        Archive.text Time.utc "home.org" [ batch ]
                in
                ( String.contains "* TODO tea shelf" text, String.contains ":ARCHIVE_FILE: home.org" text, String.contains ":ARCHIVE_CATEGORY: home" text )
                    |> Expect.equal ( True, True, True )
        , test "a link shows its label in the garden's words" <|
            \_ ->
                Links.display "see [[id:ml-milk][buy milk]]"
                    |> Expect.equal "see buy milk"
        , test "a sync leaves a dried thought's server task alone" <|
            \_ ->
                let
                    links =
                        Dict.fromList [ ( 7, { modified = "", remoteId = Just "task-7", remoteUpdated = "" } ) ]

                    result =
                        Sync.plan { nextId = 8, listId = "list-a", kept = Set.singleton 7 } [] links []
                in
                ( List.isEmpty result.writes, Dict.member 7 result.links )
                    |> Expect.equal ( True, True )
        , test "without the kept set, the same sync would destroy it" <|
            \_ ->
                let
                    links =
                        Dict.fromList [ ( 7, { modified = "", remoteId = Just "task-7", remoteUpdated = "" } ) ]

                    result =
                        Sync.plan { nextId = 8, listId = "list-a", kept = Set.empty } [] links []
                in
                List.isEmpty result.writes
                    |> Expect.equal False
        , test "the book groups by month, newest first" <|
            \_ ->
                let
                    dec =
                        { driedAt = 1798761600000, folded = False, items = [] }

                    jan =
                        { driedAt = 1767225600000, folded = False, items = [] }

                    groups =
                        Book.months Time.utc [ jan, dec ]
                in
                List.map Tuple.first groups
                    |> Expect.equal [ "2027-01", "2026-01" ]
        ]


levelled : Int -> Item -> Item
levelled level it =
    { it | level = level }


settings : Bool -> Set.Set String -> Model -> Model
settings on notNow model =
    { model | suggestOn = on, notNow = notNow }


stamped : Int -> Model -> Model
stamped now model =
    { model | nowMillis = now }
