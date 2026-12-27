module Model exposing (Show(..), Filter(..), Mode(..), Part(..), DebugPanel(..), Step(..), Sheet(..), ThumbAction(..), Snapshot, Appended, Opening, Model, Msg(..), initialModel)

{-| The app's state and the messages that change it.

@docs Show, Filter, Mode, Part, DebugPanel, Step, Sheet, ThumbAction, Snapshot, Appended, Opening, Model, Msg, initialModel

-}

import Buffer
import Dict exposing (Dict)
import File exposing (File)
import FolderRoom
import GardenRoom
import Http
import Jmap.Client exposing (Session, SetResult)
import Jmap.Mail exposing (Letter, Mail)
import Jmap.Task exposing (TaskGet)
import Json.Decode as Decode
import Links
import MailRoom
import MailboxRoom
import Notes exposing (Note)
import Outline exposing (Item)
import ServerRoom
import Set exposing (Set)
import Store
import Sync exposing (Link, Plan)
import Time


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


{-| What an append to a file keeps, so that `u` can take the thoughts back out and
bring the page back: the file as it was, and the page as it was.
-}
type alias Appended =
    { target : String
    , targetItems : List Item
    , targetLinks : Dict Int Link
    , targetPreamble : String
    , targetFolded : List Int
    , targetDried : List Store.DriedBatch
    , pageDried : List Store.DriedBatch
    , pageName : String
    , pageItems : List Item
    , pageLinks : Dict Int Link
    , pagePreamble : String
    , pageCapturing : Bool
    }


{-| The outline and cursor as they were before a change, for undo and redo.
-}
type alias Snapshot =
    { items : List Item
    , cursor : Int
    , dried : List Store.DriedBatch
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


{-| What to show once a page asked for from a quiet room has been read.
-}
type Show
    = ShowGarden
    | ShowFlower Int
    | ShowOnTrail Int (List ( String, Int ))
    | ShowBatch Int
    | ShowWriting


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

    -- Touch: the chosen thought with what is open for it, and the last change to offer back.
    , thumb : Maybe ( Int, Sheet )
    , thumbDone : Maybe { label : String, shape : List ( ( Int, Int ), ( String, String ), String ) }
    , deleted : List (List Item)
    , status : String
    , debug : DebugPanel
    , tabStep : Step
    , undo : List Snapshot
    , redo : List Snapshot
    , links : Dict Int Link
    , clock : String
    , files : List String
    , fileName : String
    , pendingOpen : Maybe Opening
    , syncing : Maybe String
    , preamble : String
    , nowMillis : Int
    , zone : Time.Zone
    , capturing : Bool
    , choosingStarter : Bool
    , whereWasI : Bool
    , sideFolded : Bool
    , starter : Maybe String
    , resting : Bool
    , picking : Bool
    , pickedFile : String
    , pendingMerge : Maybe String
    , appended : Maybe Appended
    , confirmDelete : Bool
    , search : Maybe String
    , dried : List Store.DriedBatch
    , flower : Maybe Int
    , flowerTrail : List ( String, Int )
    , backlinks : List Store.Hit
    , linkedAway : List Store.Hit
    , wandering : Bool
    , notes : List Note
    , noteQuery : Maybe String
    , mail : MailRoom.State

    -- Whether there is room for a mail beside the file.
    , wide : Bool

    -- Your mailbox, on a screen of its own.
    , mailbox : MailboxRoom.State

    -- The drop-down of names at `[[`: where the keys are, and the `[[` it was closed for.
    , nameAt : Int
    , namesClosed : Maybe Int
    , jmapUrl : String

    -- The `Authorization` header for the task server, or empty. Never saved by the app.
    , jmapAuth : String
    , readingNote : Maybe String
    , wanderList : Bool
    , gardenFlowers : Bool
    , suggestOn : Bool
    , notNow : Set String
    , book : Bool
    , bookOpen : Maybe Int
    , bookMonth : Maybe String
    , forgetting : Maybe Int
    , pendingRefile : Maybe ( String, Int )
    , picks : List Links.Pick
    , folded : Set Int
    , zoomed : Maybe Int
    , results : Maybe Store.Results

    -- The page of one tag, and a thought on its way from there to this page.
    , thread : Maybe Store.Thread

    -- The Soon page, when open. Its thoughts are Nothing while they are gathered.
    , soon : Maybe (Maybe (List Store.SoonHit))
    , pendingBring : Maybe ( String, Int )
    , pendingSelect : Maybe Int
    , draftFile : String
    , draftText : String
    , tending : Bool
    , looking : Bool

    -- The one day that is open among the earlier pages, `YYYY-MM-DD`.
    , turnedTo : Maybe String
    , pendingShow : Maybe Show
    , folder : FolderRoom.State
    , folderOpen : Bool
    , gardenOpen : Bool

    -- The task server's screen: what is typed there, and what the server answered.
    , serverOpen : Bool

    -- The phone's menu, behind the file's name.
    , menuOpen : Bool
    , serverForm : ServerRoom.Form
    , serverAnswer : ServerRoom.Answer
    , garden : GardenRoom.State
    , backup : Maybe String
    , readBack : List Store.Stored
    , shelf : Maybe (List Store.Shelf)
    , previews : Maybe (List Store.PagePreview)
    , bookHome : String
    }


{-| What is open for the thought chosen by touch.
-}
type Sheet
    = Closed
    | StateSheet
    | MoreSheet
    | FileSheet
    | DaySheet
    | AgainSheet
    | RhythmSheet


{-| A tap on a thought, or on a button of the thumb bar and its sheets.
-}
type ThumbAction
    = Tap Int
    | Show Sheet
    | Indent
    | Outdent
    | Up
    | Down
    | Drop Int (Maybe Int) Int
    | SetState Outline.Keyword
    | Write
    | WriteMore
    | Step
    | Delete
    | Undo
    | Next
    | Finish


type Msg
    = KeyPressed String
    | PickName String
    | KeepFocus
    | CaretMoved Int
    | SetFilter Filter
    | SaveBackup
    | BackupChosen File
    | BackupRead String
    | FilesGathered Decode.Value
    | IncomingWanted Decode.Value
    | TakeBackIncoming
    | OpenGarden
    | CloseGarden
    | OpenServer
    | CloseServer
    | ServerAddress String
    | ServerUser String
    | ServerPassword String
    | SaveServer
    | ForgetServer
    | ServerStored Decode.Value
    | ServerTried (Result Http.Error Session)
    | GardenDo String
    | GardenChanged Decode.Value
    | GardenGathered Decode.Value
    | SyncGathered Decode.Value
    | SyncApply Decode.Value
    | OpenFolder
    | CloseFolder
    | FolderDo String String
    | FolderChanged Decode.Value
    | ComposeWanted Decode.Value
    | ClickedNew
    | Thumb ThumbAction
    | MoveToFile String
      -- A thought (by id) is given a day, or has it taken away.
    | GiveDay Int (Maybe String)
    | ComeBack Int String
    | ShowMenu Bool
    | ClickedNewFile
    | FileChosen File
    | FileRead (List Store.DriedBatch) String
    | ItemsLoaded Decode.Value
    | DebugLoaded Decode.Value
    | DebugRefresh
    | DebugClosed
    | Tick Time.Posix
    | GotZone Time.Zone
    | FieldTyped String Int
    | DraftLoaded Decode.Value
    | SearchResults Decode.Value
    | ChoosePick Int String String
    | OpenFlower Int
    | BackFlower
    | DryFlower Int
    | DryVersion Int
    | ConnectThought Int Int
    | BacklinksFound Decode.Value
    | LinkedFound Decode.Value
    | Wandering Bool
    | NotesRead Decode.Value
    | ShowStarters Bool
    | FoldSide Bool
    | PickStarter String
    | NoteSearch (Maybe String)
    | ConnectNote Int String
    | ReadNote (Maybe String)
    | MailSearch (Maybe String)
    | MailAsk String
    | MailFound String (Result (Maybe Http.Error) ( Session, List Mail ))
    | ConnectMail Int Mail
    | ReadMail (Maybe Links.MailLink)
    | MailOpened String (Result (Maybe Http.Error) ( Session, Maybe Letter ))
    | ToggleMail String Links.MailLink
    | MailUnfolded String String (Result (Maybe Http.Error) ( Session, Maybe Letter ))
    | ShowAllOfMail String Links.MailLink
    | ToggleSearch String Links.SearchLink
    | OlderInSearch String Links.SearchLink
    | SearchCame String String Int (Result (Maybe Http.Error) ( Session, List Mail ))
    | ConnectSearch Int String
    | CloseMails
      -- From the mail beside the file, for the thought (by org id) that links to it.
    | WriteUnder String
    | MakeToDo String
    | Resized Int
    | Mailbox MailboxRoom.Action
    | ShowWhereWasI Bool
    | PickUp String Int
    | WanderAsList Bool
    | ChooseSuggestion Int
    | NotNowSuggestion String
    | OpenBatch Int
    | CloseBatch
    | PlantBatch Int
    | FoldBatch Int
    | ForgetAsk Int
    | ForgetYes Int
    | ForgetNo
    | EditFlower Int
    | RefileFlower Int
    | PutFlowerIn String
    | CloseBook
    | LookBack
    | TurnToDay String
    | WriteOn String
    | LeaveRoom
    | OpenPage String
    | OpenBook
    | BookLoaded Decode.Value
    | PagesLoaded Decode.Value
    | TurnTo String
    | OpenShelved String Int
    | GoToFiles
    | NewPage
    | StopTyping
    | UndoDry
    | KeepPick Int String
    | FoldClicked Int
    | ZoomClicked Int
    | ClearZoom
    | OpenHit String Int
    | OpenThread String
    | ThreadFound Decode.Value
    | ChooseInThread (Maybe ( String, Int ))
    | GoToThought Store.ThreadHit
    | BringThought String Int
    | UndoBring
    | CloseThread
    | OpenSoon
    | SoonFound Decode.Value
    | CloseSoon
    | CloseResults
    | ClickedDone
    | KeepWriting
    | StartAddToFile
    | PickFile String
    | AddPageTo String
    | CancelAddToFile
    | FilesLoaded Decode.Value
    | SelectFile String
    | SyncFetched (Result Http.Error ( Session, TaskGet ))
    | SyncWritten Plan (Result Http.Error SetResult)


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
    , thumb = Nothing
    , thumbDone = Nothing
    , deleted = []
    , status = "Press ? for help"
    , debug = Hidden
    , tabStep = Increment
    , undo = []
    , redo = []
    , links = Dict.empty
    , clock = ""
    , files = []
    , fileName = ""
    , pendingOpen = Nothing
    , syncing = Nothing
    , preamble = ""
    , nowMillis = 0
    , zone = Time.utc
    , capturing = True
    , choosingStarter = False
    , whereWasI = False
    , sideFolded = False
    , starter = Nothing
    , resting = False
    , picking = False
    , pickedFile = ""
    , pendingMerge = Nothing
    , appended = Nothing
    , confirmDelete = False
    , search = Nothing
    , dried = []
    , flower = Nothing
    , flowerTrail = []
    , backlinks = []
    , linkedAway = []
    , wandering = False
    , notes = []
    , noteQuery = Nothing
    , mail = MailRoom.closed
    , wide = False
    , mailbox = MailboxRoom.closed
    , nameAt = 0
    , namesClosed = Nothing
    , jmapUrl = Jmap.Client.stubUrl
    , jmapAuth = ""
    , readingNote = Nothing
    , wanderList = False
    , gardenFlowers = True
    , suggestOn = True
    , notNow = Set.empty
    , book = False
    , bookOpen = Nothing
    , bookMonth = Nothing
    , forgetting = Nothing
    , pendingRefile = Nothing
    , picks = []
    , folded = Set.empty
    , zoomed = Nothing
    , results = Nothing
    , thread = Nothing
    , soon = Nothing
    , pendingBring = Nothing
    , pendingSelect = Nothing
    , draftFile = ""
    , draftText = ""
    , tending = True
    , looking = False
    , turnedTo = Nothing
    , pendingShow = Nothing
    , folder = FolderRoom.unknown
    , folderOpen = False
    , gardenOpen = False
    , serverOpen = False
    , menuOpen = False
    , serverForm = { address = "", user = "", password = "" }
    , serverAnswer = ServerRoom.Quiet
    , garden = GardenRoom.unknown
    , backup = Nothing
    , readBack = []
    , shelf = Nothing
    , previews = Nothing
    , bookHome = ""
    }
