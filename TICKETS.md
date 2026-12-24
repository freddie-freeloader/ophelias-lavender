# Mental log: roadmap and tickets

## Vision 🌸

Mental log is a quiet page for whatever is on your mind. Write it down, let it go, and
find it growing when you come back. And when a thought has had its time, press it and keep it.

It borrows three ideas from org-mode and org-roam:

- **Capture:** every visit starts on a new, empty page.
- **Dailies:** each page is kept under its date.
- **Refile:** when you are ready, thoughts move to a file. Or they stay where they are.

[Mockups](https://claude.ai/artifact/JgVxKLNFyCbYhFo98W3GRE) (private to Ophelia)

## Promises 💗

Every ticket keeps these:

- **Safe:** closing the tab never loses anything, and changes can be undone.
- **Quiet:** nothing pops up while writing. One question at a time, and "not now" is always fine.
- **Kind:** no streaks, no reminders to sort, no red dates. Flowers never wilt; they dry only when you choose it.
- **Yours:** plain `.org` files that Emacs can read. Sync is optional.
- **For everyone:** works by keyboard, touch and screen reader, at phone width, and with reduced motion.

## The journey 🌷

Decided 2026-12-23: **the quiet garden is the front door.** The outliner is a room of its
own, entered when you want to tend. Every door is a button; keys are shortcuts.

```text
 Catch  --Done for now-->  Rest (garden)  --a flower-->  One thought
   ^                        |   |   |                        |
   +------Keep writing------+   |   +--> Book <-----Dry------+
                                |   +--> Earlier pages
                                +------> Files (outline, TODO, vim, sync)
```

| Room | One job | Shows | Doors |
| --- | --- | --- | --- |
| Catch | Let it out | Your words and a field | Done for now; Look back (empty page) |
| Rest | See it land | The page's flowers | Keep writing, add or keep, Earlier pages, Book, Files |
| Thought | Wander | One thought and its links | Back, Edit, Refile, Dry |
| Earlier pages | Come back | Pages by day, then your files | Back |
| Book | Remember | Dried flowers by month, from every file | Back, Plant again |
| Files | Tend | The outliner | New page |

The quiet rooms show no mode, file commands or TODO words.

Garden tickets OML0038 to OML0049 were built in commit `a9932fd`. Not all of them have
been checked in the browser, and their entries below still say Open.

## Roadmap 🗺️

Phases and tickets are in building order. IDs are never reused.

### 1. Safe ground 🛟

Nothing gets lost: not your files, not your server tasks.

| ID | Type | Title | Depends on |
| --- | --- | --- | --- |
| OML0001 | Bug | Opening an `.org` file can delete server tasks | |
| OML0024 | Bug | A sync must not overwrite a file switch or edits made while it runs | |
| OML0008 | Bug | Undo after `:new` brings back the previous file's tasks | |
| OML0023 | Bug | Keep each file's tasks separate in sync | |
| OML0032 | Bug | Keep everything in an `.org` file, even what the app does not know | |
| OML0033 | Feature | Give every thought a lasting org id | OML0032 |
| OML0034 | Bug | Recognise synced tasks when a file is reopened | OML0001, OML0033 |
| OML0002 | Bug | Make task creates safe to retry | |
| OML0003 | Test | Cover link and retry behaviour in sync | OML0001, OML0002, OML0023, OML0024, OML0034 |

### 2. Capture 🫧

Open, write, let go. Nothing else on the page.

| ID | Type | Title | Depends on |
| --- | --- | --- | --- |
| OML0025 | Feature | Capture: start on a new, empty page | |
| OML0026 | Feature | Keep typing after `Enter` on a page | OML0025 |
| OML0027 | Feature | Save a thought while it is being typed | OML0025 |
| OML0028 | Feature | Plain notes: a thought without a state | OML0032 |
| OML0031 | Feature | Use a real text field for typing | |
| OML0035 | Feature | A calm place to stop | OML0025 |
| OML0020 | Feature | Narrow-screen layout pass | |
| OML0021 | Chore | Accessibility: labels and focus order for toolbar buttons | |

### 3. Dailies 📅

Find a thought again by the day you had it.

| ID | Type | Title | Depends on |
| --- | --- | --- | --- |
| OML0036 | Feature | Dailies: look back by day | OML0025 |
| OML0037 | Decision | Dailies: how pages map to org-roam's daily files | OML0025 |

### 4. Refile 🧺

Give thoughts a home, when you feel like it.

| ID | Type | Title | Depends on |
| --- | --- | --- | --- |
| OML0029 | Feature | Refile: add a page to an existing file | OML0025 |
| OML0030 | Feature | Refile: keep a page as a new file | OML0025 |
| OML0005 | Feature | Rename a file | |
| OML0006 | Feature | Delete a file, with confirmation | |
| OML0038 | Feature | Refile: move one thought or branch to another file | OML0023, OML0033 |
| OML0009 | Feature | Search tasks in the current file | |
| OML0010 | Feature | Search tasks across all files | OML0009 |
| OML0045 | Feature | Fold a branch | |
| OML0046 | Feature | Zoom into a branch | |
| OML0013 | Chore | One source for the key list, shared by `?`, `:help` and the README | |

### 5. Garden 🌷

Thoughts grow connections, as in org-roam.

| ID | Type | Title | Depends on |
| --- | --- | --- | --- |
| OML0039 | Feature | Links between thoughts | OML0033 |
| OML0042 | Feature | Backlinks: where a thought is mentioned | OML0039 |
| OML0040 | Feature | Garden: thoughts as flowers after `Esc` | OML0035, OML0039 |
| OML0041 | Feature | Garden: open a flower | OML0040, OML0042 |
| OML0047 | Feature | Dry a flower: keep a thought that has had its time | OML0032, OML0033, OML0041 |
| OML0048 | Feature | The pressed-flower book | OML0047 |
| OML0049 | Feature | Fold a dried thought shut | OML0048 |
| OML0043 | Feature | Suggest one connection, gently | OML0041 |
| OML0044 | Feature | Tags | OML0032 |

### 5b. Garden first 🚪

| ID | Type | Title | Depends on |
| --- | --- | --- | --- |
| OML0050 | Bug | A phone can stop typing, and a dry can be undone where it happens | |
| OML0051 | Feature | Catch: open ready to type | OML0050 |
| OML0052 | Feature | Doors: earlier pages, one book, files | OML0051 |
| OML0053 | Feature | One "Put it somewhere" action | OML0052 |
| OML0054 | Feature | Drawn flowers and the two-page book | OML0052 |
| OML0055 | Feature | A suggestion can connect the two thoughts | OML0041 |

### 6. Later 🌙

Good ideas that can wait.

| ID | Type | Title | Depends on |
| --- | --- | --- | --- |
| OML0011 | Feature | Due dates, stored as org `DEADLINE` | OML0032 |
| OML0012 | Decision | Decide whether `WAITING` is a real state | |
| OML0018 | Decision | Decide the future of the JMAP stub, and its login | |
| OML0014 | Feature | Sync automatically after edits, with a debounce | OML0003, OML0024 |
| OML0016 | Feature | Conflict view when both sides changed a task | OML0003 |
| OML0019 | Chore | CI: run `elm-test` and an `elm-format` check on push | |
| OML0022 | Decision | Policy for updating the `vendor/ophelias-flowers` submodule | |

### Closed

| ID | Why |
| --- | --- |
| OML0004 | `:q` stays as it is. The README and the message already agree. |
| OML0007 | Now part of OML0032. |
| OML0015 | Now part of OML0014. |
| OML0017 | Now part of OML0018. |

---

## OML0001: Opening an `.org` file can delete server tasks

**Type:** Bug · **Phase:** 1 · **Status:** Done

Opening an `.org` file replaces the outline but keeps the previous outline's links
(`Load.fromOrg` does not reset them). Those links no longer match any item, so the next
`:jmap` treats their tasks as deleted here and destroys them on the server.

**Acceptance**
- Opening an `.org` file, then `:jmap`, never destroys server tasks that belonged to the previous outline.
- A test covers it.
- Done: a reopened file no longer destroys server tasks. Until OML0034 is done, its tasks may be created again on the server; the README says so.

**Files:** `src/Load.elm`, `src/Main.elm`, `tests/LoadTest.elm`, `README.md`

## OML0024: A sync must not overwrite a file switch or edits made while it runs

**Type:** Bug · **Phase:** 1 · **Status:** Done

A sync plans the new outline before it sends its writes, then puts that outline in place when
the reply arrives. If another file was opened in between, the first file's tasks replace the
second file's and are saved under its name. Edits made in between are lost.

**Acceptance**
- A sync that finishes after a file switch changes only the file it started from.
- Edits made while a sync runs are kept, and go out with the next sync.
- Tests cover both cases.

**Files:** `src/Main.elm`, `src/Sync.elm`, `src/Model.elm`, `tests/SyncTest.elm`

## OML0008: Undo after `:new` brings back the previous file's tasks

**Type:** Bug · **Phase:** 1 · **Status:** Done

`:new`, then `u`, puts the previous file's tasks into the new file. `Files.create` clears the
history, but `track` in `Main.elm` then records the switch as an ordinary change. The dropdown
and **Open .org** clear the history correctly.

**Acceptance**
- After `:new`, `u` says "Nothing to undo" and the new file stays empty.
- A test covers `:new`, and the dropdown and **Open .org** keep clearing history.

**Files:** `src/Main.elm`, `src/Files.elm`, `tests/HistoryTest.elm`

## OML0023: Keep each file's tasks separate in sync

**Type:** Bug · **Phase:** 1 · **Status:** Done

The server holds the tasks of every file in one list, and a sync adds every task the current
file has no link to. So `:jmap` in file B pulls in all of file A's tasks, and deleting them in
B then destroys them on the server.

**Acceptance**
- Sync file A, switch to file B, then `:jmap`: none of A's tasks appear in B.
- Each server task records which file it belongs to. One option is a JMAP task list per file.
- Decided: a server task with no list is not pulled into any file; it stays on the server. A file still syncs the tasks it already links to, even when they are listed elsewhere.
- The README describes the rule.

**Files:** `src/Sync.elm`, `src/Jmap/Client.elm`, `src/Jmap/Task.elm`, `src/Main.elm`, `jmap-stub/src/`, `README.md`

## OML0032: Keep everything in an `.org` file, even what the app does not know

**Type:** Bug · **Phase:** 1 · **Status:** Done

The app keeps a title, description, state and level for each headline. Tags are dropped on
import, and properties (such as org ids), dates and links have no place of their own, so opening
and saving a file made in Emacs can lose them.

**Acceptance**
- Opening a file and saving it without changes gives the same content back.
- Editing one task leaves everything else as it was: tags, property drawers, dates, links, unknown keywords such as `WAITING`, and text before the first headline.
- The browser store keeps these parts too.
- A test imports a fixture with all of them, edits it, exports it and imports it again. The `#+TODO` header and DOING survive.

**Done:** `.org` files are now read line by line in `src/Org.elm`, which keeps tags, planning and drawers (`keep`), unknown keywords (`word`) and the text before the first headline (the preamble). The browser store keeps the same parts in new columns. The orgize parser is no longer used by the app; its glue is left in place until it is removed.

**Files:** `glue/src/orgize.ts`, `src/Org.elm`, `src/Outline.elm`, `src/Store.elm`, `glue/src/store.ts`, `tests/OrgTest.elm`, `tests/Fixtures.elm`

## OML0033: Give every thought a lasting org id

**Type:** Feature · **Phase:** 1 · **Status:** Done · **Depends on:** OML0032

Items have numbers that are only unique within one file and change on import. Links, safe
sync and refile all need an id that stays.

**Acceptance**
- A thought gets an id that is unique across files, written as `:ID:` in its property drawer, the form org-roam reads.
- An id that is already in a file is kept.
- The id survives edits, moves, saving, reopening and refiling.
- Ids are never shown while writing.

**Done:** Every item gets an `orgId` when it is made, loaded or synced (`Main.update` fills any empty one, using the clock). The id has the form `ml-<time in base 36>-<item number in base 36>`. It is written as `:ID:` in the drawer, reused when a file already has one, and stored in the browser store (`org_id`). Not checked in Emacs yet: that org-roam accepts the `ml-` form, which is not a UUID.

**Files:** `src/Outline.elm`, `src/Org.elm`, `src/Editor.elm`, `src/Store.elm`, `glue/src/store.ts`, `glue/src/orgize.ts`, `tests/OrgTest.elm`

## OML0034: Recognise synced tasks when a file is reopened

**Type:** Bug · **Phase:** 1 · **Status:** Done · **Depends on:** OML0001, OML0033

The server links are not in the `.org` text, so a reopened file's tasks look new and are
created on the server again.

**Acceptance**
- Sync a file, save it, reopen the saved `.org`, then `:jmap`: no duplicate tasks on the server.
- This works through the org id, or a server id kept next to it.
- The README describes what happens to links when a file is opened.

**Done:** Each linked headline carries its link in its drawer: `:JMAP_ID:`, `:JMAP_UPDATED:` and `:JMAP_MODIFIED:`, written by `Sync.fileItems` when the file is saved and read back by `Sync.linksOf` when it is opened. Tests in `tests/ReopenTest.elm` cover the save, reopen and sync cycle. Also, OML0001's note "tasks may be created again" no longer applies once a file has been saved after syncing.

**Files:** `src/Load.elm`, `src/Org.elm`, `src/Sync.elm`, `src/Main.elm`, `README.md`

## OML0002: Make task creates safe to retry

**Type:** Bug · **Phase:** 1 · **Status:** Done

If the server accepts creates but the reply is lost, the next sync creates them again.
The client already sends an id with each create, but it is the item's own id, which is only
unique within one file: two files can both send `"1"`.

**Acceptance**
- Each create carries an id that is unique across files and stays the same on a retry, even after the item is edited. It is made from the file's list and the item's id, so it does not depend on OML0033.
- A retry with the same id does not make a second task. Done in the stub and the app.
- The stub returns the existing task for a repeated create id.

**Files:** `src/Sync.elm`, `src/Store.elm`, `glue/src/store.ts`, `src/Jmap/Client.elm`, `jmap-stub/src/main.rs`, `jmap-stub/src/store.rs`, `jmap-stub/src/tasks.rs`

## OML0003: Cover link and retry behaviour in sync

**Type:** Test · **Phase:** 1 · **Status:** Done · **Depends on:** OML0001, OML0002, OML0023, OML0024, OML0034

**Acceptance**
- `SyncTest.elm` covers: reopened file keeps links; lost reply then retry; local delete after server change;
  two files stay separate; a file switch or edit during a sync.
- A stub test covers a repeated create with the same id.

**Done:** Sync tests cover a lost reply and its retry, a reply that links the task it made, a delete after the server changed (it still destroys the task, as the sync module says), and two files' creates never sharing an id. The reopened-file case is in `tests/ReopenTest.elm`, and the file switch and edit-during-sync cases are in `tests/MainTest.elm`. The stub has unit tests for a repeated create (`cargo test`). Bug found and fixed on the way: a create's reply did not link an item that had no link yet, so the next sync created it again.

**Files:** `tests/SyncTest.elm`, `tests/JmapTaskTest.elm`, `jmap-stub/`

## OML0025: Capture: start on a new, empty page

**Type:** Feature · **Phase:** 2 · **Status:** Done

The app opens the first saved file by name. It should open an empty page, ready for typing.

**Acceptance**
- Opening the app shows an empty page with the cursor ready to type, also when saved files exist.
- The first thought saves the page under its local date, for example `2026-12-23 thoughts.org`. A second page that day gets its own name.
- A page left empty is not saved and does not appear in the file list.
- A page closed without a choice stays in the file list, and the next visit starts on a new page.
- The toolbar and key hints stay out of sight while typing.
- A page is not synced until it is added to a file or kept; `:jmap` on it says so. This still holds when it is reopened from the list. (Decided: a named page is in the file list, so it syncs straight away; no separate keep step.)
- The README describes how the app starts.

**Done so far:** the app starts on an empty "new page"; the first thought names it with the local date (a second page that day gets ` 2`); an empty page is not saved, and `:jmap` and `:w` say so; the page is in the file list after it is named. Tests in `tests/CaptureTest.elm`; checked in the browser.

**Done:** the toolbar and key hints step aside while typing (`View.typing`, tested in `tests/CaptureTest.elm`). Decided: a named page syncs straight away, with no separate "keep" step. Closing a page with a choice is covered by the rest screen (OML0035): an unnamed page with content cannot exist, because the first thought names it and an empty page is never saved.

**Files:** `index.html`, `src/Main.elm`, `src/Model.elm`, `src/Files.elm`, `src/Timestamp.elm` (UTC only today), `src/Store.elm`, `src/View.elm`, `glue/src/store.ts`, `README.md`

## OML0026: Keep typing after `Enter` on a page

**Type:** Feature · **Phase:** 2 · **Status:** Done · **Depends on:** OML0025

`Enter` adds the task and returns to normal mode, so each new thought needs `o` again.

**Acceptance**
- On a page, `Enter` keeps the thought and opens a fresh line below it.
- `Enter` on an empty line adds nothing and keeps typing mode.
- `Esc` stops typing and keeps a half-typed thought. No question pops up.
- `Enter` in other files works as it does now.
- The README key table matches.

**Done:** On the capture page, `Enter` saves and opens a fresh line; an empty `Enter` adds nothing; `Esc` saves what is typed and stops (no question). The capture page is the start page and the page named from its first thought; a saved file keeps the old behaviour. Tests in `tests/CaptureTest.elm`; the README key table has the rule.

**Files:** `src/Editor.elm`, `src/FieldVim.elm`, `tests/EditorTest.elm`, `README.md`

## OML0027: Save a thought while it is being typed

**Type:** Feature · **Phase:** 2 · **Status:** Done · **Depends on:** OML0025

Only finished tasks are saved, so a reload loses the text in the field.

**Acceptance**
- Closing or reloading the tab in the middle of a thought keeps what was typed, on the page it was typed on.
- Saving does not slow typing down (for example, save after a short pause and when the page is hidden).
- A test covers restoring a half-typed thought.

**Done:** A thought still being typed is kept per page in a `drafts` table. Elm sends it on each change; the glue waits for a 400 ms pause (or the tab hiding) before writing, then checkpoints, so a reload keeps it. `Esc` saves the thought and clears the draft. Found on the way: draft writes were not checkpointed, so a clear could be lost on reload; fixed by checkpointing. Tests in `tests/CaptureTest.elm`; checked in the browser (type then reload, and Esc then reload).

**Files:** `src/Main.elm`, `src/Store.elm`, `glue/src/store.ts`, `index.html`, `tests/StoreTest.elm`

## OML0028: Plain notes: a thought without a state

**Type:** Feature · **Phase:** 2 · **Status:** Done · **Depends on:** OML0032

Every item is TODO, DOING or DONE, and an org headline without a keyword is read as TODO.

**Acceptance**
- An item can have no state. Thoughts typed on a page start that way.
- A key turns a note into a TODO and back (to choose; `Enter` cycles the states today).
- Notes are written to `.org` without a keyword, and are still notes when read back.
- Notes do not count in `[done/total]`.
- Decide how the open and done filters and `:clear` treat notes, and whether notes sync.

**Done:** A new `Note` state with no keyword. Thoughts on the capture page start as notes; `n` turns a task into a note and a note into a TODO (this item only). Decided: notes show under All only (not Open or Done); they do not count in `[done/total]`; `:clear` keeps them; they are never pushed or pulled, but keep their link so a note turned back into a TODO syncs as an update. Enter on a parent leaves notes under it alone. Headlines with no keyword in a file now read as notes (they used to read as TODO). Tests in `tests/NoteTest.elm`; README updated.

**Files:** `src/Outline.elm`, `src/Org.elm`, `src/Actions.elm`, `src/Sync.elm`, `src/View.elm`, `tests/OrgTest.elm`, `tests/OutlineTest.elm`, `README.md`

## OML0031: Use a real text field for typing

**Type:** Feature · **Phase:** 2 · **Status:** Done

The field is drawn from key presses and is not a text input. A phone keyboard has nothing to
open for, and `Cmd-V` types a "v" instead of pasting.

**Acceptance**
- Typing works with a phone keyboard, paste, dictation and accented characters.
- The vim keys in the field still work with a hardware keyboard.
- Screen readers announce the field and its text.

**Done:** The field is a real `<input>` (a `<textarea>` for descriptions). In insert mode the browser types into it and sends each change with its caret (`FieldTyped`); Elm keeps the text. Outside insert mode it is read-only and the vim keys act on it. Insert-mode keys in Elm are only Esc, and Enter (saves; a description's Enter is a new line). A keyed span gives each field session a fresh element, so a new thought after Enter starts empty. A port puts the caret in place and focuses the field when one opens; typed changes are not sent back, so the caret never jumps during fast typing. Labelled "New thought", "Title" or "Description" for screen readers. Tests in `tests/FieldInputTest.elm` and `tests/Fixtures.elm` (typeText, backspace). Checked in the browser with accented text, Enter, and vim keys.

**Known limit:** arrow keys in insert mode move the browser's caret, but Elm learns the caret only with the next typed change. Esc straight after moving the caret can land a little off.

**Files:** `src/View.elm`, `src/Main.elm`, `src/Editor.elm`, `src/Buffer.elm`, `index.html`, `app.css`

## OML0035: A calm place to stop

**Type:** Feature · **Phase:** 2 · **Status:** Done · **Depends on:** OML0025

Mockup: screen 3, "Done for now".

**Acceptance**
- `Esc` or "Done for now" shows the page's thoughts with three choices: keep writing, add to a file, make it a new file.
- Nothing pops up, and closing the tab is always fine. The page says it is saved.
- The choices work by keyboard, mouse and touch.

**Done:** `Esc` (normal mode) or the "Done for now" button shows the rest screen: this page's thoughts, and the three choices. Choices are buttons, so keyboard, mouse and touch all work. "Keep writing" returns to the page. "Add to a file" appends the thoughts to a chosen file (new ids, sync links dropped, the target is saved, the page's own saved copy is deleted, and a fresh page starts). "Make it a new file" opens the `new` command. Esc on the rest screen goes back.

**Decided:** "Make it a new file" starts a new file by name, and the current thoughts stay in their own file (a page is already a file once named). Thoughts moved to another file lose their sync links and become new tasks there. Checked in the browser: add-to-file moved the thought, removed the page's saved copy and left a fresh page; Keep writing kept the thought; Esc returned from the rest screen.

**Files:** `src/View.elm`, `src/Main.elm`, `src/Model.elm`, `app.css`

## OML0020: Narrow-screen layout pass

**Type:** Feature · **Phase:** 2 · **Status:** Done

**Acceptance**
- At a phone width, the outline, toolbar and command line are all usable.
- The keyboard-only flow still works where a keyboard is present.

**Done:** Checked at 375 px wide: the header, toolbar, file list, outline and key hints all fit without changes. The command line was the gap: it was drawn from key presses, so a phone could not type a command. It is now a real input (`id="field"`, labelled "Command"), using the same typed-text message as the thought field; Esc and Enter stay in Elm. The keyboard flow is covered by tests (`:` opens it). Checked in the browser at phone width.

**Files:** `app.css`, `src/View.elm`

## OML0021: Accessibility: labels and focus order for toolbar buttons

**Type:** Chore · **Phase:** 2 · **Status:** Done

`Tab` indents the selected task, and `index.html` blocks its default everywhere, so it cannot
move the focus at all today.

**Acceptance**
- Decide how `Tab` can both indent and move focus (for example, indent only when the outline has focus).
- The file dropdown has an accessible label.
- Every toolbar button has an accessible label.
- Tab order goes through the toolbar, then the outline, in a sensible order.

**Done:** Decided: `Tab` indents only while the outline (or nothing) has focus. The outline is now focusable (`tabindex`), so Tab moves from the toolbar into it. Elsewhere, and for Shift-Tab, the page does not pass the key to Elm (a capture listener on the window), so focus moves normally. Enter or Space on a toolbar button presses the button only. Labels: the file dropdown ("Choose a file"), the filter group ("Show"), the outline ("Thoughts and tasks"), and the status line is `aria-live`. Checked in the browser: Tab walks the toolbar, and from the last filter button lands in the outline and stays there.

**Not checked in the browser:** Enter on a focused toolbar button (the rule is in place, not yet run).

**Files:** `src/View.elm`, `src/Main.elm`, `index.html`

## OML0036: Dailies: look back by day

**Type:** Feature · **Phase:** 3 · **Status:** Open · **Depends on:** OML0025

**Acceptance**
- Pages can be browsed by day, with all pages of one day together.
- There is a way to the previous and next day that has pages. Empty days are skipped, not shown as gaps.
- Opening an earlier page lets you keep writing on it.
- No counts, streaks or "unsorted" reminders.

**Files:** `src/View.elm`, `src/Files.elm`, `src/Main.elm`, `src/Vim.elm`, `README.md`

## OML0037: Dailies: how pages map to org-roam's daily files

**Type:** Decision · **Phase:** 3 · **Status:** Open · **Depends on:** OML0025

Every visit starts a new page, so one day can have several. By default, org-roam keeps one file per day.

**Acceptance**
- Decide what saving a day gives: one file per page, or one file for the day with each page under its own headline.
- Decide on a file name and title that org-roam recognises.
- The README describes the choice.

**Files:** `src/Org.elm`, `src/Files.elm`, `README.md`

## OML0029: Refile: add a page to an existing file

**Type:** Feature · **Phase:** 4 · **Status:** Done · **Depends on:** OML0025

**Acceptance**
- `:append groceries` adds the page's thoughts to the end of `groceries.org`, in order and with their levels, and opens that file.
- The file's own tasks and server links are unchanged. The added thoughts get new ids.
- The page leaves the file list only once the file is saved.
- `u` takes the thoughts out of the file again and brings the page back.
- An unknown name changes nothing and says so.
- There is a way to do this without typing a command.
- The README lists the command.

**Done:** `:append name` adds the page's thoughts to the end of the file, in order and with their levels, and opens it (`Load.appendedFrom`, `Main.appendTo`, `Main.finishMerge`). The file's own tasks are kept, the added thoughts get new ids and lose their sync links. The page's saved copy is removed after the file's save is queued (both go through one write queue). `u` with no edits left takes the thoughts out and brings the page back (`Load.takeBack`, `Main.undoOrTakeBack`); the append can be taken back until the file or outline changes some other way (`Main.keepAppend`). An unknown name changes nothing. The way without a command is the rest screen's "Add to a file", which does the same. Tests in `tests/MergeTest.elm`; checked in the browser: append, unknown name, undo, and reload.

**Files:** `src/Commands.elm`, `src/Files.elm`, `src/Main.elm`, `src/History.elm`, `src/View.elm`, `glue/src/store.ts`, `tests/FilesTest.elm`, `README.md`

## OML0030: Refile: keep a page as a new file

**Type:** Feature · **Phase:** 4 · **Status:** Done · **Depends on:** OML0025

`:new name` always starts empty, so keeping a page needs its own command. Renaming the saved
outline is shared work with OML0005.

**Acceptance**
- `:keep ideas` saves the page as `ideas.org` with all its thoughts, and the dated page leaves the file list.
- Refuses a name that already exists, as `:new` does, and suggests `:append`.
- There is a way to do this without typing a command.
- The README lists the command.

**Done:** `:keep name` makes the page a saved file of its own (`Main.keepAs`): the name is normalised, a name already in the list is refused with a hint to `:append`, the dated page leaves the list and its saved copy is removed. The new name is saved by the usual change-of-name save. The way without a command is the rest screen's "Make it a new file", which now opens `:keep`. Tests: the parse in `tests/MergeTest.elm`; checked in the browser: a taken name is refused, and `:keep milk` kept the page as `milk.org` and left the dated page out of the list.

**Files:** `src/Commands.elm`, `src/Files.elm`, `src/View.elm`, `glue/src/store.ts`, `tests/FilesTest.elm`, `README.md`

## OML0005: Rename a file

**Type:** Feature · **Phase:** 4 · **Status:** Done

**Acceptance**
- `:rename new-name` changes the saved file's name and keeps its tasks and server links.
- Refuses a name that already exists, as `:new` does.
- The dropdown shows the new name.

**Done:** `:rename name` (`Main.renameFileTo`, shared with `:keep` through `Main.renameFile`): the file is saved under the new name with its thoughts and links, the old saved copy is removed, and the dropdown shows the new name. A taken name is refused. Tests: the parse in `tests/MergeTest.elm`; checked in the browser: `:rename shopping` moved `milk.org` to `shopping.org` with its thought.

**Files:** `src/Files.elm`, `src/Commands.elm`, `glue/src/store.ts`

## OML0006: Delete a file, with confirmation

**Type:** Feature · **Phase:** 4 · **Status:** Done

**Acceptance**
- `:delete` asks for confirmation before removing the saved outline.
- After deleting, the app opens another file, or an empty state if none are left.
- The confirmation says what happens to the file's server tasks (to decide: keep or destroy them).
- The README describes the confirmation.

**Done:** `:delete` asks first (`Main.askDelete`); the next key answers, `y` deletes, anything else keeps the file (`Main.answerDelete`). Decided: the file's server tasks are kept, not destroyed, and the confirmation says so. The page is emptied before the delete, so a later save cannot write the file back; the next file in the list opens (`Main.deleteCurrent`), or the page is empty when none is left. The README lists the command. Tests: the parse in `tests/MergeTest.elm`; checked in the browser: `n` kept the file, `y` deleted it and opened the next, and the last delete left an empty page.

**Files:** `src/Files.elm`, `src/Commands.elm`, `glue/src/store.ts`

## OML0038: Refile: move one thought or branch to another file

**Type:** Feature · **Phase:** 4 · **Status:** Open · **Depends on:** OML0023, OML0033

**Acceptance**
- The selected thought and everything under it can be moved to another file.
- Choosing the file works by typing part of its name, or from a list.
- Its id, links and notes move with it, and its server task is not deleted and created again.
- `u` puts it back.
- You stay where you were, so several thoughts can be moved in a row.

**Files:** `src/Actions.elm`, `src/Files.elm`, `src/Main.elm`, `src/View.elm`, `src/Sync.elm`, `glue/src/store.ts`, `README.md`

## OML0009: Search tasks in the current file

**Type:** Feature · **Phase:** 4 · **Status:** Done

**Acceptance**
- A key (to choose, for example `/`) opens a search field. Matching tasks are highlighted, and `n` / `N` move between them.
- Esc leaves search.
- The key is added to the key list (see OML0013).

**Done:** `/` opens the command line with `/` in it (so a phone keyboard works too). Enter with `/text` sets `Model.search`; thoughts whose title or description contains the text (ignoring case) get the `is-match` highlight, and the cursor goes to the first match after it. `n` / `N` step between matches (wrapping) only while a search is on, so `n` still toggles a note otherwise. Esc clears it. Logic in `Selection.matchesText` and `Selection.stepToMatch`; tests in `tests/SearchTest.elm`. Checked in the browser: 2 matches for "apple", `n` moved to the second, Esc cleared it.

**Files:** `src/Main.elm`, `src/Vim.elm`, `src/View.elm`

## OML0010: Search tasks across all files

**Type:** Feature · **Phase:** 4 · **Status:** Done · **Depends on:** OML0009

**Acceptance**
- Search results list the file name and task title.
- Choosing a result opens that file and selects the task.

**Done:** `:find text` asks the glue (`searchAll`, a `LIKE` query over `outlines`) for every saved file's matches, over the `searchAll` / `searchResults` ports. The results replace the outline with "file title" rows (`Main.findAcross`, `View.resultsView`). Choosing one opens its file and selects the thought once the file has loaded (`pendingSelect`). Checked in the browser: "apple" found 3 across two files, and choosing the one in the other file opened it with that thought selected.

**Files:** `src/Commands.elm`, `src/Main.elm`, `src/Model.elm`, `src/Ports.elm`, `src/Store.elm`, `src/View.elm`, `glue/src/store.ts`, `index.html`, `app.css`

## OML0045: Fold a branch

**Type:** Feature · **Phase:** 4 · **Status:** Done

Mockup: screen 6, "One branch, the rest folded away".

**Acceptance**
- A key and a click close a branch so only its title shows, and open it again. `Tab` is org's key for this, but indents today, so the key is to choose.
- Moving skips what is folded, and moving, deleting or refiling a folded branch takes all of it.
- What is folded is remembered per file.

**Done:** `z` folds or opens the selected branch; a fold mark on each branch with children does the same on click (`FoldClicked`). A folded branch keeps its title and hides what is under it (`Selection.hideFolded`, applied after the filter, so moving skips it). Folds are a set of item ids on `Model.folded`, saved with the file as a `folded` list in the `files` table (`Store.encodeSave` drops ids that are no longer items). Deleting a folded branch already takes all of it (`Outline.deleteSubtree`). Tests: `tests/FoldTest.elm`. Checked in the browser: a fold hid "banana", survived a reload, the fold mark opened it again. Pick `z`, since `Tab` is taken.

**Files:** `src/Outline.elm`, `src/Selection.elm`, `src/Vim.elm`, `src/View.elm`, `src/Store.elm`, `glue/src/store.ts`, `README.md`

## OML0046: Zoom into a branch

**Type:** Feature · **Phase:** 4 · **Status:** Done

Mockup: screen 6, "One branch, the rest folded away".

**Acceptance**
- A key and a click fill the page with one branch. The rest of the file is out of sight.
- The file name stays visible, with one step back to the whole file.
- Edits while zoomed change only that branch, and saving still saves the whole file.

**Done:** `Z` zooms into the selected branch (`Model.zoomed`, a session-only item id; zooming is not saved). `Selection.visible` shows only that branch, and a zoom bar shows the branch's title with a "Whole file" button; Esc goes back too. Edits are by item id, so they change the whole file's list and saving still writes it all. Tests in `tests/FoldTest.elm`. Checked in the browser: `Z` showed only "apple pie" with the zoom bar, and Esc returned to the whole file.

**Files:** `src/Model.elm`, `src/Selection.elm`, `src/Vim.elm`, `src/View.elm`, `src/Main.elm`, `README.md`

## OML0013: One source for the key list, shared by `?`, `:help` and the README

**Type:** Chore · **Phase:** 4 · **Status:** Open

`?` and `:help` already share `Commands.helpText`. The hints under the outline (`View.hints`) and
the README table are written separately and can drift apart.

**Acceptance**
- The key list lives in one Elm module, used by `?`, `:help` and the on-screen hints.
- A test checks that every key in the list is in the README table.

**Files:** `src/Main.elm`, `src/Commands.elm`, `src/View.elm`, `tests/CommandsTest.elm`

## OML0039: Links between thoughts

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0033

**Acceptance**
- `[[tea shelf]]` in a thought is plain text while writing. No suggestions pop up.
- After `Esc`, it becomes a link when a thought has that title. If several do, you choose; if none does, it stays text.
- Links are written as `[[id:...][title]]`, the form org-roam reads, and existing ones are read.
- A link still works after its thought is renamed or refiled.

**Files:** `src/Org.elm`, `src/Outline.elm`, `src/View.elm`, `glue/src/orgize.ts`, `src/Store.elm`, `glue/src/store.ts`, `tests/OrgTest.elm`

## OML0042: Backlinks: where a thought is mentioned

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0039

**Acceptance**
- For any thought, the app can list the thoughts that link to it, across all files, with their file or day.
- The list is right after an edit, a rename, a refile and a delete.

**Files:** `glue/src/store.ts`, `src/Store.elm`, `src/Ports.elm`, `src/Main.elm`

## OML0040: Garden: thoughts as flowers after `Esc`

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0035, OML0039

Mockup: screen 4, "After Esc: today's garden".

**Acceptance**
- After `Esc`, the page's thoughts appear as flowers with their text below. No flowers are shown while writing.
- A thought keeps the same flower every time.
- Linked thoughts stand together, joined by a small path.
- Flowers never wilt with age or neglect, and nothing is counted.
- A setting shows a plain list instead.
- Screen readers get the thoughts as a list, and nothing moves when reduced motion is on.

**Files:** new `src/Garden.elm`, `src/View.elm`, `src/Model.elm`, `app.css`

## OML0041: Garden: open a flower

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0040, OML0042

Mockup: screen 5, "One flower, opened".

**Acceptance**
- Opening a flower shows its thought in large letters, with "Connected to" and "Also mentioned in" below. Everything else is out of sight.
- Choosing a connection opens that thought. Going back returns to where you were.
- The thought can be edited and refiled from here.
- Only direct connections are shown, never the whole graph.

**Files:** new `src/Garden.elm`, `src/View.elm`, `src/Main.elm`, `app.css`

## OML0047: Dry a flower: keep a thought that has had its time

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0032, OML0033, OML0041

Mockup: screen 5, "Dry this flower". Drying is for any thought: finished, outgrown or too heavy.

**Acceptance**
- "Dry this flower" takes the thought and everything under it out of the garden and its file, and keeps it. `u` brings it back.
- A thought dries only when you choose it, never because it is old or unfinished, and the app never suggests it.
- A dried thought can be planted again, in the file it came from.
- It is kept in org's own archive form (`home.org_archive`, with the `ARCHIVE_` properties), so Emacs can read it.
- Links to and from it keep working.
- Drying does not delete its server task, and the next sync does not bring the thought back into the file.
- `:clear` dries finished branches instead of removing them.
- `x` still deletes, for typos and tests, and a dried thought can be deleted for good, with confirmation.

**Files:** `src/Actions.elm`, `src/Org.elm`, `src/Files.elm`, `src/Sync.elm`, `src/Store.elm`, `glue/src/store.ts`, `src/Commands.elm`, new `src/Garden.elm`, `README.md`

## OML0048: The pressed-flower book

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0047

Mockup: screen 7, "The pressed-flower book".

**Acceptance**
- Dried thoughts are kept by the month they were dried, on paper pages, as the same flower in softer colours.
- Months without flowers are skipped.
- The book opens only when you open it. No memories, reminders or counts.
- Choosing a flower shows its thought and connections, and lets you plant it again.
- Screen readers get each month as a list.

**Files:** new `src/Book.elm`, `src/View.elm`, `src/Main.elm`, `src/Store.elm`, `glue/src/store.ts`, `app.css`

## OML0049: Fold a dried thought shut

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0048

Mockup: screen 7, the folded note. For thoughts you want held, but not in view.

**Acceptance**
- A dried thought can be folded shut: its flower stays visible, its words do not, until you unfold it.
- It stays folded in the book, in backlinks, in search results and for screen readers.
- Folding is not encryption: the words are still in the `.org` archive. The README says so.

**Files:** new `src/Book.elm`, `src/Org.elm`, `src/Store.elm`, `glue/src/store.ts`, `README.md`

## OML0043: Suggest one connection, gently

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0041

Mockup: screen 5, "This sounds like...".

**Acceptance**
- An opened flower may suggest one similar thought, never more than one at a time.
- "Not now" hides it, and the same pair is not suggested again.
- Suggestions are worked out on this device and can be turned off.
- Nothing is suggested while writing.

**Files:** `glue/src/store.ts`, `src/Store.elm`, `src/View.elm`, `src/Model.elm`

## OML0044: Tags

**Type:** Feature · **Phase:** 5 · **Status:** Open · **Depends on:** OML0032

**Acceptance**
- `#home` in a thought is plain text while writing, and becomes a tag after `Esc`.
- Tags are written as org tags (`:home:`) and read back.
- Choosing a tag gathers its thoughts across files.

**Files:** `src/Outline.elm`, `src/Org.elm`, `src/Store.elm`, `glue/src/store.ts`, `src/View.elm`, `tests/OrgTest.elm`

## OML0050: A phone can stop typing, and a dry can be undone where it happens

**Type:** Bug · **Phase:** 5b · **Status:** Done

**Acceptance**
- Every typing screen has a button that stops typing; no Esc key is needed.
- After drying from the garden, `u` and a button both bring the thought back.

**Done:** Catch has a "Done for now" button and the outliner a "Stop typing" button. After a dry, `u` or "Bring it back" works in the garden. Tests in `tests/RoomsTest.elm`; checked in the browser at phone width.

## OML0051: Catch: open ready to type

**Type:** Feature · **Phase:** 5b · **Status:** Done · **Depends on:** OML0050

**Acceptance**
- The app opens on an empty page with a focused field, "What is on your mind?".
- No toolbar, mode, key hints or TODO words.
- "Done for now" keeps what is typed and shows the garden.

**Done:** The app opens on a focused field (`Rooms.arrive`). Checked in the browser at phone width, not on a real phone, where the keyboard may wait for a tap.

## OML0052: Doors: earlier pages, one book, files

**Type:** Feature · **Phase:** 5b · **Status:** Done · **Depends on:** OML0051

**Acceptance**
- The rest screen has buttons for earlier pages, the book and files.
- Earlier pages are listed by day; opening one shows its garden, and you can keep writing on it.
- The book holds the dried thoughts of every file.
- Files is the outliner, with a button back to a new page.

**Done:** Earlier pages (`Quiet.earlierView`), one book over every file, and Files with "Back to writing". Fixed on the way: reopening a file dropped its dried thoughts, and a later save would have erased them (`Store.storedDecoder`; test in `tests/DriedStoreTest.elm`).

## OML0053: One "Put it somewhere" action

**Type:** Feature · **Phase:** 5b · **Status:** Done · **Depends on:** OML0052

**Acceptance**
- One button moves a page or a thought to a file, existing or new.
- The `:keep`, `:append` and `:refile` commands stay in Files.

**Done:** The garden has one "Put it somewhere" button, which offers a file or a new file. On one thought it lists your files to tap, or takes a new name, without leaving the quiet room. Tests in `tests/RoomsTest.elm`; checked in the browser at phone width.

## OML0054: Drawn flowers and the two-page book

**Type:** Feature · **Phase:** 5b · **Status:** Done · **Depends on:** OML0052

Mockups: screens 4, 5 and 7.

**Acceptance**
- The flowers are the drawn ones from the mockups, not emoji.
- The book is two paper pages, one month at a time.

**Done:** Drawn flowers, the garden and single thought (mockups 8 and 9), and the two-page book (mockup 11). Checked in the browser.

## OML0055: A suggestion can connect the two thoughts

**Type:** Feature · **Phase:** 5b · **Status:** Done · **Depends on:** OML0041

**Acceptance**
- The suggestion offers "Connect", which links the two, and "Not now".

**Done:** The suggestion has a "Connect" button that adds a link to the other thought. Checked in the browser.

## OML0011: Due dates, stored as org `DEADLINE`

**Type:** Feature · **Phase:** 6 · **Status:** Open · **Depends on:** OML0032

**Acceptance**
- A key or command sets a due date on the selected task.
- The date is written as an org `DEADLINE:` line and read back on import.
- Tasks show their due date, without red or guilt when one has passed (for example "still here when you're ready").
- The due date survives a save and reload in the browser store.
- Decide whether due dates sync. The stub already stores `due`, but the app does not send it.

**Files:** `src/Outline.elm`, `src/Org.elm`, `src/Timestamp.elm`, `src/View.elm`, `src/Store.elm`,
`glue/src/store.ts`, `glue/src/orgize.ts`; if it syncs, `src/Sync.elm`, `src/Jmap/Client.elm`

## OML0012: Decide whether `WAITING` is a real state

**Type:** Decision · **Phase:** 6 · **Status:** Open

`Outline.elm` mentions WAITING as open work that reads as TODO, but the app has no way to set it.

It could also be a relief: "not my turn right now".

**Acceptance**
- Either add WAITING to the cycle and the `#+TODO` header, or remove the mention from `Outline.elm`.
- The README matches.

**Files:** `src/Outline.elm`, `src/Org.elm`, `README.md`

## OML0018: Decide the future of the JMAP stub, and its login

**Type:** Decision · **Phase:** 6 · **Status:** Open

**Acceptance**
- Write down whether the stub stays a dev tool or becomes the real server.
- If it stays a dev tool, the README says so. If it becomes the server, list what changes (auth, storage, hosting).
- If a login is needed: the client sends a bearer token from its configuration, never in a URL, and the server rejects requests without a valid one.

**Files:** `README.md`, `jmap-stub/`, `src/Jmap/Client.elm`

## OML0014: Sync automatically after edits, with a debounce

**Type:** Feature · **Phase:** 6 · **Status:** Open · **Depends on:** OML0003, OML0024

**Acceptance**
- After a pause in edits (for example 5 seconds), the file syncs without `:jmap`.
- A setting turns automatic sync off.
- Sync does not run while a field is in edit mode.
- The status line quietly shows "Synced 14:04" after a successful sync.
- A failed sync still shows the error and keeps local changes, as it does now.

**Files:** `src/Main.elm`, `src/Sync.elm`, `src/Model.elm`, `src/View.elm`

## OML0016: Conflict view when both sides changed a task

**Type:** Feature · **Phase:** 6 · **Status:** Open · **Depends on:** OML0003

Today the newer change wins silently.

**Acceptance**
- When both sides changed a task, the app shows both versions, one task at a time, with a safe choice already selected.
- The user picks local, server, or edits the merge.
- Until a choice is made, the task is not written to either side.

**Files:** `src/Sync.elm`, `src/View.elm`, `src/Model.elm`

## OML0019: CI: run `elm-test` and an `elm-format` check on push

**Type:** Chore · **Phase:** 6 · **Status:** Open

The repository has no git remote yet, and 22 Elm files in `src` and `tests` fail
`elm-format --validate` (checked 2026-12-23).

**Acceptance**
- Choose where the repository is hosted, since CI needs a remote.
- Format the existing files first, in a change of their own.
- A push runs `devenv shell -- test` and a format check, and fails on either.
- The README says how to run the same checks locally.

**Files:** new CI config, `README.md`

## OML0022: Policy for updating the `vendor/ophelias-flowers` submodule

**Type:** Decision · **Phase:** 6 · **Status:** Open

**Acceptance**
- Write down when the submodule is updated, and who checks the change.
- The README mentions the policy.

**Files:** `.gitmodules`, `README.md`
