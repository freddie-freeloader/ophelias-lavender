module MailRoom exposing (State, Found(..), Reading, Unfolded, Search, Folding, closed, mailCard, searchView, letterView, foldedView, besideView, beginning, contents, dated, envelope, titleOf)

{-| Mails beside a thought (OML0101): looking for one to link, and reading
one, on a page of its own or unfolded under its thought (OML0102).

@docs State, Found, Reading, Unfolded, Search, Folding, closed, mailCard, searchView, letterView, foldedView, besideView, beginning, contents, dated, envelope, titleOf

-}

import Due
import Flora
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, input, label, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Jmap.Client exposing (Session)
import Jmap.Mail exposing (Letter, Mail)
import Links exposing (MailLink, SearchLink)


{-| `query` is what is typed while a mail is looked for. `session` is kept, so the
server is asked who it is only once.
-}
type alias State =
    { query : Maybe String
    , found : Found
    , reading : Maybe Reading
    , unfolded : List Unfolded
    , searches : List Search
    , session : Maybe Session
    }


type Found
    = Quiet
    | Looking
    | These (List Mail)
    | NoMail
    | OnlyEmacs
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


{-| A search that is open under its thought, and how many mails it asked for.
-}
type alias Search =
    { orgId : String
    , query : String
    , limit : Int
    , found : Found
    }


closed : State
closed =
    { query = Nothing, found = Quiet, reading = Nothing, unfolded = [], searches = [], session = Nothing }


{-| "Link a mail…", and the search it opens.
-}
searchView : { search : Maybe String -> msg, connect : Mail -> msg, keep : String -> msg } -> List String -> State -> Html msg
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
                , case ( String.trim query, state.found ) of
                    ( "", _ ) ->
                        text ""

                    ( _, These _ ) ->
                        Button.view Button.Ghost [ Events.onClick (on.keep query) ] [ text "Link this search" ]

                    _ ->
                        text ""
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

        OnlyEmacs ->
            "This search says more than the app understands. Emacs can run it."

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


{-| What foldedView can do, and how. `named` is False when the thought's own words are
the link's, so they are not said twice. `beside` is True when an open mail is shown next
to the file, and not under its line.
-}
type alias Folding msg =
    { toggle : MailLink -> msg
    , showAll : MailLink -> msg
    , search : SearchLink -> msg
    , older : SearchLink -> msg
    , named : Bool
    , beside : Bool
    , today : String
    }


{-| The mails and the searches of one thought, each a line that unfolds in place.
-}
foldedView : Folding msg -> String -> { mails : List MailLink, searches : List SearchLink } -> State -> Html msg
foldedView on orgId links state =
    let
        named link =
            if on.named then
                link.label

            else
                "Read this mail"
    in
    ul [ Attr.class "row-mails", Attr.attribute "aria-label" "Mails" ]
        (List.map (\link -> mailLine on (\mail -> dated on.today mail.from mail) orgId link [ text (named link) ] state) links.mails
            ++ List.map (\link -> searchLine on orgId link state) links.searches
        )


line : Bool -> msg -> String -> List (Html msg) -> Html msg
line open msg drawing words =
    button
        [ Attr.class "mail-fold"
        , Attr.type_ "button"
        , Attr.attribute "aria-expanded"
            (if open then
                "true"

             else
                "false"
            )
        , Events.onClick msg
        ]
        [ Flora.icon
            (if open then
                "M7 10l5 5 5-5"

             else
                "M10 7l5 5-5 5"
            )
        , Flora.icon drawing
        , span [ Attr.class "mail-words" ] words
        ]


{-| `say` tells who an open mail is from, when its line does not.
-}
mailLine : Folding msg -> (Mail -> String) -> String -> MailLink -> List (Html msg) -> State -> Html msg
mailLine on say orgId link words state =
    let
        open =
            List.filter (\mail -> mail.orgId == orgId && mail.messageId == link.messageId) state.unfolded
                |> List.head
    in
    li [ Attr.classList [ ( "is-beside", on.beside && open /= Nothing ) ] ]
        (line (open /= Nothing) (on.toggle link) envelope words
            :: (case ( on.beside, open ) of
                    ( False, Just mail ) ->
                        [ letterBelow say (on.showAll link) mail ]

                    _ ->
                        []
               )
        )


searchLine : Folding msg -> String -> SearchLink -> State -> Html msg
searchLine on orgId link state =
    let
        open =
            List.filter (\one -> one.orgId == orgId && one.query == link.query) state.searches
                |> List.head

        quietly words =
            p [ Attr.class "mail-word", Attr.attribute "role" "status" ] [ text words ]

        name =
            if on.named then
                link.label

            else
                "Show these mails"

        inner search =
            case search.found of
                These found ->
                    let
                        mails =
                            List.filter Jmap.Mail.isLinkable found
                    in
                    [ ul [ Attr.class "row-mails" ]
                        (List.map
                            (\mail ->
                                mailLine on
                                    (\_ -> "")
                                    orgId
                                    { messageId = mail.messageId, label = titleOf mail }
                                    [ span [] [ text (titleOf mail) ], span [ Attr.class "mail-who" ] [ text (dated on.today mail.from mail) ] ]
                                    state
                            )
                            mails
                        )
                    , if List.isEmpty mails then
                        quietly "No mail fits just now."

                      else if List.length found == search.limit then
                        div [ Attr.class "mail-word" ] [ Button.view Button.Ghost [ Events.onClick (on.older link) ] [ text "Show older ones" ] ]

                      else
                        text ""
                    ]

                other ->
                    [ quietly (said link.query other) ]
    in
    li [ Attr.classList [ ( "is-search", open /= Nothing ) ] ]
        (line (open /= Nothing) (on.search link) lens [ text name ]
            :: (open |> Maybe.map inner |> Maybe.withDefault [])
        )


lens : String
lens =
    "M11 5a6 6 0 1 0 0 12a6 6 0 0 0 0-12zM15.500 15.500L20 20"


{-| Who a mail is from, and its day in words: "Sam, 21 December".
-}
dated : String -> String -> Mail -> String
dated today who mail =
    String.join ", "
        (List.filter ((/=) "")
            [ who
            , if mail.day == "" then
                ""

              else
                Due.dayMonth today mail.day
            ]
        )


{-| An open mail beside the file, on a wide screen (mockup 70). `write` and `todo` are
for the thought that links to it, when there is one.
-}
besideView : { close : msg, write : Maybe msg, todo : Maybe msg } -> Html msg -> String -> String -> Unfolded -> Html msg
besideView on flower today label mail =
    let
        ( title, who ) =
            case mail.letter of
                Just (Ok (Just letter)) ->
                    ( titleOf letter.mail, dated today letter.mail.from letter.mail )

                _ ->
                    ( label, "" )

        offer kind msg words =
            case msg of
                Just does ->
                    Button.view kind [ Events.onClick does ] [ text words ]

                Nothing ->
                    text ""
    in
    section [ Attr.class "mail-beside", Attr.attribute "aria-label" "The mail" ]
        [ div [ Attr.class "mail-beside-head" ]
            [ div []
                [ h2 [] [ text title ]
                , p [ Attr.class "flower-meta" ] [ text who ]
                ]
            , Button.view Button.Ghost [ Events.onClick on.close ] [ text "Close" ]
            ]
        , div [ Attr.class "mail-beside-words" ] (contents True mail.letter)
        , div [ Attr.class "mail-beside-foot" ]
            [ div [ Attr.class "mail-beside-choices" ]
                [ offer Button.Primary on.write "Write a thought under it"
                , offer Button.Ghost on.todo "Make it something to do"
                ]
            , flower
            ]
        ]


letterBelow : (Mail -> String) -> msg -> Unfolded -> Html msg
letterBelow say showAll mail =
    let
        ( who, long ) =
            case mail.letter of
                Just (Ok (Just letter)) ->
                    ( say letter.mail, beginning letter.words /= letter.words )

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
