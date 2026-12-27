module Org exposing
    ( Parsed, parse, toOrg, propertyOf, setProperties
    , preambleKeywordValues, setPreambleKeyword
    )

{-| Reading and writing org-mode text for the outline.

The file is read line by line, so that nothing is lost: each headline keeps its
tags, its planning dates and property drawers (in `keep`), and an unknown
keyword such as `WAITING` (in `word`). The text before the first headline is
kept as the file's preamble, which holds the `#+TODO` line.

A headline with no keyword is a note: it is written without one, and read back as one. That is the
only change a round trip makes to a file.

@docs Parsed, parse, toOrg, propertyOf, setProperties
@docs preambleKeywordValues, setPreambleKeyword

-}

import Outline exposing (Item, Keyword(..), keywordName)


{-| The result of reading a file: the text before the first headline, the
items in order, and the next free id.
-}
type alias Parsed =
    { preamble : String
    , items : List Item
    , nextId : Int
    }


{-| Read org text. Items get ids counting up from `firstId`.
-}
parse : Int -> String -> Parsed
parse firstId text =
    let
        lines =
            linesOf text

        ( preambleLines, sections ) =
            splitSections lines

        known =
            knownWords preambleLines

        items =
            List.indexedMap
                (\offset ( heading, body ) -> itemOf known (firstId + offset) heading body)
                sections
    in
    { preamble = joinLines preambleLines
    , items = items
    , nextId = firstId + List.length sections
    }


{-| Write the outline as org-mode text. The file's own preamble is kept when it
has a `#+TODO` line; otherwise a `#+TODO` line naming TODO, DOING and DONE comes
first, so Emacs and other org tools know DOING.
-}
toOrg : String -> List Item -> String
toOrg preamble items =
    preambleText preamble ++ String.concat (List.map headline items)


todoSequence : String
todoSequence =
    "#+TODO: "
        ++ String.join " " [ keywordName Todo, keywordName Doing ]
        ++ " | "
        ++ keywordName Done
        ++ "\n"


preambleText : String -> String
preambleText preamble =
    if List.any isTodoLine (linesOf preamble) then
        preamble

    else
        todoSequence ++ "\n" ++ preamble


headline : Item -> String
headline item =
    let
        keyword =
            if String.isEmpty item.word then
                keywordName item.keyword

            else
                item.word

        tags =
            if String.isEmpty item.tags then
                ""

            else
                ":" ++ item.tags ++ ":"

        line =
            String.join " " (List.filter (not << String.isEmpty) [ String.repeat item.level "*", keyword, item.title, tags ])
    in
    line
        ++ "\n"
        ++ keepWithId item.orgId item.keep
        ++ (if String.isEmpty item.description then
                ""

            else
                item.description ++ "\n"
           )


{-| The kept lines, with the item's org id in its property drawer. An id the
file already has is left alone; otherwise it goes in the drawer, or a new one
is made in front of the kept lines.
-}
keepWithId : String -> String -> String
keepWithId orgId keep =
    let
        lines =
            linesOf keep

        idLine =
            ":ID: " ++ orgId
    in
    if String.isEmpty orgId || List.any isIdLine lines then
        keep

    else if List.any (\line -> String.toUpper (String.trim line) == ":PROPERTIES:") lines then
        joinLines (insertAfterDrawer idLine lines)

    else
        joinLines (withDrawer idLine lines)


insertAfterDrawer : String -> List String -> List String
insertAfterDrawer idLine lines =
    case lines of
        line :: rest ->
            if String.toUpper (String.trim line) == ":PROPERTIES:" then
                line :: idLine :: rest

            else
                line :: insertAfterDrawer idLine rest

        [] ->
            []


isIdLine : String -> Bool
isIdLine line =
    String.startsWith ":ID:" (String.toUpper (String.trim line))


{-| The values of the `#+KEYWORD:` lines in the preamble, in order. `keyword`
includes the `#+` and the colon, as in `#+JMAP_DELETED:`.
-}
preambleKeywordValues : String -> String -> List String
preambleKeywordValues keyword preamble =
    linesOf preamble
        |> List.filter (String.startsWith keyword)
        |> List.map (\line -> String.trim (String.dropLeft (String.length keyword) line))


{-| Replace the `#+KEYWORD:` lines of the preamble with one line per value, put at
its top. Other preamble lines are left as they are.
-}
setPreambleKeyword : String -> List String -> String -> String
setPreambleKeyword keyword values preamble =
    let
        others =
            linesOf preamble
                |> List.filter (\line -> not (String.startsWith keyword line))
    in
    joinLines (List.map (\value -> keyword ++ " " ++ value) values ++ others)


isNamed : String -> String -> Bool
isNamed name line =
    String.startsWith (":" ++ name ++ ":") (String.toUpper (String.trim line))


{-| The value of a property in the kept lines of an item, if it has one.
The name is given in capitals, as in `ID`.
-}
propertyOf : String -> String -> Maybe String
propertyOf name keep =
    linesOf keep
        |> List.filter (isNamed name)
        |> List.head
        |> Maybe.map (\line -> String.trim (String.dropLeft (String.length name + 2) (String.trim line)))


{-| Set properties in the kept lines of an item. A value replaces the property
in its place, or adds it to the drawer; an empty value removes it. Nothing else
is changed, so setting what is already there gives the same text.
-}
setProperties : List ( String, String ) -> String -> String
setProperties props keep =
    joinLines (List.foldl setProperty (linesOf keep) props)


setProperty : ( String, String ) -> List String -> List String
setProperty ( name, value ) lines =
    let
        line =
            ":" ++ name ++ ": " ++ value
    in
    if String.isEmpty value then
        List.filter (\found -> not (isNamed name found)) lines

    else if List.any (isNamed name) lines then
        List.map
            (\found ->
                if isNamed name found then
                    line

                else
                    found
            )
            lines

    else if List.any (\found -> String.toUpper (String.trim found) == ":PROPERTIES:") lines then
        insertAfterDrawer line lines

    else
        withDrawer line lines


{-| A new property drawer goes after the planning dates, where org looks for it.
-}
withDrawer : String -> List String -> List String
withDrawer line lines =
    case lines of
        first :: rest ->
            if List.any (\word -> String.startsWith word (String.trim first)) [ "SCHEDULED:", "DEADLINE:", "CLOSED:" ] then
                first :: withDrawer line rest

            else
                ":PROPERTIES:" :: line :: ":END:" :: lines

        [] ->
            [ ":PROPERTIES:", line, ":END:" ]



-- READING


{-| The lines of a text, without the empty line that a final newline leaves behind.
-}
linesOf : String -> List String
linesOf text =
    let
        lines =
            String.split "\n" text
    in
    case List.reverse lines of
        "" :: rest ->
            List.reverse rest

        _ ->
            lines


joinLines : List String -> String
joinLines lines =
    String.concat (List.map (\line -> line ++ "\n") lines)


isTodoLine : String -> Bool
isTodoLine line =
    case String.words line of
        "#+TODO:" :: _ ->
            True

        _ ->
            False


{-| Split the lines into the preamble and the sections. A section is a headline
with the lines under it, up to the next headline.
-}
splitSections : List String -> ( List String, List ( String, List String ) )
splitSections lines =
    let
        step line ( preamble, sections ) =
            if isHeadline line then
                ( preamble, ( line, [] ) :: sections )

            else
                case sections of
                    ( heading, body ) :: rest ->
                        ( preamble, ( heading, line :: body ) :: rest )

                    [] ->
                        ( line :: preamble, sections )

        ( preambleReversed, sectionsReversed ) =
            List.foldl step ( [], [] ) lines
    in
    ( List.reverse preambleReversed
    , sectionsReversed
        |> List.reverse
        |> List.map (\( heading, body ) -> ( heading, List.reverse body ))
    )


{-| The keywords the file declares in its `#+TODO` lines, with the standard three.
-}
knownWords : List String -> List String
knownWords preambleLines =
    [ "TODO", "DOING", "DONE" ]
        ++ List.concatMap
            (\line ->
                case String.words line of
                    "#+TODO:" :: words ->
                        List.filter (\word -> word /= "|") words

                    _ ->
                        []
            )
            preambleLines


isHeadline : String -> Bool
isHeadline line =
    let
        stars =
            starsOf line
    in
    stars > 0 && (String.length line == stars || String.slice stars (stars + 1) line == " ")


starsOf : String -> Int
starsOf line =
    case String.uncons line of
        Just ( '*', rest ) ->
            1 + starsOf rest

        _ ->
            0


type alias Head =
    { level : Int
    , keyword : Keyword
    , word : String
    , title : String
    , tags : String
    }


{-| Read a headline: its stars, its keyword if it has one the file declares,
its title and its tags.
-}
headOf : List String -> String -> Head
headOf known line =
    let
        level =
            starsOf line

        rest =
            String.dropLeft (level + 1) line

        ( first, after ) =
            splitFirst rest

        ( keyword, word, titleText ) =
            if List.member first known then
                ( keywordOf first, wordOf first, after )

            else
                ( Note, "", rest )

        ( title, tags ) =
            titleAndTags titleText
    in
    { level = level, keyword = keyword, word = word, title = title, tags = tags }


keywordOf : String -> Keyword
keywordOf name =
    if name == "DOING" then
        Doing

    else if name == "DONE" then
        Done

    else
        Todo


{-| The keyword as written, when it is not one of the standard three.
-}
wordOf : String -> String
wordOf name =
    if List.member name [ "TODO", "DOING", "DONE" ] then
        ""

    else
        name


{-| The first word and the rest of the text, split at the first space.
-}
splitFirst : String -> ( String, String )
splitFirst text =
    case String.indexes " " text of
        index :: _ ->
            ( String.left index text, String.dropLeft (index + 1) text )

        [] ->
            ( text, "" )


{-| Split a headline's text into its title and its tags. Tags are a last word
such as `:work:home:`; they are returned without the colons, as `work:home`.
-}
titleAndTags : String -> ( String, String )
titleAndTags text =
    let
        trimmed =
            String.trimRight text

        lastWord =
            case List.reverse (String.indexes " " trimmed) of
                index :: _ ->
                    ( String.left index trimmed, String.dropLeft (index + 1) trimmed )

                [] ->
                    ( "", trimmed )
    in
    case lastWord of
        ( before, tagGroup ) ->
            if isTagGroup tagGroup then
                ( String.trim before, String.slice 1 (String.length tagGroup - 1) tagGroup )

            else
                ( String.trim trimmed, "" )


isTagGroup : String -> Bool
isTagGroup word =
    String.length word >= 3 && String.startsWith ":" word && String.endsWith ":" word


{-| Read the lines under a headline. Planning dates and property drawers are
kept as they are; the other lines are the description. The `:ID:` of the
drawer is read too, and is "" when there is none.
-}
sectionOf : List String -> ( String, String, String )
sectionOf lines =
    let
        step line acc =
            let
                trimmed =
                    String.trim line
            in
            if acc.inDrawer then
                { acc | keep = line :: acc.keep, inDrawer = String.toUpper trimmed /= ":END:" }

            else if List.member (String.toUpper trimmed) [ ":PROPERTIES:", ":LOGBOOK:" ] then
                { acc | keep = line :: acc.keep, inDrawer = True }

            else if List.any (\word -> String.startsWith word trimmed) [ "SCHEDULED:", "DEADLINE:", "CLOSED:" ] then
                { acc | keep = line :: acc.keep }

            else
                { acc | body = line :: acc.body }

        result =
            List.foldl step { keep = [], body = [], inDrawer = False } lines
    in
    ( joinLines (List.reverse result.keep)
    , String.join "\n" (List.reverse result.body)
    , List.filter isIdLine result.keep
        |> List.head
        |> Maybe.map (\line -> String.trim (String.dropLeft 4 (String.trim line)))
        |> Maybe.withDefault ""
    )


itemOf : List String -> Int -> String -> List String -> Item
itemOf known id headlineLine body =
    let
        head =
            headOf known headlineLine

        ( keep, description, orgId ) =
            sectionOf body
    in
    { id = id
    , title = head.title
    , description = description
    , keyword = head.keyword
    , level = head.level
    , tags = head.tags
    , keep = keep
    , word = head.word
    , orgId = orgId
    }
