module Backup exposing (plan)

{-| Reading a backup into this address (OML0067). Nothing already here is
written over: a page or file whose name is taken gets a new one, and one whose
thoughts are all here already is left out, so reading twice makes no doubles.

@docs plan

-}

import Json.Decode as Decode
import Rooms
import Set exposing (Set)
import Store exposing (Stored)


{-| The files to save, under the names to save them as. `taken` are the names in
use here, and `here` their saved outlines.
-}
plan : List String -> List Stored -> String -> Result String (List Stored)
plan taken here text =
    case Decode.decodeString decoder text of
        Err _ ->
            Err "That is not a Mental log backup"

        Ok incoming ->
            Ok (List.foldl add ( Set.fromList (taken ++ List.map .file here), here, [] ) incoming |> (\( _, _, found ) -> List.reverse found))


decoder : Decode.Decoder (List Stored)
decoder =
    Decode.field "app" Decode.string
        |> Decode.andThen
            (\app ->
                if app == "mental-log" then
                    Decode.field "files" (Decode.list Store.storedDecoder)

                else
                    Decode.fail "another app"
            )


add : Stored -> ( Set String, List Stored, List Stored ) -> ( Set String, List Stored, List Stored )
add file (( names, present, found ) as sofar) =
    let
        wanted =
            thoughts file
    in
    if Set.isEmpty wanted || List.any (\other -> Set.isEmpty (Set.diff wanted (thoughts other))) present then
        sofar

    else
        let
            renamed =
                { file | file = freeName names file.file }
        in
        ( Set.insert renamed.file names, renamed :: present, renamed :: found )


thoughts : Stored -> Set ( String, String, String )
thoughts file =
    (file.items ++ Store.driedItems file.dried)
        |> List.map (\item -> ( item.orgId, item.title, item.description ))
        |> Set.fromList


freeName : Set String -> String -> String
freeName taken name =
    if not (Set.member name taken) then
        name

    else
        let
            candidate number =
                if Rooms.isDatedPage name then
                    String.left 10 name ++ " thoughts " ++ String.fromInt (number + 1) ++ ".org"

                else
                    String.replace ".org" "" name
                        ++ (if number == 1 then
                                " (imported).org"

                            else
                                " (imported " ++ String.fromInt number ++ ").org"
                           )
        in
        List.range 1 1000
            |> List.map candidate
            |> List.filter (\free -> not (Set.member free taken))
            |> List.head
            |> Maybe.withDefault name
