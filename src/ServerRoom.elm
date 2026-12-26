module ServerRoom exposing (Form, Answer(..), view)

{-| The task server's screen (OML0094): where it is, how to sign in, and what it answered.

@docs Form, Answer, view

-}

import Flowers.Button as Button
import Html exposing (Html, div, h2, h3, input, label, p, text)
import Html.Attributes as Attr
import Html.Events as Events


{-| What is typed in. The password is empty unless a new one is being typed.
-}
type alias Form =
    { address : String
    , user : String
    , password : String
    }


type Answer
    = Quiet
    | Asking
    | Connected
    | NotThisTime String


view :
    { address : String -> msg, user : String -> msg, password : String -> msg, save : msg, forget : msg, close : msg, back : String }
    -> { form : Form, passwordKept : Bool, answer : Answer }
    -> Html msg
view on state =
    div [ Attr.class "folder server-room" ]
        [ div [] [ Button.view Button.Plain [ Events.onClick on.close ] [ text on.back ] ]
        , h2 [ Attr.class "rest-title" ] [ text "Your task server" ]
        , p [] [ text "Thoughts with a state can also live as tasks on a server of yours, like kernoid." ]
        , Html.form [ Attr.id "server-form", Events.onSubmit on.save ]
            (field "server-address" "Address" "url" state.form.address on.address []
                ++ field "server-user" "Mail address" "email" state.form.user on.user []
                ++ field "server-password"
                    "App password"
                    "password"
                    state.form.password
                    on.password
                    [ Attr.placeholder
                        (if state.passwordKept then
                            "Kept. Type to change it"

                         else
                            ""
                        )
                    , Attr.attribute "aria-describedby" "server-hint"
                    ]
                ++ [ p [ Attr.id "server-hint", Attr.class "server-quiet" ] [ text "Kept in this browser only. Never written to your files, backups or the garden." ]
                   , div [ Attr.class "folder-actions" ]
                        [ Button.view Button.Primary [ Attr.type_ "submit", Attr.disabled (state.answer == Asking) ] [ text "Save and sync" ]
                        , Button.view Button.Plain [ Attr.type_ "button", Events.onClick on.forget ] [ text "Forget on this device" ]
                        ]
                   ]
            )
        , div [ Attr.attribute "role" "status" ] (card state.answer)
        , p [ Attr.class "server-quiet" ] [ text "A password is only sent over https, or to this machine. Changing the server removes no thoughts: they are sent there as new tasks." ]
        ]


field : String -> String -> String -> String -> (String -> msg) -> List (Html.Attribute msg) -> List (Html msg)
field id name kind value typed more =
    [ label [ Attr.for id ] [ text name ]
    , input
        ([ Attr.id id
         , Attr.type_ kind
         , Attr.value value
         , Attr.autocomplete False
         , Events.onInput typed
         ]
            ++ more
        )
        []
    ]


card : Answer -> List (Html msg)
card answer =
    let
        say kind title words =
            [ div [ Attr.class ("server-card " ++ kind) ] [ h3 [] [ text title ], p [] [ text words ] ] ]
    in
    case answer of
        Quiet ->
            []

        Asking ->
            say "is-asking" "Asking..." "Waiting for the server."

        Connected ->
            say "is-connected" "Connected" "The server knows you. Synced pages each have their own list there."

        NotThisTime why ->
            say "is-refused" "Not this time" why
