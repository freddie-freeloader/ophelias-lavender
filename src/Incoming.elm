module Incoming exposing (Merged, merge)

{-| Reading a page that was edited in Emacs back into the app (OML0061).

Three versions are compared, thought by thought, matched by `:ID:`: what the app
last wrote (`base`), what it has now (`ours`) and what the file says (`theirs`).
A change made only in Emacs is taken. Anything else that does not agree is a
clash: the app keeps its own version, and the caller leaves the file as it is.

@docs Merged, merge

-}

import Day exposing (Page)
import Dict exposing (Dict)
import Org
import Outline exposing (Item)
import Set exposing (Set)


{-| The page as it should be now, how many thoughts were changed or added, and
how many could not be settled.
-}
type alias Merged =
    { page : Page
    , changed : Int
    , added : Int
    , clashes : Int
    }


type alias Sofar =
    { resolved : List Item
    , seen : Set String
    , nextId : Int
    , changed : Int
    , added : Int
    , clashes : Int
    }


{-| `elsewhere` are the ids of thoughts on the day's other pages, `nextId` the
first free id of this page, and `millis` the time, for the ids of new thoughts.
-}
merge : { millis : Int, nextId : Int, elsewhere : Set String } -> { base : Page, ours : Page, theirs : Page } -> Merged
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

                clash found =
                    let
                        kept =
                            keep found
                    in
                    { kept | clashes = kept.clashes + 1 }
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
                            clash here

                    ( Just here, Nothing ) ->
                        if item.orgId == "" || written item == written here then
                            keep here

                        else
                            clash here

                    ( Nothing, Just before ) ->
                        -- Deleted here. It stays deleted, unless Emacs changed it too.
                        if written item == before then
                            sofar

                        else
                            { sofar | clashes = sofar.clashes + 1 }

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
            List.foldl step { resolved = [], seen = Set.empty, nextId = context.nextId, changed = 0, added = 0, clashes = 0 } theirs.items

        resolved =
            List.reverse done.resolved

        inTheirs =
            Set.fromList (List.map .orgId theirs.items)

        removedThere =
            List.filter (\item -> Dict.member item.orgId baseById && not (Set.member item.orgId done.seen) && not (Set.member item.orgId inTheirs)) ours.items

        -- The order of the file is taken when the app has not reordered anything.
        items =
            if List.map .orgId ours.items == List.map .orgId base.items then
                weave resolved ours.items (List.map .orgId removedThere)

            else
                let
                    updated =
                        Dict.fromList (List.map (\item -> ( item.orgId, item )) resolved)
                in
                weave (List.map (\item -> Dict.get item.orgId updated |> Maybe.withDefault item) ours.items)
                    resolved
                    (List.map .orgId resolved)

        ( preamble, preambleClash, preambleChanged ) =
            mergePreamble base.preamble ours.preamble theirs.preamble
    in
    { page = { ours | items = items, preamble = preamble }
    , changed = done.changed + preambleChanged
    , added = done.added
    , clashes = done.clashes + List.length removedThere + preambleClash
    }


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
