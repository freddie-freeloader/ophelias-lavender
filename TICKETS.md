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

### Next: org-roam 🌿

One file per day (OML0037). Mockups: boards 14 to 17.

| ID | Type | Title |
| --- | --- | --- |
| OML0059 | Feature | Connect an org-roam folder |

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
| OML0014 | Feature | Sync automatically after edits, with a debounce |
| OML0016 | Feature | Conflict view when both sides changed a task |
| OML0019 | Chore | CI: run `elm-test` and an `elm-format` check on push |
| OML0085 | Chore | Try notes with a real org-roam folder |

## Not checked yet 👀

- On a real phone: checked on 2026-12-25 (opening, keeping a thought, Files, offline, one garden with
  the Mac). Moving a thought and deleting a page across two devices are tested with two browsers, not yet on two real devices (OML0072).
- The light theme: the colours exist, but the app has no way to choose it, so it is not offered.

## Done ✅

The full acceptance notes are in this file's git history, up to commit `95a4c78`.

### Touch 👆

| ID | Title |
| --- | --- |
| OML0096 | Tap a thought and edit it from a thumb bar, with the same places above the keyboard |
| OML0097 | A phone keeps files and the rest behind the file's name, in one calm menu |
| OML0088 | Tap a tag to open its thread: its thoughts from every page, dried ones too |
| OML0098 | Move a thought by touch: hold and drag, or up, down and to a file under More |

### Book 📖

| ID | Title |
| --- | --- |
| OML0048 | The pressed-flower book, with what a dried thought links to in every file |

### Days 🌙

| ID | Title |
| --- | --- |
| OML0011 | A day for a thought, stored as org `DEADLINE` |
| OML0099 | `:jmap` syncs a day with the task's `due`, both ways |
| OML0100 | **Soon**: every thought with a day, gathered from every file |
| OML0036 | Turning the days: earlier pages one day at a time, empty days skipped |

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
| OML0062 | Notice changes in the folder, and **Sync now** |
| OML0077 | Follow links to thoughts in other files |
| OML0078 | Wander the paths: a flower and its neighbours |
| OML0060 | Link thoughts and org-roam notes |
| OML0063 | Changed in the app and in Emacs: keep both |
| OML0064 | A thought deleted in Emacs is dried |
| OML0079 | Gentle starters for an empty page |
| OML0080 | Every new thought starts with no status |
| OML0081 | A cosy side that stays put and folds into a dock |
| OML0082 | Look through a folder before connecting, and read a linked note |
| OML0083 | Where was I?, a soft way back to the last thought |
| OML0084 | Follow a thought that Emacs moved to another page or file |
| OML0086 | `:append` keeps a thought's server task |
| OML0087 | Arrow keys then `Esc` leave the cursor where it was moved |
| OML0089 | `Main.elm` is split, and talking to a JMAP server has its own module |
| OML0090 | **Join your garden** on the writing page opens the garden screen |
| OML0091 | Browser tests as a safety net for sync, the outline and offline |
| OML0092 | Typing right after `Enter` arrives in the new field |
| OML0093 | The stub and the app speak JMAP Tasks the way kernoid 0.10 does |
| OML0094 | Sign in to a real kernoid server, and switch servers without losing thoughts |
| OML0095 | A change soon after a sync is sent, whatever the server's clock says |
| OML0067 | Save a backup and read it in at a new address |
| OML0069 | A device joins the garden |
| OML0070 | Devices stay together, and keep working while the Mac sleeps |
| OML0071 | Changed on two devices: keep both, or keep only one |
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

### Mail 💌

| ID | Title |
| --- | --- |
| OML0101 | Link a mail to a thought, and read it there, from a Maildir or a JMAP server |
| OML0102 | Unfold a linked mail under its thought, in the file |
| OML0103 | Your mailbox as an outline, and a mail put in a file from there |
| OML0104 | A search in your mail that lives in a file |
| OML0105 | A mail beside its file on a wide screen |
| OML0106 | A mail put in a file as something to do, with its words, or on today's page |
| OML0107 | Thoughts that come back after they are done |
| OML0108 | A second tab waits for the first, and does not fail |
| OML0109 | A tab that could not open changes to a new release by itself |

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
| OML0047 | Dry a flower: keep a thought that has had its time |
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

kernoid is to be a backend (OML0094); the stub would stay for development and tests (OML0093).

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
with a private browser folder), and try the `.zip` button in Firefox or Safari.

**Acceptance**
- Nothing is read or written until a folder is chosen.
- Notes written in Emacs are never rewritten without asking.
- A change made in Emacs since the last save is not overwritten.
- Where the browser cannot open a folder, it can be downloaded as a `.zip`.
- The folder can be disconnected, and its files stay.

**Files:** `src/View.elm`, `src/Main.elm`, `glue/src/store.ts`, `app.css`

## OML0066: Serve the app on the tailnet

**Type:** Feature · **Status:** Part done · **Depends on:** OML0065

The folder to serve is `site/`, made by `release`. `./serve-tailnet.sh on` serves it from the Mac mini.

It opens on another device.

**Left:** check it comes back after a restart; make `:jmap` reach the stub from other devices, and keep the stub running.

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

## OML0072: Dried thoughts, moves and deleted pages travel too

**Type:** Feature · **Status:** Part done · **Depends on:** OML0070 (done)

The merge in `src/Together.elm` carries removals, dried batches and deleted pages, and an emptied
device or garden removes nothing.

Moving a thought and deleting a page are covered by browser tests with two devices
(`e2e/together.spec.js`).

**Left:** try both on two real devices (drying and planting matched on a phone and the Mac).

**Acceptance**
- A thought dried or planted on one device is the same on the others.
- A thought moved to another page or file is moved everywhere, not copied.
- A page deleted on one device does not come back from another, and its thoughts are in the book.
- A device that was away for a long time cannot remove anything by being old.

**Files:** `src/Incoming.elm`, `jmap-stub/`

## OML0085: Try notes with a real org-roam folder

**Type:** Chore · **Status:** Open · **Depends on:** OML0082 (done)

Notes are tested with a pretend folder. A device without the folder does not show a linked note.

**Acceptance**
- Preview, connect, link and read are tried on a copy of a real folder.

## OML0086: `:append` and synced tasks

**Type:** Bug · **Status:** Done · **Depends on:** OML0029 (done)

A page's thoughts go to the new file as new tasks; any already synced stay behind on the server.

**Acceptance**
- A synced thought keeps its server task when appended.

## OML0087: Cursor after arrows and `Esc`

**Type:** Bug · **Status:** Done · **Depends on:** OML0031 (done)

**Acceptance**
- After moving with arrow keys, `Esc` leaves the cursor where it was moved to.

## OML0089: Split `Main.elm`

**Type:** Chore · **Status:** Done · **Depends on:** OML0091

It holds about 2,500 lines. The sync part moves out first, so that OML0093 and OML0094 have one place to change.

**Acceptance**
- No change in behaviour, and the tests pass.
- Talking to a JMAP server happens outside `src/Main.elm`.

## OML0091: Browser tests as a safety net

**Type:** Chore · **Status:** Done

No browser test runs `:jmap`. The server address is fixed in `src/Jmap/Client.elm`, so a test would need the port that `devenv up` uses.

**Acceptance**
- The server address can be set, and tests run their own stub on their own port and database.
- Browser tests cover `:jmap` (create, change, delete, changes on both sides, reopening a saved file), refiling and `:append`, drying and planting again, the Vim keys and the outline, and opening offline.
- A test that shows a bug is kept, marked as expected to fail, until its ticket is done.

**Files:** `e2e/`, `devenv.nix`, `src/Jmap/Client.elm`

## OML0092: Typing right after `Enter`

**Type:** Bug · **Status:** Done

A new field places its caret a moment after it opens. Letters typed in that moment can land in the wrong place. The browser tests wait 300 ms to avoid it.

**Acceptance**
- Text typed at once after `Enter` arrives in the new field, in order.
- `e2e/links.spec.js` no longer waits.

**Files:** `index.html`, `src/Main.elm`

## OML0093: The stub behaves like kernoid

**Type:** Chore · **Status:** Done · **Depends on:** OML0089

The app and the stub speak a simpler JMAP than kernoid 0.10 (`urn:ietf:params:jmap:tasks`, KPR 0004).

**Acceptance**
- Each file has a `TaskList`, found or made with `TaskList/get` and `TaskList/set`; the server gives its id.
- A task names its list with `taskListIds`.
- A file's tasks are found with `Task/query` (`inTaskList`), then read with `Task/get`.
- A create sent again makes no second task: it carries a `uid`, and a refused `uid` is understood
  (kernoid answers `invalidProperties` on `Task/set`; `alreadyExists` is only for copies).
- The stub does the same and refuses what kernoid would refuse.
- Links in files saved before still sync, or the README says what to do.

**Files:** `src/Jmap/`, `src/Sync.elm`, `jmap-stub/`, `README.md`

## OML0094: Sync with a real kernoid server

**Type:** Feature · **Status:** Done · **Depends on:** OML0093

**Acceptance**
- Changing the server removes no thoughts: today a linked task the server does not have reads as
  removed there.
- Lists longer than the server's limits for one request (`maxObjectsInGet`) sync whole.
- The server address, mail address and app password can be set on a device.
- The password is sent only over HTTPS or to this machine, never in a URL, and is not written to org files, backups or the shared garden.
- A wrong password or an unreachable server is said softly, and nothing changes here.
- The sync tests of OML0091 also pass against a local kernoid 0.10.
- The README says how to set it up.

The settings screen follows mockup boards 37 and 38. The sync tests pass against a local kernoid
0.10 (the three tests of the stub's made-up sign-in are skipped there), and the screen signs in to it.

**Files:** `src/Jmap/`, `index.html`, `devenv.nix`, `README.md`

## OML0095: A change soon after a sync can stay unsent

**Type:** Bug · **Status:** Done

`src/Sync.elm` decides what changed here by comparing this device's time with the server's. When the server's clock is ahead, a change or delete made within that difference is not sent, and a deleted task comes back. The app's clock also steps every 200 ms. Found by the browser tests (OML0091); more likely with a server on another machine (OML0094).

**Acceptance**
- A change made right after a sync is sent, whatever the server's clock says.
- "The newer change wins" still holds when both sides changed a task.
- The test in `e2e/jmap.spec.js` passes.

When both sides changed a task, the two clocks are still compared: a server clock that is
far off can make the wrong side win.

**Files:** `src/Sync.elm`, `src/Main.elm`

## OML0101: Link a mail to a thought

**Type:** Feature · **Status:** Done

As in org mode with mu4e, a thought can point to a mail in the local Maildir.

**Acceptance**
- An opened thought finds a mail by subject or sender, and links it with one tap.
- The link is plain org that mu4e opens: `[[mu4e:msgid:ID][Subject]]`. One made in Emacs shows in the app.
- A linked mail can be read, and a mail that is gone is said softly; the link stays.
- The app asks over JMAP (`Email/query`, `Email/get`), so a Maildir and a real server work the same way.
- Mail is never changed. A Maildir is offered only when its folder is named, and only to the app's own page.

A mail whose Message-ID holds a bracket or a space is not offered, because an org link cannot hold it.
The search looks in the subject and the sender, not in the body, when the mail comes from a Maildir.

**Files:** `jmap-stub/src/mail.rs`, `src/Jmap/Mail.elm`, `src/MailRoom.elm`, `src/MailScreen.elm`, `src/Links.elm`, `e2e/mail.spec.js`

## OML0102: Unfold a linked mail in the file

**Type:** Feature · **Status:** Done

Mockup 68: reading a mail without leaving the page it belongs to.

**Acceptance**
- In a file, each linked mail is a line under its thought that unfolds in place, by a tap or with `m`.
- The mail is asked for when it unfolds. Nothing of it is written to the file or the store.
- A long mail shows its beginning, with **Show all of it**. A mail that is gone is said softly.
- Opening another file folds the mails away.

The sender shows once the mail is unfolded: the link holds only the Message-ID and the subject.

**Files:** `src/MailRoom.elm`, `src/MailScreen.elm`, `src/View.elm`, `src/Links.elm`, `e2e/mail.spec.js`

## OML0103: Your mailbox as an outline

**Type:** Feature · **Status:** Done

Mockup 66: folders, mails and answers unfold in place, like headings in org mode.

**Acceptance**
- **Mail** in Files, in the phone's menu and `:mail` open it. The first inbox is open from the start.
- Folders stand under their account. Trash, spam and empty folders are left out. Nothing is counted or marked as unread.
- A folder shows its newest 20 mails, and older ones when asked.
- An opened mail shows its words and the mails that answer it. An answer from a folder of sent mail is "your answer".
- **Put it in a file** adds the mail's link as a thought at the end of the chosen file. **Undo** takes it out again.
- The words of a mail are kept nowhere, and are forgotten when the screen closes.
- The Maildir server answers `Mailbox/get`, `Thread/get` and `inMailbox`, so a real JMAP server works the same way.

A folder keeps its own name, so an archive is "Archive" and not "Kept" as in the mockup.
Symbolic links in a Maildir are not followed: they could offer more mail to the tailnet than the folder that was named.

**Files:** `jmap-stub/src/mail.rs`, `src/Jmap/Mail.elm`, `src/MailboxRoom.elm`, `src/MailboxScreen.elm`, `e2e/mailbox.spec.js`

## OML0104: A search that lives in a file

**Type:** Feature · **Status:** Done

Mockup 69.

**Acceptance**
- `[[mu4e:query:…][words]]` has a line of its own that unfolds to the newest three mails, and older ones when asked. It looks anew each time.
- **Link this search** makes one from what was typed under **Link a mail…**.
- Words, `from:`, `to:` and `subject:` are understood, and must all fit. Anything else is not guessed at: the app says that Emacs can run it.
- On a Maildir, a plain word is looked for in the subject and the sender. mu4e looks in the whole mail, so it can find more.

**Files:** `src/Links.elm`, `src/Jmap/Mail.elm`, `src/MailRoom.elm`, `src/MailScreen.elm`, `jmap-stub/src/mail.rs`, `e2e/mailfile.spec.js`

## OML0105: A mail beside its file

**Type:** Feature · **Status:** Done

Mockup 70.

**Acceptance**
- From 1100 pixels on, a linked mail opens beside the file, one at a time, and the side folds meanwhile. On a narrower screen it unfolds under its line.
- **Write a thought under it** and **Make it something to do** act on the thought that links to the mail. A mail found by a search does not offer them.
- **Close**, `Esc`, its line, or opening the side puts it away.

**Files:** `src/MailRoom.elm`, `src/MailScreen.elm`, `src/View.elm`, `src/Main.elm`, `app.css`

## OML0106: Something to do, and the mail's words

**Type:** Feature · **Status:** Done

The rest of mockup 67.

**Acceptance**
- **Put it in a file** offers **Make it something to do**, **Keep its words too** and **Today's page**.
- The words are kept as an org quote. Nothing in a mail can become a heading, a drawer, a date or a link in the file.
- A file shows the beginning of long words; the thought's own page shows them all.

One tap on a file puts the mail there, without the second button of the mockup, since **Undo** follows.

**Files:** `src/MailboxRoom.elm`, `src/MailboxScreen.elm`, `src/Links.elm`, `src/Garden.elm`

## OML0107: It comes back

**Type:** Feature · **Status:** Done

Mockup 62.

**Acceptance**
- **Day**, **Should it come back?** offers just this once, a week after it is done, every such weekday, and other rhythms. `:again` takes the same in words.
- Finishing the thought moves its day and leaves it and its steps to do. What comes next is said, with **Undo**.
- It is an org repeater, so Emacs and the app do the same with it. Its time and its warning days stay.
- Nothing piles up and nothing is counted: there is always one of it, and no log is written.

Not part of it: a thought finished in another app of the task server stays done, since the server is not told the rhythm.

**Files:** `src/Again.elm`, `src/Due.elm`, `src/Actions.elm`, `src/Thumb.elm`, `src/Garden.elm`, `e2e/again.spec.js`

## OML0108: A second tab waits for the first

**Type:** Bug · **Status:** Done

DuckDB keeps its files open for one tab only. A second one failed with
`createSyncAccessHandle … another open Access Handle` and had to be reloaded by hand.

**Acceptance**
- A second tab says **Open in another tab**, and opens with everything saved so far once the first is closed.
- Files still held by a page that is closing, or by an older version of the app, are waited for.
- Any other error still says that the garden did not open.

**Files:** `glue/src/store.ts`, `index.html`, `e2e/tabs.spec.js`

## OML0109: A waiting tab takes the new release

**Type:** Bug · **Status:** Done

The copy kept on the device opens once more after a release, so an error that was just
fixed (OML0108) still showed up once.

**Acceptance**
- A page that is still opening, waiting or failed reloads as soon as the new release is on the device.
- A page that is open is never reloaded.

**Files:** `index.html`, `e2e/offline.spec.js`
