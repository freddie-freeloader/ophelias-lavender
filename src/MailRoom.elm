module MailRoom exposing (State, Found(..), Reading, Unfolded, closed, mailCard, searchView, letterView, foldedView, beginning, contents, envelope, titleOf)

{-| Mails beside a thought (OML0101): looking for one to link, and reading
one, on a page of its own or unfolded under its thought (OML0102).

@docs State, Found, Reading, Unfolded, closed, mailCard, searchView, letterView, foldedView, beginning, contents, envelope, titleOf

-}

import Flora
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, input, label, li, p, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Jmap.Client exposing (Session)
import Jmap.Mail exposing (Letter, Mail)
import Links exposing (MailLink)


{-| `query` is what is typed while a mail is looked for. `session` is kept, so the
server is asked who it is only once.
-}
type alias State =
    { query : Maybe String
    , found : Found
    , reading : Maybe Reading
    , unfolded : List Unfolded
    , session : Maybe Session
    }


type Found
    = Quiet
    | Looking
    | These (List Mail)
    | NoMail
    | NotThisTime String


{-| The mail that is open: its link, and what came of asking for it. The answer
holds Nothing for a mail that is not there any more.
-}
type alias Reading =
    { messageId : String
    , label : String
    , letter : Maybe (Result String (Maybe Letter))
    }


{-| A mail that is open under its thought. The thought is known by its org id,
which stays the same when the file is read again. `all` is whether a long mail is
shown to its end.
-}
type alias Unfolded =
    { orgId : String
    , messageId : String
    , letter : Maybe (Result String (Maybe Letter))
    , all : Bool
    }


closed : State
closed =
    { query = Nothing, found = Quiet, reading = Nothing, unfolded = [], session = Nothing }


{-| "Link a mail…", and the search it opens.
-}
searchView : { search : Maybe String -> msg, connect : Mail -> msg } -> List String -> State -> Html msg
searchView on linked state =
    case state.query of
        Nothing ->
            Button.view Button.Ghost [ Events.onClick (on.search (Just "")) ] [ text "Link a mail…" ]

        Just query ->
            div [ Attr.class "note-find mail-find" ]
                [ label [ Attr.for "mail-find" ] [ text "Find a mail by its subject or sender" ]
                , input
                    [ Attr.id "mail-find"
                    , Attr.type_ "text"
                    , Attr.value query
                    , Attr.autocomplete False
                    , Events.onInput (Just >> on.search)
                    ]
                    []
                , case state.found of
                    These mails ->
                        ul [ Attr.class "flower-list" ]
                            (List.filter (\mail -> not (List.member mail.messageId linked)) mails
                                |> List.take 6
                                |> List.map (\mail -> mailCard (titleOf mail) (whoAndWhen mail) (on.connect mail))
                            )

                    _ ->
                        text ""
                , p [ Attr.class "card-place", Attr.attribute "role" "status" ] [ text (said query state.found) ]
                , Button.view Button.Plain [ Events.onClick (on.search Nothing) ] [ text "Cancel" ]
                ]


said : String -> Found -> String
said query found =
    case found of
        Quiet ->
            ""

        Looking ->
            "Looking in your mail…"

        These [] ->
            "No mail by those words."

        These mails ->
            if List.length mails > 6 then
                "Type a little more to see others."

            else if String.trim query == "" then
                "Your newest mails."

            else
                ""

        NoMail ->
            "No mail is offered here yet. The README says how to offer your Maildir."

        NotThisTime why ->
            "Not this time: " ++ why ++ "."


{-| A mail as a card.
-}
mailCard : String -> String -> msg -> Html msg
mailCard title place msg =
    li []
        [ button [ Attr.class "flower-card mail-card", Attr.type_ "button", Events.onClick msg ]
            [ Flora.icon envelope
            , span [ Attr.class "card-text" ]
                [ span [ Attr.class "card-words" ] [ text title ]
                , span [ Attr.class "card-place" ] [ text place ]
                ]
            ]
        ]


{-| The drawing of a mail.
-}
envelope : String
envelope =
    "M4 6h16v12H4zM4 7l8 6 8-6"


{-| A mail's subject, or a word for one that has none.
-}
titleOf : Mail -> String
titleOf mail =
    if String.trim mail.subject == "" then
        "A mail without a subject"

    else
        mail.subject


whoAndWhen : Mail -> String
whoAndWhen mail =
    String.join " · " (List.filter ((/=) "") [ mail.from, mail.day ])


{-| One mail, to read.
-}
letterView : msg -> Reading -> Html msg
letterView back reading =
    let
        page title meta words =
            div [ Attr.class "flower-open" ]
                [ div [ Attr.class "flower-nav" ]
                    [ Button.view Button.Plain [ Events.onClick back ] [ Flora.icon "M14 6l-6 6 6 6", text "Back" ] ]
                , div [ Attr.class "flower-stage" ]
                    [ div [ Attr.class "flower-arch mail-arch" ] [ Flora.icon envelope ]
                    , div [ Attr.class "flower-detail" ]
                        (h2 [ Attr.class "flower-big" ] [ text title ]
                            :: p [ Attr.class "flower-meta" ] [ text meta ]
                            :: words
                        )
                    ]
                ]
    in
    case reading.letter of
        Just (Ok (Just letter)) ->
            page (titleOf letter.mail) (whoAndWhen letter.mail) (contents True reading.letter)

        _ ->
            page reading.label "Mail" (contents True reading.letter)


{-| What there is to read: the words, or a soft word on why there are none.
-}
contents : Bool -> Maybe (Result String (Maybe Letter)) -> List (Html msg)
contents all answer =
    let
        quietly words =
            p [ Attr.class "flower-meta", Attr.attribute "role" "status" ] [ text words ]
    in
    case answer of
        Nothing ->
            [ quietly "Opening your mail…" ]

        Just (Err why) ->
            [ quietly ("Could not open it: " ++ why ++ ". The link is safe.") ]

        Just (Ok Nothing) ->
            [ quietly "This mail is not in your mailbox any more. The link stays as it is." ]

        Just (Ok (Just letter)) ->
            [ if letter.words == "" then
                quietly "This mail has no words, or only pictures."

              else
                p [ Attr.class "flower-words note-body" ]
                    [ text
                        (if all then
                            letter.words

                         else
                            beginning letter.words
                        )
                    ]
            , if letter.whole || not all then
                text ""

              else
                quietly "This is only the beginning. The rest is in your mail program."
            ]


{-| A long mail, cut to what reads well inside a list. A short one is left alone.
-}
beginning : String -> String
beginning words =
    let
        lines =
            String.lines words

        cut =
            List.take 12 lines |> String.join "\n" |> String.left 700
    in
    if List.length lines <= 16 && String.length words <= 900 then
        words

    else
        String.trimRight cut ++ "…"


{-| The mails of one thought in a file, each a line that unfolds in place. `named`
is False when the thought's own words are the mail's, so they are not said twice.
-}
foldedView : { toggle : MailLink -> msg, showAll : MailLink -> msg, named : Bool } -> String -> List MailLink -> State -> Html msg
foldedView on orgId links state =
    let
        one link =
            let
                open =
                    List.filter (\mail -> mail.orgId == orgId && mail.messageId == link.messageId) state.unfolded
                        |> List.head
            in
            li []
                (button
                    [ Attr.class "mail-fold"
                    , Attr.type_ "button"
                    , Attr.attribute "aria-expanded"
                        (if open == Nothing then
                            "false"

                         else
                            "true"
                        )
                    , Events.onClick (on.toggle link)
                    ]
                    [ Flora.icon
                        (if open == Nothing then
                            "M10 7l5 5-5 5"

                         else
                            "M7 10l5 5 5-5"
                        )
                    , Flora.icon envelope
                    , span []
                        [ text
                            (if on.named then
                                link.label

                             else
                                "Read this mail"
                            )
                        ]
                    ]
                    :: (case open of
                            Just mail ->
                                [ letterBelow (on.showAll link) mail ]

                            Nothing ->
                                []
                       )
                )
    in
    ul [ Attr.class "row-mails", Attr.attribute "aria-label" "Mails" ] (List.map one links)


letterBelow : msg -> Unfolded -> Html msg
letterBelow showAll mail =
    let
        ( who, long ) =
            case mail.letter of
                Just (Ok (Just letter)) ->
                    ( whoAndWhen letter.mail, beginning letter.words /= letter.words )

                _ ->
                    ( "", False )
    in
    div [ Attr.class "mail-letter" ]
        ((if who == "" then
            text ""

          else
            p [ Attr.class "flower-meta" ] [ text who ]
         )
            :: contents (mail.all || not long) mail.letter
            ++ [ if long && not mail.all then
                    Button.view Button.Ghost [ Events.onClick showAll ] [ text "Show all of it" ]

                 else
                    text ""
               ]
        )
