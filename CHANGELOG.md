# What's new in Longhand

Newest first, a few lines a version, in the words of someone who uses it.
The page shows the section of the version you have once, the first time
it opens after an update; a release's notes on GitHub are its section here.

## Unreleased

## v0.2.1 — 2026-11-30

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
