module Load exposing
    ( fromStore, useSaved, savedIsNewer, fromOrgText, addFile
    , appendedFrom, appendedLinks, mergeDried, mergeInto, takeBack
    )

{-| Putting the outline back from the two sources the app reads: the saved
database on page start, and an org file the user opened.

@docs fromStore, useSaved, savedIsNewer, fromOrgText, addFile

-}

import Dict
import Json.Decode as Decode
import Model exposing (Appended, Mode(..), Model)
import Org
import Outline
import Selection
import Set
import Store
import Sync


{-| A saved outline, read when the page starts or another file is chosen from the list.
An empty saved outline empties the outline.
-}
fromStore : Decode.Value -> Model -> Model
fromStore value model =
    case Decode.decodeValue Store.storedDecoder value of
        Ok stored ->
            useSaved stored model

        Err _ ->
            { model | status = "Could not read the saved outline" }


{-| Take the outline and file name from a saved copy.
-}
useSaved : Store.Stored -> Model -> Model
useSaved stored model =
    Selection.moveCursor 0
        { model
            | items = stored.items
            , nextId = Store.nextIdAfter (stored.items ++ Store.driedItems stored.dried)
            , dried = stored.dried
            , links = stored.links
            , preamble = stored.preamble
            , folded = Set.fromList stored.folded
            , zoomed = Nothing
            , capturing = False
            , cursor = 0
            , fileName = stored.file
            , status = "Restored " ++ String.fromInt (List.length stored.items) ++ " item(s) from " ++ stored.file
        }


{-| Whether the saved copy of a file was saved after the file was last changed.
The times are milliseconds since the epoch. A file that was never saved is not newer.
-}
savedIsNewer : Store.Stored -> Int -> Bool
savedIsNewer stored modified =
    case stored.savedAt of
        Just saved ->
            saved > modified

        Nothing ->
            False


{-| Replace the outline with the items of an org file. The file's text before
its first headline is kept, so that saving writes it back.
-}
fromOrgText : String -> Model -> Model
fromOrgText text model =
    let
        parsed =
            Org.parse model.nextId text
    in
    Selection.moveCursor 0
        { model
            | items = parsed.items
            , nextId = parsed.nextId
            , preamble = parsed.preamble
            , capturing = False
            , links = Dict.union (Sync.linksOf parsed.items) (Sync.tombstonesOf parsed.preamble)
            , cursor = 0
            , filter = Model.All
            , status = "Opened " ++ String.fromInt (List.length parsed.items) ++ " item(s)"
        }


{-| The saved outline of a file, with the given thoughts added at its end. They get new
ids after the file's own. Their sync links are kept beside them, by `appendedLinks`.
-}
mergeInto : List Outline.Item -> Store.Stored -> List Outline.Item
mergeInto moved stored =
    let
        base =
            Store.nextIdAfter (stored.items ++ Store.driedItems stored.dried)
    in
    stored.items
        ++ List.indexedMap (\index item -> { item | id = base + index }) (Sync.fileItems Dict.empty moved)


{-| The dried thoughts of a file after a page is added to it: the file's own, then
the page's, with ids that neither the file's thoughts nor the added ones use.
-}
mergeDried : List Store.DriedBatch -> List Outline.Item -> Store.Stored -> List Store.DriedBatch
mergeDried pageDried merged stored =
    let
        renumber batch ( next, done ) =
            ( next + List.length batch.items
            , { batch | items = List.indexedMap (\index item -> { item | id = next + index }) (Sync.fileItems Dict.empty batch.items) } :: done
            )

        start =
            Store.nextIdAfter (merged ++ Store.driedItems stored.dried)
    in
    stored.dried ++ List.reverse (Tuple.second (List.foldl renumber ( start, [] ) pageDried))


{-| The file's preamble and sync links once the page is added: each added thought
keeps its task, when the file syncs with the same account.
`merged` and `dried` are what `mergeInto` and `mergeDried` made.
-}
appendedLinks : List Outline.Item -> List Store.DriedBatch -> Store.Stored -> Model -> ( String, Dict.Dict Int Sync.Link )
appendedLinks merged dried stored model =
    let
        pair old new =
            List.map2 (\a b -> ( a.id, b.id )) old new

        ( preamble, usable ) =
            Sync.carried { from = model.preamble, to = stored.preamble } model.links stored.links
    in
    ( preamble
    , Sync.appendLinks
        (pair model.items (List.drop (List.length stored.items) merged)
            ++ pair (Store.driedItems model.dried) (Store.driedItems (List.drop (List.length stored.dried) dried))
        )
        usable
        stored.links
    )


{-| What an append of the page to `stored` keeps, taken before the merge.
-}
appendedFrom : Store.Stored -> Model -> Appended
appendedFrom stored model =
    { target = stored.file
    , targetItems = stored.items
    , targetLinks = stored.links
    , targetPreamble = stored.preamble
    , targetFolded = stored.folded
    , targetDried = stored.dried
    , pageDried = model.dried
    , pageName = model.fileName
    , pageItems = model.items
    , pageLinks = model.links
    , pagePreamble = model.preamble
    , pageCapturing = model.capturing
    }


{-| Undo an append: the page comes back as it was, open, and the file is no longer
the one it was added to. The file's own saved outline is written by the caller.
-}
takeBack : Appended -> Model -> Model
takeBack record model =
    { model
        | fileName = record.pageName
        , items = record.pageItems
        , dried = record.pageDried
        , links = record.pageLinks
        , preamble = record.pagePreamble
        , capturing = record.pageCapturing
        , cursor = 0
        , mode = Normal
        , appended = Nothing
        , folded = Set.empty
        , zoomed = Nothing
        , files = addFile record.pageName model.files
        , status = "Took the thoughts out of " ++ record.target ++ "; the page is back"
    }


{-| Add a file name to the list of files, once, in name order.
-}
addFile : String -> List String -> List String
addFile name names =
    if List.member name names then
        names

    else
        List.sort (name :: names)
