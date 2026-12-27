# Working on Mental log 🌱

What the app promises is in [TICKETS.md](TICKETS.md). How to run it is in the [README](README.md#running-it).

## How a message travels

```text
key, tap or port -> Main.update -> Main.step -> the room's module
                                       |
                                       v
             Aftermath: undo, tags and links, ids, the save, the caret
```

`step` in `src/Main.elm` has one branch for each message. A branch that needs more than a few
lines belongs in the module of its room.

## Where things live

All modules are in `src/`. `./check-map.sh` checks that each one is named here.

**The core**

| Module | What it holds |
| --- | --- |
| `Main` | the program, its subscriptions, and which module handles a message |
| `Model` | the model and every message |
| `MsgKind` | which messages close the menu, end the typing, change the outline or need a save |
| `Aftermath` | what follows every message |
| `View` | which room is drawn |
| `Ports` | everything that goes to `index.html` and comes back |

**Keys and commands**

| Module | What it holds |
| --- | --- |
| `Keys` | the one list of keys and commands, for `?` and the hints |
| `Keyboard` | where a key goes |
| `Vim` | what a key means in the outline |
| `Commands`, `CommandLine` | reading a `:` line, and doing what it says |
| `Editor`, `Buffer`, `FieldVim`, `FieldCursor` | the text field, its vim keys and its caret |
| `Drafts` | the thought being typed, kept through a reload |
| `Complete` | the names offered at `[[` |

**The outline**

| Module | What it holds |
| --- | --- |
| `Outline`, `Selection` | the items, and the cursor among the visible ones |
| `Actions` | state, delete, paste, indent, fold and zoom |
| `Thumb` | the same by touch |
| `Due` | a thought's day |
| `Again` | how a thought comes back after it is done |
| `History` | undo and redo |
| `Links`, `Connecting` | links and tags in the text, and making them |

**The rooms**

| Module | What it holds |
| --- | --- |
| `Rooms`, `Resting` | moving between the quiet rooms |
| `Starters`, `WhereWasI` | gentle starters, and the way back to the last thought |
| `Garden`, `Flora`, `Quiet` | the garden, its drawn flowers and soft words |
| `Trail`, `Wander` | from flower to flower, and the paths between them |
| `Earlier` | earlier pages, and turning the days |
| `Book`, `BookRoom`, `Dry` | the book drawn, what happens in it, and drying |
| `Finding`, `Thread`, `Soon` | search, and the pages of a tag and of the days |
| `FilesRoom`, `DebugView` | the side of Files, and the stored rows |

**Files and storage**

| Module | What it holds |
| --- | --- |
| `Files`, `Opening`, `Load` | naming, opening and restoring a file |
| `FileActions`, `Refile` | append, rename and delete, and moving a thought to another file |
| `Org`, `Archive` | reading and writing `.org`, and the archive of dried thoughts |
| `Store` | the JSON for the browser store |
| `Backup` | reading a backup in |
| `Timestamp` | dates and times |

**Other places**

| Module | What it holds |
| --- | --- |
| `Sync`, `Syncing`, `Jmap/` | the sync rules, running a sync, and the JMAP client |
| `ServerRoom`, `ServerScreen` | the task server's screen, and what happens on it |
| `MailRoom`, `MailScreen` | mails beside a thought, and what happens with them; `Jmap/Mail` asks for them |
| `MailboxRoom`, `MailboxScreen` | your mailbox as an outline, and what happens there |
| `Day`, `FolderRoom`, `Notes` | the org-roam folder and its notes |
| `Incoming`, `ReadBack` | reading Emacs edits back |
| `SharedGarden`, `GardenRoom` | joining the shared garden |
| `Together`, `Arrive` | staying together with other devices |

**Outside Elm**

| Place | What it holds |
| --- | --- |
| `index.html` | the page script that connects the ports to the store |
| `glue/` | the DuckDB store, in TypeScript |
| `folder.js` | the org-roam folder in the browser |
| `app.css` | the app's styles, over the theme in `vendor/ophelias-flowers` |
| `sw-template.js` | what a device keeps, to open offline |
| `jmap-stub/` | the task server for trying things, and the garden server, which can offer a Maildir (`mail.rs`) |
| `tests/`, `e2e/` | Elm tests, and whole-app tests in a browser |
| `docs/` | the handbook |

The browser tests use a throwaway garden, a stub of their own and made-up mails (`e2e/maildir`). `e2e` runs them all in three lanes
side by side (`e2e/lanes.sh`), and `e2e jmap` runs one file. Their temporary files are removed when a run ends. A test marked `test.fail` shows a bug
that has a ticket.

## Adding something

- **A message:** add it to `Msg` in `Model`, a branch to `step` in `Main`, and look through
  `MsgKind`: does it close the menu, leave the typing, or change the outline by hand?
- **Something that waits during a sync:** name its message in `Syncing.blocks`.
- **A command:** `Commands` reads it, `CommandLine` does it, and `Keys` and the README name it.
- **A port:** `Ports`, then `index.html`. An answer is also subscribed to in `Main`.
- **A module:** give it a line in the tables above.

## Before a commit

```bash
devenv shell -- check
```

It runs the format check, the Elm tests, the README and map checks, the Rust tests and the browser tests.

## A release

1. In `CHANGELOG.md`, give `## Unreleased` the version and the date, and commit the feature.
2. `./set-version.sh 0.42.15` writes the version everywhere it is kept. Run `check`.
3. Commit it as "Set the version to 0.42.15", and tag that: `git tag -a v0.42.15 -m "Mental log 0.42.15"`.
4. In the devenv shell, `glue-build && release` updates the served app, and `handbook` the PDF.
