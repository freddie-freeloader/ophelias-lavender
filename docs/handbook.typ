// The Mental log handbook, in the app's dark colours. Build with `handbook` in the devenv shell.
#let paper = rgb("#141c18")
#let sheet = rgb("#1c2621")
#let ink = rgb("#f6f1e6")
#let soft = rgb("#c9d4cb")
#let line-c = rgb("#6d8176")
#let sage = rgb("#a9cdb8")
#let blush = rgb("#f0c2b4")
#let lilac = rgb("#c9b8e6")

#set document(title: "Mental log: a little handbook", author: "Ophelia's Flowers")
#set page(paper: "a5", fill: paper, margin: (x: 16mm, y: 18mm),
  footer: context if counter(page).get().first() > 1 {
    align(center, text(size: 8pt, fill: line-c, counter(page).display()))
  })
#set text(font: ("Outfit", "DejaVu Sans"), size: 9.5pt, fill: ink, lang: "en")
#set par(leading: 0.75em, spacing: 1.1em)
#set list(marker: text(fill: sage)[•], spacing: 0.75em)
#set enum(spacing: 0.75em)
#show heading: set text(font: "Fraunces", weight: 500)
#show heading.where(level: 1): it => {
  pagebreak(weak: true)
  block(below: 1.2em, text(size: 20pt, it.body))
}
#show heading.where(level: 2): it => block(above: 1.6em, below: 0.9em, text(size: 12.5pt, fill: blush, it.body))
#set raw(theme: none)
#show raw: set text(font: "DejaVu Sans Mono", size: 8pt, fill: sage)
#show raw.where(block: true): it => block(fill: sheet, radius: 10pt, inset: 10pt, width: 100%, it)
#set table(stroke: (x, y) => if y > 0 { (top: 0.5pt + line-c.transparentize(50%)) }, inset: (x: 4pt, y: 6pt))

#let card(body) = block(fill: sheet, radius: 14pt, inset: 12pt, width: 100%, body)
#let tulip = box(width: 60pt, height: 70pt, {
  let stem = 2pt + rgb("#8eae9c")
  place(curve(stroke: 1.5pt + line-c, curve.move((8pt, 66pt)), curve.quad((30pt, 58pt), (52pt, 66pt))))
  place(line(start: (30pt, 62pt), end: (30pt, 30pt), stroke: stem))
  place(curve(fill: rgb("#8eae9c"), curve.move((30pt, 47pt)), curve.quad((16pt, 47pt), (14pt, 34pt)), curve.quad((29pt, 34pt), (30pt, 47pt))))
  place(curve(fill: sage, curve.move((30pt, 42pt)), curve.quad((44pt, 42pt), (46pt, 29pt)), curve.quad((31pt, 29pt), (30pt, 42pt))))
  place(curve(fill: blush, curve.move((30pt, 31pt)), curve.quad((21pt, 26pt), (24pt, 12pt)), curve.line((27pt, 18pt)), curve.line((30pt, 9pt)), curve.line((33pt, 18pt)), curve.line((36pt, 12pt)), curve.quad((39pt, 26pt), (30pt, 31pt))))
})
#let phones(..shots) = grid(columns: (1fr, 1fr), column-gutter: 12pt,
  ..shots.pos().map(((file, words)) => [
    #block(clip: true, radius: 12pt, stroke: 0.5pt + line-c, width: 100%, height: 70mm, layout(size => place(top, image("img/" + file, width: size.width, height: size.width * 812 / 375, alt: words))))
    #align(center, text(size: 8pt, fill: soft, words))
  ]))

// Whole screens, for what sits at a phone's foot.
#let screens(..shots) = grid(columns: (1fr, 1fr), column-gutter: 12pt,
  ..shots.pos().map(((file, words)) => align(center)[
    #block(clip: true, radius: 12pt, stroke: 0.5pt + line-c, image("img/" + file, height: 100mm, alt: words))
    #text(size: 8pt, fill: soft, words)
  ]))

// Cover
#v(1fr)
#align(center)[
  #tulip
  #v(1em)
  #text(size: 9pt, fill: soft)[Ophelia's Flowers]
  #v(-0.4em)
  #text(font: "Fraunces", size: 32pt)[Mental log]
  #v(-0.6em)
  #text(size: 11pt, fill: soft)[A little handbook: how to use it, and how it grows]
  #v(-0.3em)
  #text(size: 9pt, fill: soft)[Version 0.42.20]
]
#v(1fr)
#align(center, text(size: 9pt, fill: soft)[A quiet page for whatever is on your mind. Write it down, \ let it go, and find it growing when you come back.])

= Welcome

#card[
  *Five promises*
  - *Safe:* closing the tab never loses anything.
  - *Quiet:* nothing pops up while you write.
  - *Kind:* no streaks, no reminders, no red dates.
  - *Yours:* plain `.org` files that Emacs can read.
  - *For everyone:* keyboard, touch, screen reader, phone and reduced motion.
]

== The rooms

#table(columns: (auto, 1fr),
  [*Writing*], [The front door. An empty page: "What is on your mind?"],
  [*Garden*], [This page's thoughts as flowers. Choose one to open it.],
  [*One thought*], [Its words, its links, and where it could go.],
  [*Earlier pages*], [Each page as a little garden bed, newest first. A day's name opens that day, and arrows turn to the next.],
  [*Book*], [Thoughts you dried and kept, month by month.],
  [*Files*], [The outliner, for when you want to tend.],
)

= Using it

== Catch a thought
+ Type, then press `Enter`. A fresh line opens.
+ *Done for now* (or `Esc`) keeps it all and shows the garden.
+ *Look back*, on an empty page, leads to earlier pages.

The first thought names the page with today's date. A half-typed thought survives a reload.

== When the page feels too empty
- *Not sure where to start?* offers a few gentle starters. Nothing is written for you.
- *Where was I?* shows your last thought and recent tags. Pick it up, or start fresh.

Both appear only when you ask.

== Tend it, if you like
- *Put it somewhere* moves thoughts into a file you name.
- *Dry* a thought to press it into the book. `u` brings it back. Its links still lead to their thoughts.
- `[[tea shelf]]` links to a thought of that name. `#home` tags one. Typing `[[` offers names to choose from.
- *Tap a tag* to open its thread: its thoughts from every page, dried ones too.
- *Give it a day* with *Day*, or `:due friday`. A day gone by is never red: it is still here when you're ready. `:jmap` sends a task's day as its `due`. *Soon* gathers the thoughts with a day from every file.
- *Let it come back* with *Day*, then *Should it come back?*, or `:again week`. When you finish it, it moves to its next day. There is always one of it, and nothing piles up.

A new thought is just a note. It becomes a TODO only if you make it one.

Nothing here is a chore. Leaving a page as it is works fine.

= By touch

In Files, on a touch screen or a narrow window, *tap a thought*. A bar appears under your thumb. Tap the thought again to put it away.

#table(columns: (auto, 1fr),
  [*Out* · *In*], [Move the thought, with all that is under it, out or in.],
  [*State*], [Just a thought, To do, Doing or Done. A state also goes to the tasks under it.],
  [*Write*], [Change its words.],
  [*More*], [Move it up, down or to another file, add a step under it, write more about it, or delete it.],
)

*Or drag it:* hold a thought until it lifts. Up and down moves it, right tucks it in, left brings it out. A swipe without holding only scrolls.

== While you write
The bar sits above the keyboard, with the same first three places: *Out*, *In*, *State*, then *Next* for a new thought and *Done*.

== Changed your mind?
After a move, a drag, a new state or a delete, *Undo* appears above the bar.

#pagebreak()
== The menu
On a narrow screen, *tap the file's name*. The pencil beside it goes back to writing.

#screens(("thumb.jpg", "A tapped thought"), ("menu.jpg", "The menu"))

It holds *your files*, *Soon* and *Mail*, *your garden elsewhere* (shared garden, task server, Emacs folder, each with a word on how it is) and what *keeps it safe* (open an `.org` file, backups). *Done for now* is there too. Close it with *Close*, a tap outside, or `Esc`.

= On all your devices

Your Mac keeps one shared garden. Each device keeps its own full copy.

#phones(("opening.jpg", "The first visit"), ("join.jpg", "The invitation"))

== Join
+ Turn Tailscale on, and open your Mac's address.
+ Tap *Join your garden*, then *Join the garden*.
+ Join on the Mac first, so its pages keep their names.

Pages already on the device are added beside the others. Nothing is written over. You can leave at any time, and keep your copy.

#pagebreak()
== The chip, top right
#table(columns: (auto, 1fr),
  [#text(fill: sage)[●] *Together*], [Your devices are in step.],
  [#text(fill: lilac)[◌] *Sending*], [A change is on its way.],
  [#text(fill: rgb("#b39552"))[○] *On this device*], [The Mac can't be reached. Keep writing.],
)
#v(0.5em)
#phones(("sending.jpg", "Sending"), ("away.jpg", "On this device"))

= Files, keys and commands

On a wide screen the side of Files stays put while you write. Its arrow folds it into a little dock, and it stays as you left it. On a narrow one it is the menu behind the file's name.


#table(columns: (auto, 1fr),
  [`j` `k`], [down, up],
  [`o` `O`], [new task below, above],
  [`s`], [new subtask],
  [`>` `<`, `Tab`], [indent, outdent],
  [`e` `E`], [edit title, description],
  [`Enter`], [TODO, DOING, DONE],
  [`n`], [task or note],
  [`u`, `Ctrl-r`], [undo, redo],
  [`x` `dd`, `p` `P`], [delete, paste],
  [`z` `Z`], [fold, zoom],
  [`m`], [unfold linked mails],
  [`/`, `f`], [search, filter],
  [`?`, `:`], [key help, command line],
)

#table(columns: (auto, 1fr),
  [`:new` `:rename` `:delete`], [look after files],
  [`:keep` `:append` `:refile`], [put thoughts somewhere],
  [`:find` `:tag`], [look through every file],
  [`:soon` `:mail`], [thoughts with a day, your mailbox],
  [`:clear` `:book` `:archive`], [dry, read, download dried],
  [`:w` `:jmap`], [download, sync tasks],
)

The full list is in `:help` and in the README.

= Keeping it safe

== A backup
In Files: *Save a backup* downloads everything. *Read a backup* (in the menu: *Save backup*, *Read backup*) adds it in, and never writes over anything. Reading twice adds nothing.

== Emacs and org-roam
A new folder is shown to you first: nothing is written until *Connect the folder*. Your own notes can then be linked to thoughts and read, but are never changed.

*Emacs folder* saves each day to `daily/YYYY-MM-DD.org` (Chromium browsers; others can download a `.zip`). Edits from Emacs are read back when you come back to the app, after a change, or on *Sync now*, matched by `:ID:`, with the Emacs version kept as `.org.bak`.

== Mails
*Mail* in Files (or `:mail`) shows your mailbox as an outline: folders, mails and their answers unfold in place, with no counts. *Put it in a file* adds the mail's link as a thought: something to do if you like, and with its words if you want to keep them.

On a wide screen a linked mail opens beside the file. *Link this search*, under *Link a mail…*, keeps a search in the file: it finds its newest mails each time you open it.

*Link a mail…* on an opened thought finds a mail by subject or sender. Read it under *Mails*, or tap its line in a file to unfold it there (`m`). The link is the one mu4e writes, `[[mu4e:msgid:…][Subject]]`, so Emacs opens it too. Mail is only ever read. It is off until you name the folder: `./serve-tailnet.sh on ~/Maildir`.

== If something looks odd
#table(columns: (auto, 1fr),
  [Empty page on a new device], [Expected until it joins.],
  [On this device], [Wake the Mac, check Tailscale.],
  [App won't open], [Visit once while the Mac is awake.],
  [An update isn't showing], [Close the app and open it once more.],
  [An older garden is needed], [See `copies/` on the Mac, one per day of change.],
)

= Architecture

// The drawing sits a little closer than the rest, so it stays on one page.
#let node(title, note, c: sage) = block(width: 100%, fill: sheet, stroke: 0.8pt + c, radius: 10pt, inset: (x: 8pt, y: 5pt),
  align(center)[#text(weight: 600, title) \ #text(size: 8pt, fill: soft, note)])
#let down(words) = align(center, text(size: 8pt, fill: line-c)[↕ #words])

#card[
  #set block(spacing: 0.7em)
  #align(center, text(size: 8pt, fill: soft)[IN THE BROWSER, ON EACH DEVICE])
  #node("Elm app", "src/ · the model, rooms, keys and the merge rules")
  #down("ports")
  #node("Page script", "index.html · folder.js", c: lilac)
  #down("calls")
  #grid(columns: (1fr, 1fr), column-gutter: 6pt,
    node("DuckDB-WASM", "pages and drafts, in OPFS", c: blush),
    node("IndexedDB", "what was last agreed", c: blush))
  #v(4pt)
  #node("Service worker", "sw.js · a copy of the app, so it opens without the Mac", c: lilac)
]
#down("HTTPS, inside your tailnet only")
// The service worker (sw.js) keeps the app itself on the device.
#card[
  #set block(spacing: 0.7em)
  #align(center, text(size: 8pt, fill: soft)[ON THE MAC])
  #node("tailscale serve", "offers the server to your own devices", c: lilac)
  #down("127.0.0.1:8010")
  #node("Garden server", "jmap-stub/src/bin/garden.rs · started at login")
  #down("files")
  #grid(columns: (1fr, 1fr), column-gutter: 6pt,
    node("site/", "the released app", c: blush),
    node("garden.json", "plus daily copies", c: blush))
]

#pagebreak()
== Where to look
#table(columns: (auto, 1fr),
  [`Main`, `Model`, `View`], [wiring, state, screens],
  [`Outline`, `Vim`, `Buffer`], [the outliner and its keys],
  [`Org`, `Load`, `Store`], [`.org` text and saved rows],
  [`SharedGarden`], [joining],
  [`Together`, `Arrive`], [merging and applying],
  [`Incoming`, `ReadBack`], [Emacs edits],
  [`Sync`, `Jmap/`], [the task server],
  [`MailRoom`, `Jmap/Mail`], [mails beside a thought],
  [`MailboxRoom`], [the mailbox outline],
  [`glue/src/store.ts`], [the DuckDB store],
)

= How the garden stays together

+ Read the Mac's garden: `GET /garden` gives a version and the files.
+ Compare three things: last agreed, this device, the Mac.
+ Send the result: `PUT /garden` with the version it was made from.
+ If another device wrote first, the server answers *409* and the device tries again.
+ Apply the changes here, and remember the new agreement.

#card[
  *Merge rules*, per file, then per thought by its `:ID:`
  - Changed on one side: that change wins.
  - Changed on both: both are kept. Open either to keep just one; the other goes to the book.
  - Edited on one, deleted on the other: the edit stays.
  - An empty or older garden removes nothing.
]

A round runs shortly after opening, a few seconds after a change, when you return or come back online, and every half minute while visible. A page you are writing on is not changed under you.

== Guard rails
- The server listens on the Mac only, and there is no public address.
- It has no login: every device in your tailnet that opens the address is trusted.
- It answers only known host names, refuses other sites, and sends no CORS headers.
- Mail is offered only when you name a Maildir. Then every device in your tailnet that opens the app can read it.
- A damaged garden is never written over.
- Large files travel packed; an unchanged file gets a short *304*.

= For the gardener

```bash
devenv up                      # develop, on port 8000
devenv shell -- test           # keys check and Elm tests
devenv shell -- glue-build     # the store script
devenv shell -- release        # build site/
devenv shell -- garden-build   # build the server
./serve-tailnet.sh on          # serve it (off to stop)
devenv shell -- handbook       # this little book
```

`release` replaces `site/`, which the running server reads, so it updates the live app. A change to the server also needs `garden-build` and `serve-tailnet.sh on`.

== Still to grow
- Trying moving and deleting across real devices.
- Trying the offline copy on more phones and browsers.

#v(1fr)
#align(center)[#tulip \ #text(fill: soft)[Be gentle with yourself. The garden will wait.]]
