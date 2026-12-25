module Notes exposing (Note, decoder, linking, matching, parse, readable, targets)

{-| Notes written in Emacs, in the org-roam folder (OML0060).

A note is a file with an `:ID:` of its own, before its first headline. It can be
linked to and it can link to thoughts. A file without one is left alone. The
app only reads notes; it never writes to them.

@docs Note, decoder, linking, matching, parse, readable, targets

-}

import Json.Decode as Decode
import Links
import Outline exposing (Item)


{-| One note: its id and title, where it is, and the ids it links to.
-}
type alias Note =
    { id : String
    , title : String
    , path : String
    , links : List String
    , body : String
    }


{-| The note in a file, if it is one. The days this app saves are not notes.
-}
parse : String -> String -> Maybe Note
parse path text =
    let
        lines =
            String.lines text

        top =
            beforeHeadline lines

        value prefix =
            top
                |> List.filterMap
                    (\line ->
                        let
                            trimmed =
                                String.trim line
                        in
                        if String.startsWith prefix (String.toUpper trimmed) then
                            Just (String.trim (String.dropLeft (String.length prefix) trimmed))

                        else
                            Nothing
                    )
                |> List.head
                |> Maybe.withDefault ""

        id =
            value ":ID:"

        title =
            value "#+TITLE:"
    in
    if id == "" || String.startsWith "ml-day-" id then
        Nothing

    else
        Just
            { id = id
            , title =
                if title == "" then
                    fileTitle path

                else
                    title
            , path = path
            , links = idLinks text
            , body = readable text
            }


beforeHeadline : List String -> List String
beforeHeadline lines =
    case lines of
        line :: rest ->
            if isHeadline line then
                []

            else
                line :: beforeHeadline rest

        [] ->
            []


isHeadline : String -> Bool
isHeadline line =
    case String.words line of
        first :: _ :: _ ->
            String.startsWith "*" line && String.all ((==) '*') first

        _ ->
            False


fileTitle : String -> String
fileTitle path =
    String.split "/" path
        |> List.reverse
        |> List.head
        |> Maybe.withDefault path
        |> String.replace ".org" ""


{-| A note's words as they are read: without property drawers and `#+` lines,
and with each link shown by its words.
-}
readable : String -> String
readable text =
    let
        keep line ( inDrawer, kept ) =
            let
                word =
                    String.toUpper (String.trim line)
            in
            if inDrawer then
                ( word /= ":END:", kept )

            else if word == ":PROPERTIES:" then
                ( True, kept )

            else if String.startsWith "#+" word then
                ( False, kept )

            else
                ( False, line :: kept )
    in
    List.foldl keep ( False, [] ) (String.lines text)
        |> Tuple.second
        |> List.reverse
        |> String.join "\n"
        |> nameBareLinks
        |> Links.display
        |> String.trim


{-| A link with no words of its own would show as an id, so it says what it is.
-}
nameBareLinks : String -> String
nameBareLinks text =
    case String.split "[[id:" text of
        first :: rest ->
            first
                ++ String.concat
                    (List.map
                        (\part ->
                            case String.split "]" part of
                                _ :: "" :: after ->
                                    "(a link)" ++ String.join "]" after

                                _ ->
                                    "[[id:" ++ part
                        )
                        rest
                    )

        [] ->
            text


{-| The ids in every `[[id:…]]` link, with or without words of its own.
-}
idLinks : String -> List String
idLinks text =
    String.split "[[id:" text
        |> List.drop 1
        |> List.filterMap (String.split "]" >> List.head)


{-| The notes in the files `folder.js` read, by title.
-}
decoder : Decode.Decoder (List Note)
decoder =
    Decode.list
        (Decode.map2 parse
            (Decode.field "path" Decode.string)
            (Decode.field "text" Decode.string)
        )
        |> Decode.map (List.filterMap identity >> List.sortBy (.title >> String.toLower))


{-| The ids a thought links to.
-}
targets : Item -> List String
targets item =
    Links.targetIds (item.title ++ " " ++ item.description)


{-| The notes that are linked with a thought, whichever side wrote the link.
-}
linking : List Note -> Item -> List Note
linking notes item =
    let
        mine =
            targets item
    in
    List.filter
        (\note ->
            List.member note.id mine || (item.orgId /= "" && List.member item.orgId note.links)
        )
        notes


{-| The notes to offer for a thought: not linked with it yet, and with every
typed word in the title or the file's name.
-}
matching : String -> List Note -> Item -> List Note
matching typed notes item =
    let
        words =
            String.words (String.toLower typed)

        linked =
            linking notes item

        fits note =
            let
                text =
                    String.toLower (note.title ++ " " ++ note.path)
            in
            List.all (\word -> String.contains word text) words
    in
    List.filter (\note -> not (List.member note linked) && fits note) notes
