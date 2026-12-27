module Jmap.Client exposing
    ( stubUrl, Session, connect, safeId, getTasks, Write(..), Fields, setTasks, SetResult, Stamped, describeError, safeForPassword
    , connectFor, call, answer
    , listNameOf, openTaskList
    )

{-| Talking to a JMAP server about tasks, as kernoid 0.10 answers: the session
(which names the account and the API URL), one task list for each file,
`Task/query` and `Task/get` to read the tasks, and `Task/set` to create, change
and destroy them.

@docs stubUrl, Session, connect, inTaskList, listIdOf, safeId, getTasks, getTasksByIds, Write, Fields, setTasks, SetResult, Stamped, describeError, safeForPassword
@docs connectFor, call, answer

-}

import Dict exposing (Dict)
import Http
import Jmap.Task exposing (TaskGet, taskGetResponse)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Task
import Url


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
    { capability : String
    , accountId : String
    , apiUrl : String
    , listId : String
    , authorization : String
    , maxGet : Int
    , maxSet : Int
    }


{-| The name of a file's task list on the server.
-}
listNameOf : String -> String
listNameOf file =
    if String.endsWith ".org" file then
        String.dropRight 4 file

    else
        file


{-| The session, set to work on the task list of this name: the oldest list that
has it, or a new one.
-}
openTaskList : String -> Session -> Task.Task Http.Error Session
openTaskList name session =
    let
        use id =
            { session | listId = id }
    in
    call session
        [ ( "TaskList/get", [ ( "ids", Encode.null ) ] ) ]
        (answer 0 "TaskList/get" (Decode.field "list" (Decode.list namedList)))
        |> Task.andThen
            (\lists ->
                case List.filter (\( _, listName ) -> listName == name) lists of
                    ( id, _ ) :: _ ->
                        Task.succeed (use id)

                    [] ->
                        call session
                            [ ( "TaskList/set", [ ( "create", Encode.object [ ( "list", Encode.object [ ( "name", Encode.string name ) ] ) ] ) ] ) ]
                            (answer 0 "TaskList/set" (Decode.at [ "created", "list", "id" ] Decode.string))
                            |> Task.map use
            )


namedList : Decoder ( String, String )
namedList =
    Decode.map2 Tuple.pair (Decode.field "id" Decode.string) (Decode.field "name" Decode.string)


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


{-| The properties of a task that the app writes. `due` is left alone when it is
Nothing, and taken away when it is Just Nothing.
-}
type alias Fields =
    { title : String
    , description : String
    , progress : String
    , due : Maybe (Maybe String)
    }


{-| One change to the server's tasks. `Create` takes the app's own id for the
request, which the server echoes back, and the task's `uid`, which the server
lets no second task have. `Update` and `Destroy` take the server's id.
-}
type Write
    = Create String String Fields
    | Update String Fields
    | Move String (Maybe Fields)
    | Destroy String


{-| A task the server created or changed, with the time it stored.
-}
type alias Stamped =
    { id : String
    , updated : String
    }


{-| What the server did with the writes. `updated` maps each changed task to its
new time, or to "" when the server found nothing to change.
-}
type alias SetResult =
    { created : Dict String Stamped
    , updated : Dict String String
    , destroyed : List String
    , refused : Int
    }


{-| Read the session from `<base>/.well-known/jmap`. An `authorization` header,
when there is one, is only sent over https or to this machine, and only to the
server it was set for.
-}
connect : { base : String, authorization : String } -> Task.Task Http.Error Session
connect =
    connectFor tasksCapability


{-| The session for another kind of data, such as mail. An empty `base` is the server
this page came from.
-}
connectFor : String -> { base : String, authorization : String } -> Task.Task Http.Error Session
connectFor capability { base, authorization } =
    if authorization /= "" && not (safeForPassword base) then
        Task.fail (Http.BadUrl unsafe)

    else
        Http.task
            { method = "GET"
            , headers = headersFor authorization
            , url = base ++ "/.well-known/jmap"
            , body = Http.emptyBody
            , resolver = jsonResolver (sessionDecoder capability)
            , timeout = Nothing
            }
            |> Task.andThen
                (\session ->
                    if authorization /= "" && not (sameServer base session.apiUrl) then
                        Task.fail (Http.BadUrl unsafe)

                    else
                        Task.succeed { session | authorization = authorization }
                )


unsafe : String
unsafe =
    "a password is only sent over https, or to this machine"


headersFor : String -> List Http.Header
headersFor authorization =
    if authorization == "" then
        []

    else
        [ Http.header "Authorization" authorization ]


{-| Whether a password may be sent to this address: over https, or to this machine.
-}
safeForPassword : String -> Bool
safeForPassword address =
    case Url.fromString address of
        Just url ->
            url.protocol
                == Url.Https
                || (url.host == "127.0.0.1")
                || (url.host == "localhost")
                -- Browsers keep every name under .localhost on this machine.
                || String.endsWith ".localhost" url.host

        Nothing ->
            False


sameServer : String -> String -> Bool
sameServer one other =
    let
        origin =
            Url.fromString >> Maybe.map (\url -> ( url.protocol, url.host, url.port_ ))
    in
    origin one /= Nothing && origin one == origin other


{-| Read the tasks of the session's list, and those with these server ids,
whatever their list. A file asks for the tasks it already links to this way.
-}
getTasks : Session -> List String -> Task.Task Http.Error TaskGet
getTasks session linkedIds =
    queryIds session ( "inTaskList", session.listId )
        |> Task.andThen
            (\listed ->
                getByIds session
                    (listed ++ List.filter (\id -> not (List.member id listed)) linkedIds)
            )


queryIds : Session -> ( String, String ) -> Task.Task Http.Error (List String)
queryIds session ( condition, value ) =
    call session
        [ ( "Task/query", [ ( "filter", Encode.object [ ( condition, Encode.string value ) ] ) ] ) ]
        (answer 0 "Task/query" (Decode.field "ids" (Decode.list Decode.string)))


getByIds : Session -> List String -> Task.Task Http.Error TaskGet
getByIds session ids =
    let
        get some =
            post session
                (request session [ ( "Task/get", withAccount session [ ( "ids", Encode.list Encode.string some ) ] ) ])
                taskGetResponse
    in
    case chunks session.maxGet ids of
        [] ->
            get []

        first :: rest ->
            List.foldl
                (\some done ->
                    Task.map2 (\all more -> { all | tasks = all.tasks ++ more.tasks, notFound = all.notFound ++ more.notFound }) done (get some)
                )
                (get first)
                rest


{-| A list in pieces no longer than `size`.
-}
chunks : Int -> List a -> List (List a)
chunks size list =
    if List.isEmpty list then
        []

    else
        List.take (max 1 size) list :: chunks size (List.drop (max 1 size) list)


{-| Apply the writes. The caller does not send an empty list.

Tasks are destroyed first, so that their `uid` is free for a task made again. A
create the server refuses because its `uid` is taken was sent before, and its
answer lost: that task is changed instead.

-}
setTasks : Session -> List Write -> Task.Task Http.Error SetResult
setTasks session writes =
    let
        entries write =
            List.filterMap write writes

        destroys =
            entries destroyId
                |> chunks session.maxSet
                |> List.map (\ids -> [ ( "destroy", Encode.list Encode.string ids ) ])

        changes =
            List.map (Tuple.pair "create") (entries (createEntry session.listId))
                ++ List.map (Tuple.pair "update") (entries updateEntry ++ entries (moveEntry session.listId))

        of_ kind some =
            ( kind, Encode.object (List.filter (Tuple.first >> (==) kind) some |> List.map Tuple.second) )

        sets =
            destroys
                ++ List.map (\some -> [ of_ "create" some, of_ "update" some ]) (chunks session.maxSet changes)

        -- One request for each, in order.
        send arguments done =
            Task.map2 (++) done (call session [ ( "Task/set", arguments ) ] (setAnswers 1))
    in
    List.foldl send (Task.succeed []) sets
        |> Task.andThen
            (\answers ->
                List.foldl (\clientId done -> Task.andThen (adopt session writes clientId) done)
                    (Task.succeed (combine answers))
                    (List.concatMap .taken answers)
            )


{-| The task with a refused create's `uid` gets the create's fields, and counts as created.
-}
adopt : Session -> List Write -> String -> SetResult -> Task.Task Http.Error SetResult
adopt session writes clientId result =
    let
        refusedCreate write =
            case write of
                Create key uid fields ->
                    if key == clientId then
                        Just ( uid, fields )

                    else
                        Nothing

                _ ->
                    Nothing
    in
    case List.head (List.filterMap refusedCreate writes) of
        Nothing ->
            Task.succeed result

        Just ( uid, fields ) ->
            queryIds session ( "uid", uid )
                |> Task.andThen
                    (\found ->
                        case found of
                            id :: _ ->
                                call session
                                    [ ( "Task/set", [ ( "update", Encode.object [ ( id, taskFields session.listId fields ) ] ) ] ) ]
                                    (setAnswers 1)
                                    |> Task.andThen (\_ -> getByIds session [ id ])
                                    |> Task.map
                                        (\got ->
                                            case got.tasks of
                                                task :: _ ->
                                                    { result
                                                        | created = Dict.insert clientId { id = id, updated = task.updated } result.created
                                                        , refused = result.refused - 1
                                                    }

                                                [] ->
                                                    result
                                        )

                            [] ->
                                Task.succeed result
                    )


createEntry : String -> Write -> Maybe ( String, Encode.Value )
createEntry listId write =
    case write of
        Create clientId uid fields ->
            Just ( clientId, Encode.object (( "uid", Encode.string uid ) :: inList listId :: fieldsList fields) )

        _ ->
            Nothing


updateEntry : Write -> Maybe ( String, Encode.Value )
updateEntry write =
    case write of
        Update id fields ->
            Just ( id, Encode.object (fieldsList fields) )

        _ ->
            Nothing


{-| A move to the current file's list, with the item's fields when they changed too.
-}
moveEntry : String -> Write -> Maybe ( String, Encode.Value )
moveEntry listId write =
    case write of
        Move id (Just fields) ->
            Just ( id, taskFields listId fields )

        Move id Nothing ->
            Just ( id, Encode.object [ inList listId ] )

        _ ->
            Nothing


destroyId : Write -> Maybe String
destroyId write =
    case write of
        Destroy id ->
            Just id

        _ ->
            Nothing


inList : String -> ( String, Encode.Value )
inList listId =
    ( "taskListIds", Encode.object [ ( listId, Encode.bool True ) ] )


taskFields : String -> Fields -> Encode.Value
taskFields listId fields =
    Encode.object (inList listId :: fieldsList fields)


fieldsList : Fields -> List ( String, Encode.Value )
fieldsList fields =
    [ ( "title", Encode.string fields.title )
    , ( "description", Encode.string fields.description )
    , ( "progress", Encode.string fields.progress )
    ]
        ++ (case fields.due of
                Just due ->
                    [ ( "due", Maybe.withDefault Encode.null (Maybe.map Encode.string due) ) ]

                Nothing ->
                    []
           )


withAccount : Session -> List ( String, Encode.Value ) -> Encode.Value
withAccount session arguments =
    Encode.object (( "accountId", Encode.string session.accountId ) :: arguments)


{-| A JMAP request. Each method call is numbered, from 0.
-}
request : Session -> List ( String, Encode.Value ) -> Encode.Value
request session methods =
    Encode.object
        [ ( "using", Encode.list Encode.string [ "urn:ietf:params:jmap:core", session.capability ] )
        , ( "methodCalls"
          , Encode.list identity
                (List.indexedMap
                    (\index ( method, arguments ) ->
                        Encode.list identity [ Encode.string method, arguments, Encode.string (String.fromInt index) ]
                    )
                    methods
                )
          )
        ]


{-| Send method calls, each with the account they are for.
-}
call : Session -> List ( String, List ( String, Encode.Value ) ) -> Decoder a -> Task.Task Http.Error a
call session methods decoder =
    post session
        (request session (List.map (Tuple.mapSecond (withAccount session)) methods))
        decoder


post : Session -> Encode.Value -> Decoder a -> Task.Task Http.Error a
post session body decoder =
    Http.task
        { method = "POST"
        , headers = headersFor session.authorization
        , url = session.apiUrl
        , body = Http.jsonBody body
        , resolver = jsonResolver decoder
        , timeout = Nothing
        }


{-| The arguments of the answer at this place, which must be to this method.
-}
answer : Int -> String -> Decoder a -> Decoder a
answer index method decoder =
    Decode.field "methodResponses"
        (Decode.index index
            (Decode.index 0 Decode.string
                |> Decode.andThen
                    (\name ->
                        if name == method then
                            Decode.index 1 decoder

                        else
                            Decode.fail ("Expected a " ++ method ++ " response, got " ++ name)
                    )
            )
        )


{-| One `Task/set` answer. `taken` holds the creates refused for their `uid`.
-}
type alias SetAnswer =
    { created : Dict String Stamped
    , updated : Dict String String
    , destroyed : List String
    , refused : Int
    , taken : List String
    }


setAnswers : Int -> Decoder (List SetAnswer)
setAnswers count =
    List.foldr (\index rest -> Decode.map2 (::) (answer index "Task/set" setAnswer) rest)
        (Decode.succeed [])
        (List.range 0 (count - 1))


setAnswer : Decoder SetAnswer
setAnswer =
    Decode.map5 SetAnswer
        (orEmpty "created" (Decode.dict stampedDecoder) Dict.empty)
        (orEmpty "updated"
            (Decode.dict
                (Decode.oneOf [ Decode.field "updated" Decode.string, Decode.succeed "" ])
            )
            Dict.empty
        )
        (orEmpty "destroyed" (Decode.list Decode.string) [])
        (Decode.map3 (\a b c -> a + b + c)
            (countOf "notCreated")
            (countOf "notUpdated")
            (countOf "notDestroyed")
        )
        (orEmpty "notCreated" (Decode.dict uidTaken) Dict.empty
            |> Decode.map (Dict.filter (\_ taken -> taken) >> Dict.keys)
        )


uidTaken : Decoder Bool
uidTaken =
    Decode.oneOf
        [ Decode.field "properties" (Decode.list Decode.string) |> Decode.map (List.member "uid")
        , Decode.succeed False
        ]


{-| A part of a set answer, which a server may leave out or send as null.
-}
orEmpty : String -> Decoder a -> a -> Decoder a
orEmpty name decoder empty =
    Decode.oneOf [ Decode.field name (Decode.nullable decoder), Decode.succeed Nothing ]
        |> Decode.map (Maybe.withDefault empty)


countOf : String -> Decoder Int
countOf name =
    orEmpty name (Decode.dict Decode.value |> Decode.map Dict.size) 0


combine : List SetAnswer -> SetResult
combine answers =
    List.foldl
        (\next result ->
            { created = Dict.union next.created result.created
            , updated = Dict.union next.updated result.updated
            , destroyed = result.destroyed ++ next.destroyed
            , refused = result.refused + next.refused
            }
        )
        { created = Dict.empty, updated = Dict.empty, destroyed = [], refused = 0 }
        answers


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
            if url == unsafe then
                unsafe

            else
                "bad address " ++ url

        Http.Timeout ->
            "timed out"

        Http.NetworkError ->
            "no answer from the server (is it running?)"

        Http.BadStatus 401 ->
            "the server did not accept the mail address and password"

        Http.BadStatus code ->
            "the server answered " ++ String.fromInt code

        Http.BadBody message ->
            "could not read the answer: " ++ message


sessionDecoder : String -> Decoder Session
sessionDecoder capability =
    let
        limit name =
            Decode.oneOf
                [ Decode.at [ "capabilities", "urn:ietf:params:jmap:core", name ] Decode.int
                , Decode.succeed 500
                ]
    in
    Decode.map4
        (\accountId apiUrl maxGet maxSet ->
            { capability = capability, accountId = accountId, apiUrl = apiUrl, listId = "", authorization = "", maxGet = maxGet, maxSet = maxSet }
        )
        (Decode.at [ "primaryAccounts", capability ] Decode.string)
        (Decode.field "apiUrl" Decode.string)
        (limit "maxObjectsInGet")
        (limit "maxObjectsInSet")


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
