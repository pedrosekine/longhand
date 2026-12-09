# Longhand on macOS

A native host that stands in for `omarchy-shell` on macOS, reusing the Qt Quick
/ Quickshell shim (`windows/shim/`, `windows/qs_io.py`, `windows/Main.qml`)
with macOS-native AppKit, Carbon, CoreFoundation, and LaunchAgent integration
in `macos/`. `plugin-page/`, `plugin/Panel.qml`, and `plugin-deadline/Panel.qml`
load directly from the repo.

## Install and run

Needs macOS 13+ (Apple Silicon or Intel). In Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/pedrosekine/longhand/main/install.sh | sh
```

That is all (2026-11-29): it gets uv when it is not there (which brings
Python 3.13; macOS's built-in `/usr/bin/python3` is 3.9 and is never
asked), fetches the newest release of Longhand into
`~/.local/share/longhand/app`, and runs its `tools/install` (below). The
same line again, or `longhand update`, moves to the newest release.

From a clone instead (to work on Longhand), with git and uv:

```bash
xcode-select --install                                # git
curl -LsSf https://astral.sh/uv/install.sh | sh       # uv (or: brew install uv)
git clone https://github.com/pedrosekine/longhand
cd longhand
tools/install
```

The page opens and asks where your notes are and which model answers;
nothing to edit by hand. From then on Longhand is in `~/Applications`
(Spotlight finds it) and in the menu bar; Ctrl+Opt+= opens the page from
anywhere, Ctrl+Opt+\ as a window.

```bash
tools/install --vault ~/path/to/your-vault   # the config written without asking
tools/install --tools                        # also installs optional tools via Homebrew (later: longhand tools)
```

`tools/install` sets up `.venv` with uv's own Python (`--python-preference
only-managed`, so not Homebrew's even when it is there), installs `macos/`
(Qt comes with it, about 700 MB on disk the first time), makes Longhand.app, its
LaunchAgent and the `~/.local/bin` links, and runs the doctor. A `.venv`
made from a framework build (Homebrew's or python.org's Python) is made
again with uv's, saying so. uv just installed and not on PATH yet is found
in `~/.local/bin` (or `~/.cargo/bin`).

Or by hand:

```bash
uv venv --python 3.13 --python-preference only-managed .venv   # or: python3.13 -m venv .venv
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
longhand update                              # the newest release (a git pull in a clone), the install again, Longhand quit and started again
longhand uninstall                           # says what it leaves: the notes, the config, the state, .venv, the repo
longhand-doctor                              # check config, vault, CLIs, models (and agy's sign-in in the Keychain), app bundle, optional tools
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
| The block's start / end (with Shift, selecting) | `Ctrl+↑/↓` | `Cmd+Opt+↑/↓` | `Cmd+↑/↓` is the note's start and end |
| The note's start / end | `Ctrl+Home/End` | `Cmd+↑/↓` · `Cmd+Home/End` | as in every Mac text |
| Put the page away | — | `Cmd+W` | as a Mac app closes its window; with a tab open beside the note, it closes that tab first, as a browser's |
| Close a tab beside the note | `Ctrl+W` | `Cmd+W` · `Cmd+Shift+W` | `Cmd+W` closes the tab shown, then puts the page away |
| The next tab / the one before | `Ctrl+Tab` / `Ctrl+Shift+Tab` | `Ctrl+Tab` / `Ctrl+Shift+Tab` (the Control key) | `Cmd+Tab` switches apps |
| The sidebar's first… ninth project | `Alt+1…9` | `Ctrl+Opt+1…9` | `Opt+digit` types (`#`, `[`, `]`, `|`, `{`, `}` on many layouts), `Ctrl+digit` is Mission Control's desktops |
| The agent's pane: reading ↔ discussing | `Alt+Z` | `Cmd+Opt+Z` | `Opt+Z` types Ω |
| The day before / after | `Alt+[` / `Alt+]` | `Cmd+Opt+[` / `Cmd+Opt+]` | `Opt+[` types “ |
| The agent's answer helpful / not | `Alt+=` / `Alt+-` | `Cmd+Opt+=` / `Cmd+Opt+-` | `Opt+=` types ≠ |
| A project's page / week, in the sidebar | `Alt+P` / `Alt+W` | `Cmd+Opt+Shift+P` / `Cmd+Opt+W` | `Opt+P` types π; `Cmd+Opt+P` keeps the overlay |
| Inside a project: get every PDF of To get / add a paper | `Alt+A` / `Alt+N` | `Cmd+Opt+A` / `Cmd+Opt+N` | `Opt+A` types å |
| A Zotero paper: show it in Zotero, copy its citation | `Alt+O`, `Alt+C` | `Cmd+Opt+O`, `Cmd+Opt+C` | `Opt+O` types ø |
| A Zotero paper: its page in the browser, Google Scholar | `Alt+B`, `Alt+G` | `Cmd+Opt+B`, `Cmd+Opt+G` | `Opt+B` types ∫ |
| A Zotero paper: copy its title, its DOI | `Alt+T`, `Alt+D` | `Cmd+Opt+T`, `Cmd+Opt+I` | `Cmd+Opt+D` shows or hides the Dock |
| Next / previous match in find | `F3` / `Shift+F3` (and `Enter`, `↓` / `Shift+Enter`, `↑`) | `Cmd+G` / `Cmd+Shift+G` (and the same) | `F3` is Mission Control |

In the note, text moves as it does everywhere on a Mac: `Opt+←/→` a word
(to the word's end going right), `Cmd+←/→` the line's start and end,
`Cmd+Shift+↑/↓` selecting to the note's start and end, `Opt+⌫` a word back
(`Shortcuts.js` `macText`, read by `NoteEditor.key`), `Cmd+⌫` to the line's
start and `Cmd+Del` (`Fn+Cmd+⌫`) to its end. `Opt+↑/↓` still move the line,
as in VS Code on a Mac. The Control key's letters are Cocoa's own: `Ctrl+N`
/ `Ctrl+P` a line down and up (across the note's lines), `Ctrl+F` / `Ctrl+B`
a character, `Ctrl+A` / `Ctrl+E` the line's ends (with Shift, selecting),
`Ctrl+H` / `Ctrl+D` a character back and on, `Ctrl+K` the rest of the line.

`Cmd+W` puts the page away and `Cmd+M` puts its window in the Dock (out of
full screen first, for `Cmd+W`). Where `Del` removes something (a deadline in
its popup, a key in the keys sheet), a MacBook's `⌫` does too: in the keys
sheet with nothing typed in its search, `⌫` resets a key and `Shift+⌫`
clears it.

Option types on a Mac: `Opt+3` is `#` on a British keyboard, `Opt+5…9` are
`[ ] | { }` and `Opt+L` is `@` on a German one. So no page key that works
where you type is an Option key (the table above), the keys sheet refuses
one there, and what Option types goes into the note, find and the
dashboard's search like any letter (`Shortcuts.js` `types`).

The keys sheet refuses keys macOS keeps for itself (`Cmd+H`, `Cmd+Q`,
`Cmd+M`, ``Cmd+` ``, `Cmd+Tab`, `Cmd+Space`, `Cmd+Shift+Q`, `F11`, `F3`, `F4`,
`Ctrl+Space`, `Ctrl+←/→/↑/↓`, and a few more: `macOwn`). For the six keys from
anywhere it also reads System Settings → Keyboard → Keyboard Shortcuts (the
`com.apple.symbolichotkeys` defaults: Mission Control, the Spaces, the input
sources, the screenshots, as they are set now) and refuses what is on there,
saying what it does (`mackeys.macos_keys`): macOS would take those first and
Longhand's would never fire. Its search takes keys in the Mac's words: `ctrl+opt+=`
finds what is shown `Ctrl+Opt+=`, `cmd+opt+z` what is shown `Cmd+Opt+Z`.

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

In the menu bar's menus each says its key in the Mac's glyphs, after the
line's words (`Today's note  ⌃⌥\`): a real key equivalent there would fire
with the global key too.

All six move in the page's keys sheet (`Cmd+/`) and are stored in
`~/.config/longhand/macos-keys.json` (watched live). Symbols follow your active
macOS keyboard layout (`TISCopyCurrentKeyboardLayoutInputSource` +
`UCKeyTranslate`).

## Menu bar, windows, and notifications

- **Menu bar**: the canonical A2 seal (`launcher/longhand-mark.svg`), and
  the timer and the next deadline as macOS's own menu bar items
  (`macos/statusbar.py`): in words, as Omarchy's bar says them — `24:59` in
  the menu bar's font with digits of one width, beside an SF Symbol (a
  timer, a cup in a break, a stopwatch counting up, a tick when a session is
  done; a calendar) — dimmed while paused, red once a deadline is late or
  near, the symbol alone while there is nothing to say. A click is the
  item's own (the seal opens today's note, the other two their popups, each
  under its own item); the right button or Control-click opens its menu.
  Cmd-drag moves them, and takes the timer or the deadlines out of a
  crowded menu bar (a MacBook's notch); the seal's menu puts one back. All
  three keep their places across starts under names of their own
  (`longhand.timer`, `longhand.deadlines`, `longhand.seal`). An item is drawn
  pressed while its card is open, and VoiceOver reads what it says
  ("Longhand timer · Focus 24:59"). The seal is a template image, drawn by
  macOS in the menu bar's ink over any wallpaper.
- **The menus**: Longhand has a Mac's menus: File (Today's Note, Quick
  Overlay, Dashboard, Open… — the switcher —, Export as PDF…, Close Window),
  Edit (Undo … Select All, Find, Find Next, Find Previous; macOS adds
  Dictation and Emoji & Symbols), View (Zoom In, Zoom Out, Actual Size),
  Window (Minimize, Zoom, Enter or Exit Full Screen), Help (Longhand Keys),
  and Settings… (`Cmd+,`) in the app menu. Each says the page's own key,
  as the keys sheet has it (moved there, it moves in the menu), and chosen,
  presses that key in the page (`Host.sendKey`) — in the overlay when it is
  up —, so it does what the key does where you are; with the page put away,
  it opens it first, and what needs the page open (Close Window, Undo,
  Export) is off.
- **Who has the keys**: a popup or the overlay, opened from the menu bar or
  by its key over another app, brings Longhand forward (only Longhand, not
  all its windows, so no Space switch) and, put away with nothing else of
  Longhand's showing, gives the keys back to that app, as Spotlight does
  (`cocoa.activate_app`, `cocoa.yield_focus`). The timer's two keys open
  nothing and take nothing from the app being typed in.
- **Window title bar**: `macos/cocoa.py` blends the `NSWindow` title bar into
  the page's paper colour (and private paper) with matching `Aqua` / `DarkAqua`
  appearance, keeping macOS traffic lights, dragging, resizing, and green
  fullscreen/tiling. The title itself is not drawn there (Mission Control
  and Cmd+` still name the window).
- **Quick overlay**: Floats above fullscreen apps and joins all Spaces
  (`CanJoinAllSpaces | FullScreenAuxiliary`), and stays when another app
  comes to the front, until it is put away (AppKit hides a Qt tool window
  then; it is told not to).
- **App Nap while idle**: while a timer session runs, Longhand keeps macOS
  from napping it (`cocoa.stay_awake`), so with every window put away the
  session's minutes and its bell still come on time. With none running,
  macOS may nap it as any idle app (its timers are put off; a deadline's
  `25m` may be a moment late, and a key, a click or a window shown wakes it).
- **Longhand.app is Longhand**: the app's executable is its own copy of
  the venv's Python (`longhand install` copies it in and signs the bundle
  ad hoc as `org.longhand.app`), so the Dock, Activity Monitor, Cmd+Tab and
  System Settings all see Longhand with its icon, not Python. It reads the
  venv's packages and the repo's code where they are: `longhand update`
  pulls the code and installs again (a dependency changed, the app made
  again), quitting the Longhand running first and starting it after. The LaunchAgent starts the app itself, and `longhand` in a
  Terminal opens it as the Dock does, through LaunchServices (`open -n -a
  Longhand.app`, the arguments and the PATH given with `--env`;
  `longhand_launch.through_app`), and the Terminal gets its prompt back: the
  app is nobody's child, so closing the tab does not quit it, and what macOS
  asks (Downloads, notifications) is asked for Longhand, not for Terminal.
  What it says goes to `~/Library/Logs/Longhand/longhand.log`, as at login.
  A Longhand already running is told over its socket instead, and `longhand
  quit` never starts one, so there is one Longhand however it is started:
  the one holding a lock beside the socket (`~/Library/Caches/Longhand/longhand-<hash>.lock`,
  `longhand_host.the_one`), taken before anything else. One started while
  another is still starting (the login item and the page the install opens,
  in the same second: two Longhands on 2026-11-29) waits for it to answer,
  hands it what was asked and ends.
  A Python that cannot be copied so (a framework build) gets the old app: a
  script starting the venv's Python.
- **Signed as itself**: the ad-hoc signature's designated requirement is
  `identifier "org.longhand.app"` (`shortcuts.REQUIREMENT`), not the
  code's hash: Info.plist is in the hash (the login PATH, the venv), so a
  reinstall after one moved made a new app to macOS, and its answers
  (Notifications, Files and Folders) were asked again. `codesign -d -r-
  ~/Applications/Longhand.app` shows it.
- **Files**: a PDF or a Markdown note dragged onto the page opens there; so
  does one dropped on the Dock's icon or opened with Finder's "Open With"
  (Info.plist's `CFBundleDocumentTypes`, as a viewer, never their default
  app; Qt's app delegate hands it over as a FileOpen event,
  `longhand_host.files_given`). In the vault it opens as its files do;
  outside it, a PDF unmarked and a note read only. Opened so with Longhand
  not running, it starts on that file, not on today's note. `longhand summon
  '{"open":"/path/to/file.pdf"}'` does the same from a terminal.
- **Downloads**: macOS asks once whether Longhand may read Downloads, where
  the agent finds course documents and papers to file (Info.plist says
  why). Refused, the page says "Longhand can't read Downloads (System
  Settings → Privacy & Security → Files and Folders)" and the dashboard's
  other proposals stay.
- **Notifications**: `pomo` hands them to the running Longhand over its
  Unix domain socket (`~/Library/Caches/Longhand/longhand-<hash>.sock`, the same one a
  second `longhand` uses), which posts them through macOS's notification
  centre (`macos/usernotify.py`): Longhand's name and icon, and a click
  opens today's note. One of a kind replaces the one before (one
  identifier per title), so the sessions of a day do not pile up in
  Notification Centre. macOS asks once whether Longhand may notify; until it
  may (System Settings → Notifications → Longhand), and with no Longhand
  running, they are said by `osascript`, which macOS shows as Script
  Editor's.
- **Sounds & Focus**: The timer's bell is the notification's own sound, so
  macOS keeps it quiet in a Focus as it keeps the notification (allow
  Longhand in a Focus to hear it there). Nothing else tells an app a Focus
  is on: Apple's Focus status API needs an entitlement only a paid
  developer account can sign, and the file macOS keeps it in is closed to
  apps without Full Disk Access. The bell in the app is made at 0.6 of its
  loudness, as it rings elsewhere (a notification's sound has no volume of
  its own), and rings while Longhand is the app in front too. Notifications
  not yet answered for, the bell plays by `afplay` at 0.6 volume, quiet in a
  Focus turned on by hand when that file can be read (one kept on a
  schedule is not counted: its hours are not in the file); refused in
  System Settings, only the bell rings, and no banner comes as Script
  Editor's instead. A ticked box's tick is played the same way (in practice
  always: Longhand cannot read the file without Full Disk Access);
  Settings' "hear it" plays in a Focus too.
- **Quitting**: `Cmd+Q`, the menu's Quit, logging out, and SIGTERM
  (`launchctl bootout`, `kill`) all save what is typed first.
- **At login**: System Settings → General → Login Items names it Longhand,
  with its icon (`AssociatedBundleIdentifiers`). What the LaunchAgent's Longhand says goes to
  `~/Library/Logs/Longhand/longhand.log`. `longhand install` run again waits
  for the Longhand it stops to finish saving before it starts the new one;
  `longhand uninstall` quits the running one first.
- **Python**: `tools/install` makes `.venv` with `uv` (its Python can be
  copied into the app). Homebrew's `python@3.x` and python.org's are
  framework builds, which cannot: with one, the app is a script that starts
  the venv's Python (the Dock says Python, notifications come from Script
  Editor). `longhand-doctor` says which, and says when the Python the app was
  made from has been upgraded or removed (install again).
- **PATH**: `longhand install` asks your login shell for its PATH once and
  gives it to `Longhand.app` and the LaunchAgent, so a `claude`, `codex` or
  `opencode` installed through nvm, fnm, volta, mise, bun or npm's prefix is
  found when Longhand starts from the Dock or at login. Install again after
  moving one.
- **The app's menu**: `Cmd+Q` quits Longhand (what is typed is saved first);
  `Cmd+W` puts the page away and leaves it in the menu bar; `Cmd+M` puts its
  window in the Dock; a click on the Dock's icon with the page put away
  opens today's note (a card under the menu bar open or not).
- **Text**: drawn by CoreText, as a Mac draws its own (Qt's own glyphs
  were visibly thinner at 13 and 16 px); `LONGHAND_TEXT_RENDERING=qt` goes
  back to Qt's. The glyphs the page scales as they pop in (a tick) keep
  Qt's, which stay sharp through it.
- **Accessibility**: Reduce Motion and Increase Contrast (System Settings →
  Accessibility → Display) are followed live (`cocoa.display_options`):
  the page's repeating and long animations stand still (the "thinking"
  pulse, the sparks on an answered block's bar, the find caret's blink, a
  tick's pop), and its quiet greys are held to 7:1 instead of 4.5:1.
- **Idle**: with only the menu bar, Longhand wakes for little: SIGTERM is
  heard through a socket Qt watches (`signal.set_wakeup_fd`), a new
  keyboard layout through macOS's input-source notification, and the files
  it watches are looked at again by one timer a second, not one each
  (`qs_io._POLL`). Put away, a PDF in the middle is let go of (its document
  and pictures unloaded, its place kept).
- **Colours & PDF export**: The theme picked in Settings → Theme
  ([`themes/README.md`](../themes/README.md); Longhand's own until one
  is), in macOS's light or dark appearance, followed live; "System" is
  macOS's own colours and Accent colour (`macos/palette.py`). The title
  bar, the menu bar's popups and its seal follow it; PDF export (`Cmd+Shift+E`) discovers
  installed fonts via CoreText without needing `fc-list`.

## Optional tools (Homebrew)

```bash
brew install gitleaks poppler node tesseract qpdf
```

PDF export needs none of them: Longhand fetches Typst and pandoc, pinned,
the first time a PDF is written (`agent/engines.py`).

## Tests

```bash
.venv/bin/python tests/run_all.py                  # full offscreen suite (Python + QML)
.venv/bin/python tests/run_all.py macos_shell      # macOS host tests
.venv/bin/python tests/page/run.py --host qt       # full live page IPC test suite
```
