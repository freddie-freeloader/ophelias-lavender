module Buffer exposing
    ( Buffer, Motion(..), Scope(..), Target(..), Operator(..), Entry(..)
    , empty, fromString, toString, length
    , insert, replaceText, caret, backspace, shift, moveLines, move, enterInsert, openLine, clampNormal
    , operate, undo
    )

{-| A line of text with a cursor, edited the way vim edits a line.

The cursor is an index into the characters. In normal mode it sits on a
character; in insert mode it may sit just after the last one.

Every change first records a snapshot, so `undo` can bring back the text
from before the change. Entering insert mode records one too, so typing a
whole sentence is a single undo step.

@docs Buffer, Motion, Scope, Target, Operator, Entry
@docs empty, fromString, toString, length
@docs insert, replaceText, caret, backspace, shift, moveLines, move, enterInsert, openLine, clampNormal
@docs operate, undo

-}

import Array exposing (Array)
import Char


type alias Buffer =
    { chars : List Char
    , cursor : Int
    , history : List Snapshot
    }


type alias Snapshot =
    { chars : List Char
    , cursor : Int
    }


{-| Where a movement takes the cursor.
-}
type Motion
    = Left
    | Right
    | WordStart
    | WordEnd
    | WordBack
    | LineStart
    | LineEnd
    | Up
    | Down


{-| `Inner` is the word itself, `Around` also takes the spaces next to it.
-}
type Scope
    = Inner
    | Around


{-| The text an operator works on: what a motion covers, a word object, or the whole line.
-}
type Target
    = Over Motion
    | Word Scope
    | WholeLine


type Operator
    = Delete
    | Change


{-| Where insert mode starts: `i`, `a`, `I`, `A`.
-}
type Entry
    = Before
    | After
    | FirstColumn
    | LastColumn


empty : Buffer
empty =
    { chars = [], cursor = 0, history = [] }


fromString : String -> Buffer
fromString text =
    let
        chars =
            String.toList text
    in
    { chars = chars, cursor = List.length chars, history = [] }


toString : Buffer -> String
toString buffer =
    String.fromList buffer.chars


length : Buffer -> Int
length buffer =
    List.length buffer.chars


{-| Type text at the cursor. The cursor moves past what was typed.
-}
insert : String -> Buffer -> Buffer
insert text buffer =
    let
        new =
            String.toList text
    in
    { buffer
        | chars = List.take buffer.cursor buffer.chars ++ new ++ List.drop buffer.cursor buffer.chars
        , cursor = buffer.cursor + List.length new
    }


{-| Put in the text the browser's field now holds, with the caret where the browser
has it. The undo history is kept: a whole typed run is one undo step.
-}
replaceText : String -> Int -> Buffer -> Buffer
replaceText text at buffer =
    let
        chars =
            String.toList text
    in
    { buffer | chars = chars, cursor = min (List.length chars) (max 0 at) }


{-| Where the cursor sits, as a count of characters before it.
-}
caret : Buffer -> Int
caret buffer =
    buffer.cursor


{-| Delete the character before the cursor.
-}
backspace : Buffer -> Buffer
backspace buffer =
    if buffer.cursor <= 0 then
        buffer

    else
        { buffer
            | chars = List.take (buffer.cursor - 1) buffer.chars ++ List.drop buffer.cursor buffer.chars
            , cursor = buffer.cursor - 1
        }


{-| Move the cursor by some characters, staying within the text (insert mode).
-}
shift : Int -> Buffer -> Buffer
shift delta buffer =
    { buffer | cursor = clampTo 0 (length buffer) (buffer.cursor + delta) }


{-| Move the cursor up or down by some lines, keeping its column where the line is long enough (insert mode).
A cursor on the first or last line stays where it is.
-}
moveLines : Int -> Buffer -> Buffer
moveLines delta buffer =
    { buffer | cursor = verticalCursor delta (Array.fromList buffer.chars) buffer.cursor }


{-| Move the cursor with a motion, as in normal mode.
-}
move : Motion -> Buffer -> Buffer
move motion buffer =
    clampNormal { buffer | cursor = cursorAfter motion buffer }


{-| Keep the cursor on a character, as normal mode does.
-}
clampNormal : Buffer -> Buffer
clampNormal buffer =
    { buffer | cursor = clampTo 0 (max 0 (length buffer - 1)) buffer.cursor }


{-| Start insert mode at `i`, `a`, `I` or `A`. Records a snapshot first.
-}
enterInsert : Entry -> Buffer -> Buffer
enterInsert entry buffer =
    let
        saved =
            checkpoint buffer

        cursor =
            case entry of
                Before ->
                    saved.cursor

                After ->
                    saved.cursor + 1

                FirstColumn ->
                    lineStartOf (Array.fromList saved.chars) saved.cursor

                LastColumn ->
                    lineEndOf (Array.fromList saved.chars) saved.cursor
    in
    { saved | cursor = clampTo 0 (length saved) cursor }


{-| Open a new empty line below (`True`) or above (`False`) the cursor's line,
and put the cursor on it, ready for insert mode.
-}
openLine : Bool -> Buffer -> Buffer
openLine below buffer =
    let
        saved =
            checkpoint buffer

        arr =
            Array.fromList saved.chars

        at =
            if below then
                lineEndOf arr saved.cursor

            else
                lineStartOf arr saved.cursor
    in
    { saved
        | chars = List.take at saved.chars ++ [ '\n' ] ++ List.drop at saved.chars
        , cursor =
            at
                + (if below then
                    1

                   else
                    0
                  )
    }


{-| Apply an operator to the text a target covers. Returns the new buffer, and
whether insert mode should start now (that is what `c` does).
-}
operate : Operator -> Target -> Buffer -> ( Buffer, Bool )
operate operator target buffer =
    let
        ( from, to ) =
            rangeOf target buffer

        saved =
            checkpoint buffer

        removed =
            { saved
                | chars = List.take from saved.chars ++ List.drop to saved.chars
                , cursor = from
            }
    in
    case operator of
        Delete ->
            ( clampNormal removed, False )

        Change ->
            ( removed, True )


{-| Go back to the text from before the last change.
-}
undo : Buffer -> Buffer
undo buffer =
    case buffer.history of
        [] ->
            buffer

        previous :: rest ->
            { buffer | chars = previous.chars, cursor = previous.cursor, history = rest }


checkpoint : Buffer -> Buffer
checkpoint buffer =
    { buffer
        | history = List.take 100 ({ chars = buffer.chars, cursor = buffer.cursor } :: buffer.history)
    }



-- RANGES


{-| The characters a target covers, as a half-open range [from, to).
-}
rangeOf : Target -> Buffer -> ( Int, Int )
rangeOf target buffer =
    let
        arr =
            Array.fromList buffer.chars

        n =
            Array.length arr

        cursor =
            buffer.cursor

        between a b =
            ( clampTo 0 n (min a b), clampTo 0 n (max a b) )
    in
    case target of
        Over motion ->
            case motion of
                Left ->
                    between (cursor - 1) cursor

                Right ->
                    between cursor (cursor + 1)

                WordStart ->
                    between cursor (nextWordStart arr cursor)

                WordEnd ->
                    between cursor (nextWordEnd arr cursor + 1)

                WordBack ->
                    between (prevWordStart arr cursor) cursor

                LineStart ->
                    between 0 cursor

                LineEnd ->
                    between cursor n

                Up ->
                    between (verticalCursor -1 arr cursor) cursor

                Down ->
                    between cursor (verticalCursor 1 arr cursor)

        Word scope ->
            wordRange scope arr cursor

        WholeLine ->
            ( 0, n )


cursorAfter : Motion -> Buffer -> Int
cursorAfter motion buffer =
    let
        arr =
            Array.fromList buffer.chars

        cursor =
            buffer.cursor
    in
    case motion of
        Left ->
            cursor - 1

        Right ->
            cursor + 1

        WordStart ->
            nextWordStart arr cursor

        WordEnd ->
            nextWordEnd arr cursor

        WordBack ->
            prevWordStart arr cursor

        LineStart ->
            lineStartOf arr cursor

        LineEnd ->
            lineEndOf arr cursor - 1

        Up ->
            verticalCursor -1 arr cursor

        Down ->
            verticalCursor 1 arr cursor


{-| Index of the first character of the line the cursor is on.
-}
lineStartOf : Array Char -> Int -> Int
lineStartOf arr cursor =
    if cursor <= 0 || Array.get (cursor - 1) arr == Just '\n' then
        max 0 cursor

    else
        lineStartOf arr (cursor - 1)


{-| Index of the line break that ends the cursor's line, or the text length on the last line.
-}
lineEndOf : Array Char -> Int -> Int
lineEndOf arr cursor =
    if cursor >= Array.length arr || Array.get cursor arr == Just '\n' then
        min cursor (Array.length arr)

    else
        lineEndOf arr (cursor + 1)


{-| The cursor after moving `delta` lines (-1 up, 1 down), at the same column,
or at the end of that line when it is shorter.
-}
verticalCursor : Int -> Array Char -> Int -> Int
verticalCursor delta arr cursor =
    let
        start =
            lineStartOf arr cursor

        column =
            cursor - start
    in
    if delta < 0 then
        if start == 0 then
            cursor

        else
            let
                previousEnd =
                    start - 1

                previousStart =
                    lineStartOf arr previousEnd
            in
            min (previousStart + column) previousEnd

    else
        let
            end =
                lineEndOf arr cursor
        in
        if end >= Array.length arr then
            cursor

        else
            let
                nextStart =
                    end + 1
            in
            min (nextStart + column) (lineEndOf arr nextStart)


{-| The word under the cursor, as [from, to). `Around` adds the spaces beside it.
-}
wordRange : Scope -> Array Char -> Int -> ( Int, Int )
wordRange scope arr cursor =
    let
        n =
            Array.length arr

        cls =
            classAt arr cursor

        startOf j =
            if j > 0 && classAt arr (j - 1) == cls then
                startOf (j - 1)

            else
                j

        endOf j =
            if j < n && classAt arr j == cls then
                endOf (j + 1)

            else
                j

        spacesAfter j =
            if j < n && classAt arr j == 0 then
                spacesAfter (j + 1)

            else
                j

        spacesBefore j =
            if j > 0 && classAt arr (j - 1) == 0 then
                spacesBefore (j - 1)

            else
                j

        from =
            startOf cursor

        to =
            endOf cursor
    in
    case scope of
        Inner ->
            ( from, to )

        Around ->
            if cls == 0 then
                ( from, runEnd arr (spacesAfter to) )

            else if spacesAfter to > to then
                ( from, spacesAfter to )

            else
                ( spacesBefore from, to )


{-| The end of the run of characters in the same class that starts at `j`.
-}
runEnd : Array Char -> Int -> Int
runEnd arr j =
    let
        cls =
            classAt arr j

        go k =
            if k < Array.length arr && classAt arr k == cls then
                go (k + 1)

            else
                k
    in
    go j



-- WORD MOTIONS


{-| `w`: the start of the next word.
-}
nextWordStart : Array Char -> Int -> Int
nextWordStart arr i =
    let
        cls =
            classAt arr i

        skipRun j =
            if cls /= 0 && j < Array.length arr && classAt arr j == cls then
                skipRun (j + 1)

            else
                j

        skipSpace j =
            if j < Array.length arr && classAt arr j == 0 then
                skipSpace (j + 1)

            else
                j
    in
    skipSpace (skipRun i)


{-| `e`: the last character of the current or next word.
-}
nextWordEnd : Array Char -> Int -> Int
nextWordEnd arr i =
    let
        n =
            Array.length arr

        skipSpace j =
            if j < n && classAt arr j == 0 then
                skipSpace (j + 1)

            else
                j

        start =
            skipSpace (i + 1)

        cls =
            classAt arr start

        finish k =
            if k + 1 < n && classAt arr (k + 1) == cls then
                finish (k + 1)

            else
                k
    in
    if start >= n then
        n - 1

    else
        finish start


{-| `b`: the start of the current or previous word.
-}
prevWordStart : Array Char -> Int -> Int
prevWordStart arr i =
    let
        spaces j =
            if j > 0 && classAt arr j == 0 then
                spaces (j - 1)

            else
                j

        run j =
            if j > 0 && classAt arr (j - 1) == classAt arr j then
                run (j - 1)

            else
                j
    in
    if i <= 0 then
        0

    else
        run (spaces (i - 1))



-- CHARACTER CLASSES


{-| Spaces are 0, word characters 1, and everything else 2. Off the ends counts as a space.
-}
classAt : Array Char -> Int -> Int
classAt arr i =
    case Array.get i arr of
        Nothing ->
            0

        Just c ->
            charClass c


charClass : Char -> Int
charClass c =
    if c == ' ' || c == '\t' then
        0

    else if Char.isAlphaNum c || c == '_' then
        1

    else
        2


clampTo : Int -> Int -> Int -> Int
clampTo low high value =
    max low (min high value)
