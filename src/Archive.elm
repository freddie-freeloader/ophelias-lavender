module Archive exposing (text)

{-| The dried thoughts of a file as an org archive, in org's own form: each dried
branch is a headline with its `ARCHIVE_` properties, so Emacs can read it as an
archive (`home.org_archive` for `home.org`).

@docs text

-}

import Org
import Outline
import Store exposing (DriedBatch)
import Time
import Timestamp


{-| The archive text of a file's dried batches, oldest first.
-}
text : Time.Zone -> String -> List DriedBatch -> String
text zone file batches =
    List.map (batchText zone file) batches
        |> String.concat


stem : String -> String
stem file =
    if String.endsWith ".org" file then
        String.dropRight 4 file

    else
        file


batchText : Time.Zone -> String -> DriedBatch -> String
batchText zone file batch =
    case batch.items of
        [] ->
            ""

        root :: under ->
            let
                props =
                    [ ( "ARCHIVE_TIME", "[" ++ Timestamp.localDate zone (Time.millisToPosix batch.driedAt) ++ "]" )
                    , ( "ARCHIVE_FILE", file )
                    , ( "ARCHIVE_CATEGORY", stem file )
                    , ( "ARCHIVE_TODO", Outline.keywordName root.keyword )
                    ]

                rooted =
                    { root | keep = Org.setProperties props root.keep }
            in
            Org.toOrg "" (rooted :: under)
