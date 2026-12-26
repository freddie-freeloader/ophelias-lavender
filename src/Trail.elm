module Trail exposing (openFlower, openFlowerAt, backFlower, trailFrom, requestLinks, itemById)

{-| Opening a thought as a flower, and going back along the trail.

@docs openFlower, openFlowerAt, backFlower, trailFrom, requestLinks, itemById

-}

import Links
import Model exposing (Model, Msg, Show(..))
import Outline
import Ports


{-| Open a flower: the one before it goes on the trail, so Back returns to it.
-}
openFlower : Int -> Model -> ( Model, Cmd Msg )
openFlower id model =
    case itemById id model of
        Nothing ->
            ( model, Cmd.none )

        Just item ->
            ( { model
                | flower = Just id
                , flowerTrail = trailFrom model
                , backlinks = []
                , linkedAway = []
                , picking = False
                , noteQuery = Nothing

                -- A flower opened from the garden starts off the paths.
                , wandering = model.wandering && model.flower /= Nothing
              }
            , requestLinks item
            )


{-| The trail once the open flower has been left: each step is its file and its id.
-}
trailFrom : Model -> List ( String, Int )
trailFrom model =
    case model.flower of
        Just open ->
            ( model.fileName, open ) :: model.flowerTrail

        Nothing ->
            []


backFlower : Model -> ( Model, Cmd Msg )
backFlower model =
    case model.flowerTrail of
        ( file, previous ) :: rest ->
            if file == model.fileName then
                openFlowerAt previous { model | flowerTrail = rest }

            else
                ( { model | pendingShow = Just (ShowOnTrail previous rest) }, Ports.loadStored file )

        [] ->
            ( { model | flower = Nothing, backlinks = [], linkedAway = [] }, Cmd.none )


openFlowerAt : Int -> Model -> ( Model, Cmd Msg )
openFlowerAt id model =
    case itemById id model of
        Nothing ->
            ( { model | flower = Nothing, backlinks = [], linkedAway = [] }, Cmd.none )

        Just item ->
            ( { model | flower = Just id, backlinks = [], linkedAway = [] }, requestLinks item )


{-| Ask what mentions this thought, and where the thoughts it links to are.
-}
requestLinks : Outline.Item -> Cmd Msg
requestLinks item =
    Cmd.batch
        [ if item.orgId == "" then
            Cmd.none

          else
            Ports.backlinksOf item.orgId
        , case Links.targetIds (item.title ++ " " ++ item.description) of
            [] ->
                Cmd.none

            targets ->
                Ports.linkedTo targets
        ]


itemById : Int -> Model -> Maybe Outline.Item
itemById id model =
    List.filter (\item -> item.id == id) model.items
        |> List.head
