module Org exposing (Headline, headlinesDecoder, toItems, toOrg)

{-| Reading and writing org-mode text for the outline.

The outline in the app is already an org structure: each item has a level,
and TODO/DONE is its state. So writing org is a plain function here. Reading
org text is done by the orgize glue (see glue/src/orgize.ts), which sends the
headlines back as JSON, and `headlinesDecoder` turns that into `Headline`s.

@docs Headline, headlinesDecoder, toItems, toOrg

-}

import Json.Decode as Decode exposing (Decoder)
import Outline exposing (Item)


{-| One headline as read from an org file. Tags and the raw keyword are not kept.
-}
type alias Headline =
    { level : Int
    , title : String
    , done : Bool
    }


{-| Decode the headline list that the glue's `parseHeadlines` returns.
-}
headlinesDecoder : Decoder (List Headline)
headlinesDecoder =
    Decode.list
        (Decode.map3 Headline
            (Decode.field "level" Decode.int)
            (Decode.field "title" Decode.string)
            (Decode.field "done" Decode.bool)
        )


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
                    , text = found.title
                    , done = found.done
                    , level = found.level
                    }
                )
                headlines
    in
    ( items, firstId + List.length headlines )


{-| Write the outline as org-mode text, one headline per line.
-}
toOrg : List Item -> String
toOrg items =
    items
        |> List.map headline
        |> String.concat


headline : Item -> String
headline item =
    String.repeat item.level "*"
        ++ " "
        ++ (if item.done then "DONE" else "TODO")
        ++ " "
        ++ item.text
        ++ "\n"
