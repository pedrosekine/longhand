# Longhand on other Linux desktops

GNOME, KDE, Sway, Xfce and the rest: Linux without Omarchy's shell
(2026-11-29). There the page runs in the host macOS and Windows have, the
PySide6 one in `windows/` (`longhand_host.py`, `Main.qml`, the shim), with
the Linux parts in `windows/linux_desktop.py`. This folder holds only this
page: the code is the host's, shared by all three systems, and on Omarchy
none of it is used.

## Install and run

In a terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/pedrosekine/longhand/main/install.sh | sh
```

That is all (2026-11-29): it gets uv when it is not there (which brings a
Python 3.13 of its own, for you alone: a distribution's `python3` can be
older, or lack its venv module), fetches the newest release of Longhand
into `~/.local/share/longhand/app`, and runs its `tools/install` (below).
The same line again, or `longhand update`, moves to the newest release.

From a clone instead (to work on Longhand): git, and Python 3.11 or newer,
uv's the surest:

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh       # uv (or your package manager's)
git clone https://github.com/pedrosekine/longhand
cd longhand
tools/install
```

Without uv, a `python3.11` or newer with its venv module will do
(`sudo apt install python3-venv` on Debian and Ubuntu). The install makes
the repo's `.venv`, installs `windows/` into it (Qt comes with it: about
700 MB on disk, a few minutes the first time; with uv when it is there,
faster than pip), then `longhand install`, the doctor, and the page. It
ends saying how to open Longhand again and how to bind its keys, each
with `~/.local/bin/longhand` by its full path (a key runs with the
session's PATH, which often lacks `~/.local/bin`).

What `longhand install` writes, all of it yours (nothing for all users):

- `~/.local/share/applications/longhand-qt.desktop`: Longhand in the app
  menu, today's note as a window. A name of its own, so Omarchy's
  `longhand.desktop` (which starts omarchy-shell) is never written over.
- `~/.config/autostart/longhand-qt.desktop`: `longhand --tray` when the
  session starts (`--no-autostart` leaves it out). GNOME, KDE, Xfce,
  Cinnamon and MATE read it; Sway and Hyprland do not (below).
- the icon, linked into `~/.local/share/icons/hicolor/scalable/apps/`;
- the six commands linked into `~/.local/bin` from `.venv` (`--no-path`
  leaves them out): `longhand`, `pomo`, `longhand-agent`, `longhand-check`,
  `longhand-read`, `longhand-doctor`.

Every entry names `.venv/bin/longhand` by its full path: an app menu and a
session start have a PATH of their own, often without `~/.local/bin`.

```bash
longhand                          # today's note, as a window; Longhand stays in the tray
longhand --overlay                # the page full screen (again: away)
longhand --tray                   # in the tray only, nothing opened (the session's start)
longhand toggle                   # the overlay, from a key
longhand summon alongside         # the window, from a key
longhand timer | deadlines        # the timer's popup, the deadlines'
longhand quit                     # save and quit
longhand install [--no-autostart] [--no-path]
longhand uninstall                # what install made, and only that; says what it leaves
```

One Longhand runs at a time, for each config: a second `longhand` hands
what was asked to the first over a socket in `$XDG_RUNTIME_DIR` and ends,
before Qt is loaded (about 60 ms), so a key bound to it answers at once.
The one is whichever holds the lock beside that socket
(`longhand_host.the_one`): one started while another is still loading
waits for it and hands it what was asked.

## The keys from anywhere

There are none of Longhand's own here, on purpose. Wayland gives no
program a key pressed in another one; GNOME, KDE and Sway keep such keys in
their own settings and run a command for one. So you bind them there, at
the keys Longhand has elsewhere:

| Key | Command | What it does |
|---|---|---|
| Super+Alt+= | `longhand toggle` | the note as a pad by the side (full screen here, the pad in its corner), and away |
| Super+Alt+\ | `longhand summon alongside` | the page as a window |
| Super+Alt+P | `pomo toggle` | the timer: start, pause, resume |
| Super+Alt+N | `pomo skip` | the timer: on to the next phase |
| Super+Alt+O | `longhand timer` | the timer's popup |
| Super+Alt+U | `longhand deadlines` | the deadlines' popup |

Bind each by the full path the install printed (`/home/you/.local/bin/longhand`):
a key runs with the session's PATH, which may not have `~/.local/bin`, and
GNOME and KDE do not expand `~`.

- **GNOME**: Settings → Keyboard → View and Customize Shortcuts → Custom
  Shortcuts → +. From a terminal, `tools/install` asks whether to write the
  first two itself (y/N, no by default); `longhand uninstall` takes away
  those two and no other. By hand, the same with gsettings:
  ```bash
  p=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/longhand-page/
  gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$p name 'Longhand: the page'
  gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$p command "$HOME/.local/bin/longhand toggle"
  gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$p binding '<Super><Alt>equal'
  # …and $p added to: gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings
  ```
- **KDE**: System Settings → Keyboard → Shortcuts → Add New → Command or
  Script…, the command, then its key (Super is Meta there).
- **Sway**, in `~/.config/sway/config`, then reload:
  ```
  bindsym Mod4+Mod1+equal exec ~/.local/bin/longhand toggle
  bindsym Mod4+Mod1+backslash exec ~/.local/bin/longhand summon alongside
  exec ~/.local/bin/longhand --tray
  ```
- **Hyprland without Omarchy**, in `hyprland.conf`:
  `bind = SUPER ALT, equal, exec, ~/.local/bin/longhand toggle`, and
  `exec-once = ~/.local/bin/longhand --tray`.

The keys sheet in the page (Ctrl+/) lists the page's own keys; the six
above are not there, since Longhand does not hold them (on Omarchy the
sheet moves them in Hyprland, `plugin-page/hyprkeys.py`).

## What is different from Omarchy, and why

- **The tray.** Three icons, as on Windows: the seal (a click is today's
  note), the timer and the next deadline, each with its menu. Qt draws them
  as StatusNotifierItems over D-Bus, which KDE, Xfce, Cinnamon, and Sway's
  bars (waybar's tray) show. Stock GNOME shows none without an extension
  (AppIndicator; Ubuntu's GNOME has it on): there the app menu, the keys
  and `longhand` are the ways in, and the window is the main shape. Ctrl+Q
  in the page (or Settings → Advanced → Quit) is the way out: closing the
  window leaves Longhand running.
- **The overlay is full screen.** On Omarchy it is a layer above
  everything, which only a Wayland shell can make. Elsewhere a program
  cannot keep a window above the others or say where it goes (GNOME
  ignores "stay on top" on X11 too), but every desktop gives a window the
  whole screen: the overlay is the page full screen, in front and with the
  keys, until it is put away.
- **The popups** open where the desktop puts a new window, not by the
  clock: Wayland does not let a program place one.
- **Notifications** (a session ran out) go to the desktop's own service by
  `notify-send`, as on Omarchy; the tick and the bell by `pw-play`, else
  `paplay`.
- **Colours**: the theme picked in Settings → Theme (`themes/README.md`;
  Longhand's own until one is), light or dark as the desktop says (as Qt
  reads it); under "System" the theme's named colours are Windows'
  (Fluent's). An Omarchy `colors.toml`, where there is one, still wins.

## Not yet, and not tried

- Looked at only offscreen and in CI (Ubuntu, offscreen: the host's own
  check, the page's smoke pass): not yet on a real GNOME, KDE or Sway
  session. The tray, the full-screen overlay, the app id the dock matches
  the entry by (`longhand-qt`), and the popups' places are the parts to
  look at first.
- On an X11 session Qt needs `libxcb-cursor0` (Debian, Ubuntu) or
  `xcb-util-cursor` (Fedora, Arch), which PySide6 does not bring; Wayland
  needs nothing more. Without it `longhand` says so before Qt starts, as a
  notification too (an app menu launch has no terminal), and the doctor's
  "display (X11)" row fails with the package manager's line.
- The window's place is not kept between runs on Wayland (a program cannot
  set it there); on X11 it should be, not yet seen.
