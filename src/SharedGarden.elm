module SharedGarden exposing (join, plan)

{-| Joining the shared garden on the Mac (OML0069). What this device has is added
beside what is there, and the two are then the same. Staying in step afterwards
is OML0070.

@docs join, plan

-}

import Backup
import Json.Decode as Decode
import Json.Encode as Encode
import Set exposing (Set)
import Store exposing (Stored)


{-| `garden` is what the Mac holds and `here` what this device has. The answer is
the garden with this device's pages beside it, and what to save here so that the
device matches. Pages under new names come first, so that a page is saved under
its new name before the garden's page takes the old one.
-}
plan : List Stored -> List Stored -> { garden : List Stored, save : List Stored }
plan garden here =
    let
        -- Flowers, keywords and the rest count here: a page that differs at all
        -- is kept beside, not replaced.
        added =
            Backup.addBeside whole (List.map .file garden) garden here

        together =
            garden ++ added

        differs stored =
            List.all (\other -> other.file /= stored.file || Store.encodeStored other /= Store.encodeStored stored) here
    in
    { garden = together
    , save = added ++ garden |> List.filter differs
    }


whole : Stored -> Set String
whole stored =
    let
        one dried item =
            Encode.encode 0 (Encode.list identity [ Encode.bool dried, Store.encodeItems [ { item | id = 0 } ] ])
    in
    Set.fromList (List.map (one False) stored.items ++ List.map (one True) (Store.driedItems stored.dried))


{-| The answer to what was gathered from the Mac and from this device.
-}
join : Decode.Value -> Maybe Encode.Value
join value =
    let
        decoder =
            Decode.map3 (\version garden here -> ( version, plan garden here ))
                (Decode.field "version" Decode.int)
                (Decode.field "garden" (Decode.list Store.storedDecoder))
                (Decode.field "here" (Decode.list Store.storedDecoder))
    in
    Decode.decodeValue decoder value
        |> Result.toMaybe
        |> Maybe.map
            (\( version, found ) ->
                Encode.object
                    [ ( "version", Encode.int version )
                    , ( "files", Encode.list Store.encodeStored found.garden )
                    , ( "save", Encode.list Store.encodeStored found.save )
                    ]
            )
