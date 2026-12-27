module MailboxRoom exposing (Action(..), Change(..), Choice, Folders(..), Letters, Reading(..), Shown, State, closed, shelves, view, whoWrote)

{-| Your mailbox as an outline (OML0103, mockup 66): folders, their mails, and the
answers under a mail, each unfolding in place. No counts, and nothing marked as unread.

@docs Action, Change, Choice, Folders, Letters, Reading, Shown, State, closed, shelves, view, whoWrote

-}

import Dict exposing (Dict)
import Flora
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, h3, input, label, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Http
import Jmap.Client exposing (Session)
import Jmap.Mail exposing (Folder, Letter, Mail)
import Links exposing (MailLink)
import MailRoom


{-| `shown` holds the open folders by id. `letters` holds the open mails by their
place: the folder's id and the mails above them, so that a mail can be open in one
place and shut in another. Nothing here is saved.
-}
type alias State =
    { open : Bool
    , folders : Folders
    , shown : Dict String Shown
    , letters : Dict String Letters
    , choosing : Maybe Choice
    , pending : Maybe { file : String, place : String, change : Change }
    , put : Maybe { file : String, place : String, orgId : String }
    }


{-| A mail on its way to a file: something to do or not, and with its words or not.
-}
type alias Choice =
    { place : String
    , link : MailLink
    , todo : Bool
    , words : Bool
    }


type Folders
    = Asking
    | These (List Folder)
    | NoMail
    | NotThisTime String


{-| An open folder. `count` is how many mails the server has named so far.
-}
type alias Shown =
    { mails : List Mail
    , count : Int
    , more : Bool
    , reading : Reading
    }


type Reading
    = Rests
    | Looks
    | Failed String


{-| An open mail, its answers with the folders those lie in, and whether a long one is
shown to its end.
-}
type alias Letters =
    { letter : Maybe (Result String (Maybe Letter))
    , answers : List ( Mail, List String )
    , all : Bool
    }


{-| What is on its way to a file: a thought with a link to a mail and what stands under
it, or taking that thought out again.
-}
type Change
    = Adding { link : MailLink, todo : Bool, words : String }
    | Removing String


type Action
    = Open
    | Close
    | FoldersCame (Result (Maybe Http.Error) ( Session, List Folder ))
    | ToggleFolder String
    | Older String
    | PageCame String Int (Result (Maybe Http.Error) ( Session, List Mail ))
    | ToggleLetter String Mail
    | LetterCame String (Result (Maybe Http.Error) ( Session, Maybe ( Letter, List ( Mail, List String ) ) ))
    | ShowAll String
    | ChooseFile String MailLink
    | SetToDo Bool
    | SetWords Bool
    | PutIn String
    | TakeBack


closed : State
closed =
    { open = False
    , folders = Asking
    , shown = Dict.empty
    , letters = Dict.empty
    , choosing = Nothing
    , pending = Nothing
    , put = Nothing
    }


{-| The folders to show, under the account they belong to. Trash and spam are left out,
and so are empty folders, except an inbox.
-}
shelves : List Folder -> List ( String, List Folder )
shelves folders =
    let
        byId =
            Dict.fromList (List.map (\folder -> ( folder.id, folder )) folders)

        -- The folders around one, the outermost first. A server's circle ends after ten.
        above depth folder =
            case folder.parent |> Maybe.andThen (\id -> Dict.get id byId) of
                Just parent ->
                    if depth == 0 then
                        []

                    else
                        above (depth - 1) parent ++ [ parent ]

                Nothing ->
                    []

        aside folder =
            List.any (\one -> one.role == "trash" || one.role == "junk") (folder :: above 10 folder)

        place folder =
            above 10 folder |> List.map .name |> String.join " / "

        rank folder =
            case folder.role of
                "inbox" ->
                    0

                "sent" ->
                    1

                "archive" ->
                    2

                "drafts" ->
                    3

                _ ->
                    4

        kept =
            List.filter (\folder -> not (aside folder) && (folder.total > 0 || folder.role == "inbox")) folders
                |> List.map (\folder -> ( place folder, folder ))
                |> List.sortBy (\( where_, folder ) -> ( where_, rank folder, String.toLower folder.name ))

        gather one groups =
            case groups of
                ( where_, some ) :: rest ->
                    if where_ == Tuple.first one then
                        ( where_, Tuple.second one :: some ) :: rest

                    else
                        ( Tuple.first one, [ Tuple.second one ] ) :: groups

                [] ->
                    [ ( Tuple.first one, [ Tuple.second one ] ) ]
    in
    List.foldr gather [] kept


{-| `today` is for the dates. `place` is where a file is chosen for a mail.
-}
view : { act : Action -> msg, place : Html msg } -> String -> State -> Html msg
view on today state =
    let
        quietly words =
            p [ Attr.class "flower-meta", Attr.attribute "role" "status" ] [ text words ]
    in
    div [ Attr.class "mailbox" ]
        (div [ Attr.class "flower-nav" ]
            [ Button.view Button.Plain [ Events.onClick (on.act Close) ] [ Flora.icon "M14 6l-6 6 6 6", text "Back" ] ]
            :: h2 [ Attr.class "rest-title" ] [ text "Mail" ]
            :: (case state.folders of
                    Asking ->
                        [ quietly "Opening your mail…" ]

                    NoMail ->
                        [ quietly "No mail is offered here yet. The README says how to offer your Maildir." ]

                    NotThisTime why ->
                        [ quietly ("Not this time: " ++ why ++ ".") ]

                    These folders ->
                        let
                            sent =
                                List.filter (.role >> (==) "sent") folders |> List.map .id
                        in
                        p [ Attr.class "flower-meta" ] [ text "Tap a line to unfold it." ]
                            :: List.map (shelf on today sent state) (shelves folders)
               )
        )


shelf : { act : Action -> msg, place : Html msg } -> String -> List String -> State -> ( String, List Folder ) -> Html msg
shelf on today sent state ( account, folders ) =
    section []
        [ if account == "" then
            text ""

          else
            h3 [ Attr.class "mailbox-account" ] [ text account ]
        , ul [ Attr.class "mailbox-list" ] (List.map (folderView on today sent state) folders)
        ]


folderView : { act : Action -> msg, place : Html msg } -> String -> List String -> State -> Folder -> Html msg
folderView on today sent state folder =
    let
        shown =
            Dict.get folder.id state.shown

        who mail =
            if List.member folder.id sent then
                "to " ++ orSomeone mail.to

            else
                orSomeone mail.from

        quietly words =
            p [ Attr.class "mailbox-word", Attr.attribute "role" "status" ] [ text words ]
    in
    li []
        (fold (shown /= Nothing)
            "mail-fold mailbox-folder"
            (on.act (ToggleFolder folder.id))
            [ span []
                [ text
                    (if folder.role == "inbox" then
                        "Inbox"

                     else
                        folder.name
                    )
                ]
            ]
            :: (case shown of
                    Nothing ->
                        []

                    Just { mails, more, reading } ->
                        [ ul [ Attr.class "mailbox-list mailbox-inner" ]
                            (List.map (\mail -> mailView on today sent state folder.id MailRoom.envelope (MailRoom.dated today (who mail) mail) mail) mails)
                        , case reading of
                            Looks ->
                                quietly "Looking in your mail…"

                            Failed why ->
                                quietly ("Not this time: " ++ why ++ ".")

                            Rests ->
                                if List.isEmpty mails && not more then
                                    quietly "Nothing here just now."

                                else
                                    text ""
                        , if more && reading /= Looks then
                            div [ Attr.class "mailbox-word" ]
                                [ Button.view Button.Ghost [ Events.onClick (on.act (Older folder.id)) ] [ text "Show older ones" ] ]

                          else
                            text ""
                        ]
               )
        )


{-| A mail that unfolds. The answers to it lie under it, and unfold the same way.
-}
mailView : { act : Action -> msg, place : Html msg } -> String -> List String -> State -> String -> String -> String -> Mail -> Html msg
mailView on today sent state above drawing sub mail =
    let
        place =
            above ++ "/" ++ mail.id

        opened =
            Dict.get place state.letters
    in
    li []
        (fold (opened /= Nothing)
            "mail-fold"
            (on.act (ToggleLetter place mail))
            [ Flora.icon drawing
            , span [ Attr.class "mailbox-words" ]
                [ span [] [ text (MailRoom.titleOf mail) ]
                , span [ Attr.class "mailbox-who" ] [ text sub ]
                ]
            ]
            :: (case opened of
                    Nothing ->
                        []

                    Just letters ->
                        [ letterView on today state place mail letters
                        , if List.isEmpty letters.answers then
                            text ""

                          else
                            ul [ Attr.class "mailbox-list mailbox-inner", Attr.attribute "aria-label" "Answers" ]
                                (List.map
                                    (\( answer, folders ) ->
                                        mailView on today sent state place "M10 7l-5 5 5 5M5 12h8a6 6 0 0 1 6 6" (whoWrote today sent answer folders) answer
                                    )
                                    letters.answers
                                )
                        ]
               )
        )


{-| Who an answer is from, and when: "your answer, 23 December". Those in a folder of
sent mail are your own.
-}
whoWrote : String -> List String -> Mail -> List String -> String
whoWrote today sent answer folders =
    MailRoom.dated today
        (if List.any (\folder -> List.member folder sent) folders then
            "your answer"

         else
            "answer from " ++ orSomeone answer.from
        )
        answer


orSomeone : String -> String
orSomeone name =
    if String.trim name == "" then
        "someone"

    else
        name


fold : Bool -> String -> msg -> List (Html msg) -> Html msg
fold open class msg inner =
    button
        [ Attr.class class
        , Attr.type_ "button"
        , Attr.attribute "aria-expanded"
            (if open then
                "true"

             else
                "false"
            )
        , Events.onClick msg
        ]
        (Flora.icon
            (if open then
                "M7 10l5 5 5-5"

             else
                "M10 7l5 5-5 5"
            )
            :: inner
        )


whereItIs : String -> String -> String
whereItIs today file =
    if String.startsWith (today ++ " thoughts") file then
        "It is on today's page now."

    else
        "It is in " ++ String.replace ".org" "" file ++ " now."


choiceView : { act : Action -> msg, place : Html msg } -> Choice -> List (Html msg)
choiceView on choice =
    let
        tick words on_ change =
            label [ Attr.class "mailbox-tick" ]
                [ input [ Attr.type_ "checkbox", Attr.checked on_, Events.onCheck (change >> on.act) ] []
                , span [] [ text words ]
                ]
    in
    [ div [ Attr.class "mailbox-ticks" ]
        [ tick "Make it something to do" choice.todo SetToDo
        , tick "Keep its words too" choice.words SetWords
        ]
    , p [ Attr.class "flower-meta" ]
        [ text
            (if choice.words then
                "A link and a copy of the words go into the file. The mail itself stays where it is."

             else
                "A link goes into the file. The mail itself stays where it is."
            )
        ]
    , on.place
    ]


letterView : { act : Action -> msg, place : Html msg } -> String -> State -> String -> Mail -> Letters -> Html msg
letterView on today state place mail letters =
    let
        quietly words =
            p [ Attr.class "flower-meta", Attr.attribute "role" "status" ] [ text words ]

        put =
            if not (Jmap.Mail.isLinkable mail) then
                []

            else if Maybe.map .place state.choosing == Just place then
                state.choosing |> Maybe.map (choiceView on) |> Maybe.withDefault []

            else if Maybe.map .place state.pending == Just place then
                [ quietly "One moment…" ]

            else
                case state.put of
                    Just done ->
                        if done.place == place then
                            [ div [ Attr.class "mailbox-put" ]
                                [ quietly (whereItIs today done.file)
                                , Button.view Button.Ghost [ Events.onClick (on.act TakeBack) ] [ text "Undo" ]
                                ]
                            ]

                        else
                            [ putButton ]

                    Nothing ->
                        [ putButton ]

        putButton =
            Button.view Button.Ghost
                [ Events.onClick (on.act (ChooseFile place { messageId = mail.messageId, label = MailRoom.titleOf mail })) ]
                [ text "Put it in a file" ]
    in
    div [ Attr.class "mail-letter" ]
        (case letters.letter of
            Just (Ok (Just letter)) ->
                let
                    long =
                        not letters.all && MailRoom.beginning letter.words /= letter.words
                in
                MailRoom.contents (not long) letters.letter
                    ++ (if long then
                            [ Button.view Button.Ghost [ Events.onClick (on.act (ShowAll place)) ] [ text "Show all of it" ] ]

                        else
                            []
                       )
                    ++ put

            Just (Ok Nothing) ->
                [ quietly "This mail is not here any more." ]

            Just (Err why) ->
                [ quietly ("Could not open it: " ++ why ++ ".") ]

            Nothing ->
                [ quietly "Opening your mail…" ]
        )
