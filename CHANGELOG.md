# Changelog 🌷

## 0.42.21 · 2026-12-27

- After a release, a tab that has not opened yet changes to the new version by itself. A
  tab that is open is left alone, and has the new version the next time.

## 0.42.20 · 2026-12-27

- A second tab no longer fails with "The garden did not open". It says that the garden is
  **open in another tab**, and opens by itself once that one is closed.

## 0.42.19 · 2026-12-27

- A thought can **come back** after you do it: tap **Day**, then **Should it come back?**,
  or type `:again week`. Finish it, and it moves to its next day. There is always just
  one of it, and nothing is counted. It is org's own repeater (`.+1w`), so finishing one
  in Emacs does the same, and ones written there now move on in the app too.

## 0.42.18 · 2026-12-27

- **A search in a file**: a line such as *Mails from the clinic* finds its newest mails
  each time you open it. Make one with **Link this search** under **Link a mail…**.
  It is the link mu4e writes, so Emacs runs it too.
- On a wide screen, a mail opens **beside the file**, with **Write a thought under it**
  and **Make it something to do**. `Esc` closes it.
- **Put it in a file** can make the mail something to do, keep its words too, and put
  it on **Today's page**.
- The marks around a quote (`#+begin_quote`) stay in the file, and are no longer shown.

## 0.42.17 · 2026-12-27

- **Mail** (in Files, the phone's menu, or `:mail`): your mailbox as an outline.
  Folders, mails and the answers to them unfold in place, without counts or anything
  marked as unread. **Put it in a file** adds a link to the mail as a thought, with **Undo**.

## 0.42.16 · 2026-12-27

- In a file, a linked mail has its own line under the thought. Tap it, or press
  `m`, to read the mail right there, and again to fold it away. A long mail shows
  its beginning first. The file still holds only the link.

## 0.42.15 · 2026-12-27

- **Link a mail…** on an opened thought: find a mail by subject or sender, link it,
  and read it there. The link is written as mu4e writes it, so Emacs opens it too.
  The mail comes over JMAP, from your Maildir (`./serve-tailnet.sh on ~/Maildir`) or
  from your task server. It is only ever read.
- Fixed: a thought connected to a note counts as changed, so `:jmap` sends it.
- In **Earlier pages**, a day's name opens that day: all its thoughts, with arrows
  to the day before and after. Days without a page are skipped, and
  **Keep writing here** carries on with the day's newest page.

## 0.42.14 · 2026-12-27

- **Soon**: every thought with a day, from every file, under *Still here*, *Today*,
  *This week* and *Later*. Behind the **Soon** door, the menu, or `:soon`.

## 0.42.13 · 2026-12-27

- `:find` and `:tag` say they are looking until the files have answered, and no longer say "Nothing matches" too early.
- `:jmap` syncs a thought's day with its task's `due`, both ways.

## 0.42.12 · 2026-12-27

- A thought can have a day: tap **Day**, or type `:due friday`. It is saved as
  an org `DEADLINE:`. One that has gone by is still here when you're ready.

## 0.42.11 · 2026-12-27

- A dried thought in the book shows what it links to in every file; tap a card
  to go there.
- Fixed: `:new` copied the dried thoughts of the file you were in into the new
  one, and opening an `.org` file from disk could keep them too.
- A tag's thread shows links as names, not as ids.

## 0.42.10 · 2026-12-27

- Tap a `#tag` to see its thoughts from every page, dried ones too, and bring
  one to the page you are on.
- A `#tag` now becomes a tag when you finish with **Done** or `Enter` too.

## 0.42.9 · 2026-12-26

- On a phone, hold a thought to drag it: up, down, or sideways under another.
- **More** also moves a thought up, down or to another file, with **Undo**.

## 0.42.8 · 2026-12-26

- On a phone, tap the file's name for your files and everything else; nothing
  sits under the list any more.
- On a phone, tap a thought to move it in or out, choose its state, write or
  delete, from a bar under your thumb.

## 0.42.7 · 2026-12-26

- Shared garden: a page deleted on one device no longer comes back sometimes.

## 0.42.6 · 2026-12-26

- A **Task server** screen (`:server`) sets the server's address and sign-in.
- `:jmap` can sign in to a task server, and syncs long lists in pieces.
- Switching to another task server removes no thoughts.
- Works with kernoid 0.10, also one on this machine under a `.localhost` name.

## 0.42.5 · 2026-12-26

- `:jmap` now speaks to the task server the way kernoid 0.10 does. Restart the
  stub along with this version.

## 0.42.4 · 2026-12-26

- `:jmap` sends a change made soon after a sync, also when the server's clock differs.
- `:append` keeps a thought's server task.
- `Esc` leaves the cursor where the arrow keys or a tap put it.
- What is typed right after `Enter` arrives in the new thought.
- More browser tests, and the JMAP server address can be changed.

## 0.42.3 · 2026-12-25

- Typing `[[` now offers the names of the page's thoughts to choose from.

## 0.42.2 · 2026-12-25

- A thought you move in Emacs to another of the app's pages or files is now moved
  in the app too.

## 0.42.1 · 2026-12-25

- Licensed under the GNU Affero General Public License v3.0.
- Fixed: **Join your garden** on the writing page works.
- Fixed: in a day file that was already there, such as one org-roam made first, your
  Emacs edits are now read back, and later changes in the app are saved to it.

## 0.42 · 2026-12-25

The first numbered release.

**Writing and looking back**
- An empty page to catch a thought, with gentle starters and **Where was I?**
- New thoughts start as plain notes; make one a TODO only if you wish.
- Earlier pages by day, and a pressed-flower book for dried thoughts.

**The garden**
- Thoughts as drawn flowers: link them, wander to their neighbours, dry them.
- `[[links]]`, `#tags`, backlinks and one gentle suggestion.

**Files**
- An outliner with vim keys and `:` commands.
- A cosy side that stays put and folds into a little dock.

**Emacs and org-roam**
- Each day saved as a daily file, with edits from Emacs read back.
- A look inside your folder before connecting; link and read your own notes.

**All your devices**
- One shared garden on your Mac, over your tailnet, that works offline.
- Backup and restore, and task sync with a JMAP Task server.

**Known limits**
- Moving and deleting across two real devices, and a Mac restart, are still untried.
- Notes are not yet tried with a real org-roam folder.
- Dark theme only.
