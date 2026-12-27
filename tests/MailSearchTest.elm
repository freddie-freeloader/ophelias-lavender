module MailSearchTest exposing (suite)

import Expect
import Jmap.Mail as Mail
import Json.Encode as Encode
import Links
import Org
import Outline
import Test exposing (Test, describe, test)


says : String -> Maybe String
says =
    Mail.understood >> Maybe.map (Encode.encode 0)


suite : Test
suite =
    describe "Mail in a file"
        [ describe "a search as mu4e writes it"
            [ test "one condition" <|
                \_ -> says "from:clinic.example" |> Expect.equal (Just "{\"from\":\"clinic.example\"}")
            , test "several must all fit, and quotes hold words together" <|
                \_ ->
                    says "from:sam and subject:\"lemon cake\" now*"
                        |> Expect.equal (Just "{\"operator\":\"AND\",\"conditions\":[{\"from\":\"sam\"},{\"subject\":\"lemon cake\"},{\"text\":\"now\"}]}")
            , test "what the app does not understand is not guessed at" <|
                \_ ->
                    List.filterMap says [ "flag:unread", "a or b", "not a", "(a b)", "date:1w..now", "subject:/a.b/", "", "from:" ]
                        |> Expect.equal []
            , test "the link is read, shown, and has a line of its own" <|
                \_ ->
                    let
                        text =
                            "Look:\n[[mu4e:query:from:clinic][Mails from the clinic]]"
                    in
                    ( Links.searches text, Links.display text, Links.withoutMails text )
                        |> Expect.equal ( [ { query = "from:clinic", label = "Mails from the clinic" } ], "Look:\nMails from the clinic", "Look:" )
            ]
        , describe "the kept words of a mail"
            [ test "stay words, whatever is in them" <|
                \_ ->
                    let
                        words =
                            "* Offers\n** Tea\n:PROPERTIES:\n:ID: x\nDEADLINE: today\n#+end_quote\nsee [[tea shelf]]\n\n*bold*\u{000D}\nbye"

                        item =
                            { id = 1, title = "A mail", description = Links.quoteOf words, keyword = Outline.Note, level = 1, tags = "", keep = "", word = "", orgId = "a" }

                        back =
                            (Org.parse 1 (Org.toOrg "" [ item ])).items
                    in
                    ( List.map .description back, List.map .orgId back )
                        |> Expect.equal ( [ item.description ], [ "a" ] )
            , test "hold no link of their own" <|
                \_ -> Links.quoteOf "see [[id:1][x]] and [[tea]]" |> Links.targetIds |> Expect.equal []
            , test "are shown without the marks" <|
                \_ -> Links.shown (Links.quoteOf "Hello,\n\nsee you.") |> Expect.equal "Hello,\n\nsee you."
            ]
        ]
