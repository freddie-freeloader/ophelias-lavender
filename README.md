# Mental log

An org-mode style outline that you drive with vim keys. It runs in the
browser: the outline is written in Elm, the saved files live in DuckDB-WASM
(in the browser's OPFS), and tasks can sync with a JMAP Task server.

## Running it

Everything runs under devenv:

```bash
devenv up
```

This starts three processes:

- `elm`: rebuilds `dist/elm.js` when the sources change; the page reloads itself.
- `web`: serves the project at http://127.0.0.1:8000.
- `jmap-stub`: the JMAP task server at http://127.0.0.1:8090 (see below).

Other scripts:

```bash
devenv shell -- build       # build dist/elm.js once
devenv shell -- test        # run the Elm tests (elm-test)
devenv shell -- format      # elm-format the sources
devenv shell -- glue-build  # rebuild the store's TypeScript (and the unused orgize WASM)
```

## Keys

Normal mode:

| Key | Action |
| --- | --- |
| `j` / `k`, arrows | move down / up |
| `G` / `g` | last / first task |
| `o` / `O` | new task below / above, at the same level |
| `s` | new subtask under the selected task |
| `>` / `<`, `Tab` | indent / outdent the task and its subtree; `Tab` cycles indent levels (1 to 5, then back) |
| `e` / `E` | edit the title / the description |
| `Enter` | cycle the state: TODO → DOING → DONE → TODO. A parent sets its whole subtree. |
| `u` | undo the last change |
| `Ctrl-r` | redo |
| `x` or `dd` | delete the task and its subtree (it goes on a paste stack) |
| `p` / `P` | paste the most recently deleted subtree below / above the selected task |
| `f` | cycle the filter: all, open, done |
| `:` | command line (Esc cancels) |
| `?` | key help |

Editing a title or description uses its own vim modes: `h`/`l` move,
`i`/`a` insert, `I`/`A` insert at the line's start or end, `o`/`O` open a line
(in descriptions, which are multi-line), `dd` cuts, `diw`/`daw`/`ciw` act on a
word. `Enter` adds or saves, `Esc` cancels (or leaves insert mode first).

## Commands

Type `:` then one of:

| Command | Action |
| --- | --- |
| `:w` | save the current file as a download (named after the current file) |
| `:new name` | start a new, empty file. `.org` is added when missing; an existing name is refused. |
| `:jmap` | sync tasks with the JMAP stub (see below) |
| `:clear` | remove finished subtrees |
| `:debug` | show the state of the DuckDB store |
| `:help` | show the key summary in the status line |
| `:q` | does nothing here; close the tab |

The toolbar has **New item** (adds a task at the end), **New file** (opens
the command line with `:new ` ready for a name), **Open .org** (opens an
`.org` file from disk), and a **file dropdown** that switches between the
saved files.

## Files and saving

- Each file has its own saved outline, keyed by its file name. The page
  saves after every change to the outline.
- When the page starts, it lists the saved files and opens the first one by
  name, with its tasks.
- Choosing a file in the dropdown loads that file's saved tasks.
- Opening an `.org` file from disk compares times: if the saved copy is newer
  than the file, the saved copy is used; otherwise the file is read and
  replaces the outline.
- The `.org` format keeps a `#+TODO: TODO DOING | DONE` header. A file's own
  `#+TODO` line is kept as it is, and the text before the first headline is
  kept too. Keywords the file declares (such as `WAITING`) are kept on their
  headlines, and `DOING` works even though it is not an org keyword by default.
- Nothing else in a file is lost when it is saved: tags, planning dates and
  property drawers stay under their headline, and unknown keywords stay as
  written. A headline with no keyword is saved as `TODO`, the one change a
  round trip makes.
- Every thought gets a lasting id, written as `:ID:` in its property drawer
  (the form org-roam reads). An id already in a file is kept, and ids are never
  shown on screen.
- Files can be created, but not yet renamed or deleted.

## Sync with a JMAP Task server

`:jmap` syncs the current file's tasks with the server at
http://127.0.0.1:8090:

- Each task has a link to its server task, with the local time of its last
  change and the server's time of its last change.
- Each file has its own task list on the server. A task created here is
  created in that list, and only that list's tasks are added to the outline, so
  tasks from other files stay in theirs.
- Local edits are sent as updates.
- When both sides changed a task, the newer change wins.
- A task deleted here is destroyed on the server, unless the server changed it
  after the delete; then the server's version comes back as an item. Saving the
  file writes a `#+JMAP_DELETED:` line for each pending delete, with its time, so
  reopening it remembers the delete. After a `:jmap`, the next save drops those lines.
- Tasks removed on the server are removed here, unless they changed here since.
- Sync clears the undo history, so undo cannot reverse a sync.

Mapping between keywords and JMAP progress:

| Keyword | JMAP progress |
| --- | --- |
| TODO | `needs-action` (other progress values read as TODO) |
| DOING | `in-process` |
| DONE | `completed` |

A synced file keeps its links in each linked headline's property drawer:
`:JMAP_ID:` (the server's task), `:JMAP_UPDATED:` and `:JMAP_MODIFIED:`. Save
the file and reopen it, and `:jmap` knows those tasks: none is created again.
Links are written when you save the file (`:w`), so save after syncing.

Known limits: sync runs only when you type `:jmap`. A create that is sent again, for example after a lost reply, does not
make a second task: each create has a client id that stays the same, and the
server answers a repeat with the task it made the first time.

Tasks on the server that have no task list (saved before task lists) are not
pulled into any file. A file still syncs the tasks it already links to, wherever
they are listed. Edits made while a sync runs wait until it finishes, and
switching files during a sync stops it before anything is sent to the new file.

## The JMAP stub

`jmap-stub/` is a small Rust server (axum, DuckDB) that speaks the parts of
JMAP Tasks the app uses: the session (`/.well-known/jmap`), `Task/get`, and
`Task/set` for creates, updates and destroys. Each task has an `updated`
time, set by the server on every write, and a `taskListId`: a create must set
it, and updates cannot change it. A `Task/get` with a `filter` on `taskListId`
lists one file's tasks. A create whose client id was used before returns the
task made then.

- It stores tasks in `jmap-stub/data/tasks.duckdb`, created empty.
- `JMAP_STUB_ADDRESS` changes the address (default `127.0.0.1:8090`).
- `JMAP_STUB_DATABASE` changes the database file.

## Project layout

- `src/Main.elm`: wires keys, messages, saving and sync together.
- `src/Model.elm`: the model and messages.
- `src/Outline.elm`, `src/Selection.elm`, `src/Actions.elm`: the outline and its edits.
- `src/Vim.elm`, `src/Editor.elm`, `src/FieldVim.elm`, `src/Buffer.elm`: keys and text fields.
- `src/Commands.elm`, `src/Files.elm`: the `:` commands and file creation.
- `src/Org.elm`, `src/Load.elm`: reading and writing `.org`, and restoring saved outlines.
- `src/Store.elm`, `src/Ports.elm`: the JSON for the browser store, and the ports.
- `src/Sync.elm`, `src/Jmap/`: the sync rules and the JMAP client and reader.
- `src/History.elm`: undo and redo.
- `glue/`: the TypeScript for the DuckDB store. The orgize WASM is no longer read by the app.
- `index.html`: the page script that connects Elm to the glue.
- `tests/`: Elm tests.
