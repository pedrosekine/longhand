"""Longhand on a Linux desktop without Omarchy (windows/linux_desktop.py,
tools/install's `linux`, the doctor's rows for it), without Qt: the app
menu's entry and the session's start written with the venv's `longhand` by
its full path, the commands linked, a second install the same, uninstall
taking only what install made (a link of Omarchy's, a file or an entry of
the person's, their own GNOME shortcuts left) and quitting the Longhand
running over its socket; GNOME's two shortcuts written and taken away
through gsettings (played by a script here); what each desktop is told
about its keys; the keys sheet's answer; a notification by notify-send
(played too); how tools/install makes the venv and what it runs after.
Everything in throwaway folders: nothing in the home, no gsettings of the
machine's, no notification shown. Elsewhere than Linux there is nothing to
test, and the file says so.

The host itself (PySide6: the tray, the socket's commands) is run by hand
in a venv with PySide6, and in CI's "Linux desktop" job (the page smoke).

Run: python3 tests/run_all.py linux_desktop
"""
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import pathlib
import shlex
import socket
import subprocess
import sys
import tempfile
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def load_install():
    loader = importlib.machinery.SourceFileLoader("longhand_tools_install_linux", str(ROOT / "tools" / "install"))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


# gsettings, as far as Longhand asks it: get, set and reset of the custom
# shortcuts' list and of each one's keys, kept in a JSON file.
FAKE_GSETTINGS = r'''#!/usr/bin/env python3
import ast, json, os, sys
store = os.environ["FAKE_GSETTINGS_STORE"]
try:
    data = json.load(open(store))
except (OSError, ValueError):
    data = {}
cmd, where, key = sys.argv[1], sys.argv[2], sys.argv[3]
k = where + " " + key
if cmd == "get":
    v = data.get(k)
    if v is None:
        print("@as []" if key == "custom-keybindings" else "''")
    else:
        print(repr(v))
elif cmd == "set":
    text = sys.argv[4]
    if text.startswith("@as"):
        text = text[3:].strip()
    data[k] = ast.literal_eval(text)
elif cmd == "reset":
    data.pop(k, None)
json.dump(data, open(store, "w"))
'''


def fake_venv(root: pathlib.Path) -> pathlib.Path:
    """A venv's bin with the six commands `pip install -e windows` makes."""
    scripts = root / "venv" / "bin"
    scripts.mkdir(parents=True)
    (root / "venv" / "pyvenv.cfg").write_text("home = /usr/bin\n")
    for name in ("pomo", "longhand-agent", "longhand-check", "longhand-read", "longhand-doctor", "longhand"):
        (scripts / name).write_text("#!/bin/sh\necho " + name + "\n")
        (scripts / name).chmod(0o755)
    return scripts


def main() -> int:
    if not sys.platform.startswith("linux"):
        print("skip: the host's install on Linux desktops without Omarchy (windows/linux_desktop.py)")
        return 0
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="linux-desktop-test-"))
    home = tmp / "home"
    home.mkdir()
    os.environ.update(HOME=str(home), XDG_DATA_HOME=str(home / ".local" / "share"),
                      XDG_CONFIG_HOME=str(home / ".config"), XDG_STATE_HOME=str(home / ".local" / "state"),
                      XDG_RUNTIME_DIR=str(tmp / "run"), LONGHAND_BIN=str(home / ".local" / "bin"),
                      LONGHAND_GSETTINGS=str(tmp / "no-gsettings"), XDG_CURRENT_DESKTOP="GNOME")
    (tmp / "run").mkdir(mode=0o700)
    for var in ("SWAYSOCK", "HYPRLAND_INSTANCE_SIGNATURE", "XDG_SESSION_DESKTOP", "LONGHAND_QT_HOST"):
        os.environ.pop(var, None)
    sys.path.insert(0, str(ROOT / "windows"))
    import linux_desktop as ld

    # The socket: in XDG_RUNTIME_DIR, one for each config.
    name = ld.instance_name()
    check(name.startswith(str(tmp / "run")) and name.endswith(".sock"), f"the running Longhand's socket is in XDG_RUNTIME_DIR ({name})")
    os.environ["XDG_CONFIG_HOME"] = str(tmp / "sandbox-config")
    other = ld.instance_name()
    os.environ["XDG_CONFIG_HOME"] = str(home / ".config")
    check(other != name, "…another config's is another socket (a sandbox does not answer for the real one)")
    run_dir = os.environ.pop("XDG_RUNTIME_DIR")
    os.environ["XDG_CACHE_HOME"] = str(tmp / "cache")
    cached = ld.instance_name()
    check(cached.startswith(str(tmp / "cache" / "longhand") + "/") and (tmp / "cache" / "longhand").stat().st_mode & 0o077 == 0,
          f"…without XDG_RUNTIME_DIR, in the person's cache folder, which only they may enter, not /tmp ({cached})")
    os.environ["XDG_CACHE_HOME"] = str(tmp / ("x" * 90))
    long = ld.instance_name()
    check(f"longhand-{os.getuid()}-" in long and not long.startswith(str(tmp)),
          f"…/tmp under the uid only when that is too long for a socket ({long})")
    os.environ["XDG_RUNTIME_DIR"] = run_dir
    del os.environ["XDG_CACHE_HOME"]

    # An Exec word with a space or a quote in it, as the spec reads it back.
    check(ld.exec_word("/opt/venv/bin/longhand") == "/opt/venv/bin/longhand", "a plain path is written as it is")
    check(ld.exec_word("/home/a b/longhand") == '"/home/a b/longhand"', "a path with a space is quoted")
    check(ld.exec_word('/x/"q"$') == '"/x/\\\\"q\\\\"\\\\$"', "…a quote and a $ escaped, and the escapes escaped again")
    check(ld.exec_word("/home/100%/longhand") == '"/home/100%%/longhand"', "…a % doubled (alone it is a field code, %U)")
    odd = ld.entry_text(pathlib.Path("/home/a b/100%x/longhand"), "--tray", autostart=True).splitlines()
    check('Exec="/home/a b/100%%x/longhand" --tray' in odd and "TryExec=/home/a b/100%x/longhand" in odd,
          f"an entry for a path with a space and a %: Exec quoted, TryExec the path as it is ({odd[:7]})")

    scripts = fake_venv(tmp)
    longhand = scripts / "longhand"
    out = io.StringIO()
    code = ld.install(out=out, scripts=scripts)
    said = out.getvalue()
    entry, auto = ld.entry_path(), ld.autostart_path()
    text = entry.read_text() if entry.is_file() else ""
    check(code == 0 and f"Exec={longhand}\n" in text and f"TryExec={longhand}\n" in text and "Icon=longhand" in text,
          f"the app menu's entry starts the venv's longhand by its full path ({code}, {said!r})")
    check(entry.name == "longhand-qt.desktop" and "omarchy-shell" not in text,
          "…under a name of its own: Omarchy's longhand.desktop (omarchy-shell) is never written over")
    atext = auto.read_text() if auto.is_file() else ""
    check(f"Exec={longhand} --tray\n" in atext and "NoDisplay=true" in atext and ld.autostart() == f"{longhand} --tray",
          f"the session starts it in the tray ({auto})")
    links = {n: os.readlink(ld.bin_dir() / n) for n in ld.COMMANDS if (ld.bin_dir() / n).is_symlink()}
    check(links == {n: str(scripts / n) for n in ld.COMMANDS}, f"the six commands linked into ~/.local/bin ({sorted(links)})")
    icon = ld.icon_path()
    check(icon.is_symlink() and icon.resolve() == (ROOT / "launcher" / "longhand.svg").resolve(), "the icon linked where the icon theme looks")
    check("is not on your PATH" in said, "…and ~/.local/bin not on PATH is said, with the line that puts it there")
    again = io.StringIO()
    before = (entry.read_text(), auto.read_text(), entry.stat().st_mtime_ns)
    check(ld.install(out=again, scripts=scripts) == 0 and (entry.read_text(), auto.read_text(), entry.stat().st_mtime_ns) == before,
          "a second install changes nothing")
    ld.install(with_autostart=False, out=io.StringIO(), scripts=scripts)
    check(not auto.exists() and ld.autostart() == "", "--no-autostart takes the session's start away")
    ld.install(out=io.StringIO(), scripts=scripts)

    # Uninstall: only what install made.
    (ld.bin_dir() / "pomo").unlink()
    (ld.bin_dir() / "pomo").symlink_to(ROOT / "cli" / "pomo")          # Omarchy's link, say
    keep = ld.bin_dir() / "longhand-read"
    keep.unlink()
    keep.write_text("#!/bin/sh\n# the person's own\n")
    mine = ld.config_home() / "autostart" / "longhand-mine.desktop"
    mine.write_text("[Desktop Entry]\nExec=longhand --tray\n")
    (ld.config_home() / "longhand").mkdir(parents=True)
    (ld.config_home() / "longhand" / "config.json").write_text(json.dumps({"vault": str(tmp / "vault")}))

    heard: list = []
    sock_path = ld.instance_name()
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(sock_path)
    server.listen(1)

    def running():
        # A Longhand, as far as quitting goes: hears the line, then is gone.
        conn, _ = server.accept()
        heard.append(conn.recv(1000).decode())
        conn.close()
        server.close()
        os.unlink(sock_path)
    t = threading.Thread(target=running, daemon=True)
    t.start()
    out = io.StringIO()
    code = ld.uninstall(out=out, scripts=scripts, ask=False)
    t.join(5)
    said = out.getvalue()
    check(heard and json.loads(heard[0]) == {"do": "quit"} and "quit the Longhand running" in said,
          f"uninstall quits the Longhand running first, over its socket ({heard})")
    check(code == 0 and not entry.exists() and not auto.exists() and not icon.exists(),
          f"…the entry, the session's start and the icon are gone ({said!r})")
    left = sorted(p.name for p in ld.bin_dir().iterdir())
    check(left == ["longhand-read", "pomo"] and os.readlink(ld.bin_dir() / "pomo") == str(ROOT / "cli" / "pomo"),
          f"…the links into the venv are gone; Omarchy's link and the person's own file are left ({left})")
    check(mine.exists(), "…an autostart entry of the person's is left")
    check("your notes: " + str(tmp / "vault") in said and "the config:" in said and "Longhand's Python:" in said
          and "the code:" in said, "…and it says what it leaves: the notes, the config, the venv, the code")

    # GNOME's shortcuts, through gsettings.
    gs = tmp / "gsettings"
    gs.write_text(FAKE_GSETTINGS)
    gs.chmod(0o755)
    store = tmp / "gsettings.json"
    theirs = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/"
    store.write_text(json.dumps({f"{ld.GNOME_SCHEMA} custom-keybindings": [theirs]}))
    os.environ.update(LONGHAND_GSETTINGS=str(gs), FAKE_GSETTINGS_STORE=str(store))
    spaced = tmp / "a venv" / "longhand"
    problem = ld.gnome_bind(spaced)
    data = json.loads(store.read_text())
    paths = data.get(f"{ld.GNOME_SCHEMA} custom-keybindings")
    page = f"{ld.GNOME_ONE}:{ld.gnome_path('page')}"
    check(problem == "" and paths == [theirs, ld.gnome_path("page"), ld.gnome_path("alongside")],
          f"GNOME: Longhand's two shortcuts added after the person's own ({problem!r}, {paths})")
    check(data.get(page + " binding") == "<Super><Alt>equal" and data.get(page + " command") == f"'{spaced}' toggle"
          and data.get(f"{ld.GNOME_ONE}:{ld.gnome_path('alongside')} command") == f"'{spaced}' summon alongside",
          f"…Super+Alt+= runs `longhand toggle`, Super+Alt+\\ `longhand summon alongside`, the path quoted ({data.get(page + ' command')})")
    check(ld.gnome_bound() == {"page": "<Super><Alt>equal", "alongside": "<Super><Alt>backslash"}, "…and are read back")
    ld.gnome_bind(spaced)
    check(json.loads(store.read_text())[f"{ld.GNOME_SCHEMA} custom-keybindings"] == paths, "…a second time, none twice")
    check(ld.gnome_unbind() and json.loads(store.read_text()).get(f"{ld.GNOME_SCHEMA} custom-keybindings") == [theirs]
          and page + " command" not in json.loads(store.read_text()),
          "…and taken away, the person's own left")
    check(not ld.gnome_unbind(), "…none left to take away: nothing done")
    os.environ["LONGHAND_GSETTINGS"] = str(tmp / "no-gsettings")
    check(ld.gnome_bind(spaced) != "", "no gsettings: said, not a crash")

    # What each desktop is told about the keys.
    for where, wants in (("gnome", ["Custom Shortcuts", f"Super+Alt+=   {longhand} toggle", f"{longhand} summon alongside"]),
                         ("kde", ["Command or Script", "Meta+Alt+=", f"{longhand} toggle"]),
                         ("sway", [f"bindsym Mod4+Mod1+equal exec {longhand} toggle",
                                   f"bindsym Mod4+Mod1+backslash exec {longhand} summon alongside", f"exec {longhand} --tray"]),
                         ("hyprland", [f"bind = SUPER ALT, equal, exec, {longhand} toggle", f"exec-once = {longhand} --tray"]),
                         ("", [f"{longhand} toggle", f"{longhand} summon alongside"])):
        lines = "\n".join(ld.keys_help(where, longhand))
        check(all(w in lines for w in wants), f"{where or 'another desktop'}: how to bind the two keys ({lines.splitlines()[0]})")
    closing = ld.how_to_open(longhand, "gnome")
    check("app menu" in closing and "AppIndicator" in closing and "Super+Alt+=" in closing, "the install's last lines on GNOME")
    check("Custom Shortcuts" not in ld.how_to_open(longhand, "gnome", bound=True), "…with the shortcuts written, no how-to")
    # Said once, in the block's shape: one lead-in (the audit saw two), and
    # ~/.local/bin's `longhand` by its full path, which a key finds whatever
    # the session's PATH (by name it found nothing there, 2026-12-09).
    links = tmp / "links-bin"
    links.mkdir()
    (links / "longhand").symlink_to(longhand)
    was_bin = os.environ["LONGHAND_BIN"]
    os.environ["LONGHAND_BIN"] = str(links)
    lines = ld.how_to_open(longhand, "").splitlines()
    check(lines[0].startswith("Open it: the app menu") and lines[1].startswith("From anywhere: two keys, once bound in")
          and sum(1 for line in lines if "keyboard settings" in line) == 1
          and any(line.split()[:3] == ["Super+Alt+=", str(links / "longhand"), "toggle"] for line in lines)
          and str(longhand) not in "\n".join(lines),
          f"…on another desktop, ~/.local/bin's longhand by its full path, said once ({lines})")
    r = subprocess.run([sys.executable, str(ROOT / "windows" / "linux_desktop.py"), "keys", "state"], capture_output=True, text=True)
    note = json.loads(r.stdout or "{}").get("note", "")
    check(f"`{links / 'longhand'} toggle`" in note, f"…and the keys sheet says the same ({note})")
    os.environ["LONGHAND_BIN"] = str(tmp / "no-links")
    check(f"{longhand} toggle" in ld.how_to_open(longhand, ""), "…and the venv's by its full path where no link was made")
    os.environ["LONGHAND_BIN"] = was_bin
    for env, want in (({"XDG_CURRENT_DESKTOP": "ubuntu:GNOME"}, "gnome"), ({"XDG_CURRENT_DESKTOP": "KDE"}, "kde"),
                      ({"XDG_CURRENT_DESKTOP": "sway"}, "sway"), ({"XDG_CURRENT_DESKTOP": "", "SWAYSOCK": "/x"}, "sway"),
                      ({"XDG_CURRENT_DESKTOP": "XFCE"}, "")):
        saved = {k: os.environ.get(k) for k in env}
        os.environ.update(env)
        got = ld.desktop()
        for k, v in saved.items():
            os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v)
        check(got == want, f"the desktop told by what it says of itself: {env} is {want or 'another'} ({got})")

    # The keys sheet: none of Longhand's own here, nothing to adopt or move.
    r = subprocess.run([sys.executable, str(ROOT / "windows" / "linux_desktop.py"), "keys", "state"], capture_output=True, text=True)
    st = json.loads(r.stdout or "{}")
    check(st.get("actions") == [] and st.get("owned") is False and "longhand toggle" in st.get("note", ""),
          f"the keys sheet is told the desktop keeps the keys ({st.get('note')})")
    r = subprocess.run([sys.executable, str(ROOT / "windows" / "linux_desktop.py"), "keys", "set", "page", "Alt+Super+K"],
                       capture_output=True, text=True)
    check("keyboard settings" in json.loads(r.stdout or "{}").get("error", ""), "…and a key moved there says where it is moved instead")

    # A notification: notify-send, under Longhand's name.
    fakes = tmp / "fakes"
    fakes.mkdir()
    log = tmp / "notified.txt"
    # Written whole, then moved: the shell makes `log` before printf fills
    # it, and the wait below read it empty (Arch CI, 2026-12-09).
    # The paths quoted (a temporary folder may have a space in it), and the
    # file waited for by its words, for up to 10 s: a busy runner started
    # notify-send after the 2.5 s this waited (2026-12-09).
    part, whole = shlex.quote(f"{log}.part"), shlex.quote(str(log))
    (fakes / "notify-send").write_text(f"#!/bin/sh\nprintf '%s\\n' \"$@\" > {part} && mv {part} {whole}\n")
    (fakes / "notify-send").chmod(0o755)
    real_path = os.environ["PATH"]
    os.environ["PATH"] = f"{fakes}{os.pathsep}{real_path}"
    sent = ld.notify("Pomodoro", "Focus done")
    until = time.monotonic() + 10
    while time.monotonic() < until and not (log.exists() and "Focus done" in log.read_text()):
        time.sleep(0.05)
    os.environ["PATH"] = real_path
    said = log.read_text().splitlines() if log.exists() else []
    check(sent and said[:1] == ["--app-name=Longhand"] and said[-2:] == ["Pomodoro", "Focus done"],
          f"a notification goes to the desktop's service by notify-send ({said})")

    # The doctor, on such a desktop.
    fake_bin = tmp / "doctor-bin"
    fake_bin.mkdir()
    (fake_bin / "longhand").symlink_to(longhand)
    env = dict(os.environ, LONGHAND_QT_HOST="1", PATH=f"{fake_bin}{os.pathsep}{real_path}")
    env.pop("LONGHAND_CONFIG", None)
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "doctor")], env=env, capture_output=True, text=True)
    lines = r.stdout.splitlines()
    check(any(l.startswith("ok") and "page (longhand)" in l for l in lines)
          and any(l.startswith("WARN") and "app menu" in l and "longhand install" in l for l in lines)
          and any(l.startswith("WARN") and "with the session" in l for l in lines)
          and not any("omarchy plugins" in l or "shell.json" in l for l in lines),
          f"the doctor: the host found, no entry and no session start named, Omarchy's plugins not asked for "
          f"({[l for l in lines if 'app menu' in l or 'session' in l]})")
    ld.install(out=io.StringIO(), scripts=scripts)
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "doctor")], env=env, capture_output=True, text=True)
    check(any(l.startswith("ok") and "app menu" in l for l in r.stdout.splitlines())
          and any(l.startswith("ok") and "with the session" in l and "--tray" in l for l in r.stdout.splitlines()),
          "…and once installed, both ok")
    # The links made, their folder off this terminal's PATH: said, with the
    # line that puts it there (they were "reachable", 2026-12-09); on PATH, ok.
    # The person's own longhand-read (uninstall's, above) made way for the
    # link; the folders with this machine's own links left out of the PATH.
    (ld.bin_dir() / "longhand-read").unlink(missing_ok=True)
    ld.install(out=io.StringIO(), scripts=scripts)
    lean = os.pathsep.join(d for d in env["PATH"].split(os.pathsep)
                           if d and not any((pathlib.Path(d) / name).exists() for name in ld.COMMANDS[:-1]))
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "doctor")], env=dict(env, PATH=lean), capture_output=True, text=True)
    check(any(l.startswith("WARN") and "commands by name" in l and "PATH lacks" in l and ".profile" in l
              for l in r.stdout.splitlines()),
          f"…the commands' folder off PATH is named ({[l for l in r.stdout.splitlines() if 'by name' in l]})")
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "doctor")],
                       env=dict(env, PATH=f"{ld.bin_dir()}{os.pathsep}{lean}"), capture_output=True, text=True)
    check(any(l.startswith("ok") and "commands by name" in l and "on PATH" in l for l in r.stdout.splitlines()),
          f"…and ok once it is on PATH ({[l for l in r.stdout.splitlines() if 'by name' in l]})")
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "doctor")], env=dict(env, XDG_CURRENT_DESKTOP="sway"),
                       capture_output=True, text=True)
    check(any(l.startswith("ok") and "with the session" in l and "sway starts what its config says" in l
              for l in r.stdout.splitlines()), "…on Sway, which reads no autostart entry, the exec line it needs")
    ld.uninstall(out=io.StringIO(), scripts=scripts, ask=False)

    # tools/install: how the venv is made.
    install = load_install()
    venv = tmp / "repo-venv"
    empty = tmp / "nothing"
    empty.mkdir()
    os.environ["PATH"] = str(empty)
    argv, problem = install.linux_venv_argv(venv)
    check(argv == [] and "uv" in problem and "3.11" in problem, f"no uv, no Python 3.11: what to get is said ({problem.splitlines()[0]})")
    py = empty / "python3.12"
    py.write_text("#!/bin/sh\necho True\n")
    py.chmod(0o755)
    argv, problem = install.linux_venv_argv(venv)
    check(argv == [str(py), "-m", "venv", str(venv)] and not problem, f"…a python3 of 3.11 or newer: its venv ({argv})")
    uv = home / ".local" / "bin" / "uv"
    uv.parent.mkdir(parents=True, exist_ok=True)
    uv.write_text("#!/bin/sh\n")
    uv.chmod(0o755)
    argv, problem = install.linux_venv_argv(venv)
    check(argv[:1] == [str(uv)] and "only-managed" in argv and argv[-1] == str(venv),
          f"…uv, found where its installer puts it though not on PATH: a Python of uv's own ({argv})")
    os.environ["PATH"] = real_path

    # tools/install, once in Longhand's venv: windows/ installed, the
    # entries, the doctor, and the last lines; nothing asked off a terminal.
    calls = []

    class Done:
        returncode = 0

    install.run = lambda cmd, **kw: calls.append([str(c) for c in cmd]) or Done()
    install.in_venv = lambda: True
    install.linux_uv = lambda: ""
    real_exe = sys.executable
    sys.executable = str(scripts / "python")

    class Args:
        vault, no_open, no_autostart, no_path = "", True, False, False
    out = io.StringIO()
    os.environ["LONGHAND_PATH_BEFORE"] = str(empty)        # a terminal whose PATH does not find `longhand`
    try:
        with contextlib.redirect_stdout(out):
            code = install.linux(Args())
    finally:
        sys.executable = real_exe
        os.environ.pop("LONGHAND_PATH_BEFORE", None)
    said = out.getvalue()
    check(code == 0 and any(c[1:] == ["-m", "pip", "install", "--quiet", "-e", str(ROOT / "windows")] for c in calls),
          f"tools/install: `pip install -e windows` into Longhand's venv ({[c[1:4] for c in calls]})")
    check(ld.ours(ld.entry_path()) and ld.autostart() == f"{longhand} --tray"
          and any(c[1:] == [str(ROOT / "tools" / "doctor"), "--summary"] for c in calls),
          "…the app menu's entry and the session's start written, the doctor's summary run")
    last = said.strip().splitlines()
    check(last[0].startswith("fetching Qt (PySide6) into ") and "about 700 MB on disk" in last[0]
          or importlib.util.find_spec("PySide6") is not None,
          f"…Qt's size said as it is on disk, before pip's quiet minutes ({last[:1]})")
    check("Longhand is installed, from this copy." in last and "Open it: the app menu" in said and f"{ld.bound_as(longhand)} toggle" in said
          and last[-1].startswith("Update: longhand update · Remove: longhand uninstall") and "[y/N]" not in said,
          f"…and it ends on the block: how to open it and bind its keys, asking nothing off a terminal ({last[-1]})")
    ld.uninstall(out=io.StringIO(), scripts=scripts, ask=False)

    # Qt's X11 library, looked for before Qt (2026-11-29): an app menu
    # launch on X11 without it died with nothing shown.
    def missing(name):
        raise OSError(f"{name}: cannot open shared object file")
    x11 = {"DISPLAY": ":0"}
    check(ld.x11_wanted(x11) and not ld.x11_wanted({"DISPLAY": ":0", "WAYLAND_DISPLAY": "wayland-0"})
          and not ld.x11_wanted({"DISPLAY": ":0", "QT_QPA_PLATFORM": "offscreen"})
          and ld.x11_wanted({"WAYLAND_DISPLAY": "w", "QT_QPA_PLATFORM": "xcb"}) and not ld.x11_wanted({}),
          "X11 is what Qt takes: QT_QPA_PLATFORM's first choice, else a DISPLAY with no Wayland session")
    problem = ld.display_problem(x11, loads=missing)
    check("libxcb-cursor.so.0" in problem and ("sudo " in problem or "package manager" in problem),
          f"…without libxcb-cursor, what is missing and the line that adds it ({problem})")
    check(ld.display_problem(x11, loads=lambda name: None) == ""
          and ld.display_problem({"WAYLAND_DISPLAY": "w"}, loads=missing) == "",
          "…nothing said when it loads, or on Wayland, which does not need it")

    # Uninstall asks first from a terminal, on every system (upkeep.declined).
    import importlib.util as iu
    spec = iu.spec_from_file_location("longhand_upkeep_test", ROOT / "tools" / "upkeep.py")
    upkeep = iu.module_from_spec(spec)
    spec.loader.exec_module(upkeep)

    class Tty(io.StringIO):
        def isatty(self):
            return True
    real_stdin = sys.stdin
    said_lines = []
    try:
        sys.stdin = Tty("n\n")
        with contextlib.redirect_stdout(io.StringIO()) as asked:
            no = upkeep.declined("its commands", said_lines.append)
        sys.stdin = Tty("y\n")
        with contextlib.redirect_stdout(io.StringIO()):
            yes = upkeep.declined("its commands", said_lines.append)
        sys.stdin = Tty("")
        with contextlib.redirect_stdout(io.StringIO()):
            eof = upkeep.declined("its commands", said_lines.append)
        sys.stdin = Tty("n\n")
        unasked = upkeep.declined("its commands", said_lines.append, ask=False)
        sys.stdin = io.StringIO("n\n")
        piped = upkeep.declined("its commands", said_lines.append)
    finally:
        sys.stdin = real_stdin
    check(no and eof and not yes and "[y/N]" in asked.getvalue() and said_lines == ["nothing removed", "nothing removed"],
          "uninstall from a terminal asks once: no (or nothing) removes nothing, and says so; y goes on")
    check(not unasked and not piped, "…--yes, or no terminal, is not asked")
    scripts2 = fake_venv(tmp / "again")
    ld.install(out=io.StringIO(), scripts=scripts2)
    try:
        sys.stdin = Tty("n\n")
        out = io.StringIO()
        with contextlib.redirect_stdout(io.StringIO()):
            code = ld.uninstall(out=out, scripts=scripts2)
    finally:
        sys.stdin = real_stdin
    check(code == 1 and ld.ours(ld.entry_path()) and "nothing removed" in out.getvalue(),
          f"…this desktop's uninstall, answered no, leaves the app menu's entry ({code})")
    ld.uninstall(out=io.StringIO(), scripts=scripts2, ask=False)
    check(not ld.ours(ld.entry_path()), "…and with --yes it goes")

    # The same words on every system (2026-11-29): `longhand doctor` here
    # too, `longhand tools` on Omarchy, and Linux's help not Windows'.
    host_help = subprocess.run([sys.executable, str(ROOT / "windows" / "longhand_host.py"), "--help"],
                               capture_output=True, text=True).stdout
    omarchy_help = subprocess.run([sys.executable, str(ROOT / "cli" / "longhand"), "--help"],
                                  capture_output=True, text=True).stdout
    check("doctor" in host_help and "tools" in host_help and "app menu" in host_help and "Start menu" not in host_help,
          "the host's longhand has doctor and tools, and Linux's help says the app menu, not the Start menu")
    check("doctor" in omarchy_help and "tools" in omarchy_help, "Omarchy's longhand has doctor and tools too")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
