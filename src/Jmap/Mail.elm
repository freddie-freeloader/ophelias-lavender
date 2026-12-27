module Jmap.Mail exposing (Mail, Letter, connect, search, read, isLinkable, Folder, folders, page, pageSize, open, matching, understood)

{-| Looking in your mail over JMAP (RFC 8621), to read only (OML0101, OML0103).

@docs Mail, Letter, connect, search, read, isLinkable, Folder, folders, page, pageSize, open, matching, understood

-}

import Http
import Jmap.Client as Client exposing (Session)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Task exposing (Task)


{-| A mail as it stands in a list. `messageId` is the lasting name a link uses.
-}
type alias Mail =
    { id : String
    , messageId : String
    , subject : String
    , from : String
    , to : String
    , day : String
    }


{-| A mail opened: its words, and whether they are all there.
-}
type alias Letter =
    { mail : Mail
    , words : String
    , whole : Bool
    }


capability : String
capability =
    "urn:ietf:params:jmap:mail"


{-| Mail comes from the server this page came from, which can offer a Maildir. If
that one has none, it comes from the task server.
-}
connect : { base : String, authorization : String } -> Task Http.Error Session
connect taskServer =
    Client.connectFor capability { base = "", authorization = "" }
        |> Task.onError (\_ -> Client.connectFor capability taskServer)


{-| The newest mails that fit what was typed.
-}
search : String -> Session -> Task Http.Error (List Mail)
search words session =
    matching (understood words |> Maybe.withDefault (textFilter words)) 12 session
        |> Task.map (List.filter isLinkable)


{-| The newest mails that fit a filter, as many as this.
-}
matching : Encode.Value -> Int -> Session -> Task Http.Error (List Mail)
matching filter limit session =
    ids session filter 0 limit
        |> Task.andThen (\found -> inOrder .id found (get session found [] mail))


textFilter : String -> Encode.Value
textFilter words =
    Encode.object [ ( "text", Encode.string words ) ]


{-| A search as mu4e writes it, as a JMAP filter. It knows words, `from:`, `to:` and
`subject:`, which must all fit. Nothing for a search that says more than that.
-}
understood : String -> Maybe Encode.Value
understood query =
    let
        term ( quoted, word ) =
            case String.split ":" word of
                [ plain ] ->
                    if not quoted && List.member (String.toLower plain) [ "or", "not", "xor" ] then
                        Nothing

                    else
                        value "text" plain

                field :: rest ->
                    case String.toLower field of
                        "from" ->
                            value "from" (String.join ":" rest)

                        "to" ->
                            value "to" (String.join ":" rest)

                        "subject" ->
                            value "subject" (String.join ":" rest)

                        _ ->
                            Nothing

                [] ->
                    Nothing

        -- `clinic*` finds what begins like that, and so do the letters alone.
        value name raw =
            let
                bare =
                    if String.endsWith "*" raw then
                        String.dropRight 1 raw

                    else
                        raw
            in
            if bare == "" || String.any (\c -> String.contains (String.fromChar c) "()*/\\") bare then
                Nothing

            else
                Just (Encode.object [ ( name, Encode.string bare ) ])

        terms =
            List.filter (\( quoted, word ) -> quoted || String.toLower word /= "and") (tokens query)
                |> List.map term
    in
    if List.isEmpty terms || List.member Nothing terms then
        Nothing

    else
        case List.filterMap identity terms of
            [ one ] ->
                Just one

            all ->
                Just (Encode.object [ ( "operator", Encode.string "AND" ), ( "conditions", Encode.list identity all ) ])


{-| The words of a search, and whether one had quotes. Spaces inside quotes are kept.
-}
tokens : String -> List ( Bool, String )
tokens query =
    let
        step char state =
            if char == '"' then
                { state | inside = not state.inside, quoted = True }

            else if char == ' ' && not state.inside then
                next state

            else
                { state | word = state.word ++ String.fromChar char }

        next state =
            { inside = False
            , quoted = False
            , word = ""
            , found =
                if state.word == "" then
                    state.found

                else
                    ( state.quoted, state.word ) :: state.found
            }
    in
    String.foldl step { inside = False, quoted = False, word = "", found = [] } query
        |> next
        |> .found
        |> List.reverse


{-| The server may answer in any order, so its answers are put in the order asked for.
-}
inOrder : (a -> String) -> List String -> Task Http.Error (List a) -> Task Http.Error (List a)
inOrder idOf wanted asked =
    if List.isEmpty wanted then
        Task.succeed []

    else
        Task.map (\some -> List.filterMap (\id -> List.filter (idOf >> (==) id) some |> List.head) wanted) asked


{-| The mail with this Message-ID, or Nothing when it is not there any more.
-}
read : String -> Session -> Task Http.Error (Maybe Letter)
read messageId session =
    ids session (Encode.object [ ( "header", Encode.list Encode.string [ "Message-ID", messageId ] ) ]) 0 5
        |> Task.andThen
            (\found ->
                if List.isEmpty found then
                    Task.succeed Nothing

                else
                    get session
                        found
                        withWords
                        letter
                        -- `header` finds every id that holds these letters, so look for the very one.
                        |> Task.map (List.filter (\one -> one.mail.messageId == messageId) >> List.head)
            )


{-| A folder of your mail. `role` is what it is for, such as `inbox` or `sent`, or empty.
-}
type alias Folder =
    { id : String
    , name : String
    , role : String
    , parent : Maybe String
    , total : Int
    }


{-| Every folder there is.
-}
folders : Session -> Task Http.Error (List Folder)
folders session =
    Client.call session
        [ ( "Mailbox/get", [ ( "ids", Encode.null ) ] ) ]
        (Client.answer 0
            "Mailbox/get"
            (Decode.field "list"
                (Decode.list
                    (Decode.map5 Folder
                        (Decode.field "id" Decode.string)
                        (Decode.field "name" Decode.string)
                        (or "" (Decode.field "role" Decode.string))
                        (or Nothing (Decode.field "parentId" (Decode.nullable Decode.string)))
                        (or 0 (Decode.field "totalEmails" Decode.int))
                    )
                )
            )
        )


{-| How many mails a folder shows at a time.
-}
pageSize : Int
pageSize =
    20


{-| The mails of a folder, the newest first, after leaving out this many. A full page
means that there may be older ones.
-}
page : String -> Int -> Session -> Task Http.Error (List Mail)
page folder position session =
    ids session (Encode.object [ ( "inMailbox", Encode.string folder ) ]) position pageSize
        |> Task.andThen (\found -> inOrder .id found (get session found [] mail))


{-| A mail to read, by its id, and the mails that answer it with the folders those lie
in, the oldest first. A server that cannot tell the answers still shows the mail.
-}
open : Mail -> Session -> Task Http.Error (Maybe ( Letter, List ( Mail, List String ) ))
open wanted session =
    get session [ wanted.id ] withWords (Decode.map2 Tuple.pair letter (or "" (Decode.field "threadId" Decode.string)))
        |> Task.andThen
            (\found ->
                case found of
                    ( read_, thread ) :: _ ->
                        answers wanted thread session
                            |> Task.onError (\_ -> Task.succeed [])
                            |> Task.map (\some -> Just ( read_, some ))

                    [] ->
                        Task.succeed Nothing
            )


answers : Mail -> String -> Session -> Task Http.Error (List ( Mail, List String ))
answers wanted thread session =
    let
        answering =
            Decode.map3 (\one to in_ -> { mail = one, answers = to, folders = in_ })
                mail
                (or [] (Decode.field "inReplyTo" (Decode.list Decode.string)))
                (or [] (Decode.field "mailboxIds" (Decode.keyValuePairs Decode.bool) |> Decode.map (List.map Tuple.first)))
    in
    if thread == "" || wanted.messageId == "" then
        Task.succeed []

    else
        Client.call session
            [ ( "Thread/get", [ ( "ids", Encode.list Encode.string [ thread ] ) ] ) ]
            (Client.answer 0 "Thread/get" (Decode.field "list" (Decode.index 0 (Decode.field "emailIds" (Decode.list Decode.string)))))
            |> Task.map (List.filter ((/=) wanted.id) >> List.take 100)
            |> Task.andThen
                (\others ->
                    inOrder (.mail >> .id) others (get session others [] answering)
                )
            |> Task.map (List.filter (.answers >> List.member wanted.messageId) >> List.map (\one -> ( one.mail, one.folders )))


withWords : List ( String, Encode.Value )
withWords =
    [ ( "fetchTextBodyValues", Encode.bool True ), ( "maxBodyValueBytes", Encode.int 100000 ) ]


{-| The ids of the newest mails that fit, after leaving out `position` of them.
-}
ids : Session -> Encode.Value -> Int -> Int -> Task Http.Error (List String)
ids session filter position limit =
    Client.call session
        [ ( "Email/query"
          , [ ( "filter", filter )
            , ( "sort", Encode.list Encode.object [ [ ( "property", Encode.string "receivedAt" ), ( "isAscending", Encode.bool False ) ] ] )
            , ( "position", Encode.int position )
            , ( "limit", Encode.int limit )
            ]
          )
        ]
        (Client.answer 0 "Email/query" (Decode.field "ids" (Decode.list Decode.string)))


{-| `more` asks for the words too.
-}
get : Session -> List String -> List ( String, Encode.Value ) -> Decoder a -> Task Http.Error (List a)
get session wanted more decoder =
    Client.call session
        [ ( "Email/get"
          , [ ( "ids", Encode.list Encode.string wanted )
            , ( "properties"
              , Encode.list Encode.string
                    ([ "id", "messageId", "subject", "from", "to", "receivedAt", "threadId", "inReplyTo", "mailboxIds" ]
                        ++ (if List.isEmpty more then
                                []

                            else
                                [ "preview", "textBody", "bodyValues" ]
                           )
                    )
              )
            ]
                ++ more
          )
        ]
        (Client.answer 0 "Email/get" (Decode.field "list" (Decode.list decoder)))


{-| A link ends at a bracket, and a Message-ID with one in it is very rare.
-}
isLinkable : Mail -> Bool
isLinkable one =
    one.messageId /= "" && not (String.any (\c -> c == '[' || c == ']' || c == ' ' || c == '\n') one.messageId)


mail : Decoder Mail
mail =
    Decode.map6 Mail
        (Decode.field "id" Decode.string)
        (or "" (Decode.field "messageId" (Decode.index 0 Decode.string)))
        (or "" (Decode.field "subject" Decode.string))
        (or "" (Decode.field "from" (Decode.index 0 person)))
        (or "" (Decode.field "to" (Decode.index 0 person)))
        (or "" (Decode.field "receivedAt" Decode.string) |> Decode.map (String.left 10))


person : Decoder String
person =
    let
        named name =
            if String.trim name == "" then
                Decode.fail "no name"

            else
                Decode.succeed name
    in
    Decode.oneOf
        [ Decode.field "name" Decode.string |> Decode.andThen named
        , Decode.field "email" Decode.string
        ]


{-| The plain words. A server may keep a mail that is only HTML as it is; then its
preview is shown, which is always plain.
-}
letter : Decoder Letter
letter =
    let
        part =
            Decode.map2 Tuple.pair
                (Decode.field "partId" Decode.string)
                (Decode.field "type" Decode.string)

        value id =
            Decode.at [ "bodyValues", id ]
                (Decode.map2 Tuple.pair
                    (Decode.field "value" Decode.string)
                    (or False (Decode.field "isTruncated" Decode.bool))
                )

        plain parts =
            case List.filter (Tuple.second >> (==) "text/plain") parts of
                [] ->
                    Decode.fail "no plain words"

                some ->
                    List.foldr (\( id, _ ) rest -> Decode.map2 (::) (value id) rest) (Decode.succeed []) some
                        |> Decode.map
                            (\values ->
                                ( String.join "\n" (List.map Tuple.first values)
                                , not (List.any Tuple.second values) && List.length some == List.length parts
                                )
                            )
    in
    Decode.map2 (\one ( words, whole ) -> { mail = one, words = String.trim words, whole = whole })
        mail
        (Decode.oneOf
            [ Decode.field "textBody" (Decode.list part) |> Decode.andThen plain
            , Decode.field "preview" Decode.string |> Decode.map (\words -> ( words, False ))
            , Decode.succeed ( "", True )
            ]
        )


or : a -> Decoder a -> Decoder a
or fallback decoder =
    Decode.oneOf [ decoder, Decode.succeed fallback ]
