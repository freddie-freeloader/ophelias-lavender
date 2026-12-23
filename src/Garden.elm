module Garden exposing (clusters, flowerOf, gardenView, flowerView, pairKey, suggest)

{-| The garden: the page's thoughts after Esc, as flowers. Each thought keeps the
same flower, because the flower comes from its org id. Thoughts that link to each
other stand together, joined by a small path. Flowers never wilt and nothing is counted.

A thought opened from the garden shows its words in large letters, what it is
connected to, and what mentions it across all files. One similar thought may be
suggested, gently; "Not now" leaves that pair alone.

@docs clusters, flowerOf, gardenView, flowerView, pairKey, suggest

-}

import Dict exposing (Dict)
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, h3, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Links
import Model exposing (Model, Msg(..))
import Outline exposing (Item)
import Set exposing (Set)
import Store


flowers : List String
flowers =
    [ "🌸", "🌼", "🌺", "🌷", "🌻", "🌹" ]


{-| The flower of a thought, from its org id, so it is the same every time.
-}
flowerOf : String -> String
flowerOf key =
    let
        hash =
            String.foldl (\c acc -> modBy 1000003 (acc * 31 + Char.toCode c)) 7 key
    in
    flowers
        |> List.drop (modBy (List.length flowers) hash)
        |> List.head
        |> Maybe.withDefault "🌸"


flowerEl : Bool -> String -> Html msg
flowerEl soft key =
    span
        [ Attr.class
            (if soft then
                "flower flower-soft"

             else
                "flower"
            )
        , Attr.attribute "aria-hidden" "true"
        ]
        [ text (flowerOf key) ]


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
            [ flowerEl False item.orgId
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


backlinkView : Store.Hit -> Html Msg
backlinkView hit =
    li []
        [ Button.view Button.Plain [ Events.onClick (OpenHit hit.file hit.id) ]
            [ span [ Attr.class "hit-file" ] [ text hit.file ]
            , text " "
            , span [ Attr.class "hit-title" ]
                [ text
                    (if hit.folded then
                        "A folded thought"

                     else
                        Links.display hit.title
                    )
                ]
            ]
        ]


suggestionView : Model -> Item -> Html Msg
suggestionView model item =
    case suggest model item of
        Nothing ->
            text ""

        Just other ->
            div [ Attr.class "suggest" ]
                [ p [] [ text "This sounds like\u{2026}" ]
                , p [ Attr.class "suggest-title" ] [ text (Links.display other.title) ]
                , div [ Attr.class "rest-choices" ]
                    [ Button.view Button.Ghost [ Events.onClick (ChooseSuggestion other.id) ] [ text "Open it" ]
                    , Button.view Button.Plain [ Events.onClick (NotNowSuggestion (pairKey item other)) ] [ text "Not now" ]
                    ]
                ]


{-| One flower opened: its words, what it is connected to, what mentions it, and what to do with it.
-}
flowerView : Model -> Item -> Html Msg
flowerView model item =
    let
        linked =
            connections model item

        back =
            if List.isEmpty model.flowerTrail then
                "Back to the garden"

            else
                "Back"
    in
    div [ Attr.class "flower-open" ]
        [ div [ Attr.class "flower-nav" ]
            [ Button.view Button.Ghost [ Events.onClick BackFlower ] [ text back ] ]
        , div [ Attr.class "flower-head" ] [ flowerEl False item.orgId ]
        , h2 [ Attr.class "flower-big" ] [ text (Links.display item.title) ]
        , if String.isEmpty item.description then
            text ""

          else
            p [ Attr.class "flower-words" ] [ text (Links.display item.description) ]
        , section []
            [ h3 [] [ text "Connected to" ]
            , if List.isEmpty linked then
                p [ Attr.class "empty" ] [ text "Nothing yet." ]

              else
                ul [ Attr.class "flower-list" ]
                    (List.map
                        (\other ->
                            li []
                                [ Button.view Button.Plain [ Events.onClick (OpenFlower other.id) ]
                                    [ text (Links.display other.title) ]
                                ]
                        )
                        linked
                    )
            ]
        , section []
            [ h3 [] [ text "Also mentioned in" ]
            , if List.isEmpty model.backlinks then
                p [ Attr.class "empty" ] [ text "Nothing mentions it yet." ]

              else
                ul [ Attr.class "flower-list" ] (List.map backlinkView model.backlinks)
            ]
        , suggestionView model item
        , div [ Attr.class "rest-choices" ]
            [ Button.view Button.Primary [ Events.onClick (EditFlower item.id) ] [ text "Edit" ]
            , Button.view Button.Ghost [ Events.onClick (RefileFlower item.id) ] [ text "Refile to a file" ]
            , Button.view Button.Ghost [ Events.onClick (DryFlower item.id) ] [ text "Dry this flower" ]
            ]
        ]
