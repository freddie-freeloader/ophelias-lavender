module Jmap.Client exposing
    ( Fields
    , SetResult
    , Session
    , Stamped
    , Write(..)
    , connect
    , describeError
    , getTasks
    , getTasksByIds
    , inTaskList
    , listIdOf
    , safeId
    , setTasks
    , stubUrl
    )

{-| Talking to a JMAP server about tasks: the session (which names the account
and the API URL), `Task/get` to read the tasks, and `Task/set` to create,
change and destroy them.

@docs stubUrl, Session, connect, inTaskList, listIdOf, safeId, getTasks, getTasksByIds, Write, Fields, setTasks, SetResult, Stamped, describeError

-}

import Dict exposing (Dict)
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


{-| Where to send requests, and which account holds the tasks.
-}
type alias Session =
    { accountId : String
    , apiUrl : String
    , listId : String
    }


{-| The session, set to work on one task list: its tasks are read, and creates go there.
-}
inTaskList : String -> Session -> Session
inTaskList listId session =
    { session | listId = listId }


{-| The JMAP task list of a file, as an id the server accepts: letters and digits
are kept, and every other character becomes `_` and its code point in hex. Two
different file names never give the same id.
-}
listIdOf : String -> String
listIdOf file =
    "list-" ++ safeId file


{-| Any text as an id the server accepts, one that is never the same for two different texts.
-}
safeId : String -> String
safeId text =
    String.concat (List.map escapeChar (String.toList text))


escapeChar : Char -> String
escapeChar char =
    let
        code =
            Char.toCode char
    in
    if code < 128 && Char.isAlphaNum char then
        String.fromChar char

    else
        "_" ++ String.padLeft 6 '0' (toHex code)


toHex : Int -> String
toHex number =
    if number < 16 then
        String.slice number (number + 1) "0123456789abcdef"

    else
        toHex (number // 16) ++ toHex (modBy 16 number)


{-| The properties of a task that the app writes.
-}
type alias Fields =
    { title : String
    , description : String
    , progress : String
    }


{-| One change to the server's tasks. `Create` takes the app's own id for the
new task, which the server echoes back. `Update` and `Destroy` take the
server's id.
-}
type Write
    = Create String Fields
    | Update String Fields
    | Move String (Maybe Fields)
    | Destroy String


{-| A task the server created or changed, with the time it stored.
-}
type alias Stamped =
    { id : String
    , updated : String
    }


{-| What the server did with a `Task/set` request.
-}
type alias SetResult =
    { created : Dict String Stamped
    , updated : Dict String String
    , destroyed : List String
    , refused : Int
    }


{-| Read the session from `<base>/.well-known/jmap`.
-}
connect : String -> Task.Task Http.Error Session
connect base =
    Http.task
        { method = "GET"
        , headers = []
        , url = base ++ "/.well-known/jmap"
        , body = Http.emptyBody
        , resolver = jsonResolver sessionDecoder
        , timeout = Nothing
        }


{-| Read all the tasks of the session's account.
-}
getTasks : Session -> Task.Task Http.Error TaskGet
getTasks session =
    readTasks session
        [ ( "ids", Encode.null )
        , ( "filter", Encode.object [ ( "taskListId", Encode.string session.listId ) ] )
        ]


{-| Read the tasks with these server ids, whatever their list. A file asks for
the tasks it already links to this way, so tasks saved before task lists still sync.
-}
getTasksByIds : Session -> List String -> Task.Task Http.Error TaskGet
getTasksByIds session ids =
    readTasks session [ ( "ids", Encode.list Encode.string ids ) ]


readTasks : Session -> List ( String, Encode.Value ) -> Task.Task Http.Error TaskGet
readTasks session arguments =
    post session.apiUrl
        (request "Task/get" (Encode.object (( "accountId", Encode.string session.accountId ) :: arguments)))
        taskGetResponse


{-| Apply the writes in one `Task/set` request. The caller does not send an empty list.
-}
setTasks : Session -> List Write -> Task.Task Http.Error SetResult
setTasks session writes =
    post session.apiUrl
        (request "Task/set"
            (Encode.object
                ([ ( "accountId", Encode.string session.accountId ) ]
                    ++ setArguments session.listId writes
                )
            )
        )
        setResponse


setArguments : String -> List Write -> List ( String, Encode.Value )
setArguments listId writes =
    [ ( "create", Encode.object (List.filterMap (createEntry listId) writes) )
    , ( "update", Encode.object (List.filterMap updateEntry writes ++ List.filterMap (moveEntry listId) writes) )
    , ( "destroy", Encode.list Encode.string (List.filterMap destroyId writes) )
    ]


createEntry : String -> Write -> Maybe ( String, Encode.Value )
createEntry listId write =
    case write of
        Create clientId fields ->
            Just ( clientId, Encode.object (( "taskListId", Encode.string listId ) :: fieldsList fields) )

        _ ->
            Nothing


updateEntry : Write -> Maybe ( String, Encode.Value )
updateEntry write =
    case write of
        Update id fields ->
            Just ( id, fieldsJson fields )

        _ ->
            Nothing


{-| A move to the current file's list, with the item's fields when they changed too.
-}
moveEntry : String -> Write -> Maybe ( String, Encode.Value )
moveEntry listId write =
    case write of
        Move id fields ->
            Just ( id, Encode.object (( "taskListId", Encode.string listId ) :: (Maybe.map fieldsList fields |> Maybe.withDefault [])) )

        _ ->
            Nothing


destroyId : Write -> Maybe String
destroyId write =
    case write of
        Destroy id ->
            Just id

        _ ->
            Nothing


fieldsJson : Fields -> Encode.Value
fieldsJson fields =
    Encode.object (fieldsList fields)


fieldsList : Fields -> List ( String, Encode.Value )
fieldsList fields =
    [ ( "title", Encode.string fields.title )
    , ( "description", Encode.string fields.description )
    , ( "progress", Encode.string fields.progress )
    ]


{-| A JMAP request with one method call.
-}
request : String -> Encode.Value -> Encode.Value
request method arguments =
    Encode.object
        [ ( "using", Encode.list Encode.string [ "urn:ietf:params:jmap:core", tasksCapability ] )
        , ( "methodCalls"
          , Encode.list identity
                [ Encode.list identity
                    [ Encode.string method
                    , arguments
                    , Encode.string "c1"
                    ]
                ]
          )
        ]


post : String -> Encode.Value -> Decoder a -> Task.Task Http.Error a
post url body decoder =
    Http.task
        { method = "POST"
        , headers = []
        , url = url
        , body = Http.jsonBody body
        , resolver = jsonResolver decoder
        , timeout = Nothing
        }


setResponse : Decoder SetResult
setResponse =
    Decode.field "methodResponses" (Decode.index 0 methodResponse)


methodResponse : Decoder SetResult
methodResponse =
    Decode.index 0 Decode.string
        |> Decode.andThen
            (\name ->
                if name == "Task/set" then
                    Decode.index 1 setArgumentsDecoder

                else
                    Decode.fail ("Expected a Task/set response, got " ++ name)
            )


setArgumentsDecoder : Decoder SetResult
setArgumentsDecoder =
    Decode.map4 SetResult
        (Decode.field "created" (Decode.dict stampedDecoder))
        (Decode.field "updated" (Decode.dict (Decode.field "updated" Decode.string)))
        (Decode.field "destroyed" (Decode.list Decode.string))
        (Decode.map3 (\a b c -> a + b + c)
            (Decode.field "notCreated" (Decode.dict Decode.value |> Decode.map Dict.size))
            (Decode.field "notUpdated" (Decode.dict Decode.value |> Decode.map Dict.size))
            (Decode.field "notDestroyed" (Decode.dict Decode.value |> Decode.map Dict.size))
        )


stampedDecoder : Decoder Stamped
stampedDecoder =
    Decode.map2 Stamped
        (Decode.field "id" Decode.string)
        (Decode.field "updated" Decode.string)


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
    Decode.map2
        (\accountId apiUrl -> { accountId = accountId, apiUrl = apiUrl, listId = "" })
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
