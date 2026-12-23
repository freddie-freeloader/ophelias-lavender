module Fixtures exposing (item, modelWith, sample)

{-| Shared outline and model builders for the app's tests.

Org-style outline used by most tests:

    * A           (id 1, index 0)
    ** A1         (id 2, index 1)
    *** A1a       (id 3, index 2)
    ** A2         (id 4, index 3)
    * B           (id 5, index 4)

-}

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
-}
modelWith : Int -> List Item -> Model
modelWith cursor items =
    { initialModel | items = items, cursor = cursor, nextId = 10 }
