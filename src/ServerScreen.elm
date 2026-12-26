module ServerScreen exposing (open, typed, save, stored, tried)

{-| What happens on the task server's screen.

@docs open, typed, save, stored, tried

-}

import Http
import Jmap.Client exposing (Session)
import Json.Decode as Decode
import Model exposing (Mode(..), Model, Msg(..))
import Ports
import ServerRoom
import Syncing
import Task


open : Model -> Model
open model =
    { model
        | serverOpen = True
        , mode = Normal
        , serverForm = { address = model.jmapUrl, user = model.serverForm.user, password = "" }
        , serverAnswer = ServerRoom.Quiet
    }


typed : (ServerRoom.Form -> ServerRoom.Form) -> Model -> Model
typed change model =
    { model | serverForm = change model.serverForm }


{-| Keep what was typed. The browser answers with `stored`, and then the server is asked.
-}
save : Model -> ( Model, Cmd Msg )
save model =
    let
        form =
            model.serverForm

        address =
            trimmed form.address
    in
    ( { model | serverAnswer = ServerRoom.Asking }
    , Ports.saveServer { address = address, user = String.trim form.user, password = form.password }
    )


{-| An address without spaces or a slash at its end.
-}
trimmed : String -> String
trimmed address =
    let
        bare =
            String.trim address
    in
    if String.endsWith "/" bare then
        trimmed (String.dropRight 1 bare)

    else
        bare


{-| The browser has kept or forgotten the server. After a save, sync the page,
or only sign in when there is no page to sync.
-}
stored : Decode.Value -> Model -> ( Model, Cmd Msg )
stored value model =
    case Decode.decodeValue decoder value of
        Ok kept ->
            let
                url =
                    if kept.address == "" then
                        Jmap.Client.stubUrl

                    else
                        kept.address

                next =
                    { model
                        | jmapUrl = url
                        , jmapAuth = kept.authorization
                        , serverForm = { address = url, user = kept.user, password = "" }
                    }
            in
            if model.serverAnswer /= ServerRoom.Asking then
                ( { next | serverAnswer = ServerRoom.Quiet }, Cmd.none )

            else if model.fileName == "" then
                ( next, Task.attempt ServerTried (Jmap.Client.connect { base = url, authorization = kept.authorization }) )

            else
                Syncing.start next

        Err _ ->
            ( model, Cmd.none )


decoder : Decode.Decoder { address : String, user : String, authorization : String }
decoder =
    Decode.map3 (\address user authorization -> { address = address, user = user, authorization = authorization })
        (Decode.field "address" Decode.string)
        (Decode.field "user" Decode.string)
        (Decode.field "authorization" Decode.string)


tried : Result Http.Error Session -> Model -> Model
tried result model =
    { model
        | serverAnswer =
            case result of
                Ok _ ->
                    ServerRoom.Connected

                Err error ->
                    ServerRoom.NotThisTime (Jmap.Client.describeError error ++ ". Nothing changed here.")
    }
