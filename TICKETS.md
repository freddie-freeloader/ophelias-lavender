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

The quiet garden is the front door. The outliner is a room of its own, entered when you
want to tend. Every door is a button; keys are shortcuts.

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
| Rest | See it land | The page's flowers | Keep writing, Put it somewhere, Earlier pages, Book, Files |
| Thought | Wander | One thought and its links | Back, Edit, Put it somewhere, Dry |
| Earlier pages | Come back | Pages by day, then your files | Back, Book, Files |
| Book | Remember | Dried flowers by month, from every file | Back, Plant it again |
| Files | Tend | The outliner | Back to writing |

The quiet rooms show no mode, file commands or TODO words.

## Still open 🗺️

IDs are never reused. Details are [below](#tickets).

### Nearly done 🌷

| ID | Type | Title |
| --- | --- | --- |
| OML0047 | Feature | Dry a flower: keep a thought that has had its time |
| OML0048 | Feature | The pressed-flower book |
| OML0036 | Feature | Dailies: look back by day |

### Next: org-roam 🌿

One file per day (OML0037). Mockups: boards 14 to 17.

| ID | Type | Title |
| --- | --- | --- |
| OML0059 | Feature | Connect an org-roam folder |
| OML0060 | Feature | Link thoughts and org-roam notes |
| OML0062 | Feature | Notice changes in the folder, and **Sync now** |
| OML0063 | Feature | Changed in both places: keep both |
| OML0064 | Feature | A thought deleted in Emacs is dried |

### Next: hosting 🏡

On the tailnet (OML0066).

| ID | Type | Title |
| --- | --- | --- |
| OML0066 | Feature | Serve the app on the tailnet |

### Next: one shared garden 🌍

Every device keeps a full copy; the Mac is where they meet. Mockups: boards 18 to 21.

| ID | Type | Title |
| --- | --- | --- |
| OML0068 | Feature | The Mac holds the shared garden |
| OML0071 | Feature | Changed on two devices: keep both |
| OML0072 | Feature | Dried thoughts, moves and deleted pages travel too |

### To decide 🤔

| ID | Type | Title |
| --- | --- | --- |
| OML0012 | Decision | Decide whether `WAITING` is a real state |
| OML0018 | Decision | Decide the future of the JMAP stub, and its login |
| OML0022 | Decision | Policy for updating the `vendor/ophelias-flowers` submodule |

### Later 🌙

| ID | Type | Title |
| --- | --- | --- |
| OML0011 | Feature | Due dates, stored as org `DEADLINE` |
| OML0014 | Feature | Sync automatically after edits, with a debounce |
| OML0016 | Feature | Conflict view when both sides changed a task |
| OML0019 | Chore | CI: run `elm-test` and an `elm-format` check on push |

## Not checked yet 👀

- On a real phone, including whether the keyboard opens without a tap (OML0051).
- In the light theme: the Book, an opened thought and earlier pages (the garden, Files and the folder
  screen look right).
- A move between files followed by a real `:jmap` against the stub (OML0057); covered by tests only.

## Small gaps 🤏

Not tickets yet.

- `:append` sends a page's thoughts to the new file as new tasks; any already synced stay behind on the server (OML0029).
- Arrow keys then `Esc` while typing can leave the cursor a little off (OML0031).
- Tags are gathered with `:tag name` in Files only. They cannot be tapped, and dried thoughts are not included (OML0044).

## Done ✅

The full acceptance notes are in this file's git history, up to commit `b66c969`.

### Safe ground 🛟

| ID | Title |
| --- | --- |
| OML0001 | Opening an `.org` file can delete server tasks |
| OML0024 | A sync must not overwrite a file switch or edits made while it runs |
| OML0008 | Undo after `:new` brings back the previous file's tasks |
| OML0023 | Keep each file's tasks separate in sync |
| OML0032 | Keep everything in an `.org` file, even what the app does not know |
| OML0037 | Decided: an org-roam day is one file, with each page under its own headline |
| OML0058 | Save a day as one org-roam daily file |
| OML0065 | `release` builds a folder that holds only the app |
| OML0061 | Read Emacs edits back into the app |
| OML0067 | Save a backup and read it in at a new address |
| OML0069 | A device joins the garden |
| OML0070 | Devices stay together, and keep working while the Mac sleeps |
| OML0073 | A new phone is offered the garden, and Files fits its screen |
| OML0074 | Opening is lighter, and shows a tulip while you wait |
| OML0075 | A chip says Together, Sending or On this device |
| OML0076 | The app opens while the Mac sleeps |
| OML0013 | One list of keys for `?`, `:help` and the hints, checked against the README |
| OML0033 | Give every thought a lasting org id |
| OML0034 | Recognise synced tasks when a file is reopened |
| OML0002 | Make task creates safe to retry |
| OML0003 | Cover link and retry behaviour in sync |
| OML0056 | Rename, keep and delete leave dried thoughts behind |
| OML0057 | A refiled task can come back to the old file at the next sync |

### Capture 🫧

| ID | Title |
| --- | --- |
| OML0025 | Capture: start on a new, empty page |
| OML0026 | Keep typing after `Enter` on a page |
| OML0027 | Save a thought while it is being typed |
| OML0028 | Plain notes: a thought without a state |
| OML0031 | Use a real text field for typing |
| OML0035 | A calm place to stop |
| OML0020 | Narrow-screen layout pass |
| OML0021 | Accessibility: labels and focus order for toolbar buttons |

### Refile 🧺

| ID | Title |
| --- | --- |
| OML0029 | Refile: add a page to an existing file |
| OML0030 | Refile: keep a page as a new file |
| OML0005 | Rename a file |
| OML0006 | Delete a file, with confirmation |
| OML0009 | Search tasks in the current file |
| OML0010 | Search tasks across all files |
| OML0045 | Fold a branch |
| OML0046 | Zoom into a branch |
| OML0038 | Refile: move one thought or branch to another file |

### Garden 🌷

| ID | Title |
| --- | --- |
| OML0039 | Links between thoughts |
| OML0042 | Backlinks: where a thought is mentioned |
| OML0040 | Garden: thoughts as flowers after `Esc` |
| OML0041 | Garden: open a flower |
| OML0049 | Fold a dried thought shut |
| OML0043 | Suggest one connection, gently |
| OML0044 | Tags |

### Garden first 🚪

| ID | Title |
| --- | --- |
| OML0050 | A phone can stop typing, and a dry can be undone where it happens |
| OML0051 | Catch: open ready to type |
| OML0052 | Doors: earlier pages, one book, files |
| OML0053 | One "Put it somewhere" action |
| OML0054 | Drawn flowers and the two-page book |
| OML0055 | A suggestion can connect the two thoughts |

### Closed without building

| ID | Why |
| --- | --- |
| OML0004 | `:q` stays as it is. The README and the message already agree. |
| OML0007 | Now part of OML0032. |
| OML0015 | Now part of OML0014. |
| OML0017 | Now part of OML0018. |

---

## Tickets

## OML0047: Dry a flower: keep a thought that has had its time

**Type:** Feature · **Status:** Part done · **Depends on:** OML0032, OML0033, OML0041

Mockup: screen 5, "Dry this flower". Drying is for any thought: finished, outgrown or too heavy.

**Left:** Drying, planting again and the archive work. A link to a dried thought shows its words but is not listed under "Connected to", and opening it from "Also mentioned in" likely does nothing (read from the code, not tried).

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

**Type:** Feature · **Status:** Part done · **Depends on:** OML0047

Mockup: screen 7, "The pressed-flower book".

**Left:** The book works. An opened dried thought shows its title and the titles under it, not its description, and lists connections only within the open file.

**Acceptance**
- Dried thoughts are kept by the month they were dried, on paper pages, as the same flower in softer colours.
- Months without flowers are skipped.
- The book opens only when you open it. No memories, reminders or counts.
- Choosing a flower shows its thought and connections, and lets you plant it again.
- Screen readers get each month as a list.

**Files:** new `src/Book.elm`, `src/View.elm`, `src/Main.elm`, `src/Store.elm`, `glue/src/store.ts`, `app.css`

## OML0036: Dailies: look back by day

**Type:** Feature · **Status:** Part done · **Depends on:** OML0025

**Left:** Earlier pages lists pages by day, newest first, and you can keep writing on one. There are no previous and next day buttons: decide whether the list is enough.

**Acceptance**
- Pages can be browsed by day, with all pages of one day together.
- There is a way to the previous and next day that has pages. Empty days are skipped, not shown as gaps.
- Opening an earlier page lets you keep writing on it.
- No counts, streaks or "unsorted" reminders.

**Files:** `src/View.elm`, `src/Files.elm`, `src/Main.elm`, `src/Vim.elm`, `README.md`

## OML0011: Due dates, stored as org `DEADLINE`

**Type:** Feature · **Status:** Open · **Depends on:** OML0032

**Acceptance**
- A key or command sets a due date on the selected task.
- The date is written as an org `DEADLINE:` line and read back on import.
- Tasks show their due date, without red or guilt when one has passed (for example "still here when you're ready").
- The due date survives a save and reload in the browser store.
- Decide whether due dates sync. The stub already stores `due`, but the app does not send it.

**Files:** `src/Outline.elm`, `src/Org.elm`, `src/Timestamp.elm`, `src/View.elm`, `src/Store.elm`,
`glue/src/store.ts`, `glue/src/orgize.ts`; if it syncs, `src/Sync.elm`, `src/Jmap/Client.elm`

## OML0012: Decide whether `WAITING` is a real state

**Type:** Decision · **Status:** Open

`Outline.elm` mentions WAITING as open work that reads as TODO, but the app has no way to set it.

It could also be a relief: "not my turn right now".

**Acceptance**
- Either add WAITING to the cycle and the `#+TODO` header, or remove the mention from `Outline.elm`.
- The README matches.

**Files:** `src/Outline.elm`, `src/Org.elm`, `README.md`

## OML0018: Decide the future of the JMAP stub, and its login

**Type:** Decision · **Status:** Open

**Acceptance**
- Write down whether the stub stays a dev tool or becomes the real server.
- If it stays a dev tool, the README says so. If it becomes the server, list what changes (auth, storage, hosting).
- If a login is needed: the client sends a bearer token from its configuration, never in a URL, and the server rejects requests without a valid one.

**Files:** `README.md`, `jmap-stub/`, `src/Jmap/Client.elm`

## OML0014: Sync automatically after edits, with a debounce

**Type:** Feature · **Status:** Open · **Depends on:** OML0003, OML0024

**Acceptance**
- After a pause in edits (for example 5 seconds), the file syncs without `:jmap`.
- A setting turns automatic sync off.
- Sync does not run while a field is in edit mode.
- The status line quietly shows "Synced 14:04" after a successful sync.
- A failed sync still shows the error and keeps local changes, as it does now.

**Files:** `src/Main.elm`, `src/Sync.elm`, `src/Model.elm`, `src/View.elm`

## OML0016: Conflict view when both sides changed a task

**Type:** Feature · **Status:** Open · **Depends on:** OML0003

Today the newer change wins silently.

**Acceptance**
- When both sides changed a task, the app shows both versions, one task at a time, with a safe choice already selected.
- The user picks local, server, or edits the merge.
- Until a choice is made, the task is not written to either side.

**Files:** `src/Sync.elm`, `src/View.elm`, `src/Model.elm`

## OML0019: CI: run `elm-test` and an `elm-format` check on push

**Type:** Chore · **Status:** Open · **Depends on:** OML0066

The code is to stay on the tailnet (OML0066), so a git remote there needs its own runner or hook
for the checks.

The repository has no git remote yet, and 22 Elm files in `src` and `tests` fail
`elm-format --validate` (checked 2026-12-23).

**Acceptance**
- Choose where the repository is hosted, since CI needs a remote.
- Format the existing files first, in a change of their own.
- A push runs `devenv shell -- test` and a format check, and fails on either.
- The README says how to run the same checks locally.

**Files:** new CI config, `README.md`

## OML0022: Policy for updating the `vendor/ophelias-flowers` submodule

**Type:** Decision · **Status:** Open

**Acceptance**
- Write down when the submodule is updated, and who checks the change.
- The README mentions the policy.

**Files:** `.gitmodules`, `README.md`

## OML0058: Save a day as one org-roam daily file

**Type:** Feature · **Status:** Done · **Depends on:** OML0037

**Acceptance**
- A day is saved as `daily/YYYY-MM-DD.org`, with a file `:ID:` and `#+title: YYYY-MM-DD`.
- Each page is a headline, with its thoughts one level below. Nothing in a page is lost.
- Reading the file back gives the same pages. Text added in Emacs is kept.
- org-roam in Emacs accepts the file and its `ml-` ids. Check this first.
- The README describes the choice.

**Files:** `src/Org.elm`, `src/Files.elm`, `README.md`

## OML0059: Connect an org-roam folder

**Type:** Feature · **Status:** Part done · **Depends on:** OML0058

Mockup: board 14. Board 15 showed the choice that is now made.

**Left:** saving works with a real folder. Check there that a file edited in Emacs is held back (tested
with a private browser folder), and try the `.zip` button in Firefox or Safari. The preview of notes
(board 16) moves to OML0060.

**Acceptance**
- Nothing is read or written until a folder is chosen.
- Notes written in Emacs are never rewritten without asking.
- A change made in Emacs since the last save is not overwritten.
- Where the browser cannot open a folder, it can be downloaded as a `.zip`.
- The folder can be disconnected, and its files stay.

**Files:** `src/View.elm`, `src/Main.elm`, `glue/src/store.ts`, `app.css`

## OML0060: Link thoughts and org-roam notes

**Type:** Feature · **Status:** Open · **Depends on:** OML0059

Mockups: boards 16 and 17.

**Acceptance**
- An opened thought lists the notes that link to it.
- **Connect to a note** writes an org `id:` link.
- A file without an `:ID:` is left alone.
- Nothing pops up while writing.

**Files:** `src/Garden.elm`, `src/Main.elm`, `src/Org.elm`

## OML0062: Notice changes in the folder, and Sync now

**Type:** Feature · **Status:** Open · **Depends on:** OML0061 (done)

The folder is already read whenever the app saves to it. What is left is reading it when nothing
has changed here.

**Acceptance**
- The folder is read when you come back to the tab, and on **Sync now** (today's **Save now**).
- Nothing changes under your hands while you are writing, and nothing pops up.
- The folder screen says quietly what came in.
- A day that was held back because it changed is synced again, not held.

**Files:** `folder.js`, `src/FolderRoom.elm`, `src/Main.elm`

## OML0063: Changed in both places: keep both

**Type:** Feature · **Status:** Open · **Depends on:** OML0061 (done)

**Acceptance**
- A thought changed in the app and in Emacs since the last sync is kept in both versions, side by side.
- The app knows which side changed by comparing with what it last wrote.
- No version is ever thrown away, and there is no question to answer in the middle of writing.

**Files:** `src/Day.elm`, `src/Sync.elm`, `folder.js`

## OML0064: A thought deleted in Emacs is dried

**Type:** Feature · **Status:** Open · **Depends on:** OML0061 (done)

**Acceptance**
- A thought removed from a daily file goes to the pressed-flower book, and can be planted again.
- A missing or unreadable file, or a removed page, dries nothing.
- A thought moved to another file in the folder is not treated as deleted.

**Files:** `src/Dry.elm`, `src/Day.elm`, `folder.js`

## OML0066: Serve the app on the tailnet

**Type:** Feature · **Status:** Part done · **Depends on:** OML0065

The folder to serve is `site/`, made by `release`. `./serve-tailnet.sh on` serves it from the Mac mini.

It opens on another device.

**Left:** write a thought there and reload; check it comes back after a restart;
make `:jmap` reach the stub from other devices, and keep the stub running.

**Decided:** the tailnet, not Cloudflare. Only your own devices can open it, the sync stub can run
beside it, and the DuckDB files (34 to 39 MB) need no special handling.

**Acceptance**
- `tailscale serve` offers the built folder over HTTPS, which the browser store and the folder
  picker need.
- It is not offered to the internet (no `tailscale funnel`), since the sync stub has no login (OML0018).
- It comes back after the machine restarts.
- `:jmap` reaches the stub from another device, not only from `127.0.0.1`.
- The README says how to deploy and update.

**Files:** `README.md`, deploy script, `src/Jmap/Client.elm`, `jmap-stub/`

## OML0068: The Mac holds the shared garden

**Type:** Feature · **Status:** Part done · **Depends on:** OML0066

A small server serves `site/` and keeps the garden, growing out of `jmap-stub` (decides part of OML0018).

The server is `jmap-stub/src/bin/garden.rs`: `GET` and `PUT /garden`, where a `PUT` made from an old
version is refused (409).

It runs on the Mac mini, and its address check holds through `tailscale serve`.

**Left:** check that it comes back after a restart.

**Acceptance**
- The app and the garden are at one address. It listens on the Mac only, behind `tailscale serve`.
- A request from another website's page is refused (`Origin` checked, no CORS), since there is no login.
- The garden is kept outside `site/`, so `release` never touches it, and dated copies are kept.
- It starts again after a restart.

**Files:** `jmap-stub/`, `serve-tailnet.sh`

## OML0071: Changed on two devices: keep both

**Type:** Feature · **Status:** Part done · **Depends on:** OML0070 (done)

Both versions are kept (`src/Together.elm`).

**Left:** choosing to keep only one, as on board 20, which presses the other into the book.

**Acceptance**
- Each device remembers what it last agreed with the Mac, and compares thought by thought, as in OML0061.
- A thought changed in two places is kept in both versions, side by side, with no question while writing.
- Keeping only one presses the other into the book.

**Files:** `src/Incoming.elm`, `src/Dry.elm`

## OML0072: Dried thoughts, moves and deleted pages travel too

**Type:** Feature · **Status:** Part done · **Depends on:** OML0070 (done)

The merge in `src/Together.elm` carries removals, dried batches and deleted pages, and an emptied
device or garden removes nothing.

**Left:** try drying, planting, moving and deleting pages on two real devices.

**Acceptance**
- A thought dried or planted on one device is the same on the others.
- A thought moved to another page or file is moved everywhere, not copied.
- A page deleted on one device does not come back from another, and its thoughts are in the book.
- A device that was away for a long time cannot remove anything by being old.

**Files:** `src/Incoming.elm`, `jmap-stub/`
