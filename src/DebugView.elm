module DebugView exposing (view)

{-| The `:debug` panel: what the DuckDB store holds right now, and the rows of its table.

@docs view

-}

import Flowers.Button as Button
import Html exposing (Html, dd, details, div, dl, dt, p, section, span, summary, table, tbody, td, text, th, thead, tr)
import Html.Attributes as Attr
import Html.Events as Events
import Model exposing (DebugPanel(..), Model, Msg(..))
import Outline
import Store


view : Model -> Html Msg
view model =
    case model.debug of
        Hidden ->
            text ""

        Loading ->
            section [ Attr.class "debug-panel" ]
                [ span [ Attr.class "debug-title" ] [ text "Debug: reading the DuckDB store..." ] ]

        Shown info ->
            section [ Attr.class "debug-panel" ]
                [ div [ Attr.class "debug-head" ]
                    [ span [ Attr.class "debug-title" ] [ text "Debug: DuckDB store" ]
                    , div [ Attr.class "debug-actions" ]
                        [ Button.view Button.Ghost [ Events.onClick DebugRefresh ] [ text "Refresh" ]
                        , Button.view Button.Ghost [ Events.onClick DebugClosed ] [ text "Close" ]
                        ]
                    ]
                , dl [ Attr.class "debug-grid" ]
                    (List.concat
                        [ row "Open" (yesNo info.opened)
                        , row "Database" info.path
                        , row "DuckDB" (orDash info.duckdbVersion)
                        , row "Bundle" (orDash info.bundle)
                        , row "Rows in items" (orDash (Maybe.map String.fromInt info.rows))
                        , row "Columns" (orDash (listOrNothing info.columns))
                        , row "Saves this page" (String.fromInt info.saves)
                        , row "Last save" (orDash info.lastSaveAt)
                        , row "Last error" (orDash info.lastError)
                        , row "OPFS files" (orDash (listOrNothing (List.map storedFileLine info.files)))
                        ]
                    )
                , tableAccordion info
                ]


{-| A closed-by-default accordion with the rows of the `items` table, in stored order.
-}
tableAccordion : Store.DebugInfo -> Html Msg
tableAccordion info =
    details [ Attr.class "debug-accordion" ]
        [ summary [ Attr.class "debug-accordion-summary" ]
            [ text ("Table items (" ++ String.fromInt (List.length info.table) ++ " rows)") ]
        , if List.isEmpty info.table then
            p [ Attr.class "debug-empty" ] [ text "No rows stored." ]

          else
            table [ Attr.class "debug-table" ]
                [ thead []
                    [ tr []
                        (List.map (\heading -> th [] [ text heading ]) [ "pos", "id", "level", "keyword", "title", "description" ])
                    ]
                , tbody [] (List.map tableRowView info.table)
                ]
        ]


tableRowView : Store.TableRow -> Html Msg
tableRowView stored =
    tr []
        [ td [] [ text (String.fromInt stored.pos) ]
        , td [] [ text (String.fromInt stored.id) ]
        , td [] [ text (String.fromInt stored.level) ]
        , td [] [ text (Outline.keywordName stored.keyword) ]
        , td [] [ text stored.title ]
        , td [] [ text stored.description ]
        ]


row : String -> String -> List (Html Msg)
row label value =
    [ dt [] [ text label ], dd [] [ text value ] ]


storedFileLine : Store.StoredFile -> String
storedFileLine file =
    file.name ++ " (" ++ String.fromInt file.size ++ " bytes)"


yesNo : Bool -> String
yesNo flag =
    if flag then
        "yes"

    else
        "no"


orDash : Maybe String -> String
orDash value =
    Maybe.withDefault "-" value


listOrNothing : List String -> Maybe String
listOrNothing values =
    if List.isEmpty values then
        Nothing

    else
        Just (String.join ", " values)
