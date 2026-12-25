module Flora exposing (Kind(..), buddy, envelope, flower, icon, kinds, state)

{-| The drawn flowers and the small icons, as inline SVG, after mockups 8 and 9.

@docs Kind, buddy, envelope, flower, icon, kinds, state

-}

import Html exposing (Attribute, Html)
import Html.Attributes as Attr
import Outline exposing (Keyword(..))
import VirtualDom


{-| The flowers a thought can be.
-}
type Kind
    = Pansy
    | Daisy
    | Tulip
    | Rosemary
    | Sprout


{-| Every kind, in a fixed order.
-}
kinds : List Kind
kinds =
    [ Pansy, Daisy, Tulip, Rosemary, Sprout ]


svgNode : String -> List (Attribute msg) -> List (Html msg) -> Html msg
svgNode =
    VirtualDom.nodeNS "http://www.w3.org/2000/svg"


at : String -> String -> Attribute msg
at =
    VirtualDom.attribute


path : String -> String -> Html msg
path d fill =
    svgNode "path" [ at "d" d, at "fill" fill ] []


line : String -> String -> String -> Html msg
line d colour width =
    svgNode "path" [ at "d" d, at "fill" "none", at "stroke" colour, at "stroke-width" width, at "stroke-linecap" "round" ] []


oval : ( Float, Float ) -> ( Float, Float ) -> String -> List (Attribute msg) -> Html msg
oval ( cx, cy ) ( rx, ry ) fill more =
    svgNode "ellipse"
        ([ at "cx" (String.fromFloat cx)
         , at "cy" (String.fromFloat cy)
         , at "rx" (String.fromFloat rx)
         , at "ry" (String.fromFloat ry)
         , at "fill" fill
         ]
            ++ more
        )
        []


stemColour : String
stemColour =
    "#5f8f76"


leaves : Int -> List (Html msg)
leaves y =
    [ path ("M100 " ++ String.fromInt y ++ " q-16 -18 -36 -13 q10 20 36 13z") "#347556"
    , path ("M101 " ++ String.fromInt (y - 22) ++ " q16 -18 36 -13 q-10 20 -36 13z") "#347556"
    ]


parts : Kind -> List (Html msg)
parts kind =
    case kind of
        Pansy ->
            line "M100 236 C110 200 90 168 100 118" stemColour "4"
                :: leaves 200
                ++ [ oval ( 85, 91 ) ( 20, 21 ) "#8f7fb8" []
                   , oval ( 115, 91 ) ( 20, 21 ) "#8f7fb8" []
                   , oval ( 79, 113 ) ( 19, 17 ) "#d9cff0" []
                   , oval ( 121, 113 ) ( 19, 17 ) "#d9cff0" []
                   , path "M100 105 C66 118 78 150 100 142 C122 150 134 118 100 105z" "#d9cff0"
                   , path "M100 110 L87 126 Q100 135 113 126z" "#3b2f5c"
                   , oval ( 100, 110 ) ( 5, 5 ) "#e2c27a" []
                   ]

        Daisy ->
            let
                petal turn =
                    -- The thin gold edge keeps a cream petal visible on light paper.
                    oval ( 100, 79 ) ( 6, 13 ) "#f6f1e6" [ at "stroke" "#c4a466", at "stroke-width" "1", at "transform" ("rotate(" ++ String.fromInt turn ++ " 100 96)") ]
            in
            line "M100 236 C91 200 109 154 100 104" stemColour "4"
                :: leaves 208
                ++ List.map (\n -> petal (n * 30)) (List.range 0 11)
                ++ [ oval ( 100, 96 ) ( 9, 9 ) "#e2c27a" [] ]

        Tulip ->
            line "M100 236 C107 200 93 180 100 130" stemColour "4"
                :: leaves 212
                ++ [ path "M80 92 Q76 130 100 132 Q124 130 120 92 L109 105 L100 86 L91 105z" "#dc9aa0"
                   , path "M100 86 L109 105 Q110 124 100 132 Q90 124 91 105z" "#c47c85"
                   ]

        Rosemary ->
            List.concat
                [ sprig ( 100, 236 ) ( 102, 160 ) ( 106, 84 )
                , sprig ( 94, 236 ) ( 82, 184 ) ( 58, 134 )
                , sprig ( 108, 236 ) ( 122, 180 ) ( 150, 126 )
                ]

        Sprout ->
            [ line "M100 236 C100 214 101 204 100 176" "#8eb89f" "5"
            , path "M100 188 q18 -30 46 -18 q-18 30 -46 18z" "#8eb89f"
            , path "M100 188 q-18 -30 -46 -18 q18 30 46 18z" "#8eb89f"
            ]


{-| A stem of rosemary along a curve, with needles, and a bud here and there.
-}
sprig : ( Float, Float ) -> ( Float, Float ) -> ( Float, Float ) -> List (Html msg)
sprig ( x0, y0 ) ( cx, cy ) ( x1, y1 ) =
    let
        n =
            String.fromFloat

        needle i =
            let
                t =
                    toFloat i / 12

                u =
                    1 - t

                x =
                    toFloat (round (u * u * x0 + 2 * u * t * cx + t * t * x1))

                y =
                    toFloat (round (u * u * y0 + 2 * u * t * cy + t * t * y1))

                leaf =
                    line ("M" ++ n x ++ " " ++ n y ++ " l-12 -12 M" ++ n x ++ " " ++ n y ++ " l12 -12")
                        (if modBy 2 i == 1 then
                            "#6fa287"

                         else
                            "#4d8668"
                        )
                        "3"
            in
            if modBy 4 i == 0 then
                [ leaf, oval ( x - 8, y - 10 ) ( 5, 5 ) "#b7bdf0" [] ]

            else
                [ leaf ]
    in
    line ("M" ++ n x0 ++ " " ++ n y0 ++ " Q" ++ n cx ++ " " ++ n cy ++ " " ++ n x1 ++ " " ++ n y1) "#7d8f72" "3"
        :: List.concatMap needle (List.range 2 11)


{-| A flower, sized by the stylesheet through its class. Soft ones are pressed.
-}
flower : Bool -> Kind -> Html msg
flower soft kind =
    svgNode "svg"
        [ at "viewBox" "30 60 140 180"
        , at "aria-hidden" "true"
        , at "class"
            (if soft then
                "flower flower-soft"

             else
                "flower"
            )
        ]
        (parts kind)


{-| The little daisy who keeps the side of Files company.
-}
buddy : Html msg
buddy =
    let
        petal turn =
            oval ( 50, 19 ) ( 12, 17 ) "#f6f1e6" [ at "stroke" "#c4a466", at "stroke-width" "1", at "transform" ("rotate(" ++ String.fromInt (turn * 45) ++ " 50 50)") ]

        face d =
            line d "#3b2f22" "3"
    in
    svgNode "svg"
        [ at "viewBox" "0 0 100 100", at "aria-hidden" "true", at "class" "buddy" ]
        (List.map petal (List.range 0 7)
            ++ [ oval ( 50, 50 ) ( 25, 25 ) "#f2d58c" []
               , face "M38 48 q4 -6 8 0"
               , face "M54 48 q4 -6 8 0"
               , face "M45 57 q5 6 10 0"
               , oval ( 34, 56 ) ( 5, 3.5 ) "#e79aa0" []
               , oval ( 66, 56 ) ( 5, 3.5 ) "#e79aa0" []
               ]
        )


{-| A small line icon from its path, beside a word that says the same.
-}
icon : String -> Html msg
icon d =
    svgNode "svg"
        [ at "viewBox" "0 0 24 24", at "aria-hidden" "true", at "class" "icon" ]
        [ line d "currentColor" "1.6" ]


{-| A thought's state as a drawn mark: an open ring to do, half full while doing,
ticked when done, and a small dot for a note.
-}
state : Keyword -> Html msg
state keyword =
    let
        ring colour =
            oval ( 12, 12 ) ( 8, 8 ) "none" [ at "stroke" colour, at "stroke-width" "2" ]

        mark name shapes =
            svgNode "svg"
                [ at "viewBox" "0 0 24 24", at "class" "state-mark", at "role" "img", at "aria-label" name ]
                shapes
    in
    case keyword of
        Todo ->
            mark "To do" [ ring "var(--color-wait)" ]

        Doing ->
            mark "Doing" [ ring "#5f9c7c", path "M12 6a6 6 0 0 1 0 12z" "#5f9c7c" ]

        Done ->
            mark "Done" [ ring "#5f9c7c", line "M8 12l3 3 5-6" "#5f9c7c" "2.4" ]

        Note ->
            mark "Note" [ oval ( 12, 12 ) ( 3.5, 3.5 ) "var(--color-line)" [] ]


{-| A note folded shut.
-}
envelope : Html msg
envelope =
    let
        fold d fill =
            svgNode "path" [ at "d" d, at "fill" fill, at "stroke" "#b9a47c", at "stroke-width" "1.5", at "stroke-linejoin" "round" ] []
    in
    svgNode "svg"
        [ at "viewBox" "0 0 200 92", at "class" "envelope", at "role" "img", at "aria-label" "A note, folded shut" ]
        [ fold "M2 2h196v88H2z" "#e6d9bd", fold "M2 2l98 52 98-52" "#efe5ce" ]
