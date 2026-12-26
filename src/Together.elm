module Together exposing (plan)

{-| Keeping a device and the garden the same (OML0070).

Three versions are compared: what the two last agreed on (`base`), what this
device has (`here`) and what the Mac holds (`garden`). A change made on one side
is taken, removals included. What changed on both sides is kept from both, so
that nothing is lost.

@docs plan

-}

import Backup
import Day
import Dict exposing (Dict)
import Json.Encode
import Org
import Outline exposing (Item)
import Set exposing (Set)
import Store exposing (DriedBatch, Stored)


{-| The garden as it should be, which the device is to match: what to save here,
and which files to remove.
-}
plan :
    { base : List Stored, here : List Stored, garden : List Stored }
    -> { garden : List Stored, save : List Stored, delete : List String }
plan versions =
    let
        -- A folded id of no thought says nothing, and must not look like a change.
        tidy =
            List.map
                (\stored ->
                    { stored
                        | items = Day.withIds stored.file stored.items
                        , folded = Store.foldedIn stored.items (Set.fromList stored.folded)
                        , savedAt = Nothing
                    }
                )

        here =
            tidy versions.here

        garden =
            tidy versions.garden

        -- An empty side after there was something is a lost store, not a wish
        -- to remove everything.
        base =
            if List.isEmpty here || List.isEmpty garden then
                []

            else
                tidy versions.base

        byName =
            List.map (\stored -> ( stored.file, stored )) >> Dict.fromList

        ( baseBy, hereBy, gardenBy ) =
            ( byName base, byName here, byName garden )

        names =
            Set.fromList (List.map .file here ++ List.map .file garden)

        settle name ( taken, found ) =
            let
                ( b, o, t ) =
                    ( Dict.get name baseBy, Dict.get name hereBy, Dict.get name gardenBy )

                key =
                    Maybe.map (Store.encodeStored >> encoded)

                add file =
                    ( taken, file :: found )

                maybe file =
                    case file of
                        Just one ->
                            add one

                        Nothing ->
                            ( taken, found )
            in
            if key o == key t then
                maybe o

            else if key o == key b then
                maybe t

            else if key t == key b then
                maybe o

            else
                case ( o, t ) of
                    ( Just mine, Just theirs ) ->
                        if b == Nothing && Set.isEmpty (Set.intersect (ids mine) (ids theirs)) then
                            -- Two new pages that happen to share a name: both stay.
                            if List.any (covers mine) garden then
                                add theirs

                            else
                                let
                                    free =
                                        Backup.freeName taken name
                                in
                                ( Set.insert free taken, { mine | file = free } :: theirs :: found )

                        else
                            add (mergeFile b mine theirs)

                    -- A change wins over a removal.
                    ( Just mine, Nothing ) ->
                        add mine

                    ( Nothing, Just theirs ) ->
                        add theirs

                    ( Nothing, Nothing ) ->
                        ( taken, found )

        together =
            Set.foldl settle ( names, [] ) names
                |> Tuple.second
                |> List.sortBy .file

        kept =
            Set.fromList (List.map .file together)

        differs stored =
            Maybe.map (Store.encodeStored >> encoded) (Dict.get stored.file hereBy) /= Just (encoded (Store.encodeStored stored))
    in
    { garden = together
    , save = List.filter differs together
    , delete = List.filter (\name -> not (Set.member name kept)) (List.map .file here)
    }


encoded : Json.Encode.Value -> String
encoded =
    Json.Encode.encode 0


ids : Stored -> Set String
ids stored =
    Set.fromList (List.map .orgId (stored.items ++ Store.driedItems stored.dried))


{-| Whether every thought of `page` is in `other`, as it is.
-}
covers : Stored -> Stored -> Bool
covers page other =
    let
        all stored =
            Set.fromList (List.map (\item -> ( item.orgId, content item )) (stored.items ++ Store.driedItems stored.dried))
    in
    Set.isEmpty (Set.diff (all page) (all other))


{-| What a thought says, without its ids.
-}
content : Item -> String
content item =
    encoded (Store.encodeItems [ { item | id = 0, orgId = "", keep = Org.setProperties [ ( "ID", "" ) ] item.keep } ])


{-| One side's value if only it changed; `mine` wins when both did.
-}
pick : a -> a -> a -> a
pick before mine theirs =
    if mine == before then
        theirs

    else
        mine


mergeFile : Maybe Stored -> Stored -> Stored -> Stored
mergeFile base mine theirs =
    let
        before =
            Maybe.withDefault { mine | items = [], dried = [], preamble = "", folded = [], links = Store.noLinks } base

        items =
            mergeItems before.items mine.items theirs.items

        dried =
            mergeDried before.dried mine.dried theirs.dried

        -- Thoughts that came from the other side may bring a number that is
        -- taken, so they get new ones, and their folding and links go along.
        first =
            Store.nextIdAfter (mine.items ++ Store.driedItems mine.dried)

        mineIds =
            Dict.fromList (List.map (\item -> ( item.orgId, item.id )) (mine.items ++ Store.driedItems mine.dried))

        number item ( next, renamed, done ) =
            case Dict.get item.orgId mineIds of
                Just id ->
                    ( next, renamed, { item | id = id } :: done )

                Nothing ->
                    ( next + 1, Dict.insert item.id next renamed, { item | id = next } :: done )

        renumber list ( next, renamed ) =
            let
                ( after, names, done ) =
                    List.foldl number ( next, renamed, [] ) list
            in
            ( List.reverse done, ( after, names ) )

        ( numbered, afterItems ) =
            renumber items ( first, Dict.empty )

        ( batches, ( _, moved ) ) =
            List.foldl
                (\batch ( done, counter ) ->
                    let
                        ( list, next ) =
                            renumber batch.items counter
                    in
                    ( done ++ [ { batch | items = list } ], next )
                )
                ( [], afterItems )
                dried

        -- The other side's numbers only mean something for what it brought.
        theirsNew id =
            List.any (\item -> item.id == id && not (Dict.member item.orgId mineIds)) theirs.items

        newIds list =
            List.filterMap
                (\id ->
                    if theirsNew id then
                        Dict.get id moved

                    else
                        Nothing
                )
                list
    in
    { mine
        | items = numbered
        , dried = batches
        , preamble = pick before.preamble mine.preamble theirs.preamble
        , folded = pick before.folded mine.folded theirs.folded ++ newIds theirs.folded
        , links =
            Dict.foldl
                (\id link links ->
                    if theirsNew id then
                        Maybe.map (\new -> Dict.insert new link links) (Dict.get id moved) |> Maybe.withDefault links

                    else
                        links
                )
                (pick before.links mine.links theirs.links)
                theirs.links
    }


byId : List Item -> Dict String Item
byId =
    List.map (\item -> ( item.orgId, item )) >> Dict.fromList


{-| The thoughts of both sides. One changed on both is followed by this
device's version of it, as a thought of its own.
-}
mergeItems : List Item -> List Item -> List Item -> List Item
mergeItems base mine theirs =
    let
        ( baseBy, mineBy, theirsBy ) =
            ( byId base, byId mine, byId theirs )

        settle item =
            let
                key =
                    Maybe.map content

                ( b, o, t ) =
                    ( Dict.get item.orgId baseBy, Dict.get item.orgId mineBy, Dict.get item.orgId theirsBy )
            in
            if key o == key t then
                Maybe.map List.singleton o |> Maybe.withDefault []

            else if key o == key b then
                Maybe.map List.singleton t |> Maybe.withDefault []

            else if key t == key b then
                Maybe.map List.singleton o |> Maybe.withDefault []

            else
                case ( o, t ) of
                    ( Just here, Just there ) ->
                        let
                            also =
                                here.orgId ++ "-2"
                        in
                        if Maybe.map content (Dict.get also theirsBy) == Just (content here) then
                            [ there ]

                        else
                            [ there, { here | id = 0, orgId = also, keep = Org.setProperties [ ( "ID", "" ) ] here.keep } ]

                    ( Just here, Nothing ) ->
                        [ here ]

                    ( Nothing, Just there ) ->
                        [ there ]

                    ( Nothing, Nothing ) ->
                        []

        settled list =
            List.map (\item -> ( item.orgId, settle item )) list

        -- The order is taken from the side that changed it.
        ( leading, other ) =
            if List.map .orgId mine == List.map .orgId base then
                ( theirs, mine )

            else
                ( mine, theirs )

        ordered =
            List.concatMap Tuple.second (settled leading)

        -- What the leading side lacks goes after the thought it follows there.
        weave ( id, found ) ( previous, list ) =
            if List.any (\item -> item.orgId == id) list then
                ( Just id, list )

            else
                case found of
                    [] ->
                        ( previous, list )

                    _ ->
                        ( Just id, insertAfter previous found list )
    in
    List.foldl weave ( Nothing, ordered ) (settled other) |> Tuple.second


insertAfter : Maybe String -> List Item -> List Item -> List Item
insertAfter previous new list =
    case previous of
        Nothing ->
            new ++ list

        Just id ->
            case list of
                item :: rest ->
                    if item.orgId == id then
                        item :: new ++ rest

                    else
                        item :: insertAfter previous new rest

                [] ->
                    new


{-| Dried branches, matched by when they were dried.
-}
mergeDried : List DriedBatch -> List DriedBatch -> List DriedBatch -> List DriedBatch
mergeDried base mine theirs =
    let
        by =
            List.map (\batch -> ( batch.driedAt, batch )) >> Dict.fromList

        ( baseBy, mineBy, theirsBy ) =
            ( by base, by mine, by theirs )

        key =
            Maybe.map (\batch -> ( batch.folded, List.map content batch.items ))

        settle stamp =
            let
                ( b, o, t ) =
                    ( Dict.get stamp baseBy, Dict.get stamp mineBy, Dict.get stamp theirsBy )
            in
            if key o == key t then
                o

            else if key o == key b then
                t

            else if key t == key b then
                o

            else
                case ( o, t ) of
                    ( Just here, Just there ) ->
                        Just { there | items = mergeItems [] here.items there.items }

                    ( Nothing, _ ) ->
                        t

                    _ ->
                        o
    in
    (List.map .driedAt mine ++ List.map .driedAt theirs)
        |> Set.fromList
        |> Set.toList
        |> List.filterMap settle
