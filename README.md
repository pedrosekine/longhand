# Longhand

You write the day by hand, in your own words, and it stays yours. Longhand is
a daily page for macOS, Windows and Linux: a blank sheet a key away, where you
drive and own your threads (the courses, projects and questions you carry
from day to day). On [Omarchy](https://omarchy.org) it lives inside the
shell; elsewhere it is a window and a menu bar or tray icon of its own. An agent is there when you call it, to lend help and
power: it reads only what you send it and answers in the margin, never in
your text. Deadlines, tasks and focus sessions live in the same notes, so a
course's work is found by the course and not by the day it was written.

Keyboard-first, plain markdown underneath (your Obsidian vault reads the same
files), and private by construction: the agent sees only what local code
assembled for it, every payload is logged before it is sent, and it only runs
when you ask.

## What is in it

| Part | What it does |
|------|--------------|
| **The page** (`plugin-page/`) | Today's note as a full-screen overlay or a window, drawn in the Omarchy theme or another kept for Longhand alone, or off Omarchy in a theme picked in Settings ([`themes/`](themes/README.md)): headings, checkboxes, emphasis, private callouts. Month calendar and your projects in a sidebar. |
| **The agent** (`agent/longhand-agent`) | `Ctrl+Enter` sends the block you are in; the reply and the conversation appear beside it. Tool-less, sandboxed opencode, with a cost ledger. |
| **Deadlines in the notes** | Write `- [ ] essay draft #course due fri 17:00` and the line becomes a deadline, still readable in Obsidian. |
| **The dashboard** (`Ctrl+2`) | Every open task and deadline across all your notes, laid out as the next seven days: the week (`w`, a band a day) or the board (`b`, a column a day), each task on the day you work on it, else its deadline; or by course. |
| **Bar widgets** (`plugin/`, `plugin-deadline/`) | A Pomodoro countdown and the next deadline, with popups. |
| **`pomo`** (`cli/pomo`) | The timer and deadline store behind it all, scriptable from a terminal or Hyprland bindings. |

Status: in daily use by its author through the semester; installable by
others with one line, and the page asks the rest the first time it opens
(`docs/install.md`: what is built, and what is next: downloads). Design notes in `docs/diary.md`, the build log in `docs/plan.md`.

Logo placement, exports, and theme integration: read the
[logo source of truth](docs/brand/README.md). It identifies the active A2 seal,
canonical assets, and historical studies.

## Install

**macOS and Linux** (Omarchy, and other desktops), in a terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/pedrosekine/longhand/main/install.sh | sh
```

**Windows**, in PowerShell:

```powershell
irm https://raw.githubusercontent.com/pedrosekine/longhand/main/install.ps1 | iex
```

It fetches the newest release of Longhand into a folder of its own
(`~/.local/share/longhand/app`; `%LOCALAPPDATA%\Longhand\app` on Windows) and
installs it; on macOS, Windows and Linux desktops other than Omarchy it gets
[uv](https://docs.astral.sh/uv/) first when it is not there, which brings the
Python Longhand runs on. Then the page opens and asks two things. Running the
same line again updates Longhand (so does `longhand update`).

On [Omarchy](https://omarchy.org), Longhand runs in Omarchy's shell; on
macOS, Windows and other Linux desktops, in a window and a menu bar (or tray)
icon of its own. On another Linux desktop, bind its two keys in the
desktop's keyboard settings (the install prints how; on GNOME it offers
to): `longhand toggle` at Super+Alt+=, `longhand summon alongside` at
Super+Alt+\. Arguments go to `tools/install` (`curl … | sh -s -- --vault
~/Notes`); `LONGHAND_VERSION=v0.1.0` takes that release instead of the
newest.

### From a copy of the repo (to work on Longhand)

One command on each system, from a clone; `longhand update` then pulls.

**Omarchy**

1. Have git (Omarchy has it).
2. In a terminal:
   ```bash
   git clone https://github.com/pedrosekine/longhand
   cd longhand
   tools/install
   ```

**macOS**

1. Have git and uv: `xcode-select --install` (git), then
   `curl -LsSf https://astral.sh/uv/install.sh | sh` (or `brew install uv`).
   uv brings the Python Longhand runs on.
2. In Terminal:
   ```bash
   git clone https://github.com/pedrosekine/longhand
   cd longhand
   tools/install
   ```

**Windows**

1. Have git and Python, in PowerShell: `winget install Git.Git Python.Python.3.13`,
   then open a new PowerShell.
2. In it:
   ```powershell
   git clone https://github.com/pedrosekine/longhand
   cd longhand
   py -3.13 tools\install
   ```

**Other Linux desktops** (GNOME, KDE, Sway…)

1. Have git and uv: `curl -LsSf https://astral.sh/uv/install.sh | sh`
   (uv brings the Python Longhand runs on; a `python3.11` or newer with its
   venv module will do too).
2. In a terminal:
   ```bash
   git clone https://github.com/pedrosekine/longhand
   cd longhand
   tools/install
   ```
3. Bind its two keys in your desktop's keyboard settings (the install
   prints how; on GNOME it offers to): `longhand toggle` at Super+Alt+=,
   `longhand summon alongside` at Super+Alt+\. Wayland gives no program
   keys from anywhere, so Longhand does not pretend to have them.

Either way, the page opens and asks two things: where your notes are (an Obsidian
vault it found, a new folder at `~/Longhand`, or another folder) and which
model answers in the margin (a program it found, or not now). It writes
`~/.config/longhand/config.json` from your answers and opens today's note;
nothing to edit by hand. The install ends saying how to open Longhand again.

The details:

- **A model** is only for the agent; the page works without one.
  [opencode](https://opencode.ai) with one model key, Claude Code signed in
  to your own Claude plan, or the Codex CLI signed in to your own ChatGPT
  plan (below). One not signed in yet signs in from the page: Codex and
  Claude Code in the browser, opencode in a terminal it opens; an opencode
  whose own config names no model is asked which of its models. Not now is
  never for good: Settings → The agent → the model asks again (and changes
  only `model`, a copy kept as `config.json.bak`).
- **Your vault's daily notes** are kept as Obsidian has them, except daily
  notes at the vault's top (Longhand keeps them in `Daily/`) and a date
  format with words in it (`YYYY-MM-DD`); the page says so and asks before
  changing Obsidian's setting to match. A path typed completes with Tab
  (Ctrl+B opens Explorer's picker on Windows, or the file chooser on another
  Linux desktop; Cmd+B Finder's on a Mac); one
  not there yet is offered to be made, and a vault Longhand wrote in before
  (synced from another computer) is kept as it is.
- **What the install does**: on Omarchy it links the commands into
  `~/.local/bin`, the app launcher's entry (its icon in your theme's
  colours), copies the plugins and puts their widgets in the bar; on macOS
  it makes Longhand.app in `~/Applications`, on Windows a Start menu entry,
  on another Linux desktop an app menu entry, each started with the
  session. Then the doctor's summary (`tools/doctor --summary`: one line
  when config, vault, commands and model programs all pass, else the rows
  that do not, with their fixes; one line for the features you can add),
  the page, and a short block: how to open Longhand, its keys from
  anywhere, `longhand update` and `longhand uninstall`. Run again, it
  changes nothing that is right already, and says nothing of what it did
  not change. `longhand doctor` lists every check; `longhand doctor --summary`
  says that summary again.
- `--vault PATH` writes the config without asking (the first model found
  signed in, else none); `--no-open` leaves the page closed; on macOS and
  Windows `longhand tools` (or `--tools` at install) installs the optional
  tools the doctor names (Homebrew, winget). A config that is there is
  never written over.
- More for each system: [macos/README.md](macos/README.md),
  [windows/README.md](windows/README.md), [linux/README.md](linux/README.md)
  (other Linux desktops: the tray, which stock GNOME shows only with an
  extension; the overlay, full screen there; the keys).

**Updating and removing**, the same on every system. `longhand update`
moves a one-line install to the newest release: its own installer again,
the new release put in place of the copy (the copy's Python kept, so Qt is
not fetched again; the copy before kept beside it as `app.old`); on Windows
that goes on in a PowerShell window of its own, since Windows will not
replace a folder a running program is in. In a clone it pulls instead
(`git pull --ff-only`; it refuses, saying why, a checkout with changes of
your own or on no branch). Either way it runs the install again (the
plugins, the commands, the agent's definitions, `pip install` on macOS,
Windows and other Linux desktops), starts a Longhand that was running
again, and says the releases (or commits) it moved by, or that it was the
newest already, then only the doctor's rows that do not pass and the
install's last block (the whole install's output is in
`~/.local/state/longhand/update.log`, and said whole when it fails). On
Omarchy the page reloads by itself; nothing is restarted. `longhand
uninstall` takes away what the install and the page put outside Longhand's
folder (on Omarchy: the commands, the launcher entry, the plugins and their
place in `shell.json`, the Hyprland keys the page kept, with your own lines
put back) and says what it leaves: your notes, `~/.config/longhand`,
`~/.local/state/longhand` and the code (the repo, or the copy of Longhand
the one line made, with its size, about 700 MB with Qt, and the line that
removes it; from a terminal it asks whether to remove it now, No unless
you say y, and `--yes` never does), and the copies of `shell.json` it kept.

### Updates

Longhand says when a new version is out, and what changed:

- **The line under the date.** "Longhand v0.2.0 is out · what's new ·
  update · not now" (until tomorrow). *What's new* (Ctrl+Shift+N) opens the update card
  before anything changes: the version's headline, its highlights, every
  other change under "All changes" (Tab), and every version's you are
  missing when you are more than one behind. *Update now* (Enter there)
  runs `longhand update` for you, in a process of its own, and the card
  says each step as it goes: on macOS, Windows and other Linux desktops
  Longhand quits for it (what you typed is saved first) and opens again
  when it is done; on Omarchy nothing quits and the page reloads by
  itself. If it does not end well, the card and the line say so, with its
  log (`~/.local/state/longhand/update-app.log`) and Try again. *Not now* puts the line away
  until the next version. In the menu bar or tray: About Longhand (with
  the version), Check for Updates…, and Update to v0.2.0… while one is out
  (on a Mac, About and Check for Updates… in the app menu too).
- **What's new, once.** The first time the page opens after an update,
  "You're on v…" and what is new in it, from [CHANGELOG.md](CHANGELOG.md)
  (written for people, not for developers); ← and → step through the
  versions before and after; Esc or a click outside closes it.
- **How it updates**, in Settings → Updates: *Tell me* (the line above;
  nothing is downloaded until you choose), *Get it ready* (once the daily
  look sees a newer version it downloads in the background, kept apart
  from the one you are using; the line then says "is ready", and updating
  is one restart with nothing to wait for) or *Install on quit* (got
  ready the same way, then installed when you quit Longhand from its menu
  or with Cmd+Q, and there the next time it opens; on Omarchy, where
  nothing quits, when you put the page away). Signing out or `longhand
  quit` installs nothing. `"updateMode"` in `settings.json`: `tell`,
  `ready` or `quit`; `longhand update --prepare` gets it ready by hand.
- **Which version you have**: Settings → Updates (with the recent
  versions, a line each), About Longhand, or `longhand version` (or
  `longhand --version`, `-V`) in a terminal.

**What the check sends.** Once a day at most, Longhand asks GitHub for its
newest releases: one GET of
`https://api.github.com/repos/pedrosekine/longhand/releases?per_page=10`
(the newest of them is the one the one-line install takes; the others
are there for their notes, so a few versions behind you read each), with a User-Agent of "Longhand" and
nothing else, no version, name or identifier of yours. A failure is
silent and waits for the next day. What it answered is kept in
`~/.local/state/longhand/updates.json`. Settings → Updates turns the daily
look off (`"updateCheck": false` in `~/.config/longhand/settings.json`);
*look now* and Check for Updates… still ask when you do.

In a git clone the version is `git describe --tags` (v0.1.0-12-gabc1234:
twelve commits past v0.1.0), and it is compared by its newest tag: a
clone ahead of the release is not told about it, and is told of the next
one (its update is `git pull --ff-only`, as `longhand update` does).

Upgrading from **omarchy-student** (Longhand's name until 2026-10-16):
`tools/migrate-to-longhand` says what it would move, then
`tools/migrate-to-longhand --apply` and `omarchy restart shell`. It moves
the config and state folders, the vault's `agents/student` (and the agent
link in each daily note), the plugins and
their ids in `shell.json`, `hypr/student.lua` and `student-agent` to their
`longhand` names (the old paths stay as symlinks), with a copy of
everything first in `~/Backups/longhand-rename-<date>`; a second run does
nothing.

## The page

`plugin-page/` is the page for `omarchy-shell`: today's note as a blank
sheet in the current theme, saved on every keystroke. `SUPER+ALT+=` or the
`󰏫` bar glyph slides it in as a pad in the screen's bottom-right corner
(at most 760 px tall, nothing dimmed, the note alone: the sidebar, the
chat or the dashboard asked for there open the window), `Esc` slides it
away. `SUPER+ALT+\` opens the same
sheet as a normal window to tile beside something; `F11` (or `Ctrl+Alt+P`)
keeps the overlay as that window, and in the window fills the screen and
back. The note is drawn, not shown as markdown: headings set large,
checkboxes as boxes (click or `Ctrl+L`), bullets, numbers, and private
callouts marked "never sent"; typing `# `, `- [ ] ` or `> ` turns the line
into that kind, Backspace at its start turns it back. Colours follow the
Omarchy theme: the four heading levels are four kinds of thing — H1 the
theme's own chroma, H2 that colour halfway to the text, H3 the prose, H4 the
quiet grey — with highlights, selection and checkboxes from the theme's
palette, greys only where they stay readable, and body text at the contrast
the theme chose. On Omarchy, Settings → Appearance → Theme keeps any
other Omarchy theme, Longhand's own, or one of your own for the page alone,
the desktop still following Omarchy's. Off Omarchy (macOS, Windows, other
Linux desktops) the theme is picked there too, each one shown on the page as
the list reaches it: Longhand's own (the default), the system's colours, or
one of seven well-known palettes, each following the system's light and dark.
`Ctrl+E` in the list makes your own from the one picked
([themes/README.md](themes/README.md)).
`Ctrl+B` and `Ctrl+I` wrap the selection — or the word the cursor is in,
without its punctuation — in
`**` and `*`, `` Ctrl+` `` in backticks, `Ctrl+Shift+S` in `~~`; the same keys
take them off again, inside a longer phrase too (`**one** two **three**`),
and over several lines they wrap each line's words. Emphasis is **drawn**: the markers go to nothing and
the words carry the weight, nested ones too (`***both***`). They are still
in the file exactly as written, so Obsidian reads the same markdown. A `*`
with spaces around it is arithmetic and an underscore inside a word is part
of the word; neither is markup. A pair is one thing to the cursor: it never
stands inside one, arrows cross a whole pair in one press, and Backspace
takes the letter past it rather than the marker. What you type takes the
emphasis of the letter on its left, as in Google Docs: before a bold word it
is plain, after it bold; at a word's edge `Ctrl+B` (or `Ctrl+I`, …) steps out
of the emphasis there, or into it, for what you type next. Delete what an emphasis
holds and the pair goes with it, so you are never left looking at a `**` you
did not type. The one pair you do see is the empty one the key writes when
there is nothing to wrap — it stands waiting for the first letter, which
takes it away. Arrows are drawn the same way: `->`, `<-` and `<->` show as
→, ← and ↔ (never in code or inside a link), stay as typed in the file, and
are one character to the cursor, so Backspace takes the whole arrow.

The page is set in **Adwaita Sans** (Inter's design, shipped with GNOME), a
face made for reading on a screen: the note, the panes and the chat are one
surface in it. It replaced iA Writer Quattro S on 2026-11-19 — a face made
for writing, whose near-even widths fit only 44 characters on a line in
the chat pane. The page reads at 1.6 leading, the note and the chat
alike (a TextEdit has none of its own, so prose rows are drawn as rich
text); the conversations sit a little smaller, about 60 characters a line,
with a paragraph's space between paragraphs, and a
quote of the paper reads as prose with only its page in the accent. Fenced
code and frontmatter keep a monospace, where columns mean something. `font`
and `codeFont` in the config name other faces; without them the page reads
in Adwaita Sans on every machine — the machine's own if it has it, else the
copy the page brings (`plugin-page/fonts`) — and else the first it finds of
Inter, Noto Sans, iA Writer Quattro S,
then the shell's own. Settings' font lists hold one row a family, and
"System" first: the desktop's own face, followed as it changes (Omarchy's
font, the one `omarchy font set` chooses; San Francisco on a Mac; Segoe UI
on Windows; another Linux desktop's), kept as `"system"`. The page asks for the face's `Regular` cut by name:
the iA Writer families declare the same weight for every style, so asking
by weight hands back the Bold file. Size follows the
shell's scale (your Omarchy font size); `Ctrl+=` / `Ctrl+-` / `Ctrl+0`
zoom the whole page like a browser, remembered across restarts. `Ctrl+F`
finds in the note as you type, in the words as drawn (`read chapter` finds
`read **chapter**`), starting from the words selected: Enter next, Shift+Enter previous,
`Ctrl+Enter` lands on the match selected and closes the search, Esc closes
it with the cursor on the match (as browsers and editors do), Shift+Esc
goes back to where you were. `Ctrl+1` (or `Ctrl+\`) shows a month calendar in a sidebar
(only when asked): days with a note are full, days without are faded;
arrows move by day and week, `Ctrl+←/→` by month, Enter opens the day in
the same sheet, editable (a day without a note gets its file on the first
word). `Alt+Left`/`Alt+Right` move between the panes that are open; `weekStart`
in the config picks the first column. Under it, your projects (one file each
in the agent's `knowledge/projects/`) with their next session. Enter or a
click **opens that project's notes** in the sidebar itself: every section you
wrote under its tag, newest first, with the headings under each as its index,
so a class note is found by its course instead of by the date it happened on.
The project is **one list**, writing and reading together: first what is
**open** (its unticked boxes, then the questions still waiting in its papers,
each with the words you marked and its page; past five, the rest fold to a
line), then **by day** — every section and every day a paper was read
("Sun 15 Nov · read · 10 highlights, 6 questions"), newest first — then the
papers not begun as a folded **Shelf** and the project's own PDFs as folded
**Files**. A paper named by its BibTeX key (`moser2026identifying.pdf`) is
shown as its authors, year and title from a `.bib` file in the project's
folder. A project also has the papers of its **Zotero** collection (one
named as the project or its tag, or those on a `- Zotero: name; name` line
in its file), read from Zotero's local API on this computer and never
written to: they open from Zotero's storage and take marks there, kept in a
reading note in the vault known by the paper's Zotero key, with its
citation key (see [docs/zotero.md](docs/zotero.md)). A paper whose PDF
Zotero lost is in **To get**: Enter on it gets the PDF and puts it into
Zotero, and `Alt+A` gets every one of To get at once (those only your
browser can get wait for Enter). A `.bib` in the project's folder lists its
papers too, without Zotero: a PDF got for one of them is saved beside the
`.bib`, named by its key. **To tidy in Zotero** lists the papers whose
record there lacks an author, year, title or DOI, or is there twice;
Longhand says it and `Alt+O` shows the paper in Zotero, where it is fixed.
A PDF Zotero keeps has its chat like one in the vault (kept by its Zotero
key, so it follows you between computers), the agent may read the
project's other Zotero PDFs when a question needs them, and what you marked
in Zotero's own reader is drawn on the page beside your marks. Nothing is
written to Zotero but your reading and what you ask for: what you mark on
a Zotero PDF becomes one note on its paper in Zotero (kept up to date,
never over changes you made there) and its projects the paper's tags
(Settings → Notes turns it off); `Alt+N` in the project opens a box
to paste a paper's DOI or a link to it into, shows what it found and where
it goes, and Enter adds it to the project's Zotero collection and gets its
PDF; "Just added" lists the week's additions. A PDF in your vault that
neither Zotero nor a `.bib` knows is given a citation key by the DOI on its
first page (looked up at doi.org, kept in the vault's `.longhand/`), shown
in the PDF's foot; with no DOI on it, "give its DOI" there takes one
pasted. Enter does what the row is: a section or a box goes to the note, a
paper opens where it was left, a question opens its paper on that mark, a
fold opens.
Each section says what its tagged heading says, when it was written and
how many of its boxes are open. Enter opens a section in the sheet with the
cursor on its heading and **only that project's part of the day drawn**: the
rest folds to a line saying how many lines it holds, and a band above the
note names the project. It is the same daily note underneath, editable and
saved whole; Esc, the band's "the whole day" or a click on a fold gives the
rest back, and `Ctrl+Shift+F` does the same on any tagged section. The list
stays where it is; `←` or Backspace goes back to the projects, Esc closes the sidebar. A tagged heading claims everything under it until the next
heading of the same or a higher level, so an `## H2` never ends a `# Course`.
Writing a project into the note from the sidebar's list: `Shift+Enter`
starts a class (`# Course #tag`), `Ctrl+Enter` puts just the tag at the
cursor, `Alt+P` opens the project's page, and `Alt+W` opens its week (a
letter there finds a project).
A new project is made from the note — `@` or `#` with a tag nothing goes by
yet offers "+ make #tag a project" and asks its name — or from "+ new
project" under the sidebar's list (`Name #tag`; without a tag, the name's
words). The agent may add to a project's file, never rename it, re-tag it
or make one; it proposes a new one as a card instead.
The file stays plain
markdown, changed only where you typed. What you wrote is always drawn at
full strength; a block with a reply carries a gutter mark and its reply shows
in the margin to the right when asked — that is the only mark on your words.
Typing `@` calls a project: the list narrows as you type, Enter leaves its
`#tag` where the `@` was, and Shift+Enter (on a line the `@` opened) starts
the class with its `# Course #tag` heading. It is the same vocabulary as the
sidebar's projects list, wherever your hands are. An address — `pedro@it-u` —
is never a call, since `@` only counts at the start of a word. Typing `#` and
a letter offers the tags that already exist (the projects', then the ones
in your notes), so a new tag is a choice rather than a typo.

**private** in the header (or `Ctrl+Shift+P`) marks the open note unseen: it
writes `agent: false` into the note, the word then reads "private · the agent
sees nothing here", and **ask** and the agent mark disappear — no pass runs
when you open it, nothing can be sent, and the runner refuses the note too.
Turning it off puts the day back. For part of a note rather than a whole day,
a `> [!private]` callout hides that block.

Nothing ever interrupts your writing to offer the agent. You reach for it:
`Ctrl+Enter`, or **Chat about this block** in the right-click menu. A block that carries a sign for the
agent (a checkbox, an `@` line, a line ending in `?`, a ticked box) is sent,
and you stay in the note: the answer arrives as the block's gutter mark, and
`Ctrl+Enter` again opens it; any other block opens its chat with the box ready.
A run of list items counts as one submission.
The word reads dim when that block carries a sign or already has an answer, and
faint otherwise. A block that already has an answer is never asked twice:
`Ctrl+Enter` opens its conversation with the cursor in the box. An ask is never
met with silence: when the agent has nothing to add, the header says so, and a
run that fails says why in plain words, with where to fix it (a sign-in:
Settings → the model), and leaves "could not answer" in the block's
conversation, its mark in the gutter in the urgent colour. (A block keeps its conversation whatever you change in
it — a tick, a date, its words: the page follows it through every edit, in
`threads.json` beside the deadline store, never as a mark in the note, and
the agent is told how it reads now. A new question is a new block. What
cannot happen is paying to ask the identical question again and overwriting
the first answer with the second.) What you send appears in the conversation at once, with *thinking*
under it until the answer arrives, counting the seconds once it has been a
few. From the moment you ask until the answer is back, the block's
gutter mark carries a light travelling down it and the header's **agent**
brightens — a mark that moves means still thinking, a mark that rests means
answered. A pass that fails says so in the header's status line; it never
looks like an agent with nothing to say. `Ctrl+Up/Down`
go to a block's start or end and, pressed again, on through the blocks
before or after, the way Word walks paragraphs (`Ctrl+Shift+Up/Down` select
the same way, and with a selection take the block above or below into it);
`Ctrl+A` takes the line, then a step wider at each press — the list item,
the list, the block, the section under each heading — up to the whole note;
`Alt+Up/Down` move the line, or every line selected, up or
down, as in VS Code — a numbered list keeps counting, a line passes a quote
whole, and a private line stays in its block (cut and paste moves it out);
`Ctrl+L` over several lines makes them boxes, then ticks them all;
`Ctrl+Enter` on an answered block opens its margin — proposals first (Enter
accepts one and runs it through `pomo`), then the chat — and `Esc` comes back
with the cursor where it was. Drop
course material into `agents/longhand/curriculum/` and run
`longhand-agent curriculum` once for PDFs. Turn on **Settings → Notes → File papers from a folder** (or set `inbox`, e.g. `~/Downloads`; the first run leaves it off, so no folder is read until you choose one) and the PDFs there that belong to a course — its code, title or tag in the file name or on the first two pages, or downloaded during or just after one of its classes — are proposed in the dashboard for filing into `<vault>/projects/<tag>/docs/`; nothing else in the folder is ever listed. Or ask the day's conversation to file one ("put today's two papers into hfpi"): asking is the consent, so it is filed at once into the project you name and its dashboard row goes; a PDF the inbox did not match is found only by the name you give it. A course's documents are in its project in the sidebar, and the agent sees their titles on a run about the course. The **day's conversation** — `Ctrl+3` (or `Ctrl+|`) from anywhere, `Ctrl+Shift+Enter` from a block, or the small window at the header's right end — is the agent to talk to about the day rather than one line: one conversation a day in the right pane, seeing today's note and today's other conversations, and able to search your files — the folders you switch on in Settings → what the agent may search, never private notes, `_Secrets` or documents of identity, money, health or contracts — citing what it found as links; the date, or the small window at the left end, opens the sidebar, and the seal at the centre goes to the dashboard and back. Ask the agent how to do something in Longhand ("how do I reschedule a deadline?") and it answers from its manual
(`agent/manual.md`), naming your own keys. List your `languages` in Settings → Advanced, or the config (the first run writes the system's language, and English); the agent answers in the one the
block is written in. Add your calendars in **Settings → Calendars** (`Ctrl+,`, or **settings** at the foot of the
sidebar): paste an `.ics` or `webcal://` address and each calendar is fetched at once and says whether it works. Classes are
matched to your projects by course code, so the sidebar's next session follows them; and for each calendar you choose
what the agent sees — its classes only (the default), or everything in it (titles, times and places, never descriptions).
They are fetched when the page or sidebar opens, at most hourly; the addresses stay in `settings.json` on your machine. A tick
makes a short, soft sound — never an untick, never while notifications are silenced — which Settings can turn off. Settings
(`Ctrl+,`) takes the whole window: a rail of sections (General, Notes, Calendars, The agent, Keys, Advanced) and a find box
over all of them (`Ctrl+F` or `/`); there you set the week's first day, the text size, the writing and code fonts, the papers'
folder, the exports' name, look and folder, the model, its effort and its fallback, and open the files behind them. Needs `~/.config/longhand/config.json` (copy
`config.example.json`) pointing at your vault; the note lives at
`<vault>/<daily.dir>/<date>.md` exactly where Obsidian's daily notes would.

### Where the keys are

The page is three panes at most, and the digit keys are the three, left to
right: `Ctrl+1` the sidebar, `Ctrl+2` the middle (the note ↔ the
dashboard), `Ctrl+3` the agent's pane. Pressed in its own side pane, the
digit closes it; with Alt it switches what the pane shows: `Ctrl+Alt+1`
Time ↔ Files, `Ctrl+Alt+3` the one chat ↔ a paper's or a task's own
(2026-12-05). `Ctrl+\` and `Ctrl+|` open and close the side panes; `Ctrl+[`
and `Ctrl+]` walk back and forward through what the middle showed.
`Alt+←/→` move between the panes that are open and never close one; in the
note with nothing to its right, `Alt+→` opens the chat with the block attached.
An accent frame, like Omarchy's active border, is drawn around a side pane
while it has the keys (none around the middle: there the cursor says so); Esc backs out one level, and a pane that closes gives the keys
back where they came from, at the very place you left (the note's cursor
where it was). The mouse pointer follows the keys on pane changes by default,
as Hyprland's follows windows (Settings → General → The pointer: pane changes only, every
selection, or off).
The whole model: [docs/navigation.md](docs/navigation.md).

### Every key, and moving one

Days have keys of their own, ones a laptop reaches without Fn: `Ctrl+H` is
today's note from anywhere (the dashboard and the sidebar too), `Alt+[` /
`Alt+]` the day before or after that has a note — as Obsidian steps its
daily notes — and forward from the last one is today. `Alt+Home` and `Ctrl+PgUp/PgDn` do the same on a keyboard
with those keys of their own. Where another app has taught a key, the page answers
to it as well: `Ctrl+E` for inline code beside `` Ctrl+` `` (Notion), `Ctrl+Alt+2` for the
dashboard from anywhere; in the dashboard `j`/`k` move, Space
or `e` ticks (Todoist), and the note's own `Ctrl+L` and `Ctrl+D` tick and ask
"do on?" there too. `Ctrl+L` ticks a deadline wherever one is listed: the
sidebar's list for a day, and the bar's deadline popup beside its `e` and Space; `Home` in the calendar is today. On a keyboard with dead keys
(US-International, most European layouts) `` Ctrl+` `` is the backtick, as it
should be.

Every key, with where it works, is in [docs/keys.md](docs/keys.md). It is
written from the keys themselves (`python3 tools/keys_guide.py`, which
`tests/test_keys_guide.py` holds to), so it never names a key the page no
longer has; `--mine` prints it with the keys you moved.

`Ctrl+/`, or **keys** at the foot of the sidebar, turns the sheet into the list of every
key the page answers to, grouped by where it works: the page, writing,
moving through the note, the agent, `@`, find, the dashboard, the calendar,
the sidebar's lists and the margin. Type to narrow it ("bold", "ctrl+t").
Enter on a row and press the new key to move it there; Shift+Enter adds a
second key beside the first; `Del` gives the row its own keys back. Every
hint in the page follows the move. A key that something else in the same
place already has is asked about first (press it again to take it), a
letter alone is refused wherever you write, since it would be typed, and the
text field's own keys (arrows, selecting, the clipboard, Enter, Tab) are
listed but never taken. What you move is kept in
`~/.config/longhand/keys.json`, only the keys that differ, by the
names in `plugin-page/Shortcuts.js` — `{"bold": ["Ctrl+K"]}` — and the page
reads it again when you edit it by hand. Delete it to have every key back.

The mouse teaches the keys. Hover over anything you can click: the header's
words, a checkbox, a dashboard row, a calendar day or arrow, a deadline,
project or section in the sidebar, an `@` suggestion, a proposal in the
margin. A hint says what it does and which key does the same, and it names
a key you moved, or says there is none. The bar glyph's hint names the
Hyprland key that opens the page.

Hyprland's six keys for the page, the timer and the deadlines
(`SUPER+ALT+=`, `\`, `U`, `O`, `P`, `N`) are listed last, read from your
Hyprland config, wherever and on whatever keys you bound them. Above them, one row
offers to let the page keep them. Enter on it says what it will write, and
Enter again does it: the six go into `~/.config/hypr/longhand.lua`, a file
the page owns, and one line at the end of `~/.config/hypr/bindings.lua`
loads it (through Omarchy's `require_optional`, so a deleted file is never
an error). Your own lines for those six are commented out, saying where
they went, and `bindings.lua` is backed up first (`bindings.lua.bak.<time>`).
After that the page never writes into `bindings.lua` again, and the six move
like any other key. While the sheet waits for one, Hyprland is put in a
submap of its own, so a key Hyprland already uses reaches the sheet
instead of doing its job. Hyprland leaves that submap by itself after 30
seconds. A Hyprland key must hold Super, so it can never take a key an app
needs. A key that another bind has (Omarchy's `SUPER+ALT+F`, say) is asked
about first; taking it writes an `hl.unbind` for it in `longhand.lua`, and
moving off it gives the key back. Every change reloads Hyprland, and if
Hyprland reports a new config error, the old file is put back.
`plugin-page/hyprkeys.py` does the writing; you can edit the keys in
`longhand.lua` by hand, and the sheet reads them back.

### Tests

```bash
python3 tests/run_all.py                    # every test file and the QML tests, offscreen, side by side (about 12s)
python3 tests/run_all.py plan agent         # only these (test_plan.py, test_agent.py); 'day*' and editor (tst_editor.qml) work too
python3 tests/run_all.py --failed           # only what failed last time
python3 tests/run_all.py --list             # the names it knows
python3 tests/run_all.py --page             # and the page itself, live, in the window shape
python3 tests/run_all.py --page --overlay   # and the overlay too
python3 tests/page/run.py --only one_state  # one self-contained pass of the live page (one_chat, updates, …)
```

The runner starts one file per core at once (`-j 1` for one at a time); the
live page test runs after them, alone. Each file also runs alone
(`python3 tests/test_check.py`).

On GitHub the offscreen suite runs on every push to `main` and every pull
request (`.github/workflows/tests.yml`), in an Arch container, on
Windows and on macOS, and on each a fresh install from a clone of the
tree, in a home of its own, then `longhand update` and `longhand
uninstall` (`tests/test_install.py` runs the same on Linux, offscreen), and
the one-line install (`install.sh`, `install.ps1`) from an archive of the
tree in place of a release, twice, the second run the update
(`tests/test_one_line.py` runs `install.sh` on Linux, under dash too). Two
things are not run on Arch, for want of a desktop:
`test_popup` and the live page test in Quickshell. Run those on a machine
with Hyprland before a change to the bar's widgets or the page lands. The
live page test does run on GitHub's Windows and macOS machines, over the
host that stands in for Quickshell there (`python tests/page/run.py --host
qt`, offscreen; `windows/README.md`, `macos/README.md`): the same checks, on
those systems' processes, files and paths, not in Quickshell. On a Mac the
QML tests also take the Mac's own keys (`tst_shortcuts.qml`,
`tst_editor.qml`: Cmd is Qt's Ctrl there, Opt a word), and
`test_macos_shell.py` drives AppKit itself (the app menu's name, the Dock's
click) in a cocoa app of its own, with no window. On Ubuntu a job of its
own runs the same host as other Linux desktops have it
(`linux/README.md`): its own check on a throwaway vault,
`test_linux_desktop.py`, and the page's smoke pass (`--host qt --smoke`).
After the page test on macOS and Windows, `tests/picker_check.py` opens the
real folder picker on the machine's desktop under a stand-in for the
overlay, checks it comes up in front and says what it was answered, and
keeps a picture of the screen as an artifact (`docs/install.md`; not a
`test_*.py`: on Linux it says skip).

**Every test runs beside the others**, so a new one keeps to itself:

- its folders come from `tempfile` (`mkdtemp`), never a fixed path such as
  `/tmp/longhand-test`, which another file or a second run would share;
- anything it starts gets `XDG_STATE_HOME`, `XDG_CONFIG_HOME` (or
  `LONGHAND_CONFIG`) pointing into those folders, and Hyprland is played by
  `tests/fakes.py` → `fake_hyprctl.py`; never the home folder;
- nothing is written into the repo, which every file shares;
- no fixed port, lock or shared file name between files;
- it never reads the terminal: the runner gives every file empty input, and a
  program it starts that might read input gets `stdin=subprocess.DEVNULL`;
- it waits on a condition, not on a long fixed sleep;
- it never takes the keys from the person working at the machine: a test
  that opens a real window draws it in `tests/desktop.py`'s `Private`
  Hyprland (a headless output of its own, whose own window in the session
  opens hidden and without the keys), never on the session's desktop.

`tests/test_parallel.py` checks the first three from the source. A file that
truly cannot run beside the others goes in `SERIAL` in `tests/run_all.py`
with its reason, and runs alone after the rest; fix the test before adding
to it. The offscreen ones
build a throwaway vault, state and config, and play Hyprland with
`tests/fake_hyprctl.py`, so they never read or write yours. Some need node
(the JS and Python halves of the block splitter and the checkbox grammar are
compared), PyQt6 or PySide6 (`test_cursors`) or quickshell (`test_popup`).
`tests/page/run.py` drives the real page over IPC in a window titled "Page
scratch", in a Hyprland of its own nested in yours and drawing on a headless
output (`tests/desktop.py` → `Private`, which `tests/page/shots.py` uses
too): nothing shows on your screen, and it runs whatever the session is
doing — lid shut, screen off, locked — where a window on your screen would
get no frames and the page would freeze. It runs in the window shape, the
one used most, and the overlay only with `--overlay`. A question the page
leaves unanswered for 30 seconds stops the run, saying so, instead of
waiting forever.

`test_popup` draws on your screen, briefly: it wakes the screen if it is
off. Both find the running Hyprland themselves (`tests/desktop.py`), so they
also run from a shell without the desktop's settings, such as a session over
SSH; with no Hyprland running they say so and stop.

## Deadlines in the notes

A checkbox can stand for a deadline. Write it with a date at the end —
`- [ ] chapter 2 draft #thesis due fri 17:00` (or `by monday`, `until 20
oct`, `the 8th of Feb`, `on friday`, `📅 tomorrow`; "on" counts only before
a weekday, a month or a dotted day). The date alone is enough too —
`- [ ] essay monday`, `hand in 12.11` (day first), `slides for next friday
10:00`, `meeting at 10:00 tomorrow`, `email prof tonight`, `draft in 2 weeks`
— and it is the deadline, never the day you plan to work on it: a
weekday, today, tonight or tomorrow, next week, in so many days or weeks, a
day and a month, a dotted day, each maybe with a time, before the day or
after it (`5pm friday`, `friday 9.30`, `thursday 21h`, `noon tomorrow`;
midnight is the day's end); never a month or a number alone ("exercise 2.3",
"python 3.12" and "lie in the sun" stay words), nor how long something takes
("read it in 2 hours"), and not after "from", "since", "every" and the like
("notes from monday"). A date with no time is due by the day's end, and so
is one so many days or weeks away. The date lights up as you type
it, with the pill it will become ("due Fri 4 Dec"); when you leave the line it is the
deadline, nothing asked (as in Todoist). A date meant but not read (`due
friday 17`) is never bound and never in silence: its pill says "not a date
yet", leaving the line says it stayed words, and `Ctrl+D` asks for the date
with those words in the box. A day and month already past are next year's,
and the pill and "due?" say the year. To keep the date as words: Backspace
right as it lights up, `Ctrl+D` on the line, or `Ctrl+Z` after it is bound.
A click on the lit pill asks "due?" with its date, to put it right. A box
with both days reads "do Tue · due Fri": a click on "do" asks "do on?", on
"due" its new day, and `Ctrl+D` in either box turns it into the other.
Only lines you type in are recognised, so moving through an old note binds
nothing; `Ctrl+D` binds such a line on purpose, asks "due?" on a line with
no date, and on a bound line reschedules (empty unbinds). A checkbox list
goes to the agent only once its dates are bound. The line then
reads `- [ ] chapter 2 draft #thesis 📅 2026-10-16 17:00 ^d6` on disk —
Obsidian shows the date, `^d6` is a block id the deadline links back to —
and the page draws the date at the line's end. The line is the task: its
words are the deadline's title, its `#tag` (or the tagged heading above it)
its project, and a tick or a date changed anywhere — the line, the
dashboard, the bar popup, `pomo`, Obsidian — reaches every other place.
Deleting the line, or a whole block, cancels its deadlines and says so
under the cursor; pasting the line anywhere or `Ctrl+Z` brings them back (a
line deleted in Obsidian is said when its note opens, without the `Ctrl+Z`).
An open deadline's pill says what the dashboard says of it: "due today",
"due tomorrow", "3 days late", "due Fri 4 Dec".
Nothing is asked, and nothing is erased: cancelled is history. The
calendar marks deadline days, `Ctrl+2` (or `Ctrl+Alt+2`) opens the dashboard, and in the
bar popup `o` opens a deadline's line.

A day's note shows what it is for, whatever day it was written on. A box
due on a day (📅) or planned for it (⏳) is counted on that day's page, in
a quiet line above the note: "For today · 4 tasks · 1 done · 3 to do" (on a
day gone by, what is left reads "still open", in the urgent colour). A
click on it, or `Ctrl+Shift+T`, unfolds the list: open ones first, each with
its hour, its project and the day it was written; a click goes to its line.
A cancelled box is not counted. The list is `longhand-agent dated`, read
again whenever a note opens or is saved. How it all holds together, and why:
[docs/tasks.md](docs/tasks.md).

## The dashboard

`Ctrl+2` (or `Ctrl+Alt+2`, or **dashboard** at the foot of the sidebar) turns the sheet into the dashboard: every open checkbox and every
deadline across all your daily notes, laid out as the next seven days in one
of three views named in the head (a click picks one; `w` is the week, `b` the
board, `o` goes round them). **The week**, where it opens, is a band a day for
seven days — today first with what is late and what was closed today, then
**Unplanned** (no day yet) and **After** the week ("After Tue 8"): each row
on the day you mean to work on it (⏳), or on the day it is due (📅) when it
has none. **The board** shows the same seven days as columns, left to right
in time: Unplanned at the left, the days, then After. `u` goes to Unplanned
and `a` to After; the same key again goes back.
**By course** groups everything under each course. Never by the day the
thought was written. Each row is one quiet line (its box, its words, its
course and its dates); where the focused row was written ("Thesis · written
yesterday") is shown in the foot. A deadline's row also shows what its line
holds: the day you mean to work on it ("do tomorrow"), its priority (▲ or ▽
beside the box) and its estimate.

Enter opens the task's space beside the list — its facts, what its note says
under it, and its one conversation — and `Shift+Enter` goes to its line in its
note, on any day. `Space`, `e`, or `Ctrl+L` ticks it — in the day it was
written, so the note and the dashboard never disagree — and `c` or
`Ctrl+Enter` opens the same task space. `t` (or `Ctrl+D`) asks "do on?" in
words ("friday"), `p` walks the three priorities, `Ctrl+E` renames it (the
line's words; details stay in the note, as indented lines under it, and show
in the task's space), `Del` cancels it (kept in the note as `- [-] … ❌ <day>`,
so the decision is on record), `Ctrl+Z` takes a tick or a cancel back. A
deadline no note holds yet — an agent's proposal that matched none of your
checkboxes, or one added with `pomo` — waits marked as the agent's: `Ctrl+E`
lets you write over its words, Enter writes it into today's note. The bar's
deadline popup (`SUPER+ALT+U`) stays the glance; the dashboard is where the
work gets done.

## Handing a note in as a PDF

`Ctrl+Shift+E` in a note opens the export in the note's place: the section
you are in (or only the blocks a selection touches), each block in or out,
the title, the look and the word count; Enter writes the PDF and opens it.
On a deadline in the dashboard, `Ctrl+Shift+E` finds its section among the
course's (by its name, written by its day first, then any written after it,
marked late; ← → for another) and names the PDF after it, leaving the
deadline open; Esc from the PDF goes back to the deadline. Your name is
typed in the sheet's byline once and kept (`export.author` in
`settings.json`). Exported again in the same session, a section comes back
with the picks, title and look it was written with.
Underneath, `longhand-agent export` makes a PDF of a section of a note — for a weekly
diary, say, where the note holds more than the teachers should get. The
section is the one a line is in, from its upmost heading to the next heading
as high, titled by that heading's words. Longhand's agent link, checkboxes
and private blocks are left out unless you pick them; what goes loses the
tags, task dates, block ids and wikilink brackets and keeps every word. Your
name, the project's name and the note's day make the header. Two looks:
`minimal` (white, black headings, the default) and `omarchy` (your current
theme's colours). It goes to `~/Downloads`, replacing an earlier export of the
same title but never a file it did not make, and the Downloads inbox never
takes it for a course document. Needs nothing installed: the first PDF
fetches Typst and pandoc, pinned and checked against their checksums
(`agent/engines.py`, about 60 MB, into `~/.local/share/longhand/engines`),
and the sheet says so while it does; `longhand-doctor` says whether they
are here yet.

`w` in the sheet (`--to docx`) writes a Word file instead, for whoever edits
in Word: the same words, no look; a `pandoc` on PATH serves, else
Longhand's own. `w` again (`--to overleaf`) writes a `.zip` for Overleaf:
`main.tex`, its citations natbib's `\citep`/`\citet`, `references.bib`
with the papers it cites (from the same Zotero data, DOIs included), and
its pictures (PNG, JPG and PDF; LaTeX places no other, so an SVG is left
out and said). Overleaf's New Project → Upload Project takes it on every
plan; the page opens Overleaf's projects for you (`export.overleaf` names
your university's Overleaf instead). The BibTeX style is the nearest to
the CSL style: numbered for a numeric one (IEEE), `apalike` for APA,
`plainnat` otherwise; a journal's own `.bst` goes in in Overleaf.

**Citations.** A section that cites papers from Zotero (`[@eckert2003can, p. 4]`,
`[see @a; @b]`, `[-@key]`, or in the sentence, `@eckert2003can` for
"Eckert and Clarkson (2003)"; docs/zotero.md) has them set in a citation style
and a list of the papers it cites, in the PDF and in Word: under the
section's own heading for it (References, Literatur…), else at the end. The
papers' details come from Zotero itself (kept, so it works while Zotero is
closed). The style is the project's `- Style: ieee` line, else
`export.style`, else APA 7th; any style installed in Zotero works by its
name (`~/Zotero/styles/<name>.csl`), or a path to a `.csl` file. A key
Longhand doesn't know is written as "key?" and named in the sheet's foot;
`export.lang` (`de-AT`…) sets the language the citations and the list are
written in.

```bash
longhand-agent export --date 2026-11-02 --line 10 --list    # what would go, block by block (JSON)
longhand-agent export --date 2026-11-02 --line 10           # the PDF
longhand-agent export --date 2026-11-02 --select 12:14 --look omarchy --title "Diary 1"
longhand-agent export --date 2026-11-02 --line 10 --to docx    # a Word file
longhand-agent export --date 2026-11-02 --line 10 --to overleaf    # main.tex + references.bib, as a .zip
```

In `config.json`: `"export": {"author": "Your Name", "dir": "~/Downloads", "look": "minimal", "font": "", "style": "apa", "lang": "", "overleaf": "https://www.overleaf.com/project"}`
(the font defaults to the page's, iA Writer Quattro S, when installed).

## How it is used

`longhand-agent stats [--days 14 | --since 2026-10-11] [--json]` prints, day
by day, what is already on disk: words written, checkboxes written → ticked,
bound deadlines and whether they were closed by their time, agent runs and
cost, focus sessions, the #tags and languages in the notes, and what the page
was opened for. The page keeps its part in `~/.local/state/longhand/usage.tsv`
— event names and numbers, never a word of a note, never sent anywhere.

## The agent

`agent/longhand-agent` is what the page calls when you finish a checkbox line,
an `@` line, a line ending in `?`, tick a box, or open the page. It builds
the context from an allowlist, logs it, runs a tool-less opencode agent, and
writes the reply to `agents/longhand/daily/<date>.md` in your vault. It never
writes under your daily-notes folder.

opencode is run `--standalone`, from the agent's own empty directory, so a
pass has a server of its own that dies with it and nothing of any project is
ever in scope. The ledger (`~/.local/state/longhand/cost.tsv`) reads
each pass's price back from its session.

A model named `claude-code/<model>` (for `model` or `planModel` in the
config, e.g. `"claude-code/claude-opus-5-5"`) runs through Claude Code
instead (`claude -p`), on your own Claude sign-in: Longhand never touches
it. The pass gets no tools, no MCP servers, no settings files (so no
CLAUDE.md or hooks), no Claude Code memory, no skills, and the agent's own
instructions as its whole system prompt. Flags are not trusted alone: a pass
that was offered tools, or whose saved transcript shows Claude Code attached
anything else (memory, files), is dropped.
`variant` becomes the effort (`low` … `max`). On a subscription the ledger
says 0 per pass, since it is not billed per token; it counts against the
plan's usage limits. `"claude"` in the config names the binary if it is
neither on `PATH` nor where its installer puts it (`~/.claude/local`, npm's
and nvm's folders, Homebrew's: the first run and the doctor look there too,
and so does each run, so a program moved or updated is still found).

A model named `codex/<model>` (e.g. `"codex/gpt-6.2-sol#high"`) runs through
the Codex CLI (`codex exec`) on your own ChatGPT sign-in, in a Codex folder
of Longhand's own (`~/.local/state/longhand/codex`, or `"codexHome"`), so
your own Codex's AGENTS.md, memories, plugins, hooks and skills never reach
it. Sign in there once (Codex will not sign in to a folder that does not
exist yet, so make it first):

```bash
mkdir -p ~/.local/state/longhand/codex
CODEX_HOME=~/.local/state/longhand/codex codex login
```

The pass gets every Codex tool feature off, no web search, a read-only
sandbox, no user config, and the agent's own instructions in place of
Codex's. Codex cannot turn off its conversation tools (ask or message the
user, sub-agents), so a pass whose saved session shows any tool called, or
anything attached beyond the agent's instructions, Codex's own running notes
and your words, is dropped. The effort is `low` … `max` (not `ultra`, which
hands work to sub-agents). The ledger says 0 per pass; it counts against the
plan's usage limits. `"codex"` in the config names the binary.

A model named `antigravity/<model>` (e.g. `"antigravity/gemini-4-neon#high"`)
runs through Google's Antigravity CLI (`agy -p`, headless) on your own Google
AI sign-in, with a home of Longhand's own (`~/.local/state/longhand/antigravity`,
or `"antigravityHome"`), so your own `~/.gemini` rules, skills, plugins and MCP
servers never reach it. Antigravity keeps its sign-in in the system keyring,
so signing in once with plain `agy` serves both. The agent's instructions
become a custom agent with no tools of its own. Antigravity always offers two
(`manage_task`, `schedule`) and no setting turns them off, so a pass that
calls any tool is dropped. The effort is `low` … `xhigh` (the model's slug,
`gemini-4-neon-high`; `agy models` lists them). The ledger says 0 per pass; it
counts against the plan's usage limits. `"antigravity"` in the config names
the binary. Google's terms forbid other software from using its CLI sign-in
directly; running its own CLI headless with `-p` is a mode Google documents,
but Google has not said plainly whether a personal script may do so.

`fallbackModel` (e.g. `"claude-code/claude-opus-5-5#medium"`) answers a
pass the model in use could not: a usage limit, a sign-in gone, a pass
dropped for breaking the agent's rule. The model that failed is then passed
over for 30 minutes (`~/.local/state/longhand/fallback.json` says which,
until when, and why), so the passes after it go straight to the fallback. A
chat begun on the failed model goes on afresh on the fallback, with the
whole context and the chat so far, logged before it is sent. Evals never
fall back: they test the model they name.

```bash
ln -s "$PWD/agent/longhand-agent" ~/.local/bin/longhand-agent
longhand-agent install                       # opencode agent definition + folders
longhand-agent context --trigger open        # show exactly what the model would see
longhand-agent run --trigger open            # one pass over today's note
longhand-agent sections --tag intsem         # one project's notes across every day (JSON)
longhand-agent week --tag thesis [--write]   # the project's week: done, written, read, coming up, questions to bring (Alt+W in the sidebar)
longhand-agent context --trigger mention --hash <h>   # incl. that project's earlier notes
python3 tests/test_agent.py                 # offline, stub opencode
python3 tests/test_claude_route.py          # offline, stub claude
```

## The timer and the deadline store

`pomo` is a plain CLI, so Hyprland bindings work even when the bar is closed
(example bindings in `docs/plan.md`):

- `pomo start [focus|break|up] [minutes] [--for <deadline id>]`, `pause`,
  `resume`, `toggle`, `reset`, `skip`, `status`. `up` counts up instead of
  down; `--for 3` ties the session to deadline #3, so the log reads
  `focus completed · 25:00 · for #3 Essay draft`.
- `pomo deadline add <title> [--project <p>] [--link <url-or-path>] <when...>`
  with free-text dates ("next friday 17:00", "in 3 days"); also `set`,
  `list [--all] [--json] [--project <p>]`, `done`, `reopen`, `grade`, `hide`,
  `unhide`, `rm`, `next`, `when`.

## Pointing an agent at it

Everything is plain files plus one command, no daemon:

```bash
pomo report --json        # timer state, session counts, every deadline (incl. hidden) with status/done_at/grade
pomo deadline list --all --json
pomo status               # timer only
```

Files live in `~/.local/state/longhand/`:

| File | What |
|------|------|
| `deadlines.tsv` | `id<TAB>due_epoch<TAB>title<TAB>status<TAB>done_at_epoch<TAB>grade<TAB>project<TAB>link` — status is open / done / hidden; project and link may be empty (older lines stop after grade and read the same) |
| `pomo.log` | one line per event (`focus completed · 25:00`, `deadline #3 graded 7.5 · Essay`) — the history an agent reasons over |
| `state.json` | current timer, incl. `"for"`: the deadline id the running session is for (0 when none) |

Ids are stable and never reused, so a log line about `#3` always means the same
deadline. Each machine keeps its own store, and the stores agree through the vault the
notes already sync with: every change goes, field by field, into a log of the
machine's own (`<vault>/agents/longhand/deadlines/<host>.jsonl`, written by
that machine only, so the sync tool never sees two versions of a file), and
`longhand-check` brings each store to the newest value of every field in all
the logs — grades, hidden ones and deadlines with no line yet included
(`agent/dsync.py`, `pomo deadline put`). A `^dN` the store has not heard of
is adopted from its line, no id a note or a log holds is handed out again,
and a deadline that arrives before its note is given time before a missing
line counts as gone. Write through the CLI (`pomo deadline ...`), not to the files, so the
bar widget and the log stay in step.

The agent's proposals and the student's answers to them (`proposals.json`)
travel the same way, through `<vault>/agents/longhand/proposals/<host>.jsonl`
(`agent/psync.py`, run with each read of the dashboard's list): each field
its newest value, except that the student's answer outranks a machine's own
settling (expired, superseded, moot). A document proposed from a machine's
Downloads stays that machine's. Each machine numbers new items in a slot of
its own (from its host name, or `LONGHAND_SLOT`), so two never give one id to
two items; `"shareProposals": false` in config.json keeps the ledger local. Design notes for the agent side are in
`docs/student-os.md`.

What is said with the agent — in a block's margin, the day's chat, a note's
or a paper's, with the planner — is one conversation
(`<vault>/agents/longhand/conversation/<host>.jsonl`, `agent/convo.py`;
`docs/agent.md`, "One conversation"): each machine appends its turns to a
log of its own, every machine reads them all, and a turn says what it is
about (a task, a block, a day, a note, a paper). With each message the agent
is given what was said elsewhere about that message's subjects, and
elsewhere today, whatever the place, the day or the machine.
`longhand-agent conversation` says how it stands.
