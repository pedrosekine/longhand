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
  waiting, and so does leaving the question in Settings (the crumb,
  another page of Settings, Settings closed; 2026-12-09, it went on with
  no sheet to say so); the page put away does not.
- **The folder.** Tab in the typed path completes it as a shell does
  (`setup complete`: as far as the folders agree, their names listed when
  several are left; `~` kept; case ignored on a Mac and Windows). There,
  Finder's or Explorer's own picker is beside it too (Ctrl+B, or the row
  under the field), run by the runner as a program of its own (`setup
  pick`): a Mac's open panel (osascript; at first `choose folder`, which
  came up behind the overlay: below), Windows' folder dialog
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
  suite; Windows as a part of its own beside the suite and the page
  (`install`); macOS as the first steps of the suite's job (since
  2026-12-09: two macOS jobs per run, not three, so they stop queueing into
  cancellation). The macOS one gets only uv first, as a newcomer does.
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
  config needs), chosen when there is no omarchy-shell. The commands by
  this terminal's PATH (2026-12-09): linked into `~/.local/bin` with that
  folder off PATH, it warns, with the line for `~/.profile`.
- **Keys by full path** (2026-12-09): the install's how-to and the keys
  sheet name `~/.local/bin/longhand` by its full path
  (`linux_desktop.bound_as`), never `longhand` by name: a key runs with the
  session's PATH, which often lacks `~/.local/bin`, and GNOME and KDE do
  not expand `~`.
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
popups open). (The keys sheet's Hyprland words and X11's `libxcb-cursor0`:
below, "the same words everywhere".)

## Built: the one-line install (2026-11-29)

What a great install needs, item 1's first half: one line to paste, needing
only what the system ships.

- **`install.sh`** (macOS and Linux, POSIX sh: dash, and macOS's sh):
  `curl -fsSL https://raw.githubusercontent.com/pedrosekine/longhand/main/install.sh | sh`.
  It asks GitHub for the newest release (`releases/latest`; `LONGHAND_VERSION`
  names one, `LONGHAND_TARBALL` takes a `.tar.gz` instead, for tests and
  CI), fetches that tag's source into a temporary folder beside the copy,
  takes its one top folder, writes `RELEASE` in it (the tag, where it came
  from), and puts it in place: `~/.local/share/longhand/app`
  (`LONGHAND_HOME` moves it; nothing else of Longhand's is kept under
  `~/.local/share/longhand`, so the copy, `app.old` and the swap's
  temporary folder are on one filesystem and each move is a rename). Then
  that copy's `tools/install`. With no release yet it says so, and points
  at the clone.
- **Python**: on macOS, and on Linux without Omarchy's shell (chosen as
  `tools/install` chooses, `qt_host_wanted`), uv's own Python 3.13 (`uv
  python install`, then `uv python find --system`, `only-managed`; macOS's
  `/usr/bin/python3` stub is never asked), and uv itself from astral's
  installer when it is not on PATH nor in `~/.local/bin`. On Omarchy,
  Omarchy's `python3`. An update runs the copy's own `.venv` Python:
  nothing fetched.
- **The page opens at the end**: under `curl | sh` the script's input is
  the pipe, so `tools/install` would have thought no person was there; it
  is given `/dev/tty` when stdout is a terminal (GNOME's y/N for the keys
  reads it too), else `--no-open`. Arguments go through to it
  (`sh -s -- --vault ~/Notes`).
- **Run again, it is the update.** The newest release there already: said,
  and the install run again (idempotent), as `longhand update` does. Else
  the Longhand running from the copy is quit, the copy's `.venv` moved into
  the new one (the same path after the swap, so the venv's own paths, the
  editable install and the launchers stay right, and Qt is not fetched
  again), the copy there renamed `app.old` (the one before it removed), the
  new one renamed `app`. A failure before then leaves the copy as it was,
  its `.venv` put back. A git checkout there is refused (`longhand update`
  is its way); so is a folder of something else.
- **`install.ps1`** (Windows PowerShell 5.1 and PowerShell 7):
  `irm https://raw.githubusercontent.com/pedrosekine/longhand/main/install.ps1 | iex`.
  The same steps, into `%LOCALAPPDATA%\Longhand\app`, from the tag's `.zip`
  (Expand-Archive), TLS 1.2 asked for. uv from astral's installer in a
  PowerShell of its own (its `exit` would end the person's), then uv's
  Python 3.13, which `tools/install`'s checks take (not the Store's, not
  under `WindowsApps`). Before any move the Longhand running is asked to
  quit (`shortcuts.quit_running`, as `upkeep` does) and every program
  running from the copy waited for: Windows will not rename a folder one is
  in. All in one script block, so under `iex` an error is said and the
  person's PowerShell stays; run with `-File` it exits 1. ASCII only, for
  5.1's reading of a file without a byte-order mark.
- **`longhand update` on a release copy** (`tools/upkeep.py`): a `RELEASE`
  file and no `.git` is a release copy. On macOS and Linux it runs the
  copy's `install.sh` (`LONGHAND_HOME` the copy, `--no-open` and the
  person's earlier choices), the Longhand running quit first and started
  again after, as for a clone; then the releases, old → new. On Windows the
  Python it runs on is inside the folder to be swapped, so it quits the
  Longhand running, copies `install.ps1` to a temporary folder and starts
  it in a PowerShell window of its own, and returns; that window waits for
  it to end, updates, starts Longhand again and says old → new.
  `longhand uninstall` says it leaves "the copy of Longhand in …" (and the
  one before it) rather than the code.
- Tests: `tests/test_one_line.py` (Linux, under sh and dash when there):
  two tarballs of the tree in place of releases and a stand-in `curl` for
  GitHub's API; a fresh install, two swaps (`.venv` kept, one `app.old`),
  `longhand update` on the copy, the newest there already, no release yet,
  a download that fails, a tarball that does not unpack or is not
  Longhand's (the copy as it was each time), a git checkout and a foreign
  folder refused; then `upkeep.update` on a release copy with the installer
  and Windows' window played. CI runs the one line itself on Arch, Ubuntu
  (the PySide6 host, `sh` being dash), macOS (uv from astral, into a
  home of its own) and Windows (`powershell` and `pwsh`), from `git
  archive HEAD`, twice.

Not yet: `install.ps1` has run only in CI, and neither line by a person
on a fresh machine; the first release is cut after this lands (below).

## Built: opencode's model, chosen (2026-11-29)

After `opencode auth login` the provider is there, but `opencode.json`
often names no model, and the sheet wrote `"model": ""`: the agent
definition's own model (`opencode-go/…`), which may not be the provider
signed in to, so the agent's first answer could fail or go elsewhere.

- **What opencode can run** (`firstrun.opencode_models`, `setup models
  --route opencode`): `opencode models --standalone` (about 1.5 s; one
  `provider/model` a line, every provider opencode knows, the model's own
  name sometimes with a slash in it), kept to the providers in opencode's
  `auth.json` (all of them when none listed is one: a key in the
  environment signs in too), grouped by provider in opencode's order. The
  provider just signed in goes first (`--first`), and within a provider
  the model Longhand's agent definition names, when it is one of them;
  nothing else is reordered, and no model is named in Longhand's code. It
  prints `{"models": [...], "providers": [...]}`; no models when opencode
  is not there, fails, or takes more than 20 s. It never raises.
- **The row says so**: `setup detect` marks opencode signed in with no
  model of its own (`needsModel`), and its row reads "signed in; Enter
  picks which model".
- **The step**: taking that row, on a first run, from Settings → the model,
  or on coming back from opencode's sign-in, asks "Which of opencode's
  models?". "Looking…" while it runs; the list scrolls, typing narrows it
  (every word typed, in any order, case ignored), ↑↓, PgUp/PgDn,
  Home/End, Enter takes the model picked (`setup write --model
  provider/model`, or `setup model` from Settings), Esc goes back to the
  model question with opencode's row picked. With nothing listed it says
  so in one line and offers "Use opencode's own default" (`""`, as
  before). From Settings the model answering now is picked, and Enter on
  it changes nothing; Settings then says "Answering through opencode
  (provider/model)".
- Tests: `tests/test_firstrun.py` (a fake `opencode` printing two
  providers' models, colour and a warning among them, with one provider
  signed in; failing, too slow, not there; the subcommand), and the live
  page (`first_run`): the stub opencode first on the page's PATH, signed
  in to one provider in its own `XDG_DATA_HOME`, with no model of its own;
  the list, the filter, Home/End, Esc, then the model picked in the config.

## Built: the sheet, looked at (2026-11-29)

A design pass over screenshots of every onboarding screen, read as a
newcomer would.

- **Room for the selection bar**: the sheet is drawn `inset` (sp 10) wider
  than its words on each side, as Settings' rows are, so the bar no longer
  sits flush against them; the path and the model filter's boxes start
  where the bar does. From Settings → the model the words line up with the
  crumb, the whole column wide.
- **Where it is**: the seal, small and faint, over "Welcome to Longhand"
  (first run only); the subtitle on the first question only, with no count
  ("Two questions" was up to five); "1 of 3" beside each question, counting
  only the steps this run shows (Obsidian's daily notes while a vault that
  asks about them is picked, the keys when nothing opens the page yet).
- **Paths from `~`** (and `%USERPROFILE%` on Windows); a missing folder's
  path said once.
- **Plainer words**: "Where should the daily notes go?", with "Leave
  Obsidian as it is" first and picked (another program's settings change
  only when asked); "Who answers when you ask?", saying what that program is
  sent (today's note without its private parts, open to-dos, calendars,
  what the agent has noted; when you ask and when the page opens), starting
  on the first program signed in, never on one that needs a sign-in;
  opencode's list says "Signed in to … · N models"; the keys' question
  names the key, the file it writes is in the row's detail, and the rows
  are "Use these keys" / "Later (Ctrl+/ → last row)".
- **The programs not installed** are rows of their own under one caption,
  their names in a column, the line in the code face: Enter, C or a click
  copies it (the note's clipboard path), and "copied" shows beside it in
  the accent (2026-12-09: it was faint, at the line's end). "↑↓ choose"
  only with more than one row. One installed meanwhile is picked when the
  sheet looks again (R, or coming back to the window). With no program
  signed in no row is picked, and the line under the list says only "↓
  chooses · R looks again": Enter has nothing to take.
- **A sign-in whose browser did not open**: the address it printed is a
  line of its own under the explanation, in the code face; a click opens
  it, C copies it ("copied" in the accent). It was words in the
  explanation, neither clickable nor selectable.
- **The first page**: the status line's "hold Ctrl…" (cut off in the
  window, gone in 6 s) is a line of the welcome now, as is one honest line
  about what asking sends, or, with no model, that the agent is off and
  where to turn it on. The welcome starts just past the caret.
- **Settings → The agent** starts with the model; the eval words and lines
  show only once there are eval cases or a check has run.
- The sheet stays shown while `setup write` runs: the config could be read
  first, and the sheet came back reset for the keys' question.
- Tests: the live page's `first_run` walks the new defaults and checks the
  step marks, `~`, the path said once, what is sent, C on an install line,
  the keys' row, and the welcome's lines.

## Built: an install you can read (2026-11-29)

An audit ran every install as a newcomer would, each in a home of its
own, and read what it printed. The Omarchy one line printed 41 lines: a
`linked <path> → <path>` line for each of eight links, `same
longhand.page (91 files)` for each plugin (which reads as "nothing
happened" on a fresh install), the launcher entry "linked" then "wrote",
the theme-set hook "installed" on every run, fifteen of the doctor's `ok`
rows with full paths, and how to open Longhand last, in three lines that
ran into each other. Run again it said 31, and `longhand update` 34, "up
to date" twice among them. Now:

- **Signed in** (2026-12-09): the doctor's `claude sign-in` row (an
  `ANTHROPIC_API_KEY`, the Mac's Keychain item, else
  `~/.claude/.credentials.json`, as the first run looks) and `opencode
  sign-in` (its `auth.json`'s providers), beside Codex's and Antigravity's.
  Nothing is run and no secret read.
- **The doctor's summary** (`tools/doctor --summary`, what every install
  runs): "longhand doctor: all 16 checks pass" (or "15 of 16 checks
  pass"), then only the rows that warn or fail, each with its fix, then
  one line for the features that can be added and the command that adds
  them: on Arch (Omarchy) `sudo pacman -S --needed …` with the packages
  for what is missing, on Debian and Ubuntu `apt`, on Fedora `dnf`; on
  macOS and Windows `longhand tools`. Plain `tools/doctor` and `longhand
  doctor` list every row, as before. The exit code is the same.
- **Said once.** macOS and Windows listed the optional tools twice (the
  doctor's "features you can add", then the install's "not installed, and
  optional"), and named `tools/install --tools`, a path a one-line install
  does not have. The install's list is gone; `longhand tools` (the host's
  command, `tools/install --tools-only`) installs them, from a clone or a
  release copy alike; `--tools` at install still does. An xpdf
  `pdftotext` (Git for Windows' carries one) is a feature to add
  (poppler's), not a WARN for everyone with Git.
- **A line per step, only when it changed something**: "commands →
  ~/.local/bin (pomo, …)", "launcher → … (its icon in the theme's colours,
  again on each theme change)", "plugins → ~/.config/omarchy/plugins (page,
  timer, deadlines)" (`tools/install-plugins --brief`; run by itself it
  says each plugin as before, and an install that differs from the repo
  is said loud either way), "shell.json → the page at the bar's right; …"
  with the copy it kept. The theme-set hook is installed only when it is
  not there as it should be. Paths under the home are said from `~`. On
  another Linux desktop the commands, the app menu's entry (its icon and
  the session's start with it) likewise.
- **One block at the end**, the same shape on every system:
  ```
  Longhand v0.1.0 is installed.
  Open it: the app launcher (Super+Alt+Space, "Longhand"), or the page's seal in the bar
  From anywhere: Super+Alt+= the page, Super+Alt+\ as a window, once the page's first run binds them (or Ctrl+/ in the page)
  Update: longhand update · Remove: longhand uninstall
  ```
  The tag is the copy's `RELEASE` ("installed, from this copy" in a
  clone). On Omarchy, keys the page keeps already (its `longhand.lua`) are
  said as they are. On another Linux desktop, how to bind the two keys is
  said once, under one lead-in, with `longhand toggle` by name when the
  person's PATH finds it (the audit saw two lead-ins and the venv's full
  path twice). When the terminal the install ran in does not find
  `longhand` by name, the last line says so: install.sh passes the PATH it
  started with (`LONGHAND_PATH_BEFORE`), since it puts uv's folder first.
- **uv's installer**, when uv is not here, printed its own PATH advice and
  a WARN that uv was "shadowed", and wrote `~/.profile`, `~/.zshrc` (made
  when absent) and fish's `conf.d`, none of it said. It now runs with
  `UV_NO_MODIFY_PATH=1`, `UV_PRINT_QUIET=1` and `UV_INSTALL_DIR` (read in
  astral's `install.sh` and `install.ps1` of 2026-11-29), its output kept
  in a file and shown only when it fails, and the install says one line:
  "uv installed in ~/.local/bin, for Longhand; your shell's settings left
  as they are". Longhand finds uv by its path already. `uv python install`
  and `uv venv` run `--quiet`.
- **Qt's size**: "about 200 MB" was 681 MB of venv, 109 MB of uv's Python
  and 261 MB of uv's cache. It says "about 700 MB on disk, a few minutes
  the first time", and nothing when Qt is there. With uv here, `uv pip
  install` comes first (it was pip when the venv had one). install.ps1
  says "unpacking..." before Expand-Archive's quiet quarter-minute.
- **`longhand update`** runs the install with its output kept
  (`~/.local/state/longhand/update.log`) and says what changed ("Longhand
  updated: v0.1.0 → v0.1.1", or "Longhand is already the newest
  (v0.1.0)"), "the page reloads by itself" only when something changed,
  the doctor's rows that do not pass, and the block. When the install
  fails, all of it is said.
- **`longhand uninstall`** on a release copy says the copy and `app.old`
  with their sizes (the copy with Qt about 700 MB), the line that removes
  them (`rm -rf …`; on Windows `Remove-Item -Recurse -Force …`, to run once
  it has ended), and from a terminal on macOS and Linux asks whether to
  remove them now (No unless y; `--yes` never does, nor ever the notes or
  the config). The copies of `shell.json` it kept are said too.

Lines printed, before → after (each in a home of its own, from this
tree's `install.sh` with a tarball of it as the release):

| run | before | after |
|---|---|---|
| Omarchy, the one line, fresh | 41 | 15 |
| Omarchy, the one line again | 31 | 10 |
| `longhand update`, the newest already | 34 | 6 |
| `longhand update` to a new release | 33 | 7 |
| another Linux desktop (Qt), uv here | 45 | 18 |
| another Linux desktop (Qt), uv installed first | 57 | 20 |
| `longhand uninstall --yes` (Omarchy) | 18 | 20, with sizes and the line that removes the copies |

Tests: `tests/test_doctor.py` (the summary's first line and its counts,
only what does not pass, the exit code kept, the features' line with
pacman's packages, an xpdf `pdftotext` a feature to add),
`tests/test_install.py` (one line for the commands and for the plugins,
the summary, the block, nothing said when run again, the hook installed
once; the update's what-changed, its block once, the log kept),
`tests/test_one_line.py` (the release named at the end; the update's few
lines; astral's installer played by the stand-in `curl`, run with
`UV_NO_MODIFY_PATH`, quiet, into `~/.local/bin`, its chatter kept out, no
shell's settings written, and its failure shown; uninstall's sizes, its
`rm -rf` line, the y/N), `tests/test_firstrun.py` (the block's shape on
each system, the hook not installed again), `tests/test_linux_desktop.py`
(the keys said once, by name).

Not yet: the macOS and Windows transcripts were read in CI's logs only;
the block's wording there is untested by a person.

## Built: the first day with a model (2026-11-29)

An audit of a newcomer's first day, in a sandbox with fake models, found
the agent's first hours read as broken or as someone else's setup.

- **A failed ask says why, and stays.** The header said "the agent could
  not run — Invalid API key · Please run /login" for six seconds, and
  nothing was left beside the note. Now the reason is in plain words
  (`sayPlanError`: a sign-in refused, a key expired, out of credit, a
  rate limit, the network, a model not found, a program not installed)
  and, when it is the person's to fix, ends with "· Settings (Ctrl+,) →
  the model" — also for Codex, whose own message names a terminal command
  Settings already runs. The runner records "could not answer" in the
  block's conversation, as a chat's failure always was, also when the
  route cannot start at all (Codex not signed in raised before anything
  was recorded); the block's gutter mark is drawn in the urgent colour,
  and Ctrl+Enter opens the conversation with the failure in it, the
  model's own words small under the plain ones. The raw line stays in the
  transcript, the run's record and the page's log.
- **An ask is never met with silence.** The prompt keeps `""` as a valid
  answer (its eval cases rely on it), so the runner says `quiet: nothing
  to add` on stderr when a block's ask comes back empty, and the page says
  "the agent has nothing to add to this".
- **No review and no check-in on day one.** `review --if-due` wrote a
  week of zeros on the second opening; it now waits until the agent's
  first answer (a run, a chat or the day's conversation that reached a
  model) is seven days back. The weekly check-in waits until the page's
  first recorded use (the first line of `usage.tsv`) is a week back, or a
  week was answered already.
- **The author's defaults stay the author's.** The first config took
  `config.example.json` whole: four languages (so the payload told the
  model the person also uses German, Portuguese and Spanish) and
  `~/Downloads` as the inbox, scanned unasked. `make_config` now writes
  the system's language (LANGUAGE, LC_ALL, LC_MESSAGES, LANG; else
  Windows' UI language or a Mac's AppleLocale), with English beside it,
  or English alone, and an empty `inbox`.
- **Left as is**: `longhand-agent install` writes the agent files into
  `~/.config/opencode/agent/` whatever the model. Every route reads its
  instructions from there (`agent_def`), and that installed copy is what
  the eval gate holds back until a changed prompt passes, so Claude Code
  and Codex need it too. The prompts still call the person "the student",
  which may not fit; out of scope here.
- Tests: `tests/test_agent.py` (a failed ask and a route that cannot
  start leave the turn; the quiet line), `tests/test_loop.py` (no review
  in the first week, nor from a failed run), `tests/test_checkin.py`,
  `tests/test_firstrun.py` (languages from the locale, no inbox),
  `tests/tst_queue.qml`, and the live page: a failed ask's plain words and
  its turn, the plain words for each route's failures, and "nothing to
  add".

## Built: the folder picker, looked at (2026-11-29)

No one could sit at a Mac or a Windows PC to see the picker come up, so CI
does it, on the desktop GitHub's macOS and Windows machines have:
`tests/picker_check.py`, after the page test in the `page` jobs.

- **What it does.** A stand-in for the overlay, opened as the host opens it
  (`windows/shim/Quickshell/PanelWindow.qml`: frameless, kept on top, a
  tool window over the screen; on a Mac `cocoa.configure_overlay`'s level,
  101, and `activate_app`). Then the real `setup pick`
  (`firstrun.pick_folder()` running `pick_command()`), so the system's own
  dialog appears. Once it is up, the windows are read front to back
  (Windows: `EnumWindows`' z-order; a Mac: `CGWindowListCopyWindowInfo`,
  by owner pid, layer and bounds, which need no Screen Recording
  permission) and the dialog must be in front of the stand-in. A picture
  of the screen is kept. Then the dialog is closed with no click (Windows:
  `WM_CLOSE`; a Mac: Escape) and `pick_folder()` must say `""`; and once
  more answered OK (Windows: `IDOK`; a Mac: Return), when it must say a
  folder that is there. On Windows all of it with Windows PowerShell 5.1
  and with PowerShell 7 (`LONGHAND_PICK_SHELL` names the one to run). A Mac
  without Accessibility for that Python would be closed by stopping
  osascript instead, and the OK round left out; CI's has it. On Linux it
  says skip: there is no system picker (the path is typed).
- **What it saw on a Mac: behind.** `choose folder`'s panel came up at
  layer 8 (the modal panels' level), under the overlay's 101: on a real
  Mac the person would have asked for the picker and seen nothing. Now the
  same Finder panel is asked for by AppleScriptObjC (`NSOpenPanel`, a
  folder, New Folder there, "Where are your notes?") and lifted to level
  102. Set before `runModal`, the level was put back to 8 (CI, the second
  try); a timer in the modal run loop sets it once the panel is up. CI
  then saw it at 102, in front; Escape closed it (`""`), Return took
  `~/Documents` — so the panel has the keys too.
- **What it saw on Windows: in front, as built.** Both PowerShells' dialogs
  are topmost (owned by the form kept on top) and above the overlay:
  Windows PowerShell 5.1's is the older "Browse For Folder" tree,
  PowerShell 7's Explorer's own "Select Folder". Closed, `""`; OK, the
  folder it starts in (`Desktop` in 5.1, `Documents` in 7).
- **The pictures** are the run's artifacts, `picker-macos` (`picker.png`)
  and `picker-windows` (`picker-powershell.png`, `picker-pwsh.png`), on
  every run of the `page` jobs, whatever it found: the Actions run's page,
  Artifacts.

## Built: the same words everywhere (2026-11-29)

From a fourth assessment of the install and the first run on each system
(Gemini's, checked against the code first: what it found already fixed,
or not so, was left).

- **One vocabulary.** `longhand doctor` was Omarchy's only (macOS, Windows
  and other Linux desktops had `longhand-doctor`): the host has it now,
  running the venv's own `longhand-doctor`. `longhand tools` was everyone's
  but Omarchy's: there it says pacman's line for the features the doctor
  lists (`tools/install --tools-only`). The host's `--help` on Linux said
  the Start menu; it says the app menu.
  `longhand doctor --summary` (2026-12-09) passes the summary's flag on,
  from Omarchy's command and the host's; `longhand --version` and `-V` are
  `longhand version`, the words a command is first asked in.
- **Uninstall asks first, everywhere.** Omarchy's asked (y/N); macOS,
  Windows and other Linux desktops quit Longhand and removed its entries at
  once. All four now ask the same question from a terminal
  (`upkeep.declined`; No unless y, "nothing removed"); `--yes`, or no
  terminal, does not ask. On Windows `longhand.exe` has no console input
  of its own, so it does not ask there yet (below: the console split).
- **Other Linux desktops are not Hyprland.** The host tells the page which
  desktop it is on (`LONGHAND_DESKTOP`: gnome, kde, sway, hyprland, other;
  Omarchy's shell sets none), and the page's words follow: the keys sheet
  names GNOME's (KDE's, Sway's, "your desktop's") keys, not Hyprland's
  (`Sc.useDesktop`); the first note's welcome says to bind `longhand
  toggle` in the desktop's keyboard settings, not the keys sheet's last
  row, which offers nothing there; Settings' pointer row no longer
  compares itself to Hyprland's; export's look is "your desktop's
  colours"; the first run never asks about Hyprland's keys.
- **X11 without `libxcb-cursor`** (which PySide6 does not bring) stopped
  the host inside Qt, with nothing an app menu launch shows. The host now
  looks before Qt (`linux_desktop.display_problem`: only when Qt will take
  X11) and says what is missing and the line that adds it (apt, dnf,
  pacman or zypper's), on stderr and as a notification; the doctor's
  "display (X11)" row fails with the same line, so the install's summary
  says it too.
- **Windows fetches Qt with uv** when uv is there (install.ps1 brings it),
  as macOS and Linux do; pip only without it.
- **macOS**: Info.plist's version is the release's (`RELEASE`), else
  `macos/pyproject.toml`'s; it was 0.1.0 whatever was installed. The
  commands' line names only those linked now, and its PATH note is judged
  against the person's PATH (`LONGHAND_PATH_BEFORE`, not the one install.sh
  put uv's folder in front of), and left to the install's last block when
  the install runs it.
- Tests: `tests/test_linux_desktop.py` (when X11 is wanted, the missing
  library and its line, nothing on Wayland; the question: no, nothing, y,
  `--yes`, a pipe; this desktop's uninstall answered no; both commands'
  words), `tests/test_macos_shell.py` (the version).

Looked at and left:
- **`longhand.exe` as a console program.** It is a GUI-subsystem program
  (no console window from the Start menu), so from PowerShell the prompt
  comes back before what it prints. A console `longhand` beside a
  windowless `longhandw` for the Start menu and the session's start is the
  fix, and touches the shortcuts, the update and install.ps1; it needs a
  Windows machine to look at, not only CI.
- **The update runs the installed copy's `install.sh`**: only the
  download and the swap are the old copy's; the new release's
  `tools/install` is what installs, so a fix there arrives with the
  release that brings it.
- **The LaunchAgent starting Longhand while the install opens it**
  (macOS): the second start is told over the socket, as any second
  `longhand` is; not seen to race in CI. (It did race, on a person's Mac:
  "one Longhand, however it is started", below.)
- **Already so**: the notifications question waits for a config; Qt's size
  is said before its download; Windows' Start-menu launch writes
  `host.log`; README's Install has each system's steps.

## Built: the first day, undone and found (2026-11-29)

The assessment's second tier, checked the same way.

- **The notes' folder, later.** A wrong folder on the first day could be
  undone only in `config.json`. Settings has a section of its own, "Your
  notes", between the calendars and the agent: where the notes are and
  where each day's note goes; Enter (or "another folder") asks the first
  run's question again (`ModelSheet.qml` in view "notes", `SetupSheet.qml`
  in mode "notes"), the folder used now marked "your notes now" and taken
  as it is; Ctrl+Shift+F (or "open it") opens the folder in the system's
  file manager. `longhand-agent setup vault --vault P [--create]
  [--daily-dir … --format …] [--obsidian]` changes only `vault` and `daily`
  in the person's config (`config.json.bak` first, written whole), its
  daily notes worked out as `setup write` does; then the new folder made
  ready as a first run makes it (`install` with a model, else the daily
  folder). Nothing in the folder used until now is moved or removed, and
  the sheet says so.
- **Back from installing a model program**, the sheet looked again only on
  R. It looks again whenever the window becomes the active one, on the
  notes' and the model's questions (`Qt.application.state`), as R does.
- **A folder picker on other Linux desktops**: kdialog on KDE, else
  zenity, else kdialog, when one is there (`firstrun.linux_picker`; only
  with the PySide6 host, which says its desktop; never under Omarchy's
  shell, which keeps the typed path). `setup detect` names the picker for
  the page ("the file chooser"), so the path's row and Ctrl+B are offered
  only where it is.
- **Windows PowerShell 5.1's picker** was the old "Browse For Folder"
  tree. It is Explorer's own dialog now, as PowerShell 7's is: IFileDialog
  with FOS_PICKFOLDERS, compiled by Add-Type and owned by the same form on
  top, the script passed as `-EncodedCommand` (the C#'s double quotes do
  not survive a command line); the old dialog when that cannot compile.
  `tests/picker_check.py` looks at it on CI's Windows machine.
- **README** says macOS, Windows and Linux first; Omarchy is where it
  lives in the shell.
- Tests: `tests/test_firstrun.py` (`set_vault`: made, the rest of the
  config kept, the copy, the same folder again, an Obsidian vault's daily
  notes, a relative path and no folder refused, no template with no model;
  `setup vault` end to end; the pickers: zenity, kdialog on KDE, none, the
  name; 5.1's IFileDialog script, 7's dialog), the live page (Settings →
  Your notes: said, Esc, another folder typed, made, taken, back in
  Settings with the new folder said, the old one left).

Looked at and left:
- **A first-day guide that stays** past the first key: the welcome's lines
  go with the hand on purpose, Hold Ctrl and the keys sheet (Ctrl+/) are
  always there, and a rotation of hints would be the tour `docs/hints.md`
  decided against.
- **A test ask when a model is chosen**: it would spend the person's
  tokens, and a failed first ask now says why in plain words and where to
  fix it ("the first day with a model", above).
- **Distribution without a terminal** (a signed `.dmg`, a Windows
  installer and winget, Homebrew, AUR, Flatpak): below, Next. Each needs an
  account or a certificate of the author's, and Flatpak's sandbox would
  keep the agent from the model programs it runs.

## Built: one Longhand, however it is started (2026-11-29)

A first install of 0.1.0 on a Mac left two Longhands, both
`Longhand.app`, started in the same second: the login item (`launchctl
bootstrap`, RunAtLoad, `--tray`) and the page the install opened a moment
later (`open` on the app). Each asked the socket whether one was running
(300 ms), neither was listening yet while Qt and the page loaded, so each
listened, the second removing the first's socket file first: the first
went on unreachable (no `longhand quit`, no timer notifications), with its
own menu bar items. The check was asked before the act, on every host.

- **A lock before the question** (`longhand_host.the_one`): a `QLockFile`
  beside the socket (`~/Library/Caches/Longhand/longhand-<hash>.lock` on
  macOS, in /tmp until 2026-12-09; in
  `$XDG_RUNTIME_DIR` on Linux, the person's temporary folder on Windows,
  where the name is a pipe's), so per person and per config, a sandbox's
  its own. Taken before Qt on macOS and Linux (after the app on Windows,
  where the pipe needs one), held while Longhand runs, let go after the
  socket closes. A Longhand that cannot have it is not the one: it hands
  what was asked to the one with it once that one answers (within 30 s;
  Qt and the page took more than 15 on a busy Windows), and ends;
  `--tray` asks nothing and ends once one answers. Only the one with the
  lock removes a socket (then only one left by a Longhand gone).
- **`longhand quit` with the lock free** finds none running and starts
  none; with it held by one starting, it waits for it and quits it.
- **A Longhand that crashed** leaves its lock: stale, since its process is
  gone (QLockFile looks; never stale for its age, a Longhand runs for
  days), and taken over by the next.
- **A Longhand that holds the lock and does not answer** (hung before it
  listens; 2026-12-09, the next said nothing for 30 s and ended): in a
  terminal "waiting…" after 3 s; at 30 s which one (its pid), how to end
  it and what that may lose, in the terminal or as a notification off one
  (`unanswered`). From a terminal on a Mac or Linux it asks first whether
  to ask that one to quit (SIGTERM, which a Longhand answers by saving and
  quitting) and starts afresh once it has (`start_fresh`); never a kill
  outright, and not on Windows, where that is the only way. One that
  hangs after it listens still takes the message (the socket's backlog)
  and is not told apart.
- **From a terminal on a Mac** `longhand` lets go of the lock before it
  becomes Longhand.app (`through_app`), which takes it itself; a Longhand
  starting already gets the page instead, and no app is opened.
- **The install opens the page with the venv's `longhand`**, not `open` on
  the app (macOS): handed to the login item's Longhand as it starts. The
  update's restart (`--tray` beside the LaunchAgent the install loaded
  again) is one Longhand the same way. Windows' and Linux's installs start
  nothing with the session until the next one (the Run key, the autostart
  entry), so only their page is started; it is the same host, lock and
  all.
- Tests: `tests/test_one_longhand.py`: three hosts started at once on a
  sandbox (`--tray`, `longhand`, `longhand summon`), offscreen, no keys from
  anywhere: one stays, handed both pages (`LONGHAND_HEARD_LOG`, what the
  host acts on), the others end with 0; a `longhand` told; `longhand
  quit`, its lock and socket gone; `quit` with none running; a lock
  held by a process that never answers (said with its pid; from a pty,
  asked, it quits and a new one starts); a Longhand killed, its lock
  taken over. On the code before, all three stayed.

## Built: buttons for the mouse (2026-11-29)

Tried on a Mac: "should we have buttons for next and skip?" Each step was
a list where a click or Enter on a row is the step forward, and going
back, skipping and the rest were keys named in small print at the foot
("Esc back"). Nobody on a Mac looks for Esc. Each step now has buttons
under the list, its key on each (KeyCaps, as the margin's are drawn), so
the hand learns the key:

- **Back · Esc** on every step but the first, and from Settings back to
  Settings. While a sign-in runs it is **Stop waiting · Esc**, what Esc did.
- **Not now** on the steps that can be left: the model (**S**, its new
  key; "Not now" is no longer the list's last row, and with no program
  ready the question starts on no row instead of on it) and Hyprland's
  keys (Esc there, as before; the "Later" row's words are the question's
  line now). Obsidian's daily notes keep their two rows: "Leave Obsidian
  as it is" is the skip, and the answer Enter takes.
- **Continue · Enter** only where a path is typed, quiet while there is
  nothing typed or it is being looked at. A choice step has no Next: the
  row clicked is the answer.
- **Try again · Enter** and **Back** on an error, whose words no longer
  end in "Enter tries again, Esc goes back".
- "Another folder" under "No folder there yet" was Back by another name:
  gone. The notes' folder needs no new default: "A new notes folder"
  (`~/Longhand`) is the one-click answer; `setup detect` stopped when a
  file had that name, and passes over it now (`firstrun.new_folder`).
- The buttons sit just under the list and stay there: a short window or a
  large zoom scrolls the list above them, a hairline between ("Not now"
  out of reach, above, cannot come back), and they stack when the two
  sides do not fit. Their colours are the page's; the hand's hover and
  press marks only while the hand is on the mouse; a click never takes
  the keys from the list or the path. The foot's keys line says only what
  no button does (↑↓, Enter on a row, R, C, Tab).
- The sheet now lies over the note's own Flickable (`z: 1`), which Page.qml
  keeps shown under it: its MouseArea took clicks on the sheet's right
  half, so Continue, Not now and Try again did nothing to a mouse.
- Tests: the live page (`first_run`) clicks Back, Continue, Not now and
  Try again through the window as a hand does and checks the same answers
  as the keys, where the keys are after, no buttons on the first question,
  and Back only from Settings (S nothing there); `first_run_keys` takes
  Not now by S, and on Omarchy the keys' Not now by Esc;
  `test_firstrun.py` the file named Longhand.

## Built: a new version, said in the app (2026-11-29)

The product owner, on a Mac with v0.1.0: "How do I know about a version
update of the app? How do I know about what has changed?" Nothing said
either: `longhand update` in a terminal was the only way, and what changed
was in commit messages.

- **Which version** (`tools/updates.py`, `longhand version` on every
  system): a release copy's RELEASE (`tag=v0.1.0`), a clone's `git
  describe --tags`. Settings → Updates says it, and the menu's "About
  Longhand (v0.1.0)".
- **The look**: one GET of GitHub's `releases?per_page=10` (its newest
  published one, not a draft or a pre-release, is the one-line install's
  `releases/latest`; the rest are kept for their notes), a User-Agent of "Longhand" and nothing else; at most
  once a day (when the page opens, and hourly while Longhand runs, which
  asks nothing until a day has passed); a failure is silent and counts as
  the day's look. Kept in the state folder's `updates.json`. Settings →
  Updates says exactly that, and turns it off (`updateCheck` in
  settings.json); "look now" and Check for Updates… ask when asked, on or
  off. A clone is compared by its newest tag, so a developer ahead of the
  release is not nagged, and is told of the next one.
- **Saying it**: a quiet line under the date ("Longhand v0.2.0 is out ·
  what's new · update · not now", `UpdateLine.qml`). Its "not now" puts it
  away until the day turns or Longhand starts again (2026-12-09: it skipped
  the version, as the card's Skip this version does, `--dismiss`).
  What's new (Ctrl+Shift+N, `WhatsNewSheet.qml`) is a small card over the
  middle, as the switcher is: the release's notes from the API's answer
  (several versions behind, each one's under its heading, newest first;
  a "look now" that finds one turns the card into that release's),
  Enter updates, O the release on GitHub, Del not this version, Esc or a
  click outside closes. The host's menu: About Longhand (v…), Check for
  Updates…, Update to v…; on a Mac About and Check for Updates… are in
  the app menu too (Qt's AboutRole and ApplicationSpecificRole), and
  What's New in Help.
- **Updating from the app**: `longhand update --from-app`
  (`upkeep.start_app_update`) starts `longhand update` in a session of its
  own (detached on Windows) and answers at once; that process quits the
  Longhand running, as from a terminal, so it is not taken along. What it
  says goes to `update-app.log` (the install's whole output after it), how
  it ended to `update-result.json`, written before Longhand starts again
  — with its window open this time, so what is new is seen. A refused or
  failed update is said under the date with the log's path until seen;
  one at a time (`update.lock`). On Windows a release's swap goes on in
  its PowerShell window, as it does from a terminal. On Omarchy nothing is
  quit and the page reloads by itself when the plugins are copied, as
  after `longhand update` in a terminal, so the in-app update is offered
  there too rather than a command to type.
- **What's new, once**: `CHANGELOG.md` at the top of the repo, for
  people, a few lines a version, an "Unreleased" section at the top. The
  first time the page opens after the installed version changed, its
  section, once (`seen` in updates.json). With nothing seen yet it shows
  only when app.old (the copy an update keeps) was another release: a
  first run is not greeted by a changelog, an update from v0.1.0 (which
  had none of this) is.
- Tests: `tests/test_updates.py` (versions and the comparison; which
  Longhand; once a day, a failure silent, off asks nothing, asked now
  asks; the request's address and headers, to a server of the test's
  own; the line and "not now"; what's new once; CHANGELOG.md; the update
  from the app: detached, one at a time, its end before Longhand starts
  again, why it failed), `tests/tst_notes.qml`, and the live page
  (`tests/page/run.py --updates`: the line, the card, Del, Ctrl+R, the
  look off, what's new once, a failed update; `LONGHAND_UPDATES_URL`
  points every page test at a file, never at GitHub).

Looked at and left:
- **A release workflow.** `.github/workflows` has only the tests; a
  release is made by hand (below), its notes now CHANGELOG.md's section
  (`tools/updates.py --changelog vX.Y.Z`), not GitHub's generated list of
  PRs. A workflow would only run the same two lines.
- **Updating by itself.** Never: the person chooses, and the line can be
  put away.

## Built: the update card (2026-12-05)

Pedro, on v0.7.0's What's new: "this update screen is not a great
experience." The card was CHANGELOG.md's bullets as they were written, a
dozen long sentences none above another; Update was a faint word in a
foot of faint words, the same weight as Esc; a git clone's hint showed to
everyone; once chosen, the update said one line under the date; and after
it, the same notes again. Of four sketched directions (a release card, the
notes as a page, a download in the background with a tour, Settings
rebuilt) he picked the card and Settings.

- **A shape for the notes** (CHANGELOG.md's head says it): under each
  version's heading one line, its headline; then `### Highlights` (three at
  most), `### New`, `### Keys`, `### Fixed`; each item starting with its
  point in bold. `tools/updates.py` lays a section out (`outline`: title,
  groups, each item's `lead` and `text`), and `longhand version --json`
  carries it: `outlines` for every version past this one, `history` for
  the versions to step through (the releases past this one as the look
  kept them, then CHANGELOG.md's up to this one). Notes in the old shape,
  or GitHub's own words, are one group of items with no lead, drawn as
  they are. Keys in backticks are drawn as keys (Notes.js, `styled`).
- **The card** (`WhatsNewSheet.qml`): a label and the versions
  (UPDATE AVAILABLE · v0.6.0 → v0.7.0), the headline, one line on it
  (released when, how many changes, how the update goes), the highlights
  a point each with its sentence under it, the rest under "All N
  changes" (Tab). Buttons that say their keys (`PageButton.qml`): Update
  now (Enter, the one filled), Later (Esc), Skip this version (Del),
  GitHub (O).
- **While it updates**: the card stays, and says each step: what you
  typed saved (the page's flush, before anything starts), getting the
  version, installing, opening again (or the page reloading). `upkeep`
  writes the step it is on to the state folder's `update-progress.json`
  (`step`, only for an update chosen in the page); the page reads it every
  1.5 s while it waits. A step that stops is marked, with why, the log
  (L) and Try again. The line under the date or Settings' Update now open
  the card for it.
  One that did not start (`--from-app` said why) shows no steps, only
  why: a tick by "saved" and a stop at "Getting" said something was done
  (2026-12-09).
- **Its keys**: the card keeps them, and a key that takes them elsewhere
  or opens something over the middle (Ctrl+1/2/3, Ctrl+, Ctrl+/, the
  switcher…) closes it first, then does what it does: they moved the
  keys behind the card, still over them (2026-12-09).
- **After it**: "You're on v0.7.0", its headline and highlights, Back to
  writing. From Settings or About it is "What's new" in the version
  installed; ← and → step to the versions before and after it.
- **Settings → Updates**: a card for where this Longhand stands (a newer
  one out, its headline, What's new and Update now; or the newest, and
  Look now), the daily look as before, and Recent versions, a line each
  (its headline, "yours", "new"), each opening its card.
- Tests: `tests/test_updates.py` (`laid_out`: the outline, old notes,
  CHANGELOG.md's v0.7.0 in the shape, history, the steps written as they
  go and cleared for the next), `tests/tst_notes.qml` (keys styled,
  highlights split from the rest), and the live page (the headline, the
  highlights folded and Tab, the buttons' order, ← →, "You're on", the
  stopped update's card, a step on its way).

## Built: how it updates, a choice (2026-12-09)

What the update card left for later, as the sketch for Settings had it
(three cards: tell me, get it ready, install on quit). Pedro asked for it
on 2026-12-09.

- **The choice**: Settings → Updates, "How it updates", a row of three
  (`SettingChoice`; ←→ on its row, Enter steps round), kept as
  `updateMode` in settings.json: `tell` (the default: the line under the
  date, nothing downloaded until the person chooses), `ready`, `quit`.
  On Omarchy the third reads "Install on close".
- **Got ready** (`longhand update --prepare`, `upkeep.prepare`): once the
  look has seen a newer release and the mode is `ready` or `quit`, the
  page (Updates.qml, `prepareIfDue`) asks for it, again an hour after one
  that could not be. In a release copy the release's archive (the
  installers' own: .tar.gz, or .zip on Windows) is downloaded into the
  state folder's `ready/`, checked to be a release of Longhand's (one
  folder, `tools/install` in it), and kept apart from the copy running;
  in a clone it is `git fetch`. `update-ready.json` says what is ready
  (`tag`, `kind`, `file` or `commit`); `longhand version --json` says
  `mode`, `ready` (only while still the newest seen and newer than this
  one) and `preparing`. The update then installs from the archive
  (`LONGHAND_TARBALL`, `LONGHAND_VERSION` to install.sh / install.ps1) or
  merges the commit fetched (`git merge --ff-only`): nothing downloaded,
  the card's step says "downloaded already". Taken, or replaced by a newer
  release, it is let go of (`clear_ready`, `tidy_ready`).
- **What it says**: the line under the date "Longhand v… is ready, one
  restart to finish · what's new · restart · not now"; the card "READY TO
  INSTALL", Restart to update (Update now on Omarchy, where nothing
  restarts). Set to install on quit, the line says nothing while it gets
  ready and waits (a week at most), unless it could not be got ready.
- **Install on quit**: the host (windows/longhand_host.py,
  `update_on_the_way_out`), once its loop has ended and its socket and
  lock are let go of, asks `upkeep.after_quit`: with `quit` chosen,
  something ready, and no update that failed unseen, it starts
  `upkeep.py app-update --after-quit PID`, which waits for the host's
  process to end, then updates without starting Longhand again; What's
  new shows the next time it opens. Only the person's Quit (the menu's,
  Cmd+Q, the page's Ctrl+Q and Settings → Quit): `longhand quit` (which an update itself asks), a signal (the
  session ending on Linux, launchctl) and Windows ending the session are
  marked (`QUIT_BY`) and install nothing, since a sign-out would cut the
  install short. On Omarchy nothing quits: the page put away
  (`updateOnClose`), after two seconds with what was typed saved and the
  page still away, starts the update, which reloads the page out of
  sight.
- Tests: `tests/test_updates.py` (`getting_ready`: the mode, an archive
  got ready and checked, the update installing from it, a stale one let
  go, offline, a clone's fetch and merge, on the way out only with
  `quit`, waiting for the host and not starting it again) and the live
  page (the row's ←→, ready in the background, the line and the card's
  words, quiet with install on quit).

Left: Longhand left running with install on quit chosen keeps waiting;
the line under the date is quiet for a week after it is ready, then says
so as with get it ready. Installing at the next start, when it was not
quit (a restart of the computer), is not done.

## Making a release

The one line and `longhand update` take the newest GitHub release, so a
release is what reaches people, and the page tells them of it:

1. In `CHANGELOG.md`, rename "Unreleased" to `vX.Y.Z — YYYY-MM-DD` (and
   start a new empty "Unreleased" above it), in words for the people who
   use Longhand, in the shape the file's head gives: a headline line, up
   to three highlights, then New, Keys and Fixed, each item's point in
   bold. The update card is drawn from it. Bump `version` in `windows/pyproject.toml` and
   `macos/pyproject.toml` (the same `X.Y.Z`), commit, and merge to `main`.
2. Tag `main` and publish the release, its notes the changelog's section
   (the page's "what's new" before an update shows these):
   ```bash
   git tag vX.Y.Z origin/main && git push origin vX.Y.Z
   python3 tools/updates.py --changelog vX.Y.Z | gh release create vX.Y.Z --notes-file -
   ```
3. That is all: GitHub serves the tag's source (`archive/refs/tags/vX.Y.Z.tar.gz`,
   `.zip`), `releases/latest` names it, and every one-line install takes it
   on its next run or `longhand update`. A tag without a published release
   is not taken (`releases/latest` counts only published ones, not drafts
   or pre-releases).

## Next

1. **Downloads** for people who never open a terminal: a signed `.dmg` and
   `.exe` that ship only the runtime (Python, Qt, a launcher), with
   Longhand's code fetched as a release, so an app change never rebuilds the
   signed installer. Hosted on GitHub Releases. Needs an Apple developer
   account (signing and notarization) and a Windows signing certificate.
