module Day exposing (Page, fileName, pagesOf, toDay, withIds)

{-| A day as one org-roam daily file (OML0058).

The file has its own `:ID:` and `#+title:`, and each page is a top-level
headline with its thoughts one level below. A page's headline names the page in
`:ML_PAGE:`, so it can be found again when it was renamed in Emacs.

@docs Page, fileName, pagesOf, toDay, withIds

-}

import Org
import Outline exposing (Item, Keyword(..))


{-| One page: its file name in the app, the text before its first thought, and
its thoughts.
-}
type alias Page =
    { name : String
    , preamble : String
    , items : List Item
    }


{-| Where a day is saved in the org-roam folder. `date` is `YYYY-MM-DD`.
-}
fileName : String -> String
fileName date =
    "daily/" ++ date ++ ".org"


{-| Write the pages of a day. `existing` is the day's file as it is now, or "".
Its preamble and every headline that is not one of these pages are kept as they
are; a page already there is replaced in its place, and a new one goes last.
-}
toDay : String -> String -> List Page -> String
toDay date existing pages =
    let
        parsed =
            Org.parse 1 existing

        preamble =
            (if existing == "" then
                "#+title: " ++ date ++ "\n#+TODO: TODO DOING | DONE\n\n"

             else
                parsed.preamble
            )
                |> withId ("ml-day-" ++ date)
                |> withWords (customWords pages)

        trees =
            List.foldl (putPage date) (treesOf parsed.items) pages
    in
    Org.toOrg preamble (List.concat trees)


{-| Give the thoughts that have no id one made from the page's name, so that it
is the same each time. Thoughts saved by older versions have none, and they are
matched by id when the folder is read back.
-}
withIds : String -> List Item -> List Item
withIds name items =
    Outline.giveIds (String.foldl (\char sum -> modBy 1000000007 (sum * 31 + Char.toCode char)) 7 name) items


{-| The pages in a day file. Headlines written in Emacs beside the pages are not
pages; `toDay` keeps them.
-}
pagesOf : String -> List Page
pagesOf text =
    Org.parse 1 text
        |> .items
        |> treesOf
        |> List.filterMap pageOf


pageOf : List Item -> Maybe Page
pageOf tree =
    case tree of
        heading :: below ->
            Org.propertyOf "ML_PAGE" heading.keep
                |> Maybe.map
                    (\name ->
                        { name = name
                        , preamble =
                            if heading.description == "" then
                                ""

                            else
                                heading.description ++ "\n"
                        , items = List.map (\item -> { item | level = max 1 (item.level - 1) }) below
                        }
                    )

        [] ->
            Nothing


{-| The items cut into top-level headlines, each with everything under it.
-}
treesOf : List Item -> List (List Item)
treesOf items =
    List.foldr
        (\item ( open, trees ) ->
            if item.level <= 1 then
                ( [], (item :: open) :: trees )

            else
                ( item :: open, trees )
        )
        ( [], [] )
        items
        |> (\( open, trees ) ->
                if List.isEmpty open then
                    trees

                else
                    open :: trees
           )


putPage : String -> Page -> List (List Item) -> List (List Item)
putPage date page trees =
    let
        isThis tree =
            Maybe.map .name (pageOf tree) == Just page.name

        below =
            List.map (\item -> { item | level = item.level + 1 }) page.items

        written heading =
            { heading | description = preambleBody page.preamble } :: below
    in
    if List.any isThis trees then
        List.map
            (\tree ->
                case ( isThis tree, tree ) of
                    ( True, heading :: _ ) ->
                        written heading

                    _ ->
                        tree
            )
            trees

    else
        trees ++ [ written (newHeading date page.name) ]


newHeading : String -> String -> Item
newHeading date name =
    { id = 0
    , title = "Page " ++ pageNumber date name
    , description = ""
    , keyword = Note
    , level = 1
    , tags = ""
    , keep = Org.setProperties [ ( "ML_PAGE", name ) ] ""
    , word = ""
    , orgId = ""
    }


{-| `2026-12-24 thoughts 2.org` is page 2; a day's first page has no number.
-}
pageNumber : String -> String -> String
pageNumber date name =
    let
        rest =
            name
                |> String.replace (date ++ " thoughts") ""
                |> String.replace ".org" ""
                |> String.trim
    in
    if rest == "" then
        "1"

    else
        rest


{-| A page's preamble as the text under its headline. Its `#+TODO` line is left
out, because the day has one for all of its pages.
-}
preambleBody : String -> String
preambleBody preamble =
    String.lines preamble
        |> List.filter (\line -> not (String.startsWith "#+TODO:" line))
        |> String.join "\n"
        |> String.trim


{-| The preamble with a file `:ID:`, which org wants at the very top. An id the
file has is kept.
-}
withId : String -> String -> String
withId id preamble =
    if Org.propertyOf "ID" preamble == Nothing then
        Org.setProperties [ ( "ID", id ) ] preamble

    else
        preamble


customWords : List Page -> List String
customWords pages =
    List.concatMap (.items >> List.map .word) pages
        |> List.filter (\word -> word /= "")


{-| The preamble with a `#+TODO` line that declares these keywords too. The line
goes last, so the property drawer stays at the top.
-}
withWords : List String -> String -> String
withWords words preamble =
    let
        lines =
            String.lines (String.trimRight preamble)

        isTodo =
            String.startsWith "#+TODO:"

        declared =
            List.concatMap String.words (List.filter isTodo lines)

        missing =
            List.foldl
                (\word found ->
                    if List.member word declared || List.member word found then
                        found

                    else
                        found ++ [ word ]
                )
                []
                words

        add line =
            case String.split "|" line of
                [ open, done ] ->
                    String.join " " (String.trimRight open :: missing) ++ " |" ++ done

                _ ->
                    String.join " " (line :: missing)

        addToFirst remaining =
            case remaining of
                line :: rest ->
                    if isTodo line then
                        add line :: rest

                    else
                        line :: addToFirst rest

                [] ->
                    []

        result =
            if not (List.any isTodo lines) then
                lines ++ [ String.join " " ([ "#+TODO: TODO DOING" ] ++ missing ++ [ "| DONE" ]) ]

            else if List.isEmpty missing then
                lines

            else
                addToFirst lines
    in
    String.join "\n" result ++ "\n\n"
