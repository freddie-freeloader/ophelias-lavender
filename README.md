# Mental log 🌷

*Version 0.42.19 · [what's new](CHANGELOG.md)*

A quiet page for whatever is on your mind. Write it down, let it go, and find it
growing as a little garden when you come back. It is made for sensitive minds:
nothing pops up while you write, and there are no streaks, reminders or red dates.

- **Catch:** the app opens on an empty page.
- **Garden:** your thoughts become flowers you can link, wander and dry.
- **Files:** an org-mode style outliner with vim keys, for when you want to tend.
- **Yours:** plain `.org` files that Emacs and org-roam can read.

It runs in the browser: written in Elm, saved in DuckDB-WASM (in the browser's
OPFS), with an optional shared garden on your own Mac and task sync with a JMAP
Task server.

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
devenv shell -- check       # every check there is, before a commit
devenv shell -- test        # run the Elm tests (elm-test)
devenv shell -- e2e         # whole-app tests in a browser (Playwright, e2e/)
devenv shell -- format      # elm-format the sources
devenv shell -- glue-build  # rebuild the store's TypeScript
devenv shell -- handbook    # docs/handbook.typ -> docs/handbook.pdf
```

## A copy to serve

In the devenv shell, `release` puts only what the app needs into `site/` (about
73 MB, nearly all DuckDB). Run `glue-build` first if the store script is missing
or old. The folder is what a host serves, not the repository.

### On your tailnet

`./serve-tailnet.sh on` serves `site/` from this Mac to your own devices over
HTTPS, and again after each login. Run `garden-build` in the devenv shell first:
the server (`jmap-stub/src/bin/garden.rs`) also keeps the shared garden, in
`~/Library/Application Support/mental-log/garden/`, with a copy from the start of
each day in `copies/`.

In Files, **Shared garden** → **Join the garden** adds this device's pages beside
the garden's and saves the whole garden here. Join on the Mac first, so its pages
keep their names. A device that has not joined finds **Join your garden** on the
writing page, once the garden holds pages.

A small chip says where this device stands: **Together**, **Sending**, or **On
this device** while the Mac cannot be reached. `release` packs the large files and
the garden server sends the packed copies, so a device downloads much less and
asks only whether its own copy is still current.

From then on changes travel by themselves: a few seconds after you write, when
you come back to the app, and every half minute. While the Mac sleeps you write
as usual and it catches up later. A page you are writing on is not changed under
you. A thought changed on two devices is kept in both versions; open either one to
keep only that or the other, and the one let go is pressed into the book. A removal
travels only if the other side left that thought alone. The address is shown when it starts, and by
`tailscale serve status`. `./serve-tailnet.sh off` stops it. Nothing is offered
to the internet.

A device keeps its own copy of the app (`sw-template.js`, which `release` turns
into `site/sw.js`), so after one visit it opens while the Mac sleeps.

To update, run `release` again. A device fetches the new release while showing
the old one, and shows the new one the next time it opens. The Mac has to be
awake and logged in to share the garden.
`:jmap` only works on a device that runs the stub itself (OML0066).

## Moving to another address

The browser keeps pages for each address. In Files, **Save a backup** at the old
one downloads everything, and **Read a backup** at the new one reads it in.
Nothing there is written over, and reading it twice adds nothing. A half-typed
thought and the folder connection are not in it.

## The rooms

The quiet garden is the front door. The outliner is a room of its own. Every door
is a button; keys are shortcuts.

### Catch

The app opens on an empty page with its field ready: "What is on your mind?".
`Enter` keeps a thought and opens a fresh line. **Done for now**, or `Esc`, keeps
what is typed and shows the garden. There is no toolbar, mode or key list here.

Your first thought names the page with today's local date, for example
`2026-12-23 thoughts.org`; a second page that day gets ` 2`. An empty page is
never saved. A thought you are still typing is kept: reloading brings it back.
An empty page has three doors. **Look back** goes to your earlier pages. **Not sure
where to start?** offers a few gentle starters; one only changes what the empty
field asks, and nothing is written for you. **Where was I?** shows the last
thought of your newest day page, with **Pick it up** to open it, up to three of
your latest tags, and **Start fresh**. It appears only when you ask.

### The garden

The page's thoughts as flowers, linked ones side by side. Choose a flower to open
it. Below the garden:

- **Keep writing** goes back to the page.
- **Put it somewhere** appends the thoughts to a saved file (see `:append`), or
  keeps the page as a new file of its own (see `:keep`).
- **Earlier pages**, **Book** and **Files** lead to the other rooms.

Nothing pops up, and closing the tab is always fine: every change is saved.

### One thought

Its words in large letters, what it is **connected to**, what **mentions** it in any
file, and at most one similar thought (**Connect** links the two; "Not now" leaves
that pair alone). **What grows nearby** puts the thought in the middle with only its direct
neighbours around it: tap one to walk there, **Walk back** to return, or see them as a list.
From here you can edit it, **put it somewhere** (tap a file, or name a new one; **Bring it
back** or `u` returns it), or **dry** it. **Bring it back**, or `u`, undoes a dry
straight away.

Write `[[tea shelf]]` to link to a thought of that name, and `#home` to tag one.
Tap a tag to open its thread: every thought that carries it, from every page,
with the dried ones at the end. From there, go to a thought or bring it here.
Both settle when you stop typing. Typing `[[` offers the names of the page's thoughts:
tap one, or choose with the arrows and `Enter`. `Esc` closes the list.

### Earlier pages

Pages by day, newest first, each a small garden bed with its flowers and first
thought, then your named files. Opening one shows its garden,
and **Keep writing** carries on with a dated page.

A day's name opens that day, with all its thoughts. The arrows turn to the day before
or after, skipping days without a page. **Keep writing here** carries on with the day's
newest page, and `Esc` goes back to the list.

### The pressed-flower book

The dried thoughts of every file, a month to a pair of paper pages; the buttons
below turn to the months before and after. Open one to plant it again (in the
file it came from), fold it shut, or delete it for good, which asks first. A folded thought's
words are hidden, not encrypted: they are still in the file's archive.
An opened thought shows what it is **connected to**, in every file; tap a card to go there.

### One tab at a time

The store can be open in one tab of a browser. A second tab waits, says so, and opens by
itself once the first is closed. In Chrome, the installed app counts as one of its tabs.

### A day for a thought

Tap a thought, then **Day** (or type `:due friday`). The day sits under its words, saved as an
org `DEADLINE:` line. One that has gone by is never red: it is *still here when you're ready*.
`:jmap` sends it as the task's `due` (a thought needs a state to be a task).
**Soon** (or `:soon`) gathers the thoughts with a day from every file; done ones are left out.

#### One that comes back

Under **Day**, choose **Should it come back?** (or type `:again week`; an opened thought
with a day has it too). Finishing the thought then moves its day, and it is to do again,
with the steps under it. There is always one of it, however many days went by. A thought
without a day begins today, and one without a state becomes something to do.

| In org | What it does |
| --- | --- |
| `.+1w` | comes back a week after you do it, early or late |
| `++1w` | the next one still to come, never the missed ones |
| `+1w` | exactly one week on, even if that day has gone by too |

Days, weeks, months and years (`d`, `w`, `m`, `y`) work; an hourly repeater is left to
Emacs. In a month too short for the day, the app takes its last day, where Emacs runs
over into the next month. A repeating `SCHEDULED:` day moves as well. The app writes no
log of when you did it.

The task server only knows the day, not the rhythm. Finish such a thought here or in
Emacs: one finished in another app of the server arrives as done, and stays done.

### Files

The vim-key outliner described under Keys and Commands. Beside it are your files
and your pages (a menu on a narrow screen), with **New file**, **Open .org** and
**Done for now** at the foot. A thought's state is a drawn ring: open (to do),
half full (doing), ticked (done), or a dot (note). **+ Add a thought** adds one,
and `?` lists the keys. **Back to writing** starts
a new page. **Stop typing** saves the field where there is no `Esc` key.
The side list stays put while you write. Its arrow button folds it away on a wide
screen, and it stays as you left it.

A **note** is a thought, not a task: it has no TODO state. Every new thought
starts as a note; `Enter` or `n` makes it a TODO. Notes show under All only, do not count in
"done of total", are never synced to the JMAP server, and are written to the
`.org` file without a keyword (and read back as notes). A task turned into a
note stays on the server as it was, and comes back to sync if it becomes a TODO
again. `:clear` keeps notes.

## Keys

These are the keys of the Files room, in normal mode:

| Key | Action |
| --- | --- |
| `j` / `k`, arrows | move down / up |
| `G` / `g` | last / first task |
| `o` / `O` | new task below / above, at the same level |
| `s` | new subtask under the selected task |
| `>` / `<` | indent / outdent the task and its subtree |
| `Tab` | cycles indent levels (1 to 5, then back) while the outline has focus (or nothing does). Elsewhere, and for Shift-Tab, it moves keyboard focus: the side list and filters, then the outline. |
| `e` / `E` | edit the title / the description |
| `Enter` | cycle the state: TODO → DOING → DONE → TODO. A parent sets its whole subtree (notes under it keep theirs). |
| `n` | turn a task into a note, or a note into a TODO. Only that item changes. |
| `u` | undo the last change; after an append, takes the thoughts back out and brings the page back |
| `Ctrl-r` | redo |
| `x` or `dd` | delete the task and its subtree (it goes on a paste stack) |
| `p` / `P` | paste the most recently deleted subtree below / above the selected task |
| `f` | cycle the filter: all, open, done |
| `/` | search this file: type text and Enter. Matching tasks are highlighted and the cursor goes to the first. `n` / `N` move to the next / previous match; Esc clears the search. |
| `z` | fold or open the selected branch. A folded branch shows only its title; what is folded is remembered for each file. |
| `Z` | zoom into the selected branch, which fills the page. Esc, or the "Whole file" button, goes back. Saving still saves the whole file. |
| `m` | unfold the mails linked to the selected thought, or fold them away |
| `:` | command line (Esc cancels) |
| `?` | key help |

**By touch** (a touch screen, or a narrow window): tap a thought for a bar under
your thumb with **Out**, **In**, **State**, **Write** and **More** (move up or
down, add a step, write more about it, move to a file, delete). You can also hold
a thought until it lifts, then drag it: up and down moves it, right tucks it in,
left brings it out. A swipe without holding only scrolls. While writing, the bar sits above the keyboard with
**Out**, **In**, **State**, **Next** and **Done**. A change offers **Undo**.

On a narrow screen, tap the file's name for your files, your mail, the shared garden, the
task server, the Emacs folder and backups. The pencil goes back to writing.

Editing a title or description uses its own vim modes: `h`/`l` move,
`i`/`a` insert, `I`/`A` insert at the line's start or end, `o`/`O` open a line
(in descriptions, which are multi-line), `dd` cuts, `diw`/`daw`/`ciw` act on a
word. `Enter` adds or saves, `Esc` cancels (or leaves insert mode first).
In insert mode the browser types into the field itself, so a phone keyboard,
paste, dictation and accented characters all work; outside insert mode the field
is read-only and the vim keys above act on it. The field is labelled for screen
 readers.

The command line (`:`) is a real field too, so a phone keyboard can type a command. Esc cancels it, Enter runs it.

## Commands

Type `:` then one of:

| Command | Action |
| --- | --- |
| `:w` | save the current file as a download (named after the current file) |
| `:new name` | start a new, empty file. `.org` is added when missing; an existing name is refused. |
| `:server` | the Task server screen: address, mail address and app password |
| `:delete` | delete the open file from this browser, after asking. `y` deletes; any other key keeps it. Its tasks on the server are kept, not deleted. Its dried thoughts stay in the book, under `name (deleted)`. The next file in the list opens, or the page is empty when none is left. |
| `:rename name` | give the saved file a new name, keeping its thoughts, links and order. A name that already exists is refused. |
| `:keep name` | keep this page as `name.org`, with all its thoughts. The dated page leaves the file list. A name that already exists is refused, and `:append` is suggested. |
| `:append name` | add this page's thoughts to the end of a saved file, in order, and open that file. The thoughts get new ids and keep their server tasks, which move to that file's list at its next `:jmap`. The page leaves the file list. `u` takes them back out and brings the page back, as long as nothing else has changed the file. An unknown name changes nothing. |
| `:find text` | search every saved file, and list each match with its file name. Choosing one opens its file with that task selected. |
| `:jmap` | sync tasks with the JMAP stub (see below) |
| `:clear` | dry finished branches into the book |
| `:refile name` | move the selected thought, with everything under it, to another file; `u` takes it back |
| `:again week` | let the chosen thought come back: `week`, `2 weeks`, `every month`, `sunday`, `.+3d`, or `none` |
| `:due friday` | give the chosen thought a day: `today`, `tomorrow`, a weekday, `next week`, `2027-01-05`, or `none` |
| `:book` | open the pressed-flower book |
| `:archive` | download this file's dried thoughts as an org archive |
| `:tag name` | list the thoughts with that tag, from every file |
| `:soon` | the thoughts with a day, from every file |
| `:mail` | your mailbox, as an outline |
| `:garden flowers` / `:garden list` | show the garden as flowers or as a plain list |
| `:suggest on` / `:suggest off` | turn the "This sounds like" suggestion on or off |
| `:debug` | show the state of the DuckDB store |
| `:help` | show the key list under the outline |
| `:q` | does nothing here; close the tab |

**+ Add a thought** adds a task at the end. **New file** opens the command line
with `:new ` ready for a name, and **Open .org** opens an `.org` file from disk.
The side list, or the menu on a narrow screen, switches between the saved files.

## Files and saving

- Each file has its own saved outline, keyed by its file name. The page
  saves after every change to the outline.
- Choosing a file in the dropdown loads that file's saved tasks.
- The app starts on an empty page, shown as "new page". Its first thought
  names it with today's local date, for example `2026-12-23 thoughts.org`; a
  second page that day is `2026-12-23 thoughts 2.org`. Until then nothing is
  saved, and `:jmap` and `:w` say so.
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
- Dried thoughts are kept beside the file in the browser store. A saved `.org`
  download does not include them; `:archive` does.

## A day in org-roam

One day is one org-roam daily file, `daily/YYYY-MM-DD.org`. The file has its own
`:ID:` and `#+title:`, and each page is a headline with its thoughts below it:

```org
:PROPERTIES:
:ID: ml-day-2026-12-24
:END:
#+title: 2026-12-24
#+TODO: TODO DOING | DONE

* Page 1
:PROPERTIES:
:ML_PAGE: 2026-12-24 thoughts.org
:END:
** TODO The kitchen light is too bright
```

`:ML_PAGE:` names the page, so you can rename its headline in Emacs. Headlines
you add yourself, and an id org-roam gave the file, are kept.

### The folder

In Files, **Emacs folder** connects your org-roam folder. From then on each day is
saved to `daily/`, and each named file under its own name, shortly after it changes.
The first time you choose a folder that has `.org` files in it, the app shows its
notes and earlier days first. Nothing is written until **Connect the folder**;
**Not now** leaves it as it was.

- A file that was already there, or was removed outside the app, is left as it
  is, and the screen says which. You can then add your new pages to a day (one
  org-roam made first, say). The pages added that way are saved and read back like
  any other; pages that were already there and differ are not touched.
- Edits made in Emacs to the app's pages are read back the next time it saves
  (when you come back to the app, after you change something, or when you press
  **Sync now**), matched by `:ID:`. A copy of what Emacs had is kept
  beside the file as `.org.bak`, and
  **Take back what was read in** (or `u` on the open page) undoes it.
- A thought changed in both places is kept in both versions, side by side. You
  can keep one later, or leave both.
- A thought removed in Emacs is dried into the book. One that moved to another
  file in the folder, or that you changed in the app meanwhile, is not.
- A thought moved in Emacs to another of the app's pages or files is followed,
  and keeps its server task. Moved anywhere else, such as under your own headline,
  it is not: the file is left as it is.
- Dried thoughts are not in these files. Deleting or renaming a page in the app
  leaves the folder's copy.
- **Disconnect** stops saving and leaves the files.
- Choosing a folder needs a Chromium-based browser. Others offer **Download a
  folder**, a `.zip`.

### Your notes

Any other `.org` file in the folder, in any subfolder, with an `:ID:` above its
first headline is a note. An opened thought lists the notes it links to and the
notes that link to it. **Connect to a note…** adds an `[[id:…][title]]` link to
the thought, or to another thought on the page. Choose a linked note to read it.
Notes are only read, never written, and a file without an `:ID:` is left alone.
Notes show only on a device with the folder connected.

## Mails beside a thought

An opened thought has **Link a mail…**. It shows your newest mails and finds others by
subject or sender. The link goes into the thought the way mu4e writes it, so Emacs opens
it too:

```org
[[mu4e:msgid:tea-1@shop.example][Your tea is on its way]]
```

It names the mail by its Message-ID, so it still works after the mail moves to another
folder. Under **Mails**, choose one to read its words. Links you made in mu4e show there
as well. The app never changes, sends or deletes mail.

In a file, each linked mail has its own line under the thought. Tap it, or press `m`, to
unfold the mail right there. The words are asked for each time and are not saved: the
file holds only the link. A long mail shows its beginning, with **Show all of it**.

On a wide window (1100 pixels or more) the mail opens beside the file instead, one at a
time. **Write a thought under it** and **Make it something to do** are for the thought
that links to it. `Esc` or **Close** puts it away.

A search can live in a file as well. Under **Link a mail…**, type what to look for and
choose **Link this search**, or write it as mu4e does:

```org
* [[mu4e:query:from:clinic.example subject:form][Mails from the clinic]]
```

Open its line for the newest three mails, and **Show older ones** for more. The app
understands words, `from:`, `to:`, `subject:`, `"quotes"` and a `*` at the end of a word,
which must all fit. For any other search it says that only Emacs can run it.

**Mail** in Files (or `:mail`) shows your whole mailbox as an outline. Folders, mails and
the answers to a mail unfold where they are. With several accounts, the folders stand
under their account. Trash, spam and empty folders are left out, and nothing is counted
or marked as unread. **Put it in a file** adds a thought with the mail's link to the end
of a file, of today's page, or of a new file. It can also be something to do, and keep a
copy of the mail's words as a quote. Those words then belong to the thought, and travel
with it like the subject.

The mail comes over JMAP from the first of these that offers it:

1. **Your Maildir**, through the garden server. It is off until you name the folder
   (build the server first, with `garden-build`):

   ```sh
   ./serve-tailnet.sh on ~/Maildir
   ```

   Run `./serve-tailnet.sh on` without a folder to stop offering it. The server has no
   login: while it is on, every device in your tailnet that can open the app can read
   that mail. Other websites cannot. Trash and spam folders are left out of the search.
   Folders and mails that are only symbolic links are not followed.
2. **Your task server**, if it has mail for your account, as kernoid does.

A mail's subject (and its words, if you keep them) becomes part of the thought, so it goes wherever the thought goes: the
org file, the shared garden, and the task server if the thought is synced.

## Sync with a JMAP Task server

`:jmap` syncs the current file's tasks with your task server. Set it up on the
**Task server** screen (the tile in Files, or `:server`):

- **Address**: where the server is. Without one, http://127.0.0.1:8090 (the stub).
- **Mail address** and **App password**, if the server asks for a sign-in.
- **Save and sync** keeps them and syncs the current file.
  **Forget on this device** removes all three.

They stay in this browser: they are not written to org files, backups or the
shared garden. A password is only sent over https or to this machine, and it is
forgotten when the address changes.

With [kernoid](https://kernoid.org) 0.10, the address is the one you open it at,
for example `https://login.example.org`. The mail address is your account's, and
the app password comes from your account page there (or, for who runs the server,
`kernoid account app-password add`). `http` works only for `127.0.0.1`,
`localhost` and names ending in `.localhost`.

To run the sync tests against a kernoid of your own, use a test account: they
destroy all its tasks.

```sh
E2E_JMAP_SERVER=http://login.kernoid.localhost:8080 E2E_JMAP_USER=alice@firma.example E2E_JMAP_PASSWORD=… e2e jmap
```

- Each task has a link to its server task, with the local time of its last
  change and the server's time of its last change.
- Each file has its own task list on the server, named like the file without
  `.org`; the first `:jmap` makes it. A task created here is created in that
  list, and only that list's tasks are added to the outline, so tasks from other
  files stay in theirs.
- Local edits are sent as updates.
- A thought put in another file (`:refile`, or **Put it somewhere**) keeps its
  server task. The old file remembers it (a `#+JMAP_MOVED:` line when saved), and
  the next `:jmap` in the new file moves the task to that file's list.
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

A thought's day is the task's `due`, both ways, at the start of that day; a time the
server has for it is kept. It is compared apart from the rest, against the day both
sides last had (`:JMAP_DUE:` in the drawer). A time zone on the server is not
converted: the date is read as written.

A synced file keeps its links in each linked headline's property drawer:
`:JMAP_ID:` (the server's task), `:JMAP_UPDATED:` and `:JMAP_MODIFIED:`. Save
the file and reopen it, and `:jmap` knows those tasks: none is created again.
Links are written when you save the file (`:w`), so save after syncing.

A create that is sent again, for example after a lost reply, does not make a
second task: each task carries its thought's lasting id as its `uid`, the app
links the thought to the task that has it, and the server refuses a second one.

A file still syncs the tasks it already links to, wherever they are listed, and
a task from another list moves to the file's own. So links saved before task
lists had ids of their own keep working, against the same stub.

Known limits: sync runs only when you type `:jmap`. Edits made while a sync runs
wait until it finishes, and switching files during a sync stops it before
anything is sent to the new file. A renamed file gets a new list, its tasks move
there, and the old list stays, empty. A file's links belong to one account
on one server, written with the server's address in a `#+JMAP_ACCOUNT:` line; with
another one they are forgotten, and the thoughts are sent as new, so none is
removed here.

## The JMAP stub

`jmap-stub/` is a small Rust server (axum, DuckDB) that answers the parts of
JMAP Tasks the app uses the way [kernoid](https://kernoid.org) 0.10 does: the
session (`/.well-known/jmap`), `TaskList/get` and `TaskList/set` (create only),
and `Task/get`, `Task/query` (`inTaskList`, `uid`) and `Task/set`. A task is in
exactly one list (`taskListIds`), no two tasks share a `uid`, and `updated` is
set by the server. It asks for no password, unless `JMAP_STUB_AUTHORIZATION` holds the
`Authorization` header it should want.

The app and the stub must be of the same version: after an update, restart
`devenv up`, and `release` the app.

- It stores tasks in `jmap-stub/data/tasks.duckdb`, created with one empty list.
- `JMAP_STUB_ADDRESS` changes the address (default `127.0.0.1:8090`).
- `JMAP_STUB_DATABASE` changes the database file.
- `JMAP_STUB_MAX_OBJECTS` lowers how much one call may get or set (500).

## Working on it

[CONTRIBUTING.md](CONTRIBUTING.md) says where everything lives, how to add something, and how a release is made.

## License

Mental log is free software under the [GNU Affero General Public License v3.0](LICENSE).
If you run a changed version for others over a network, offer them its source too.

The fonts in `fonts/` have their own license (`fonts/OFL.txt`). The theme in `vendor/ophelias-flowers` is a
separate project.
