module FilesRoom exposing (side, title)

{-| The Files room's side list and title, after mockup 12: your files, then your
pages, with the less used choices at the foot.

@docs side, title

-}

import File
import Flora
import Flowers.Button as Button
import Html exposing (Html, button, input, label, li, nav, option, p, select, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Json.Decode as Decode
import Model exposing (Model, Msg(..))
import Quiet
import Rooms


{-| A file's name as it is read: a dated page is its day, a named file has no ".org".
-}
title : String -> String
title name =
    if name == "" then
        "New page"

    else if Rooms.isDatedPage name then
        let
            number =
                String.trim (String.replace ".org" "" (String.dropLeft 19 name))
        in
        if number == "" then
            Quiet.shortDay name

        else
            Quiet.shortDay name ++ ", page " ++ number

    else
        String.replace ".org" "" name


entry : String -> String -> Html Msg
entry current name =
    li []
        [ button
            ([ Attr.class "side-entry", Attr.type_ "button", Events.onClick (SelectFile name) ]
                ++ (if name == current then
                        [ Attr.attribute "aria-current" "true" ]

                    else
                        []
                   )
            )
            [ text (title name) ]
        ]


group : String -> String -> List String -> Html Msg
group heading current names =
    if List.isEmpty names then
        text ""

    else
        Html.div [ Attr.class "side-group" ]
            [ p [ Attr.class "side-label" ] [ text heading ]
            , ul [ Attr.class "side-list" ] (List.map (entry current) names)
            ]


{-| The list beside the outline. A narrow screen shows one menu in its place.
-}
side : Model -> Html Msg
side model =
    let
        ( pages, named ) =
            List.partition Rooms.isDatedPage (List.filter ((/=) "") model.files)

        pageOrder name =
            ( String.left 10 name, String.toInt (String.trim (String.replace ".org" "" (String.dropLeft 19 name))) |> Maybe.withDefault 1 )
    in
    nav [ Attr.class "files-side", Attr.attribute "aria-label" "Files" ]
        [ Button.view Button.Primary [ Events.onClick NewPage ] [ Flora.icon "M14 6l-6 6 6 6", text "Back to writing" ]
        , group "Your files" model.fileName named
        , group "Pages" model.fileName (List.reverse (List.sortBy pageOrder pages))
        , select
            [ Attr.class "file-select side-menu"
            , Attr.value model.fileName
            , Events.onInput SelectFile
            , Attr.attribute "aria-label" "Choose a file"
            ]
            ((if model.fileName == "" then
                [ option [ Attr.value "", Attr.selected True ] [ text "New page" ] ]

              else
                []
             )
                ++ List.map (\name -> option [ Attr.value name, Attr.selected (name == model.fileName) ] [ text (title name) ]) model.files
            )
        , Html.div [ Attr.class "side-foot" ]
            [ Button.view Button.Plain [ Events.onClick ClickedNewFile ] [ text "New file" ]
            , label [ Attr.class "btn btn-plain file-pick" ]
                [ text "Open .org"
                , input
                    [ Attr.type_ "file"
                    , Attr.accept ".org"
                    , Attr.class "file-input"
                    , Events.on "change" (Decode.map FileChosen (Decode.at [ "target", "files", "0" ] File.decoder))
                    ]
                    []
                ]
            , Button.view Button.Plain [ Events.onClick OpenGarden ] [ text "Shared garden" ]
            , Button.view Button.Plain [ Events.onClick OpenFolder ] [ text "Emacs folder" ]
            , Button.view Button.Plain [ Events.onClick SaveBackup ] [ text "Save a backup" ]
            , label [ Attr.class "btn btn-plain file-pick" ]
                [ text "Read a backup"
                , input
                    [ Attr.type_ "file"
                    , Attr.accept ".json"
                    , Attr.class "file-input"
                    , Events.on "change" (Decode.map BackupChosen (Decode.at [ "target", "files", "0" ] File.decoder))
                    ]
                    []
                ]
            , Button.view Button.Plain [ Events.onClick ClickedDone ] [ text "Done for now" ]
            ]
        ]
