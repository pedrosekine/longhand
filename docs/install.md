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

## Built: the gaps it left (2026-11-29)

- **The model, later.** Settings → The agent has a row for it, first in the
  section ("No model: the agent is off" · choose one; Enter or Space, as
  every row). It opens the sheet's model question in Settings' place
  (`ModelSheet.qml`, the same `SetupSheet.qml` in mode `model`), the model
  answering now picked; Esc goes back. `longhand-agent setup model --model
  M` changes only `model` and `variant` in the person's `config.json`,
  keeps the file as it was in `config.json.bak`, and writes the new one
  whole (a temporary file moved into place). From `none` to a model it also
  does what `setup write` leaves out with no model: Longhand's daily
  template when the config names none, and `longhand-agent install` (the
  agent's folders and definitions). The same model again changes nothing.
- **Windows and macOS.** PR #86's CI ran `first_run()` in the `--smoke`
  page pass on both, and it passed as it was; the new steps are in the same
  pass.
- **Signing in from the page.** `setup login --route codex|claude|opencode`.
  Claude Code's `claude auth login` opens the browser and takes the sign-in
  back on localhost, so it runs unseen, as Codex's does. opencode's
  `opencode auth login` asks which provider in its own prompts, so it runs
  in a terminal Longhand opens (Omarchy's floating terminal, else
  `xdg-terminal-exec`; Terminal.app on a Mac; PowerShell on Windows), and
  the runner waits for the exit code the terminal's script leaves. Then the
  sheet detects again and takes the model if it is signed in. Esc stops
  waiting.
- **The folder.** Tab in the typed path completes it as a shell does
  (`setup complete`: as far as the folders agree, their names listed when
  several are left; `~` kept; case ignored on a Mac and Windows). There,
  Finder's or Explorer's own picker is beside it too (Ctrl+B, or the row
  under the field), run by the runner as a program of its own (`setup
  pick`): a Mac's `choose folder` (osascript), Windows' folder dialog
  through PowerShell (PowerShell 7's, Explorer's own, when it is there),
  owned by a form kept on top so it is not behind the overlay. Never on
  Omarchy, which keeps the typed path. Qt Quick's `FolderDialog` was tried
  first: loading its module stopped the page on both hosts in CI.

## Built: the onboarding pass (2026-11-29)

From a second assessment of the first five minutes on each system. What it
found broken, and what changed:

- **A fresh install failed its own doctor.** `tools/install` without
  `--vault` writes no config on purpose, then ran the doctor, which called
  the missing config a failure, and the install exited 1. No config yet is
  now a fresh install ("not set up yet: Longhand asks where your notes are
  the first time it opens").
- **The page's keys reached past the sheet.** Ctrl+1, Ctrl+, Ctrl+/ and
  the rest opened panes over a page with no notes, and the seal and the
  date in the header were doors too. On a first run only the window's own
  keys reach the page (`Page.qml`, `setupKey`: close, zoom, full screen)
  and the header's doors are shut. From Settings the page's keys are as
  everywhere.
- **A typed path was taken on trust.** A typo surfaced only after the
  model's question, as an error whose Esc went back to the start. Enter in
  the path now has `setup check` look first: not there, it offers to make
  it ("No folder there yet"); a file or a relative path is said at once;
  an Obsidian vault typed by hand gets the daily-notes question as a listed
  one does. Esc goes back one step, from an error too, not to the start.
- **A vault Longhand wrote in before** (synced from another computer:
  `agents/longhand/` is there) is said to be kept, in the list and on the
  model's question.
- **A sign-in stopped left its program running**, holding its localhost
  port, so the next one could fail unseen; one that failed said nothing.
  Stopping it now stops Codex or Claude Code too (`firstrun._stoppable`),
  a sign-in that did not finish says so and why, and the address is shown
  in case no browser opened.
- **R looks again**, for a program installed or signed in while the sheet
  was open.
- **The sheet did not scroll**: with several vaults or a large zoom, "Not
  now" was out of reach. It scrolls, and follows the pick.
- **Model programs outside the PATH Longhand was started with** (a Mac
  app's short PATH, a program installed after Longhand): npm's global
  folder on each system (`%APPDATA%\npm` on Windows), Volta, mise, asdf,
  nvm's newest node, and Homebrew's on a Mac are looked in too.
- **With no model, the page said the wrong thing**: Ctrl+Enter answered
  "private: the agent sees nothing of this note", and the day's pane said
  "Nothing was said on this day" and "a past day" on today. Both now say
  the agent is off, no model chosen yet, and where to choose one.
- **macOS asked about notifications over the first run**, before the page
  had asked anything. The question now waits until there is a config.
- **The first page** says, once, in the status line: hold Ctrl (⌘) to see
  the keys, Ctrl+/ for all of them.

Looked at and left: Omarchy's shell picks up a new plugin by itself (it
watches its plugin folder and `shell.json`), so the page opens without a
restart; a Windows launcher running when `longhand install` copies it is
already said, and skipped.

## Built: installs that work everywhere (2026-11-29)

From a third pass over each system, the install read as a newcomer runs
it. What was broken, and what changed:

- **Omarchy: the bar widgets never reached the bar.** `tools/install` put
  the three plugins in `shell.json`'s `plugins[]`, but the shell draws a
  widget only from `bar.layout` (Omarchy's `PluginRegistry.qml`). They now
  go where `omarchy plugin enable` puts them, without the shell running:
  the manifest's section ("center" is beside the clock, `centerEnd`), after
  the section's anchor (the tray, the weather). A record already in
  `plugins[]` is left, nothing is put twice, the file is copied first. The
  doctor names a widget on but not in the bar, with the fix.
- **README's line failed on a Mac and Windows** (`tools/install --restart`;
  `--restart` is Omarchy's, and Windows needs `py`). README's Install is
  now numbered steps for each system, from what to have first to the one
  command; `--restart` is taken and does nothing off Omarchy.
  `macos/README.md` and `windows/README.md` lead with the plain command,
  and Windows' no longer says to edit `config.json` by hand.
- **Windows took any Python**: pip then failed on a Python older than
  3.11, and the next run took the broken `.venv` as it was. Too old, or the
  Microsoft Store's (whose Start menu entry Windows keeps out of sight), is
  refused, saying `winget install Python.Python.3.13` and `py -3.13
  tools\install`; a `.venv` made by one is made again.
- **Windows: a home with an accent broke opencode's sign-in.** Windows
  PowerShell 5.1 reads a script without a byte-order mark in the ANSI code
  page: `sign-in.ps1` is written with one.
- **Windows: `longhand uninstall` could not remove itself**, the
  `longhand.exe` in `~/.local/bin` it runs from, so the folder stayed on
  PATH. The running copy is moved out of the folder and deleted once it
  ends; uninstall quits the running Longhand first, as on macOS, and says
  what it leaves (the notes, the config, the state folder, `.venv`, the
  repo).
- **Windows: a Start-menu launch that failed said nothing** (no console).
  The host writes what it says to `~/.local/state/longhand/host.log` when
  it has no console, and a page that does not load shows a message box
  naming it.
- **macOS: uv took Homebrew's Python** when there was one, a framework
  build Longhand.app cannot make its own. `--python-preference
  only-managed`, as CI has it; a framework-build `.venv` is made again with
  uv's, saying so; uv is found where its installer puts it (`~/.local/bin`,
  `~/.cargo/bin`) before the Terminal's PATH has it.
- **A fresh install's doctor warned** about opencode, the route of a model
  not chosen yet: with no config, no model route is looked at.
- **Linux without Omarchy said it had installed everything**, with nothing
  to open. It now says Omarchy is needed and stops; the desktop entry has
  `TryExec=omarchy-shell`.
- **A second install undid the themed launcher icon** (it linked the entry
  over the file `tools/theme_icon.py` writes). With an Omarchy theme the
  install writes the entry in the theme's colours itself and installs the
  theme-set hook (`omarchy hook install`, which copies one file, the same
  each time); without one, a themed entry is left as it is.
- **Quiet minutes**: a line before Qt's download ("fetching Qt (PySide6,
  about 200 MB): a few minutes the first time"), pip kept quiet; output
  line-buffered, so a piped install reads in order.
- **Every install ends saying how to open Longhand again**: Omarchy's app
  launcher and the page's seal in the bar, and Super+Alt+= and
  Super+Alt+\ once bound (the first run offers them; later, Ctrl+/ → "Let
  the page keep these keys"); a Mac's `~/Applications`,
  the menu bar, Ctrl+Opt+= and Ctrl+Opt+\; Windows' Start menu, the tray
  (and where Windows hides it), Win+Alt+= and Win+Alt+\.
- Tests: `tests/test_firstrun.py` (the bar's layout, the BOM, no Omarchy,
  the themed entry, the last lines), `tests/test_doctor.py` (no route
  without a config, a widget not in the bar), `tests/test_start_menu.py`
  on Windows (a running copy uninstalled, what is left said). The
  macOS and Windows install paths themselves run only in CI.

## Built: the first five minutes (2026-11-29)

After the two questions, the newcomer knows what to do next:

- **No model program installed** used to say "install one" and not how.
  Under the model's question, each program not found has the one line that
  installs it on this system, for a terminal: Claude Code's own installer
  (`curl … install.sh | bash`, `irm … install.ps1 | iex` on Windows), Codex
  by npm everywhere, opencode's installer (npm's `opencode-ai` on Windows).
  Then R looks again.
- **Codex signed in already** still reads "not signed in for Longhand yet":
  the row now says why (Longhand keeps its own Codex sign-in, apart from
  yours).
- **The keys that open Longhand from anywhere**, on Omarchy, were bound only
  by the keys sheet's last row, which nobody found. When nothing opens the
  page yet (`hyprkeys.py state`) and there is a `bindings.lua`, the sheet
  asks one more question after the config is written: "Open Longhand from
  anywhere?" Enter keeps the keys (`hyprkeys.py adopt`, as the keys sheet
  does: `longhand.lua`, one line in `bindings.lua`, a copy kept first); Not
  now or Esc leaves them for the keys sheet. Not asked on macOS and
  Windows, which register theirs with the install.
- **The first note says what to do**, faintly, where the empty note is:
  write anything, it is saved as you type; with a model, Ctrl+Enter on a
  line asks the agent, and it can say how anything in Longhand works; the
  keys that open the page from anywhere, as the system has them (or where
  to give them); on Windows, that the tray may hide Longhand's icons under
  its ^. Only after the first run, only on today's empty note, and gone for
  good with the first thing typed (`welcome` in `page.json`, never in the
  vault or the note's text). The status line keeps its one passing word
  about holding Ctrl: a rotation of hints there would be a tour, and the
  note's words wait to be read and go with the hand (docs/hints.md).
- Tests: the live page's `first_run` keeps the keys through the fake
  `hyprctl` and reads `longhand.lua` and `bindings.lua` back, then checks
  the welcome is there, kept in `page.json`, and gone with the first key.

## Built: update, uninstall and a fresh install in CI (2026-11-29)

- **`longhand update`, the same on every system** (`tools/upkeep.py`).
  Until now nothing updated Longhand as a whole: on Omarchy the commands
  are links into the checkout but the plugins are copies, so a `git pull`
  left the page as it was; on macOS and Windows a Longhand running kept the
  old code, and a dependency changed needed `pip install` again. It
  refuses, saying what to do, a checkout with changes of the person's own
  (commit or stash them), on no branch, or on a branch that follows no
  remote one; then `git pull --ff-only`; on macOS and Windows it quits the
  Longhand running; then `tools/install --no-open` again, which is
  idempotent (the plugins copied, the links, `pip install -e` quietly,
  `longhand-agent install` when the config has a model, which refreshes
  the agent's definitions and still holds back a changed prompt that has
  not passed its eval cases; the person's `--no-autostart` and
  `--no-path` kept); then Longhand started again in the menu bar or the
  tray. On Omarchy nothing is restarted: the shell picks up a plugin
  changed in its folder, and the page reloads by itself. It ends with the
  doctor (the install's last step) and the commits, old → new.
- **A `longhand` command on Omarchy** (`cli/longhand`, linked with the
  others), so the words are the same everywhere: `longhand` opens the
  page, `longhand update`, `longhand uninstall`, `longhand doctor`.
- **`longhand uninstall` on Linux**, which had none. It takes away only
  what is Longhand's: the keys the page keeps in Hyprland
  (`hyprkeys.py release`: `longhand.lua` deleted, the lines `adopt` added
  to `bindings.lua` taken out and the person's own lines it commented out
  put back, `bindings.lua` backed up first); the three plugins out of
  `shell.json`'s `plugins[]` and `bar.layout` (the file as it was kept
  beside it) and their folders; the launcher's entry when it is a link into
  this checkout or the one `theme_icon.py` writes, the icon's link, the
  themed icons and the theme-set hook; the links in `~/.local/bin` that
  point into this checkout (a link into another checkout is left, and
  said); and the agent's definitions in opencode's folder. From a terminal
  it asks once (y/N; `--yes` does not ask).
- **What every uninstall leaves, said in the same words** on all three
  systems (`upkeep.left_behind`): the notes, the config, the state folder,
  Longhand's Python, the repo. macOS's said nothing until now; macOS and
  Windows also take the agent's definitions away now, as Linux does.
- **A fresh install in CI on each system** (`.github/workflows/tests.yml`):
  a clone of the tree, on a branch with a bare remote made in the job, is
  installed in a home of its own (`tools/install --no-open --vault`), the
  doctor run, then `longhand update` pulls a commit pushed to that remote
  and `longhand uninstall --yes` runs, and the job checks what is gone and
  what is left. Arch, with no `omarchy-shell` in the container
  (`LONGHAND_SKIP_SHELL_CHECK=1`, a `shell.json` made), as a step after the
  suite; Windows and macOS as a part of their own beside the suite and the
  page (`install`). The macOS one gets only uv first, as a newcomer does.
- Tests: `tests/test_install.py` on Linux, end to end in a home of the
  test's own: a copy of the repo as it is made a checkout with its own
  remote, a fresh install, the page keeping the keys, each refusal of
  `update`, an update that brings a file to the installed page, an update
  with nothing new, an uninstall that leaves `shell.json` and
  `bindings.lua` as they were before, and a second one with nothing to do.

## Built: Longhand on other Linux desktops (2026-11-29)

Linux without Omarchy's shell (GNOME, KDE, Sway, Xfce) used to be told
Omarchy was needed. An audit found the PySide6 host macOS and Windows run
already loaded, typed and saved on plain Linux; what it lacked was a tray,
an install, and an honest answer for the keys. Now `tools/install` there
installs the host (`linux/README.md`):

- **The install** (`tools/install`'s `linux`, in place of #89's refusal):
  the repo's `.venv` with uv's own Python (`--python-preference
  only-managed`), else a `python3.11` or newer, else what to get; `pip
  install -e windows` (the same package as Windows: its only other
  dependency, tzdata, does no harm); the config as elsewhere; `longhand
  install`; the doctor; the page; and how to open it again.
  `LONGHAND_QT_HOST=1` takes this path on Omarchy too, for a test.
- **`longhand install` / `uninstall`** (`windows/linux_desktop.py`, with
  `install()`/`uninstall()` as `shortcuts.py` has them): an app menu entry
  of its own name (`launcher/longhand-qt.desktop`, so Omarchy's is never
  written over), an autostart entry starting `longhand --tray`
  (`--no-autostart`), the icon, the six commands linked into
  `~/.local/bin` (`--no-path`); each entry names the venv's `longhand` by
  its full path. Uninstall quits the Longhand running, takes only what
  install made (an entry carrying `X-Longhand-Host`, a link into this
  venv, its GNOME shortcuts), and says what stays: the notes, the config,
  the state, `.venv`, the code.
- **The tray**: a QApplication on Linux, so Qt.labs.platform's tray and
  menus are Qt Widgets' StatusNotifierItems ("requires Qt Widgets" before).
  Stock GNOME shows none without the AppIndicator extension: there the
  window, the app menu and the keys are the way in, and the install says so.
- **The overlay is the page full screen**: no program can put a window
  above the others or place it on Wayland, and GNOME ignores "stay on top"
  on X11 too; every desktop honours full screen
  (`shim/Quickshell/PanelWindow.qml`). The window stays the default shape.
- **No keys from anywhere, on purpose**: Wayland has no portable way to
  hear a key in another program, so none is faked. The install prints how
  to bind `longhand toggle` (Super+Alt+=) and `longhand summon alongside`
  (Super+Alt+\) on GNOME, KDE, Sway and Hyprland; on GNOME, from a
  terminal, it asks (y/N, no by default) and writes the two custom
  shortcuts with gsettings under paths of its own. The keys sheet is told
  there are none of Longhand's to move (`linux_desktop.py keys`), so
  hyprkeys.py never writes Omarchy's `bindings.lua` there.
- **One Longhand**: a socket in `$XDG_RUNTIME_DIR`, asked before Qt is
  loaded, so `longhand toggle` from a key answers in about 60 ms; SIGTERM
  at the session's end quits as the tray's Quit does (what is typed saved).
- **Notifications** by `notify-send` under Longhand's name, sounds by
  `pw-play` or `paplay` (as on Omarchy); the window's app id is
  `longhand-qt`, the entry's name; the launchers run the scripts under the
  venv's Python with none of Windows' stand-ins (pyshim's `fcntl.py` would
  hide Linux's), and `pomo` is the bash one.
- **The doctor**: `_linux_desktop_rows` (the host, the commands, the app
  menu, the session's start; on Sway and Hyprland the `exec` line their
  config needs), chosen when there is no omarchy-shell.
- Tests: `tests/test_linux_desktop.py` (the entries, the links, a second
  install, uninstall leaving what is not its own, the running Longhand
  quit over its socket, GNOME's shortcuts through a played gsettings, each
  desktop's how-to, the keys sheet, notify-send, the doctor's rows, how
  the venv is made, the install's steps); `test_firstrun` (no
  omarchy-shell: this install). CI's "Linux desktop (page)" job, on
  Ubuntu with PySide6 from pip: the host's own `--check`, that test, and
  the page's smoke pass over the host, offscreen.

Not yet: a look on a real GNOME, KDE and Sway session (the tray, the full
screen overlay, the dock matching the window to its entry, where the
popups open); the keys sheet's words for keys from anywhere still say
Hyprland (`Shortcuts.js`, systemName); X11 needs `libxcb-cursor0`, which
PySide6 does not bring.

## Next

1. **One line to paste**: `install.sh` and `install.ps1` that fetch uv (which
   brings Python), download a tagged release, run `tools/install`, and open
   the page. Releases from tags rather than `main`, and `longhand update`
   then moving to the newest tag instead of pulling a branch.
2. **Downloads** for people who never open a terminal: a signed `.dmg` and
   `.exe` that ship only the runtime (Python, Qt, a launcher), with
   Longhand's code fetched as a release, so an app change never rebuilds the
   signed installer. Hosted on GitHub Releases. Needs an Apple developer
   account (signing and notarization) and a Windows signing certificate.
3. **opencode with no model of its own.** After `opencode auth login` the
   provider is there but `opencode.json` often names no model, and the
   sheet then writes `"model": ""`: the agent definition's own model
   (`opencode-go/…`), which may not be the provider signed in to. The sheet
   could offer that provider's models (`opencode models`, about 1.5 s).
4. The folder picker is untested by hand on a Mac and Windows: CI checks
   the command and what is done with its answer, not the dialog (it would
   wait for a click). Worth one look on each: that it comes up above the
   overlay. In Windows PowerShell 5.1, without PowerShell 7, the dialog is
   the older tree of folders.
