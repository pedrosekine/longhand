# What's new in Longhand

Newest first, in the words of someone who uses it. The page shows the
section of the version you have once, after an update; a release's notes
on GitHub are its section here. The update card lays a section out
(tools/updates.py, `outline`), so each one is written in this shape:

    ## v0.8.0 — 2026-12-20

    One line that says what this version is about

    ### Highlights
    - **Two to four words.** What it does for you, in a sentence or two.
      Keys in backticks (`Ctrl+E`) are drawn as keys.

    ### New
    ### Keys
    ### Fixed
    - **…** …

The line under the heading is the card's headline. Highlights (three at
most) are what the card shows first; the rest wait under "All changes".
Each item starts with its point in bold: the card reads like a list of
those, and the sentence after it is there for whoever wants it. Leave out
a group with nothing in it.

## Unreleased

### New
- **Quick capture is a notepad by the side.** `Super+Alt+=` now slides
  today's note in from the bottom-right corner, at most 760 px tall, and
  dims nothing, so the paper you are reading stays in view. It holds the
  note alone: the sidebar, the chat or the dashboard asked for there
  (`Ctrl+1`, `Ctrl+3`, or "window" in its header) open Longhand's window
  instead. `Esc` slides it away.
- **Drag a task to another day on the board.** Pick a card up with the
  mouse and the days make room for it; the day under it says what the drop
  will do ("do tomorrow", "after it is due"). Letting go writes the new
  `⏳` day on the task's line and changes nothing else; Unplanned takes the
  day off. Inside a day the card stays where you put it. `Ctrl+Z` puts it
  back.

- **A task's card says what the agent asks about it.** Opening a task
  (`Enter`) shows the agent's question or proposal about it, whole, at the
  top of its conversation, with its recommended answer. The card's keys
  start on it, the board's keys: `Space` accepts, `Del` declines, `Tab`
  answers in your words. Each answer is also a word to click. The arrows
  go through the whole card as it is drawn: ↑ ↓ down its left side (what
  the agent asks, its cards in the chat, the chat box, and ↑ from the start
  of the box back up), ← → between that and the fields.
- **See what the agent asks without the board moving.** On the board, a ◇
  line or a card from the agent keeps its size while the keys or the mouse
  pass over it. `Alt+Enter` or a click shows it whole beside it, with its
  answers, until `Esc` or the keys move on. A document to file now says
  its own name first, then "◇ file it in hf? · PDF · 38 pages", and its
  peek shows its first page.

### Keys
- **Carry a task with Shift and the arrows.** On the board, `Shift+←` and
  `Shift+→` carry the task the cursor is on a day earlier or later, and
  `Shift+↑` and `Shift+↓` move it up and down its day. A run of presses
  while Shift is held is one `Ctrl+Z`.

## v0.9.0 — 2026-12-09

Find, replace and paste; your reading in Zotero; smoother by hand and by mouse

### Highlights
- **Find, replace, paste a picture.** `Ctrl+F` finds "Über" when you
  type "uber" and a citation by what it shows, and `Ctrl+Alt+F` replaces.
  A screenshot pasted or a picture dropped on the note is kept in your
  vault and put in the note.
- **Your reading in Zotero, your section in Overleaf.** What you mark on
  a PDF Zotero keeps is written into Zotero as one note on the paper, kept
  up to date. The export's `W` hands a section to Overleaf as a `.zip`.
- **Find your way faster.** `Ctrl+O` opened empty lists the notes you
  opened last, and `@` in it jumps to a heading of the note. A note in a
  tab reads and copies as a note, and the sidebar is as wide as you drag it.

### New
- **A note in a tab reads as a note.** Its links and citations are drawn
  as links and followed when clicked, its front matter and block ids are
  gone, and its words can be selected and copied.
- **A sidebar as wide as you like.** Drag its right edge; the width is
  kept for this screen, and a double click on the edge gives back the one
  it starts at.
- **Find your way in the keys sheet.** Where there is room its groups
  stand at its left to jump to, and `Tab` / `Shift+Tab` go to the next
  group and the one before. "3 moved" and "2 unbound" in its title find
  those rows when clicked, and "reset all" (or `Ctrl+Shift+R`) gives every
  key of the page back its own, asked first; `Ctrl+Z` undoes it.
- **The switcher remembers.** Opened empty it lists, under your projects,
  the notes and papers you opened last. `@` lists the note's headings to
  jump to one. `Ctrl+Shift+O` offers your last search again, selected, and
  "+N more" says when there were more than it shows. The theme, a new
  project and what's new are in it too.
- **A door to the switcher.** A faint ⌕ at the right of the note's header
  opens it, and its tip names the key; it gives way first when the header
  is narrow.
- **Your reading in Zotero.** What you mark on a PDF Zotero keeps is
  written into Zotero a moment later: one note on the paper with your
  highlights, questions and comments, kept up to date, and your project
  tags. The PDF's foot says "in Zotero ✓". A note you change or delete in
  Zotero is left alone. Settings → Notes turns it off.
- **Hand a section to Overleaf.** The export sheet's `W` now cycles PDF,
  Word and Overleaf: a `.zip` with the section as LaTeX, its citations as
  `\cite`, its references as a `.bib` and its pictures, ready to upload.
- **Every PDF of To get at once.** `Alt+A` in a project gets all the PDFs
  it can into Zotero, three at a time, nothing opened; those only your
  browser can reach wait for Enter.
- **Change your theme's colours in Settings.** On a theme of your own,
  `Ctrl+E` (or "change its colours") lists its colours by what they do:
  paper, ink, accent, links, what is late. Enter opens one into hue,
  saturation and lightness sliders and its hex; the page and the note
  beside change as you move them, and it says when a colour is too faint
  to read. On any other theme, `Ctrl+E` makes your own from it first.
- **Your own .bib counts.** A `.bib` in the project's folder lists its
  papers too, without Zotero; a PDF got for one is saved beside it, named
  by its key.
- **What to tidy in Zotero.** A project lists the papers Zotero has twice
  or without an author, year, title or DOI; `Alt+O` shows each in Zotero.
- **Ask about a Zotero PDF.** A paper Zotero keeps has its chat like one
  in your vault, and the agent may read the project's other Zotero PDFs
  when a question needs them. What you marked in Zotero's own reader shows
  on the page. Nothing is written to Zotero.
- **Add a paper by its DOI or a link.** `Alt+N` in a project opens a box
  to paste it into. It shows the paper it found and where it goes; Enter
  puts it in the project's Zotero collection, gets its PDF and opens it,
  each step ticked as it happens. A "Just added" list at the top of the
  project's papers keeps the week's additions.
- **Cite a paper in the sentence.** "Gero (1996) shows…": in the `@`
  list, Shift+Enter on a paper (or a click on its "in the text" chip)
  writes `@key`, drawn as the name with the year in brackets. Shift+F2
  on a citation, or its peek card, switches it between the two forms.
- **Cite the PDFs Zotero doesn't have.** A PDF in your vault is looked
  up by the DOI on its first page and given a citation key, shown in the
  PDF's foot (a click copies it) and offered by `@`. No DOI on it: click
  "give its DOI" in the foot and paste it.
- **Choose how updates reach you.** Settings → Updates, "How it
  updates": *Tell me* (the line under the date, as before), *Get it
  ready* (the new version downloads in the background, and updating is
  one restart with nothing to wait for) or *Install on quit* (it
  downloads, then installs when you quit Longhand; on Omarchy when you
  put the page away). What's new shows when you are back.
- **Keys for two more things.** `N` in a PDF opens its reading note,
  and `Alt+R` in the note opens a reply that is waiting. The check-in,
  autonomy and folders sheets' keys are in the keys sheet, and can be
  moved.
- **Tables move by cells.** While you write in a table, `Tab` and
  `Shift+Tab` go from cell to cell and `Enter` a row down. Past the last
  cell or row a new row is added, and `Enter` on an empty last row leaves
  the table.
- **Paste a screenshot.** `Ctrl+V` with a picture on the clipboard, or a
  picture dropped on the note, keeps it in your vault where Obsidian
  would (its attachments folder, else `attachments` beside the note) and
  puts it in the note on a line of its own.
- **Paste a link over words.** A web address pasted over words you
  selected makes them its link, `[words](address)`.
- **Right click for more.** The note's menu offers bold, italic, code and
  a link on words, and on a line its box, its date, private and undo, each
  with its key, and only what applies there. A right click on a box or a
  date gives tick, another date and clear the date.
- **Quit where Longhand is a program of its own.** On Windows and on a
  Linux desktop, Settings → Advanced → Quit ends Longhand; closing the
  window leaves it running, and stock GNOME shows no tray icon to quit
  from.
- **Two more words for the terminal.** `longhand --version` (or `-V`)
  says which Longhand this is, and `longhand doctor --summary` gives the
  short summary an install ends with.
- **The doctor checks your sign-ins.** It says whether Claude Code and
  opencode are signed in, beside Codex, and on a Linux desktop whether
  your terminal finds Longhand's commands.
- **Add a task from the dashboard.** `Q` writes a box into today's note,
  under the course you narrowed to. With nothing open, the dashboard says
  where tasks come from.
- **A week that got away, in one step.** `Alt+T` (`Ctrl+Alt+T` on a Mac)
  brings every task shown whose day has gone by to today, and one
  `Ctrl+Z` takes them all back. Today, tomorrow and next week are a click
  each under a date field.
- **The chat by mouse too.** An arrow sends; a failed answer can be tried
  again, put back in the box, or its whole error read and copied; "↓
  latest" brings you back down while an answer comes in; an answer or its
  code copies from under it.
- **The first note's welcome shows the marks.** `# ` a heading, `[]` a
  to-do, `@` a project, `[@` a paper, and the key to the dashboard where
  every to-do gathers.

### Keys
- **Both days of a task within reach.** On a pill that reads "do Tue · due
  Fri", a click on "do" sets the day to do it, and `Ctrl+D` in "due?"
  turns it into "do on?". A date lighting up as you type has a hint, and a
  click on it opens "due?" with it. `Ctrl+L` makes a numbered item a
  checkbox, and Hold Ctrl names it on a line that is not one yet.
- **Find and replace.** `Ctrl+Alt+F` opens a replace box under find:
  `Enter` replaces the match and goes on, `Ctrl+Alt+Enter` replaces every
  one. Either is one step to undo.
- **`Ctrl+Q` quits Longhand** on Windows and on a Linux desktop, as a
  program there quits.
- **`Enter` finds a moved notes folder.** When the page says your notes
  folder is not there, `Enter` opens Choose notes folder….
- **Rename or delete a theme of your own.** In Settings' themes, `F2`
  names it anew and `Del` deletes it, asked first; its folder goes to
  `themes-deleted`, beside your themes, never removed.
- **Every block at once in the export.** `A` puts every block in (with
  all in, all out), `R` goes back to the blocks as they were found, and
  `O`, or a click on where it goes, opens the folder.
- **On a Mac, `Cmd+W` closes the tab first.** With tabs open beside the
  note it closes the one shown; with none it puts the page away.
- **On a Mac, a project is `Ctrl+Opt` and its digit.** `Ctrl+1`…`9` are
  Mission Control's desktops.
- **Reset a key you found, on a Mac.** With words typed in the keys sheet,
  `Cmd+⌫` gives the row back its own key and `Cmd+Shift+⌫` clears it.
- **A PDF's contents.** `T` in a PDF lists its headings, as the PDF's
  own outline gives them, narrowing as you type; Enter goes there. A PDF
  with no outline says so.
- **A double click selects a word.** In a PDF, a double click selects the
  word under it, without its punctuation, and a triple click its line.
- **Reset and skip can be taken back.** The timer says what a reset or a
  skip did, and `u` (or a click) brings the session back, within two
  minutes; `pomo undo` does the same from a terminal.
- **Add another paper.** Once a paper is added, `Alt+N` empties the
  add-paper card for the next one.
- **`e` ticks in the deadlines popup, not `d`.** `d` is "due" on the
  dashboard's cards. Space and `Ctrl+L` tick there too, `s` hides, as the
  dashboard sets aside, and `m` opens the dashboard when "+N more" shows.
  A right click on the deadlines' bar icon opens the dashboard.
- **`Esc` stops a PDF being fetched** for Zotero, and the card's Stop
  does too, until Zotero has been asked or something added.
- **Space at the timer's idle time** starts the usual length, or what you
  typed, as Enter does.
- **To the latest answer, and copy it.** `Alt+End` in a chat goes to its
  foot; `Ctrl+Alt+C` copies the last answer.
- **Every kind back to ask me.** `R` twice in What the agent may do,
  where the levels now line up in columns.

### Fixed
- **Find, better.** It finds "Über" when you type "uber", and a citation
  by what it shows ("Gero 1996"). `Esc` closes find even after you
  clicked into the note. ↑ ↓ × beside the count for the mouse, and "in
  folded lines" takes you there.
- **Undo survives a link.** Following a link and coming back with
  `Ctrl+[` keeps what `Ctrl+Z` can undo, for the last eight notes, unless
  the note changed outside the page meanwhile.
- **Links stay links.** A click to peek no longer opens the link up into
  its long address behind the card, and `Ctrl+K` over several lines says
  a link is one line's words instead of writing broken brackets.
- **Smaller fixes in the note.** The first line of a note no longer draws
  2 px tall after a note whose first line began in bold. `↑` in the right
  click's menu reaches its last entry. Holding Ctrl no longer offers to
  chat about a private block, or with no model chosen.
- **The export says what it does.** It is "Export" wherever it is named
  (PDF, Word or Overleaf where there is room), its look is "plain" as in
  Settings, and its top line wraps on a narrow sheet.
- **`Alt+Enter` everywhere a list has it.** A `?` hit in the switcher
  opens in a tab at its line, as Enter lands on it here, and the files'
  filter box opens the row picked in a tab.
- **A save that did not land stays said.** With tabs open, "not saved
  yet" stays at the right of the tabs until the write lands, rather than
  passing where the tabs left no room.
- **Many tabs scroll.** Past the bar's width the tabs scroll, the one
  shown kept in view; at rest the bar names the key to the next tab.
- **Quieter edges.** The sidebar's lists keep their height wherever the
  keys are; a click in its find box keeps your letters, and ← or → no
  longer drops them; the date hidden under the tabs is no longer a place
  to click; one at a time, the chat's "the chat" goes to the middle, as
  its tip says.
- **Digit keys work on every layout.** A digit held with Ctrl, Alt or
  Super is read from where the key sits: on Windows `Ctrl+Alt+1` and
  `Ctrl+Alt+3` work with a German or French keyboard outside a box (in
  one, AltGr still types its character), and a French `Alt+6` reaches the
  sixth project again.
- **Settings boxes wait for Enter.** Walking the settings with ↑↓ passes
  the name, language and calendar boxes without typing into them or
  saving; Enter (or a click, or a paste) goes in, Enter keeps, Esc goes
  back as it was.
- **Trying a theme needs a rest.** The mouse crossing the themes no longer
  changes the page under it; resting on one a moment tries it, and "make
  your own" names the theme it copies.
- **No model chosen says where to choose one.** The chat's box, its
  empty pane and Enter open Settings on The agent → Model, and every
  pointer to Settings names its real place.
- **The board keeps what the agent asks about no day.** It waits in the
  rail, under From the agent, and `N` goes there.
- **The dashboard says it one way.** Keep and undo for what the agent
  did; the agent's mark and the lock say what they mean on hover; a task
  card's Project, Takes and a deadline's Due no longer look like buttons.
- **The weekly check-in can be clicked,** in a narrow window too, and
  its steps are numbered, with what −3 to +3 mean.
- **A paper with no marks yet** shows how to mark one, no longer pushed
  off the day's pane.
- **Writing on a new item no longer moves the page.** The first letter
  on a new bullet, checkbox, numbered line, quote or heading used to push
  every line below it down a little; an empty item is now as tall as a
  written one. Empty headings now do this too.
- **Typing stays quick in long notes.** A keystroke reads only the line
  it changed, and the page splits the note once a keystroke. On a
  1000-line note the page's work for each letter went from about 37 ms
  to 4, and with find open from about 100 ms to 7.
- **Long notes take half the memory.** A line makes only the marks it
  draws: a 1000-line note takes about 220 MB, not 450, and opens in
  about 0.4 s, not 1. Undo keeps what changed, not a copy of the note
  for every step, and a PDF zoomed far in no longer asks for pictures of
  hundreds of MB.
- **Long tables print whole.** A table longer than a page went on past
  the page's edge in the PDF, and its rows were lost. It now breaks across
  pages and repeats its header. A `---` rule shows on dark themes too.
- **Exports keep your pictures and links.** A standard Markdown image
  `![alt](picture.png)` goes into the PDF and the Overleaf `.zip`. A link
  whose words hold an `@` stays a link and is no longer read as a
  citation. Word and Overleaf work with an older pandoc installed. The
  export sheet names the file type you chose and shows the download while
  it fetches its tools.
- **`@key` citations draw at once.** A note citing a paper as `@key`
  shows "Gero (1996)" as soon as it opens, and citations in table cells
  read as the paper.
- **Your .bib is read right.** Indented entries, fields like
  `short-title`, escaped braces and accented names no longer garble
  papers.
- **Zotero, more careful.** A page's link to a local file is never
  fetched. A note in Zotero is no longer written twice, or locked as
  "changed", when only its tags fail. A note is no longer called deleted
  when Zotero only stopped answering. A paper Zotero keeps as a lone PDF
  says why it gets no note. `Alt+N` handles very large records, several
  papers waiting in Downloads are each picked up, and a download still in
  progress is no longer taken as the paper. An empty collection still
  offers "Add a paper".
- **Tabs behave.** Closing a paper's tab gives the chat back to the tabs.
  `Ctrl+Tab` no longer takes the keys while a sheet is over the page. A
  PDF opens where you left it, re-opening a note's tab no longer blanks
  it, and a long row of tabs fits the bar. Opening a note or PDF that
  already has a tab switches to that tab instead of opening it twice. On the Mac, the project keys
  for page, week, get all and add a paper work (`Ctrl+Alt+…`).
- **Themes.** Clearing a theme's paper colour no longer makes the theme
  disappear. Mid-light papers get dark words. A family's base face stays
  in the font list while you use one of its variants. Editing a theme's
  colours no longer reads every theme from disk on each move.
- **Updates.** On Windows an update says it worked only once it has,
  without a console window, and opens the page afterwards. A failed
  install puts the previous version back. Quitting during a download no
  longer leaves "Downloading in the background…" showing for half an
  hour.
- **Steadier windows.** On Omarchy the page window no longer opens blank
  on a cold start, and a stuck start no longer blocks every later one.
  On Windows and macOS a window hidden and shown quickly keeps its
  graphics, and a second launch no longer touches the running one's log.
- **Private stays private.** Making a note, a block or a day private
  now also stops what you and the agent said about it from reaching the
  model, and its day briefs with it. A private callout indented under a
  list item counts as private, and `Ctrl+P` unwraps it. The attachments
  of a day before the agent's horizon, or of a day marked private, are no
  longer searched. The agent's log of what it sent keeps a month.
- **Your words survive a write that fails.** A note that can't be written
  (made read-only, or held by a scanner on Windows) keeps your words in
  the page and is written again until it lands. Go to another note
  while it still can't, and its words are kept in a file in Longhand's
  state folder, which the page names. A note deleted outside Longhand no longer comes back as the
  template over the words you had. A change synced in while Longhand
  saves is taken in, not overwritten. Marks, comments and tags made just
  before leaving a paper are written, and a comment half typed comes back
  with its paper.
- **Typing.** Backspace, Delete and the arrows keep an emoji whole on a
  line with bold, a link or a citation. A letter from an input method
  replaces the lines selected, and what it is composing shows in the chat
  box. Type-to-find in the sidebar, the dashboard and a paper takes
  accented letters. On a French keyboard, the digit keys with `Ctrl` or
  `Alt` work without Shift.
- **Tabs, the rest of the way.** A page, heading or line opened for a
  paper or note that has a tab lands in that tab, days included. A note
  opened over a PDF goes to its tab. Back no longer gains empty steps.
- **On the Mac, the Mac's words.** Tips say Cmd+click, and What's new
  names each key as this computer has it.
- **Reading lists.** A project's papers list about ten times faster. A
  reading note saved in another encoding, a word with an odd space in a
  paper, or a paper whose PDF is only on your other laptop no longer
  drops papers from the lists; that paper opens in Zotero. Searching a
  PDF or writing to the agent with a word that starts with `-` works.
- **The timer.** Two timer commands at once no longer log a session
  twice. "8 feb at 17" is the 8th of February, skip just after a phase
  ends starts the next one, and a count-up paused in its first second is
  kept.
- **The agent.** A fallback model that fails too no longer keeps the
  agent off its own model for half an hour, and a brief that fails no
  longer fails your message. Accepting a card while another is answered
  no longer loses one of them.
- **Installing and updating.** On Windows a failed update starts
  Longhand again. Installing never replaces a program of your own in
  `~/.local/bin`. The menu entry works from a folder with a space in its
  name. `config.json` is readable by you alone, and on a Mac Longhand's
  socket is in a folder of your own. `longhand update` in a terminal
  waits for an update the app started. The release download is a quarter
  of the size.
- **Smaller fixes from before.** Ledgers written by several processes at
  once no longer lose entries. A paper's page can no longer make
  Longhand read a file of this computer. After `Ctrl+Z` on the board,
  Space ticks the box as its line is now. An archive asked about in the
  sidebar is let go when you leave, so a later Enter no longer archives
  the project. A task's card opens on the id just written on its line.
- **Private stays private, two more ways.** `Shift+Enter` under a private
  block's title stays inside the block, and `Delete` at the end of the
  line above a private block no longer takes its mark off. The lock beside
  the block says what it is under the mouse.
- **`@` finds more.** Accented names and several words find what you mean
  ("@müller", "@moser 2026"). A citation written in the sentence no longer
  opens the list again on itself, and a click on the second paper of
  `[@a; @b]` shows that paper.
- **Writing.** `Ctrl+B` at the end of a bold word says "bold off", since
  the stars it steps over are hidden; emphasis keys no longer write into
  code; `Enter` in code keeps the line's indentation; a table's column is
  as wide as its words, not a link's address.
- **A moved notes folder is asked for.** A notes folder moved or
  renamed now asks where it is, instead of pointing you to config.json;
  the doctor says the same.
- **Another notes folder takes effect at once.** Choosing one in
  Settings saves the open note to the old folder, then opens today's in
  the new one. Obsidian's daily notes are changed only for a folder that
  is Obsidian's.
- **A model program off your PATH works.** Claude Code installed in its
  own folder, found by the first run, is found by every run and by the
  doctor too.
- **First run, smoother.** A sign-in's address opens on a click and `C`
  copies it; a copied install line says "copied"; a program you install
  meanwhile is picked; the hint says what keys do when nothing is picked;
  the page's header, the update line and the held `Ctrl`'s keys wait
  until the last question is answered.
- **Leaving a sign-in stops it.** Leaving Settings' model question mid
  sign-in stops the sign-in, as `Esc` does.
- **What's new behaves.** A key that moves you elsewhere, like `Ctrl+2`
  or `Ctrl+,`, closes the card first. An update that did not start no
  longer shows ticked steps.
- **"Not now" means not now.** The update line's "not now" hides it
  until tomorrow or the next start; the card's Skip this version still
  skips it.
- **The tray's key warning leads somewhere.** Its line for a key Windows
  would not give opens the keys sheet, where the key is moved.
- **A Longhand that does not answer is said.** Starting Longhand while
  another hangs no longer waits in silence: it names the one that does
  not answer and how to end it, and from a terminal offers to start
  afresh.
- **Keys bound on Linux desktops work.** The install's how-to names
  `~/.local/bin/longhand` by its full path, which a key finds whatever
  the session's PATH.
- **The PDF's foot fits a narrow pane.** It drops the words you need
  least first, and stays as it was while a mark is picked.
- **Comments in a PDF.** What you write on a mark is called a comment
  everywhere, in a box of up to six lines. The selection's pill offers
  comment and copy beside highlight and question.
- **Zotero's marks show their tip at the mark,** as Longhand's do, not in
  the header.
- **Find and go to page say why.** One letter in find asks for one more,
  and a page that does not exist says the pages there are.
- **Home in a paper's marks** goes to the paper as a whole, the first row.
- **The peek scrolls with the wheel** and stops at its end, and for a
  paper only in Zotero it says "show in Zotero", not "open here".
- **The Zotero and add-paper cards fit the window** and scroll, and their
  hints show.
- **The timer's time field** shows a blinking caret while it takes
  minutes.
- **"… brings it back" in the deadlines popup** is a click as well as
  `Ctrl+Z`.
## v0.8.0 — 2026-12-07

Your Zotero library in your notes: read, cite and hand in

### Highlights
- **Your Zotero papers in your projects.** A project shows the papers of
  the Zotero collection named like it on its Shelf, by what you can do
  with them: read here, a PDF to get, or a reference. `Enter` on one with
  no PDF gets it, from where it was saved or a free copy found by its
  DOI, and puts it in Zotero.
- **Cite as you write, hand in with a bibliography.** Type `[@` in a note
  and pick a paper; the citation reads as it will print. Export
  (`Ctrl+Shift+E`) sets every citation in the project's style with a
  list of the papers cited, as a PDF with nothing to install first, or as
  Word (`w`).
- **Papers and notes in tabs.** `Alt+Enter` on a citation or a link peeks
  at it in a card under the line; again, it opens in a tab beside your
  note. `Ctrl+Tab` goes between tabs, `Esc` back to the note, `Ctrl+W`
  closes one.

### New
- **Your Zotero library in your projects.** A project shows the papers of
  the Zotero collection named like it (or those its file names on a
  `- Zotero:` line) on its Shelf. Highlights, questions and comments on
  them go to a reading note in your notes, with the paper's citation key.
  Settings → Notes → Zotero says what it found.
- **Every paper of the collection, by what you can do with it.** The
  project says how many papers it has, how many you can read here, how
  many have a PDF to get and how many are references, with a bar. Papers
  with no PDF here fold apart into To get and References, a paper Zotero
  has twice is shown once, and picking one shows its card: what it has,
  where it came from, and buttons for the next step.
- **Get a missing PDF with Enter.** Longhand fetches it from where it was
  saved, else a free copy found by its DOI (OpenAlex, Europe PMC), else
  the publisher (on your university's VPN too), checks it is the right
  paper, adds it to the paper in Zotero and opens it. Zotero asks you
  once to allow it. When the site wants you to sign in, it opens in your
  browser and the PDF you download is taken from Downloads.
- **Cite as you write.** Type `[@` in a note and your Zotero papers are
  listed under the line, the note's project's first; type a name, a year
  or a word of the title to narrow it. `Enter` writes `[@key]`, `Tab`
  writes `[@key, p. ]` for the page. A citation reads as the paper will
  print it, (Eckert and Clarkson 2003, p. 12), in its own colour, and its
  reference shows when the mouse is over it; a key no paper has shows
  faint. A paper's key never changes once given, even when Zotero gets a
  paper with the same author and year.
- **One `@` for everything.** `@` in a note lists your projects, then
  papers, then notes by that name. `Enter` writes a project's `#tag`, a
  paper's `[@key]` or a note's `[[link]]`; `Tab` on a paper adds the page.
- **`@` finds the right thing first.** What this note already cites or
  links, its project's papers and what you picked lately come to the top,
  each row saying why ("cited above", "in #thesis", "used 2h ago"); `@`
  alone offers just those. Letters in order are enough: `@gero96`.
- **A bibliography on export.** An exported section has its citations set
  in a citation style, with a list of the papers it cites under its own
  References heading, else at the end. The style is the project's
  `- Style:` line, else APA 7th; any style in Zotero's styles folder
  works. It works with Zotero closed. The export sheet says how many
  citations and papers it set, and which keys it could not find.
- **Export to Word.** `w` in the export sheet writes a .docx, its
  citations set, for whoever edits in Word.
- **PDFs without TeX.** PDF export now uses Typst: no TeX install to
  make. Longhand fetches Typst and pandoc the first time you export,
  checks them, and keeps them.
- **Peek.** `Alt+Enter` or a click on a citation or a `[[link]]` opens a
  card under the line: a paper's first page, authors, year, its projects
  and whether its PDF is here; a note's first lines. `Enter` opens it,
  `Esc` (or typing) closes the card.
- **Tabs beside the note.** A paper or a note opened beside your note is
  a tab. The agent's pane follows the tab you are on, and a paper's tab
  opens its chat on your marks. A note in a tab can be written in: `Enter`
  swaps it with the note in the middle. Drag the edge between them to
  size them.
- **Open anything in a tab.** `Alt+Enter`, `Ctrl+click` or a middle click
  on a row of the sidebar's lists, the calendar, the files or the
  switcher opens it in a tab and keeps your note; `Enter` still opens it
  here.
- **The way back, shown.** After you follow a link, the header starts
  with where Back goes (`Ctrl+[`); hovering it lists the places before.
  A tab you closed comes back with Back too.
- **A link to a paper's reading note reads as the paper.** A `[[link]]`
  to it is drawn as a citation to the paper is.
- **Archive a project.** Old work leaves the sidebar's list, its `Alt`
  number, `#` and `@`, and the agent's day, and waits under "Archived" at
  the end of the list, still opened, searched and cited as before. It asks
  first and says what leaves the dashboard; `Ctrl+Z` takes it back. With
  the mouse: Archive `Del` on a hovered row, Keep `Esc` / Archive `Enter`
  on the question, Undo `Ctrl+Z` beside the ARCHIVED heading, and Restore
  `Del` on an archived one.
- **Quiet projects.** A project with nothing written under it for 60 days
  and nothing ahead says so on its row. It is never archived for you.
- **An update card.** What's new opens on the version's headline and up
  to three highlights, the rest under "All changes" (`Tab`). Update now,
  Later and Skip this version are buttons that show their keys. Once you
  update, the card stays and says where it is: what you typed saved,
  getting the new version, installing, opening again. If it stops, it
  says why, with its log and Try again.
- **Recent versions in Settings.** Settings → Updates shows where your
  Longhand stands on a card of its own, with Update now when a newer one
  is out, and the recent versions a line each; each opens what was new in
  it. `←` and `→` in What's new go to the version before and after.

### Keys
- **`Alt+Enter` on a citation or a link** peeks at it; again, it opens in
  a tab. `Alt+Shift+Enter` opens it in a tab straight away.
- **`Ctrl+Tab` and `Ctrl+Shift+Tab`** go to the next tab and the one
  before. In a tab, `Esc` goes back to the note and keeps the tab;
  `Ctrl+W` closes it.
- **`F2` on a citation** writes it out to edit, the cursor in it (an
  `Alt` click too). Otherwise a citation is one piece: the cursor steps
  over it.
- **`c` in a PDF comments,** in place of `n`: on the words selected (kept
  as a highlight), else on the mark clicked or the last one made. The
  comment is kept under its quote in the reading note, and never sent to
  the agent to answer.
- **`Del` on a project archives it,** asking first; on an archived one it
  brings it back.
- `Alt+O` on a Zotero paper in a project shows it in Zotero; `Alt+C`
  copies its citation, `[@key]`; `Alt+B` opens the article's page in your
  browser and takes the PDF from Downloads; `Alt+G` searches Google
  Scholar for it; `Alt+T` and `Alt+D` copy its title and DOI.

### Fixed
- **Every empty line is one line.** Each `Enter` and `Backspace` on blank
  lines moves the cursor by the same step, typing on an empty line moves
  nothing below, blank lines above a heading show, and the arrows stop on
  blank lines.
- **Code and tables read better.** Lines of code and frontmatter get a
  little air, and a table's header no longer wraps a short word onto two
  lines.
- **The right mark under the pointer.** In a PDF, hovering a question
  right after making a highlight showed the highlight, and `Enter` opened
  the wrong mark.
- **Renaming a task in its card** (`Ctrl+E`) writes over the title where
  it stands, in its size, with no box around it and nothing selected;
  the line under it no longer runs into the words.

## v0.7.0 — 2026-12-05

Themes your way, and an Esc that just closes

### Highlights
- **A theme for the page alone.** On Omarchy, follow Omarchy's theme as
  before (still the default), or keep Longhand's own, any Omarchy theme or
  one of your own for Longhand alone, each shown on the page as you reach
  it. Your desktop, the bar and the launcher icon go on following Omarchy.
- **One Esc closes the sidebar.** Wherever you are in it: inside a
  project, on a list, or on the calendar. `←` and Backspace go back inside
  it instead. It could take three or four presses before.
- **Swipe to switch Time and Files.** Sideways over the sidebar, with two
  fingers on a touchpad or a mouse's side wheel (the thumb wheel on an MX
  Master).

### New
- **Your own theme.** `Ctrl+E` in the theme list copies the one picked
  into your themes folder, each colour said what it colours, opened to
  edit. On Omarchy the page shows each save at once.
- **Appearance in Settings.** The theme, the text size and the writing
  and code fonts have a section of their own, out of General.
- **"System" font.** At the top of both font lists, following your
  desktop's font as it changes: Omarchy's, San Francisco on a Mac, Segoe
  UI on Windows, your desktop's on GNOME or KDE.
- **PDFs in your theme.** A PDF exported in "your theme" is in the theme
  the page is in.

### Keys
- **`Ctrl+1` and `Ctrl+3` toggle.** Pressed in the sidebar or the agent's
  pane, they close it.
- **`Ctrl+Alt+1` and `Ctrl+Alt+3` switch.** The sidebar between Time and
  Files; the agent's pane between the day's chat and the one for what
  you're on.
- **Esc in a block's chat.** Closes the agent's pane, instead of going
  back to the day's chat first.

### Fixed
- **Font lists, one row per family.** A Nerd Font's Mono, Propo and NF
  faces, a family's weights and widths, and Noto's scripts sit under one
  name, with a faint +N. A face's own word ("propo") still finds it alone.
- **Secrets with gitleaks 8.22 to 8.26.** A secret on the first line of
  what the agent searched could be sent to it, and a harmless passage held
  back in its place. Longhand now matches each secret to the passage that
  holds it, on any version, and leaves no file named `-` behind.

## v0.6.0 — 2026-12-05

Tasks in @, F to highlight, and a lighter page

- `@` in a paper's or a note's chat offers your tasks too, of any day,
  beside papers and notes, so you can ask about a paper with the task it
  is for in the same message. Tasks already done are left out.
- In a PDF, `F` highlights (`M` still does): with `Q` beside it, marking
  and asking both sit under the left hand.
- Asked in a task's card to file a paper and attach it, the agent now
  links it to the task itself, without asking first. Links it makes show
  in the card under Links, marked ◇; `Del` takes one off. They are kept
  with the task, never written into your note.
- A document taken off a task's card comes back with `Ctrl+Z`.
- The page starts lighter and opens sooner: its sheets, side panes and
  the PDF pane are made the first time you open them, not all at start.
- On Omarchy the page runs in a process of its own, no longer inside
  Omarchy's shell, so restarting the shell leaves it alone.
- On a Mac and on Windows, Longhand gives back the memory its page's
  window drew with (about 40–65 MB on a Mac; on Windows about 64 MB of
  graphics memory and 75 MB more) once the page has been put away for two
  minutes, and makes it again when the page comes back, a few hundredths
  of a second later at most. A page called back within the two minutes is
  kept as it was.
- On Windows, what goes wrong inside the page (a warning, an error on
  every redraw) is now written to Longhand's `host.log` too, a few times
  each, where before it went nowhere.
- On Omarchy the page opens at once the first time after you log in, too:
  it is made ready in the background a little after the desktop starts,
  instead of on your first open (which took about two seconds). It holds
  about 100 MB from then, as it did after your first open anyway.
  `"prewarm": false` in `config.json` leaves it to the first open.
- `L` in a task's card links a note or a PDF picked by its name again;
  only web addresses worked.
- A paper filed into a project's own folder shows once in its files, not
  twice.
- Shift+Enter, Del and Tab work in the day pane and the sidebar on every
  keyboard: a lone Shift or Ctrl press no longer gets in their way.
- A box is never ticked twice by a quick second press, Enter on an empty
  margin no longer sends the day's draft, numbered lists start again
  after a heading or a quote, and an update check that fails now says
  so. After an update skipping versions, "what's new" shows all of them.
- The check-in line in Settings no longer fails before your first week is
  kept.

## v0.5.0 — 2026-12-03

Tasks open as cards, and the board reads in time

- A task opens as a card: Enter on a task in the dashboard shows it in a
  window of its own over the page, with when it is due, the day you mean
  to do it, its priority, its project, what your note says under it, and
  its chat. `T`, `P` and `D` change the day, the priority and the due
  date; `N` writes a line under it, into your note; `Tab` goes into the
  chat; Esc leaves. Today's chat stays in its pane.
- Links and documents in a task's card. The links on a task's line and
  under it show in its card; `L` links a note or a paper by its name. In
  a card's chat the agent can make documents for the task (a template, a
  checklist, a draft): they stay in the agent's folder, show in the card,
  and every version is kept, so `←` `→` look back and `R` goes back.
  An open document reads as a file, drawn as your notes are: select its
  words and copy them, or `Ctrl+C` with nothing selected for the whole.
  Tasks that differ only by a number ("Diary 3") share what is made for
  the series.
- From today's chat to a task's card: with a task attached to what you
  are writing, `Ctrl+Enter` opens its card and sends your words there.
- Many tasks at once from the chat: "bring all my ÖH tasks to today" now
  gets a card for each one, also for tasks with no date or priority, and
  for more than five. `Shift+Enter` on one of the cards accepts them all
  (`Shift+Del` declines them all), and `Ctrl+Z` takes them all back.
- On the board beside today's chat, a card shows what it would do before
  you accept it: while the keys or the mouse are on a card, the task
  stands dashed on the day it would get, where it will be; on "accept
  all", every one of them. Accepting makes it solid, and nothing else
  moves. Tasks of the same day now keep the order you wrote them in
  (they changed places at every change), and the faint lines that
  flashed down the day columns are gone.
- The board reads left to right in time. Tasks with no day are
  "Unplanned", at the left; tasks past the week have a column after the
  last day, named by it ("After Tue 8"), not "Later" in the same place
  as the tasks with no day, next to Today. The week's bands say the same.
- `U` goes to the unplanned tasks and `A` to the ones after the week, in
  the week and on the board; the same key again takes you back.
- Unplanned, beside a pane: on the board it folds to a tab at the edge
  while a chat is open; click it, or press `U`, to show it there (from a
  card of today's chat too), and again to fold it. The task the card you
  are on is about is lit there.
- Each pane has a door in the top line, over a note and on the
  dashboard: the sidebar's at the left end, the agent's at the right, a
  small window whose side fills while that pane is open. A click opens or
  closes it. Unplanned, folded on the board, shows the same door.
- The seal at the centre of the top line goes to the dashboard, and on
  the dashboard, where it stands in the same place, back to your note; it
  turns a little as the page changes under it. The agent's pane opens
  from its door at the right end.
- The dashboard's head has two lines, as a note's does: its name, the
  seal and what the agent asks on the first, the views, ⌕ and your
  courses on the second, all on one line (the courses sat higher than the
  views, and ⌕ lower).
- The header no longer says "chat" beside "private": `Ctrl+Enter` on a
  block, or "Chat about this block" in the right-click menu, attaches it
  to the chat. A note from Files says "chat about this note" whole, or
  nothing when there is no room.
- The chat's width says what you are doing: an open book and "reading",
  two speech bubbles and "discussing", in place of a small window that
  looked like the agent's door. Point at it and a dashed line shows where
  the edge would go; a click, or `Alt+Z`, puts it there.
- The board opens on today, its first task lit. With a question from the
  agent at the end of the list it opened days ahead, with nothing lit.
- Accepting a card in today's chat no longer takes the keys away from the
  chat when its task is in the note open behind the dashboard.
- On the board, what the agent proposes about a task ("do today?") is a
  line inside the task's card, not a card of its own that looked like
  another task. `↓` from the task goes onto it, `Space` accepts and `Del`
  declines, as before; with the mouse, its accept and decline show when
  you point at it.
- Ticking or dropping a task leaves the cursor where it was, on the next
  task, wherever the done one goes. On the board, a task with no day done
  from "Unplanned" moved into Today and the cursor went with it, a column
  away.
- A task you tick is done everywhere it shows, at once: its row, its
  card, the week, the sidebar and its line in the note it was written in.
  Ticking a task with a deadline while its card was open left the card
  saying open for about a minute, and a step ticked on its own row stayed
  open in its parent's card.
- Nothing runs under a scroll bar any more: cards, rows and highlights
  stop short of it, on the board, in the chats, the sidebar, the
  switcher, the lists in Settings, a task's card and a paper's find and
  acronym lists. A paper's bar sits beside the page instead of on it.
- A file the sync set aside (`….sync-conflict-….md`) no longer shows as a
  second project of the same name.

## v0.4.0 — 2026-12-01

One chat with the agent

- One chat with the agent. It is today's, whatever the middle shows:
  another day's note, a note from Files, the dashboard. Only a paper and
  a task's space keep a chat of their own, shown while you are in them,
  never in this one.
- What a message is about is a chip above the box. `Ctrl+Enter` on a
  block, `Alt+→` at the note's edge, or "chat" in the header attaches the
  block, and nothing is sent until you write. A block with a sign for the
  agent (a box, a date, a question) is still sent as before, its answer
  beside it in the margin.
- After an hour without a word the chat opens clean, under a line with
  the time. What you said earlier is just above it, a scroll up; the
  agent still knows it.
- A note from Files goes as a chip too: by itself when the agent may see
  its folder anyway, or with "chat about this note" in its header.
- A private note has no chat and cannot be mentioned. A daily note from
  before the agent's horizon is attached only when you attach it, and
  Settings → what the agent may search can say never.
- Typing a line's marker at its start makes it that kind: `## ` on a
  heading makes it a smaller one, `# ` turns a box or a bullet into a
  heading, without taking the old marker off first.
- The week, the board and a task's space are steadier at their edges.

## v0.3.0 — 2026-12-01

The dashboard is your week

- The dashboard is your week. Today, the days after it and the weekend
  each have a band, every task one line, so the whole week fits on one
  screen; what has no day yet and what comes later wait below it. `b`
  shows it as a board, a column a day (← → between days, ↑ ↓ within
  one); `w` brings the week back. The "day" and "kind" orders are gone:
  the week and its "later" band cover them.
- The top of the dashboard is one quiet line: the week's dates, week and
  board, search, your courses, and ◇ with what the agent has for you.
  The counts and the check-in sentence left it; the check-in waits at
  the bottom, where there is room, beside a few keys and `?`.
- The line at the bottom says where the task you are on was written.
- Enter on a task opens it: its own space beside the dashboard, with its
  course and dates, what your note says under it, and its conversation
  with the agent. To go to its line in the note, `Shift+Enter`.
- A task you open keeps its conversation when you reword it. Longhand
  writes a short id at the end of its line (`^t` and six letters or
  digits), hidden in Longhand as a deadline's is, and finds the task by
  it from then on. Only tasks you open get one.

## v0.2.3 — 2026-12-01

A wider page, and what's new in every version you missed

- The page is wider: a line holds 80 characters, not 72. Its scroll bar
  is at the window's edge, not against the words, and the wheel scrolls
  the note from the empty space beside it too.
- Settings → Theme shows a note in the theme you are on, beside the list:
  its headings, ticks, links, a late date and a private block, at the
  size you read them. Tab shows it in the theme's other mode, light or
  dark, without changing your system's.
- Backspace at the start of the chat box lets go of the last chip: in an
  empty box at once, with words after the cursor on the second press
  (the first marks it). It is in the keys sheet too.
- The line under the chat box says less as you learn it: each key is
  named until you have used it three times, then only "keys" is left,
  the way to all of them.
- A few versions behind, "what's new" shows what is new in each one you
  are missing, newest first, not only the newest's.
- "Look now" that finds a newer version shows that version's notes and
  the update, instead of the notes of the one you already have.
- A long hint under the mouse wraps instead of running off the window.
- In a note's own chat, Backspace no longer lets go of a chip that is not
  shown.

## v0.2.2 — 2026-11-30

Settings is a page of its own

- Settings is a page of its own. It takes the whole window (the sidebar
  steps aside and comes back as it was), its settings in sections on the
  left: General, Notes, Calendars, The agent, Keys, Updates, Advanced.
  Each setting is a line with its switch, choices or button beside it,
  and a find box (Ctrl+F or /) looks through all of them at once.
- New in Settings, where a file had to be edited before: the day your
  weeks start on, the text size, the font you write in and the one for
  code (picked from the fonts on your computer, each shown in its own
  face), papers filed from a folder of your choosing, your name, look and
  folder for exported PDFs, how hard the agent thinks, a second model for
  when the first cannot answer, the languages you write in, and whether
  the agent's proposals are shared between your computers.
- The model's, the notebook's and the other settings that open a list of
  their own now open beside the sections, so another one is a click away.
- Switching a folder the agent may search, or what it may do, twice in a
  row no longer sometimes flips it back.

## v0.2.1 — 2026-11-30

Deadlines that agree on every computer

- Deadlines reach a computer set up afresh. One with no deadlines of its
  own yet never took in the other computers' (the notes came, the
  deadlines did not); now it takes them all in the first time Longhand
  opens on it.
- A Longhand left open picks up what you did on another computer when
  you come back to its window, and every few minutes while it shows, not
  only when you open a note.
- A deadline whose note has not reached this computer yet waits for it,
  instead of being cancelled on every computer.
- Several rarer ways for computers to disagree about a deadline are
  closed: a grade or tick given on one computer undone by another, two
  deadlines with the same name in two courses taken for one, and a
  computer set up again under its old name mixing its deadlines with its
  old self's.

## v0.2.0 — 2026-11-29

Themes everywhere, and word of a new version

- Themes on macOS, Windows and Linux desktops: Settings → Theme. Each one
  is shown on the page as you reach it in the list, and follows your
  system's light and dark. Longhand's own, warm paper and ink, is the new
  default; your system's colours are still there as "System", beside
  Catppuccin, Rosé Pine, Gruvbox, Tokyo Night, Everforest, Kanagawa and
  Nord. On Omarchy the page keeps following Omarchy's theme.
- The first-run questions have buttons: Back, Not now, Continue, Try
  again, each with its key on it, so they work with the mouse as well as
  the keys.
- Only one Longhand runs at a time. Installing on a Mac could leave two,
  with two windows and two icons in the menu bar; starting it again now
  brings up the one already running.
- Longhand tells you when a new version is out: one quiet line under the
  date, "Longhand v… is out · what's new · update". "What's new" shows the
  release's notes before you update; "update" updates from the page (or
  the menu bar or tray: "Update to v…"), and Longhand opens again after.
- To know, Longhand asks GitHub for its newest release once a day: one
  request, with nothing about you or your notes in it. Settings → Updates
  turns it off; "look now" (or Check for Updates… in the menu) still asks
  when you do.
- After an update, what is new in it, once.
- Which Longhand you have: Settings → Updates, About Longhand in the menu,
  or `longhand version` in a terminal.
- Coming from v0.1.0, run `longhand update` once in a terminal; from this
  version on, Longhand tells you itself.

## v0.1.0 — 2026-11-29

The first release.

- A blank page for the day, a key away: on macOS and Windows a window and
  a menu bar (or tray) icon, on Linux desktops the same, on Omarchy inside
  the shell. Plain Markdown in a folder of yours; an Obsidian vault reads
  the same files.
- One line installs it, and the page asks the rest the first time it
  opens: where your notes are, and which model answers (or none).
- Deadlines and tasks live in the notes: `- [ ] essay #course due fri
  17:00` becomes a deadline, still plain text. The dashboard (Ctrl+T)
  gathers every open one, by day, kind or course.
- An agent when you call it (Ctrl+Enter), answering in the margin, never
  in your text. It sees only what you send it; a private block or day is
  never sent.
- Your projects and the month in the sidebar, PDFs read and marked beside
  the note, a note exported as a PDF.
- A focus timer and the next deadline in the bar, the menu bar or the
  tray.
- Keyboard first: every key is listed (Ctrl+/) and can be moved.
- `longhand update` and `longhand uninstall` on every system.
