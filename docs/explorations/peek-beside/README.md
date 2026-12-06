# Peek, beside and back

_Asked 2026-12-06 (Pedro): clicking a citation or a link swapped the note
out for the paper or note it named, with no way to look first; there was
no way to open something beside the note; and Back (`Ctrl+[`,
`Ctrl+Alt+←`) was nowhere on screen, while `Alt+←` alone moves between
panes. Designed together on a canvas
(https://claude.ai/artifact/6w7N8bmCKw4onGVdRUzqBv); Pedro picked 1A + 2A + 3A
and asked for a prototype._

## 1A · Peek: a click asks first

A click or `Alt+Enter` on a citation or a `[[note]]` link opens a card
under its line: for a paper its title, authors, year, venue, projects,
whether its PDF is here, how often this note cites it, and its first page;
for a note its first lines. Its buttons say their keys:

| Key | In the card |
|---|---|
| `Enter`, `Alt+Enter` | open it here, in the note's place (Back returns) |
| `Shift+Enter`, `Alt+Shift+Enter` | open it beside the note |
| `↑` `↓` | scroll a note's lines |
| `Esc` | close it; typing on closes it too |

`Alt+Enter` twice, or `Ctrl` and a click, still opens straight away.
`Alt+Shift+Enter` in the note opens beside with no card. A web address and
a heading of this note open as before.

![a paper's card](1-peek-paper.png) ![a note's card](2-peek-note.png)

## 2A · Beside: a second sheet in the middle

What is opened beside stands in a sheet to the note's right, the two
centred together in the room the side panes leave. It is a pane while it is
open: sidebar · note · beside · agent's pane. `Alt+←` / `Alt+→` move the
keys into it and out; `Esc` in it closes it and gives the keys back to the
note; `Alt+Enter` (or "open here") puts it in the note's place. A line under
its head is lit while the keys are in it. Too narrow for both, the one with
the keys shows. Opening or closing it is not a step for Back.

A paper beside is the reader itself (`PdfPane` with `beside`). A note beside
is shown to read in the prototype (one editor is the note's).

![a note beside](3-beside-note.png) ![a paper beside, the keys in it](4-beside-paper-keys.png)

## 3A · Back, said

After a jump, the header's line starts with a chip, "‹ where Back goes" and
its key; a click goes back, hovering lists the places before it and the way
on again. The first three jumps of a run also say "`Ctrl+[` goes back to …"
in the status line. The keys did not change: `Ctrl+[` (Notion's, Craft's),
`Ctrl+Alt+←` (Obsidian's: `Alt+←` moves to a pane, add `Ctrl` to move back
in time), and the mouse's back button.

![the way back in the header](5-back-chip.png)

## Not in the prototype

- Asking the agent about a paper from its card (the canvas's `Ctrl+Enter`).
- A paper's abstract and your marks on its card: the library has no
  abstracts yet.
- Writing in a note beside; links followed inside it; a Back of its own.
- The agent's pane following the sheet beside (it follows the note).
- The `@` list's own peek (1C).

The live page test's `peek` pass drives all of it
(`tests/page/run.py --only peek --shots DIR`).
