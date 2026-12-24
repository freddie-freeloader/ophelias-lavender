module FolderRoom exposing (Held, State, compose, stateDecoder, unknown, view)

{-| The org-roam folder's screen, and the text of each file that goes into it
(OML0059). `folder.js` reads and writes the folder.

@docs Held, State, compose, stateDecoder, unknown, view

-}

import Day
import Flowers.Button as Button
import Html exposing (Html, div, h2, li, p, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Json.Encode as Encode
import Org
import Store


type alias State =
    { supported : Bool
    , name : String
    , paused : Bool
    , held : List Held
    , message : String
    }


{-| A file that was not written: it was there already, or changed or was removed
since the app wrote it.
-}
type alias Held =
    { path : String
    , why : String
    , canAdd : Bool
    }


unknown : State
unknown =
    { supported = False, name = "", paused = False, held = [], message = "" }


stateDecoder : Decode.Decoder State
stateDecoder =
    Decode.map5 State
        (Decode.field "supported" Decode.bool)
        (Decode.field "name" Decode.string)
        (Decode.field "paused" Decode.bool)
        (Decode.field "held"
            (Decode.list
                (Decode.map3 Held
                    (Decode.field "path" Decode.string)
                    (Decode.field "why" Decode.string)
                    (Decode.field "canAdd" Decode.bool)
                )
            )
        )
        (Decode.field "message" Decode.string)


type alias Wanted =
    { key : Int
    , date : String
    , existing : String
    , addOnly : Bool
    , pages : List Day.Page
    }


wantedDecoder : Decode.Decoder Wanted
wantedDecoder =
    Decode.map5 Wanted
        (Decode.field "key" Decode.int)
        (Decode.field "date" Decode.string)
        (Decode.field "existing" Decode.string)
        (Decode.field "addOnly" Decode.bool)
        (Decode.field "pages"
            (Decode.list
                (Decode.map3 Day.Page
                    (Decode.field "name" Decode.string)
                    (Decode.field "preamble" Decode.string)
                    (Decode.field "items" Store.itemsDecoder)
                )
            )
        )


{-| The answer to a request for a file's text. "" means there is nothing to write.
With `addOnly`, pages already in the day are left as they are in the folder.
-}
compose : Decode.Value -> Maybe Encode.Value
compose value =
    Decode.decodeValue wantedDecoder value
        |> Result.toMaybe
        |> Maybe.map
            (\wanted ->
                Encode.object
                    [ ( "key", Encode.int wanted.key )
                    , ( "text", Encode.string (textOf wanted) )
                    ]
            )


textOf : Wanted -> String
textOf wanted =
    let
        pages =
            List.map (\page -> { page | items = Day.withIds page.name page.items }) wanted.pages
    in
    if wanted.date == "" then
        case List.filter (.items >> List.isEmpty >> not) pages of
            page :: _ ->
                Org.toOrg page.preamble page.items

            [] ->
                wanted.existing

    else
        let
            there =
                List.map .name (Day.pagesOf wanted.existing)

            writes page =
                if List.member page.name there then
                    not wanted.addOnly

                else
                    not (List.isEmpty page.items)
        in
        case List.filter writes pages of
            [] ->
                wanted.existing

            written ->
                Day.toDay wanted.date wanted.existing written


view : { act : String -> String -> msg, close : msg, takeBack : Maybe msg } -> State -> Html msg
view on state =
    let
        button kind action label =
            Button.view kind [ Events.onClick (on.act action "") ] [ text label ]

        connected =
            state.name /= ""
    in
    div [ Attr.class "folder" ]
        [ div [] [ Button.view Button.Plain [ Events.onClick on.close ] [ text "Back to Files" ] ]
        , h2 [ Attr.class "rest-title" ] [ text "Your garden, in Emacs too" ]
        , p []
            [ text
                (if connected then
                    "Connected to “" ++ state.name ++ "”. Your pages are saved there as you write, and edits made in Emacs are read when you come back."

                 else
                    "Choose your org-roam folder. Your pages become plain .org notes in it."
                )
            ]
        , div [ Attr.class "folder-actions" ]
            (if not state.supported then
                [ button Button.Primary "zip" "Download a folder" ]

             else if not connected then
                [ button Button.Primary "choose" "Choose folder" ]

             else if state.paused then
                [ button Button.Primary "allow" "Allow saving again", button Button.Plain "disconnect" "Disconnect" ]

             else
                [ button Button.Ghost "save" "Sync now", button Button.Plain "disconnect" "Disconnect" ]
            )
        , p [ Attr.attribute "role" "status" ] [ text state.message ]
        , case on.takeBack of
            Just takeBack ->
                Button.view Button.Plain [ Events.onClick takeBack ] [ text "Take back what was read in" ]

            Nothing ->
                text ""
        , ul [ Attr.class "folder-held" ] (List.map (heldRow on.act) state.held)
        , ul [ Attr.class "folder-promises" ]
            [ li [] [ text "Nothing is read or written until you choose." ]
            , li [] [ text "Notes you wrote in Emacs are never rewritten without asking." ]
            , li [] [ text "You can disconnect at any time. The files stay yours." ]
            ]
        ]


heldRow : (String -> String -> msg) -> Held -> Html msg
heldRow act held =
    let
        why =
            case held.why of
                "apart" ->
                    " was edited outside the app, so only new pages are added to it. Changes to its other pages stay here."

                "changed" ->
                    " was changed outside the app in a way that does not match what is here, so it was left as it is."

                "removed" ->
                    " was removed from the folder, so it was not written again."

                _ ->
                    " is already in the folder, so it was left as it is."

        label =
            if held.why == "removed" then
                "Write it again"

            else
                "Add my new pages to it"
    in
    li []
        [ p [] [ text (held.path ++ why) ]
        , if held.canAdd then
            Button.view Button.Ghost [ Events.onClick (act "add" held.path) ] [ text label ]

          else
            text ""
        ]
