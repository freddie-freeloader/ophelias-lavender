module MailboxTest exposing (suite)

import Expect
import MailboxRoom
import Test exposing (Test, describe, test)


folder : String -> String -> Maybe String -> Int -> { id : String, name : String, role : String, parent : Maybe String, total : Int }
folder name role parent total =
    { id = name, name = name, role = role, parent = parent, total = total }


names : List ( String, List { a | name : String } ) -> List ( String, List String )
names =
    List.map (Tuple.mapSecond (List.map .name))


suite : Test
suite =
    describe "The mailbox outline"
        [ test "folders stand under their account, the inbox first" <|
            \_ ->
                MailboxRoom.shelves
                    [ folder "Zoo" "" (Just "work") 2
                    , folder "Sent" "sent" (Just "work") 2
                    , folder "work" "" Nothing 0
                    , folder "INBOX" "inbox" (Just "work") 5
                    , folder "Old" "" Nothing 1
                    ]
                    |> names
                    |> Expect.equal [ ( "", [ "Old" ] ), ( "work", [ "INBOX", "Sent", "Zoo" ] ) ]
        , test "trash, spam, what lies in them, and empty folders are left out" <|
            \_ ->
                MailboxRoom.shelves
                    [ folder "Trash" "trash" Nothing 9
                    , folder "Older" "" (Just "Trash") 9
                    , folder "Spam" "junk" Nothing 9
                    , folder "Drafts" "drafts" Nothing 0
                    , folder "INBOX" "inbox" Nothing 0
                    ]
                    |> names
                    |> Expect.equal [ ( "", [ "INBOX" ] ) ]
        , test "folders that hold each other do not go on forever" <|
            \_ ->
                MailboxRoom.shelves [ folder "a" "" (Just "b") 1, folder "b" "" (Just "a") 1 ]
                    |> List.length
                    |> Expect.equal 2
        , test "an answer in a sent folder is your own" <|
            \_ ->
                let
                    answer =
                        { id = "1", messageId = "1@x", subject = "", from = "Sam", to = "", day = "2026-12-23" }
                in
                ( MailboxRoom.whoWrote "2026-12-27" [ "s" ] answer [ "s" ]
                , MailboxRoom.whoWrote "2026-12-27" [ "s" ] answer [ "i" ]
                )
                    |> Expect.equal ( "your answer, 23 December", "answer from Sam, 23 December" )
        ]
