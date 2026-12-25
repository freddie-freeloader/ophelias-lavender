module Starters exposing (view)

{-| Gentle starters for an empty page (OML0079). A starter only changes what the
empty field asks. Nothing is written for you, and the empty page is one tap away.

@docs view

-}

import Flora
import Flowers.Button as Button
import Html exposing (Html, button, div, h2, li, p, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events


type alias Starter =
    { name : String
    , hint : String
    , asks : String
    , flower : Flora.Kind
    }


starters : List Starter
starters =
    [ Starter "Something felt loud" "What it was, and what would help" "What felt loud, and what would help?" Flora.Tulip
    , Starter "A small good thing" "One line is plenty" "What was a small good thing?" Flora.Daisy
    , Starter "How is my battery?" "Full, half, low. No numbers" "Full, half or low?" Flora.Sprout
    , Starter "Put down for later" "So your head can let go of it" "What can wait? It is safe here." Flora.Tulip
    ]


{-| `pick` is given what the field should ask; `close` goes back to the empty page.
-}
view : { pick : String -> msg, close : msg } -> Html msg
view on =
    div [ Attr.class "starters" ]
        [ h2 [ Attr.class "rest-title" ] [ text "Not sure where to start?" ]
        , p [] [ text "Pick a shape for the thought, or keep the empty page." ]
        , ul [ Attr.class "flower-list" ]
            (List.map
                (\starter ->
                    li []
                        [ button [ Attr.class "flower-card", Attr.type_ "button", Events.onClick (on.pick starter.asks) ]
                            [ Flora.flower False starter.flower
                            , span [ Attr.class "card-text" ]
                                [ span [ Attr.class "card-words" ] [ text starter.name ]
                                , span [ Attr.class "card-place" ] [ text starter.hint ]
                                ]
                            ]
                        ]
                )
                starters
            )
        , div [] [ Button.view Button.Ghost [ Events.onClick on.close ] [ text "Just the empty page" ] ]
        ]
