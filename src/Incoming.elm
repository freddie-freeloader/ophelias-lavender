module Incoming exposing (Merged, merge)

{-| Reading a page that was edited in Emacs back into the app (OML0061).

Three versions are compared, thought by thought, matched by `:ID:`: what the app
last wrote (`base`), what it has now (`ours`) and what the file says (`theirs`).
A change made only in Emacs is taken. A thought changed in both places is kept
in both versions (OML0063), and one removed in Emacs is to be dried (OML0064).
What cannot be settled, such as a thought moved to another page, is a clash:
the app keeps its own, and the caller leaves the file as it is.

@docs Merged, merge

-}

import Day exposing (Page)
import Dict exposing (Dict)
import Org
import Outline exposing (Item)
import Set exposing (Set)


{-| The page as it should be now, how many thoughts were changed or added, the
branches removed in Emacs, and how many thoughts could not be settled.
-}
type alias Merged =
    { page : Page
    , changed : Int
    , added : Int
    , dried : List (List Item)
    , clashes : Int
    }


type alias Sofar =
    { resolved : List Item
    , seen : Set String
    , nextId : Int
    , changed : Int
    , added : Int
    , clashes : Int

    -- The other versions, each with the id of the thought it goes after.
    , versions : List ( String, Item )
    }


{-| `elsewhere` are the ids of thoughts on the day's other pages, `nextId` the
first free id of this page, and `millis` the time, for the ids of new thoughts.
`stillThere` are the ids anywhere in the file or the rest of the folder: a
thought whose id is not among them was removed. `movedTo` are the ids the app
already holds in another file: such a thought leaves this page without drying.
-}
merge : { millis : Int, nextId : Int, elsewhere : Set String, stillThere : Set String, movedTo : Set String } -> { base : Page, ours : Page, theirs : Page } -> Merged
merge context { base, ours, theirs } =
    let
        baseById =
            Dict.fromList (List.map (\item -> ( item.orgId, written item )) base.items)

        oursById =
            Dict.fromList (List.map (\item -> ( item.orgId, item )) ours.items)

        step item sofar =
            let
                mine =
                    if item.orgId == "" then
                        -- A headline typed in Emacs has no id yet. It may be one
                        -- that was read in before, under the id it was given here.
                        ours.items
                            |> List.filter
                                (\other ->
                                    not (Dict.member other.orgId baseById)
                                        && not (Set.member other.orgId sofar.seen)
                                        && ( other.title, other.description, other.level )
                                        == ( item.title, item.description, item.level )
                                )
                            |> List.head

                    else
                        Dict.get item.orgId oursById

                keep found =
                    { sofar | resolved = found :: sofar.resolved, seen = Set.insert found.orgId sofar.seen }

                -- Emacs's version, as a thought of its own with an id beside `of_`.
                version of_ =
                    let
                        taken =
                            Set.fromList (List.map .orgId (ours.items ++ theirs.items) ++ List.map (Tuple.second >> .orgId) sofar.versions)

                        free n =
                            if Set.member (of_ ++ "-" ++ String.fromInt n) taken then
                                free (n + 1)

                            else
                                of_ ++ "-" ++ String.fromInt n
                    in
                    { item | id = sofar.nextId, orgId = free 2, keep = withoutId item.keep }

                keepBoth here =
                    let
                        kept =
                            keep here

                        -- It may be here already, from a read that was not written.
                        known =
                            List.any (\other -> String.startsWith (here.orgId ++ "-") other.orgId && says other == says item) ours.items
                    in
                    if known then
                        kept

                    else
                        { kept
                            | versions = ( here.orgId, version here.orgId ) :: kept.versions
                            , nextId = kept.nextId + 1
                            , added = kept.added + 1
                        }
            in
            if Set.member item.orgId sofar.seen || Set.member item.orgId context.elsewhere then
                -- Copied, or moved to another page.
                { sofar | clashes = sofar.clashes + 1 }

            else
                case ( mine, Dict.get item.orgId baseById ) of
                    ( Just here, Just before ) ->
                        if written item == before || written item == written here then
                            keep here

                        else if written here == before then
                            let
                                taken =
                                    keep { item | id = here.id }
                            in
                            { taken | changed = taken.changed + 1 }

                        else
                            keepBoth here

                    ( Just here, Nothing ) ->
                        if item.orgId == "" || written item == written here then
                            keep here

                        else
                            keepBoth here

                    ( Nothing, Just before ) ->
                        -- Deleted here. It stays deleted, unless Emacs changed it too.
                        if written item == before then
                            sofar

                        else
                            let
                                back =
                                    keep (version item.orgId)
                            in
                            { back | nextId = back.nextId + 1, added = back.added + 1 }

                    ( Nothing, Nothing ) ->
                        let
                            new =
                                Outline.giveIds context.millis [ { item | id = sofar.nextId } ]
                                    |> List.head
                                    |> Maybe.withDefault item

                            taken =
                                keep new
                        in
                        { taken | nextId = taken.nextId + 1, added = taken.added + 1 }

        done =
            List.foldl step { resolved = [], seen = Set.empty, nextId = context.nextId, changed = 0, added = 0, clashes = 0, versions = [] } theirs.items

        resolved =
            List.reverse done.resolved

        inTheirs =
            Set.fromList (List.map .orgId theirs.items)

        missing =
            List.filter (\item -> Dict.member item.orgId baseById && not (Set.member item.orgId done.seen) && not (Set.member item.orgId inTheirs)) ours.items

        -- Moved to another file, unchanged here, and already held there.
        ( moved, lost ) =
            List.partition
                (\item ->
                    Set.member item.orgId context.movedTo
                        && Set.member item.orgId context.stillThere
                        && (Dict.get item.orgId baseById == Just (written item))
                )
                missing

        -- A headline without an id may be this thought with its drawer removed.
        unnamed =
            theirs.items |> List.filter (.orgId >> (==) "") |> List.map .title |> Set.fromList

        ( unsure, gone ) =
            List.partition (\item -> Set.member item.orgId context.stillThere || Set.member item.title unnamed) lost

        -- Removed in Emacs and untouched here: it is dried. A change made here
        -- outlasts the removal.
        ( removed, outlasting ) =
            List.partition (\item -> Dict.get item.orgId baseById == Just (written item)) gone

        removedIds =
            Set.fromList (List.map .orgId removed)

        leftIds =
            Set.union removedIds (Set.fromList (List.map .orgId moved))

        stays =
            List.map .orgId (unsure ++ outlasting)

        -- The order of the file is taken when the app has not reordered anything.
        items =
            if List.map .orgId ours.items == List.map .orgId base.items then
                weave resolved ours.items stays

            else
                let
                    updated =
                        Dict.fromList (List.map (\item -> ( item.orgId, item )) resolved)
                in
                weave
                    (ours.items
                        |> List.filter (\item -> not (Set.member item.orgId leftIds))
                        |> List.map (\item -> Dict.get item.orgId updated |> Maybe.withDefault item)
                    )
                    resolved
                    (List.map .orgId resolved)

        ( preamble, preambleClash, preambleChanged ) =
            mergePreamble base.preamble ours.preamble theirs.preamble
    in
    { page = { ours | items = List.foldl beside items done.versions, preamble = preamble }
    , changed = done.changed + preambleChanged
    , added = done.added
    , dried = branches (\item -> Set.member item.orgId removedIds) ours.items
    , clashes = done.clashes + List.length unsure + preambleClash
    }


{-| Put a version after the thought it is a version of, and what is under that.
-}
beside : ( String, Item ) -> List Item -> List Item
beside ( orgId, version ) items =
    case items of
        [] ->
            [ version ]

        item :: rest ->
            if item.orgId == orgId then
                let
                    under =
                        Outline.subtree 0 items
                in
                under ++ ({ version | level = item.level } :: List.drop (List.length under) items)

            else
                item :: beside ( orgId, version ) rest


{-| The removed thoughts, each with the removed thoughts that were under it.
-}
branches : (Item -> Bool) -> List Item -> List (List Item)
branches isRemoved items =
    case items of
        [] ->
            []

        item :: rest ->
            if isRemoved item then
                let
                    under =
                        Outline.subtree 0 items |> List.filter isRemoved
                in
                under :: branches isRemoved (List.drop (List.length (Outline.subtree 0 items)) items)

            else
                branches isRemoved rest


withoutId : String -> String
withoutId =
    Org.setProperties [ ( "ID", "" ) ]


{-| What a thought says, whatever its ids and place.
-}
says : Item -> String
says item =
    written { item | orgId = "", level = 1, keep = withoutId item.keep }


{-| A thought as it is written to a file.
-}
written : Item -> String
written item =
    String.trimRight (Org.toOrg "" [ item ])


{-| Add to `into` those of `from` named in `wanted` that it lacks, each after the
one it follows in `from`.
-}
weave : List Item -> List Item -> List String -> List Item
weave into from wanted =
    let
        add item ( previous, list ) =
            if List.member item.orgId wanted && not (List.any (\other -> other.orgId == item.orgId) list) then
                ( Just item.orgId, after previous item list )

            else
                ( Just item.orgId, list )
    in
    List.foldl add ( Nothing, into ) from |> Tuple.second


after : Maybe String -> Item -> List Item -> List Item
after previous new list =
    case previous of
        Nothing ->
            new :: list

        Just id ->
            case list of
                item :: rest ->
                    if item.orgId == id then
                        item :: new :: rest

                    else
                        item :: after previous new rest

                [] ->
                    [ new ]


{-| The preamble, the clashes in it and the changes taken from it. The `#+TODO`
line of a page is its own: a day file has one for all of its pages.
-}
mergePreamble : String -> String -> String -> ( String, Int, Int )
mergePreamble base ours theirs =
    let
        isTodo =
            String.startsWith "#+TODO:"

        body text =
            String.lines text |> List.filter (not << isTodo) |> String.join "\n" |> String.trim

        todo =
            String.lines ours |> List.filter isTodo |> List.map (\line -> line ++ "\n") |> String.concat
    in
    if body theirs == body base || body theirs == body ours then
        ( ours, 0, 0 )

    else if body ours == body base then
        ( todo
            ++ (if body theirs == "" then
                    ""

                else
                    body theirs ++ "\n"
               )
        , 0
        , 1
        )

    else
        ( ours, 1, 0 )
