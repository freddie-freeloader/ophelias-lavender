module Files exposing (create, normalizeName)

{-| Starting a new, empty file. The name is kept with `.org` at the end, and
a name that is already in the list is refused rather than replaced.

@docs create, normalizeName

-}

import Dict
import History
import Load
import Model exposing (Model)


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
                , pendingOpen = Nothing
                , files = Load.addFile name model.files
                , status = "Created " ++ name
            }
