module MailRoom exposing (State, Found(..), Reading, closed, mailCard, searchView, letterView)

{-| Mails beside a thought (OML0101): looking for one to link, and reading one.

@docs State, Found, Reading, closed, mailCard, searchView, letterView

-}

import Flora
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, input, label, li, p, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Jmap.Client exposing (Session)
import Jmap.Mail exposing (Letter, Mail)


{-| `query` is what is typed while a mail is looked for. `session` is kept, so the
server is asked who it is only once.
-}
type alias State =
    { query : Maybe String
    , found : Found
    , reading : Maybe Reading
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


closed : State
closed =
    { query = Nothing, found = Quiet, reading = Nothing, session = Nothing }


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


envelope : String
envelope =
    "M4 6h16v12H4zM4 7l8 6 8-6"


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

        quietly words =
            p [ Attr.class "flower-meta", Attr.attribute "role" "status" ] [ text words ]
    in
    case reading.letter of
        Nothing ->
            page reading.label "Mail" [ quietly "Opening your mail…" ]

        Just (Err why) ->
            page reading.label "Mail" [ quietly ("Could not open it: " ++ why ++ ". The link is safe.") ]

        Just (Ok Nothing) ->
            page reading.label "Mail" [ quietly "This mail is not in your mailbox any more. The link stays as it is." ]

        Just (Ok (Just letter)) ->
            page (titleOf letter.mail)
                (whoAndWhen letter.mail)
                [ if letter.words == "" then
                    quietly "This mail has no words, or only pictures."

                  else
                    p [ Attr.class "flower-words note-body" ] [ text letter.words ]
                , if letter.whole then
                    text ""

                  else
                    quietly "This is only the beginning. The rest is in your mail program."
                ]
