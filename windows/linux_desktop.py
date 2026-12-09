"""Longhand on a Linux desktop without Omarchy: GNOME, KDE, Sway and the
rest (2026-11-29).

On Omarchy the page is a plugin of omarchy-shell. Elsewhere it runs in the
host macOS and Windows have (longhand_host.py, PySide6), and `longhand
install` does what such a desktop asks for in place of the shell, all of it
the person's own (nothing for all users, no sudo):

- `~/.local/share/applications/longhand-qt.desktop`: Longhand in the app
  menu, today's note as a window, as Omarchy's entry opens it. Its own
  name, so Omarchy's `longhand.desktop` (which starts omarchy-shell) is
  never written over; the running Longhand gives Wayland the same name
  (its app id), so the window is the entry's, with its icon.
- `~/.config/autostart/longhand-qt.desktop`: `longhand --tray` when the
  session starts (XDG autostart: GNOME, KDE, Xfce, Cinnamon, MATE; Sway
  and Hyprland start what their own config says, an `exec` line).
- the icon (launcher/longhand.svg, linked into the icon theme's folder);
- the six commands linked into `~/.local/bin` from Longhand's venv, as on
  macOS (`--no-path` leaves them out).

Every entry is written with the full path of the venv's `longhand`: an app
menu or a session start has a PATH of its own, often without ~/.local/bin.

No keys from anywhere. Wayland gives no program a key pressed in another
one, by design; GNOME, KDE and Sway keep such keys in their own settings
and run a command for one. So nothing is faked here: `keys_help` says how
to bind `longhand toggle` (the page over everything) and `longhand summon
alongside` (the page as a window) on each, at the keys they have elsewhere
(Super+Alt+= and Super+Alt+\\), and on GNOME `gnome_bind` writes the two
custom shortcuts itself when the person says yes (tools/install asks).

`longhand uninstall` takes away what install made, and only that: an entry
carrying `X-Longhand-Host`, a link into this venv, the icon's link, the
GNOME shortcuts under Longhand's own paths. It quits the Longhand running
first and says what it leaves.

Also here, the host's Linux parts that need no Qt: the socket the running
Longhand listens on (`instance_name`), a notification (`notify`, by
notify-send), and the keys sheet's answer (`keys`, in hyprkeys.py's words:
no keys of Longhand's own to list or move).

    python linux_desktop.py keys state|adopt|set …
    python linux_desktop.py notify TITLE BODY

Where things go can be moved for a test: XDG_DATA_HOME, XDG_CONFIG_HOME,
XDG_STATE_HOME, XDG_RUNTIME_DIR, LONGHAND_BIN (the commands' folder) and
LONGHAND_GSETTINGS (the gsettings program).
"""
from __future__ import annotations

import ast
import hashlib
import json
import os
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
DESKTOP_ID = "longhand-qt"                       # the entry's name, and the window's app id
ENTRY = f"{DESKTOP_ID}.desktop"
TEMPLATE = REPO / "launcher" / ENTRY
ICON = REPO / "launcher" / "longhand.svg"
MARK = "X-Longhand-Host"                         # in every entry this writes: what uninstall may take
# What Omarchy's tools/install links into ~/.local/bin, and the page.
COMMANDS = ("pomo", "longhand-agent", "longhand-check", "longhand-read", "longhand-doctor", "longhand")

# The keys the page has from anywhere elsewhere (hyprkeys.ACTIONS, winkeys
# DEFAULTS): what each runs here, and its key in each desktop's words.
# The first two are offered at install; the rest are in linux/README.md.
KEYS = (
    # id, what it does, the command's arguments, sheet, GNOME, Sway, Hyprland
    ("page", "the page over everything", "toggle", "Super+Alt+=", "<Super><Alt>equal", "Mod4+Mod1+equal",
     "SUPER ALT, equal"),
    ("alongside", "the page as a window", "summon alongside", "Super+Alt+\\", "<Super><Alt>backslash",
     "Mod4+Mod1+backslash", "SUPER ALT, backslash"),
)
GNOME_SCHEMA = "org.gnome.settings-daemon.plugins.media-keys"
GNOME_ONE = GNOME_SCHEMA + ".custom-keybinding"
GNOME_DIR = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/"


def data_home() -> Path:
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")


def config_home() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")


def state_home() -> Path:
    return Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")


def bin_dir() -> Path:
    return Path(os.environ.get("LONGHAND_BIN") or Path.home() / ".local" / "bin")


def entry_path() -> Path:
    return data_home() / "applications" / ENTRY


def autostart_path() -> Path:
    return config_home() / "autostart" / ENTRY


def icon_path() -> Path:
    return data_home() / "icons" / "hicolor" / "scalable" / "apps" / "longhand.svg"


def scripts_dir() -> Path:
    """Where `pip install -e windows` made the commands: beside this Python."""
    return Path(sys.executable).parent


def instance_name() -> str:
    """The Unix socket the running Longhand listens on, one for each config
    (a sandbox's is not the real one's): in XDG_RUNTIME_DIR, the person's
    own folder for such things, else the person's cache folder
    (~/.cache/longhand, made 0700; until 2026-12-09 /tmp, where another
    user could make the socket or its lock first), else /tmp under the uid
    when that path is too long for a socket. A full path, so `longhand
    toggle` reaches it without Qt (Qt's own name would put it in Qt's
    temporary folder, which a test moves)."""
    config = str(config_home())
    digest = hashlib.md5(os.path.abspath(config).encode("utf-8")).hexdigest()[:12]
    run = os.environ.get("XDG_RUNTIME_DIR")
    if run and os.path.isdir(run):
        return os.path.join(run, f"longhand-{digest}.sock")
    folder = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "longhand"
    path = str(folder / f"longhand-{digest}.sock")
    if len(path.encode("utf-8")) < 100:
        try:
            folder.mkdir(mode=0o700, parents=True, exist_ok=True)
            return path
        except OSError:
            pass
    return f"/tmp/longhand-{os.getuid()}-{digest}.sock"


# ------------------------------------------------------------ entries

SAFE = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/._+-@")


def exec_word(word: str) -> str:
    """One word of an entry's Exec, as the Desktop Entry spec reads it back:
    plain when it can be, else in double quotes with `"`, `` ` ``, `$` and
    `\\` escaped; and every backslash doubled again, since the value is a
    string first. A `%` is a field code there (`%U`, `%f`): a path's own is
    `%%` (until 2026-12-09 it was left single, and the menu dropped or
    mangled the entry)."""
    if word and set(word) <= SAFE:
        return word
    quoted = '"' + "".join("\\" + c if c in '"`$\\' else c for c in word) + '"'
    return quoted.replace("\\", "\\\\").replace("%", "%%")


def string_value(text: str) -> str:
    """A path as an entry's plain string (TryExec): as it is, never quoted
    (TryExec is not Exec; GNOME looked for a file named with the quotes in
    it and hid the entry when the path had a space, until 2026-12-09), a
    backslash doubled, as in every string value."""
    return text.replace("\\", "\\\\")


def entry_text(longhand: Path, *args: str, autostart: bool = False) -> str:
    """The repo's entry (launcher/longhand-qt.desktop) with this venv's
    `longhand` in it, by its full path; for the session's start, with
    --tray and nothing in the menu."""
    lines = []
    for line in TEMPLATE.read_text(encoding="utf-8").splitlines():
        if line.startswith("Exec="):
            line = "Exec=" + " ".join([exec_word(str(longhand)), *args])
        elif line.startswith("TryExec="):
            line = "TryExec=" + string_value(str(longhand))
        elif autostart and line.startswith(("Keywords=", "Categories=", "GenericName=")):
            continue
        lines.append(line)
    if autostart:
        lines += ["NoDisplay=true", "X-GNOME-Autostart-enabled=true"]
    lines.append(f"{MARK}={'autostart' if autostart else 'menu'}")
    return "\n".join(lines) + "\n"


def write_text(path: Path, text: str) -> bool:
    """Written whole (a file beside it, then put in its place); False when
    it already said that."""
    try:
        if path.read_text(encoding="utf-8") == text:
            return False
    except (OSError, UnicodeDecodeError):
        pass
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name("." + path.name + ".tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, path)
    return True


def ours(path: Path) -> bool:
    """An entry this wrote (it carries MARK), not one the person put there."""
    try:
        return any(line.startswith(MARK + "=") for line in path.read_text(encoding="utf-8").splitlines())
    except (OSError, UnicodeDecodeError):
        return False


def tilde(path) -> str:
    """A path under the home said from ~, as a person types it."""
    text, home = str(path), str(Path.home())
    return "~" + text[len(home):] if len(home) > 1 and text.startswith(home + "/") else text


def place_link(src: Path, dst: Path) -> str:
    """`dst` a link to `src`: "same" when it is one already, "made" when
    made now (a link that was there to elsewhere, an older checkout's or
    Omarchy's, replaced), "kept" when something not a link is there: a
    program or a file of the person's, never replaced (tools/install's
    links on Omarchy deleted it until 2026-12-09)."""
    if dst.is_symlink() and dst.resolve() == src.resolve():
        return "same"
    if dst.exists() and not dst.is_symlink():
        return "kept"
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.is_symlink():
        dst.unlink()
    dst.symlink_to(src)
    return "made"


def place_icon(say) -> bool:
    """The icon linked where the icon theme looks; whether it changed (said
    with the app menu's entry, not on a line of its own)."""
    dst = icon_path()
    got = place_link(ICON, dst)
    if got == "kept":
        say(f"icon → {tilde(dst)} is there already (left as it is)")
    return got == "made"


def set_autostart(on: bool, longhand: Path) -> bool:
    """Whether the session's start changed."""
    path = autostart_path()
    if on:
        return write_text(path, entry_text(longhand, "--tray", autostart=True))
    if ours(path):
        path.unlink()
        return True
    return False


def autostart() -> str:
    """What the session starts for Longhand (the autostart entry's Exec);
    "" when nothing."""
    path = autostart_path()
    if not ours(path):
        return ""
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("Exec="):
            return line[5:]
    return ""


# ------------------------------------------------------------ commands

def place_commands(scripts: Path, say, path_note: bool = True) -> bool:
    """A link in bin_dir() to each command `pip install -e windows` made in
    `scripts`, said in one line naming those linked now. One there that is
    not a link (a program of the person's) is left, and said. `path_note`:
    say when bin_dir() is not on PATH (tools/install says it in its last
    block instead)."""
    folder = bin_dir()
    unmade = [name for name in COMMANDS if not (scripts / name).is_file()]
    if unmade:
        say(f"longhand: no {', '.join(unmade)} in {scripts}: `pip install -e windows` (from the repo) makes "
            f"{'it' if len(unmade) == 1 else 'them'}, then `longhand install` again")
    folder.mkdir(parents=True, exist_ok=True)
    placed, made, kept = [], [], []
    for name in COMMANDS:
        if name in unmade:
            continue
        got = place_link(scripts / name, folder / name)
        if got == "kept":
            kept.append(str(folder / name))
            continue
        placed.append(name)
        if got == "made":
            made.append(name)
    if made:
        say(f"commands → {tilde(folder)} ({', '.join(made)})")
    for path in kept:
        say(f"longhand: {path} is a file of its own, not a link: left as it is")
    # The PATH the person's terminal has: install.sh puts uv's folder
    # (~/.local/bin) first and passes the one before (LONGHAND_PATH_BEFORE).
    before = os.environ.get("LONGHAND_PATH_BEFORE") or os.environ.get("PATH", "")
    path_entries = [os.path.normpath(os.path.expanduser(p)) for p in before.split(":") if p]
    if path_note and placed and os.path.normpath(str(folder)) not in path_entries:
        say(f'note: {folder} is not on your PATH: add  export PATH="$HOME/.local/bin:$PATH"  to ~/.profile')
    return not unmade and not kept


def remove_commands(scripts: Path, say) -> None:
    """The links into `scripts`, and only those: a link of Omarchy's install
    (into the repo's cli/) or of another venv is left."""
    folder = bin_dir()
    for name in COMMANDS:
        path = folder / name
        if path.is_symlink() and os.path.realpath(path) == os.path.realpath(scripts / name):
            path.unlink()
            say(f"removed {path}")


def reachable(name: str) -> str:
    """Where a shell finds `name` (PATH or ~/.local/bin); "" when nowhere."""
    found = shutil.which(name)
    if found:
        return found
    candidate = bin_dir() / name
    return str(candidate) if candidate.is_file() and os.access(candidate, os.X_OK) else ""


# ------------------------------------------------------------ keys

def desktop() -> str:
    """Which desktop this is, by what it says of itself: gnome, kde, sway,
    hyprland, or "" (another, or none)."""
    said = (os.environ.get("XDG_CURRENT_DESKTOP") or os.environ.get("XDG_SESSION_DESKTOP") or "").lower()
    for name, words in (("gnome", ("gnome", "unity", "ubuntu", "pop")), ("kde", ("kde", "plasma")),
                        ("sway", ("sway",)), ("hyprland", ("hyprland",))):
        if any(w in said for w in words):
            return name
    if os.environ.get("SWAYSOCK"):
        return "sway"
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return "hyprland"
    return ""


def command(longhand: Path | str, args: str) -> str:
    return f"{shlex.quote(str(longhand))} {args}"


def bound_as(longhand: Path | str) -> str:
    """The `longhand` a key binds: the link `longhand install` made in
    ~/.local/bin, by its full path, else `longhand` as given (the venv's).
    A key runs with the session's PATH, not the terminal's, and often
    without ~/.local/bin; GNOME and KDE do not expand `~` either. By name,
    a key bound as the install said did nothing (2026-12-09)."""
    link = bin_dir() / "longhand"
    return str(link) if link.is_file() and os.access(link, os.X_OK) else str(longhand)


def keys_help(where: str, longhand: Path | str) -> list[str]:
    """How to bind the two keys on `where` (desktop()), as lines to print:
    the first says where, the rest what. `longhand` is the command as the
    binding names it: `longhand` by name, or the venv's by its full path."""
    cmds = [(does, sheet, command(longhand, args)) for _, does, args, sheet, *_ in KEYS]
    wide = max(len(cmd) for _, _, cmd in cmds)
    if where == "gnome":
        lines = ["GNOME's Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts (+ for each):"]
        return lines + [f"  {sheet:13s} {cmd:{wide}s}   ({does})" for does, sheet, cmd in cmds]
    if where == "kde":
        lines = ["KDE's System Settings → Keyboard → Shortcuts → Add New → Command or Script… (Super is Meta there):"]
        return lines + [f"  {sheet.replace('Super', 'Meta'):13s} {cmd:{wide}s}   ({does})" for does, sheet, cmd in cmds]
    if where == "sway":
        lines = ["~/.config/sway/config (then reload: Super+Shift+C):"]
        lines += [f"  bindsym {k[5]} exec {command(longhand, k[2])}" for k in KEYS]
        return lines + [f"  exec {command(longhand, '--tray')}        # Longhand by the tray at login"]
    if where == "hyprland":
        lines = ["~/.config/hypr/hyprland.conf:"]
        lines += [f"  bind = {k[6]}, exec, {command(longhand, k[2])}" for k in KEYS]
        return lines + [f"  exec-once = {command(longhand, '--tray')}"]
    lines = ["your desktop's keyboard settings, each key to its command:"]
    return lines + [f"  {sheet:13s} {cmd:{wide}s}   ({does})" for does, sheet, cmd in cmds]


def gsettings() -> str:
    """The gsettings program; "" when there is none."""
    named = os.environ.get("LONGHAND_GSETTINGS")
    if named:
        return named if os.access(named, os.X_OK) else ""
    return shutil.which("gsettings") or ""


def _gs(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run([gsettings(), *args], capture_output=True, text=True, timeout=20)


def gvariant(s: str) -> str:
    """A string as GVariant text writes one."""
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"


def gnome_paths() -> list[str] | None:
    """GNOME's custom shortcuts, by their paths; None when they cannot be read."""
    if not gsettings():
        return None
    try:
        r = _gs("get", GNOME_SCHEMA, "custom-keybindings")
    except (OSError, subprocess.SubprocessError):
        return None
    if r.returncode != 0:
        return None
    text = r.stdout.strip()
    if text.startswith("@as"):
        text = text[3:].strip()
    try:
        value = ast.literal_eval(text)
    except (ValueError, SyntaxError):
        return None
    return [str(p) for p in value] if isinstance(value, list) else None


def gnome_path(aid: str) -> str:
    return f"{GNOME_DIR}longhand-{aid}/"


def gnome_bind(longhand: Path) -> str:
    """Longhand's two keys as GNOME custom shortcuts, under paths of its
    own (`gnome_path`), the person's other shortcuts left as they are.
    "" when done, else what went wrong."""
    paths = gnome_paths()
    if paths is None:
        return "GNOME's shortcuts could not be read (gsettings)"
    try:
        for aid, does, args, _sheet, gnome, *_ in KEYS:
            where = f"{GNOME_ONE}:{gnome_path(aid)}"
            for key, value in (("name", f"Longhand: {does}"), ("command", command(longhand, args)),
                               ("binding", gnome)):
                r = _gs("set", where, key, gvariant(value))
                if r.returncode != 0:
                    return (r.stderr or r.stdout).strip() or "gsettings refused it"
        wanted = paths + [gnome_path(k[0]) for k in KEYS if gnome_path(k[0]) not in paths]
        if wanted != paths:
            r = _gs("set", GNOME_SCHEMA, "custom-keybindings", "[" + ", ".join(map(gvariant, wanted)) + "]")
            if r.returncode != 0:
                return (r.stderr or r.stdout).strip() or "gsettings refused it"
    except (OSError, subprocess.SubprocessError) as e:
        return str(e)
    return ""


def gnome_bound() -> dict[str, str]:
    """The keys Longhand's GNOME shortcuts have, by action: what gnome_bind
    wrote, or the person moved since."""
    paths = gnome_paths() or []
    out = {}
    for aid, *_ in KEYS:
        if gnome_path(aid) not in paths:
            continue
        try:
            r = _gs("get", f"{GNOME_ONE}:{gnome_path(aid)}", "binding")
            value = ast.literal_eval(r.stdout.strip()) if r.returncode == 0 else ""
        except (OSError, subprocess.SubprocessError, ValueError, SyntaxError):
            value = ""
        if value:
            out[aid] = str(value)
    return out


def gnome_unbind() -> bool:
    """Longhand's GNOME shortcuts away (only those under its own paths);
    whether there were any."""
    paths = gnome_paths()
    if not paths:
        return False
    mine = [gnome_path(k[0]) for k in KEYS]
    kept = [p for p in paths if p not in mine]
    if kept == paths:
        return False
    try:
        _gs("set", GNOME_SCHEMA, "custom-keybindings", "[" + ", ".join(map(gvariant, kept)) + "]" if kept else "@as []")
        for p in mine:
            for key in ("name", "command", "binding"):
                _gs("reset", f"{GNOME_ONE}:{p}", key)
    except (OSError, subprocess.SubprocessError):
        return False
    return True


def keys_state(note: str = "", **extra) -> dict:
    """The keys sheet's question (hyprkeys.py state), answered for a desktop
    whose own settings keep the keys from anywhere: none that Longhand
    keeps, so none to list or move, and nothing to adopt."""
    return {"owned": False, "wired": False, "file": "", "bindings": "", "lines": 0, "actions": [],
            "taken": {}, "others": [], "note": note, **extra}


def on_this_desktop() -> str:
    """The keys sheet's note here, with the command a key binds by its
    full path (bound_as)."""
    cmd = command(bound_as(Path(sys.executable).with_name("longhand")), "")
    return ("on this desktop its own keyboard settings keep the keys from anywhere: bind "
            f"`{cmd}toggle` and `{cmd}summon alongside` there (linux/README.md)")


# ------------------------------------------------------------ the display

# What Qt's X11 platform needs that PySide6 does not bring (2026-11-29: an
# app menu launch on an X11 session died before a window, saying nothing
# where the person could see it): the package that has it, by package manager.
XCB_CURSOR = "libxcb-cursor.so.0"
XCB_CURSOR_PACKAGES = (("apt", "sudo apt install libxcb-cursor0"), ("dnf", "sudo dnf install xcb-util-cursor"),
                       ("pacman", "sudo pacman -S --needed xcb-util-cursor"),
                       ("zypper", "sudo zypper install libxcb-cursor0"))


def x11_wanted(env: dict | None = None) -> bool:
    """Whether Qt will take X11 here: QT_QPA_PLATFORM's first choice when
    it names one, else a DISPLAY with no Wayland session."""
    env = os.environ if env is None else env
    platform = (env.get("QT_QPA_PLATFORM") or "").split(";")[0].strip().lower()
    if platform:
        return platform.startswith("xcb")
    return bool(env.get("DISPLAY")) and not env.get("WAYLAND_DISPLAY")


def display_problem(env: dict | None = None, loads=None) -> str:
    """What stops Qt from opening a window on this session, with the line
    that fixes it; "" when nothing does (or it is not X11). `loads` is
    ctypes.CDLL, played by the tests."""
    if not x11_wanted(env):
        return ""
    if loads is None:
        import ctypes
        loads = ctypes.CDLL
    try:
        loads(XCB_CURSOR)
        return ""
    except OSError:
        pass
    fix = next((line for manager, line in XCB_CURSOR_PACKAGES if shutil.which(manager)),
               "your package manager's libxcb-cursor (xcb-util-cursor)")
    return f"Qt needs {XCB_CURSOR} on an X11 session, and it is not installed: {fix}"


# ------------------------------------------------------------ notifications

def notify(title: str, body: str) -> bool:
    """A notification from the desktop's notification service, under
    Longhand's name and icon (notify-send, which GNOME, KDE, and mako or
    dunst under Sway all answer). False when there is no notify-send."""
    tool = shutil.which("notify-send")
    if not tool:
        return False
    try:
        subprocess.Popen([tool, "--app-name=Longhand", f"--icon={ICON}", title, body], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return True
    except OSError:
        return False


# ------------------------------------------------------------ install

def quit_running(wait: float = 5.0) -> bool:
    """Ask the Longhand running for this config to quit, over its socket,
    and wait until it is gone (what is typed is saved as it quits); False
    when none ran."""
    import socket
    import time
    path = instance_name()
    if not os.path.exists(path):
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.0)
            s.connect(path)
            s.sendall((json.dumps({"do": "quit"}) + "\n").encode("utf-8"))
    except OSError:
        return False
    until = time.monotonic() + wait
    while os.path.exists(path) and time.monotonic() < until:
        time.sleep(0.1)
    return True


def left_behind(scripts: Path) -> list[str]:
    """What uninstall leaves, so that nothing surprises: the person's own,
    and what a reinstall would use again."""
    config = config_home() / "longhand"
    state = state_home() / "longhand"
    vault = ""
    try:
        vault = str(json.loads((config / "config.json").read_text(encoding="utf-8")).get("vault") or "")
    except (OSError, ValueError, AttributeError):
        pass
    venv = scripts.parent
    lines = [f"  your notes: {os.path.expanduser(vault)}" if vault else "",
             f"  the config: {config}" if config.exists() else "",
             f"  Longhand's state (the agent's runs, the timer): {state}" if state.exists() else "",
             f"  Longhand's Python: {venv}" if (venv / "pyvenv.cfg").is_file() else "",
             f"  the code: {REPO}"]
    return [line for line in lines if line]


def install(with_autostart: bool = True, out=None, with_path: bool = True, scripts: Path | None = None,
            path_note: bool = True) -> int:
    say = (lambda line: print(line, file=out or sys.stdout, flush=True))
    if not sys.platform.startswith("linux"):
        say("longhand install (this one) is for Linux without Omarchy")
        return 2
    scripts = scripts or scripts_dir()
    longhand = scripts / "longhand"
    if not longhand.is_file():
        say(f"longhand: no {longhand}: `pip install -e windows` (from the repo, into Longhand's Python) makes it")
        return 1
    placed = True
    if with_path:
        placed = place_commands(scripts, say, path_note=path_note)
    else:
        remove_commands(scripts, say)
        say(f"commands → not linked (--no-path): they are in {tilde(scripts)}")
    # One line for the entry, its icon and the session's start, and only
    # when one of them changed (2026-11-29: four lines on every run).
    icon = place_icon(say)
    entry = write_text(entry_path(), entry_text(longhand))         # the menus watch the folder: seen at once
    started = set_autostart(with_autostart, longhand)
    if entry or icon or started:
        say(f"app menu → {tilde(entry_path())}" + (", started with the session" if with_autostart
                                                    else ", not started with the session (--no-autostart)"))
    return 0 if placed else 1


def uninstall(out=None, scripts: Path | None = None, ask: bool = True) -> int:
    say = (lambda line: print(line, file=out or sys.stdout, flush=True))
    if not sys.platform.startswith("linux"):
        say("longhand uninstall (this one) is for Linux without Omarchy")
        return 2
    import importlib.util
    spec = importlib.util.spec_from_file_location("longhand_upkeep", REPO / "tools" / "upkeep.py")
    upkeep = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(upkeep)
    if upkeep.declined("its app menu entry, its start with the session and its commands", say, ask=ask):
        return 1
    scripts = scripts or scripts_dir()
    if quit_running():
        say("quit the Longhand running")
    for path in (entry_path(), autostart_path()):
        if ours(path):
            path.unlink()
            say(f"removed {path}")
    icon = icon_path()
    if icon.is_symlink() and icon.resolve() == ICON.resolve():
        icon.unlink()
        say(f"removed {icon}")
    if gnome_unbind():
        say("removed Longhand's two GNOME shortcuts")
    remove_commands(scripts, say)
    # What every system's uninstall takes away and says it leaves, in the
    # same words (tools/upkeep.py, 2026-11-29): the agent's definitions
    # go too, as on Omarchy, macOS and Windows.
    upkeep.remove_agent_definitions(say)
    # A copy the one-line install made holds the venv: said as one, with
    # its size and the line that removes it (upkeep.say_left_behind).
    lines = left_behind(scripts)
    if upkeep.release_copy():
        lines = [line for line in lines if not line.startswith(("  Longhand's Python:", "  the code:"))]
        lines.append(upkeep.code_left())
    upkeep.say_left_behind(say, lines, ask=ask)
    return 0


def how_to_open(longhand: Path, where: str | None = None, bound: bool = False) -> str:
    """The middle of the block an install on such a desktop ends with
    (tools/install's done_block): how to open Longhand, and its keys from
    anywhere, said once (2026-11-29: two lead-ins, then the .venv's full
    path twice). `bound`: GNOME's two shortcuts are written already
    (gnome_bind). A key binds ~/.local/bin's `longhand` by its full path
    (bound_as): `longhand toggle` by name, said where the terminal found
    it, found nothing in a key's PATH (2026-12-09)."""
    where = desktop() if where is None else where
    tray = ("its icon by the clock where GNOME shows it (the AppIndicator extension, "
            "which Ubuntu's GNOME has on)" if where == "gnome" else "its icon in the tray, where the desktop has one")
    lines = [f"Open it: the app menu (\"Longhand\"), {tray}, or `longhand` in a terminal"]
    keys = ", ".join(f"{k[3]} {k[1]}" for k in KEYS)
    if bound:
        return "\n".join(lines + [f"From anywhere: {keys} (GNOME's custom shortcuts)"])
    first, *rest = keys_help(where, bound_as(longhand))
    return "\n".join(lines + [f"From anywhere: two keys, once bound in {first}", *rest])


def main(argv: list[str]) -> int:
    if argv[:1] == ["keys"]:
        rest = argv[1:]
        if not rest or rest[0] in ("state", "migrate"):
            print(json.dumps(keys_state(on_this_desktop())))
        else:
            print(json.dumps(keys_state(error=on_this_desktop())))
        return 0
    if argv[:1] == ["notify"] and len(argv) >= 3:
        return 0 if notify(argv[1], argv[2]) else 1
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
