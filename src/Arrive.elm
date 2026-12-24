module Arrive exposing (apply, gathered)

{-| The app's part in a round of staying together (OML0070). `index.html` talks
to the Mac; this decides what the garden becomes and puts the other devices'
changes into the app, never into a page while it is being written on.

@docs apply, gathered

-}

import Json.Decode as Decode
import Json.Encode as Encode
import Load
import Model exposing (Mode(..), Model)
import Set
import Store exposing (Stored)
import Together


writing : Model -> Bool
writing model =
    case model.mode of
        Insert ->
            True

        Editing _ _ ->
            True

        _ ->
            False


{-| The open page as the screen has it, which may be newer than the store.
-}
current : Model -> Stored -> Stored
current model stored =
    if stored.file == model.fileName then
        { stored | items = model.items, preamble = model.preamble, links = model.links, dried = model.dried, folded = Set.toList model.folded }

    else
        stored


{-| Answer what was gathered with what the garden should be and what has to
change here.
-}
gathered : Decode.Value -> Model -> Encode.Value
gathered value model =
    let
        files name =
            Decode.field name (Decode.list Store.storedDecoder)

        outcome text =
            ( "outcome", Encode.string text )
    in
    case Decode.decodeValue (Decode.map3 (\base here garden -> { base = base, here = here, garden = garden }) (files "base") (files "here") (files "garden")) value of
        Err _ ->
            Encode.object [ outcome "unreadable" ]

        Ok versions ->
            let
                found =
                    Together.plan { versions | here = List.map (current model) versions.here }

                plain =
                    List.sortBy .file >> Encode.list (\stored -> Store.encodeStored { stored | savedAt = Nothing }) >> Encode.encode 0
            in
            Encode.object
                [ outcome "planned"
                , ( "same", Encode.bool (plain found.garden == plain versions.garden) )
                , ( "files", Encode.list Store.encodeStored found.garden )
                , ( "save", Encode.list Store.encodeStored found.save )
                , ( "delete", Encode.list Encode.string found.delete )
                ]


{-| The model with the changes in it, and what to save and remove. `Nothing`
while the page being written on would change: a later round brings it.
-}
apply : Decode.Value -> Model -> Maybe ( Model, List Stored, List String )
apply value model =
    let
        decoder =
            Decode.map2 Tuple.pair
                (Decode.field "save" (Decode.list Store.storedDecoder))
                (Decode.field "delete" (Decode.list Decode.string))
    in
    case Decode.decodeValue decoder value of
        Err _ ->
            Nothing

        Ok ( saves, deletes ) ->
            if writing model && List.member model.fileName (deletes ++ List.map .file saves) then
                Nothing

            else
                let
                    opened =
                        case List.filter (\stored -> stored.file == model.fileName) saves of
                            stored :: _ ->
                                show stored model

                            [] ->
                                if List.member model.fileName deletes then
                                    show (Stored "" Nothing [] Store.noLinks "" [] []) model

                                else
                                    model
                in
                Just
                    ( { opened
                        | files =
                            List.foldl (.file >> Load.addFile) model.files saves
                                |> List.filter (\name -> not (List.member name deletes))
                      }
                    , saves
                    , deletes
                    )


{-| Show a page as it came. Undo starts afresh, so that it cannot take back what
was written on another device.
-}
show : Stored -> Model -> Model
show stored model =
    { model
        | fileName = stored.file
        , items = stored.items
        , preamble = stored.preamble
        , links = stored.links
        , dried = stored.dried
        , folded = Set.fromList stored.folded
        , nextId = max model.nextId (Store.nextIdAfter (stored.items ++ Store.driedItems stored.dried))
        , cursor = min model.cursor (max 0 (List.length stored.items - 1))
        , zoomed = Nothing
        , undo = []
        , redo = []
    }
