module BookRoom exposing (open, leave, openShelved, plant, foldBatch, forget, askForLinks)

{-| What happens in the pressed-flower book: opening and leaving it, planting a dried
thought again, and deleting one for good. The pages are drawn by `Book`.

@docs open, leave, openShelved, plant, foldBatch, forget, askForLinks

-}

import Book
import Model exposing (Model, Msg, Show(..))
import Outline
import Ports
import Rooms
import Selection


{-| Open the book at its newest month, and ask the store for every file's dried thoughts.
-}
open : Model -> ( Model, Cmd Msg )
open model =
    ( { model | resting = True, book = True, bookOpen = Nothing, bookMonth = Nothing, picking = False, looking = False, flower = Nothing, flowerTrail = [], bookHome = model.fileName, status = "" }
    , Ports.requestBook ()
    )


{-| Close the book and go back to the page it was opened from, which may not be the
one a dried thought was read from.
-}
leave : Model -> ( Model, Cmd Msg )
leave model =
    let
        closed =
            { model | book = False, bookOpen = Nothing, forgetting = Nothing }
    in
    if model.fileName == model.bookHome then
        ( { closed | resting = not (List.isEmpty model.items) }, Cmd.none )

    else if model.bookHome == "" then
        ( Rooms.newPage closed, Ports.loadDraft "" )

    else
        ( { closed | pendingShow = Just ShowGarden }, Ports.loadStored model.bookHome )


{-| Open a dried thought, which may be from another file.
-}
openShelved : String -> Int -> Model -> ( Model, Cmd Msg )
openShelved file stamp model =
    if file == model.fileName then
        ( { model | bookOpen = Just stamp, forgetting = Nothing }, Cmd.none )

    else
        ( { model | pendingShow = Just (ShowBatch stamp) }, Ports.loadStored file )


{-| The Book's plant: the dried thoughts come back to the end of the page, at the top level.
-}
plant : Int -> Model -> Model
plant stamp model =
    case List.filter (\batch -> batch.driedAt == stamp) model.dried |> List.head of
        Nothing ->
            model

        Just batch ->
            let
                placed =
                    Outline.rebase 1 batch.items

                root =
                    List.head batch.items |> Maybe.map .id |> Maybe.withDefault -1
            in
            Selection.selectById root
                { model
                    | items = model.items ++ placed
                    , dried = List.filter (\other -> other.driedAt /= stamp) model.dried
                    , bookOpen = Nothing
                    , book = False
                    , resting = False
                    , status = "Planted it again at the end of the page"
                }


{-| Fold a dried thought shut, or open it again.
-}
foldBatch : Int -> Model -> Model
foldBatch stamp model =
    { model
        | dried =
            List.map
                (\batch ->
                    if batch.driedAt == stamp then
                        { batch | folded = not batch.folded }

                    else
                        batch
                )
                model.dried
    }


{-| Delete a dried thought for good.
-}
forget : Int -> Model -> Model
forget stamp model =
    { model
        | dried = List.filter (\batch -> batch.driedAt /= stamp) model.dried
        , bookOpen = Nothing
        , forgetting = Nothing
        , status = "Deleted for good. The next sync removes its server task"
    }


{-| When a dried thought is opened in the book, ask where the thoughts it links to are.
-}
askForLinks : Model -> ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
askForLinks before ( after, cmd ) =
    let
        onShow model =
            if model.book then
                Book.opened model |> Maybe.map (\batch -> ( model.fileName, batch.driedAt ))

            else
                Nothing
    in
    case ( onShow before == onShow after, Book.opened after ) of
        ( False, Just batch ) ->
            if after.book then
                ( { after | linkedAway = [] }
                , case Book.targets batch of
                    [] ->
                        cmd

                    ids ->
                        Cmd.batch [ cmd, Ports.linkedTo ids ]
                )

            else
                ( after, cmd )

        _ ->
            ( after, cmd )
