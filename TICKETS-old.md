# Tickets

## Vision

Mental log catches your thoughts before they slip away, and stays quiet while you think.
Sorting can wait.

- Every visit starts on a new, empty page. Older pages wait in the file list.
- Nothing is lost by closing the tab, and the app never makes you sort.
- When you are ready, a page is added to a file or becomes a file of its own.

## Roadmap

The roadmap is the list of phases here. IDs run OML0001 upward and are never reused.
Phases: 0 catch thoughts, 1 sync trust, 2 files, 3 daily use, 4 sync at scale, 5 polish.

| ID | Phase | Type | Title | Depends on |
| --- | --- | --- | --- | --- |
| OML0001 | 1 | Bug | Opening an `.org` file can delete server tasks and lose links | |
| OML0002 | 1 | Bug | Make task creates safe to retry | |
| OML0003 | 1 | Test | Cover link and retry behaviour in sync | OML0001, OML0002, OML0023, OML0024 |
| OML0004 | 1 | Decision | Decide what `:q` should do | |
| OML0005 | 2 | Feature | Rename a file | |
| OML0006 | 2 | Feature | Delete a file, with confirmation | |
| OML0007 | 2 | Test | Round-trip test for `.org` import, edit and save | |
| OML0008 | 2 | Bug | Undo after `:new` brings back the previous file's tasks | |
| OML0009 | 3 | Feature | Search tasks in the current file | |
| OML0010 | 3 | Feature | Search tasks across all files | OML0009 |
| OML0011 | 3 | Feature | Due dates, stored as org `DEADLINE` | |
| OML0012 | 3 | Decision | Decide whether `WAITING` is a real state | |
| OML0013 | 3 | Chore | One source for the key list, shared by `?`, `:help` and the README | |
| OML0014 | 4 | Feature | Sync automatically after edits, with a debounce | OML0003, OML0024 |
| OML0015 | 4 | Feature | Show the last sync time in the status line | |
| OML0016 | 4 | Feature | Conflict view when both sides changed a task | OML0003 |
| OML0017 | 4 | Feature | Bearer token auth for the JMAP client | |
| OML0018 | 4 | Decision | Decide the future of the JMAP stub | |
| OML0019 | 5 | Chore | CI: run `elm-test` and an `elm-format` check on push | |
| OML0020 | 5 | Feature | Narrow-screen layout pass | |
| OML0021 | 5 | Chore | Accessibility: labels and focus order for toolbar buttons | |
| OML0022 | 5 | Decision | Policy for updating the `vendor/ophelias-flowers` submodule | |
| OML0023 | 1 | Bug | Keep each file's tasks separate in sync | |
| OML0024 | 1 | Bug | A sync must not overwrite a file switch or edits made while it runs | |
| OML0025 | 0 | Feature | Start on a new, empty page | |
| OML0026 | 0 | Feature | Keep typing after `Enter` on a page | OML0025 |
| OML0027 | 0 | Feature | Save a thought while it is being typed | OML0025 |
| OML0028 | 0 | Feature | Plain notes: a thought without a state | |
| OML0029 | 0 | Feature | Add a page to an existing file | OML0025 |
| OML0030 | 0 | Feature | Keep a page as a new file | OML0025 |
| OML0031 | 0 | Feature | Use a real text field for typing | |

---

## OML0001: Opening an `.org` file can delete server tasks and lose links

**Type:** Bug · **Phase:** 1 · **Status:** Open

Opening an `.org` file replaces the outline but keeps the previous outline's links
(`Load.fromOrg` does not reset them). Those links no longer match any item, so the next
`:jmap` treats their tasks as deleted here and destroys them on the server. The opened
tasks have no links of their own, so they are created again. The README says links start
fresh, which is not what happens.

**Acceptance**
- Opening an `.org` file, then `:jmap`, never destroys server tasks that belonged to the previous outline.
- Sync a file, close it, reopen the saved `.org`, then `:jmap`: no duplicate tasks on the server.
- The server id survives export and import. One option is an org property drawer (for example `:JMAP_ID:`).
- The README describes what happens to links when a file is opened.

**Files:** `src/Load.elm`, `src/Org.elm`, `src/Main.elm`, `glue/src/orgize.ts` (if the id is read from a drawer), `README.md`

## OML0002: Make task creates safe to retry

**Type:** Bug · **Phase:** 1 · **Status:** Open

If the server accepts creates but the reply is lost, the next sync creates them again.
The client already sends an id with each create, but it is the item's own id, which is only
unique within one file: two files can both send `"1"`.

**Acceptance**
- Each create carries a client-side id that is unique across files and is saved, so it survives a reload.
- A retry with the same id does not make a second task.
- The stub returns the existing task for a repeated create id.

**Files:** `src/Sync.elm`, `src/Store.elm`, `glue/src/store.ts`, `src/Jmap/Client.elm`, `jmap-stub/src/main.rs`, `jmap-stub/src/store.rs`, `jmap-stub/src/tasks.rs`

## OML0003: Cover link and retry behaviour in sync

**Type:** Test · **Phase:** 1 · **Status:** Open · **Depends on:** OML0001, OML0002, OML0023, OML0024

**Acceptance**
- `SyncTest.elm` covers: reopened file keeps links; lost reply then retry; local delete after server change;
  two files stay separate; a file switch or edit during a sync.
- A stub test covers a repeated create with the same id.

**Files:** `tests/SyncTest.elm`, `tests/JmapTaskTest.elm`, `jmap-stub/`

## OML0004: Decide what `:q` should do

**Type:** Decision · **Phase:** 1 · **Status:** Open

`:q` currently only shows "Nothing to quit here. Close the tab when you're done."
The README and `Commands.elm` already agree on this, so only the choice is left.

**Acceptance**
- Either remove `:q` from the command list and the README, or keep it with a clear message.
- The README and `Commands.elm` agree.

**Files:** `src/Commands.elm`, `README.md`

## OML0005: Rename a file

**Type:** Feature · **Phase:** 2 · **Status:** Open

**Acceptance**
- `:rename new-name` changes the saved file's name and keeps its tasks and server links.
- Refuses a name that already exists, as `:new` does.
- The dropdown shows the new name.

**Files:** `src/Files.elm`, `src/Commands.elm`, `glue/src/store.ts`

## OML0006: Delete a file, with confirmation

**Type:** Feature · **Phase:** 2 · **Status:** Open

**Acceptance**
- `:delete` asks for confirmation before removing the saved outline.
- After deleting, the app opens another file, or an empty state if none are left.
- The confirmation says what happens to the file's server tasks (to decide: keep or destroy them).
- The README describes the confirmation.

**Files:** `src/Files.elm`, `src/Commands.elm`, `glue/src/store.ts`

## OML0007: Round-trip test for `.org` import, edit and save

**Type:** Test · **Phase:** 2 · **Status:** Open

**Acceptance**
- A test imports a fixture `.org`, makes edits, exports, and imports the result again. The outline matches.
- The `#+TODO` header and DOING keywords survive the trip.

**Files:** `tests/OrgTest.elm`, `tests/Fixtures.elm`

## OML0008: Undo after `:new` brings back the previous file's tasks

**Type:** Bug · **Phase:** 2 · **Status:** Open

`:new`, then `u`, puts the previous file's tasks into the new file. `Files.create` clears the
history, but `track` in `Main.elm` then records the switch as an ordinary change. The dropdown
and **Open .org** clear the history correctly.

**Acceptance**
- After `:new`, `u` says "Nothing to undo" and the new file stays empty.
- A test covers `:new`, and the dropdown and **Open .org** keep clearing history.

**Files:** `src/Main.elm`, `src/Files.elm`, `tests/HistoryTest.elm`

## OML0009: Search tasks in the current file

**Type:** Feature · **Phase:** 3 · **Status:** Open

**Acceptance**
- A key (to choose, for example `/`) opens a search field. Matching tasks are highlighted, and `n` / `N` move between them.
- Esc leaves search.
- The key is added to the key list (see OML0013).

**Files:** `src/Main.elm`, `src/Vim.elm`, `src/View.elm`

## OML0010: Search tasks across all files

**Type:** Feature · **Phase:** 3 · **Status:** Open · **Depends on:** OML0009

**Acceptance**
- Search results list the file name and task title.
- Choosing a result opens that file and selects the task.

**Files:** `src/Files.elm`, `glue/src/store.ts`, `src/View.elm`

## OML0011: Due dates, stored as org `DEADLINE`

**Type:** Feature · **Phase:** 3 · **Status:** Open

**Acceptance**
- A key or command sets a due date on the selected task.
- The date is written as an org `DEADLINE:` line and read back on import.
- Tasks show their due date, and the filter can show overdue tasks.
- The due date survives a save and reload in the browser store.
- Decide whether due dates sync. The stub already stores `due`, but the app does not send it.

**Files:** `src/Outline.elm`, `src/Org.elm`, `src/Timestamp.elm`, `src/View.elm`, `src/Store.elm`,
`glue/src/store.ts`, `glue/src/orgize.ts`; if it syncs, `src/Sync.elm`, `src/Jmap/Client.elm`

## OML0012: Decide whether `WAITING` is a real state

**Type:** Decision · **Phase:** 3 · **Status:** Open

`Outline.elm` mentions WAITING as open work that reads as TODO, but the app has no way to set it.

**Acceptance**
- Either add WAITING to the cycle and the `#+TODO` header, or remove the mention from `Outline.elm`.
- The README matches.

**Files:** `src/Outline.elm`, `src/Org.elm`, `README.md`

## OML0013: One source for the key list, shared by `?`, `:help` and the README

**Type:** Chore · **Phase:** 3 · **Status:** Open

`?` and `:help` already share `Commands.helpText`. The hints under the outline (`View.hints`) and
the README table are written separately and can drift apart.

**Acceptance**
- The key list lives in one Elm module, used by `?`, `:help` and the on-screen hints.
- A test checks that every key in the list is in the README table.

**Files:** `src/Main.elm`, `src/Commands.elm`, `src/View.elm`, `tests/CommandsTest.elm`

## OML0014: Sync automatically after edits, with a debounce

**Type:** Feature · **Phase:** 4 · **Status:** Open · **Depends on:** OML0003, OML0024

**Acceptance**
- After a pause in edits (for example 5 seconds), the file syncs without `:jmap`.
- A setting turns automatic sync off.
- Sync does not run while a field is in edit mode.

**Files:** `src/Main.elm`, `src/Sync.elm`, `src/Model.elm`

## OML0015: Show the last sync time in the status line

**Type:** Feature · **Phase:** 4 · **Status:** Open

**Acceptance**
- The status line shows "Synced 14:04" after a successful sync.
- A failed sync still shows the error and keeps local changes, as it does now.

**Files:** `src/Main.elm`, `src/View.elm`, `src/Jmap/Client.elm`

## OML0016: Conflict view when both sides changed a task

**Type:** Feature · **Phase:** 4 · **Status:** Open · **Depends on:** OML0003

Today the newer change wins silently.

**Acceptance**
- When both sides changed a task, the app lists it and shows both versions.
- The user picks local, server, or edits the merge.
- Until a choice is made, the task is not written to either side.

**Files:** `src/Sync.elm`, `src/View.elm`, `src/Model.elm`

## OML0017: Bearer token auth for the JMAP client

**Type:** Feature · **Phase:** 4 · **Status:** Open

**Acceptance**
- The client sends a bearer token from its configuration. The token is never put in a URL.
- The stub rejects requests without a valid token when one is configured.

**Files:** `src/Jmap/Client.elm`, `jmap-stub/src/main.rs`

## OML0018: Decide the future of the JMAP stub

**Type:** Decision · **Phase:** 4 · **Status:** Open

**Acceptance**
- Write down whether the stub stays a dev tool or becomes the real server.
- If it stays a dev tool, the README says so. If it becomes the server, list what changes (auth, storage, hosting).

**Files:** `README.md`, `jmap-stub/`

## OML0019: CI: run `elm-test` and an `elm-format` check on push

**Type:** Chore · **Phase:** 5 · **Status:** Open

The repository has no git remote yet, and 22 Elm files in `src` and `tests` fail
`elm-format --validate` (checked 2026-12-23).

**Acceptance**
- Choose where the repository is hosted, since CI needs a remote.
- Format the existing files first, in a change of their own.
- A push runs `devenv shell -- test` and a format check, and fails on either.
- The README says how to run the same checks locally.

**Files:** new CI config, `README.md`

## OML0020: Narrow-screen layout pass

**Type:** Feature · **Phase:** 5 · **Status:** Open

**Acceptance**
- At a phone width, the outline, toolbar and command line are all usable.
- The keyboard-only flow still works where a keyboard is present.

**Files:** `app.css`, `src/View.elm`

## OML0021: Accessibility: labels and focus order for toolbar buttons

**Type:** Chore · **Phase:** 5 · **Status:** Open

`Tab` indents the selected task, and `index.html` blocks its default everywhere, so it cannot
move the focus at all today.

**Acceptance**
- Decide how `Tab` can both indent and move focus (for example, indent only when the outline has focus).
- The file dropdown has an accessible label.
- Every toolbar button has an accessible label.
- Tab order goes through the toolbar, then the outline, in a sensible order.

**Files:** `src/View.elm`, `src/Main.elm`, `index.html`

## OML0022: Policy for updating the `vendor/ophelias-flowers` submodule

**Type:** Decision · **Phase:** 5 · **Status:** Open

**Acceptance**
- Write down when the submodule is updated, and who checks the change.
- The README mentions the policy.

**Files:** `.gitmodules`, `README.md`

## OML0023: Keep each file's tasks separate in sync

**Type:** Bug · **Phase:** 1 · **Status:** Open

The server holds the tasks of every file in one list, and a sync adds every task the current
file has no link to. So `:jmap` in file B pulls in all of file A's tasks, and deleting them in
B then destroys them on the server.

**Acceptance**
- Sync file A, switch to file B, then `:jmap`: none of A's tasks appear in B.
- Each server task records which file it belongs to. One option is a JMAP task list per file.
- Decide where a server task that belongs to no file goes.
- The README describes the rule.

**Files:** `src/Sync.elm`, `src/Jmap/Client.elm`, `src/Jmap/Task.elm`, `src/Main.elm`, `jmap-stub/src/`, `README.md`

## OML0024: A sync must not overwrite a file switch or edits made while it runs

**Type:** Bug · **Phase:** 1 · **Status:** Open

A sync plans the new outline before it sends its writes, then puts that outline in place when
the reply arrives. If another file was opened in between, the first file's tasks replace the
second file's and are saved under its name. Edits made in between are lost.

**Acceptance**
- A sync that finishes after a file switch changes only the file it started from.
- Edits made while a sync runs are kept, and go out with the next sync.
- Tests cover both cases.

**Files:** `src/Main.elm`, `src/Sync.elm`, `src/Model.elm`, `tests/SyncTest.elm`

## OML0025: Start on a new, empty page

**Type:** Feature · **Phase:** 0 · **Status:** Open

The app opens the first saved file by name. It should open an empty page, ready for typing.

**Acceptance**
- Opening the app shows an empty page with the cursor ready to type, also when saved files exist.
- The first thought saves the page under its local date, for example `2026-12-23 thoughts.org`. A second page that day gets its own name.
- A page left empty is not saved and does not appear in the file list.
- A page closed without a choice stays in the file list, and the next visit starts on a new page.
- The toolbar and key hints stay out of sight while typing.
- A page is not synced until it is added to a file or kept; `:jmap` on it says so. This still holds when it is reopened from the list.
- The README describes how the app starts.

**Files:** `index.html`, `src/Main.elm`, `src/Model.elm`, `src/Files.elm`, `src/Timestamp.elm` (UTC only today), `src/Store.elm`, `src/View.elm`, `glue/src/store.ts`, `README.md`

## OML0026: Keep typing after `Enter` on a page

**Type:** Feature · **Phase:** 0 · **Status:** Open · **Depends on:** OML0025

`Enter` adds the task and returns to normal mode, so each new thought needs `o` again.

**Acceptance**
- On a page, `Enter` keeps the thought and opens a fresh line below it.
- `Enter` on an empty line adds nothing and keeps typing mode.
- `Esc` stops typing and keeps a half-typed thought. No question pops up.
- `Enter` in other files works as it does now.
- The README key table matches.

**Files:** `src/Editor.elm`, `src/FieldVim.elm`, `tests/EditorTest.elm`, `README.md`

## OML0027: Save a thought while it is being typed

**Type:** Feature · **Phase:** 0 · **Status:** Open · **Depends on:** OML0025

Only finished tasks are saved, so a reload loses the text in the field.

**Acceptance**
- Closing or reloading the tab in the middle of a thought keeps what was typed, on the page it was typed on.
- Saving does not slow typing down (for example, save after a short pause and when the page is hidden).
- A test covers restoring a half-typed thought.

**Files:** `src/Main.elm`, `src/Store.elm`, `glue/src/store.ts`, `index.html`, `tests/StoreTest.elm`

## OML0028: Plain notes: a thought without a state

**Type:** Feature · **Phase:** 0 · **Status:** Open

Every item is TODO, DOING or DONE, and an org headline without a keyword is read as TODO.

**Acceptance**
- An item can have no state. Thoughts typed on a page start that way.
- A key turns a note into a TODO and back (to choose; `Enter` cycles the states today).
- Notes are written to `.org` without a keyword, and are still notes when read back.
- Notes do not count in `[done/total]`.
- Decide how the open and done filters and `:clear` treat notes, and whether notes sync.

**Files:** `src/Outline.elm`, `src/Org.elm`, `src/Actions.elm`, `src/Sync.elm`, `src/View.elm`, `tests/OrgTest.elm`, `tests/OutlineTest.elm`, `README.md`

## OML0029: Add a page to an existing file

**Type:** Feature · **Phase:** 0 · **Status:** Open · **Depends on:** OML0025

**Acceptance**
- `:append groceries` adds the page's thoughts to the end of `groceries.org`, in order and with their levels, and opens that file.
- The file's own tasks and server links are unchanged. The added thoughts get new ids.
- The page leaves the file list only once the file is saved.
- `u` takes the thoughts out of the file again and brings the page back.
- An unknown name changes nothing and says so.
- There is a way to do this without typing a command.
- The README lists the command.

**Files:** `src/Commands.elm`, `src/Files.elm`, `src/Main.elm`, `src/History.elm`, `src/View.elm`, `glue/src/store.ts`, `tests/FilesTest.elm`, `README.md`

## OML0030: Keep a page as a new file

**Type:** Feature · **Phase:** 0 · **Status:** Open · **Depends on:** OML0025

`:new name` always starts empty, so keeping a page needs its own command. Renaming the saved
outline is shared work with OML0005.

**Acceptance**
- `:keep ideas` saves the page as `ideas.org` with all its thoughts, and the dated page leaves the file list.
- Refuses a name that already exists, as `:new` does, and suggests `:append`.
- There is a way to do this without typing a command.
- The README lists the command.

**Files:** `src/Commands.elm`, `src/Files.elm`, `src/View.elm`, `glue/src/store.ts`, `tests/FilesTest.elm`, `README.md`

## OML0031: Use a real text field for typing

**Type:** Feature · **Phase:** 0 · **Status:** Open

The field is drawn from key presses and is not a text input. A phone keyboard has nothing to
open for, and `Cmd-V` types a "v" instead of pasting.

**Acceptance**
- Typing works with a phone keyboard, paste, dictation and accented characters.
- The vim keys in the field still work with a hardware keyboard.
- Screen readers announce the field and its text.

**Files:** `src/View.elm`, `src/Main.elm`, `src/Editor.elm`, `src/Buffer.elm`, `index.html`, `app.css`
