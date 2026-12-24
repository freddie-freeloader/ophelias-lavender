module BackupTest exposing (suite)

import Backup
import Expect
import Test exposing (Test, describe, test)


file : String -> String -> String
file name title =
    "{\"file\":\"" ++ name ++ "\",\"savedAt\":1,\"preamble\":\"\",\"folded\":[],\"links\":[],\"dried\":[],\"items\":[{\"id\":1,\"title\":\"" ++ title ++ "\",\"description\":\"\",\"keyword\":\"TODO\",\"level\":1,\"orgId\":\"ml-" ++ title ++ "\"}]}"


backup : List String -> String
backup files =
    "{\"app\":\"mental-log\",\"version\":1,\"files\":[" ++ String.join "," files ++ "]}"


names : Result String (List { a | file : String }) -> Result String (List String)
names =
    Result.map (List.map .file)


day : String
day =
    "2026-12-24 thoughts.org"


both : String
both =
    backup [ file day "old", file "home.org" "plant" ]


suite : Test
suite =
    describe "Reading a backup"
        [ test "into an empty browser keeps the names" <|
            \_ -> Backup.plan [] [] both |> names |> Expect.equal (Ok [ day, "home.org" ])
        , test "beside pages of the same name writes over neither" <|
            \_ ->
                Backup.plan [ day, "home.org" ] [] both
                    |> names
                    |> Expect.equal (Ok [ "2026-12-24 thoughts 2.org", "home (imported).org" ])
        , test "twice makes no doubles" <|
            \_ ->
                Backup.plan [] [] both
                    |> Result.andThen (\first -> Backup.plan [] first both)
                    |> names
                    |> Expect.equal (Ok [])
        , test "refuses a file from somewhere else" <|
            \_ -> Backup.plan [] [] "{\"files\":[]}" |> names |> Expect.err
        ]
