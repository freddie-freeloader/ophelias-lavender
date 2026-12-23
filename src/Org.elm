module Org exposing (Headline, headlinesDecoder, toItems, toOrg)

{-| Reading and writing org-mode text for the outline.

A task is an org headline; its description is the body text under it, one line.
Writing org is a plain function here. Reading org text is done by the orgize
glue (see glue/src/orgize.ts), which sends the headlines back as JSON, and
`headlinesDecoder` turns that into `Headline`s.

@docs Headline, headlinesDecoder, toItems, toOrg

-}

import Json.Decode as Decode exposing (Decoder)
import Outline exposing (Item, Keyword(..), keywordFromName, keywordName)


{-| One headline as read from an org file. Tags are not kept.
`description` is the body text under the headline, with its line breaks kept.
-}
type alias Headline =
    { level : Int
    , title : String
    , description : String
    , keyword : Keyword
    }


{-| Decode the headline list that the glue's `parseHeadlines` returns.
A headline with no keyword, or one the app does not know, reads as TODO.
-}
headlinesDecoder : Decoder (List Headline)
headlinesDecoder =
    Decode.list
        (Decode.map4 Headline
            (Decode.field "level" Decode.int)
            (Decode.field "title" Decode.string)
            (Decode.field "description" Decode.string)
            (Decode.field "keyword" (Decode.nullable Decode.string |> Decode.map keywordOf))
        )


keywordOf : Maybe String -> Keyword
keywordOf name =
    name
        |> Maybe.withDefault "TODO"
        |> keywordFromName


{-| Give headlines ids, counting up from `firstId`.
Returns the items and the next free id.
-}
toItems : Int -> List Headline -> ( List Item, Int )
toItems firstId headlines =
    let
        items =
            List.indexedMap
                (\offset found ->
                    { id = firstId + offset
                    , title = found.title
                    , description = found.description
                    , keyword = found.keyword
                    , level = found.level
                    }
                )
                headlines
    in
    ( items, firstId + List.length headlines )


{-| Write the outline as org-mode text: a `#+TODO` line that names the keywords
in order (so Emacs and other org tools know DOING), then each headline, then its
description on the next line when there is one.
-}
toOrg : List Item -> String
toOrg items =
    todoSequence ++ "\n" ++ (items |> List.map headline |> String.concat)


todoSequence : String
todoSequence =
    "#+TODO: "
        ++ String.join " " [ keywordName Todo, keywordName Doing ]
        ++ " | "
        ++ keywordName Done
        ++ "\n"


headline : Item -> String
headline item =
    String.repeat item.level "*"
        ++ " "
        ++ keywordName item.keyword
        ++ " "
        ++ item.title
        ++ "\n"
        ++ (if String.isEmpty item.description then "" else item.description ++ "\n")
