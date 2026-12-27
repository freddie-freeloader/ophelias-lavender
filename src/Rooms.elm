module Rooms exposing (arrive, canTakeBack, canUndoDry, draftWrites, isDatedPage, keepCatching, newPage, openShelved, showLoaded)

{-| Moving between the rooms. The quiet rooms (Catch, the garden, a thought, earlier
pages and the book) are the front door; Files, the outliner, is entered on purpose
(`tending`).

@docs arrive, canTakeBack, canUndoDry, draftWrites, isDatedPage, keepCatching, newPage, openShelved, showLoaded

-}

import Buffer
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
    if model.tending || model.resting || model.choosingStarter || model.whereWasI || model.gardenOpen || model.serverOpen || model.mode /= Normal then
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
                , starter = Nothing
                , whereWasI = False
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
                , linkedAway = []
                , noteQuery = Nothing
                , mode = Normal
                , capturing = dated
                , tending = not dated
                , status = ""
            }
    in
    case show of
        ShowGarden ->
            { shown | book = False, bookOpen = Nothing, wandering = False, noteQuery = Nothing }

        ShowFlower id ->
            openShelved id shown
                |> Maybe.withDefault { shown | book = False, bookOpen = Nothing, flower = Just id, wandering = False, noteQuery = Nothing }

        ShowOnTrail id trail ->
            openShelved id shown
                |> Maybe.withDefault { shown | book = False, bookOpen = Nothing, flower = Just id, flowerTrail = trail }

        ShowWriting ->
            { shown | resting = False, book = False, bookOpen = Nothing, wandering = False }

        ShowBatch stamp ->
            { shown | book = True, bookOpen = Just stamp }


{-| A thought that has been dried opens in the book, on the branch that holds it.
Nothing for a thought that is still on the page.
-}
openShelved : Int -> Model -> Maybe Model
openShelved id model =
    if List.any (\item -> item.id == id) model.items then
        Nothing

    else
        model.dried
            |> List.filter (\batch -> List.any (\item -> item.id == id) batch.items)
            |> List.head
            |> Maybe.map
                (\batch ->
                    { model | book = True, bookOpen = Just batch.driedAt, flower = Nothing, flowerTrail = [], backlinks = [], linkedAway = [] }
                )


{-| Whether the latest change was a drying, so that it can be taken straight back.
-}
canUndoDry : Model -> Bool
canUndoDry model =
    case model.undo of
        latest :: _ ->
            List.length latest.dried < List.length model.dried

        [] ->
            False


{-| The drafts to write on a tick. The thought being typed is kept on its page, and a
draft left under another name, such as the empty name of a page that has just been
named, is cleared, so it does not come back as a thought still to be written.
-}
draftWrites : Model -> List { file : String, text : String }
draftWrites model =
    let
        text =
            Buffer.toString model.field

        stale =
            if model.draftText /= "" && model.draftFile /= model.fileName then
                [ { file = model.draftFile, text = "" } ]

            else
                []
    in
    if model.mode == Insert then
        if model.fileName /= model.draftFile || text /= model.draftText then
            stale ++ [ { file = model.fileName, text = text } ]

        else
            []

    else if model.draftText /= "" then
        [ { file = model.draftFile, text = "" } ]

    else
        []


{-| True right after a thought has moved off this page into another file.
-}
canTakeBack : Model -> Bool
canTakeBack model =
    Maybe.map (\record -> record.pageName == model.fileName) model.appended == Just True
