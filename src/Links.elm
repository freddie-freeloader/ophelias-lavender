module Links exposing (MailLink, SearchLink, Option, Pick, applyPick, connect, connectMail, connectSearch, display, mailText, mails, onlyLinks, quoteOf, searches, settle, shown, takeTags, targetIds, withoutMails)

{-| Links and tags between thoughts.

While a thought is written, `[[tea shelf]]` and `#home` are plain text. When
the thought is finished (Esc), `[[tea shelf]]` becomes a link to the thought
with that title, written in org-roam's form `[[id:ID][tea shelf]]`, and `#home`
becomes the tag `home`. A name that several thoughts share is a question: the
pick says which options there are, and the user chooses one.

A link to a mail is written as mu4e writes it in Emacs, by the mail's Message-ID:
`[[mu4e:msgid:ID][Subject]]`. A search in your mail is a link too:
`[[mu4e:query:from:clinic][Mails from the clinic]]`.

@docs MailLink, SearchLink, Option, Pick, applyPick, connect, connectMail, connectSearch, display, mailText, mails, onlyLinks, quoteOf, searches, settle, shown, takeTags, targetIds, withoutMails

-}

import Outline exposing (Item)


{-| A thought a name could mean: its lasting org id and its title.
-}
type alias Option =
    { orgId : String
    , title : String
    }


{-| A name in the thought `itemId` that several thoughts share.
-}
type alias Pick =
    { itemId : Int
    , name : String
    , options : List Option
    }


{-| A link to a mail: its Message-ID, and the words it is shown by.
-}
type alias MailLink =
    { messageId : String
    , label : String
    }


{-| A link to a search: what mu4e looks for, and the words it is shown by.
-}
type alias SearchLink =
    { query : String
    , label : String
    }


type Piece
    = Text String
    | Named String
    | Linked String String
    | Mailed String (Maybe String)
    | Searched String (Maybe String)


pieces : String -> List Piece
pieces text =
    case String.indexes "[[" text of
        [] ->
            [ Text text ]

        start :: _ ->
            let
                before =
                    String.left start text

                rest =
                    String.dropLeft (start + 2) text
            in
            case String.indexes "]]" rest of
                [] ->
                    [ Text text ]

                end :: _ ->
                    let
                        inside =
                            String.left end rest

                        after =
                            String.dropLeft (end + 2) rest
                    in
                    Text before :: piece inside :: pieces after


piece : String -> Piece
piece inside =
    case String.split "][" inside of
        [ target, label ] ->
            if String.startsWith "id:" target then
                Linked (String.dropLeft 3 target) label

            else if String.startsWith mailPrefix target then
                Mailed (String.dropLeft (String.length mailPrefix) target) (Just label)

            else if String.startsWith searchPrefix target then
                Searched (String.dropLeft (String.length searchPrefix) target) (Just label)

            else
                Named inside

        [ target ] ->
            if String.startsWith mailPrefix target then
                Mailed (String.dropLeft (String.length mailPrefix) target) Nothing

            else if String.startsWith searchPrefix target then
                Searched (String.dropLeft (String.length searchPrefix) target) Nothing

            else
                Named inside

        _ ->
            Named inside


mailPrefix : String
mailPrefix =
    "mu4e:msgid:"


searchPrefix : String
searchPrefix =
    "mu4e:query:"


{-| A link written without words of its own says what it is.
-}
mailLabel : Maybe String -> String
mailLabel =
    Maybe.withDefault "(a mail)"


render : List Piece -> String
render =
    List.map pieceText >> String.concat


pieceText : Piece -> String
pieceText p =
    case p of
        Text t ->
            t

        Named name ->
            "[[" ++ name ++ "]]"

        Linked orgId label ->
            "[[id:" ++ orgId ++ "][" ++ label ++ "]]"

        Mailed messageId (Just label) ->
            "[[" ++ mailPrefix ++ messageId ++ "][" ++ label ++ "]]"

        Mailed messageId Nothing ->
            "[[" ++ mailPrefix ++ messageId ++ "]]"

        Searched query (Just label) ->
            "[[" ++ searchPrefix ++ query ++ "][" ++ label ++ "]]"

        Searched query Nothing ->
            "[[" ++ searchPrefix ++ query ++ "]]"


{-| The text as it is shown: a link shows its label, and a name still
waiting to be linked shows its brackets, so it reads as it was written.
-}
display : String -> String
display text =
    pieces text
        |> List.map
            (\p ->
                case p of
                    Text t ->
                        t

                    Named name ->
                        "[[" ++ name ++ "]]"

                    Linked _ label ->
                        label

                    Mailed _ label ->
                        mailLabel label

                    Searched query label ->
                        Maybe.withDefault query label
            )
        |> String.concat


{-| The text under a thought as it is shown: like `display`, and without the lines that
mark a quote in org.
-}
shown : String -> String
shown text =
    let
        marks line =
            List.member (String.toLower (String.trim line)) [ "#+begin_quote", "#+end_quote" ]
    in
    String.lines (display text) |> List.filter (not << marks) |> String.join "\n"


{-| Words from elsewhere as a quote in org. A line that org would read as a heading, a
drawer, a date or a link of its own is changed a little, so that it stays words.
-}
quoteOf : String -> String
quoteOf words =
    let
        tame line =
            let
                trimmed =
                    String.trim line

                bare =
                    String.replace "[[" "[ [" line
            in
            if String.startsWith "*" line then
                " " ++ bare

            else if String.startsWith "#+" trimmed then
                "," ++ bare

            else if String.startsWith ":" trimmed || List.any (\word -> String.startsWith word trimmed) [ "SCHEDULED:", "DEADLINE:", "CLOSED:" ] then
                "> " ++ bare

            else
                bare
    in
    String.join "\n" ("#+begin_quote" :: List.map tame (String.lines (String.trim (String.replace "\u{000D}" "" words))) ++ [ "#+end_quote" ])


{-| The mails a text links to, each once.
-}
mails : String -> List MailLink
mails text =
    pieces text
        |> List.foldl
            (\p found ->
                case p of
                    Mailed messageId label ->
                        if List.any (\one -> one.messageId == messageId) found then
                            found

                        else
                            found ++ [ { messageId = messageId, label = mailLabel label } ]

                    _ ->
                        found
            )
            []


{-| The searches a text links to, each once.
-}
searches : String -> List SearchLink
searches text =
    pieces text
        |> List.foldl
            (\p found ->
                case p of
                    Searched query label ->
                        if List.any (.query >> (==) query) found then
                            found

                        else
                            found ++ [ { query = query, label = Maybe.withDefault query label } ]

                    _ ->
                        found
            )
            []


{-| The text without the lines that only link to mails, for where the mails have
rows of their own. A mail named inside a sentence stays.
-}
withoutMails : String -> String
withoutMails text =
    let
        isMails line =
            not (List.isEmpty (mails line) && List.isEmpty (searches line))
                && List.all
                    (\p ->
                        case p of
                            Text t ->
                                String.trim t == ""

                            Mailed _ _ ->
                                True

                            Searched _ _ ->
                                True

                            _ ->
                                False
                    )
                    (pieces line)
    in
    String.lines text
        |> List.filter (not << isMails)
        |> String.join "\n"


{-| The org ids of the thoughts a text links to.
-}
targetIds : String -> List String
targetIds text =
    pieces text
        |> List.filterMap
            (\p ->
                case p of
                    Linked orgId _ ->
                        Just orgId

                    _ ->
                        Nothing
            )


normName : String -> String
normName =
    String.trim >> String.toLower


{-| Split the `#tags` out of a title. A title with no tag is returned as it is.
-}
takeTags : String -> ( String, List String )
takeTags title =
    let
        words =
            String.words title

        isTag word =
            String.startsWith "#" word
                && (String.length word > 1)
                && String.all tagChar (String.dropLeft 1 word)

        tags =
            List.filter isTag words |> List.map (String.dropLeft 1)
    in
    if List.isEmpty tags then
        ( title, [] )

    else
        ( String.join " " (List.filter (not << isTag) words), tags )


tagChar : Char -> Bool
tagChar c =
    Char.isAlphaNum c || c == '-' || c == '_'


addTags : String -> List String -> String
addTags existing new =
    let
        current =
            List.filter (not << String.isEmpty) (String.split ":" existing)

        added =
            List.foldl
                (\tag acc ->
                    if List.member tag acc then
                        acc

                    else
                        acc ++ [ tag ]
                )
                current
                new
    in
    String.join ":" added


candidates : List Item -> Int -> String -> List Item
candidates items selfId name =
    List.filter
        (\item -> item.id /= selfId && item.orgId /= "" && normName (display item.title) == normName name)
        items


resolve : List Item -> Int -> String -> ( String, List Pick )
resolve items selfId text =
    let
        step p ( done, picks ) =
            case p of
                Named name ->
                    case candidates items selfId name of
                        [] ->
                            ( p :: done, picks )

                        [ only ] ->
                            ( Linked only.orgId name :: done, picks )

                        many ->
                            if List.any (\pick -> pick.name == name) picks then
                                ( p :: done, picks )

                            else
                                ( p :: done
                                , picks
                                    ++ [ { itemId = selfId
                                         , name = name
                                         , options = List.map (\x -> { orgId = x.orgId, title = x.title }) many
                                         }
                                       ]
                                )

                _ ->
                    ( p :: done, picks )

        ( resolved, found ) =
            List.foldl step ( [], [] ) (pieces text)
    in
    ( render (List.reverse resolved), found )


{-| Finish a thought: its `#tags` become tags, and its `[[names]]` become links
to the thoughts in `items` that have that title. Names that several thoughts
share are returned as picks, and are left as text until one is chosen.
-}
settle : List Item -> Item -> ( Item, List Pick )
settle items item =
    let
        ( title, tags ) =
            takeTags item.title

        ( newTitle, titlePicks ) =
            resolve items item.id title

        ( newDescription, descriptionPicks ) =
            resolve items item.id item.description
    in
    ( { item
        | title = newTitle
        , description = newDescription
        , tags = addTags item.tags tags
      }
    , titlePicks ++ descriptionPicks
    )


{-| Add a link to another thought at the end of this one's description.
-}
connect : String -> String -> Item -> Item
connect orgId title =
    append (Linked orgId (plainLabel (display title)))


{-| Add a link to a mail at the end of a thought's description.
-}
connectMail : MailLink -> Item -> Item
connectMail mail =
    append (mailed mail)


{-| Add a link to a search in your mail at the end of a thought's description.
-}
connectSearch : SearchLink -> Item -> Item
connectSearch search =
    append (Searched (plainLabel search.query) (Just (plainLabel search.label)))


{-| A link to a mail, as it is written in a file.
-}
mailText : MailLink -> String
mailText mail =
    render [ mailed mail ]


mailed : MailLink -> Piece
mailed mail =
    Mailed mail.messageId (Just (plainLabel mail.label))


{-| A link ends at a bracket, so its words hold none.
-}
plainLabel : String -> String
plainLabel =
    String.replace "[" "" >> String.replace "]" "" >> String.words >> String.join " "


append : Piece -> Item -> Item
append p item =
    let
        link =
            render [ p ]
    in
    { item
        | description =
            if item.description == "" then
                link

            else
                item.description ++ "\n" ++ link
    }


{-| True when the text holds nothing but links, so there are no words of its own to show.
-}
onlyLinks : String -> Bool
onlyLinks text =
    pieces text
        |> List.all
            (\p ->
                case p of
                    Text t ->
                        String.trim t == ""

                    Linked _ _ ->
                        True

                    Mailed _ _ ->
                        True

                    Searched _ _ ->
                        True

                    Named _ ->
                        False
            )


{-| Link every `[[name]]` in the title and description that means `name`, to the
thought with `orgId`. Used once the user has chosen among a pick's options.
-}
applyPick : String -> String -> Item -> Item
applyPick orgId name item =
    let
        linkAll text =
            pieces text
                |> List.map
                    (\p ->
                        case p of
                            Named n ->
                                if normName n == normName name then
                                    Linked orgId n

                                else
                                    p

                            _ ->
                                p
                    )
                |> render
    in
    { item | title = linkAll item.title, description = linkAll item.description }
