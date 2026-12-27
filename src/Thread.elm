module Thread exposing (view, pageName)

{-| The page of one tag (OML0088, mockups 48 and 50): its thoughts from every page,
strung on a thread, with the dried ones resting at the end.

@docs view, pageName

-}

import Flora
import Html exposing (Html, button, div, h2, h3, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Links
import Model exposing (Model, Msg(..))
import Outline
import Quiet
import Rooms
import Store exposing (Thread, ThreadHit)
import Time
import Timestamp


view : Model -> Thread -> Html Msg
view model thread =
    let
        hits =
            Maybe.withDefault [] thread.hits

        ( dried, kept ) =
            List.partition .dried hits

        today =
            Timestamp.localDate model.zone (Time.millisToPosix model.nowMillis)

        here =
            if String.startsWith today model.fileName then
                "Today"

            else
                pageName model.fileName

        pages =
            orderedPages model.fileName (List.map .file kept)
    in
    div [ Attr.class "thread" ]
        [ h2 [ Attr.class "thread-tag" ] [ text ("#" ++ thread.tag) ]
        , p [ Attr.class "thread-count", Attr.attribute "role" "status" ]
            [ text
                (if thread.hits == Nothing then
                    "Gathering..."

                 else
                    count (List.length hits) "thought" ++ " on " ++ count (List.length (unique (List.map .file hits))) "page"
                )
            ]
        , div []
            (List.map
                (\file ->
                    group
                        (if file == model.fileName then
                            here

                         else
                            pageName file
                        )
                        thread
                        (List.filter (\hit -> hit.file == file) kept)
                )
                pages
            )
        , if List.isEmpty dried then
            text ""

          else
            group "Pressed in the book" thread dried
        , if thread.before /= Nothing && model.appended /= Nothing then
            div [ Attr.class "thread-done", Attr.attribute "role" "status" ]
                [ span [] [ text ("Brought to " ++ here) ]
                , button [ Attr.type_ "button", Events.onClick UndoBring ] [ text "Undo" ]
                ]

          else
            text ""
        , button [ Attr.type_ "button", Attr.class "thread-back", Events.onClick CloseThread ] [ text "Back" ]
        , sheet model here thread
        ]


group : String -> Thread -> List ThreadHit -> Html Msg
group title thread hits =
    section [ Attr.class "thread-page" ]
        [ h3 [] [ text title ]
        , ul [ Attr.attribute "aria-label" title ] (List.map bead hits)
        ]


bead : ThreadHit -> Html Msg
bead hit =
    li
        [ Attr.classList
            [ ( "bead", True )
            , ( "is-done", hit.keyword == Outline.Done )
            , ( "is-dried", hit.dried )
            ]
        ]
        [ button [ Attr.type_ "button", Events.onClick (ChooseInThread (Just ( hit.file, hit.id ))) ]
            [ Flora.state hit.keyword, span [] [ text (Links.display hit.title) ] ]
        ]


sheet : Model -> String -> Thread -> Html Msg
sheet model here thread =
    case
        Maybe.andThen
            (\( file, id ) ->
                Maybe.withDefault [] thread.hits
                    |> List.filter (\hit -> hit.file == file && hit.id == id)
                    |> List.head
            )
            thread.chosen
    of
        Nothing ->
            text ""

        Just hit ->
            div [ Attr.class "thread-sheet", Attr.attribute "role" "dialog", Attr.attribute "aria-label" "This thought" ]
                [ p [] [ text (Links.display hit.title ++ " · " ++ pageName hit.file) ]
                , choice
                    (if hit.dried then
                        "Open it in the book"

                     else
                        "Go to its page"
                    )
                    (GoToThought hit)
                , if hit.dried || hit.file == model.fileName || model.fileName == "" then
                    text ""

                  else
                    choice ("Bring it to " ++ here) (BringThought hit.file hit.id)
                , button [ Attr.type_ "button", Attr.class "thread-close", Events.onClick (ChooseInThread Nothing) ] [ text "Close" ]
                ]


choice : String -> Msg -> Html Msg
choice label msg =
    button [ Attr.type_ "button", Events.onClick msg ] [ text label ]


{-| "12 December" for a day's page, the name without `.org` for any other.
-}
pageName : String -> String
pageName file =
    if Rooms.isDatedPage file then
        Quiet.shortDay file

    else
        String.replace ".org" "" file


{-| This page first, then the named files, then the days, newest first.
-}
orderedPages : String -> List String -> List String
orderedPages current files =
    let
        ( here, others ) =
            List.partition ((==) current) (unique files)

        ( days, named ) =
            List.partition Rooms.isDatedPage others
    in
    here ++ List.sort named ++ List.reverse (List.sort days)


unique : List String -> List String
unique =
    List.foldr
        (\x seen ->
            if List.member x seen then
                seen

            else
                x :: seen
        )
        []


count : Int -> String -> String
count n word =
    String.fromInt n
        ++ " "
        ++ word
        ++ (if n == 1 then
                ""

            else
                "s"
           )
