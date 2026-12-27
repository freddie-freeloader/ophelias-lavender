module Resting exposing (rest, leave, keepWriting, writeOn, lookBack, openPage, goToFiles)

{-| Coming to rest after writing, and going on from there.

@docs rest, leave, keepWriting, writeOn, lookBack, openPage, goToFiles

-}

import BookRoom
import Buffer
import Editor
import Model exposing (Mode(..), Model, Msg, Show(..))
import Ports
import Trail


{-| Show the rest screen: the page's thoughts, and the choices for them. Needs a thought first.
-}
rest : Model -> Model
rest model =
    if List.isEmpty model.items then
        { model | status = "Nothing to rest on yet: type a thought first" }

    else
        { model | resting = True, picking = False, status = "" }


{-| Esc on the rest screen: an open day goes back to the list of days, an open thought in the book closes first, then the book,
then an open flower, and then the rest screen itself.
-}
leave : Model -> ( Model, Cmd Msg )
leave model =
    if model.looking && model.turnedTo /= Nothing then
        ( { model | turnedTo = Nothing }, Cmd.none )

    else if model.looking then
        ( { model | looking = False, resting = not (List.isEmpty model.items) }, Cmd.none )

    else
        case ( model.bookOpen, model.book, model.flower ) of
            ( Just _, True, _ ) ->
                ( { model | bookOpen = Nothing, forgetting = Nothing }, Cmd.none )

            ( _, True, _ ) ->
                BookRoom.leave model

            ( _, False, Just _ ) ->
                Trail.backFlower model

            ( _, False, Nothing ) ->
                ( { model | resting = False, picking = False }, Cmd.none )


{-| Back to the page, to write on.
-}
keepWriting : Model -> ( Model, Cmd Msg )
keepWriting model =
    if model.tending then
        ( Editor.addBelow { model | resting = False }, Cmd.none )

    else
        ( { model | resting = False, looking = False }, Ports.loadDraft model.fileName )


{-| Write on an earlier page.
-}
writeOn : String -> Model -> ( Model, Cmd Msg )
writeOn name model =
    if name == model.fileName then
        keepWriting { model | tending = False, capturing = True }

    else
        ( { model | pendingShow = Just ShowWriting }, Ports.loadStored name )


{-| Open the earlier pages.
-}
lookBack : Model -> ( Model, Cmd Msg )
lookBack model =
    ( { model | resting = True, looking = True, turnedTo = Nothing, mode = Normal, field = Buffer.empty, status = "" }, Ports.requestPages () )


{-| Open an earlier page, or a file, in the garden.
-}
openPage : String -> Model -> ( Model, Cmd Msg )
openPage name model =
    if name == model.fileName then
        ( { model | looking = False, resting = not (List.isEmpty model.items) }, Cmd.none )

    else
        ( { model | pendingShow = Just ShowGarden }, Ports.loadStored name )


{-| Leave the quiet rooms for the outliner.
-}
goToFiles : Model -> Model
goToFiles model =
    { model | tending = True, resting = False, looking = False, book = False, flower = Nothing, flowerTrail = [], mode = Normal, field = Buffer.empty }
