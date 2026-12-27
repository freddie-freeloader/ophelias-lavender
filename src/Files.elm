module Files exposing (create, normalizeName, nameNewPage, nameUnnamedPage, pageOf)

{-| Starting a new, empty file. The name is kept with `.org` at the end, and
a name that is already in the list is refused rather than replaced.

@docs create, normalizeName, nameNewPage, nameUnnamedPage, pageOf

-}

import Dict
import History
import Load
import Model exposing (Model)
import Set
import Time
import Timestamp


{-| The name of a new page started at `posix`: the local date, then
`thoughts.org`. A second page that day gets `2`, a third `3`, and so on, so a
name that is already in the list is never reused.
-}
nameNewPage : Time.Zone -> Time.Posix -> List String -> String
nameNewPage zone posix names =
    let
        date =
            Timestamp.localDate zone posix

        candidates =
            pageOf date :: List.map (\n -> date ++ " thoughts " ++ String.fromInt n ++ ".org") (List.range 2 1000)
    in
    candidates
        |> List.filter (\name -> not (List.member name names))
        |> List.head
        |> Maybe.withDefault (pageOf date)


{-| The first page of a day.
-}
pageOf : String -> String
pageOf date =
    date ++ " thoughts.org"


{-| An unnamed page that has its first thought gets a name, and is added to the
file list. A page with no thoughts stays unnamed, so it is not saved.
-}
nameUnnamedPage : Time.Zone -> Time.Posix -> Model -> Model
nameUnnamedPage zone posix model =
    if model.fileName == "" && not (List.isEmpty model.items) then
        let
            name =
                nameNewPage zone posix model.files
        in
        { model | fileName = name, files = Load.addFile name model.files, status = "Named the page " ++ name }

    else
        model


{-| The file name as it is saved: trimmed, with `.org` added when it is missing.
An empty name stays empty.
-}
normalizeName : String -> String
normalizeName raw =
    let
        trimmed =
            String.trim raw
    in
    if trimmed == "" then
        ""

    else if String.endsWith ".org" trimmed then
        trimmed

    else
        trimmed ++ ".org"


{-| Switch to a new, empty file. The change is saved by the update function,
because the file name changed.
-}
create : String -> Model -> Model
create raw model =
    let
        name =
            normalizeName raw
    in
    if name == "" then
        { model | status = "Give the file a name, like :new notes.org" }

    else if List.member name model.files then
        { model | status = name ++ " already exists; pick it from the list" }

    else
        History.clear
            { model
                | fileName = name
                , items = []
                , links = Dict.empty
                , nextId = 1
                , cursor = 0
                , preamble = ""

                -- A new file starts with its own empty book.
                , dried = []
                , folded = Set.empty
                , capturing = False
                , pendingOpen = Nothing
                , files = Load.addFile name model.files
                , status = "Created " ++ name
            }
