module ReadBack exposing (readBack, takeBack)

{-| Bring the edits of a day, or of a named file, from the folder into the app
(OML0061). `folder.js` asks when a file is no longer what the app last wrote, and
is answered with the text to write now, or told to leave the file alone.

@docs readBack, takeBack

-}

import Day
import Dry
import History
import Incoming
import Json.Decode as Decode
import Json.Encode as Encode
import Model exposing (Mode(..), Model)
import Org
import Set
import Store exposing (Stored)
import Sync


type alias Request =
    { key : Int
    , date : String
    , base : String
    , existing : String
    , others : List String
    , files : List Stored
    }


requestDecoder : Decode.Decoder Request
requestDecoder =
    Decode.map6 Request
        (Decode.field "key" Decode.int)
        (Decode.field "date" Decode.string)
        (Decode.field "base" Decode.string)
        (Decode.field "existing" Decode.string)
        (Decode.field "others" (Decode.list Decode.string))
        (Decode.field "files" (Decode.list Store.storedDecoder))


answer : Int -> String -> String -> Int -> Encode.Value
answer key outcome text count =
    Encode.object
        [ ( "key", Encode.int key )
        , ( "outcome", Encode.string outcome )
        , ( "text", Encode.string text )
        , ( "count", Encode.int count )
        ]


{-| The model with the edits in it, the pages to save, and the answer.
Nothing happens to the open page while it is being written on.
-}
readBack : Decode.Value -> Model -> Maybe ( Model, List Stored, Encode.Value )
readBack value model =
    case Decode.decodeValue requestDecoder value of
        Err _ ->
            Nothing

        Ok request ->
            let
                writing =
                    case model.mode of
                        Insert ->
                            True

                        Editing _ _ ->
                            True

                        _ ->
                            False

                -- The open page is as the screen has it, which may be newer than the store.
                current stored =
                    let
                        now =
                            if stored.file == model.fileName then
                                { stored | items = model.items, preamble = model.preamble, links = model.links, dried = model.dried, folded = Set.toList model.folded }

                            else
                                stored
                    in
                    { now | items = Day.withIds now.file now.items }
            in
            if writing && List.any (\stored -> stored.file == model.fileName) request.files then
                Just ( model, [], answer request.key "later" "" 0 )

            else
                Just (apply request (List.map current request.files) model)


apply : Request -> List Stored -> Model -> ( Model, List Stored, Encode.Value )
apply request files model =
    let
        pagesIn source =
            if request.date == "" then
                let
                    parsed =
                        Org.parse 1 source
                in
                List.map (\stored -> { name = stored.file, preamble = parsed.preamble, items = parsed.items }) files

            else
                Day.pagesOf source

        named name =
            List.filter (\page -> page.name == name) >> List.head

        basePages =
            pagesIn request.base

        theirPages =
            pagesIn request.existing

        stillThere =
            idsIn (request.existing :: request.others)

        mergeOne stored =
            let
                ours =
                    { name = stored.file, preamble = stored.preamble, items = stored.items }

                untouched unsettled =
                    ( stored, { page = ours, changed = 0, added = 0, dried = [], clashes = unsettled } )
            in
            case ( named stored.file basePages, named stored.file theirPages ) of
                ( Just base, Just theirs ) ->
                    ( stored
                    , Incoming.merge
                        { millis = model.nowMillis
                        , nextId =
                            if stored.file == model.fileName then
                                model.nextId

                            else
                                Store.nextIdAfter (stored.items ++ Store.driedItems stored.dried)
                        , elsewhere =
                            files
                                |> List.filter (\other -> other.file /= stored.file)
                                |> List.concatMap (.items >> List.map .orgId)
                                |> Set.fromList
                        , stillThere = stillThere
                        }
                        { base = base, ours = ours, theirs = theirs }
                    )

                ( Nothing, Nothing ) ->
                    untouched 0

                _ ->
                    -- The page's headline was removed, or it was not written by the app.
                    untouched 1

        merged =
            List.map mergeOne files

        changes ( _, result ) =
            result.changed + result.added + List.length (List.concat result.dried)

        updated ( stored, result ) =
            { stored
                | items = result.page.items
                , preamble = result.page.preamble
                , links = Sync.touch model.clock stored.items result.page.items stored.links
                , dried = List.foldl press stored.dried result.dried
            }

        press branch batches =
            batches ++ [ { driedAt = Dry.stampFor model.nowMillis batches, folded = False, items = branch } ]

        altered =
            List.filter (\( stored, result ) -> result.page.items /= stored.items || result.page.preamble /= stored.preamble) merged

        saves =
            List.map updated altered

        pages =
            List.map (\( _, result ) -> result.page) merged

        text =
            if request.date == "" then
                pages |> List.head |> Maybe.map (\page -> Org.toOrg page.preamble page.items) |> Maybe.withDefault request.existing

            else
                Day.toDay request.date
                    request.existing
                    (List.filter (\page -> named page.name theirPages /= Nothing || not (List.isEmpty page.items)) pages)

        clashes =
            List.sum (List.map (\( _, result ) -> result.clashes) merged)

        count =
            List.sum (List.map changes merged)

        opened =
            case List.filter (\stored -> stored.file == model.fileName) saves of
                stored :: _ ->
                    History.record model
                        { model
                            | items = stored.items
                            , preamble = stored.preamble
                            , links = stored.links
                            , dried = stored.dried
                            , flower =
                                if List.any (\item -> Just item.id == model.flower) stored.items then
                                    model.flower

                                else
                                    Nothing
                            , nextId = max model.nextId (Store.nextIdAfter stored.items)
                            , cursor = min model.cursor (max 0 (List.length stored.items - 1))
                        }

                [] ->
                    model
    in
    ( { opened
        | readBack =
            if List.isEmpty saves then
                opened.readBack

            else
                List.map Tuple.first altered
      }
    , saves
    , if clashes > 0 then
        answer request.key "clash" "" count

      else
        answer request.key "read" text count
    )


{-| Every id named by an `:ID:` line.
-}
idsIn : List String -> Set.Set String
idsIn texts =
    texts
        |> List.concatMap String.lines
        |> List.filterMap
            (\line ->
                let
                    trimmed =
                        String.trim line
                in
                if String.startsWith ":ID:" (String.toUpper trimmed) then
                    Just (String.trim (String.dropLeft 4 trimmed))

                else
                    Nothing
            )
        |> Set.fromList


{-| Put the pages back as they were before the last read.
-}
takeBack : Model -> ( Model, List Stored )
takeBack model =
    let
        restored =
            case List.filter (\stored -> stored.file == model.fileName) model.readBack of
                stored :: _ ->
                    History.record model { model | items = stored.items, preamble = stored.preamble, links = stored.links, dried = stored.dried }

                [] ->
                    model
    in
    ( { restored | readBack = [], status = "Put back as before. Emacs's version is kept beside the file, as .org.bak." }
    , model.readBack
    )
