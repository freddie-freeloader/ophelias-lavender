module View exposing
    ( view
    , typing
    )

{-| Drawing the app: toolbar, the outline, the add and edit field, the debug panel, the status line.

@docs view

-}

import Again
import Book
import Buffer
import Complete
import DebugView
import Due
import Earlier
import Editor
import Files
import FilesRoom
import Flora
import Flowers.Button as Button
import Flowers.Choice as Choice
import Flowers.TopBar as TopBar
import FolderRoom
import Garden
import GardenRoom
import Html exposing (Html, button, div, input, kbd, label, li, option, p, select, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Html.Keyed as Keyed
import Json.Decode as Decode
import Keys
import Links
import MailRoom
import MailScreen
import MailboxRoom
import Model exposing (Filter(..), Mode(..), Model, Msg(..), Part(..))
import Outline exposing (Item, isDone)
import Quiet
import Rooms
import Selection exposing (fullIndexOf, visible)
import ServerRoom
import Set
import Soon
import Starters
import Store
import Thread
import Thumb
import Time
import Timestamp
import WhereWasI


view : Model -> Html Msg
view model =
    let
        beside =
            if MailScreen.isBeside model then
                List.head model.mail.unfolded

            else
                Nothing
    in
    div [ Attr.classList [ ( "app", True ), ( "app-files", model.tending && not model.resting && not model.folderOpen && not model.gardenOpen && not model.serverOpen && model.thread == Nothing && model.soon == Nothing && not model.mailbox.open ), ( "app-book", model.resting && model.book ) ] ]
        [ TopBar.view []
            [ div [ Attr.class "brand" ]
                [ div [ Attr.class "brand-copy" ]
                    [ span [ Attr.class "brand-kicker" ] [ text "Ophelia's" ]
                    , span [ Attr.class "brand-title" ] [ text "Mental log" ]
                    ]
                ]
            ]
        , gardenChip model
        , if model.serverOpen then
            Html.main_ [ Attr.class "todo-panel" ]
                [ ServerRoom.view
                    { address = ServerAddress
                    , user = ServerUser
                    , password = ServerPassword
                    , save = SaveServer
                    , forget = ForgetServer
                    , close = CloseServer
                    , back =
                        if model.tending then
                            "Back to Files"

                        else
                            "Back to writing"
                    }
                    { form = model.serverForm, passwordKept = model.jmapAuth /= "", answer = model.serverAnswer }
                ]

          else if model.mailbox.open then
            Html.main_ [ Attr.class "todo-panel" ]
                [ MailboxRoom.view
                    { act = Mailbox
                    , place = Garden.placeWith (todayFirst model) (MailboxRoom.PutIn >> Mailbox) "Where should it live?" { model | fileName = "" }
                    }
                    (Due.today model.zone model.nowMillis)
                    model.mailbox
                ]

          else if model.soon /= Nothing && not model.folderOpen && not model.gardenOpen then
            Html.main_ [ Attr.class "todo-panel" ]
                [ model.soon |> Maybe.map (Soon.view model) |> Maybe.withDefault (text "") ]

          else if model.thread /= Nothing && not model.folderOpen && not model.gardenOpen then
            Html.main_ [ Attr.class "todo-panel" ]
                [ model.thread |> Maybe.map (Thread.view model) |> Maybe.withDefault (text "") ]

          else if model.gardenOpen then
            Html.main_ [ Attr.class "todo-panel" ]
                [ GardenRoom.view
                    { join = GardenDo "join"
                    , leave = GardenDo "leave"
                    , close = CloseGarden
                    , back =
                        if model.tending then
                            "Back to Files"

                        else
                            "Back to writing"
                    }
                    model.garden
                ]

          else if model.folderOpen then
            Html.main_ [ Attr.class "todo-panel" ]
                [ FolderRoom.view
                    { act = FolderDo
                    , close = CloseFolder
                    , takeBack =
                        if List.isEmpty model.readBack then
                            Nothing

                        else
                            Just TakeBackIncoming
                    , flower = Garden.flowerOf
                    }
                    model.folder
                ]

          else if model.resting then
            Html.main_ [ Attr.class "todo-panel" ] [ restView model, quietStatus model, gardenLine model ]

          else if model.whereWasI then
            Html.main_ [ Attr.class "todo-panel" ]
                [ WhereWasI.view
                    { pick = PickUp, fresh = ShowWhereWasI False }
                    (Timestamp.localDate model.zone (Time.millisToPosix model.nowMillis))
                    model.previews
                ]

          else if model.choosingStarter then
            Html.main_ [ Attr.class "todo-panel" ] [ Starters.view { pick = PickStarter, close = ShowStarters False } ]

          else if not model.tending then
            Html.main_ [ Attr.class "todo-panel" ] [ catchView model, gardenLine model ]

          else
            Html.main_ [ Attr.classList [ ( "todo-panel", True ), ( "files", True ), ( "is-folded", model.sideFolded || beside /= Nothing ), ( "has-beside", beside /= Nothing ) ] ]
                [ FilesRoom.side { model | sideFolded = model.sideFolded || beside /= Nothing }
                , div [ Attr.class "files-main" ]
                    [ filesHead model
                    , listOrResults model
                    , addThought model
                    , Thumb.done model
                    , Thumb.sheet model
                    , Thumb.bar model
                    , FilesRoom.menu model
                    , DebugView.view model
                    , statusBar model
                    , if typing model then
                        text ""

                      else
                        keyHelp model
                    ]
                , beside |> Maybe.map (besideFile model) |> Maybe.withDefault (text "")
                ]
        ]


{-| Today's page, as a place for a mail.
-}
todayFirst : Model -> List ( String, String )
todayFirst model =
    [ ( Files.pageOf (Due.today model.zone model.nowMillis), "Today's page" ) ]


{-| The open mail beside the file. What it offers is for a thought that links to this very
mail, and not for one whose search found it.
-}
besideFile : Model -> MailRoom.Unfolded -> Html Msg
besideFile model mail =
    let
        thought =
            List.filter (\item -> item.orgId == mail.orgId) model.items |> List.head

        link =
            thought
                |> Maybe.map (\item -> Links.mails (item.title ++ "\n" ++ item.description))
                |> Maybe.withDefault []
                |> List.filter (\one -> one.messageId == mail.messageId)
                |> List.head

        offer msg =
            Maybe.map (\_ -> msg) link
    in
    MailRoom.besideView
        { close = CloseMails
        , write = offer (WriteUnder mail.orgId)
        , todo =
            if Maybe.map .keyword thought == Just Outline.Note then
                offer (MakeToDo mail.orgId)

            else
                Nothing
        }
        (Flora.flower False (Garden.flowerOf mail.orgId))
        (Due.today model.zone model.nowMillis)
        (link |> Maybe.map .label |> Maybe.withDefault "Mail")
        mail


{-| The file's name, and which thoughts to show.
-}
filesHead : Model -> Html Msg
filesHead model =
    Html.header [ Attr.class "files-head" ]
        [ FilesRoom.door model
        , filterChoices model
        ]


addThought : Model -> Html Msg
addThought model =
    if typing model then
        -- In the same place as "Add a thought", so nothing under the list moves.
        div [ Attr.class "files-add is-stop" ]
            [ Button.view Button.Ghost [ Events.onClick StopTyping ] [ text "Stop typing" ] ]

    else if model.results /= Nothing then
        text ""

    else
        div [ Attr.class "files-add" ]
            [ Button.view Button.Ghost [ Events.onClick ClickedNew ] [ text "+ Add a thought" ] ]


{-| One quiet line about the keys; `?` opens the whole list.
-}
keyHelp : Model -> Html Msg
keyHelp model =
    if model.status == Keys.helpText then
        hints

    else
        p [ Attr.class "key-help" ]
            [ text "The vim keys still work here. Press "
            , button [ Attr.class "key-help-button", Attr.type_ "button", Events.onClick (KeyPressed "?") ] [ kbd [] [ text "?" ] ]
            , text " to see them."
            ]


{-| The front door: the page's thoughts as they were written, and a field.
-}
catchView : Model -> Html Msg
catchView model =
    let
        empty =
            List.isEmpty model.items

        blank =
            empty && Buffer.toString model.field == ""
    in
    div [ Attr.class "catch" ]
        [ div []
            (List.map
                (\item ->
                    p [ Attr.class "catch-thought", Attr.style "padding-left" (indent item.level) ]
                        [ text (Links.display item.title) ]
                )
                model.items
            )
        , picksView model
        , fieldView model
        , div [ Attr.class "catch-doors" ]
            [ if blank && model.garden.offered && not model.garden.joined then
                Button.view Button.Primary [ Events.onClick OpenGarden ] [ text "Join your garden" ]

              else
                text ""
            , if blank then
                Button.view Button.Plain [ Events.onClick (ShowWhereWasI True) ] [ text "Where was I?" ]

              else
                text ""
            , if blank then
                Button.view Button.Plain [ Events.onClick (ShowStarters True) ] [ text "Not sure where to start?" ]

              else
                text ""
            , if blank then
                Button.view Button.Plain [ Events.onClick LookBack ] [ text "Look back" ]

              else
                Button.view Button.Plain [ Events.onClick ClickedDone ] [ text "Done for now" ]
            ]
        ]


{-| How this device stands with the others, said quietly: a shape and a word.
-}
gardenChip : Model -> Html Msg
gardenChip model =
    let
        word =
            case model.garden.link of
                "together" ->
                    Just "Together"

                "sending" ->
                    Just "Sending"

                "away" ->
                    Just "On this device"

                _ ->
                    Nothing
    in
    case ( model.garden.joined, word ) of
        ( True, Just said ) ->
            div [ Attr.class ("garden-chip is-" ++ model.garden.link), Attr.attribute "role" "status" ]
                [ span [ Attr.class "garden-dot", Attr.attribute "aria-hidden" "true" ] []
                , span [] [ text said ]
                ]

        _ ->
            text ""


{-| A few more words under the page while something has not travelled yet.
-}
gardenLine : Model -> Html Msg
gardenLine model =
    p [ Attr.class "quiet-status" ]
        [ text
            (if model.garden.link == "away" then
                "The Mac can’t be reached just now. Keep writing, nothing is lost."

             else if model.garden.link == "sending" && not (List.isEmpty model.items) then
                "On its way to your other devices."

             else
                ""
            )
        ]


{-| In the quiet rooms a message is shown as words, with no mode or command.
-}
quietStatus : Model -> Html Msg
quietStatus model =
    p [ Attr.class "quiet-status", Attr.attribute "aria-live" "polite" ]
        [ text
            (if String.startsWith "--" model.status then
                ""

             else
                model.status
            )
        ]


{-| True while a field or the command line is open for typing. The toolbar and the key
hints step aside then, so the page is just the thoughts and the place to type.
-}
typing : Model -> Bool
typing model =
    case model.mode of
        Insert ->
            True

        Editing _ _ ->
            True

        Command _ ->
            True

        Normal ->
            False


{-| The outline, or the matches of a search over every file while they are on screen.
-}
listOrResults : Model -> Html Msg
listOrResults model =
    case model.results of
        Just results ->
            resultsView results

        Nothing ->
            div [] [ zoomBar model, picksView model, viewList model ]


{-| Shows which branch the page is filled with, and a way back to the whole file.
-}
zoomBar : Model -> Html Msg
zoomBar model =
    case model.zoomed of
        Nothing ->
            text ""

        Just id ->
            let
                title =
                    List.filter (\item -> item.id == id) model.items
                        |> List.head
                        |> Maybe.map .title
                        |> Maybe.withDefault ""
            in
            div [ Attr.class "zoom-bar" ]
                [ span [] [ text ("Zoomed into " ++ title) ]
                , Button.view Button.Ghost [ Events.onClick ClearZoom ] [ text "Whole file" ]
                ]


{-| A thought's tags, as small marks after its state.
-}
tagChips : Item -> Html Msg
tagChips item =
    if String.isEmpty item.tags then
        text ""

    else
        span [ Attr.class "tags" ]
            (List.map Garden.tagButton (List.filter ((/=) "") (String.split ":" item.tags)))


{-| The fold mark and the zoom mark, on a branch only.
-}
branchButtons : Model -> Item -> Html Msg
branchButtons model item =
    if Selection.hasChildren model item then
        let
            folded =
                Set.member item.id model.folded
        in
        span [ Attr.class "branch-buttons" ]
            [ button
                [ Attr.class "branch-button"
                , Attr.type_ "button"
                , Attr.attribute "aria-label"
                    (if folded then
                        "Open this branch"

                     else
                        "Fold this branch"
                    )
                , Events.onClick (FoldClicked item.id)
                ]
                [ text
                    (if folded then
                        "▸"

                     else
                        "▾"
                    )
                ]
            , button
                [ Attr.class "branch-button"
                , Attr.type_ "button"
                , Attr.attribute "aria-label" "Zoom into this branch"
                , Events.onClick (ZoomClicked item.id)
                ]
                [ text "⤢" ]
            ]

    else
        text ""


resultsView : Store.Results -> Html Msg
resultsView results =
    div [ Attr.class "results" ]
        [ div [ Attr.class "results-head" ]
            [ span [] [ text ("Matches for " ++ results.query) ]
            , Button.view Button.Ghost [ Events.onClick CloseResults ] [ text "Close" ]
            ]
        , case results.hits of
            Nothing ->
                p [ Attr.class "empty", Attr.attribute "role" "status" ] [ text "Looking through your files..." ]

            Just [] ->
                p [ Attr.class "empty" ] [ text "Nothing matches in any file." ]

            Just hits ->
                ul [ Attr.class "results-list", Attr.attribute "aria-label" "Search results" ]
                    (List.map hitRow hits)
        ]


hitRow : Store.Hit -> Html Msg
hitRow hit =
    li []
        [ Button.view Button.Plain
            [ Events.onClick (OpenHit hit.file hit.id) ]
            [ span [ Attr.class "hit-file" ] [ text hit.file ]
            , text " "
            , span [ Attr.class "hit-title" ] [ text hit.title ]
            ]
        ]


{-| The calm stop: this page's thoughts, and three choices for them. The page is already saved.
-}
restView : Model -> Html Msg
restView model =
    if model.looking then
        div [ Attr.class "rest" ] [ Earlier.earlierView model ]

    else if model.book then
        div [ Attr.class "rest" ] [ Book.bookView model ]

    else
        case model.flower of
            Just id ->
                div [ Attr.class "rest" ]
                    [ picksView model
                    , undoDry model
                    , case List.filter (\item -> item.id == id) model.items |> List.head of
                        Just item ->
                            Garden.flowerView model item

                        Nothing ->
                            text ""
                    ]

            Nothing ->
                div [ Attr.class "rest" ]
                    [ Html.header []
                        [ Html.h2 [ Attr.class "rest-title" ] [ text (Quiet.heading model) ]
                        , p [ Attr.class "rest-day" ] [ text (Quiet.dayLine model.fileName) ]
                        ]
                    , picksView model
                    , undoDry model
                    , Garden.gardenView model
                    , if model.picking then
                        pickView model

                      else
                        div [ Attr.class "rest-choices" ]
                            [ Button.view Button.Primary [ Events.onClick KeepWriting ] [ text "Keep writing" ]
                            , Button.view Button.Ghost [ Events.onClick StartAddToFile ] [ text "Put it somewhere" ]
                            ]
                    , p [ Attr.class "rest-saved" ] [ text "Or close the tab. This page is already saved." ]
                    , Html.nav [ Attr.class "doors", Attr.attribute "aria-label" "Other rooms" ]
                        [ door LookBack "M4 7a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2zM4 10h16M9 3v4M15 3v4" "Earlier pages"
                        , door OpenSoon "M19 14.5A8 8 0 0 1 9.5 5a7.5 7.5 0 1 0 9.500 9.500z" "Soon"
                        , door OpenBook "M12 6c-2-2-5-2-8-1v13c3-1 6-1 8 1 2-2 5-2 8-1V5c-3-1-6-1-8 1zM12 6v13" "Book"
                        , door GoToFiles "M4 8h16l-2 11H6zM8 8l3-4M16 8l-3-4" "Files"
                        ]
                    ]


door : Msg -> String -> String -> Html Msg
door msg drawing label_ =
    Button.view Button.Plain [ Events.onClick msg ] [ Flora.icon drawing, text label_ ]


{-| Straight after drying, a button to take it back.
-}
undoDry : Model -> Html Msg
undoDry model =
    if Rooms.canUndoDry model || Rooms.canTakeBack model then
        div [ Attr.class "rest-choices" ]
            [ Button.view Button.Ghost [ Events.onClick UndoDry ] [ text "Bring it back" ] ]

    else
        text ""


{-| The first name that several thoughts share, with its options. Shown until chosen or kept as text.
-}
picksView : Model -> Html Msg
picksView model =
    case model.picks of
        [] ->
            text ""

        pick :: _ ->
            div [ Attr.class "pick-panel" ]
                [ p [] [ text ("Which “" ++ pick.name ++ "” do you mean?") ]
                , div [ Attr.class "rest-choices" ]
                    (List.map
                        (\option ->
                            Button.view Button.Ghost [ Events.onClick (ChoosePick pick.itemId pick.name option.orgId) ] [ text option.title ]
                        )
                        pick.options
                        ++ [ Button.view Button.Plain [ Events.onClick (KeepPick pick.itemId pick.name) ] [ text "Keep as text" ] ]
                    )
                ]


pickView : Model -> Html Msg
pickView =
    Garden.placeView AddPageTo "Put these thoughts where?"


filterChoices : Model -> Html Msg
filterChoices model =
    div
        [ Attr.class "choices"
        , Attr.attribute "role" "group"
        , Attr.attribute "aria-label" "Show"
        ]
        [ Choice.view { label = "All", pressed = model.filter == All, onPress = SetFilter All }
        , Choice.view { label = "Open", pressed = model.filter == Open, onPress = SetFilter Open }
        , Choice.view { label = "Done", pressed = model.filter == Done, onPress = SetFilter Done }
        ]


viewList : Model -> Html Msg
viewList model =
    let
        rows =
            List.indexedMap (rowFor model) (visible model)

        withInput =
            case model.mode of
                Insert ->
                    List.take model.insertAt rows ++ [ inputRow model ] ++ List.drop model.insertAt rows

                _ ->
                    rows
    in
    if List.isEmpty withInput then
        p [ Attr.class "empty" ] [ text "Nothing here yet." ]

    else
        -- Focusable, so Tab can reach the outline from the toolbar. Tab indents here.
        ul
            [ Attr.class "todo-list"
            , Attr.id "outline"
            , Attr.tabindex 0
            , Attr.attribute "aria-label" "Thoughts and tasks"
            , Thumb.dropped
            ]
            withInput


{-| The row for an item: the field itself while that item is being edited.
-}
rowFor : Model -> Int -> Item -> Html Msg
rowFor model index item =
    case model.mode of
        Editing todoId _ ->
            if todoId == item.id then
                inputRow model

            else
                todoRow model index item

        _ ->
            todoRow model index item


todoRow : Model -> Int -> Item -> Html Msg
todoRow model index item =
    let
        inTitle =
            List.length (Links.mails item.title) + List.length (Links.searches item.title)

        mails =
            Links.mails (item.title ++ "\n" ++ item.description)

        searches =
            Links.searches (item.title ++ "\n" ++ item.description)

        count =
            List.length mails + List.length searches
    in
    li
        [ Attr.classList
            [ ( "todo-item", True )
            , ( "is-cursor", index == model.cursor && model.mode /= Insert )
            , ( "is-match", isMatch model item )
            , ( "is-done", isDone item )
            , ( "is-doing", item.keyword == Outline.Doing )
            , ( "has-mails", count > 0 )
            ]
        , Attr.style "padding-left" (indent item.level)
        , Attr.attribute "data-id" (String.fromInt item.id)
        , Attr.attribute "data-level" (String.fromInt item.level)
        , Attr.attribute "data-folded"
            (if Set.member item.id model.folded then
                "yes"

             else
                "no"
            )
        ]
        [ Flora.state item.keyword
        , Thumb.row item
            (span [ Attr.class "todo-text" ] [ text (Links.display item.title) ] :: descriptionLines item ++ dayLine model item)
        , branchButtons model item
        , tagChips item
        , progressBadge model item
        , if count == 0 then
            text ""

          else
            MailRoom.foldedView
                (Garden.folding model item.orgId (count > 1 || inTitle == 0))
                item.orgId
                { mails = mails, searches = searches }
                model.mail
        ]


{-| Whether the item is a match of the search on screen.
-}
isMatch : Model -> Item -> Bool
isMatch model item =
    case model.search of
        Just text ->
            Selection.matchesText text item

        Nothing ->
            False


{-| The day under a thought's words. A finished one no longer needs it.
-}
dayLine : Model -> Item -> List (Html Msg)
dayLine model item =
    case ( Due.of_ item.keep, isDone item ) of
        ( Just date, False ) ->
            let
                now =
                    Due.today model.zone model.nowMillis
            in
            [ span [ Attr.classList [ ( "todo-day", True ), ( "gone-by", Due.isPast now date ) ] ]
                [ Flora.icon
                    (if Again.cookieOf item.keep == "" then
                        "M19 14.5A8 8 0 0 1 9.5 5a7.5 7.5 0 1 0 9.5 9.5z"

                     else
                        "M5 12a7 7 0 0 1 12-5l2 2M19 4v5h-5M19 12a7 7 0 0 1-12 5l-2-2M5 20v-5h5"
                    )
                , span [] [ text (Again.words now date item.keep) ]
                ]
            ]

        _ ->
            []


descriptionLines : Item -> List (Html Msg)
descriptionLines item =
    let
        -- Its mails have lines of their own below.
        words =
            Links.withoutMails item.description
    in
    if String.isEmpty words then
        []

    else
        [ span [ Attr.class "todo-description" ]
            [ text
                -- The kept words of a mail can be long, and are whole on the thought's own page.
                (if String.contains "#+begin_quote" (String.toLower words) then
                    MailRoom.beginning (Links.shown words)

                 else
                    Links.shown words
                )
            ]
        ]


indent : Int -> String
indent level =
    String.fromFloat (toFloat (level - 1) * 1.5) ++ "rem"


progressBadge : Model -> Item -> Html Msg
progressBadge model item =
    case Outline.progress (fullIndexOf item model) model.items of
        Nothing ->
            text ""

        Just ( done, total ) ->
            span [ Attr.class "todo-progress" ]
                [ text (String.fromInt done ++ " of " ++ String.fromInt total ++ " done") ]


inputRow : Model -> Html Msg
inputRow model =
    li
        [ Attr.classList
            [ ( "todo-item", True )
            , ( "todo-input", True )
            , ( "is-normal", not model.fieldInsert )
            ]
        , Attr.style "padding-left" (indent (max 1 (inputLevel model)))
        ]
        [ fieldView model ]


{-| The field the text is typed into: a real input (a textarea for a description),
so phone keyboards, paste, dictation and accents work. Outside insert mode it is
read-only, and its keys are vim's. The caret is put in place by the page (see Ports).
-}
fieldView : Model -> Html Msg
fieldView model =
    let
        attributes =
            [ Attr.id "field"
            , Attr.class "vim-field"
            , Attr.classList [ ( "is-normal", not model.fieldInsert ) ]
            , Attr.value (Buffer.toString model.field)
            , Attr.readonly (not model.fieldInsert)
            , Attr.placeholder (placeholder model)
            , Attr.attribute "aria-label" (fieldLabel model)
            , Events.on "input" (Decode.map2 FieldTyped (Decode.at [ "target", "value" ] Decode.string) (Decode.at [ "target", "selectionStart" ] Decode.int))
            , Events.custom "keydown" (fieldKeyDown model)
            ]
                -- The page focuses a new field at once, so the next letter lands in it.
                -- A title or description that is being edited is focused the same way.
                ++ (if model.mode == Insert || (model.mode /= Normal && model.fieldInsert) then
                        [ Attr.attribute "data-new" "" ]

                    else
                        []
                   )

        typed given =
            case model.mode of
                Editing _ DescriptionPart ->
                    Html.textarea (given ++ [ Attr.rows 3 ]) []

                _ ->
                    input (given ++ [ Attr.type_ "text", Attr.autocomplete False ]) []
    in
    -- Keyed by the session, so each new field starts as a fresh element with the
    -- model's text, rather than reusing one that still shows the last thought.
    Keyed.node "span"
        [ Attr.class "field-wrap" ]
        (( fieldKeyOf model, typed attributes ) :: names model)


{-| The two keys the field answers itself. Enter in a one-line field is handled
here because an event that stops here is drawn at once: the next field is there
before the next letter. Esc first tells where the browser has the caret, and then
goes on to the page's keys.
-}
fieldKeyDown : Model -> Decode.Decoder { message : Msg, stopPropagation : Bool, preventDefault : Bool }
fieldKeyDown model =
    let
        oneLine =
            case model.mode of
                Editing _ DescriptionPart ->
                    False

                _ ->
                    True
    in
    Decode.map2 Tuple.pair (Decode.field "key" Decode.string) (Decode.field "ctrlKey" Decode.bool)
        |> Decode.andThen
            (\( key, ctrl ) ->
                if key == "Enter" && oneLine && not ctrl then
                    Decode.succeed { message = KeyPressed "Enter", stopPropagation = True, preventDefault = True }

                else if key == "Escape" then
                    Decode.map (\at -> { message = CaretMoved at, stopPropagation = False, preventDefault = False })
                        (Decode.at [ "target", "selectionStart" ] Decode.int)

                else
                    Decode.fail "a key for the page"
            )


{-| The names offered below the field, if any.
-}
names : Model -> List ( String, Html Msg )
names model =
    case Complete.offer model of
        Just offer ->
            [ ( "names", namesView offer ) ]

        Nothing ->
            []


{-| The names offered at `[[`. A press must not take focus from the field.
-}
namesView : Complete.Offer -> Html Msg
namesView offer =
    Html.ul [ Attr.id "names", Attr.class "names", Attr.attribute "role" "listbox", Attr.attribute "aria-label" "Link to a thought" ]
        (List.indexedMap
            (\index name ->
                Html.li
                    [ Attr.attribute "role" "option"
                    , Attr.attribute "aria-selected"
                        (if index == offer.at then
                            "true"

                         else
                            "false"
                        )
                    , Events.preventDefaultOn "mousedown" (Decode.succeed ( KeepFocus, True ))
                    , Events.onClick (PickName name)
                    ]
                    [ text name ]
            )
            offer.names
        )


{-| Names the field's session: an edit of one task part, or a new thought numbered by the next id.
-}
fieldKeyOf : Model -> String
fieldKeyOf model =
    case model.mode of
        Editing todoId TitlePart ->
            "edit-" ++ String.fromInt todoId ++ "-title"

        Editing todoId DescriptionPart ->
            "edit-" ++ String.fromInt todoId ++ "-description"

        _ ->
            "new-" ++ String.fromInt model.nextId


{-| What a screen reader says the field is.
-}
fieldLabel : Model -> String
fieldLabel model =
    case model.mode of
        Editing _ DescriptionPart ->
            "Description"

        Editing _ TitlePart ->
            "Title"

        _ ->
            "New thought"


placeholder : Model -> String
placeholder model =
    case model.mode of
        Editing _ DescriptionPart ->
            "Describe it..."

        _ ->
            if model.tending then
                "A new thought…"

            else if List.isEmpty model.items then
                Maybe.withDefault "What is on your mind?" model.starter

            else
                ""


{-| The indent the field is drawn at: the new level while adding, the item's own level while editing.
-}
inputLevel : Model -> Int
inputLevel model =
    case model.mode of
        Editing todoId _ ->
            case List.filter (\x -> x.id == todoId) model.items of
                item :: _ ->
                    item.level

                [] ->
                    1

        _ ->
            model.insertLevel


statusBar : Model -> Html Msg
statusBar model =
    let
        ( label_, detail ) =
            case model.mode of
                Normal ->
                    ( "NORMAL", model.status )

                Command line ->
                    ( "COMMAND", line )

                _ ->
                    ( Editor.modeLabel model, model.status )
    in
    div [ Attr.class "statusbar" ]
        [ case model.mode of
            Normal ->
                text ""

            Command _ ->
                text ""

            _ ->
                span [ Attr.class "mode-pill" ] [ text label_ ]
        , case model.mode of
            Command _ ->
                -- A real field, so a phone keyboard can type the command.
                span [ Attr.class "status-text command-line" ]
                    [ text
                        (if String.startsWith "/" detail then
                            ""

                         else
                            ":"
                        )
                    , input
                        [ Attr.id "field"
                        , Attr.class "command-input"
                        , Attr.value detail
                        , Attr.attribute "aria-label" "Command"
                        , Attr.autocomplete False
                        , Attr.type_ "text"
                        , Events.on "input" (Decode.map2 FieldTyped (Decode.at [ "target", "value" ] Decode.string) (Decode.at [ "target", "selectionStart" ] Decode.int))
                        ]
                        []
                    ]

            _ ->
                span [ Attr.class "status-text", Attr.attribute "aria-live" "polite" ]
                    [ text
                        -- The key list has its own place, and "--" lines name a mode.
                        (if detail == Keys.helpText || String.startsWith "--" detail then
                            ""

                         else
                            detail
                        )
                    ]
        ]


hints : Html msg
hints =
    Keys.keys
        |> List.filter .hinted
        |> List.map (\entry -> hint (String.join " " entry.keys) entry.label)
        |> p [ Attr.class "hints" ]


hint : String -> String -> Html msg
hint key label_ =
    span [ Attr.class "hint" ] [ kbd [] [ text key ], text (" " ++ label_) ]
