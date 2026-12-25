module FolderRoom exposing (Found, Held, Preview, State, compose, stateDecoder, unknown, view)

{-| The org-roam folder's screen, and the text of each file that goes into it
(OML0059). `folder.js` reads and writes the folder.

@docs Found, Held, Preview, State, compose, stateDecoder, unknown, view

-}

import Day
import Flora
import Flowers.Button as Button
import Html exposing (Html, div, h2, h3, li, p, pre, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Json.Encode as Encode
import Notes
import Org
import Store


type alias State =
    { supported : Bool
    , name : String
    , paused : Bool
    , held : List Held
    , message : String
    , preview : Maybe Preview
    }


{-| What a chosen folder holds, shown before anything is written.
-}
type alias Preview =
    { found : List Found
    , unlinked : Bool
    }


type alias Found =
    { path : String
    , title : String
    , kind : String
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
    { supported = False, name = "", paused = False, held = [], message = "", preview = Nothing }


stateDecoder : Decode.Decoder State
stateDecoder =
    Decode.map6 State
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
        (Decode.maybe (Decode.field "preview" (Decode.map lookThrough filesDecoder)))


filesDecoder : Decode.Decoder (List ( String, String ))
filesDecoder =
    Decode.list
        (Decode.map2 Tuple.pair
            (Decode.field "path" Decode.string)
            (Decode.field "text" Decode.string)
        )


{-| Notes by their title, then earlier days. Anything else cannot be linked.
-}
lookThrough : List ( String, String ) -> Preview
lookThrough files =
    let
        look ( path, content ) =
            case Notes.parse path content of
                Just note ->
                    Just { path = path, title = note.title, kind = "Note" }

                Nothing ->
                    if String.startsWith "daily/" path then
                        Just { path = path, title = String.replace ".org" "" (String.dropLeft 6 path), kind = "Earlier page" }

                    else
                        Nothing

        found =
            List.filterMap look files
    in
    { found =
        List.sortBy
            (\one ->
                ( if one.kind == "Note" then
                    0

                  else
                    1
                , String.toLower one.title
                )
            )
            found
    , unlinked = List.length found < List.length files
    }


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


view : { act : String -> String -> msg, close : msg, takeBack : Maybe msg, flower : String -> Flora.Kind } -> State -> Html msg
view on state =
    case state.preview of
        Just preview ->
            previewView on state.name preview

        Nothing ->
            folderView on state


previewView : { act : String -> String -> msg, close : msg, takeBack : Maybe msg, flower : String -> Flora.Kind } -> String -> Preview -> Html msg
previewView on name preview =
    let
        row found =
            li [ Attr.class "folder-found-row" ]
                [ Flora.flower False (on.flower found.path)
                , span [ Attr.class "card-text" ]
                    [ span [ Attr.class "card-words" ] [ text found.title ]
                    , span [ Attr.class "card-place" ] [ text found.path ]
                    ]
                , span [ Attr.class "card-place" ] [ text found.kind ]
                ]
    in
    div [ Attr.class "folder" ]
        [ h2 [ Attr.class "rest-title" ] [ text "Here is what’s in your folder" ]
        , p []
            [ text
                (if List.isEmpty preview.found then
                    "“" ++ name ++ "” has no notes to link yet. Your pages will be saved beside what is there."

                 else
                    "Notes in “" ++ name ++ "” can be linked to your thoughts. They stay where they are."
                )
            ]
        , ul [ Attr.class "folder-found" ] (List.map row preview.found)
        , if preview.unlinked then
            p [ Attr.class "card-place" ] [ text "A file without an ID can’t be linked yet. It is left alone." ]

          else
            text ""
        , div [ Attr.class "folder-actions" ]
            [ Button.view Button.Primary [ Events.onClick (on.act "connect" "") ] [ text "Connect the folder" ]
            , Button.view Button.Plain [ Events.onClick (on.act "notnow" "") ] [ text "Not now" ]
            ]
        ]


folderView : { act : String -> String -> msg, close : msg, takeBack : Maybe msg, flower : String -> Flora.Kind } -> State -> Html msg
folderView on state =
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
                    "Choose your org-roam folder. Your pages become plain .org notes in it, and notes you already have can be linked to your thoughts."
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
        , if connected then
            text ""

          else
            div [ Attr.class "folder-where" ]
                [ h3 [] [ text "What goes where" ]
                , pre [] [ text "roam/\n├─ daily/\n│  └─ 2026-12-25.org   ← a day’s pages\n├─ shopping.org         ← a file\n└─ your own notes       ← left alone" ]
                ]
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
