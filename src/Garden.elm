module Garden exposing (tagButton, card, awayCard, driedCard, folding, placeView, placeWith, clusters, flowerOf, gardenView, flowerView, pairKey, suggest)

{-| The garden: the page's thoughts after Esc, as flowers. Each thought keeps the
same flower, because the flower comes from its org id. Thoughts that link to each
other stand together, joined by a small path. Flowers never wilt and nothing is counted.

A thought opened from the garden shows its words in large letters, what it is
connected to, and what mentions it across all files. One similar thought may be
suggested, gently; "Not now" leaves that pair alone.

@docs tagButton, card, awayCard, driedCard, folding, placeView, placeWith, clusters, flowerOf, gardenView, flowerView, pairKey, suggest

-}

import Again
import Dict exposing (Dict)
import Dry
import Due
import Flora
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, h3, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Links
import MailRoom
import MailScreen
import Model exposing (Model, Msg(..))
import Notes exposing (Note)
import Outline exposing (Item)
import Quiet
import Rooms
import Set exposing (Set)
import Store
import Wander


{-| The flower of a thought, from its org id, so it is the same every time.
-}
flowerOf : String -> Flora.Kind
flowerOf key =
    let
        hash =
            String.foldl (\c acc -> modBy 1000003 (acc * 31 + Char.toCode c)) 7 key
    in
    Flora.kinds
        |> List.drop (modBy (List.length Flora.kinds) hash)
        |> List.head
        |> Maybe.withDefault Flora.Daisy


flowerEl : String -> Html msg
flowerEl key =
    Flora.flower False (flowerOf key)


keyOf : Item -> String
keyOf item =
    if item.orgId /= "" then
        item.orgId

    else
        "#" ++ String.fromInt item.id


{-| The key of a pair of thoughts, the same whichever is first.
-}
pairKey : Item -> Item -> String
pairKey a b =
    let
        x =
            keyOf a

        y =
            keyOf b
    in
    if x < y then
        x ++ "|" ++ y

    else
        y ++ "|" ++ x


text_ : Item -> String
text_ item =
    item.title ++ " " ++ item.description


adjacency : List Item -> Dict Int (List Int)
adjacency items =
    let
        byOrgId =
            Dict.fromList
                (List.filterMap
                    (\item ->
                        if item.orgId == "" then
                            Nothing

                        else
                            Just ( item.orgId, item.id )
                    )
                    items
                )

        pairs =
            List.concatMap
                (\item ->
                    Links.targetIds (text_ item)
                        |> List.filterMap (\orgId -> Dict.get orgId byOrgId)
                        |> List.filter (\other -> other /= item.id)
                        |> List.map (\other -> ( item.id, other ))
                )
                items

        add ( a, b ) acc =
            acc
                |> Dict.update a (\known -> Just (b :: Maybe.withDefault [] known))
                |> Dict.update b (\known -> Just (a :: Maybe.withDefault [] known))
    in
    List.foldl add Dict.empty pairs


reach : Dict Int (List Int) -> List Int -> Set Int -> Set Int
reach links frontier seen =
    case frontier of
        [] ->
            seen

        id :: rest ->
            let
                next =
                    Dict.get id links
                        |> Maybe.withDefault []
                        |> List.filter (\other -> not (Set.member other seen))
            in
            reach links (rest ++ next) (List.foldl Set.insert seen next)


groupIds : Dict Int (List Int) -> List Int -> Set Int -> List (List Int)
groupIds links ids seen =
    case ids of
        [] ->
            []

        id :: rest ->
            if Set.member id seen then
                groupIds links rest seen

            else
                let
                    members =
                        reach links [ id ] (Set.singleton id)
                in
                Set.toList members :: groupIds links rest (Set.union seen members)


{-| The page's thoughts in groups: each group is one thought, or several linked
thoughts. Groups come in the page's order, and so do the thoughts in them.
-}
clusters : List Item -> List (List Item)
clusters items =
    groupIds (adjacency items) (List.map .id items) Set.empty
        |> List.map (\ids -> List.filter (\item -> List.member item.id ids) items)


memberView : Item -> Html Msg
memberView item =
    li [ Attr.class "garden-thought" ]
        [ button
            [ Attr.class "flower-button"
            , Attr.type_ "button"
            , Events.onClick (OpenFlower item.id)
            ]
            [ span [ Attr.class "flower-plot" ] [ flowerEl item.orgId ]
            , span [ Attr.class "flower-title" ] [ text (Links.display item.title) ]
            ]
        ]


groupView : List Item -> Html Msg
groupView members =
    let
        rowItems =
            List.map memberView members

        pathItem =
            li [ Attr.class "garden-path", Attr.attribute "aria-hidden" "true" ] []

        children =
            if List.length members > 1 then
                List.intersperse pathItem rowItems

            else
                rowItems
    in
    li [ Attr.class "garden-group" ] [ ul [ Attr.class "garden-row" ] children ]


{-| The garden of the page's thoughts, as flowers; or a plain list when that is the setting.
-}
gardenView : Model -> Html Msg
gardenView model =
    if List.isEmpty model.items then
        p [ Attr.class "empty" ] [ text "No thoughts on this page yet. Write one, then press Esc to see the garden." ]

    else if not model.gardenFlowers then
        ul [ Attr.class "rest-list", Attr.attribute "aria-label" "Today's thoughts" ]
            (List.map
                (\item ->
                    li []
                        [ span [] [ text (Links.display item.title) ]
                        , Button.view Button.Plain [ Events.onClick (OpenFlower item.id) ] [ text "Open" ]
                        ]
                )
                model.items
            )

    else
        ul [ Attr.class "garden", Attr.attribute "aria-label" "Today's thoughts as flowers" ]
            (List.map groupView (clusters model.items))


wordsOf : Item -> Set String
wordsOf item =
    String.words (String.toLower (Links.display (text_ item)))
        |> List.filter (\word -> String.length word > 3 && not (List.member word stopWords))
        |> Set.fromList


stopWords : List String
stopWords =
    [ "that", "with", "this", "from", "have", "about", "just", "what", "they", "them", "were", "will" ]


similarity : Set String -> Set String -> Float
similarity a b =
    let
        shared =
            Set.size (Set.intersect a b) |> toFloat

        total =
            Set.size (Set.union a b) |> toFloat
    in
    if total == 0 then
        0

    else
        shared / total


{-| One thought that sounds like this one, if there is one: not linked to it, not
set aside with "Not now", and sharing enough of its words. Nothing when suggestions are off.
-}
suggest : Model -> Item -> Maybe Item
suggest model item =
    if not model.suggestOn then
        Nothing

    else
        let
            mine =
                wordsOf item

            linkedTo other =
                List.member other.orgId (Links.targetIds (text_ item))
                    || List.member item.orgId (Links.targetIds (text_ other))

            ranked =
                model.items
                    |> List.filter
                        (\other ->
                            other.id
                                /= item.id
                                && not (linkedTo other)
                                && (Maybe.map .id (Dry.twin item model.items) /= Just other.id)
                                && not (Set.member (pairKey item other) model.notNow)
                        )
                    |> List.map (\other -> ( similarity mine (wordsOf other), other ))
                    |> List.filter (\( score, _ ) -> score >= 0.25)
                    |> List.sortBy (\( score, _ ) -> negate score)
        in
        List.head ranked |> Maybe.map Tuple.second


connections : Model -> Item -> List Item
connections model item =
    let
        targets =
            Links.targetIds (text_ item)
    in
    List.filter (\other -> other.id /= item.id && List.member other.orgId targets) model.items


{-| Thoughts this one links to that have since been dried. The link still holds.
-}
driedConnections : Model -> Item -> List ( Bool, Item )
driedConnections model item =
    let
        targets =
            Links.targetIds (text_ item)
    in
    model.dried
        |> List.concatMap (\batch -> List.map (Tuple.pair batch.folded) batch.items)
        |> List.filter (\( _, other ) -> List.member other.orgId targets)


driedCard : Model -> ( Bool, Item ) -> Html Msg
driedCard model ( folded, other ) =
    card (flowerOf other.orgId)
        (if folded then
            "A folded thought"

         else
            Links.display other.title
        )
        "Dried, in the book"
        (OpenHit model.fileName other.id)


{-| A thought as a soft card: its flower, its words and where it lives.
-}
card : Flora.Kind -> String -> String -> Msg -> Html Msg
card kind words place msg =
    li []
        [ button [ Attr.class "flower-card", Attr.type_ "button", Events.onClick msg ]
            [ Flora.flower False kind
            , span [ Attr.class "card-text" ]
                [ span [ Attr.class "card-words" ] [ text words ]
                , span [ Attr.class "card-place" ] [ text place ]
                ]
            ]
        ]


{-| A linked thought that lives in another file.
-}
awayCard : Store.Hit -> Html Msg
awayCard hit =
    let
        file =
            String.replace ".org" "" hit.file
    in
    card Flora.Sprout
        (if hit.folded then
            "A folded thought"

         else
            Links.display hit.title
        )
        (if hit.dried then
            file ++ " · dried, in the book"

         else
            file
        )
        (OpenHit hit.file hit.id)


backlinkView : Model -> Store.Hit -> Html Msg
backlinkView model hit =
    let
        -- A thought on this page has its own flower; one from elsewhere shows as a sprout.
        kind =
            if hit.file == model.fileName then
                model.items
                    |> List.filter (\item -> item.id == hit.id)
                    |> List.head
                    |> Maybe.map (\item -> flowerOf item.orgId)
                    |> Maybe.withDefault Flora.Sprout

            else
                Flora.Sprout
    in
    card kind
        (if hit.folded then
            "A folded thought"

         else
            Links.display hit.title
        )
        (String.replace ".org" "" hit.file)
        (OpenHit hit.file hit.id)


{-| A note from the folder. It is read in Emacs, so the card is not a door.
-}
noteCard : Note -> Html Msg
noteCard note =
    card (flowerOf note.id) note.title ("Note · " ++ note.path) (ReadNote (Just note.id))


{-| "Connect to a note…", and the search it opens. Nothing without a folder's notes.
-}
connectNoteView : Model -> Item -> Html Msg
connectNoteView model item =
    case model.noteQuery of
        Nothing ->
            if List.isEmpty (Notes.matching "" model.notes item) then
                text ""

            else
                Button.view Button.Ghost [ Events.onClick (NoteSearch (Just "")) ] [ text "Connect to a note…" ]

        Just query ->
            let
                linked =
                    Links.targetIds (item.title ++ " " ++ item.description)

                words =
                    String.words (String.toLower query)

                thought other =
                    (other.id /= item.id)
                        && (other.orgId /= "")
                        && not (List.member other.orgId linked)
                        && List.all (\word -> String.contains word (String.toLower (Links.display other.title))) words

                found =
                    List.map (\note -> card (flowerOf note.id) note.title note.path (ConnectNote item.id note.id))
                        (Notes.matching query model.notes item)
                        ++ List.map (\other -> card (flowerOf other.orgId) (Links.display other.title) "On this page" (ConnectThought item.id other.id))
                            (List.filter thought model.items)
            in
            div [ Attr.class "note-find" ]
                [ Html.label [ Attr.for "note-find" ] [ text "Find a note or thought" ]
                , Html.input
                    [ Attr.id "note-find"
                    , Attr.type_ "text"
                    , Attr.value query
                    , Attr.autocomplete False
                    , Events.onInput (Just >> NoteSearch)
                    ]
                    []
                , ul [ Attr.class "flower-list" ] (List.take 6 found)
                , if List.isEmpty found then
                    p [ Attr.class "card-place", Attr.attribute "role" "status" ] [ text "Nothing by that name." ]

                  else if List.length found > 6 then
                    p [ Attr.class "card-place" ] [ text "Type a little more to see others." ]

                  else
                    text ""
                , Button.view Button.Plain [ Events.onClick (NoteSearch Nothing) ] [ text "Cancel" ]
                ]


suggestionView : Model -> Item -> Html Msg
suggestionView model item =
    case suggest model item of
        Nothing ->
            text ""

        Just other ->
            div [ Attr.class "suggest" ]
                [ p []
                    [ text "This sounds like "
                    , button [ Attr.class "suggest-title", Attr.type_ "button", Events.onClick (ChooseSuggestion other.id) ]
                        [ text ("“" ++ Links.display other.title ++ "”") ]
                    ]
                , if other.orgId == "" then
                    text ""

                  else
                    Button.view Button.Ghost [ Events.onClick (ConnectThought item.id other.id) ] [ text "Connect" ]
                , Button.view Button.Plain [ Events.onClick (NotNowSuggestion (pairKey item other)) ] [ text "Not now" ]
                ]


{-| The day or file a thought is from, and its tags, which open their threads.
-}
metaLine : Model -> Item -> List (Html Msg)
metaLine model item =
    let
        place =
            if Rooms.isDatedPage model.fileName then
                "Written " ++ Quiet.shortDay model.fileName

            else if model.fileName == "" then
                ""

            else
                "In " ++ String.replace ".org" "" model.fileName
    in
    text place
        :: List.map tagButton (List.filter ((/=) "") (String.split ":" item.tags))


{-| An opened thought's day, with another or none a tap away.
-}
dayCard : Model -> Item -> Html Msg
dayCard model item =
    case Due.of_ item.keep of
        Nothing ->
            text ""

        Just date ->
            let
                now =
                    Due.today model.zone model.nowMillis

                gone =
                    Due.isPast now date
            in
            div [ Attr.class "day-card" ]
                [ p [ Attr.class "day-card-when" ]
                    [ Flora.icon "M19 14.5A8 8 0 0 1 9.5 5a7.5 7.5 0 1 0 9.5 9.5z"
                    , span []
                        [ text
                            (if gone then
                                "From " ++ Due.dayMonth now date

                             else
                                "For " ++ Due.dayMonth now date
                            )
                        ]
                    ]
                , if gone then
                    p [] [ text "Still here when you're ready." ]

                  else
                    text ""
                , div [ Attr.class "day-card-choices" ]
                    [ Button.view Button.Ghost [ Events.onClick (GiveDay item.id (Just now)) ] [ text "Today" ]
                    , Html.label [ Attr.class "day-pick" ]
                        [ span [] [ text "Another day" ]
                        , Html.input
                            [ Attr.type_ "date"
                            , Attr.value date
                            , Events.on "change"
                                (Decode.map
                                    (\value -> GiveDay item.id (Due.parse now value |> Maybe.withDefault Nothing))
                                    Events.targetValue
                                )
                            ]
                            []
                        ]
                    , Button.view Button.Ghost [ Events.onClick (GiveDay item.id Nothing) ] [ text "No day" ]
                    ]
                , againPick date item
                ]


{-| How a thought with a day comes back.
-}
againPick : String -> Item -> Html Msg
againPick day item =
    let
        cookie =
            Again.cookieOf item.keep
    in
    Html.label [ Attr.class "day-pick again-pick" ]
        [ span [] [ text "Should it come back?" ]
        , Html.select [ Events.on "change" (Decode.map (ComeBack item.id) Events.targetValue) ]
            (List.map
                (\one -> Html.option [ Attr.value one.cookie, Attr.selected (one.cookie == cookie) ] [ text one.words ])
                (Again.choices day ++ Again.rhythms day cookie)
            )
        ]


{-| A tag to tap.
-}
tagButton : String -> Html Msg
tagButton tag =
    Html.button
        [ Attr.type_ "button"
        , Attr.class "tag"
        , Events.stopPropagationOn "click" (Decode.succeed ( OpenThread tag, True ))
        ]
        [ text ("#" ++ tag) ]


{-| Where to put one thought: a tap on a file, or a name for a new one.
-}
placeView : (String -> Msg) -> String -> Model -> Html Msg
placeView =
    placeWith []


{-| The same, with other places first: a file, and the words for it.
-}
placeWith : List ( String, String ) -> (String -> Msg) -> String -> Model -> Html Msg
placeWith first put question model =
    let
        others =
            List.filter (\name -> name /= "" && name /= model.fileName && not (Rooms.isDatedPage name)) model.files
    in
    div [ Attr.class "place" ]
        [ h3 [] [ text question ]
        , if List.isEmpty others && List.isEmpty first then
            text ""

          else
            ul [ Attr.class "place-files" ]
                (List.map
                    (\( name, words ) ->
                        li []
                            [ Button.view Button.Ghost
                                [ Events.onClick (put name) ]
                                [ Flora.icon "M4 8h16l-2 11H6zM8 8l3-4M16 8l-3-4", text words ]
                            ]
                    )
                    (first ++ List.map (\name -> ( name, String.replace ".org" "" name )) others)
                )
        , Html.form [ Attr.class "place-new", Events.onSubmit (put model.pickedFile) ]
            [ Html.input
                [ Attr.id "place-name"
                , Attr.type_ "text"
                , Attr.value model.pickedFile
                , Attr.placeholder
                    (if List.isEmpty others then
                        "A new file's name"

                     else
                        "Or a new file's name"
                    )
                , Attr.attribute "aria-label" "New file's name"
                , Attr.autocomplete False
                , Events.onInput PickFile
                ]
                []
            , Html.button [ Attr.class "btn btn-ghost", Attr.type_ "submit" ] [ text "Put it there" ]
            ]
        , Button.view Button.Plain [ Events.onClick CancelAddToFile ] [ text "Cancel" ]
        ]


{-| A thought changed in two places: the other version, and the choice to keep
one. Keeping both needs no button, it is how things already are.
-}
versionView : Item -> Item -> Html Msg
versionView item other =
    section [ Attr.class "versions" ]
        [ h3 [] [ text "Changed in two places, so both are here" ]
        , ul [ Attr.class "flower-list" ]
            [ card (flowerOf other.orgId) (Links.display other.title) "The other version" (OpenFlower other.id) ]
        , div [ Attr.class "versions-choices" ]
            [ Button.view Button.Ghost [ Events.onClick (DryVersion other.id) ] [ text "Keep this one" ]
            , Button.view Button.Ghost [ Events.onClick (DryVersion item.id) ] [ text "Keep the other one" ]
            ]
        , p [] [ text "Or leave both. The one you let go is pressed into your book." ]
        ]


{-| One flower opened: its words, what it is connected to, what mentions it, and what to do with it.
-}
flowerView : Model -> Item -> Html Msg
flowerView model item =
    case List.filter (\note -> model.readingNote == Just note.id) model.notes of
        note :: _ ->
            noteView note

        [] ->
            case model.mail.reading of
                Just reading ->
                    MailRoom.letterView (ReadMail Nothing) reading

                Nothing ->
                    openedView model item


{-| One note, to read. The app never writes to it.
-}
noteView : Notes.Note -> Html Msg
noteView note =
    div [ Attr.class "flower-open" ]
        [ div [ Attr.class "flower-nav" ]
            [ Button.view Button.Plain [ Events.onClick (ReadNote Nothing) ] [ Flora.icon "M14 6l-6 6 6 6", text "Back" ] ]
        , div [ Attr.class "flower-stage" ]
            [ div [ Attr.class "flower-arch" ] [ Flora.flower False (flowerOf note.id) ]
            , div [ Attr.class "flower-detail" ]
                [ h2 [ Attr.class "flower-big" ] [ text note.title ]
                , p [ Attr.class "flower-meta" ] [ text ("Note · " ++ note.path ++ " · written in Emacs") ]
                , p [ Attr.class "flower-words note-body" ]
                    [ text
                        (if note.body == "" then
                            "This note has no words yet."

                         else
                            note.body
                        )
                    ]
                ]
            ]
        ]


openedView : Model -> Item -> Html Msg
openedView model item =
    if model.wandering && not (List.isEmpty (Wander.neighbours model item)) then
        Wander.view
            (\other ->
                if other.orgId == "" then
                    Flora.Sprout

                else
                    flowerOf other.orgId
            )
            (flowerOf item.orgId)
            model
            item

    else
        thoughtView model item


{-| What the mails under a thought do, in a file and on the thought's own page.
-}
folding : Model -> String -> Bool -> MailRoom.Folding Msg
folding model orgId named =
    { toggle = ToggleMail orgId
    , showAll = ShowAllOfMail orgId
    , search = ToggleSearch orgId
    , older = OlderInSearch orgId
    , named = named
    , beside = MailScreen.isBeside model
    , today = Due.today model.zone model.nowMillis
    }


thoughtView : Model -> Item -> Html Msg
thoughtView model item =
    let
        linked =
            connections model item

        mails =
            Links.mails (item.title ++ "\n" ++ item.description)

        searches =
            Links.searches (item.title ++ "\n" ++ item.description)

        back =
            if List.isEmpty model.flowerTrail then
                "Back to the garden"

            else
                "Back"

        group title_ cards =
            if List.isEmpty cards then
                text ""

            else
                section []
                    [ h3 [] [ text title_ ]
                    , ul [ Attr.class "flower-list" ] cards
                    ]
    in
    div [ Attr.class "flower-open" ]
        [ div [ Attr.class "flower-nav" ]
            [ Button.view Button.Plain [ Events.onClick BackFlower ] [ Flora.icon "M14 6l-6 6 6 6", text back ] ]
        , div [ Attr.class "flower-stage" ]
            [ div [ Attr.class "flower-arch" ] [ flowerEl item.orgId ]
            , div [ Attr.class "flower-detail" ]
                [ h2 [ Attr.class "flower-big" ] [ text (Links.display item.title) ]
                , p [ Attr.class "flower-meta" ] (metaLine model item)
                , dayCard model item
                , if Links.onlyLinks item.description then
                    text ""

                  else
                    p [ Attr.class "flower-words" ] [ text (Links.shown item.description) ]
                , case Dry.twin item model.items of
                    Just other ->
                        versionView item other

                    Nothing ->
                        text ""
                , group "Connected to"
                    (List.map (\other -> card (flowerOf other.orgId) (Links.display other.title) "On this page" (OpenFlower other.id)) linked
                        ++ List.map (driedCard model) (driedConnections model item)
                        ++ List.map awayCard (List.filter (\hit -> hit.file /= model.fileName) model.linkedAway)
                    )
                , group "Linked with your notes" (List.map noteCard (Notes.linking model.notes item))
                , group "Mails" (List.map (\mail -> MailRoom.mailCard mail.label "Mail" (ReadMail (Just mail))) mails)
                , if List.isEmpty searches then
                    text ""

                  else
                    section []
                        [ h3 [] [ text "Searches in your mail" ]
                        , MailRoom.foldedView (folding model item.orgId True) item.orgId { mails = [], searches = searches } model.mail
                        ]
                , group "Also mentioned in" (List.map (backlinkView model) model.backlinks)
                , if List.isEmpty (Wander.neighbours model item) then
                    text ""

                  else
                    Button.view Button.Ghost [ Events.onClick (Wandering True) ] [ text "What grows nearby" ]
                , connectNoteView model item
                , MailRoom.searchView { search = MailSearch, connect = ConnectMail item.id, keep = ConnectSearch item.id } (List.map .messageId mails) model.mail
                , suggestionView model item
                ]
            ]
        , if model.picking then
            placeView PutFlowerIn "Put it where?" model

          else
            div [ Attr.class "flower-actions" ]
                [ Button.view Button.Primary [ Events.onClick (EditFlower item.id) ] [ text "Edit" ]
                , Button.view Button.Ghost [ Events.onClick (RefileFlower item.id) ] [ text "Put it somewhere" ]
                , span [ Attr.class "spacer" ] []
                , Button.view Button.Ghost [ Events.onClick (DryFlower item.id) ] [ text "Dry this flower" ]
                ]
        ]
