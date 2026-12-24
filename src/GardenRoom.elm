module GardenRoom exposing (State, stateDecoder, unknown, view)

{-| The shared garden's screen (OML0069).

@docs State, stateDecoder, unknown, view

-}

import Flowers.Button as Button
import Html exposing (Html, div, h2, p, text)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode


type alias State =
    { joined : Bool
    , busy : Bool
    , message : String
    , link : String
    , offered : Bool
    }


unknown : State
unknown =
    { joined = False, busy = False, message = "", link = "", offered = False }


stateDecoder : Decode.Decoder State
stateDecoder =
    Decode.map5 State
        (Decode.field "joined" Decode.bool)
        (Decode.field "busy" Decode.bool)
        (Decode.field "message" Decode.string)
        (Decode.field "link" Decode.string)
        (Decode.field "offered" Decode.bool)


view : { join : msg, leave : msg, close : msg, back : String } -> State -> Html msg
view on state =
    div [ Attr.class "folder" ]
        [ div [] [ Button.view Button.Plain [ Events.onClick on.close ] [ text on.back ] ]
        , h2 [ Attr.class "rest-title" ] [ text "One garden, on all your devices" ]
        , p []
            [ text
                (if state.joined then
                    "This device is in the garden. Changes travel by themselves, and you can write while the Mac sleeps."

                 else
                    "Your Mac can keep the garden, and this device can share it. Only your own devices can reach it."
                )
            ]
        , div [ Attr.class "folder-actions" ]
            [ if state.joined then
                Button.view Button.Plain [ Events.onClick on.leave ] [ text "Leave the garden" ]

              else
                Button.view Button.Primary [ Events.onClick on.join, Attr.disabled state.busy ] [ text "Join the garden" ]
            ]
        , p [ Attr.attribute "role" "status" ] [ text state.message ]
        , p [] [ text "Pages already here are added beside the others. Nothing is written over." ]
        , p [] [ text "You can leave at any time. This device keeps its copy." ]
        ]
