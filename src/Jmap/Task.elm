module Jmap.Task exposing (Task, TaskGet, taskGetResponse)

{-| Reading JMAP Task/get responses (draft-ietf-jmap-tasks).

Only the parts needed to show a task are decoded. `progress` is kept as the
server's string (for example "needs-action" or "in-process"): turning it into
the app's TODO, DOING and DONE is a separate decision.

@docs Task, TaskGet, taskGetResponse

-}

import Json.Decode as Decode exposing (Decoder)


{-| One task, as the server sent it.
-}
type alias Task =
    { id : String
    , title : String
    , description : String
    , progress : String
    , percentComplete : Maybe Int
    , due : Maybe String
    , updated : String
    , listId : String
    , uid : String
    }


{-| The arguments of a Task/get response.
-}
type alias TaskGet =
    { accountId : String
    , state : String
    , tasks : List Task
    , notFound : List String
    }


{-| Decode a whole JMAP response whose first method response is `Task/get`.
Any other method name is a failure.
-}
taskGetResponse : Decoder TaskGet
taskGetResponse =
    Decode.field "methodResponses" (Decode.index 0 methodResponse)


methodResponse : Decoder TaskGet
methodResponse =
    Decode.index 0 Decode.string
        |> Decode.andThen
            (\name ->
                if name == "Task/get" then
                    Decode.index 1 taskGetArguments

                else
                    Decode.fail ("Expected a Task/get response, got " ++ name)
            )


taskGetArguments : Decoder TaskGet
taskGetArguments =
    Decode.map4 TaskGet
        (Decode.field "accountId" Decode.string)
        (Decode.field "state" Decode.string)
        (Decode.field "list" (Decode.list taskDecoder))
        (Decode.field "notFound" (Decode.list Decode.string))


taskDecoder : Decoder Task
taskDecoder =
    Decode.map2 (<|)
        (Decode.map8 Task
            (Decode.field "id" Decode.string)
            (withDefault "title" "")
            (withDefault "description" "")
            (withDefault "progress" "needs-action")
            (Decode.maybe (Decode.field "percentComplete" Decode.int))
            (Decode.maybe (Decode.field "due" Decode.string))
            (withDefault "updated" "")
            -- `taskListIds` is a set of ids, with one list in it.
            (Decode.oneOf
                [ Decode.field "taskListIds" (Decode.keyValuePairs Decode.bool)
                    |> Decode.map (List.head >> Maybe.map Tuple.first >> Maybe.withDefault "")
                , Decode.succeed ""
                ]
            )
        )
        (withDefault "uid" "")


{-| A string field that the server may leave out.
-}
withDefault : String -> String -> Decoder String
withDefault name fallback =
    Decode.oneOf [ Decode.field name Decode.string, Decode.succeed fallback ]
