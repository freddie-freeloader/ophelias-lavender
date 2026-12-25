module Complete exposing (Offer, accept, matches, offer, opening)

{-| Names offered while a link is being written: typing `[[` opens a short list
of the page's thoughts, the ones `Links.settle` can link to.

@docs Offer, accept, matches, offer, opening

-}

import Buffer
import Links
import Model exposing (Mode(..), Model)


{-| The names to offer, and the one the keys are on.
-}
type alias Offer =
    { names : List String
    , at : Int
    , start : Int
    }


{-| The `[[` still open before the caret, and what was typed after it.
-}
opening : Int -> String -> Maybe { start : Int, query : String }
opening caret text =
    let
        before =
            String.left caret text
    in
    case List.reverse (String.indexes "[[" before) of
        start :: _ ->
            let
                query =
                    String.dropLeft (start + 2) before
            in
            if String.contains "]" query || String.contains "\n" query || String.startsWith "id:" query then
                Nothing

            else
                Just { start = start, query = query }

        [] ->
            Nothing


{-| Up to five titles that hold the query, those that start with it first. A
title with a link of its own cannot be named, so it is left out.
-}
matches : String -> List String -> List String
matches query titles =
    let
        wanted =
            String.toLower query

        unique title found =
            if title == "" || String.contains "[" title || String.contains "]" title || List.member title found then
                found

            else
                found ++ [ title ]

        ( first, rest ) =
            List.foldl unique [] titles
                |> List.filter (String.toLower >> String.contains wanted)
                |> List.partition (String.toLower >> String.startsWith wanted)
    in
    List.take 5 (first ++ rest)


{-| What is offered now, if the field is being typed in at a `[[`.
-}
offer : Model -> Maybe Offer
offer model =
    let
        typing =
            model.fieldInsert
                && (case model.mode of
                        Insert ->
                            True

                        Editing _ _ ->
                            True

                        _ ->
                            False
                   )

        others =
            case model.mode of
                Editing edited _ ->
                    List.filter (\item -> item.id /= edited) model.items

                _ ->
                    model.items
    in
    if not typing then
        Nothing

    else
        opening (Buffer.caret model.field) (Buffer.toString model.field)
            |> Maybe.andThen
                (\open ->
                    let
                        names =
                            matches open.query (List.map (.title >> Links.takeTags >> Tuple.first) others)
                    in
                    if List.isEmpty names || model.namesClosed == Just open.start then
                        Nothing

                    else
                        Just
                            { names = names
                            , at = modBy (List.length names) model.nameAt
                            , start = open.start
                            }
                )


{-| The text with `[[name]]` in place of what was typed, and where the caret goes.
-}
accept : String -> Int -> Int -> String -> ( String, Int )
accept name start caret text =
    let
        link =
            "[[" ++ name ++ "]]"

        rest =
            String.dropLeft caret text

        after =
            if String.startsWith "]]" rest then
                String.dropLeft 2 rest

            else
                rest
    in
    ( String.left start text ++ link ++ after, start + String.length link )
