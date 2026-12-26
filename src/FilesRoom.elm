module FilesRoom exposing (side, title)

{-| The Files room's side list and title, after mockup 12: your files, then your
pages, with the less used choices at the foot.

@docs side, title

-}

import File
import Flora
import Garden
import Html exposing (Html, button, input, label, li, nav, option, p, select, span, text, ul)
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
            [ Flora.flower False (Garden.flowerOf name), span [] [ text (title name) ] ]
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
    let
        folded =
            model.sideFolded

        word said =
            span [ Attr.class "word" ] [ text said ]

        tile msg mark said =
            Html.button
                [ Attr.class "side-tile", Attr.type_ "button", Events.onClick msg ]
                [ Flora.icon mark, word said ]

        fileTile mark said kind msg =
            label [ Attr.class "side-tile file-pick" ]
                [ Flora.icon mark
                , word said
                , input
                    [ Attr.type_ "file"
                    , Attr.accept kind
                    , Attr.class "file-input"
                    , Events.on "change" (Decode.map msg (Decode.at [ "target", "files", "0" ] File.decoder))
                    ]
                    []
                ]
    in
    nav [ Attr.class "files-side", Attr.attribute "aria-label" "Files" ]
        [ Html.div [ Attr.class "side-head" ]
            [ span [ Attr.class "side-buddy" ] [ Flora.buddy ]
            , span [ Attr.class "side-name" ] [ text "Your garden" ]
            , Html.button
                [ Attr.class "side-fold"
                , Attr.type_ "button"
                , Attr.attribute "aria-label"
                    (if folded then
                        "Show the files"

                     else
                        "Fold the files away"
                    )
                , Attr.attribute "aria-expanded"
                    (if folded then
                        "false"

                     else
                        "true"
                    )
                , Events.onClick (FoldSide (not folded))
                ]
                [ if folded then
                    Flora.buddy

                  else
                    Flora.icon "M14 6l-6 6 6 6"
                ]
            ]
        , Html.button
            [ Attr.class "side-back", Attr.type_ "button", Events.onClick NewPage ]
            [ Flora.icon "M5 19l1-4L16 5l3 3L9 18z", word "Back to writing" ]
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
            [ tile ClickedNewFile "M12 5v14M5 12h14" "New file"
            , fileTile "M4 7h6l2 2h8v10H4z" "Open .org" ".org" FileChosen
            , tile OpenGarden "M12 21v-9M12 12c0-4 3-6 7-6 0 4-3 6-7 6M12 15c0-3-3-5-7-5 0 3 3 5 7 5" "Shared garden"
            , tile OpenServer "M5 5h14v5H5zM5 14h14v5H5zM8 7.5h.01M8 16.5h.01" "Task server"
            , tile OpenFolder "M5 5h14v14H5zM9 9h6M9 12h6M9 15h3" "Emacs folder"
            , tile SaveBackup "M12 4v11M7 11l5 5 5-5M5 20h14" "Save a backup"
            , fileTile "M12 16V5M7 9l5-5 5 5M5 20h14" "Read a backup" ".json" BackupChosen
            , tile ClickedDone "M19 14a7 7 0 1 1-9-9 6 6 0 0 0 9 9z" "Done for now"
            ]
        , Html.p [ Attr.class "side-version" ] [ text "Mental log v0.42.7" ]
        ]
