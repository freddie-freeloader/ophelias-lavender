module Refile exposing (refileTo, finishRefile)

{-| `:refile`: move a thought, with everything under it, to another file.

@docs refileTo, finishRefile

-}

import Dict
import Dry
import Files
import History
import Json.Decode as Decode
import Links
import Model exposing (Model, Msg)
import Outline
import Ports
import Selection
import Set
import Store
import Sync
import Thumb


{-| `:refile name`: move the selected thought, with everything under it, to another
saved file. Its server task and links move with it. The file is loaded first.
-}
refileTo : String -> Model -> ( Model, Cmd Msg )
refileTo raw model =
    let
        wanted =
            String.trim raw

        matching =
            List.filter (\name -> String.contains (String.toLower wanted) (String.toLower name)) model.files

        target =
            if List.member (Files.normalizeName wanted) model.files then
                Files.normalizeName wanted

            else
                case matching of
                    [ only ] ->
                        only

                    _ ->
                        ""
    in
    if wanted == "" then
        ( { model | status = "Refile to which file? Type its name, like :refile home. Files: " ++ String.join ", " model.files }, Cmd.none )

    else if target == "" then
        ( { model | status = "No single file matches " ++ wanted ++ ". Files: " ++ String.join ", " model.files }, Cmd.none )

    else if target == model.fileName then
        ( { model | status = "That is the file it is in already" }, Cmd.none )

    else
        case Selection.selectedItem model of
            Nothing ->
                ( { model | status = "Nothing to refile" }, Cmd.none )

            Just item ->
                ( { model | pendingRefile = Just ( target, item.id ), status = "Refiling " ++ Links.display item.title ++ " to " ++ target ++ "..." }
                , Ports.loadStored target
                )


{-| The file a refile is moving into has loaded: the thought and everything under
it are appended to it, with new ids there, and taken out of this page. `u` takes it back.
-}
finishRefile : String -> Int -> Decode.Value -> Model -> ( Model, Cmd Msg )
finishRefile target id value model =
    let
        cleared =
            { model | pendingRefile = Nothing }
    in
    case Decode.decodeValue Store.storedDecoder value of
        Err _ ->
            ( { cleared | status = "Could not read " ++ target }, Cmd.none )

        Ok stored ->
            let
                index =
                    Dry.indexOf id model.items
            in
            if stored.file /= target then
                ( model, Cmd.none )

            else if index < 0 then
                ( { cleared | status = "That thought is gone" }, Cmd.none )

            else
                let
                    block =
                        Outline.subtree index model.items

                    oldIds =
                        List.map .id block

                    start =
                        Store.nextIdAfter (stored.items ++ Store.driedItems stored.dried)

                    newIds =
                        List.range start (start + List.length block - 1)

                    renumbered =
                        List.map2 (\item newId -> { item | id = newId }) block newIds

                    leaving =
                        List.filterMap (\oldId -> Dict.get oldId model.links) oldIds

                    movedLinks =
                        List.map2 Tuple.pair oldIds newIds
                            |> List.filterMap
                                (\( oldId, newId ) ->
                                    Dict.get oldId model.links |> Maybe.map (\link -> ( newId, link ))
                                )
                            |> Dict.fromList

                    ( targetPreamble, usable ) =
                        Sync.carried { from = model.preamble, to = stored.preamble } movedLinks stored.links

                    targetItems =
                        stored.items ++ Outline.rebase 1 renumbered

                    -- A thought coming back is no longer remembered as gone.
                    targetLinks =
                        Dict.union usable
                            (Dict.filter (\key link -> key >= 0 || not (List.any (\gone -> gone.remoteId == link.remoteId) leaving)) stored.links)

                    record =
                        { target = target
                        , targetItems = stored.items
                        , targetLinks = stored.links
                        , targetPreamble = stored.preamble
                        , targetFolded = stored.folded
                        , targetDried = stored.dried
                        , pageName = model.fileName
                        , pageItems = model.items
                        , pageLinks = model.links
                        , pagePreamble = model.preamble
                        , pageCapturing = model.capturing
                        , pageDried = model.dried
                        }

                    blockIds =
                        Set.fromList oldIds

                    moved =
                        Selection.moveCursor 0
                            { model
                                | pendingRefile = Nothing
                                , items = Outline.deleteSubtree index model.items
                                , links = Sync.movedAway leaving (Dict.filter (\key _ -> not (Set.member key blockIds)) model.links)
                                , appended = Just record
                                , status = "Moved to " ++ target ++ ". u takes it back"
                            }

                    updated =
                        History.clear
                            (if model.resting then
                                -- The open thought has left this page, so show the garden.
                                { moved
                                    | flower = Nothing
                                    , flowerTrail = []
                                    , backlinks = []
                                    , linkedAway = []
                                    , picking = False
                                    , pickedFile = ""
                                    , files =
                                        if List.member target moved.files then
                                            moved.files

                                        else
                                            List.sort (target :: moved.files)
                                }

                             else
                                moved
                            )
                in
                ( Thumb.sent ("Moved to " ++ target) updated
                , Cmd.batch
                    [ Ports.saveItems (Store.encodeSave target targetPreamble (Set.fromList stored.folded) stored.dried targetItems targetLinks)
                    , Ports.saveItems (Store.encodeSave updated.fileName updated.preamble updated.folded updated.dried updated.items updated.links)
                    ]
                )
