module Soon exposing (view, groups)

{-| Every thought with a day, gathered from every page (mockup 56). No counts and
nothing red: a day that has gone by is only "still here".

@docs view, groups

-}

import Again
import Due
import Flora
import Html exposing (Html, button, div, h2, h3, li, p, section, span, text, ul)
import Html.Attributes as Attr
import Html.Events as Events
import Links
import Model exposing (Model, Msg(..))
import Outline
import Store exposing (SoonHit)
import Thread
import Time


{-| The thoughts that have a day and are not done, under their headings, soonest
first. A heading with nothing under it is left out.
-}
groups : String -> List SoonHit -> List ( String, List ( SoonHit, String ) )
groups today hits =
    let
        dated =
            List.filterMap
                (\hit ->
                    if hit.keyword == Outline.Done then
                        Nothing

                    else
                        Due.of_ hit.keep |> Maybe.map (Tuple.pair hit)
                )
                hits
                |> List.sortBy (\( hit, day ) -> ( day, hit.file ))

        week =
            Due.addDays 6 today

        under title fits =
            ( title, List.filter (\( _, day ) -> fits day) dated )
    in
    [ under "Still here" (\day -> day < today)
    , under "Today" (\day -> day == today)
    , under "This week" (\day -> day > today && day <= week)
    , under "Later" (\day -> day > week)
    ]
        |> List.filter (\( _, found ) -> not (List.isEmpty found))


view : Model -> Maybe (List SoonHit) -> Html Msg
view model soon =
    let
        today =
            Due.today model.zone model.nowMillis

        found =
            groups today (Maybe.withDefault [] soon)

        word line =
            p [ Attr.class "thread-count", Attr.attribute "role" "status" ] [ text line ]
    in
    div [ Attr.class "thread soon" ]
        [ h2 [ Attr.class "thread-tag" ] [ text "Soon" ]
        , if soon == Nothing then
            word "Gathering..."

          else if List.isEmpty found then
            word "Nothing has a day just now. That is fine."

          else
            word "Only thoughts you gave a day."
        , div [] (List.map (group today) found)
        , button [ Attr.type_ "button", Attr.class "thread-back", Events.onClick CloseSoon ] [ text "Back" ]
        ]


group : String -> ( String, List ( SoonHit, String ) ) -> Html Msg
group today ( title, found ) =
    section [ Attr.class "thread-page" ]
        [ h3 [] [ text title ]
        , ul [ Attr.attribute "aria-label" title ] (List.map (bead today) found)
        ]


bead : String -> ( SoonHit, String ) -> Html Msg
bead today ( hit, day ) =
    let
        page =
            Thread.pageName hit.file

        said =
            if day < today then
                "from " ++ Due.dayMonth today day ++ ", when you're ready · " ++ page

            else if day == today then
                page

            else
                Again.words today day hit.keep ++ " · " ++ page
    in
    li [ Attr.class "soon-thought" ]
        [ button
            [ Attr.type_ "button"
            , Events.onClick
                (GoToThought { file = hit.file, id = hit.id, title = hit.title, keyword = hit.keyword, dried = False })
            ]
            [ Flora.state hit.keyword
            , span [ Attr.class "soon-words" ]
                [ span [] [ text (Links.display hit.title) ]
                , span [ Attr.class "soon-when" ] [ text said ]
                ]
            ]
        ]
