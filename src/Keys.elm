module Keys exposing (Entry, commands, helpText, keys)

{-| The one list of keys and commands (OML0013): `?` and `:help` show it, and the
hints under the outline are drawn from it. `check-keys.sh` makes sure the README
names each of them.

@docs Entry, commands, helpText, keys

-}


{-| `hinted` keys are also shown under the outline.
-}
type alias Entry =
    { keys : List String
    , label : String
    , hinted : Bool
    }


keys : List Entry
keys =
    [ Entry [ "j", "k" ] "move" True
    , Entry [ "o", "O" ] "add" True
    , Entry [ "s" ] "subtask" True
    , Entry [ ">", "<" ] "indent" True
    , Entry [ "Tab" ] "indent cycle" True
    , Entry [ "e" ] "title" True
    , Entry [ "E" ] "description" True
    , Entry [ "Enter" ] "state" True
    , Entry [ "u" ] "undo" True
    , Entry [ "Ctrl-r" ] "redo" True
    , Entry [ "x" ] "delete" True
    , Entry [ "p", "P" ] "paste" True
    , Entry [ "f" ] "filter" True
    , Entry [ "/" ] "search this file" False
    , Entry [ "n", "N" ] "next and previous match" False
    , Entry [ "z" ] "fold" False
    , Entry [ "Z" ] "zoom" False
    , Entry [ "m" ] "mails" False
    , Entry [ ":" ] "command" True
    ]


{-| Each command as it is typed, and what it does.
-}
commands : List ( String, String )
commands =
    [ ( ":new name", "new file" )
    , ( ":append name", "add this page to a file" )
    , ( ":keep name", "keep this page as a file" )
    , ( ":find text", "search every file" )
    , ( ":archive", "download the dried thoughts" )
    , ( ":book", "the pressed flowers" )
    , ( ":due friday", "a day for this thought" )
    , ( ":again week", "it comes back after you do it" )
    , ( ":garden list", "plain list instead of flowers" )
    , ( ":server", "your task server" )
    , ( ":suggest on", "or off" )
    , ( ":tag name", "thoughts with a tag" )
    , ( ":soon", "thoughts with a day" )
    , ( ":mail", "your mailbox" )
    , ( ":refile name", "move this thought to a file" )
    , ( ":rename name", "rename this file" )
    , ( ":delete", "delete this file, after asking" )
    ]


helpText : String
helpText =
    (List.map (\entry -> String.join " " entry.keys ++ " " ++ entry.label) keys
        ++ List.map (\( command, label ) -> command ++ "  " ++ label) commands
    )
        |> String.join "  "
