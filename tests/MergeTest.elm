module MergeTest exposing (suite)

import Dict
import Expect
import Fixtures exposing (item)
import Load
import Outline exposing (Keyword(..))
import Store
import Test exposing (Test, describe, test)


{-| A saved file with two thoughts, ids 1 and 2, and no sync links.
-}
saved : Store.Stored
saved =
    { file = "work.org"
    , savedAt = Nothing
    , items = [ item 1 1 "Existing", item 2 2 "Under it" ]
    , links = Dict.empty
    , preamble = "#+TITLE: Work\n"
    }


suite : Test
suite =
    describe "Adding thoughts to a file"
        [ test "the thoughts go after the file's own, in order" <|
            \_ ->
                Load.mergeInto [ item 7 1 "Moved A", item 8 2 "Moved B" ] saved
                    |> List.map .title
                    |> Expect.equal [ "Existing", "Under it", "Moved A", "Moved B" ]
        , test "the thoughts get new ids after the file's own" <|
            \_ ->
                Load.mergeInto [ item 7 1 "Moved A", item 8 2 "Moved B" ] saved
                    |> List.map .id
                    |> Expect.equal [ 1, 2, 3, 4 ]
        , test "the levels of the moved thoughts are kept" <|
            \_ ->
                Load.mergeInto [ item 7 1 "Moved A", item 8 2 "Moved B" ] saved
                    |> List.map .level
                    |> Expect.equal [ 1, 2, 1, 2 ]
        , test "the moved thoughts keep their state" <|
            \_ ->
                let
                    finished =
                        item 9 1 "Finished"

                    done =
                        { finished | keyword = Done }
                in
                Load.mergeInto [ done ] saved
                    |> List.map .keyword
                    |> Expect.equal [ Todo, Todo, Done ]
        ]
