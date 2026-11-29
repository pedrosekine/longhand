# Longhand on macOS

A native host that stands in for `omarchy-shell` on macOS, reusing the Qt Quick
/ Quickshell shim (`windows/shim/`, `windows/qs_io.py`, `windows/Main.qml`)
with macOS-native AppKit, Carbon, CoreFoundation, and LaunchAgent integration
in `macos/`. `plugin-page/`, `plugin/Panel.qml`, and `plugin-deadline/Panel.qml`
load directly from the repo.

## Install and run

Needs macOS 13+ (Apple Silicon or Intel) and Python 3.11+ (or `uv`, which
fetches Python 3.13 automatically — macOS's built-in `/usr/bin/python3` is 3.9).

```bash
tools/install --vault ~/path/to/your-vault   # sets up .venv, installs macos/, creates Longhand.app + LaunchAgent + ~/.local/bin links, runs doctor
tools/install --tools                        # also installs optional tools via Homebrew
```

Or by hand:

```bash
uv venv --python 3.13 .venv                  # or: python3.13 -m venv .venv
uv pip install --python .venv/bin/python -e macos   # or: .venv/bin/pip install -e macos
.venv/bin/longhand install                   # ~/Applications/Longhand.app, LaunchAgent, ~/.local/bin links
```

Commands:

```bash
longhand --sandbox /tmp/longhand-try         # try on a throwaway vault
longhand                                     # open today's note as a window (stays in menu bar)
longhand --overlay                           # full-screen overlay across Spaces (again: away)
longhand --tray                              # start in the menu bar only (what Login uses)
longhand timer                               # timer popup under the menu bar
longhand deadlines                           # deadlines popup under the menu bar
longhand quit                                # save and quit Longhand
longhand install [--no-autostart] [--no-path]
longhand uninstall
longhand-doctor                              # check config, vault, CLIs, models, app bundle, optional tools
```

## Shortcuts on macOS

Inside the page, Qt maps **Command (`⌘`)** to `Ctrl` and **Option (`⌥`)** to
`Alt`, so every standard shortcut works natively on macOS (`Cmd+B`, `Cmd+I`,
`Cmd+Z`, `Cmd+F`, `Cmd+S`, `Cmd+O`, `Cmd+Enter`, `Cmd+1/2/3`, `Cmd+,`, `Cmd+/`),
and hints and the keys sheet (`Cmd+/`) show macOS modifier names.

macOS keeps a few keys before the page hears them, and its text keys are
its own, so on a Mac the page's own actions have the Mac's keys instead (`macDefaults` in
`plugin-page/Shortcuts.js`):

| Action | Linux / Windows | macOS | Why |
|---|---|---|---|
| Today's note | `Ctrl+H` · `Alt+Home` | `Cmd+Shift+H` · `Opt+Home` | `Cmd+H` hides the app |
| Inline code | ``Ctrl+` `` · `Ctrl+E` | `Cmd+E` | ``Cmd+` `` goes to the app's next window |
| Full screen / keep the overlay | `F11` · `Ctrl+Alt+P` | `Ctrl+Cmd+F` · `Cmd+Opt+P` | `F11` shows the desktop |
| The pane to the left / right | `Alt+←/→` | `Cmd+Opt+←/→` | `Opt+←/→` is a word; a browser's tabs |
| The agent's pane wider / narrower | `Alt+Shift+←/→` | `Cmd+Opt+Shift+←/→` | `Opt+Shift+←/→` selects a word |
| Back / on again | `Ctrl+[` · `Ctrl+Alt+←`, `Ctrl+]` · `Ctrl+Alt+→` | `Cmd+[`, `Cmd+]` | Safari's and Finder's |
| The block's start / end | `Ctrl+↑/↓` | `Cmd+Opt+↑/↓` | `Cmd+↑/↓` is the note's start and end |
| The note's start / end | `Ctrl+Home/End` | `Cmd+↑/↓` · `Cmd+Home/End` | as in every Mac text |
| Put the page away | — | `Cmd+W` | as a Mac app closes its window |

In the note, text moves as it does everywhere on a Mac: `Opt+←/→` a word
(to the word's end going right), `Cmd+←/→` the line's start and end,
`Cmd+Shift+↑/↓` selecting to the note's start and end, `Opt+⌫` a word back
(`Shortcuts.js` `macText`, read by `NoteEditor.key`). `Opt+↑/↓` still move
the line, as in VS Code on a Mac.

The keys sheet refuses keys macOS keeps for itself (`Cmd+H`, `Cmd+Q`,
`Cmd+M`, ``Cmd+` ``, `Cmd+Tab`, `Cmd+Space`, `F11`, and a few more:
`macOwn`).

From anywhere on macOS (registered via Carbon `RegisterEventHotKey` — **no
Accessibility or Input Monitoring permission required**):

| Key | Action |
|---|---|
| `Ctrl+Opt+\` | The page as a window |
| `Ctrl+Opt+=` | The quick overlay across Spaces (and away) |
| `Ctrl+Opt+P` | Timer: start, pause, resume |
| `Ctrl+Opt+N` | Timer: skip to next phase |
| `Ctrl+Opt+O` | Timer popup under the menu bar |
| `Ctrl+Opt+U` | Deadlines popup under the menu bar |

All six move in the page's keys sheet (`Cmd+/`) and are stored in
`~/.config/longhand/macos-keys.json` (watched live). Symbols follow your active
macOS keyboard layout (`TISCopyCurrentKeyboardLayoutInputSource` +
`UCKeyTranslate`).

## Menu bar, windows, and notifications

- **Menu bar**: Three status items — the canonical A2 seal (`launcher/longhand-mark.svg`),
  the live Pomodoro countdown, and the next deadline — with popups opening at
  the top-right under the menu bar.
- **Window title bar**: `macos/cocoa.py` blends the `NSWindow` title bar into
  the page's paper colour (and private paper) with matching `Aqua` / `DarkAqua`
  appearance, keeping macOS traffic lights, dragging, resizing, and green
  fullscreen/tiling.
- **Quick overlay**: Floats above fullscreen apps and joins all Spaces
  (`CanJoinAllSpaces | FullScreenAuxiliary`).
- **Sounds & Focus**: Plays at 0.6 volume via macOS's built-in `afplay`,
  staying quiet when Focus / Do Not Disturb is active.
- **Notifications**: `pomo` hands them to the running Longhand over its
  Unix domain socket (`/tmp/longhand-<uid>-<hash>.sock`, the same one a
  second `longhand` uses), which posts them with `osascript`, as `pomo` does
  with no Longhand running. Qt's tray message is not used on macOS: it goes
  through `NSUserNotificationCenter`, which gives the venv's Python (no app
  bundle of its own) no centre, so nothing would show.
- **The app's name**: the app menu, the Dock and Activity Monitor say
  "Longhand" (`cocoa.name_app`), not the Python it runs as. `Cmd+Q` quits
  Longhand (what is typed is saved first); `Cmd+W` puts the page away and
  leaves it in the menu bar; a click on the Dock's icon with nothing showing
  opens today's note.
- **Colours & PDF export**: Follows macOS light/dark appearance and Accent
  colour live (`macos/palette.py`); PDF export (`Cmd+Shift+E`) discovers
  installed fonts via CoreText without needing `fc-list`.

## Optional tools (Homebrew)

```bash
brew install gitleaks poppler node pandoc tesseract qpdf
brew install --cask basictex   # xelatex for PDF export
```

## Tests

```bash
.venv/bin/python tests/run_all.py                  # full offscreen suite (Python + QML)
.venv/bin/python tests/run_all.py macos_shell      # macOS host tests
.venv/bin/python tests/page/run.py --host qt       # full live page IPC test suite
```
