module Rooms exposing (arrive, canUndoDry, isDatedPage, keepCatching, newPage, showLoaded)

{-| Moving between the rooms. The quiet rooms (Catch, the garden, a thought, earlier
pages and the book) are the front door; Files, the outliner, is entered on purpose
(`tending`).

@docs arrive, canUndoDry, isDatedPage, keepCatching, newPage, showLoaded

-}

import Dict
import Editor
import History
import Model exposing (Mode(..), Model, Show(..))
import Set


{-| The app as it opens: an empty page with its field ready.
-}
arrive : Model -> Model
arrive model =
    keepCatching { model | tending = False, status = "" }


{-| In Catch there is always a field to type into. Leaving it any other way than to
the garden opens a new one at the end of the page. A page that is not for catching
thoughts is shown in Files instead.
-}
keepCatching : Model -> Model
keepCatching model =
    if model.tending || model.resting || model.mode /= Normal then
        model

    else if not model.capturing then
        { model | tending = True }

    else
        let
            typing =
                Editor.startInsert (List.length model.items) 1 model
        in
        { typing | status = "" }


{-| A page named by its day, such as `2026-12-23 thoughts 2.org`.
-}
isDatedPage : String -> Bool
isDatedPage name =
    String.slice 4 5 name
        == "-"
        && String.slice 7 8 name
        == "-"
        && String.slice 10 19 name
        == " thoughts"
        && String.toInt (String.left 4 name)
        /= Nothing


{-| Leave this page, which is saved already, for a new empty one.
-}
newPage : Model -> Model
newPage model =
    keepCatching
        (History.clear
            { model
                | fileName = ""
                , items = []
                , links = Dict.empty
                , preamble = ""
                , dried = []
                , folded = Set.empty
                , cursor = 0
                , nextId = 1
                , capturing = True
                , mode = Normal
                , tending = False
                , resting = False
                , looking = False
                , book = False
                , bookOpen = Nothing
                , flower = Nothing
                , flowerTrail = []
                , appended = Nothing
                , pendingShow = Nothing
                , zoomed = Nothing
                , search = Nothing
                , results = Nothing
                , picks = []
                , status = ""
            }
        )


{-| A page read from the quiet rooms has arrived: show what was asked for. A dated
page is one you can keep catching on; a named file is tended in Files.
-}
showLoaded : Show -> Model -> Model
showLoaded show model =
    let
        dated =
            isDatedPage model.fileName

        shown =
            { model
                | pendingShow = Nothing
                , resting = True
                , looking = False
                , flower = Nothing
                , flowerTrail = []
                , backlinks = []
                , mode = Normal
                , capturing = dated
                , tending = not dated
                , status = ""
            }
    in
    case show of
        ShowGarden ->
            { shown | book = False, bookOpen = Nothing }

        ShowFlower id ->
            { shown | book = False, bookOpen = Nothing, flower = Just id }

        ShowBatch stamp ->
            { shown | book = True, bookOpen = Just stamp }


{-| Whether the latest change was a drying, so that it can be taken straight back.
-}
canUndoDry : Model -> Bool
canUndoDry model =
    case model.undo of
        latest :: _ ->
            List.length latest.dried < List.length model.dried

        [] ->
            False
