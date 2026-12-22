module FieldVim exposing (Command(..), insertCommand, normalCommand)

{-| Keys for the add and edit field.

Insert mode types text. Normal mode moves, edits and changes modes with vim
keys, including operators with motions and text objects (`dw`, `d$`, `diw`,
`daw`, `ciw`, `dd`, `cc`).

Normal mode can be in the middle of a key sequence, so `normalCommand` takes
the keys still pending and returns the new pending keys with a command, if the
key completed one.

@docs Command, insertCommand, normalCommand

-}

import Buffer exposing (Entry(..), Motion(..), Operator(..), Scope(..), Target(..))


{-| What a key asks the field to do.
-}
type Command
    = Typed String
    | Backspace
    | Shift Int
    | Vertical Int
    | LeaveInsert
    | Submit
    | Cancel
    | Move Motion
    | EnterInsert Entry
    | Operate Operator Target
    | Undo
    | OpenBelow
    | OpenAbove


{-| The command for a key typed in insert mode.
-}
insertCommand : String -> Maybe Command
insertCommand key =
    case key of
        "Escape" ->
            Just LeaveInsert

        "Enter" ->
            Just Submit

        "Backspace" ->
            Just Backspace

        "ArrowLeft" ->
            Just (Shift (-1))

        "ArrowRight" ->
            Just (Shift 1)

        "ArrowUp" ->
            Just (Vertical -1)

        "ArrowDown" ->
            Just (Vertical 1)

        _ ->
            if isCharacter key then
                Just (Typed key)

            else
                Nothing


{-| The keys still pending after a key in normal mode, and the command it completes, if any.
-}
normalCommand : List String -> String -> ( List String, Maybe Command )
normalCommand pending key =
    if key == "Escape" then
        if List.isEmpty pending then
            ( [], Just Cancel )

        else
            ( [], Nothing )

    else if key == "Enter" then
        ( [], Just Submit )

    else
        case pending of
            [] ->
                startSequence key

            [ operator ] ->
                operatorSequence operator key

            [ operator, scope ] ->
                objectSequence operator scope key

            _ ->
                ( [], Nothing )


isCharacter : String -> Bool
isCharacter key =
    List.length (String.toList key) == 1


startSequence : String -> ( List String, Maybe Command )
startSequence key =
    case key of
        "d" ->
            ( [ "d" ], Nothing )

        "c" ->
            ( [ "c" ], Nothing )

        "x" ->
            ( [], Just (Operate Delete (Over Right)) )

        "D" ->
            ( [], Just (Operate Delete (Over LineEnd)) )

        "C" ->
            ( [], Just (Operate Change (Over LineEnd)) )

        "i" ->
            ( [], Just (EnterInsert Before) )

        "a" ->
            ( [], Just (EnterInsert After) )

        "I" ->
            ( [], Just (EnterInsert FirstColumn) )

        "A" ->
            ( [], Just (EnterInsert LastColumn) )

        "o" ->
            ( [], Just OpenBelow )

        "O" ->
            ( [], Just OpenAbove )

        "u" ->
            ( [], Just Undo )

        _ ->
            ( [], Maybe.map Move (motionKey key) )


{-| After `d` or `c`: the same key again works on the whole line, `i` or `a`
starts a text object, and a motion key works on the text it covers.
-}
operatorSequence : String -> String -> ( List String, Maybe Command )
operatorSequence pendingKey key =
    case operatorOf pendingKey of
        Nothing ->
            ( [], Nothing )

        Just operator ->
            if key == pendingKey then
                ( [], Just (Operate operator WholeLine) )

            else if key == "i" || key == "a" then
                ( [ pendingKey, key ], Nothing )

            else
                ( [], Maybe.map (\motion -> Operate operator (Over motion)) (motionKey key) )


{-| After `d i` or `d a`: `w` picks the word.
-}
objectSequence : String -> String -> String -> ( List String, Maybe Command )
objectSequence pendingKey scopeKey key =
    case operatorOf pendingKey of
        Nothing ->
            ( [], Nothing )

        Just operator ->
            let
                scope =
                    if scopeKey == "i" then
                        Inner

                    else
                        Around
            in
            if key == "w" then
                ( [], Just (Operate operator (Word scope)) )

            else
                ( [], Nothing )


operatorOf : String -> Maybe Operator
operatorOf key =
    case key of
        "d" ->
            Just Delete

        "c" ->
            Just Change

        _ ->
            Nothing


motionKey : String -> Maybe Motion
motionKey key =
    case key of
        "h" ->
            Just Left

        "ArrowLeft" ->
            Just Left

        "l" ->
            Just Right

        "ArrowRight" ->
            Just Right

        "ArrowUp" ->
            Just Up

        "ArrowDown" ->
            Just Down

        "j" ->
            Just Down

        "k" ->
            Just Up

        "w" ->
            Just WordStart

        "e" ->
            Just WordEnd

        "b" ->
            Just WordBack

        "0" ->
            Just LineStart

        "$" ->
            Just LineEnd

        _ ->
            Nothing
