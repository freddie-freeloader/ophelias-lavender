module Model exposing
    ( DebugPanel(..)
    , Filter(..)
    , Opening
    , Snapshot
    , Step(..)
    , Mode(..)
    , Model
    , Msg(..)
    , Part(..)
    , initialModel
    )

{-| The app's state and the messages that change it.

@docs Filter, Mode, Part, DebugPanel, Step, Snapshot, Opening, Model, Msg, initialModel

-}

import Buffer
import File exposing (File)
import Http
import Jmap.Task exposing (TaskGet)
import Json.Decode as Decode
import Outline exposing (Item)
import Store


{-| Which items are shown.
-}
type Filter
    = All
    | Open
    | Done


{-| What the keys do: browse the list, type into the add or edit field,
or type a `:` command.

`Editing` names the item being changed and which of its texts the field holds.
-}
type Mode
    = Normal
    | Insert
    | Editing Int Part
    | Command String


{-| The two texts of a task: its title, and its description.
-}
type Part
    = TitlePart
    | DescriptionPart


{-| An org file the user chose, while its saved copy is being checked: its name,
and when it was last changed (milliseconds since the epoch).
-}
type alias Opening =
    { file : File
    , name : String
    , modified : Int
    }


{-| The outline and cursor as they were before a change, for undo and redo.
-}
type alias Snapshot =
    { items : List Item
    , cursor : Int
    }


{-| Which way Tab indents next: deeper, or back out.
-}
type Step
    = Increment
    | Decrement


{-| The debug panel: hidden, waiting for the glue, or showing the store's state.
-}
type DebugPanel
    = Hidden
    | Loading
    | Shown Store.DebugInfo


type alias Model =
    { items : List Item
    , nextId : Int
    , cursor : Int
    , mode : Mode
    , filter : Filter
    , field : Buffer.Buffer
    , fieldInsert : Bool
    , fieldPending : List String
    , insertAt : Int
    , insertLevel : Int
    , pending : Maybe String
    , deleted : List (List Item)
    , status : String
    , debug : DebugPanel
    , tabStep : Step
    , undo : List Snapshot
    , redo : List Snapshot
    , fileName : String
    , pendingOpen : Maybe Opening
    }


type Msg
    = KeyPressed String
    | SetFilter Filter
    | ClickedNew
    | FileChosen File
    | FileRead String
    | OrgParsed Decode.Value
    | ItemsLoaded Decode.Value
    | DebugLoaded Decode.Value
    | DebugRefresh
    | DebugClosed
    | JmapFetched (Result Http.Error TaskGet)


initialModel : Model
initialModel =
    { items = []
    , nextId = 1
    , cursor = 0
    , mode = Normal
    , filter = All
    , field = Buffer.empty
    , fieldInsert = True
    , fieldPending = []
    , insertAt = 0
    , insertLevel = 1
    , pending = Nothing
    , deleted = []
    , status = "Press ? for help"
    , debug = Hidden
    , tabStep = Increment
    , undo = []
    , redo = []
    , fileName = "mental-log.org"
    , pendingOpen = Nothing
    }
