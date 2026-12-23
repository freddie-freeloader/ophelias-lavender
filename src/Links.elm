module Links exposing (Option, Pick, applyPick, connect, display, onlyLinks, settle, takeTags, targetIds)

{-| Links and tags between thoughts.

While a thought is written, `[[tea shelf]]` and `#home` are plain text. When
the thought is finished (Esc), `[[tea shelf]]` becomes a link to the thought
with that title, written in org-roam's form `[[id:ID][tea shelf]]`, and `#home`
becomes the tag `home`. A name that several thoughts share is a question: the
pick says which options there are, and the user chooses one.

@docs Option, Pick, applyPick, connect, display, onlyLinks, settle, takeTags, targetIds

-}

import Outline exposing (Item)


{-| A thought a name could mean: its lasting org id and its title.
-}
type alias Option =
    { orgId : String
    , title : String
    }


{-| A name in the thought `itemId` that several thoughts share.
-}
type alias Pick =
    { itemId : Int
    , name : String
    , options : List Option
    }


type Piece
    = Text String
    | Named String
    | Linked String String


pieces : String -> List Piece
pieces text =
    case String.indexes "[[" text of
        [] ->
            [ Text text ]

        start :: _ ->
            let
                before =
                    String.left start text

                rest =
                    String.dropLeft (start + 2) text
            in
            case String.indexes "]]" rest of
                [] ->
                    [ Text text ]

                end :: _ ->
                    let
                        inside =
                            String.left end rest

                        after =
                            String.dropLeft (end + 2) rest
                    in
                    Text before :: piece inside :: pieces after


piece : String -> Piece
piece inside =
    case String.split "][" inside of
        [ target, label ] ->
            if String.startsWith "id:" target then
                Linked (String.dropLeft 3 target) label

            else
                Named inside

        _ ->
            Named inside


render : List Piece -> String
render =
    List.map pieceText >> String.concat


pieceText : Piece -> String
pieceText p =
    case p of
        Text t ->
            t

        Named name ->
            "[[" ++ name ++ "]]"

        Linked orgId label ->
            "[[id:" ++ orgId ++ "][" ++ label ++ "]]"


{-| The text as it is shown: a link shows its label, and a name still
waiting to be linked shows its brackets, so it reads as it was written.
-}
display : String -> String
display text =
    pieces text
        |> List.map
            (\p ->
                case p of
                    Text t ->
                        t

                    Named name ->
                        "[[" ++ name ++ "]]"

                    Linked _ label ->
                        label
            )
        |> String.concat


{-| The org ids of the thoughts a text links to.
-}
targetIds : String -> List String
targetIds text =
    pieces text
        |> List.filterMap
            (\p ->
                case p of
                    Linked orgId _ ->
                        Just orgId

                    _ ->
                        Nothing
            )


normName : String -> String
normName =
    String.trim >> String.toLower


{-| Split the `#tags` out of a title. A title with no tag is returned as it is.
-}
takeTags : String -> ( String, List String )
takeTags title =
    let
        words =
            String.words title

        isTag word =
            String.startsWith "#" word
                && (String.length word > 1)
                && String.all tagChar (String.dropLeft 1 word)

        tags =
            List.filter isTag words |> List.map (String.dropLeft 1)
    in
    if List.isEmpty tags then
        ( title, [] )

    else
        ( String.join " " (List.filter (not << isTag) words), tags )


tagChar : Char -> Bool
tagChar c =
    Char.isAlphaNum c || c == '-' || c == '_'


addTags : String -> List String -> String
addTags existing new =
    let
        current =
            List.filter (not << String.isEmpty) (String.split ":" existing)

        added =
            List.foldl
                (\tag acc ->
                    if List.member tag acc then
                        acc

                    else
                        acc ++ [ tag ]
                )
                current
                new
    in
    String.join ":" added


candidates : List Item -> Int -> String -> List Item
candidates items selfId name =
    List.filter
        (\item -> item.id /= selfId && item.orgId /= "" && normName (display item.title) == normName name)
        items


resolve : List Item -> Int -> String -> ( String, List Pick )
resolve items selfId text =
    let
        step p ( done, picks ) =
            case p of
                Named name ->
                    case candidates items selfId name of
                        [] ->
                            ( p :: done, picks )

                        [ only ] ->
                            ( Linked only.orgId name :: done, picks )

                        many ->
                            if List.any (\pick -> pick.name == name) picks then
                                ( p :: done, picks )

                            else
                                ( p :: done
                                , picks
                                    ++ [ { itemId = selfId
                                         , name = name
                                         , options = List.map (\x -> { orgId = x.orgId, title = x.title }) many
                                         }
                                       ]
                                )

                _ ->
                    ( p :: done, picks )

        ( resolved, found ) =
            List.foldl step ( [], [] ) (pieces text)
    in
    ( render (List.reverse resolved), found )


{-| Finish a thought: its `#tags` become tags, and its `[[names]]` become links
to the thoughts in `items` that have that title. Names that several thoughts
share are returned as picks, and are left as text until one is chosen.
-}
settle : List Item -> Item -> ( Item, List Pick )
settle items item =
    let
        ( title, tags ) =
            takeTags item.title

        ( newTitle, titlePicks ) =
            resolve items item.id title

        ( newDescription, descriptionPicks ) =
            resolve items item.id item.description
    in
    ( { item
        | title = newTitle
        , description = newDescription
        , tags = addTags item.tags tags
      }
    , titlePicks ++ descriptionPicks
    )


{-| Add a link to another thought at the end of this one's description.
-}
connect : String -> String -> Item -> Item
connect orgId title item =
    let
        label =
            display title |> String.replace "[" "" |> String.replace "]" ""

        link =
            render [ Linked orgId label ]
    in
    { item
        | description =
            if item.description == "" then
                link

            else
                item.description ++ "\n" ++ link
    }


{-| True when the text holds nothing but links, so there are no words of its own to show.
-}
onlyLinks : String -> Bool
onlyLinks text =
    pieces text
        |> List.all
            (\p ->
                case p of
                    Text t ->
                        String.trim t == ""

                    Linked _ _ ->
                        True

                    Named _ ->
                        False
            )


{-| Link every `[[name]]` in the title and description that means `name`, to the
thought with `orgId`. Used once the user has chosen among a pick's options.
-}
applyPick : String -> String -> Item -> Item
applyPick orgId name item =
    let
        linkAll text =
            pieces text
                |> List.map
                    (\p ->
                        case p of
                            Named n ->
                                if normName n == normName name then
                                    Linked orgId n

                                else
                                    p

                            _ ->
                                p
                    )
                |> render
    in
    { item | title = linkAll item.title, description = linkAll item.description }
