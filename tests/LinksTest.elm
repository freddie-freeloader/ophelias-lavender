module LinksTest exposing (suite)

import Expect
import Fixtures exposing (item)
import Links
import Outline
import Test exposing (Test, describe, test)


withId : Int -> String -> String -> Outline.Item
withId id orgId title =
    let
        base =
            item id 1 title
    in
    { base | orgId = orgId }


tea : Outline.Item
tea =
    withId 2 "ml-tea" "tea shelf"


suite : Test
suite =
    describe "Links and tags"
        [ test "a link shows its label" <|
            \_ ->
                Links.display "buy [[id:ml-tea][tea shelf]] soon"
                    |> Expect.equal "buy tea shelf soon"
        , test "a link to a mail shows its subject, with or without words of its own" <|
            \_ ->
                Links.display "see [[mu4e:msgid:a@b][Your tea]] and [[mu4e:msgid:c@d]]"
                    |> Expect.equal "see Your tea and (a mail)"
        , test "a line that only links to mails is left out, one with words of its own stays" <|
            \_ ->
                Links.withoutMails "Bring the form\n[[mu4e:msgid:a@b][Your tea]]\nas in [[mu4e:msgid:c@d][the lamp]]\n\n[[id:x][y]]"
                    |> Expect.equal "Bring the form\nas in [[mu4e:msgid:c@d][the lamp]]\n\n[[id:x][y]]"
        , test "the mails a text links to, each once" <|
            \_ ->
                Links.mails "[[mu4e:msgid:a@b][Your tea]] [[id:x][y]] [[mu4e:msgid:a@b][again]] [[mu4e:msgid:c@d]]"
                    |> Expect.equal [ { messageId = "a@b", label = "Your tea" }, { messageId = "c@d", label = "(a mail)" } ]
        , test "links to mails are kept as they are when a thought is finished" <|
            \_ ->
                let
                    written =
                        "[[mu4e:msgid:a@b][Your tea]] and [[mu4e:msgid:c@d]]"

                    base =
                        withId 1 "ml-x" "note"
                in
                Links.settle [ tea ] { base | description = written }
                    |> Tuple.mapFirst .description
                    |> Expect.equal ( written, [] )
        , test "a subject loses its brackets and line ends in a link" <|
            \_ ->
                Links.connectMail { messageId = "a@b", label = "[list] Hello\n there" } (withId 1 "ml-x" "note")
                    |> .description
                    |> Expect.equal "[[mu4e:msgid:a@b][list Hello there]]"
        , test "a name still waiting shows its brackets" <|
            \_ ->
                Links.display "buy [[tea shelf]]"
                    |> Expect.equal "buy [[tea shelf]]"
        , test "tags are taken out of the title" <|
            \_ ->
                Links.takeTags "call #home mum #phone"
                    |> Expect.equal ( "call mum", [ "home", "phone" ] )
        , test "a title with no tag is left alone" <|
            \_ ->
                Links.takeTags "call  mum"
                    |> Expect.equal ( "call  mum", [] )
        , test "a name with one match becomes a link" <|
            \_ ->
                let
                    ( settled, picks ) =
                        Links.settle [ tea, withId 1 "ml-x" "note" ] (withId 1 "ml-x" "buy [[tea shelf]]")
                in
                ( settled.title, picks )
                    |> Expect.equal ( "buy [[id:ml-tea][tea shelf]]", [] )
        , test "a name with no match stays text" <|
            \_ ->
                let
                    ( settled, picks ) =
                        Links.settle [ tea ] (withId 1 "ml-x" "buy [[bread]]")
                in
                ( settled.title, picks )
                    |> Expect.equal ( "buy [[bread]]", [] )
        , test "a name several thoughts share is a pick and stays text" <|
            \_ ->
                let
                    other =
                        withId 3 "ml-tea2" "tea shelf"

                    ( settled, picks ) =
                        Links.settle [ tea, other ] (withId 1 "ml-x" "[[tea shelf]]")
                in
                ( settled.title, List.map .name picks )
                    |> Expect.equal ( "[[tea shelf]]", [ "tea shelf" ] )
        , test "a chosen pick links the name" <|
            \_ ->
                Links.applyPick "ml-tea" "tea shelf" (withId 1 "ml-x" "[[tea shelf]] again")
                    |> .title
                    |> Expect.equal "[[id:ml-tea][tea shelf]] again"
        , test "a thought's tags are kept alongside new ones" <|
            \_ ->
                let
                    base =
                        item 1 1 "tidy #home"

                    ( settled, _ ) =
                        Links.settle [] { base | tags = "work" }
                in
                settled.tags
                    |> Expect.equal "work:home"
        , test "targets are read back" <|
            \_ ->
                Links.targetIds "a [[id:ml-tea][tea]] b [[id:ml-two][two]]"
                    |> Expect.equal [ "ml-tea", "ml-two" ]
        ]
