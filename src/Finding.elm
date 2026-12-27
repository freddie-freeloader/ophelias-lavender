module Finding exposing (searchFor, findAcross, findTag, resultsFound, openHit, openThread, threadFound, closeThread, undoBring, bringThought, chooseInThread, openSoon, soonFound, goToThought)

{-| Finding thoughts: in this file, in every file, by tag and by day, and going to
what was found.

@docs searchFor, findAcross, findTag, resultsFound, openHit, openThread, threadFound, closeThread, undoBring, bringThought, chooseInThread, openSoon, soonFound, goToThought

-}

import FileActions
import Json.Decode as Decode
import Model exposing (Model, Msg, Show(..))
import Ports
import Rooms
import Selection
import Store
import Trail


{-| `/text`: search the file. The cursor goes to the first match after it, and the
matches are highlighted until the search is cleared.
-}
searchFor : String -> Model -> Model
searchFor text model =
    if text == "" then
        { model | search = Nothing, status = "Search cleared" }

    else
        let
            hits =
                List.length (List.filter (Selection.matchesText text) (Selection.visible model))

            next =
                Selection.stepToMatch 1 { model | search = Just text }
        in
        { next
            | status =
                if hits == 0 then
                    "No matches for " ++ text

                else
                    String.fromInt hits
                        ++ " match"
                        ++ (if hits == 1 then
                                ""

                            else
                                "es"
                           )
                        ++ " for "
                        ++ text
                        ++ ". n and N move between them"
        }


{-| `:find text`: search every saved file. The hits arrive on `SearchResults`.
-}
findAcross : String -> Model -> ( Model, Cmd Msg )
findAcross raw model =
    let
        text =
            String.trim raw
    in
    if text == "" then
        ( { model | status = "Search for what? Like :find milk" }, Cmd.none )

    else
        ( { model | results = Just { query = text, hits = Nothing }, status = "Searching all files..." }
        , Ports.searchAll text
        )


{-| `:tag name`: list the thoughts with this tag, from every file.
-}
findTag : String -> Model -> ( Model, Cmd Msg )
findTag tag model =
    if tag == "" then
        ( { model | status = "Which tag? Like :tag home" }, Cmd.none )

    else
        ( { model | results = Just { query = "#" ++ tag, hits = Nothing }, status = "Searching the tags..." }, Ports.findTag tag )


{-| What a search over every file found.
-}
resultsFound : Decode.Value -> Model -> ( Model, Cmd Msg )
resultsFound value model =
    case Decode.decodeValue Store.hitsDecoder value of
        Ok hits ->
            ( { model
                | results = Maybe.map (\found -> { found | hits = Just hits }) model.results
                , status = String.fromInt (List.length hits) ++ " found in all files"
              }
            , Cmd.none
            )

        Err _ ->
            ( { model | results = Nothing, status = "Could not search the files" }, Cmd.none )


{-| Go to a thought in any file: to its flower in the quiet rooms, or to its line in Files.
-}
openHit : String -> Int -> Model -> ( Model, Cmd Msg )
openHit file id found =
    let
        model =
            { found | looking = False }
    in
    if model.resting then
        if file == model.fileName then
            case Rooms.openShelved id model of
                Just opened ->
                    ( opened, Cmd.none )

                Nothing ->
                    -- A card in the book leads out of it, to the thought on its page.
                    Trail.openFlower id { model | book = False, bookOpen = Nothing, forgetting = Nothing }

        else
            ( { model | pendingShow = Just (ShowOnTrail id (Trail.trailFrom model)) }, Ports.loadStored file )

    else if file == model.fileName then
        ( Selection.selectById id { model | results = Nothing }, Cmd.none )

    else
        ( { model | results = Nothing, pendingSelect = Just id, status = "Opening " ++ file ++ "..." }
        , Ports.loadStored file
        )


{-| Open the page of one tag.
-}
openThread : String -> Model -> ( Model, Cmd Msg )
openThread tag model =
    ( { model | thread = Just { tag = tag, hits = Nothing, chosen = Nothing, before = Nothing }, thumb = Nothing, thumbDone = Nothing }
    , Ports.findThread tag
    )


{-| The thoughts on the open thread.
-}
threadFound : Decode.Value -> Model -> ( Model, Cmd Msg )
threadFound value model =
    case Decode.decodeValue Store.threadDecoder value of
        Ok hits ->
            ( { model | thread = Maybe.map (\thread -> { thread | hits = Just hits }) model.thread }, Cmd.none )

        Err _ ->
            ( { model | thread = Nothing, status = "Could not gather the thread" }, Cmd.none )


{-| Choose a thought on the thread, or none.
-}
chooseInThread : Maybe ( String, Int ) -> Model -> Model
chooseInThread chosen model =
    { model | thread = Maybe.map (\thread -> { thread | chosen = chosen }) model.thread }


{-| Close the thread.
-}
closeThread : Model -> Model
closeThread model =
    { model | thread = Nothing }


{-| Bring a thought from the thread to the open page.
-}
bringThought : String -> Int -> Model -> ( Model, Cmd Msg )
bringThought file id model =
    ( { model
        | pendingBring = Just ( file, id )
        , thread = Maybe.map (\thread -> { thread | chosen = Nothing }) model.thread
      }
    , Ports.loadStored file
    )


{-| Put a thought that was brought here back on its own page.
-}
undoBring : Model -> ( Model, Cmd Msg )
undoBring model =
    let
        ( undone, cmd ) =
            FileActions.undoOrTakeBack model
    in
    ( { undone | thread = Maybe.map (\thread -> { thread | hits = thread.before, before = Nothing }) model.thread }, cmd )


{-| Open the page of thoughts with a day.
-}
openSoon : Model -> ( Model, Cmd Msg )
openSoon model =
    ( { model | soon = Just Nothing, thumb = Nothing, thumbDone = Nothing }, Ports.findSoon () )


{-| The thoughts with a day.
-}
soonFound : Decode.Value -> Model -> ( Model, Cmd Msg )
soonFound value model =
    case Decode.decodeValue Store.soonDecoder value of
        Ok hits ->
            ( { model | soon = Maybe.map (\_ -> Just hits) model.soon }, Cmd.none )

        Err _ ->
            ( { model | soon = Nothing, status = "Could not gather the days" }, Cmd.none )


{-| From a thread to the thought itself. A dried one opens in the book.
-}
goToThought : Store.ThreadHit -> Model -> ( Model, Cmd Msg )
goToThought hit model =
    if hit.dried then
        if hit.file == model.fileName then
            ( Rooms.openShelved hit.id { model | resting = True } |> Maybe.withDefault model, Cmd.none )

        else
            ( { model | pendingShow = Just (ShowFlower hit.id) }, Ports.loadStored hit.file )

    else
        openHit hit.file hit.id model
