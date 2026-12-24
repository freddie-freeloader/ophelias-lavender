module DayTest exposing (suite)

import Day exposing (Page)
import Expect
import Org
import Test exposing (Test, describe, test)


page : String -> String -> Page
page name text =
    let
        parsed =
            Org.parse 1 text
    in
    { name = name, preamble = parsed.preamble, items = parsed.items }


first : Page
first =
    page "2026-12-24 thoughts.org" "* TODO The kitchen light is too bright :home:\n:PROPERTIES:\n:ID: ml-lq2x9k-1\n:END:\n"


second : Page
second =
    page "2026-12-24 thoughts 2.org" "* TODO Warm bulbs, not white ones\n** DONE Look in the drawer\nTwo left.\n"


day : String
day =
    Day.toDay "2026-12-24" "" [ first, second ]


shape : Page -> ( String, List ( Int, String, String ) )
shape p =
    ( p.name, List.map (\item -> ( item.level, item.title, item.description )) p.items )


suite : Test
suite =
    describe "A day as one org-roam file"
        [ test "is saved under daily/" <|
            \_ -> Day.fileName "2026-12-24" |> Expect.equal "daily/2026-12-24.org"
        , test "has an id, a title, and each page as a headline" <|
            \_ ->
                day
                    |> Expect.equal
                        (String.join "\n"
                            [ ":PROPERTIES:"
                            , ":ID: ml-day-2026-12-24"
                            , ":END:"
                            , "#+title: 2026-12-24"
                            , "#+TODO: TODO DOING | DONE"
                            , ""
                            , "* Page 1"
                            , ":PROPERTIES:"
                            , ":ML_PAGE: 2026-12-24 thoughts.org"
                            , ":END:"
                            , "** TODO The kitchen light is too bright :home:"
                            , ":PROPERTIES:"
                            , ":ID: ml-lq2x9k-1"
                            , ":END:"
                            , "* Page 2"
                            , ":PROPERTIES:"
                            , ":ML_PAGE: 2026-12-24 thoughts 2.org"
                            , ":END:"
                            , "** TODO Warm bulbs, not white ones"
                            , "*** DONE Look in the drawer"
                            , "Two left."
                            , ""
                            ]
                        )
        , test "gives the same pages when read back" <|
            \_ -> Day.pagesOf day |> List.map shape |> Expect.equal (List.map shape [ first, second ])
        , test "does not change when saved again" <|
            \_ -> Day.toDay "2026-12-24" day [ first, second ] |> Expect.equal day
        , test "keeps what was added in Emacs, and a renamed page" <|
            \_ ->
                let
                    edited =
                        String.replace "* Page 1" "* Morning" day ++ "* From Emacs\nA note.\n"
                in
                Day.toDay "2026-12-24" edited [ first, second ] |> Expect.equal edited
        , test "adds a new page after what is there" <|
            \_ ->
                Day.toDay "2026-12-24" (Day.toDay "2026-12-24" "" [ first ]) [ second ]
                    |> Expect.equal day
        , test "keeps the id org-roam gave a day, with the drawer on top" <|
            \_ ->
                Day.toDay "2026-12-24" ":PROPERTIES:\n:ID: abc-123\n:END:\n#+title: 2026-12-24\n" [ first ]
                    |> String.startsWith ":PROPERTIES:\n:ID: abc-123\n:END:\n#+title: 2026-12-24\n#+TODO: TODO DOING | DONE\n"
                    |> Expect.equal True
        , test "keeps a page's own keyword and the text above its thoughts" <|
            \_ ->
                let
                    waiting =
                        page "2026-12-24 thoughts.org" "#+TODO: TODO WAITING | DONE\nFor later.\n* WAITING Call back\n"
                in
                Day.toDay "2026-12-24" "" [ waiting ]
                    |> Day.pagesOf
                    |> List.map (\p -> ( p.preamble, List.map (\i -> ( i.word, i.title )) p.items ))
                    |> Expect.equal [ ( "For later.\n", [ ( "WAITING", "Call back" ) ] ) ]
        ]
