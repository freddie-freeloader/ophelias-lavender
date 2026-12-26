module JmapTaskTest exposing (suite)

import Expect
import Jmap.Task exposing (TaskGet, taskGetResponse)
import Json.Decode as Decode
import Test exposing (Test, describe, test)


{-| A Task/get response as a server might send it. Stub data only: no server yet.
-}
stubResponse : String
stubResponse =
    """{
  "methodResponses": [
    [
      "Task/get",
      {
        "accountId": "A13824",
        "state": "n4",
        "list": [
          {
            "id": "t1",
            "title": "Water the plants",
            "description": "the ferns too",
            "progress": "in-process",
            "percentComplete": 40,
            "due": "2026-12-24T09:00:00"
          },
          {
            "id": "t2",
            "title": "Renew passport",
            "progress": "needs-action"
          }
        ],
        "notFound": ["t9"]
      },
      "c1"
    ]
  ]
}"""


decode : String -> Result Decode.Error TaskGet
decode =
    Decode.decodeString taskGetResponse


suite : Test
suite =
    describe "JMAP Task/get"
        [ test "decodes the tasks in the list, with the optional fields" <|
            \_ ->
                decode stubResponse
                    |> Result.map .tasks
                    |> Expect.equal
                        (Ok
                            [ { id = "t1"
                              , title = "Water the plants"
                              , description = "the ferns too"
                              , progress = "in-process"
                              , percentComplete = Just 40
                              , due = Just "2026-12-24T09:00:00"
                              , updated = ""
                              , listId = ""
                              , uid = ""
                              }
                            , { id = "t2"
                              , title = "Renew passport"
                              , description = ""
                              , progress = "needs-action"
                              , percentComplete = Nothing
                              , due = Nothing
                              , updated = ""
                              , listId = ""
                              , uid = ""
                              }
                            ]
                        )
        , test "keeps the account, state and ids the server could not find" <|
            \_ ->
                decode stubResponse
                    |> Result.map (\response -> ( response.accountId, response.state, response.notFound ))
                    |> Expect.equal (Ok ( "A13824", "n4", [ "t9" ] ))
        , test "fails on a response for another method" <|
            \_ ->
                decode """{"methodResponses": [["Task/set", {}, "c1"]]}"""
                    |> Result.map .tasks
                    |> expectFailure
        , test "fails when a task has no id" <|
            \_ ->
                decode """{"methodResponses": [["Task/get", {"accountId": "a", "state": "s", "list": [{"title": "x"}], "notFound": []}, "c1"]]}"""
                    |> Result.map .tasks
                    |> expectFailure
        ]


expectFailure : Result Decode.Error a -> Expect.Expectation
expectFailure result =
    case result of
        Err _ ->
            Expect.pass

        Ok _ ->
            Expect.fail "expected the decoder to fail"
