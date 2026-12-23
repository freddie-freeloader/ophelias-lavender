module Jmap.Client exposing (describeError, fetchTasks, stubUrl)

{-| Fetching tasks from a JMAP server: first the session, which names the
account and the API URL, then one `Task/get` call.

@docs fetchTasks, stubUrl, describeError

-}

import Http
import Jmap.Task exposing (TaskGet, taskGetResponse)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Task


{-| The address of `jmap-stub`, the small server in jmap-stub/.
-}
stubUrl : String
stubUrl =
    "http://127.0.0.1:8090"


tasksCapability : String
tasksCapability =
    "urn:ietf:params:jmap:tasks"


type alias Session =
    { accountId : String
    , apiUrl : String
    }


{-| Get the session from `<base>/.well-known/jmap`, then ask for the tasks.
-}
fetchTasks : String -> Task.Task Http.Error TaskGet
fetchTasks base =
    getSession base
        |> Task.andThen taskGet


getSession : String -> Task.Task Http.Error Session
getSession base =
    Http.task
        { method = "GET"
        , headers = []
        , url = base ++ "/.well-known/jmap"
        , body = Http.emptyBody
        , resolver = jsonResolver sessionDecoder
        , timeout = Nothing
        }


taskGet : Session -> Task.Task Http.Error TaskGet
taskGet session =
    Http.task
        { method = "POST"
        , headers = []
        , url = session.apiUrl
        , body = Http.jsonBody (taskGetRequest session.accountId)
        , resolver = jsonResolver taskGetResponse
        , timeout = Nothing
        }


taskGetRequest : String -> Encode.Value
taskGetRequest accountId =
    Encode.object
        [ ( "using", Encode.list Encode.string [ tasksCapability ] )
        , ( "methodCalls"
          , Encode.list identity
                [ Encode.list identity
                    [ Encode.string "Task/get"
                    , Encode.object
                        [ ( "accountId", Encode.string accountId )
                        , ( "ids", Encode.null )
                        ]
                    , Encode.string "c1"
                    ]
                ]
          )
        ]


{-| A short message for a failed request, for the status line.
-}
describeError : Http.Error -> String
describeError error =
    case error of
        Http.BadUrl url ->
            "bad address " ++ url

        Http.Timeout ->
            "timed out"

        Http.NetworkError ->
            "no answer from the server (is jmap-stub running?)"

        Http.BadStatus code ->
            "the server answered " ++ String.fromInt code

        Http.BadBody message ->
            "could not read the answer: " ++ message


sessionDecoder : Decoder Session
sessionDecoder =
    Decode.map2 Session
        (Decode.at [ "primaryAccounts", tasksCapability ] Decode.string)
        (Decode.field "apiUrl" Decode.string)


{-| Read a JSON body with the given decoder. elm/http 2.0 has no built-in JSON
resolver, so this one reads the text and decodes it.
-}
jsonResolver : Decoder a -> Http.Resolver Http.Error a
jsonResolver decoder =
    Http.stringResolver
        (\response ->
            case response of
                Http.GoodStatus_ _ body ->
                    Decode.decodeString decoder body
                        |> Result.mapError (\error -> Http.BadBody (Decode.errorToString error))

                Http.BadUrl_ url ->
                    Err (Http.BadUrl url)

                Http.Timeout_ ->
                    Err Http.Timeout

                Http.NetworkError_ ->
                    Err Http.NetworkError

                Http.BadStatus_ metadata _ ->
                    Err (Http.BadStatus metadata.statusCode)
        )
