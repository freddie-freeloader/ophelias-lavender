module Load exposing (fromOrg, fromStore)

{-| Putting the outline back from the two sources the app reads: the saved
database on page start, and an org file the user opened.

@docs fromStore, fromOrg

-}

import Json.Decode as Decode
import Model exposing (Model)
import Org
import Selection
import Store


{-| Replace the outline with the saved items. An empty store keeps the current outline.
-}
fromStore : Decode.Value -> Model -> Model
fromStore value model =
    case Decode.decodeValue Store.itemsDecoder value of
        Ok items ->
            if List.isEmpty items then
                model

            else
                Selection.moveCursor 0
                    { model
                        | items = items
                        , nextId = Store.nextIdAfter items
                        , cursor = 0
                        , status = "Restored " ++ String.fromInt (List.length items) ++ " item(s)"
                    }

        Err _ ->
            { model | status = "Could not read the saved outline" }


{-| Replace the outline with the headlines the glue read from an org file.
-}
fromOrg : Decode.Value -> Model -> Model
fromOrg value model =
    case Decode.decodeValue Org.headlinesDecoder value of
        Ok headlines ->
            let
                ( items, nextId ) =
                    Org.toItems model.nextId headlines
            in
            Selection.moveCursor 0
                { model
                    | items = items
                    , nextId = nextId
                    , cursor = 0
                    , filter = Model.All
                    , status = "Opened " ++ String.fromInt (List.length items) ++ " item(s)"
                }

        Err _ ->
            { model | status = "Could not read that org file" }
