module LoadJmapTest exposing (suite)

import Expect
import Test
import Fixtures exposing (modelWith, sample)
import Jmap.Task exposing (TaskGet)
import Load
import Outline


response : TaskGet
response =
    { accountId = "A1"
    , state = "n1"
    , tasks =
        [ { id = "t1", title = "Water", description = "", progress = "in-process", percentComplete = Nothing, due = Nothing }
        , { id = "t2", title = "Renew", description = "soon", progress = "needs-action", percentComplete = Nothing, due = Nothing }
        , { id = "t3", title = "File", description = "", progress = "completed", percentComplete = Nothing, due = Nothing }
        ]
    , notFound = [ "t9" ]
    }


suite : Test.Test
suite =
    Test.describe "Load.fromJmap"
        [ Test.test "adds the tasks to the end, with progress mapped to keywords" <|
            \_ ->
                let
                    model =
                        Load.fromJmap response (modelWith 0 sample)
                in
                List.drop (List.length sample) model.items
                    |> List.map (\item -> { id = item.id, title = item.title, keyword = item.keyword, level = item.level })
                    |> Expect.equal
                        [ { id = 10, title = "Water", keyword = Outline.Doing, level = 1 }
                        , { id = 11, title = "Renew", keyword = Outline.Todo, level = 1 }
                        , { id = 12, title = "File", keyword = Outline.Done, level = 1 }
                        ]
        , Test.test "says how many were added and how many were not found" <|
            \_ ->
                Load.fromJmap response (modelWith 0 sample)
                    |> .status
                    |> Expect.equal "Added 3 task(s) from JMAP (1 not found)"
        ]
