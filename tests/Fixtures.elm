module Fixtures exposing (backspace, item, modelWith, sample, typeText)

{-| Shared outline and model builders for the app's tests.

Org-style outline used by most tests:

    * A           (id 1, index 0)
    ** A1         (id 2, index 1)
    *** A1a       (id 3, index 2)
    ** A2         (id 4, index 3)
    * B           (id 5, index 4)

-}

import Buffer
import Editor
import Model exposing (Model, initialModel)
import Outline exposing (Item)


item : Int -> Int -> String -> Item
item id level title =
    { id = id, title = title, description = "", keyword = Outline.Todo, level = level, tags = "", keep = "", word = "", orgId = "" }


sample : List Item
sample =
    [ item 1 1 "A"
    , item 2 2 "A1"
    , item 3 3 "A1a"
    , item 4 2 "A2"
    , item 5 1 "B"
    ]


{-| A model holding these items, with the cursor on the given visible index. The next new id is 10.
It stands for a saved file, so it is not the capture page.
-}
modelWith : Int -> List Item -> Model
modelWith cursor items =
    { initialModel | items = items, cursor = cursor, nextId = 10, capturing = False }


{-| Type text at the caret, as the browser's field does, and move the caret past it.
-}
typeText : String -> Model -> Model
typeText text model =
    let
        current =
            Buffer.toString model.field

        at =
            Buffer.caret model.field
    in
    Editor.typedText (String.left at current ++ text ++ String.dropLeft at current) (at + String.length text) model


{-| Delete the character before the caret, as the browser's field does.
-}
backspace : Model -> Model
backspace model =
    let
        current =
            Buffer.toString model.field

        at =
            Buffer.caret model.field
    in
    if at == 0 then
        model

    else
        Editor.typedText (String.left (at - 1) current ++ String.dropLeft at current) (at - 1) model
