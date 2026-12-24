module Wander exposing (Neighbour, drawn, neighbours, view)

{-| Wander the paths (OML0078): one thought in the middle and only its direct
neighbours around it. Never the whole web.

@docs Neighbour, drawn, neighbours, view

-}

import Flora
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, li, p, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Links
import Model exposing (Model, Msg(..))
import Outline exposing (Item)
import Set
import VirtualDom


{-| A thought one link away, in either direction. `orgId` is "" for one in
another file.
-}
type alias Neighbour =
    { file : String
    , id : Int
    , orgId : String
    , words : String
    , place : String
    , dried : Bool
    }


{-| Every thought this one links to, or that links to it, each once.
-}
neighbours : Model -> Item -> List Neighbour
neighbours model item =
    let
        targets =
            Links.targetIds (item.title ++ " " ++ item.description)

        linksHere other =
            item.orgId /= "" && List.member item.orgId (Links.targetIds (other.title ++ " " ++ other.description))

        connected other =
            other.id /= item.id && (List.member other.orgId targets || linksHere other)

        here dried folded other =
            { file = model.fileName
            , id = other.id
            , orgId = other.orgId
            , words = words folded other.title
            , place = placed dried "On this page" model.fileName
            , dried = dried
            }

        away hit =
            { file = hit.file
            , id = hit.id
            , orgId = ""
            , words = words hit.folded hit.title
            , place = placed hit.dried (String.replace ".org" "" hit.file) hit.file
            , dried = hit.dried
            }

        words folded title =
            if folded then
                "A folded thought"

            else
                Links.display title

        placed dried name file =
            if not dried then
                name

            else if file == model.fileName then
                "Dried, in the book"

            else
                name ++ " · dried, in the book"

        onPage =
            List.map (here False False) (List.filter connected model.items)

        pressed =
            List.concatMap
                (\batch -> List.map (here True batch.folded) (List.filter connected batch.items))
                model.dried

        -- The open file is as the screen has it, so the store's hits from it are left out.
        elsewhere =
            (model.linkedAway ++ model.backlinks)
                |> List.filter (\hit -> hit.file /= model.fileName)
                |> List.map away

        once neighbour ( seen, kept ) =
            let
                key =
                    ( neighbour.file, neighbour.id )
            in
            if Set.member key seen then
                ( seen, kept )

            else
                ( Set.insert key seen, neighbour :: kept )
    in
    List.foldl once ( Set.empty, [] ) (onPage ++ pressed ++ elsewhere)
        |> Tuple.second
        |> List.reverse


{-| Those that are drawn around the thought. The list has them all.
-}
drawn : List Neighbour -> List Neighbour
drawn =
    List.take 6


view : (Neighbour -> Flora.Kind) -> Flora.Kind -> Model -> Item -> Html Msg
view kindOf middle model item =
    let
        all =
            neighbours model item

        shown =
            drawn all

        more =
            List.length all - List.length shown

        -- Evenly round the middle, starting at the top. Percentages of the field.
        spot index =
            let
                angle =
                    turns (toFloat index / toFloat (List.length shown)) - degrees 90
            in
            ( 50 + 35 * cos angle, 50 + 37 * sin angle )
    in
    div [ Attr.class "wander" ]
        ([ div [ Attr.class "flower-nav" ]
            [ Button.view Button.Plain [ Events.onClick (Wandering False) ] [ Flora.icon "M14 6l-6 6 6 6", text "Back to the thought" ] ]
         , h2 [ Attr.class "rest-title" ] [ text "What grows nearby" ]
         , p [ Attr.class "wander-hint" ] [ text "Only the neighbours of one flower. Tap one to walk there." ]
         ]
            ++ (if model.wanderList then
                    [ ul [ Attr.class "flower-list" ]
                        (li [ Attr.class "wander-self" ] [ text (Links.display item.title) ]
                            :: List.map (row kindOf) all
                        )
                    ]

                else
                    [ div [ Attr.class "wander-field" ]
                        (paths (List.indexedMap (\index _ -> spot index) shown)
                            :: div [ Attr.class "wander-node wander-middle", Attr.style "left" "50%", Attr.style "top" "50%" ]
                                [ Flora.flower False middle
                                , span [ Attr.class "wander-words" ] [ text (Links.display item.title) ]
                                ]
                            :: List.indexedMap (node kindOf << spot) shown
                        )
                    , if more > 0 then
                        p [ Attr.class "wander-hint" ] [ text (String.fromInt more ++ " more in the list.") ]

                      else
                        text ""
                    ]
               )
            ++ [ div [ Attr.class "wander-actions" ]
                    [ if List.isEmpty model.flowerTrail then
                        text ""

                      else
                        Button.view Button.Ghost [ Events.onClick BackFlower ] [ text "Walk back" ]
                    , Button.view Button.Plain
                        [ Events.onClick (WanderAsList (not model.wanderList)) ]
                        [ text
                            (if model.wanderList then
                                "See them as paths"

                             else
                                "See them as a list"
                            )
                        ]
                    ]
               ]
        )


node : (Neighbour -> Flora.Kind) -> ( Float, Float ) -> Neighbour -> Html Msg
node kindOf ( x, y ) neighbour =
    button
        [ Attr.classList [ ( "wander-node", True ), ( "wander-dried", neighbour.dried ) ]
        , Attr.type_ "button"
        , Attr.style "left" (String.fromFloat x ++ "%")
        , Attr.style "top" (String.fromFloat y ++ "%")
        , Attr.attribute "aria-label" (neighbour.words ++ ", " ++ neighbour.place)
        , Events.onClick (OpenHit neighbour.file neighbour.id)
        ]
        [ Flora.flower neighbour.dried (kindOf neighbour)
        , span [ Attr.class "wander-words" ] [ text neighbour.words ]
        ]


row : (Neighbour -> Flora.Kind) -> Neighbour -> Html Msg
row kindOf neighbour =
    li []
        [ button [ Attr.class "flower-card", Attr.type_ "button", Events.onClick (OpenHit neighbour.file neighbour.id) ]
            [ Flora.flower neighbour.dried (kindOf neighbour)
            , span [ Attr.class "card-text" ]
                [ span [ Attr.class "card-words" ] [ text neighbour.words ]
                , span [ Attr.class "card-place" ] [ text neighbour.place ]
                ]
            ]
        ]


{-| A dotted path from the middle to each neighbour.
-}
paths : List ( Float, Float ) -> Html msg
paths spots =
    let
        attr name value =
            VirtualDom.attribute name value

        path ( x, y ) =
            VirtualDom.nodeNS "http://www.w3.org/2000/svg"
                "path"
                [ attr "d" ("M50 50 L" ++ String.fromFloat x ++ " " ++ String.fromFloat y)
                , attr "vector-effect" "non-scaling-stroke"
                ]
                []
    in
    VirtualDom.nodeNS "http://www.w3.org/2000/svg"
        "svg"
        [ attr "class" "wander-paths"
        , attr "viewBox" "0 0 100 100"
        , attr "preserveAspectRatio" "none"
        , attr "aria-hidden" "true"
        ]
        (List.map path spots)
