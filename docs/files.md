# Files: the notes outside the calendar

_Grilled 2026-10-26. Amends the 2026-10-09 stance in
[diary.md](diary.md) ("daily notes only, not a whole-vault tree"). Nothing
here is built yet; the order is in [plan.md](plan.md), parking lot item 9._

The page is about days: the calendar, the day's deadlines, the projects,
the note. That stays first. But a vault holds years of other notes (course
files, reference, career, journaling), and for the page to be usable beside
Obsidian, or instead of it, those notes have to be findable and readable in
the page too. Time-based notes stay the default. Files are one step away and
never in the way.

## How it is built

The rules every part below is judged by. They apply to the whole page, and
this feature is where they are easiest to break:

- **Light on memory.** The shell, page included, used 489 MB RSS on
  2026-10-26. Files must not move that number much:
  - the tree lists a folder when it is opened, never the whole vault up front;
  - images are decoded at the size they are drawn (`sourceSize`) and let go
    when they scroll away;
  - the PDF view is loaded only while a PDF is open;
  - diagrams are rendered once to SVG and cached;
  - no web engine.
- **Minimal.** One more space in the sidebar, not a second app. What isn't
  needed yet isn't built.
- **Keyboard first.** Every action has a key, registered in `Shortcuts.js`
  so the keys sheet lists it and it can be moved. The mouse and the trackpad
  are second ways in, never the only ones.
- **Beautiful.** Drawn in the theme, by role, as the rest of the page is.
  Rendering is designed and prototyped, not left at Qt's defaults.
- **Better each pass.** Ship a first version, use it, then improve it.

## Spaces: the sidebar swipes

The left pane holds **spaces**, after the
[Zen browser](https://docs.zen-browser.app/guides/about-config-flags)'s
workspaces. A space is what the sidebar shows, the same way the middle shows
the note or the dashboard. There are two:

| Space | What it shows |
|---|---|
| **Time** (the default) | the calendar, the day's deadlines, the projects, as today |
| **Files** | the notes as folders and files: yours, then the agent's |

- **Switching:** `Ctrl+Alt+1`, from anywhere (since 2026-12-05; `Ctrl+1`
  pressed in the sidebar from 2026-10-27, and `Ctrl+Shift+[` and
  `Ctrl+Shift+]` before), a two-finger swipe on the sidebar, or a click on
  the two marks at the sidebar's foot that show which space is open.
  `Ctrl+1` goes there and, pressed in it, closes it; Esc closes it too
  ([navigation.md](navigation.md)).
- **Each space has its own tint**, so the space is known without reading.
- **A fresh open lands on Time.** The page still opens blank on today.
- **Essentials:** what stays at the sidebar's foot in every space. That is
  the seal, **keys**, **settings** and a **today** mark. Pinned notes can be
  added later if the same few keep being reopened.
- **Projects stay in Time.** They are sections of the daily notes, so they
  are time-based. A third space waits until they outgrow it.

## The Files space

- **Two roots, two rights.** **Yours**, the notes root (`human/` here), is
  editable. **The agent's**, `agents/`, is read-only and drawn in the agent's
  style, `.md` only, never its `.json` state.
  - That boundary is also the answer to "who wrote this?": the vault keeps no
    author (Obsidian doesn't, and the Mac's hourly commit doesn't), so **the
    folder is the rule**.
  - The runner's write guard widens from the daily folder to the whole notes
    root, so no agent run writes in yours.
  - For other students, the notes root is one line in the config, like
    `daily`, and nothing assumes Obsidian.
- **What the tree shows:** `.md` files, and later PDFs.
  - Hidden: `Daily`, which the Time space owns, every `_`-prefixed folder
    (`_Attachments`, `_Archive`, `_Secrets`) and `Templates`.
  - `Archive/` starts folded.
  - Folders come first, then files, by name.
- **Browse and find.** The tree, plus a typed filter that narrows it by name.
  That covers both "I know roughly what I want" and "I don't know where it
  is". A fuzzy switcher over the whole notes root comes later, if the filter
  proves too slow.
- **Opening a file** puts it in the middle, in place of the note, like a
  past day, and editable the same way. Consulting is the intention and
  editing is allowed. `Ctrl+H` is home to today.
- **Following a wikilink** replaces the view, browser-style, with a back
  history. The keys get settled when building: Enter, Ctrl+Enter and
  Alt+←/→ are already taken in the note.

### How it is built (2026-10-27)

**Spaces.**
- `page.sidebarSpace` holds the space, and a fresh open sets it back to
  `time`.
- `Ctrl+Alt+1` calls `switchSpace` (`Ctrl+1` in the sidebar did until 2026-12-05, the shifted brackets until 2026-10-27). A
  sideways swipe past a threshold does the same, once per gesture (a
  `WheelHandler` on the sidebar; `TouchScroll` passes sideways scrolls on),
  and so does a mouse's side wheel. The handler is `Qt.Horizontal` and
  takes the touchpad's events as well as the mouse's (2026-12-05): a
  vertical one never heard a wheel turning only sideways, and by default a
  WheelHandler drops a touchpad's, so neither had ever turned a space.
  Ctrl and the wheel did it too until 2026-11-25; that is the page's zoom
  now, everywhere ([navigation.md](navigation.md), "The mouse").
- The foot shows **time · files**, then **today**, **keys** and
  **settings**.
- The space slides in from the side it was called from, and Files sits on
  the background tinted 6% towards the accent.

**The tree.**
- `FilesPane.qml` holds it as a flat list of rows drawn by a `ListView`, so
  only the rows on screen exist.
- A folder is read with `find -maxdepth 1` when it is opened, and read again
  each time the space is shown, with the same folders open and the same row
  picked. Nothing is watched.
- `/` opens the filter. It reads every note's path once (`find -iname
  '*.md'`), matches every word anywhere in the path, puts name matches
  first and shows at most 200. The list is let go of when the filter closes.
- Keys: ↑↓ (k/j), → (l) opens a folder or steps in, ← (h) folds it or goes
  up, Enter opens, `/` filters, and Esc clears the filter or closes the
  sidebar. All of them are in `Shortcuts.js` as the "files" place.

**The notes root.** It is `notes` in the config, else the daily folder's
parent when nested (`human/Daily` → `human`), else the vault. It is the same
rule in `Service.qml` and the runner (`notes_root`). The agent's root is the
first folder of `agentDir`.

**A file in the sheet.**
- `svc.openFile(rel, readOnly)` sets `noteDate` to "", and `page.dayNote`
  then turns off what only a day has:
  - binding a dated checkbox (the cue's light, leaving the line, Ctrl+D);
  - the check;
  - who made each line and the threads;
  - the private mark;
  - the agent's state and records (`AgentState.off`, which otherwise read
    *today's* records onto the file's lines);
  - sending in the day's chat. The agent's pane, open, follows to the
    file's own chat (closed until 2026-11-22; [navigation.md](navigation.md),
    "When the middle moves").
- The header names the file, cut short before the seal; the tree shows where
  it is. The header's "back to today" goes home.
- The agent's files open with `NoteEditor.readOnly`: nothing typed, pasted,
  ticked, moved or undone reaches them, and `Service.save` refuses them.

**The write guard.** It refuses anything under the notes root except the
agent's own folder. When the notes are the vault itself it keeps the daily
folder's rule only, because the projects' documents sit beside the notes.

Tests: `tests/page/run.py` 12h (spaces, tree, a file edited, the filter,
an agent file read only, home, a fresh open) and `tests/test_search.py`
(the guard).

## Talking about a note

*Since 2026-12-01 a note has no chat of its own* (`docs/agent.md`, "One
chat, a paper's room, and sittings"): a note from Files is a chip in the
one chat — attached by itself while it is open, or by "chat about this
note" in the header, `Ctrl+Enter` in it, `@` anywhere — and a day before
the horizon is one only when attached on purpose and Settings allows it.
A note marked private has no chat and cannot be pointed at. What follows
is how a note's own chat was, until then; the runner's `note` still
answers for a paper's chat, and refuses a private note.

- `Ctrl+Shift+Enter` opens the note's chat, the whole of it (2026-10-27:
  the Shift of a key is the whole, [keys-proposal.md](keys-proposal.md),
  rule 6; it pointed at the cursor's block until then, which `@` does now).
- **ask about this note** in the header shares the whole file.
- Neither writes into the file. The conversation lives in the agent's pane,
  is kept in `agents/` under the file's path, and the file's header shows
  that one exists.
- **Opening is not sharing.** The agent sees an open file only when it is
  talked about this way, or pointed at with `@` in the agent's box.
- Talking about a private note, or a day before the horizon, is the
  explicit consent, for that conversation only. *Reversed for a private
  note on 2026-12-01* (`docs/agent.md`, "One chat, a paper's room, and
  sittings"): it has no chat and cannot be mentioned; no agent access.
  A day before the horizon has no chat of its own either: it is a chip
  attached on purpose, unless Settings says never.
- **The context blip** (dropped 2026-12-06): what the agent would be given
  lit once as the keys moved into the agent's pane. With tabs and the chat
  beside, the keys cross all the time and it lit over and over (Pedro: "I
  don't think it's communicating that much"); the chip above the box says
  what goes along.

### How it is built (2026-10-27)

**The runner.** `longhand-agent note --file REL --message M [--block H]`.
- One conversation per note, at `agents/longhand/notes/<md5 of the path,
  16>.json` (`path`, `session`, `turns`, `seen`). The page computes the same
  name with `Qt.md5`, which agrees on non-ASCII paths ("FHOÖ").
- The first message tells the day agent what this conversation is, and
  carries the note whole, the notebook and what may be searched. A later one
  carries the note again only when it changed. A block pointed at goes
  along either way.
- No prompt change: the instructions travel in the payload.
- Proposals are ignored. Search and read work as in the day conversation.
- The note is never written. Every message is logged before inference.

**What is never sent, even when asked about.**
- `[!private]` callouts and frontmatter.
- Anything search's never-list refuses: `_Secrets`, documents named for
  identity, money, health, contracts or secrets.
- What gitleaks flags (withheld) and IBAN- or card-shaped strings (masked).
- Anything outside the vault.

A note marked private, or a day before the horizon, is shown, because
asking is the consent.

**The page.** The agent's pane gains a room, `noteRoom`: the day pane's
view, reading the note's conversation instead of the day's.
- It opens from **chat about this note** in the header (it said "ask about
  this note" until 2026-10-27). The word becomes "this note's chat · n" once
  a chat exists.
- It also opens from the pane's key or the seal while a file is in the
  sheet, and from Ctrl+Shift+Enter anywhere in a file.
- The header word shows only where the agent does not already read the
  note: a file, a day before the horizon, a private day.
- A note's answers are rated as the day's are (2026-11-14): *helpful* /
  *not helpful* under each, or `Alt+=` / `Alt+-` for the last, kept on the
  turn and in `feedback.tsv` (`longhand-agent rate … --note PATH --turn
  N`). The weekly review lists the misses under "Talking about a note",
  each with the `eval add … --job day` that makes it a case; a later
  message is joined to the conversation's first, as a day's is.
- Opening another note or day closes the room.

**The blip** (dropped 2026-12-06; the chip says it). When the keys went from the note into the agent's pane, what
went with them lit once under the words, an accent wash that fades in
about 0.8 s:
- the block pointed at;
- else the block a margin conversation is on;
- else the whole visible note, for the note's room or today's conversation.

Nothing lights over the dashboard, keys or settings. A dashboard row
talked about already stays faintly marked.

Tests: `tests/test_note.py`, and `tests/page/run.py` 12h.

## Privacy

### The horizon (built 2026-10-26)

On 2026-10-26 the agent's search included `Daily` by default, and none of
the 672 daily notes (2021-07-17 onwards) was marked `agent: false`, so
**years of journaling were searchable by the agent**.

The fix is a **horizon date**: the agent sees daily notes only from
**2026-09-17** (the day Longhand began) onwards. Earlier days are private
unless the person brings one into a conversation.

- It is one date in the settings, shown and changeable in Settings → what
  the agent may search.
- No file is touched.
- It is checkable in the payload log.
- It covers `Daily` only, because `Personal` (where `Reflections` lives) and
  `Health` are already off for the agent's search.

**How it is built.**

The runner holds the rule:
- `agent_horizon` takes the date from settings.json, else the first
  `agents/longhand/daily/*.json`, else today. A vault the agent never ran in
  shows it nothing from before.
- `before_horizon` gates every reader of past days: a run on that day, a
  project's earlier notes, the planner's week of notes, the outcomes, a
  task's block and the briefs.
- `search.py` holds such days back and counts them as `horizon`.
- `longhand-agent horizon` reports the date, its default and how many daily
  notes fall on each side of it.

The page has two parts:
- It reads the horizon when it opens and offers nothing on a day before it.
  The header says "before the agent's horizon".
- Settings → what the agent may search has a row above the folders: ←/→
  moves it by a month, Shift+←/→ by a year, and Backspace sets the default
  again.

On this vault: 644 days held back, 28 left.

Tests: `tests/test_search.py` (the horizon), `tests/test_agent.py` 16b, and
`tests/page/run.py` 12c.

### How private looks (to explore)

**Private notes.** A private note's only sign today is the header word,
which reads "private · the agent sees nothing here" and goes from faint to
the text colour. The words, the sheet and the gutter stay as they were, so
clicking **private** seems to do nothing but show a hint.

**Private blocks.** A `[!private]` block is a magenta bar at its left with
the label "private · never sent", over ordinary text. A block with an answer
is also a thin bar at the left: in the gutter, accent until read, then dim.
(The veil over seen blocks was dropped before this, because it made a note
hard to read.) So privacy and the agent's answers both read as "a bar at the
left", which makes them easy to confuse.

**What needs designing.** How a private *note*, a private *block*, a day
*before the horizon* and a block the agent *has seen* are told apart. The
one rule so far: **private and seen never share a look.** Candidates:

- a different material: another paper tone for a private sheet, and an inset
  of that tone for a private block;
- a lock in the gutter where the agent's marks would go;
- the header's "ask" replaced by "private".

**Mockups (2026-10-27).** The canvas "How private looks", in Birnbaum with
iA Writer Quattro, has five rows. Each shows three sheets: a day with an
answered block and a private block, a private day, and a day before the
horizon.
- **A, as built:** the baseline.
- **B, Paper:** private is sunk into a darker paper, with a lock in the
  gutter.
- **C, Marks:** the paper is unchanged; a lock and a dotted rule in the
  gutter.
- **D, Sealed:** a hairline frame with its word on the edge.
- **E, Ink:** the private words are in a rose italic ink, and a day before
  the horizon in a sage one.

In every row an answer keeps its solid accent bar in the gutter. None of B
to E uses a solid bar for privacy, so "private" and "answered" no longer
share a look.

**Chosen and built (2026-10-27): B · Paper.**
- **The paper.** `ThemeColors.sunk` is the theme's `dark_background`, but
  only when it is a shade darker than the page's actual ground (contrast
  under 1.35). Else the ground darkened. A page caught between two themes
  once sank light paper under light words; this rules that out.
- **A private block** (`> [!private]`): `privatePaint`, from `repaint()`,
  draws it under the words as an inset of that paper, reaching a little
  into the gutter.
  - A magenta `LockMark` stands left of it, in the gutter.
  - The editor no longer draws it as a quote: no bar, no label, its words
    aligned with the prose.
  - An empty `> [!private]` line is only the paper's top edge; the
    arrows and a click pass over it (2026-11-13).
  - The paper's margin is inside the block's first and last lines, so it
    never reaches over a neighbour; private blocks with only blank lines
    between them share one sheet and one lock, which stands by the first
    line of words (2026-11-13).
- **A private day, or a day before the horizon:** the whole sheet, and the
  window in the window shape, is that paper (`sheetSunk`). The header shows
  a magenta lock and "private", or a grey lock and "before the horizon".
- **The keys.** `Ctrl+P` makes the block the cursor is in private, or the
  blocks a selection spans, by wrapping them in `> [!private]`; on a
  private block it unwraps it. `Ctrl+Shift+P` does the whole note.
  - Only the markers are written, and one undo takes them back.
  - A quote only gains the naming line.
  - A callout touching the block is kept apart by a blank line.
- **Checked.** Tests: `tests/page/run.py` (a private block sunk, a note
  marked private sunk whole, a day before the horizon sunk, `Ctrl+P` and
  back, unwrapping, undo). Photographed in Birnbaum.
- **Not yet seen in a real light theme.** The test harness cannot replay
  the shell's own theme switch.

These are to be mocked up in the theme and compared before anything is
built.

## Rendering

From the 2026-10-26 survey of the notes root:

| Feature | Count |
|---|---|
| Image embeds (almost all png) | about 1,160 |
| Wikilinks | 747 (over half with an `\|alias`, a third to a `#heading`) |
| Tables | 77 |
| Callouts, Dataview, mermaid | none |
| Frontmatter | `date:` only |

All of these deserve a beautiful version, researched and prototyped before
building:

- **Images** are drawn in the column at their drawn size. With the cursor on
  an image's line, its source (`![[x.png]]`) shows above it so the name can
  be edited, as Obsidian's live preview does. Revisit if it gets in the way.
- **Wikilinks** are followable, land on their heading and show their alias.
  Hover previews are worth researching.
- **Tables** start as aligned text. A real grid comes once it is designed.
- **Diagrams** use [Pele](https://github.com/obsidianmd/pele), Obsidian's
  MIT-licensed Mermaid-to-SVG renderer. `render(text)` is synchronous and
  needs no runtime dependencies.
  - It colours its SVG with CSS variables, which Qt's SVG renderer cannot
    read. The theme's colours are substituted in before drawing, as
    `ThemeColors` does for the page.
  - It runs once per diagram through `node` and is cached. Whether
    `render()` needs a DOM, so whether it could run in QML's own engine, is a
    prototype's question.
- **PDFs** use `QtQuick.Pdf` (PDFium: the document, the page pictures, word
  selection, links), already installed with Qt 6.12, so no new dependency.

### How it is built (2026-10-27): images, links, tables

The research came first: Obsidian 1.13–1.15, Typora, Bear 2, iA Writer, and
two local checks against Qt 6.12. Rendering follows one rule throughout:
**drawn, and the source shown where the cursor is**, as Obsidian's Live
Preview does.

**Links.js** reads the three forms (`[[…]]`, `![[…]]`, `[…](…)`) and
resolves a target by Obsidian's rule:
- a path from the root when it has a folder, or a partial path that ends a
  real one;
- else a bare name, case aside;
- when several files share it: the vault's root first (Obsidian's own,
  deliberately), then the note's folder, then the shortest path;
- a markdown path is relative to the note, decoded.

It resolves against an index of the vault's paths, read by one `find` when
a note first needs it and read again on a fresh open. `tests/tst_links.qml`
covers it.

**Images.** A line that is only an image becomes an `image` row: the picture
at the column's width, never wider than it is.
- Its size is read from the file's header by one `file` call per batch
  (`imageSizes`), so its room is kept before it loads and the note does not
  jump. Qt's own size is no help here: on a 2× screen it reports the size it
  decoded at.
- It is decoded no larger than it is drawn (`sourceSize`), loaded only
  within a screen of the view, and let go of further away.
- With the cursor on the line, its source shows above it, dim.
- A picture the vault does not have says so in a faint line.
- A picture pasted (`Ctrl+V` with a screenshot on the clipboard) or dropped
  on the note (2026-12-09) is kept where Obsidian would keep it: the
  vault's "Default location for new attachments" (`attachmentFolderPath`
  in `.obsidian/app.json`: `/` the vault, `./` beside the note, `./x` a
  folder beside it, `x` the vault's folder), else a folder `attachments`
  beside the note. A pasted one is named "Pasted image <time>.png", as
  Obsidian names it; a dropped one keeps its name (" 1" added when another
  file has it), and one already in the vault is linked where it is. The
  note gets `![](attachments/Pasted%20image%20….png)` on a line of its
  own, relative to the note. `page_fs.py attach` does the keeping, with
  the system's own clipboard tools (`wl-paste`, `xclip`, macOS's,
  PowerShell on Windows); `tests/test_page_fs.py` covers it.

**Links.**
- Drawn in the theme's blue and underlined. The brackets and the target
  stay in the text, one pixel and transparent, with `letter-spacing:
  -0.48px`, which cancels the half pixel each hidden character would
  otherwise take. That also tightens emphasis.
- A link the vault cannot resolve is faint, with no underline.
- With the cursor inside a link, it is drawn as written, dim, so it can be
  edited.
- A click follows it, and so does `Alt+Enter` at the cursor.
- `Ctrl+Alt+←` / `Ctrl+Alt+→` go back and on (Obsidian's keys), and
  `Ctrl+[` / `Ctrl+]` too since 2026-10-28 (Notion's and Craft's), landing
  where the cursor was. The history holds more than links since then: see
  [navigation.md](navigation.md), "Back and forward". A `#heading` or `^block` lands on its line.
- A day's note opens as a day, a note in `agents/` opens read-only, a file
  that is not a note opens in its own application, a web address in the
  browser.

**Tables.** A GFM table (a line of cells, then the line of dashes) is one
block, `table` rows.
- Drawn, it has a semi-bold header and a hairline under it, faint hairlines
  between rows, no rules down, and alignment from the `:--:` line.
- Each column is as wide as its widest cell. When the row would not fit,
  the narrow columns keep their width and the wide ones share the rest and
  wrap, never below about eight letters.
- A table too wide even then scrolls sideways in its block (2026-11-14):
  every row together, by a sideways swipe or Shift and the wheel; the paper
  fades in at the edge it goes on past. A plain wheel still scrolls the
  note.
- Cells draw emphasis and links. A column is measured by its words as
  drawn, not their markdown (2026-12-09: a link's address made its column
  as wide as the address).
- With the cursor anywhere in it, every line shows as written, and the
  keys move by cells (2026-12-09): Tab to the next cell and Shift+Tab back,
  past the line of dashes; Enter to the same cell a row down. Tab past the
  last cell, or Enter on the last row, adds a row; Enter on an empty last
  row leaves the table.

**Not yet.** Ideas from the research, in the order they seem worth doing:
- `Space` on a picture's line for a lightbox, and arrows between the
  pictures (Obsidian 1.13.2).
- Tab between links, with `Space` to preview one and Enter to go.
- A cell editor; the pipes lined up while the source shows.
- Embedded notes and blocks (`![[Note#^id]]`) drawn inline with a quiet
  rule.
- Footnote previews.

**Mermaid** is parked (2026-10-27): plan.md, *Not built, on purpose*.

### PDFs (built 2026-10-27)

- **Opening.** Your side of the Files tree lists PDFs beside the notes (the
  agent's side lists notes only), and the filter finds them. A link to a
  PDF opens it too, remembered in the way back.
- **Where it shows.** In the note's place, in `PdfPane.qml`: Longhand's own
  page view (`PdfPages.qml`, since 2026-11-22; Qt's `PdfMultiPageView`
  before), fitted to the column, pages drawn as they come into view. It is in a `Loader`, active only while a PDF is open, so the
  document and its pages are let go of when it closes.
- **The note underneath.** The note stays loaded under it. While a PDF
  shows, the header names it, and its words for the note (private, ask,
  ask about this note, the agent's mark) step aside.
- **Keys** (the "in a PDF" place; a PDF is read-only here, so bare letters
  are free):
  - ↑↓ or j/k scroll;
  - PgUp/PgDn and Space/Shift+Space turn a page; Home/End go to the ends;
  - `Ctrl+F` or `/` finds (2026-11-17): `longhand-read search` finds the
    words as a mark's are found, loosely (a word broken over a line, a
    ligature, an accent never hides one; only the spaces between words
    count; a capital typed makes the case count). Typing shows the next
    place from where it is read; every place is lit on the pages and
    listed with the words round it, the count beside the field. Enter or
    ↓ the next, Shift+Enter or ↑ the one before, a row clicked to it.
    Esc closes, the view left where it was found; Ctrl+[ returns to where
    the reading was. Words selected when it opens are what it finds. Qt's
    own search (pdfium's, exact) is not used;
  - `+` / `-` / `0` size it;
  - `o` opens it in its own application;
  - Esc closes it, back to the note.
- **Its own view** (2026-11-22). Most PDF bugs of 14 to 22 November were in
  Qt's `PdfMultiPageView`, not in PDFium: its table guessed where the pages
  it had not laid were and kept stale places after a resize far down (a
  quote on page 14 went to page 16), its jump slid pages sideways, it
  measured its column before taking in a new size, its pictures raced, and
  the pane reached into its undocumented insides to work round each. The
  view is now a plain Flickable with a sheet of paper per page at the top
  the heights before it add up to, at any size; only the pages in view and
  half a view either side draw. A pinch sizes the whole view about the
  fingers as they move, and nothing moves when they lift. The feel it kept,
  number by number, and memory before and after: `docs/explorations/pdf-view`.
- **The page said is the page read** (2026-11-17). Qt's `currentPage` moves
  only on a jump or a scrollbar drag, so after the touchpad the foot said
  the page last jumped to ("page 5" over page 2). The page said is the one
  across the view's middle, and PgUp/PgDn turn from there.
- **Marks painted flat** (2026-11-17). The marks of a page were drawn into a
  layer (an offscreen texture per page) so two marks crossing kept one
  colour. Qt hands a page's holder the next page as the view scrolls, and
  the texture could keep the page before's marks: a page-5 question showed
  over page 2's words. `PdfMarks.paint` cuts the marks into pieces that
  never overlap, each painted once with no layer (a texture a page less,
  too); unseen rectangles of each mark still take the hover and the click.
- **A drag selects, never pans** (2026-11-15). Qt's view was a Flickable a
  little wider than the column, so a mouse drag slid the pages instead of
  selecting words. The view never pans on a drag; the touchpad scrolls it through
  `TouchScroll` (as the note), a mouse wheel through the pane's own
  handler, sideways only when it is sized wider than the column.
- **The touchpad selects too** (2026-11-15). Qt's page takes a drag or a
  click from a mouse or a stylus only, and on a laptop the touchpad is a
  device of its own: a drag there selected nothing. A page's drag and click
  take the touchpad too, and a mark takes a click from
  any device. The page test drags and clicks through the window (QtTest),
  from the session's pointer, so it fails as a hand would.
- **Readable size** (2026-11-15). A PDF is given 1.8 times the note's
  measure (up to the window's room), not the note's column: its lines are
  its own. It is fitted by its **text**, not its paper: `longhand-read`
  gives where the words stand across the page (their edges, leaving out the
  outermost few), and the page is sized so the text's farther side from
  the page's middle reaches the column's edge (a page wider than the
  column stays centred, its margins out of reach until it is sized up). Even margins
  fill the column; `0` switches to the whole page and back.
- **Marks drawn once** (2026-11-15). The lines of one mark meet halfway
  rather than cross, and a page's marks are drawn solid and made
  see-through together, so where marks overlap the colour is even and the
  later one shows; the mark picked is outlined above them.

- **Where it was left** (2026-11-14). A PDF opens again on the page it
  was left at, as far down it, at the size it had: `pdfs.json` in the state
  folder, by its path, the newest hundred (`PdfPlaces.js`). Kept as
  scrolling pauses, and when it closes or another opens; one left at its
  top, at its own size, keeps nothing.

- **Marks** (2026-11-15, plan.md item 15, step 1). Words selected with
  the mouse, then `m` keeps them as a highlight (yellow) and `q` as a
  question (blue); a mark clicked is picked (outlined), and then `m`/`q`
  switch its kind and `x`/Del/Backspace remove it; `n` writes a note under
  the mark picked, else the last one made; Esc lets go of a pick or a
  selection before it closes the PDF. Every mark lives in the paper's
  **reading note** (`<notes>/Readings/<paper>.md`, or `readings` in the
  config), written by `cli/longhand-read`; the PDF is never written to.
  The words are found on their page again each time (`pdftotext
  -bbox-layout`, cached in the state folder), loosely, so no coordinates
  are kept; the pane draws the rectangles it hands back in a layer put
  into each of Qt's page delegates. A mark whose words cannot be found is
  counted in the foot, not dropped. A PDF outside the vault, or one with
  no words (scanned), takes no marks and says so.

- **The paper's room** (2026-11-15, plan.md item 15, step 2). With a PDF
  of the vault open, the agent's pane is the paper's: `Ctrl+3`, `Alt+→`
  from the PDF, the seal; `Ctrl+Alt+3` goes to the day's chat and back
  (`Ctrl+3` in it did until 2026-12-05; now it closes the pane).
  One conversation per paper, never one per mark, kept as a note's
  (`agents/longhand/notes/<md5 of its path>.json`, `longhand-agent note
  --file X.pdf [--marks hN,…]`). The pane turns between the paper's
  **marks** and its **chat**:
  - the marks: first a row for **the whole paper**, picked when the room
    opens — `Enter` on it chats about the paper with nothing attached (a
    summary, its main ideas: found missing in use the same day, when the
    only way was `Tab`); a strip (`1` all, `2` highlights, `3` questions,
    the waiting ones first); rows in page order with their kind, page, words,
    note and whether a question waits or was answered; `↑↓` (or `j`/`k`)
    move and the PDF goes to the mark; `Enter` goes to the chat with it
    attached; `Space` keeps several to attach together; `Tab` the chat
    with nothing attached; `Ctrl+Enter` asks every waiting question in one
    message, answered one by one under their names; `Esc` closes;
  - the chat: `^` in the box attaches a mark (as `@` points at a block),
    Backspace in the empty box lets go of the last; `Esc` back to the
    marks. A question marked with `q` opens the chat with it attached and
    sends nothing: the words are typed, Enter asks.
  - A quote in an answer, “its exact words” (p. 12), is a link: opened, the
    PDF goes there and the words light a moment (`longhand-read find`;
    nothing kept). The agent is asked to quote that way.
  - What travels: the marks (kinds, days, the reader's notes) on the first
    message and again when they change; each mark attached with its page's
    text; the paper whole only when the agent asks to read it (whatever its
    folder: asking is the consent), up to 150 000 characters. A PDF in a
    private folder (`private` in the config, else `<notes>/Personal`) takes
    no marks and has no room; one with no words has none either.

- **Read today** (2026-11-15, plan.md item 15, step 3). Under the
  calendar's day and its deadlines in the sidebar, **READ** lists the papers
  marked that day — "Smith 2020 · 4 highlights, 1 question" — from the
  marks' own days in the reading notes (`longhand-read days`), computed:
  nothing is written into the day's note. `Tab` walks into it after the
  deadlines; `Enter` or a click opens the paper where it was left.
- **A task that links its paper.** `Alt+Enter` on a dashboard row follows
  the first link in its line, as in the note: `- [ ] read [[Smith
  2020.pdf]]` opens the paper where it was left. Found on the way: the
  vault's names, which links are resolved against, left PDFs out, so a
  wiki link to a PDF never resolved; and they were read once per opening,
  so a file added since was not found. PDFs are named now, a link that
  finds nothing reads the names again once, and so does a picture's name
  missed (once per name).

- **Dark pages** (2026-11-15, plan.md item 15, step 4). `i` draws a
  paper's pages in the theme's colours: white paper the sheet's ground (a
  breath towards the ink, so the page's edge shows), black ink the text,
  by lightness alone, so a figure's colours are kept and a photo is not a
  negative (`dark-page.frag`, compiled to `dark-page.frag.qsb` with `qsb`,
  which the Air does not have: compile it on xmg). Qt lays each page's
  picture on a white sheet, which takes the ground too. Off by default,
  kept per paper (`pdf-dark.json` in the state folder).

- **A paper's project** (2026-11-15, plan.md item 15, step 1's last
  part). On a paper's first mark its project is guessed when it is plain —
  the project of the line its link was followed from (`Alt+Enter` in the
  note or on a dashboard row), else the project whose documents hold it,
  else a project whose tag is a folder on its way — and kept in its reading
  note (`#tag` under the title), said a moment in the foot. Otherwise a
  small list asks, once: the projects, narrowing as a name or tag is typed,
  `↑↓` `Enter`, `Esc` for none. The note can name more by hand.

- **A scan read** (2026-11-15, plan.md item 15, step 5). A PDF with no
  words of its own says so in the foot and offers `r`: `longhand-read ocr`
  draws each page (pdftoppm, 300 dpi), reads it with tesseract into an
  invisible text layer, and lays the layers over the original pages in a
  copy (qpdf `--overlay`) kept in the state folder (`reading/ocr/`, by the
  scan's path, size and time) — the scan itself is never written. The foot
  says how far it is, page by page; read, the copy takes the scan's place:
  it looks the same, and its words are selected, found, marked, asked
  about and read whole by the agent as any paper's. Its languages are the
  config's `languages` that tesseract has (only English is installed on
  the Air and xmg: `tesseract-data-deu` for German). About four seconds a
  page on the Air.

- **The day's agent knows what is read** (2026-11-16). The day's chat (its
  first message) and the planner are told what the student is reading:
  each paper marked in the last seven days or with questions still waiting
  (none in a private folder), its project, the days it was marked on, and
  the questions no answer has come to in its own chat, with their words
  (`longhand-read reading`, from the reading notes and the papers'
  conversations). They are told not to answer those there, but to say so
  when a paper's project meets soon or its deadline nears and questions
  wait, and to propose time for them with the kinds they have.

- **A project's papers** (2026-11-16). Opening a project in the sidebar lists
  its papers (reading notes carrying its tag) between its documents and its
  sections, each with its marks and the questions still waiting; `↑↓`
  walk the three as one, `Enter` opens a paper where it was left. A
  project's PDF documents open in this reader too.

- **Acronyms, hovered** (2026-11-16, plan.md item 18, its first half). "Even
  though it was mentioned on page 1, by page 6 I will have forgotten it."
  `longhand-read acronyms` finds what a paper spells out, with no model, by
  the Schwartz–Hearst rule: "heart rate variability (HRV)" and "the WHO
  (World Health Organization)", a plural kept without its s (LLMs → LLM), a
  word broken across lines joined again, and a list of abbreviations (the
  short form alone, its long form beside it, as IEEE papers print them).
  Two checks of its own after a German paper fooled it: never a dot in the
  short form (initials), and every word of the long form, small words
  aside, starts with one of the short form's letters — but the last, which
  may trail ("skin conductance response frequency (SCR)"). An acronym the
  paper never spells out is listed too when written twice in running text,
  never a heading in capitals, a word also written small ("STRESS" in a
  running head), nor a name in the references. Every place each is written
  comes with it (in "CNN-based" only its letters), kept in the state folder
  (`reading/acronyms/`, by the file's size and time), so a paper is read
  once — about a tenth of a second.
  In the reader, the pointer resting on one shows a tip: the acronym, what
  it stands for, and its page; a click or `Enter` goes there, the words lit
  a moment, and the page's back key (`Ctrl+[`) returns to where it was read
  (said in the foot while it can). One the paper never spells out says so;
  a click or `Enter` asks the paper's chat what it stands for, as a guess —
  never by hovering, and never for a private PDF. `a` lists them all,
  narrowing as letters or words are typed (`↑↓ Enter Esc`), and while the
  list is open every acronym on the pages is underlined: the keyboard's way
  to them.

- **A question's answer, hovered** (2026-11-16, the student: "for every
  question I ask, can the same hover show the answer, and open the chat in
  that part of the conversation?"). The pointer resting on a question shows
  the first sentences of its answer (`Answers.js`: the paper's conversation
  keeps which marks each message pointed at, and the agent's turn after it
  is the answer; asked together, each question gets its own part, opened
  by its `h3:` line), and "N more answers after it" when the talk went on.
  Over the answer, faint, what was asked, in the words typed ("you asked:
  …"); waiting questions asked together were typed as their notes, so each
  shows its note, or nothing when the passage itself was the question.
  `Enter` opens the paper's chat at that exchange, lit a moment, held there
  rather than at the conversation's foot until a new message comes. A
  question not asked yet says so and `Enter` asks it (the chat with it
  attached, as `q` does); a highlight with a note shows the note, and
  `Enter` edits it; a highlight with none shows nothing. `Enter` does the
  same for the mark clicked, the keyboard's way; a click still picks a mark,
  to change or remove it. The marks list shows each answered question's
  first words under it. The paper's chat is now asked to begin every answer
  with one sentence that answers it on its own, since that sentence is what
  the tip shows. Nothing is written: the answers stay in the chat. Found on
  the way: a quote with parentheses in it, "(MOS)", closed its link early
  and spilled the rest into the answer; a link's parentheses are now
  written `%28 %29`.

- **Another paper, by @** (2026-11-19, the student, reading one paper and
  wanting to bring in one read the day before: "@ a different paper so I
  can mention it to the agent. Then, the agent knows what I am referring
  to and can use it to give me an answer"). In a paper's chat `@` offers
  the other papers (and notes) the agent may see, as the day's chat does
  (`conversation --files`, read again as each `@` begins), the open paper
  left out; `^` still attaches its own marks. The one picked is a chip
  beside them, removable (a click, Backspace in the empty box), and goes
  with the message (`note --refs`). It travels as the student has read it:
  its pages, its project, their marks with their notes (`paper_reading`,
  from `longhand-read state`), never its text unasked; the agent may ask to
  read it, under search's rules. A paper in a private folder is counted,
  not shown. The turn keeps what it pointed at, and the one conversation
  files it under both papers, so the other paper's own chat remembers it —
  unless the open paper's folder is kept from search, whose chat files
  nothing elsewhere. The agent quotes the other paper as “its exact words”
  (`path`, p. 12); that is one link, "(Moser 2026, p. 12)", which opens that
  paper with the words lit (`pquote:`, `PdfPane.flashAfter`). A note's own
  chat may point at papers too. Found on the way: the paper talked about,
  pointed at again, was counted as one that "cannot be shown" when its
  folder is not searched; it is left out before the rest are read.

- **The name stays in the sentence** (2026-11-19, the student, after
  `@Merk`: "the 'words' disappear and I have to type it again for my
  phrase to make sense"; then "if I press backspace on the name, the pill
  also disappears … so I can @ again and pick the correct one", among many
  Moser papers). A paper or a note picked by `@` — in any chat box: the
  day's, a note's, a paper's, the margin — leaves its name where the `@`
  was, in the accent as a link, and its chip above; the two are one
  (`ChatField`'s `mentions`, by `refKey`). Backspace right after the name
  (or after its space) takes the name and the chip and gives back the `@`
  as typed, the list open, so the right one is ↓ and Enter away; the
  chip's × takes the name out of the sentence; an edit inside the name
  leaves it words and lets the chip go, so the agent is never pointed at a
  paper the sentence no longer names. A block or a task stays a chip only:
  its head is a passage. The colour is the box's words drawn again as rich
  text over its own (made clear), only while a name is there. Found on the
  way: a letter typed in a paper's marks list was meant to go to the chat
  box but called an `insert` the box did not have.

- **Names, not file names** (2026-11-19, the student, at the `@` list,
  which said `paper · moser2023individual` and `note · 2026-10-28_moser`:
  "can we have the meaningful names instead of the file names in there?",
  and the same everywhere). One rule (`agent/names.py`): a paper named by
  its BibTeX key, as the thesis keeps them, is shown as the nearest .bib
  that has the key says — "Moser et al. 2023", its title beside it in the
  `@` list — nearest by the folders the two share, so a project's own
  bibliography wins over another project's; any other paper by its file's
  name, which filing already makes "Surname Year Title". A note is its
  first heading, a paper's reading notes "Moser et al. 2023 — reading
  notes", a private note (`agent: false`) its file's name, so nothing it
  says reaches the conversation's log. The same name in the `@` list and
  its chips, the turn's refs and the other chats, a paper's header, a
  quote of another paper ("(Moser et al. 2023, p. 4)"), a file the agent
  read, the day's READ list and the project's papers; the agent is told it
  beside the path. Files are never renamed. Turns said before keep the
  name they were said with.

- **The reader's widgets, audited** (2026-12-09):
  - **The foot keeps its words by need.** In a narrow pane the words a
    reader needs least go first: the "a" for acronyms, dark, fit, find,
    then the marks' count. The page number and a warning stay
    (`Layout.keepFrom`). A mark picked by a click has its pill, so the
    foot stays as it was; it used to give way to the mark's keys.
  - **Comment, not note.** What is written on a mark is a comment
    everywhere it is named. Its field is a box of up to six lines: Enter
    keeps it, Shift+Enter starts a line. A comment of several lines is
    written under its mark (a line starting with `>` or `#` gets a `\` so
    it stays text). The selection's pill offers highlight, question,
    comment and copy (`Ctrl+C`), each with its key.
  - **Zotero's marks say what they are at the mark.** The pointer on one
    shows its tip there, as a Longhand mark's does: its comment or its
    words, "marked in Zotero", read-only here. Before, it was a line in the
    header.
  - **Find and go to page say what they did not do.** One letter typed in
    find is "one more letter: two or more are looked for". A page that
    does not exist keeps the field open, "no page 40: pages 1 to 12".
  - **A double click selects a word, a triple click its line.** Qt's
    selection knows no words, so `longhand-read word` finds the one under
    the click (or its line) among the words it already reads, and the page
    selects from its start to its end, as a drag would. Punctuation round
    a word is left out. Not on a mark: a click there picks it.
  - **`T`, the contents.** The PDF's outline, as its own bookmarks list it,
    indented by depth, narrowing as words are typed; Enter goes to the
    heading and the back key returns. It is read the first time it is
    asked for (`Places.outline` over a `PdfBookmarkModel` made for the
    moment). A PDF with no outline says "this PDF lists no contents of its
    own".

**Not yet:** a two-column paper fitted one column at a time; a reading view
(its text reflowed in the page's own face).

Tests: `tests/page/run.py` 12h. Pele can't run in Qt's own JavaScript
engine (ES2022: `matchAll`, `replaceAll`, `\p{}`, `Intl`), so it needs
Node, and its npm package fetched once. No note in the vault has a diagram
yet.

## A project's page (built 2026-11-16)

A note the page shows that is not in the vault: P on a project gathers it
into `~/.local/state/longhand/pages/<tag>.md` (plan.md item 5) and opens it
read-only by its whole path (`Service.openFile` takes one). Its links are
the vault's, so they open where each thing is written. A page outside the
vault has no room and is not exported. Tests: `tests/test_projects.py`
(`project_page`), `tests/page/run.py` (the dtm project).

## Open, and documented as open

- **The middle ground.** `projects/`, `reference/` and `inbox/` are mixed
  authorship: the person's projects with agent-written handoffs. They fit
  neither "yours" nor "the agent's", so they are left out of the Files space
  for now. Deciding how they show is a decision of its own.
- **Tabs.** Following a link replaces the view. Several notes open at once,
  as tabs, is a later discussion.
- **A fuzzy switcher** across the notes root, if the tree's filter is not
  enough.
