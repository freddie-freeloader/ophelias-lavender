module Jmap.Mail exposing (Mail, Letter, connect, search, read, isLinkable)

{-| Looking in your mail over JMAP (RFC 8621), to read only (OML0101).

@docs Mail, Letter, connect, search, read, isLinkable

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


{-| The newest mails that hold these words.
-}
search : String -> Session -> Task Http.Error (List Mail)
search words session =
    ids session (Encode.object [ ( "text", Encode.string words ) ]) 12
        |> Task.andThen
            (\found ->
                if List.isEmpty found then
                    Task.succeed []

                else
                    get session found [] (Decode.map2 Tuple.pair (Decode.field "id" Decode.string) mail)
                        -- The server may answer in any order.
                        |> Task.map (\mails -> List.filterMap (\id -> List.filter (Tuple.first >> (==) id) mails |> List.head) found)
                        |> Task.map (List.map Tuple.second >> List.filter isLinkable)
            )


{-| The mail with this Message-ID, or Nothing when it is not there any more.
-}
read : String -> Session -> Task Http.Error (Maybe Letter)
read messageId session =
    ids session (Encode.object [ ( "header", Encode.list Encode.string [ "Message-ID", messageId ] ) ]) 5
        |> Task.andThen
            (\found ->
                if List.isEmpty found then
                    Task.succeed Nothing

                else
                    get session
                        found
                        [ ( "fetchTextBodyValues", Encode.bool True ), ( "maxBodyValueBytes", Encode.int 100000 ) ]
                        letter
                        -- `header` finds every id that holds these letters, so look for the very one.
                        |> Task.map (List.filter (\one -> one.mail.messageId == messageId) >> List.head)
            )


ids : Session -> Encode.Value -> Int -> Task Http.Error (List String)
ids session filter limit =
    Client.call session
        [ ( "Email/query"
          , [ ( "filter", filter )
            , ( "sort", Encode.list Encode.object [ [ ( "property", Encode.string "receivedAt" ), ( "isAscending", Encode.bool False ) ] ] )
            , ( "limit", Encode.int limit )
            ]
          )
        ]
        (Client.answer 0 "Email/query" (Decode.field "ids" (Decode.list Decode.string)))


get : Session -> List String -> List ( String, Encode.Value ) -> Decoder a -> Task Http.Error (List a)
get session wanted more decoder =
    Client.call session
        [ ( "Email/get"
          , [ ( "ids", Encode.list Encode.string wanted )
            , ( "properties"
              , Encode.list Encode.string
                    ([ "id", "messageId", "subject", "from", "receivedAt" ]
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
    Decode.map5 Mail
        (Decode.field "id" Decode.string)
        (or "" (Decode.field "messageId" (Decode.index 0 Decode.string)))
        (or "" (Decode.field "subject" Decode.string))
        (or "" (Decode.field "from" (Decode.index 0 sender)))
        (or "" (Decode.field "receivedAt" Decode.string) |> Decode.map (String.left 10))


sender : Decoder String
sender =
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
