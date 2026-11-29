# Installing Longhand: the first run

Started 2026-11-29 from an assessment of what a newcomer goes through (the
student's question: "does Longhand already have an installer for Windows and
Mac so it is super easy to get it running?"). The answer was: one command on
each system, but only for someone with git, the right Python, a model program
signed in, and the patience to edit JSON. This file is the plan, what is
built, and what is next.

## What a great install needs

1. One line to paste, needing only what the system ships; later, a download
   to double-click for people who never open a terminal.
2. No JSON to edit: at most a few questions, each with its answer already
   picked.
3. It finds what is there: Obsidian's own list of vaults (`obsidian.json`)
   and each vault's daily-note settings (`.obsidian/daily-notes.json`); the
   model programs installed, and whether each is signed in.
4. The page works with no model: the agent comes later, and the install
   never fails for want of one.
5. It ends on today's note, not on a table of checks; what is only a
   feature to add is said as one.
6. Nothing overwritten without a copy kept; `uninstall` on every system.
7. One command updates the code, the plugins and the agent's prompts
   together.
8. A fresh install is tested on every system in CI.

Decided with the student (2026-11-29): the questions are asked **in the
page**, the first time it opens (not in the terminal), so the downloadable
installers later need no questions of their own; with no Obsidian vault,
Longhand **makes a new notes folder**; with no model, **the page only**, the
agent off until one is chosen.

## Built: the first run (2026-11-29)

- `longhand-agent setup detect | write | login` (`agent/firstrun.py`). It runs
  with no config, which is the point.
  - Vaults: where Obsidian lists them on Linux (also Flatpak and Snap),
    macOS and Windows, the open one first, then the most recently used.
  - Daily notes: kept as Obsidian has them, except two things Longhand
    cannot keep. Daily notes at the vault's top go in `Daily/` instead:
    nothing may be written under the daily folder, and the agent keeps its
    own files in the vault. A date format with words or folders in it
    (`dddd, MMMM Do YYYY`) becomes `YYYY-MM-DD`. The page says so and asks
    whether to point Obsidian's daily notes there too; the old settings are
    kept as `daily-notes.json.bak`.
  - Models: Claude Code, Codex and opencode, each with whether it is signed
    in, where that can be told without a run. Antigravity is not offered:
    Google has not said scripted use is allowed. Codex is signed in from the
    page (`setup login`, into Longhand's own Codex folder).
  - `write` never writes over a config that is there. `"model": "none"`
    keeps the agent off: the page does not offer it, and the runner refuses
    its passes, saying why. With no model, nothing of the agent's goes into
    the vault.
- The setup sheet (`plugin-page/SetupSheet.qml`), in the note's place when
  there is no config: where the notes are (a vault Obsidian lists, a new
  folder at `~/Longhand`, or another folder by its path), then Obsidian's
  daily notes when they need a word, then which model answers. ↑↓, Enter,
  Esc; the mouse works too. Then the page opens on today's note.
- `tools/install`: without `--vault` it writes no config, so the page asks;
  with `--vault`, the same config the page would write (the first model found
  signed in, else none). On Omarchy it switches the three plugins on in
  `shell.json` (a copy kept first). From a terminal it opens the page at the
  end (`--no-open` leaves it).
- The doctor: optional tools listed last, under "features you can add", not
  as warnings; a "none" model reads as the agent off.
- Tests: `tests/test_firstrun.py`; the live page walks the sheet by keys
  (`tests/page/run.py`, `first_run`).

## Next

1. **Choosing a model later, from Settings.** Today a "not now" can only be
   undone by editing `config.json` (or deleting it, which runs the first run
   again). Settings → The agent wants a row that opens the sheet's model
   question.
2. **One line to paste**: `install.sh` and `install.ps1` that fetch uv (which
   brings Python), download a tagged release, run `tools/install`, and open
   the page; `longhand update` and `longhand uninstall` on all three systems.
   Releases from tags rather than `main`.
3. **A fresh install in CI**, on each system.
4. **Downloads** for people who never open a terminal: a signed `.dmg` and
   `.exe` that ship only the runtime (Python, Qt, a launcher), with
   Longhand's code fetched as a release, so an app change never rebuilds the
   signed installer. Hosted on GitHub Releases. Needs an Apple developer
   account (signing and notarization) and a Windows signing certificate.
5. A folder picker on macOS and Windows, beside the typed path.
