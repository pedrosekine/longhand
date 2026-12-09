"""Longhand on Windows: a host that stands in for omarchy-shell.

It holds the page (plugin-page/, loaded as it is), opens it when asked, and
stays by the clock with the timer and the next deadline, as the shell's bar
has them. The page imports Quickshell, Quickshell.Io, Quickshell.Wayland,
qs.Commons and qs.Ui; the host gives it each under its own name (shim/,
qs_io.py, qs_wayland.py).

    longhand                      today's note, as a window — and Longhand stays in the tray
    longhand --overlay            the page over everything (again: away)
    longhand --tray               in the tray only, nothing opened (for the start of a session)
    longhand summon ['{json}']    as `omarchy-shell shell summon longhand.page` (or: summon alongside)
    longhand toggle ['{json}']    as `omarchy-shell shell toggle longhand.page`
    longhand timer                the timer's popup, by the clock (again: away), as `omarchy-shell longhand.pomo toggle`
    longhand deadlines            the deadlines' popup, as `omarchy-shell longhand.deadline toggle`
    longhand quit
    longhand install [--no-autostart] [--no-path]   in the Start menu, started with the session, and
                                  the commands on PATH in ~/.local/bin (shortcuts.py; on Linux
                                  without Omarchy, the app menu: linux_desktop.py)
    longhand uninstall [--yes]    all of that taken away; says what it leaves (the notes, the config, the code)
    longhand update               the newest release (a git pull in a clone), the install again, Longhand
                                  started again (tools/upkeep.py; --from-app: in a process of its own,
                                  as the page and the menu start it; --prepare: only download it)
    longhand version [--json]     which Longhand this is, and a newer one when GitHub was asked
                                  (tools/updates.py: --check asks now, --if-due once a day)
    longhand tools                the optional programs the doctor finds missing (PDF export, PDF
                                  reading, OCR), installed with Homebrew or winget (tools/install
                                  --tools-only; the same in a clone and in a one-line install's copy)

One Longhand runs at a time: a second `longhand` tells the first what was
asked and ends. From anywhere, Win+Alt+\\ is the window and Win+Alt+= the
overlay (hotkeys.py). On a Linux desktop without Omarchy (GNOME, KDE, Sway:
linux_desktop.py) the same host runs with no keys of its own: the
desktop's settings bind them to `longhand toggle` and `longhand summon
alongside`.

    longhand --sandbox DIR        a throwaway vault, config and state in DIR
    python windows/longhand_host.py --sandbox DIR --check OUT.json [--shot OUT.png]
                                  type into it, save, read it back, say what happened
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
MACOS = sys.platform == "darwin"
# Linux without Omarchy's shell (GNOME, KDE, Sway…): this host, with its
# Linux parts in linux_desktop.py (2026-11-29).
LINUX = sys.platform.startswith("linux")
MACOS_DIR = REPO / "macos"
sys.path.insert(0, str(HERE))
if MACOS:
    sys.path.insert(0, str(MACOS_DIR))


def mac_module(name: str):
    """macos/<name>.py, by its path. Five of its modules share a name with
    one in windows/ (notify, hotkeys, palette, play_sound, shortcuts), and
    qs_io puts windows/ back in front of sys.path when it is imported: a
    plain `import notify` after that is Windows' one. Found 2026-11-28: the
    Longhand started at login (`--tray`, which imports qs_io before it
    listens) listened where no other `longhand` looked, so each started a
    second one."""
    import importlib.util
    key = "longhand_macos_" + name
    if key not in sys.modules:
        spec = importlib.util.spec_from_file_location(key, MACOS_DIR / f"{name}.py")
        module = importlib.util.module_from_spec(spec)
        sys.modules[key] = module
        spec.loader.exec_module(module)
    return sys.modules[key]


def sandbox(root: Path) -> dict:
    """A vault, a config and a state folder of the spike's own."""
    vault = root / "vault"
    (vault / "daily").mkdir(parents=True, exist_ok=True)
    cfg_dir = root / "config" / "longhand"
    cfg_dir.mkdir(parents=True, exist_ok=True)
    (root / "state").mkdir(parents=True, exist_ok=True)
    cfg = {
        "vault": vault.as_posix(),
        "daily": {"dir": "daily", "format": "YYYY-MM-DD"},
        "agentDir": "agents/longhand",
        "runner": (REPO / "agent" / "longhand-agent").as_posix(),
        "read": (REPO / "cli" / "longhand-read").as_posix(),
        # This checkout's `longhand version`, not an install's.
        "longhand": (REPO / "windows" / "longhand_host.py").as_posix(),
        "languages": ["English"],
        "weekStart": "monday",
    }
    path = cfg_dir / "config.json"
    if not path.exists():
        path.write_text(json.dumps(cfg, indent=2), encoding="utf-8")
    os.environ["XDG_CONFIG_HOME"] = (root / "config").as_posix()
    os.environ["XDG_STATE_HOME"] = (root / "state").as_posix()
    os.environ["LONGHAND_SILENT"] = "1"
    # A sandbox never asks GitHub for the newest release (tools/updates.py):
    # a file that is not there, a look that fails, silent.
    os.environ.setdefault("LONGHAND_UPDATES_URL", (root / "no-release.json").as_uri())
    return {"vault": vault, "state": root / "state", "note": vault / "daily" / f"{datetime.date.today():%Y-%m-%d}.md"}


def instance_name() -> str:
    """One Longhand for each config: a sandbox does not answer for the real one."""
    if MACOS:
        return mac_module("notify").instance_name()
    if LINUX:
        import linux_desktop
        return linux_desktop.instance_name()       # a socket in XDG_RUNTIME_DIR, by its full path
    config = os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")
    return "longhand-" + hashlib.md5(os.path.normcase(os.path.abspath(config)).encode()).hexdigest()[:12]


def say(bridge, title: str, body: str, sound: str = "") -> None:
    """A notification from the running Longhand. Windows' comes from the
    tray (Main.qml). On macOS the tray's goes nowhere: Qt posts it through
    NSUserNotificationCenter, which is gone. Longhand.app, with a bundle of
    its own, posts through the notification centre (macos/usernotify.py):
    Longhand's name and icon, a click opens today's note. Run otherwise
    (the venv's Python, no bundle: 2026-11-28), it is said as `pomo` says it
    with no Longhand running, by osascript, off the main thread: it takes a
    moment.

    `sound` (macOS): the bell `pomo` would have rung itself, rung as the
    notification's own sound, so macOS keeps it quiet in a Focus as it keeps
    the notification (2026-11-29: nothing else tells an app a Focus is on
    without Apple's own entitlement, macos/usernotify.py). Not asked yet
    whether it may notify, Longhand says it by osascript and rings it by
    afplay; refused, it only rings it."""
    if MACOS:
        import threading
        notify = mac_module("notify")

        def otherwise() -> None:
            notify.osascript_notify(title, body)
            if sound:
                notify.ring(sound)

        def refused() -> None:
            # The person said no to Longhand's notifications: none comes as
            # Script Editor's instead, but the bell still rings.
            if sound:
                notify.ring(sound)
        un = mac_module("usernotify")
        if un.available() and un.post(title, body, sound=sound, otherwise=otherwise, refused=refused):
            return
        threading.Thread(target=otherwise, daemon=True).start()
        return
    if LINUX:
        # The desktop's notification service, by notify-send, under
        # Longhand's name: the tray's message is drawn only where there is
        # a tray (not stock GNOME). The tray's, without notify-send.
        import linux_desktop
        if linux_desktop.notify(title, body):
            return
    bridge.notifyRequested.emit(title, body)


def tell_running(message: dict | None) -> bool:
    """Hand what was asked to the Longhand already running; False when none
    is. None asks nothing: only whether one answers."""
    from PySide6.QtNetwork import QLocalSocket
    sock = QLocalSocket()
    sock.connectToServer(instance_name())
    if not sock.waitForConnected(300):
        return False
    if message is not None:
        if os.name == "nt":
            import ctypes
            ctypes.windll.user32.AllowSetForegroundWindow(-1)      # it may come to the front: we were asked to
        sock.write((json.dumps(message) + "\n").encode("utf-8"))
        sock.waitForBytesWritten(1000)
    sock.disconnectFromServer()
    return True


def tell_running_mac(message: dict | None) -> bool:
    """tell_running, without Qt: the running Longhand's Unix socket
    (macos/notify.instance_name, which its QLocalServer listens on; on
    Linux linux_desktop.instance_name)."""
    import socket
    path = instance_name()
    if not os.path.exists(path):
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.0)
            s.connect(path)
            if message is not None:
                s.sendall((json.dumps(message) + "\n").encode("utf-8"))
        return True
    except OSError:
        return False


QUIT = {"do": "quit"}
# How long a Longhand that finds another starting waits for it to answer:
# Qt and the page take a few seconds to load, and on a busy Windows more
# than 15 (tests/page/run.py, 2026-11-26). LONGHAND_STARTING: a test's.
STARTING = float(os.environ.get("LONGHAND_STARTING") or 30.0)


def lock_path() -> str:
    """The file whose lock makes a Longhand the one for its config: beside
    its socket on macOS and Linux (XDG_RUNTIME_DIR, else a folder of the
    person's own, ~/Library/Caches/Longhand or ~/.cache/longhand: no other
    user can make it first, as in /tmp until 2026-12-09), under the
    person's own temporary folder on Windows, where the name is a
    pipe's. Per person and per config, as the socket is: a sandbox's is
    its own."""
    name = instance_name()
    if os.name == "nt":
        import tempfile
        return os.path.join(tempfile.gettempdir(), name + ".lock")
    return (name[:-len(".sock")] if name.endswith(".sock") else name) + ".lock"


def the_one(asked: dict | None, tell) -> tuple[object | None, int | None]:
    """Whether this process is the Longhand for its config: (the lock, held
    for as long as it runs, None) when it is; (None, exit code) when another
    is, once it was handed what was asked.

    Asking the socket first and listening after was a race (2026-11-29): the
    one-line install on a Mac loaded the login item (RunAtLoad: `--tray`)
    and opened the page a moment later, neither Longhand was listening yet
    while Qt and the page loaded, so each found none and listened, the
    second removing the first's socket: two Longhands, the first unreachable
    (no `longhand quit`, no timer notifications) with its own menu bar items
    and keys. Now the lock comes before Qt is listening: one process has it;
    another hands what was asked over once the one with it answers (`tell`:
    tell_running_mac before Qt, tell_running after), within STARTING, and
    ends. `--tray` asks nothing, and ends as soon as one answers. `longhand
    quit` with the lock free finds none running and starts none. A lock left
    by a Longhand that crashed is stale (its process is gone: QLockFile
    looks) and taken over. With no lock to be had (a folder not writable),
    Longhand goes on without, as before."""
    import time
    from PySide6.QtCore import QLockFile
    lock = QLockFile(lock_path())
    # Stale only for its process gone, never for its age: a Longhand runs
    # for days.
    lock.setStaleLockTime(0)
    start = time.monotonic()
    until = start + STARTING
    waiting_said = asked_fresh = False
    while True:
        if lock.tryLock(0):
            if asked == QUIT:
                lock.unlock()
                return None, 0                  # none was running
            return lock, None
        if lock.error() != QLockFile.LockError.LockFailedError:
            to_log(rotate=False)                # Windows, no console: somewhere to say it
            print(f"longhand: no lock at {lock_path()} ({lock.error().name}); going on without one", file=sys.stderr)
            return None, None
        if tell(asked):
            return None, 0
        # Thirty seconds of nothing were a hang with no word (2026-12-09):
        # in a terminal it is said after three.
        if not waiting_said and time.monotonic() - start > 3 and sys.stderr is not None and sys.stderr.isatty():
            print("longhand: waiting for the Longhand already started to answer…", file=sys.stderr)
            waiting_said = True
        if time.monotonic() > until:
            info = lock.getLockInfo()               # (pid, host, app), as PySide gives it
            pid = info[0] if isinstance(info, tuple) and info else "?"
            if not asked_fresh and asked != QUIT and isinstance(pid, int):
                asked_fresh = True
                if start_fresh(pid):
                    until = time.monotonic() + STARTING
                    continue
            unanswered(pid)
            return None, 1
        time.sleep(0.1)


def unanswered(pid) -> None:
    """A Longhand holds the lock and does not answer (hung, or stopped in a
    debugger): said where the person will see it, the terminal or a
    notification off one (an app menu's launch was a click with nothing
    after it, 2026-12-09), with how to end it."""
    end = (f"Task Manager ends it (pythonw.exe, pid {pid})" if os.name == "nt"
           else f"Activity Monitor ends it (pid {pid})" if MACOS else f"`kill {pid}` ends it")
    body = (f"The Longhand already running (pid {pid}) does not answer. {end}; then start Longhand again. "
            "What was typed in it in its last seconds may be lost.")
    to_log(rotate=False)
    print(f"longhand: {body}", file=sys.stderr)
    if sys.stderr is not None and sys.stderr.isatty() or os.environ.get("LONGHAND_SILENT"):
        return                                  # a terminal heard it; a sandbox shows nothing
    try:
        if LINUX:
            import linux_desktop
            linux_desktop.notify("Longhand does not answer", body)
        elif MACOS:
            mac_module("notify").osascript_notify("Longhand does not answer", body)
    except Exception:  # noqa: BLE001 — said in the log already
        pass


def start_fresh(pid: int) -> bool:
    """From a terminal on macOS or Linux, with the Longhand holding the
    lock not answering: asked whether to ask it to quit (SIGTERM, which a
    Longhand answers by saving and quitting, quit_on_term) and start
    afresh. True once it has ended. Never killed outright: a hung one may
    hold words not yet written, and that is the person's call (unanswered
    says how). Not on Windows, whose only way to end another is that."""
    import signal
    import time
    sys.path.insert(0, str(REPO / "tools"))
    try:
        import upkeep
        if os.name == "nt" or not upkeep.interactive():
            return False
    finally:
        sys.path.pop(0)
    try:
        answer = input(f"The Longhand already running (pid {pid}) does not answer. Ask it to quit and start "
                       "a new one? [y/N] ")
    except EOFError:
        answer = ""
    if answer.strip().lower() not in ("y", "yes"):
        return False
    try:
        os.kill(pid, signal.SIGTERM)
    except OSError:
        return True                             # gone already
    until = time.monotonic() + 10
    while time.monotonic() < until:
        try:
            os.kill(pid, 0)
        except OSError:
            return True
        time.sleep(0.2)
    return False


def to_console() -> None:
    """Somewhere to say a thing. Started as `longhand.exe` this is a program
    without a console, and what it prints goes nowhere; the terminal it was
    started from is taken up, when there is one."""
    if os.name != "nt" or sys.stdout is not None:
        return
    import ctypes
    from ctypes import wintypes

    class Entry(ctypes.Structure):          # PROCESSENTRY32W
        _fields_ = [("dwSize", wintypes.DWORD), ("cntUsage", wintypes.DWORD), ("th32ProcessID", wintypes.DWORD),
                    ("th32DefaultHeapID", ctypes.c_size_t), ("th32ModuleID", wintypes.DWORD),
                    ("cntThreads", wintypes.DWORD), ("th32ParentProcessID", wintypes.DWORD),
                    ("pcPriClassBase", wintypes.LONG), ("dwFlags", wintypes.DWORD), ("szExeFile", wintypes.WCHAR * 260)]

    k32 = ctypes.windll.kernel32
    k32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    k32.Process32FirstW.argtypes = k32.Process32NextW.argtypes = (wintypes.HANDLE, ctypes.POINTER(Entry))
    k32.CloseHandle.argtypes = (wintypes.HANDLE,)
    parent: dict[int, int] = {}
    snap = k32.CreateToolhelp32Snapshot(2, 0)               # TH32CS_SNAPPROCESS
    if snap and snap != wintypes.HANDLE(-1).value:
        entry = Entry()
        entry.dwSize = ctypes.sizeof(Entry)
        more = k32.Process32FirstW(snap, ctypes.byref(entry))
        while more:
            parent[entry.th32ProcessID] = entry.th32ParentProcessID
            more = k32.Process32NextW(snap, ctypes.byref(entry))
        k32.CloseHandle(snap)
    # Whose terminal: not the one above (that is longhand.exe, which has no
    # console either) but the first up the line that has one.
    pid = os.getpid()
    for _ in range(5):
        pid = parent.get(pid, 0)
        if not pid:
            return
        if k32.AttachConsole(pid):
            break
    else:
        return
    try:
        sys.stdout = sys.stderr = open("CONOUT$", "w", encoding="utf-8", errors="replace")
        print()                                              # the prompt is already back: start on a line of our own
    except OSError:
        sys.stdout = sys.stderr = None


def log_path() -> Path:
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")
    return state / "longhand" / "host.log"


_LOG: list[Path] = []                           # host.log, once this process writes to it
QT_LOG: list = []                               # qt_log's handler, once installed


def to_log(rotate: bool = True) -> Path | None:
    """Started from the Start menu (longhand.exe, no console), what the
    host says went nowhere, and a page that did not load was a click with
    nothing after it (2026-11-29). Said into host.log in Longhand's state
    folder instead, each run under a line of its own; the file is started
    again once it grows past 256 KB (the one before kept as host.log.old).
    None with a console, or no file to write; the same path again once
    open.

    Opened once this is the Longhand (main, after the_one): a second
    Longhand started while the first runs hands over what was asked and
    ends without touching the file, which the first holds open (moving it
    away failed with WinError 32 and both wrote into it). A second one
    that has something to say (the first did not answer) writes it without
    `rotate`, at the end of the file."""
    if _LOG:
        return _LOG[0]
    if os.name != "nt" or sys.stderr is not None:
        return None
    path = log_path()
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        if rotate and path.is_file() and path.stat().st_size > 256_000:
            os.replace(path, path.with_name("host.log.old"))
    except OSError:
        pass                                    # not moved: written on
    try:
        f = open(path, "a", encoding="utf-8", errors="replace", buffering=1)
    except OSError:
        return None
    f.write(f"\n--- {datetime.datetime.now():%Y-%m-%d %H:%M:%S} longhand {' '.join(sys.argv[1:])}\n")
    sys.stderr = f
    if sys.stdout is None:
        sys.stdout = f
    _LOG.append(path)
    return path


def tell_not_loaded(log: Path | None) -> None:
    """A page that did not load, said where it can be seen: a message box
    naming the log, when there is no console to say it in."""
    if os.name != "nt" or log is None:
        return
    import ctypes
    ctypes.windll.user32.MessageBoxW(None, f"Longhand's page did not load. What went wrong is in:\n\n{log}",
                                     "Longhand", 0x10)          # MB_ICONERROR


# Why Longhand is quitting, when it is not the person's Quit (the menu's,
# Cmd+Q): `longhand quit` asked it (an update does), a signal (the session
# ending on Linux, launchctl), Windows ending the session. Only the
# person's Quit installs an update got ready (upkeep.after_quit,
# 2026-12-09, Settings → Updates, "Install when I quit").
QUIT_BY: list[str] = []


def update_on_the_way_out() -> None:
    """The update got ready, started as Longhand quits by the person's
    choice, when Settings → Updates says so (upkeep.after_quit): in a
    process of its own that waits for this one to end."""
    if QUIT_BY:
        return
    try:
        if str(REPO / "tools") not in sys.path:
            sys.path.insert(0, str(REPO / "tools"))
        import upkeep
        upkeep.after_quit(os.getpid())
    except Exception as e:  # noqa: BLE001 — Longhand quits as it always did
        print(f"longhand-host: no update on the way out ({e})", file=sys.stderr)


def save_at_session_end(app, root):
    """What is typed reaches the disk when Windows ends the session (sign-out,
    restart, shutdown) with Longhand still running: the last words can sit in
    the page's save timer (300 ms) or be on their way to the file, and once
    Windows has asked, the process is gone within moments. Quitting from the
    tray waits for the save (Main.qml, `leave`); this is the same for the end
    of the session.

    Windows asks each top-level window (WM_QUERYENDSESSION, then
    WM_ENDSESSION); Qt answers through a window of its own and turns the two
    into commitDataRequest and aboutToQuit. In the tray, with the page never
    opened, Qt had no such window and heard nothing: one is made here,
    hidden, never shown. Returned, to be held, with what is done when asked."""
    import time
    from PySide6.QtCore import QEventLoop, QMetaObject
    from PySide6.QtGui import QWindow

    def save(*_):
        QMetaObject.invokeMethod(root, "saveNow")
        until = time.monotonic() + 3.0          # Windows waits about five seconds before it asks the person
        while root.property("noteSaving") and time.monotonic() < until:
            app.processEvents(QEventLoop.ProcessEventsFlag.ExcludeUserInputEvents, 50)

    def ending(*_):
        QUIT_BY.append("session")                # the session ends: nothing started on the way out
        save()

    app.commitDataRequest.connect(ending)
    app.aboutToQuit.connect(save)
    listener = QWindow()
    listener.setTitle("")
    listener.create()
    return listener, save


def ask_mac(opened):
    """Longhand.app's question to macOS, asked of the person once
    (2026-11-29): may it send notifications (macos/usernotify.py), a click on
    one doing `opened` (today's note). Only with a bundle of its own: run as
    the venv's Python there is nobody to ask for. A click comes on a thread
    of macOS's: it is handed to Qt's. Returned, to be held."""
    from PySide6.QtCore import QObject, Signal, Slot

    class Opener(QObject):
        clicked = Signal()

        @Slot()
        def open(self):
            opened()

    opener = Opener()
    opener.clicked.connect(opener.open)
    un = mac_module("usernotify")
    if un.available():
        un.on_open(opener.clicked.emit)
        # Not over the first run: macOS's question came up before the page
        # had asked where the notes are (2026-11-29). Asked once a config
        # is there, which the first run writes; until then a look every
        # two seconds, no more.
        if config_file().is_file():
            un.authorize()
        else:
            from PySide6.QtCore import QTimer
            wait = QTimer(opener)
            wait.setInterval(2000)

            def look():
                if config_file().is_file():
                    wait.stop()
                    un.authorize()
            wait.timeout.connect(look)
            wait.start()
    return opener


def config_file() -> Path:
    """The config the page reads (Service.qml's configPath)."""
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "longhand" / "config.json"


def files_given(app, act):
    """A PDF or a note dropped on the Dock's icon, or opened with Finder's
    "Open With" (Info.plist's CFBundleDocumentTypes, macos/shortcuts.py):
    AppKit tells the app delegate (application:openFiles:), which Qt's
    already answers with a FileOpen event to the app, so it is heard here
    rather than in the delegate (cocoa.on_reopen's way). Opened in the
    page as `longhand summon '{"open": path}'` opens it (Page.qml,
    openGiven). Returned, to be held."""
    from PySide6.QtCore import QEvent, QObject

    class Given(QObject):
        def eventFilter(self, obj, event):
            if event.type() == QEvent.Type.FileOpen:
                path = event.file() or event.url().toLocalFile()
                if path:
                    act({"do": "summon", "payload": json.dumps({"shape": "alongside", "open": path})})
                return True
            return False

    given = Given()
    app.installEventFilter(given)
    return given


def page_showing(app) -> bool:
    """Whether the page is showing, as its window or as the overlay: a
    visible window that is not a card under the menu bar (the timer's, the
    deadlines'; KeyboardPanel's `popupCard`)."""
    return any(w.isVisible() and not w.property("popupCard") for w in app.allWindows())


def quit_on_term(app):
    """On a Mac, SIGTERM is how Longhand is told to stop when it is not
    asked through AppKit: `launchctl bootout` of its LaunchAgent, `kill`,
    a script (on Linux, the session's end too). Python's own answer is to end at once, past the page's save
    timer; here it quits as Cmd+Q does, and aboutToQuit saves what is typed
    (save_at_session_end). Python hears a signal only while it runs, and
    under Qt's loop it runs only when Qt calls it: the signal's number is
    written to a socket (signal.set_wakeup_fd) that Qt watches, so Qt calls
    in when one comes and not otherwise (2026-11-29: a timer four times a
    second was most of Longhand's idle wakeups). Returned, to be held."""
    import signal
    import socket
    from PySide6.QtCore import QSocketNotifier, QTimer

    def asked(*_):
        QUIT_BY.append("signal")                 # not the person's Quit: no update on the way out
        QTimer.singleShot(0, app.quit)

    signal.signal(signal.SIGTERM, asked)
    signal.signal(signal.SIGHUP, asked)
    ours, theirs = socket.socketpair()
    for s in (ours, theirs):
        s.setblocking(False)
    signal.set_wakeup_fd(theirs.fileno(), warn_on_full_buffer=False)
    heard = QSocketNotifier(ours.fileno(), QSocketNotifier.Type.Read)

    def woken() -> None:
        # Python runs the handler above as soon as it runs at all: here.
        try:
            ours.recv(64)
        except OSError:
            pass
    heard.activated.connect(woken)
    return heard, ours, theirs


def main() -> int:
    if sys.argv[1:2] in (["version"], ["--version"], ["-V"]):
        # Its own words (tools/updates.py), the same on every system: the
        # page and the menu ask it which Longhand this is, and whether a
        # newer one is out. No console made and no Qt: the page reads it.
        # `--version` and `-V` too, the words a command is first asked in.
        sys.path.insert(0, str(REPO / "tools"))
        import updates
        return updates.main(sys.argv[2:])
    ap = argparse.ArgumentParser(prog="longhand", description=(
        "Longhand's page on macOS" if MACOS else "Longhand's page on Linux" if LINUX else "Longhand's page on Windows"))
    ap.add_argument("command", nargs="?", choices=("summon", "toggle", "timer", "deadlines", "quit", "install", "uninstall",
                                                    "update", "tools", "doctor", "version"),
                    help=("what to ask of Longhand; timer, deadlines: the popup under the menu bar; "
                          "install: Longhand.app, Longhand started at login, the commands on PATH") if MACOS else
                         ("what to ask of Longhand; timer, deadlines: the popup by the tray; "
                          "install: the app menu's entry, Longhand started with the session, the commands on PATH") if LINUX else
                         ("what to ask of Longhand; timer, deadlines: the popup by the clock; "
                          "install: the Start menu entry, Longhand started with the session, the commands on PATH"))
    ap.add_argument("payload", nargs="?", default="", help='for summon and toggle: {"shape":"alongside"}, {"goto":"…"}')
    ap.add_argument("--overlay", action="store_true", help="the page over everything, instead of as a window")
    ap.add_argument("--tray", action="store_true", help="start in the menu bar, nothing opened" if MACOS else "start in the tray, nothing opened")
    ap.add_argument("--no-autostart", action="store_true", help="with install: not started with the session")
    ap.add_argument("--no-path", action="store_true",
                    help="with install: the commands not put on PATH (in ~/.local/bin), and taken off it")
    ap.add_argument("-V", "--version", action="store_true", help="which Longhand this is (as `longhand version`)")
    ap.add_argument("--yes", action="store_true", help="with uninstall: not asked first")
    ap.add_argument("--summary", action="store_true",
                    help="with doctor: how many checks pass, and only what to fix (what an install ends with)")
    ap.add_argument("--from-app", action="store_true",
                    help="with update: in a process of its own, as the page starts it (update-app.log in the state folder)")
    ap.add_argument("--prepare", action="store_true",
                    help="with update: only download the newer version the look saw, for an update later (Settings → Updates)")
    ap.add_argument("--sandbox", type=Path, help="use a throwaway vault, config and state in this folder")
    ap.add_argument("--check", type=Path, help="drive the page and write what happened to this JSON file")
    ap.add_argument("--shot", type=Path, help="with --check: save a picture of the window here")
    ap.add_argument("--popups", action="store_true",
                    help="with --check: drive the timer's and the deadlines' popups instead of the page (popup_check.py)")
    args = ap.parse_args()

    if args.command == "update":
        # The same on every system (2026-11-29): a git pull (or the newest
        # release, in a copy the one-line install made), the install again,
        # the Longhand running quit and started again. From the page, in a
        # process of its own that outlives this Longhand (upkeep.app_update).
        sys.path.insert(0, str(REPO / "tools"))
        import upkeep
        if args.prepare:
            return upkeep.prepare()
        if args.from_app:
            return upkeep.start_app_update()
        to_console()
        return upkeep.update()
    if args.command == "doctor":
        # The same word on every system (2026-11-29): `longhand doctor`
        # was Omarchy's only, and `longhand-doctor` elsewhere.
        # The venv's own longhand-doctor, beside this Python: on Windows it
        # brings the stand-ins and UTF-8 the doctor runs with.
        to_console()
        import subprocess
        own = Path(sys.executable).with_name("longhand-doctor.exe" if os.name == "nt" else "longhand-doctor")
        more = ["--summary"] if args.summary else []
        if own.is_file():
            return subprocess.call([str(own), *more])
        return subprocess.call([sys.executable, str(REPO / "tools" / "doctor"), *more])
    if args.command == "tools":
        # What the doctor's summary names when a feature can be added: a
        # word a one-line install has too (`tools/install --tools` was a
        # path only a clone has, 2026-11-29).
        to_console()
        sys.path.insert(0, str(REPO / "tools"))
        import upkeep
        import subprocess
        return subprocess.call([upkeep.console_python(), str(REPO / "tools" / "install"), "--tools-only"])
    if args.command in ("install", "uninstall"):
        if LINUX:
            import linux_desktop
            if args.command == "install":
                return linux_desktop.install(not args.no_autostart, with_path=not args.no_path)
            return linux_desktop.uninstall(ask=not args.yes)
        if MACOS:
            sc = mac_module("shortcuts")
            return (sc.install(not args.no_autostart, with_path=not args.no_path) if args.command == "install"
                    else sc.uninstall(ask=not args.yes))
        import shortcuts
        to_console()
        if args.command == "install":
            return shortcuts.install(not args.no_autostart, with_path=not args.no_path)
        return shortcuts.uninstall(ask=not args.yes)

    box = sandbox(args.sandbox.resolve()) if args.sandbox else None

    def start_log() -> Path | None:
        """No console (the Start menu's): what is said goes to host.log,
        and what Qt says, which pythonw sends nowhere."""
        path = to_log()
        if path and not QT_LOG:
            import qt_log
            QT_LOG.append(qt_log.install(sys.stderr))
        return path

    # A resident Longhand on Windows opens it once it is the one (below).
    log = start_log() if not (os.name == "nt" and not args.check) else None
    if args.check and not box:
        ap.error("--check needs --sandbox: it types into the note")
    if os.name == "nt" and not box:
        # The name Windows knows this Longhand by, and the Start menu's
        # shortcut with it (shortcuts.py): one taskbar button, the seal on it.
        import ctypes
        import shortcuts
        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID(shortcuts.APP_ID)

    # What was asked, as the running Longhand (this one, or one already there) takes it.
    if args.command == "quit":
        asked = {"do": "quit"}
    elif args.command in ("summon", "toggle"):
        # JSON's quotes are hard to get through a Windows command line whole:
        # a bare word is taken for the shape (`longhand summon alongside`).
        payload = args.payload.strip() or "{}"
        asked = {"do": args.command, "payload": payload if payload.startswith("{") else json.dumps({"shape": payload})}
    elif args.command in ("timer", "deadlines"):
        asked = {"do": "popup", "payload": args.command}
    elif args.tray or args.popups:
        asked = None
    elif args.overlay:
        asked = {"do": "toggle", "payload": "{}"}
    else:
        asked = {"do": "summon", "payload": '{"shape":"alongside"}'}

    # On a Mac a Longhand already running is told over its socket before
    # anything of Qt's is made: a QGuiApplication is an app of its own to
    # macOS, and `longhand quit` (or a second `longhand`) put a second
    # Longhand in the Dock for a moment. Then, with none running, `longhand`
    # from a terminal becomes Longhand.app (longhand_launch.through_app).
    resident = not args.check
    if LINUX:
        # What the page and the agent start finds Longhand's Python and its
        # commands first (the venv's bin), as the launchers give them on
        # Windows and macOS: an app menu's PATH has neither.
        import longhand_launch
        longhand_launch.surroundings()
        # Which desktop this is, for the page's words (2026-11-29): GNOME,
        # KDE or Sway keep the keys from anywhere, not Hyprland's bindings.
        import linux_desktop
        os.environ.setdefault("LONGHAND_DESKTOP", linux_desktop.desktop() or "other")
        problem = linux_desktop.display_problem() if not args.check else ""
        if problem and args.command not in ("quit",):
            # Before Qt, which would stop the process with a line no app
            # menu launch shows: said here, and as a notification.
            print(f"longhand: {problem}", file=sys.stderr)
            linux_desktop.notify("Longhand could not open", problem)
            return 1
    lock = None                                 # held while this is the Longhand (the_one)
    if (MACOS or LINUX) and resident:
        # On Linux too, before Qt: a key bound to `longhand toggle` starts
        # this each time, and a QApplication connects to the display first.
        if asked is not None and tell_running_mac(asked):
            return 0
        # None answered: one may still be starting (its lock held). Then it
        # is handed what was asked once it answers, and this one ends; a
        # `longhand quit` with none running ends here too.
        lock, code = the_one(asked, tell_running_mac)
        if code is not None:
            return code
    if MACOS and resident:
        sys.path.insert(0, str(MACOS_DIR))
        import longhand_launch
        # From a terminal this becomes Longhand.app, which takes the lock
        # itself: let go of it first, and taken again when it does not.
        if lock is not None:
            lock.unlock()
        longhand_launch.through_app()           # returns only when it does not
        if lock is not None:
            lock, code = the_one(asked, tell_running_mac)
            if code is not None:
                return code

    # The page restyles its controls; the native Windows style refuses that.
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")

    from PySide6.QtCore import QTimer, QUrl
    from PySide6.QtGui import QGuiApplication, QIcon
    if LINUX:
        # The tray and its menus (Qt.labs.platform) are Qt Widgets' on
        # Linux (a StatusNotifierItem over D-Bus): Qt has no native one
        # there, and under a QGuiApplication the tray said "requires Qt
        # Widgets" and was not there. Only here: Widgets cost memory.
        from PySide6.QtWidgets import QApplication as QGuiApplication  # noqa: N814
    from PySide6.QtNetwork import QLocalServer
    from PySide6.QtQml import QQmlAbstractUrlInterceptor, QQmlApplicationEngine
    from PySide6.QtQuick import QQuickWindow

    QQuickWindow.setDefaultAlphaBuffer(True)
    # Text as the system draws its own (DirectWrite on Windows, CoreText on
    # a Mac) rather than Qt Quick's distance fields, which come out soft at
    # the 100–125% most Windows screens run at (compared on this laptop's
    # screen at 125% on 2026-11-25, the page's prose was the sharper for it)
    # and visibly thinner than a Mac draws the same face at 13 and 16 px
    # (side by side on the Air, 2026-11-29). The page sizes its text rather
    # than scaling it (a ticked box's mark pops in for a fifth of a second),
    # and scaled text is where native text blurs: the one glyph it does
    # scale, the dashboard's tick, keeps Qt's own (Dashboard.qml).
    # LONGHAND_TEXT_RENDERING=qt goes back to Qt's own.
    if (os.name == "nt" or MACOS) and os.environ.get("LONGHAND_TEXT_RENDERING", "").lower() != "qt":
        QQuickWindow.setTextRenderType(QQuickWindow.TextRenderType.NativeTextRendering)
    if MACOS:
        import cocoa
        cocoa.name_app("Longhand")             # the app menu says "Quit Longhand", not the Python's name
    app = QGuiApplication(sys.argv[:1])
    app.setApplicationName("Longhand")
    if LINUX:
        # The window's app id on Wayland: the app menu's entry, its icon
        # and its name in the dock (linux_desktop.DESKTOP_ID).
        app.setDesktopFileName("longhand-qt")
    app.setQuitOnLastWindowClosed(False)       # the page put away is not Longhand gone

    if resident and asked is not None and tell_running(asked):
        return 0                                # (on a Mac or Linux: one from before the lock, 2026-11-29)
    if resident and not (MACOS or LINUX):
        # Windows: Qt's pipe is asked only with an app made.
        lock, code = the_one(asked, tell_running)
        if code is not None:
            return code
        log = start_log()
    if asked == QUIT:
        return 0                                # none was running

    import host_api                            # registers LonghandHost
    import qs_io  # noqa: F401                  (registers Quickshell.Io)
    import qs_wayland  # noqa: F401             (registers Quickshell.Wayland)
    import file_urls
    if os.name == "nt" or MACOS or LINUX:
        # On Linux too: GNOME, KDE and Sway are not Hyprland, and a Hyprland
        # without Omarchy reads none of Omarchy's Lua.
        import compositor
        qs_io.INSIDE["hyprctl"] = compositor.hyprctl     # what the page asks Hyprland, answered here
    file_handler = file_urls.install()          # held: the page's file:// links, by drive  # noqa: F841
    import menukey
    menu_key = menukey.install(app)             # held: Shift+F10 as the key it is  # noqa: F841
    bridge = host_api.BRIDGE
    icon = REPO / "launcher" / "longhand.svg"
    if icon.is_file():
        app.setWindowIcon(QIcon(str(icon)))

    class Shared(QQmlAbstractUrlInterceptor):
        """plugin-deadline reads plugin-page's Store.js: tools/install-plugins
        puts a copy beside it on Omarchy; here it is found where it is kept."""

        def intercept(self, url, kind):
            if url.isLocalFile() and url.fileName() == "Store.js" and "/plugin-deadline/" in url.path():
                return QUrl.fromLocalFile(str(REPO / "plugin-page" / "Store.js"))
            return url

    warnings: list[str] = []
    engine = QQmlApplicationEngine()
    shared = Shared()
    engine.addUrlInterceptor(shared)
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.addImportPath(str(HERE / "shim"))
    ctx = engine.rootContext()
    ctx.setContextProperty("hostBridge", bridge)
    ctx.setContextProperty("hostResident", resident)
    ctx.setContextProperty("hostKeepAlive", bool(args.check))
    engine.load(QUrl.fromLocalFile(str(HERE / "Main.qml")))
    if not engine.rootObjects():
        print("longhand-host: the page did not load", file=sys.stderr)
        for w in warnings:
            print("  " + w, file=sys.stderr)
        if args.check:
            args.check.write_text(json.dumps({"loaded": False, "warnings": warnings}, indent=2), encoding="utf-8")
        tell_not_loaded(log)
        return 1
    roots = engine.rootObjects()               # held: let go of, PySide deletes the page with them
    ending = save_at_session_end(app, roots[0]) if resident else None  # noqa: F841  (held: the window Windows asks)
    stopping = quit_on_term(app) if resident and (MACOS or LINUX) else None  # noqa: F841  (held: the socket that lets Python hear it)
    if MACOS or os.name == "nt":
        # The page's graphics given back once it has been hidden a while
        # (idle_graphics.py: ~64 MB of IOSurface on the Air; on the
        # ThinkPad's Direct3D 11, 64 MB of GPU memory and 75 MB private).
        import idle_graphics
        idle_watch = idle_graphics.install(app)  # noqa: F841  (held)

    def come_forward() -> None:
        """The page's window to the front, out of the taskbar as it was put
        there: Hyprland does this for the page there."""
        import compositor
        for w in app.allWindows():
            if w.title():
                compositor.come_forward(w)

    heard_log = os.environ.get("LONGHAND_HEARD_LOG")

    def act(message: dict) -> None:
        do, payload = message.get("do"), str(message.get("payload") or "{}")
        if heard_log:
            # What this Longhand was asked, and by whom: a test of the one
            # Longhand reads which one took it (test_one_longhand.py).
            with open(heard_log, "a", encoding="utf-8", newline="\n") as f:
                f.write(json.dumps({"pid": os.getpid(), **message}) + "\n")
        if do == "summon":
            bridge.summonRequested.emit(payload)
            QTimer.singleShot(200, come_forward)
        elif do == "toggle":
            # On a Mac the overlay brings Longhand forward as it opens, and
            # gives the keys back as it goes (shim/Quickshell/PanelWindow.qml).
            bridge.toggleRequested.emit(payload)
        elif do == "popup":
            bridge.popupRequested.emit(payload)      # a popup does the same (KeyboardPanel.qml)
        elif do == "notify":
            # `pomo` said something (a session ran out), as notify-send
            # says it on Omarchy: the tray says it here.
            say(bridge, str(message.get("title") or "Longhand"), str(message.get("body") or ""),
                str(message.get("sound") or ""))
        elif do == "quit":
            QUIT_BY.append("command")            # `longhand quit`, an update's own: no update on the way out
            bridge.quitRequested.emit()

    keys = None
    server = None
    if resident:
        server = QLocalServer()
        # Only the one with the lock gets here (the_one): what it removes is
        # a socket left by a Longhand that ended without closing it, never a
        # live one's.
        QLocalServer.removeServer(instance_name())

        def heard() -> None:
            sock = server.nextPendingConnection()
            if sock is None:
                return

            # A message may come in more than one read (a pipe on Windows,
            # a busy socket): what has no newline yet waits for the rest.
            held = bytearray()

            def take(line: bytes) -> None:
                try:
                    act(json.loads(line.decode("utf-8", "replace")))
                except ValueError:
                    pass

            def read() -> None:
                held.extend(bytes(sock.readAll()))
                while (end := held.find(b"\n")) >= 0:
                    line = bytes(held[:end])
                    del held[:end + 1]
                    if line.strip():
                        take(line)

            def gone() -> None:
                read()
                if held.strip():                    # a last message with no newline
                    take(bytes(held))
                held.clear()
                sock.deleteLater()
            sock.readyRead.connect(read)
            sock.disconnected.connect(gone)
            read()
        server.newConnection.connect(heard)
        server.listen(instance_name())

        if os.name == "nt" or MACOS:
            if MACOS:
                hotkeys = mac_module("hotkeys")
            else:
                import hotkeys

            def pressed(action: str) -> None:
                # Only the page's window is brought forward here: the overlay
                # and the popups bring Longhand forward as they open (and the
                # overlay going leaves the keys where they were), and the
                # timer's two keys open nothing, so they take nothing from
                # the app being typed in (2026-11-29: each key made Longhand
                # the app in front).
                if MACOS and action == "alongside":
                    import cocoa
                    cocoa.activate_app(to_stay=True)
                bridge.act(action)
                if action == "alongside":
                    QTimer.singleShot(200, come_forward)
            keys = hotkeys.Keys(pressed)
            if os.name == "nt":
                app.installNativeEventFilter(keys)

            def registered() -> None:
                bridge.keys, bridge.problems = dict(keys.held), dict(keys.problems)
                bridge.keysChanged.emit()
                # Said where a person will see it — the keys sheet, the
                # tray's menu — and not only here, which a Longhand started
                # from the launcher prints to nowhere.
                hotkeys.keep_problems(keys.problems)
                for why in keys.problems.values():
                    print("longhand: " + why, file=sys.stderr)
            keys.on_register = registered
            compositor.KEYS = keys

            # The keys sheet writes windows-keys.json / macos-keys.json, and a
            # person may by hand: either is taken at once. The folder is
            # watched too, since a file written whole is a new file.
            from PySide6.QtCore import QFileSystemWatcher
            keys_path = hotkeys.keys_file()
            keys_path.parent.mkdir(parents=True, exist_ok=True)
            watcher = QFileSystemWatcher([str(keys_path.parent)])
            rekey = QTimer()
            rekey.setSingleShot(True)
            rekey.setInterval(150)

            # The folder is the config's, which the page writes often
            # (settings, its own keys): only a change to the six counts.
            taken: list = [None]

            def reread() -> None:
                if keys_path.exists() and str(keys_path) not in watcher.files():
                    watcher.addPath(str(keys_path))
                now = hotkeys.wanted()
                if now != taken[0] and not compositor.listening():
                    taken[0] = now
                    keys.register()
            rekey.timeout.connect(reread)
            watcher.directoryChanged.connect(lambda _p: rekey.start())
            watcher.fileChanged.connect(lambda _p: rekey.start())
            reread()

            # A symbol is the key that types it on the layout typed in
            # (Win+Alt+= is Win+Alt+Shift+0 on a German keyboard), and that
            # can be switched in any window: keys are re-registered when one
            # moves. A Mac says when the input source is switched (a
            # distributed notification, heard without a timer: 2026-11-29,
            # the check each second was a wakeup a second); Windows, and a
            # Mac that cannot be listened to, check the layout every second.
            relayout = QTimer()
            relayout.setInterval(1000)
            relayout.timeout.connect(lambda: compositor.listening() or keys.follow_layout())
            told = False
            if MACOS:
                import cocoa

                def relaid() -> None:
                    # The keys sheet listening for a key: once it is done.
                    if compositor.listening():
                        QTimer.singleShot(1000, relaid)
                    else:
                        keys.follow_layout()
                told = cocoa.on_distributed(cocoa.INPUT_SOURCE_CHANGED, relaid)
            if not told:
                relayout.start()

        if MACOS:
            # A click on the Dock's icon with the page's window put away opens
            # today's note, as a Mac app opens a window when it has none
            # showing. Only the click: Longhand coming to the front for the
            # overlay or a popup is not one (cocoa.on_reopen). The page's
            # window and the overlay count as showing, a card does not
            # (2026-11-29: with the timer's card open the click did nothing).
            import cocoa

            def reopened() -> None:
                if not page_showing(app):
                    bridge.summonRequested.emit('{"shape":"alongside"}')
                    QTimer.singleShot(200, come_forward)
            if not cocoa.on_reopen(reopened):
                print("longhand: the Dock's click is not heard (no cocoa platform)", file=sys.stderr)

            def to_today() -> None:
                bridge.summonRequested.emit('{"shape":"alongside"}')
                QTimer.singleShot(200, come_forward)
            asked_mac = ask_mac(to_today)  # noqa: F841  (held: what a notification's click reaches)
            given = files_given(app, act)  # noqa: F841  (held: the filter that hears a file opened)

    if args.check and args.popups:
        import popup_check
        popup_check.run(app, engine, box, args, warnings)
    elif args.check:
        import spike_check
        spike_check.run(app, engine, box, args, warnings)
    if asked is not None:
        QTimer.singleShot(0, lambda: act(asked))

    code = app.exec()
    if keys is not None:
        if hasattr(keys, "close"):
            keys.close()
        else:
            keys.release()
        hotkeys.keep_problems({})              # no Longhand holding keys: none refused it
    if server is not None:
        server.close()
    if lock is not None:
        lock.unlock()                          # after the socket: a `longhand` now starts one of its own
    if not args.check:
        for w in warnings:
            print(w, file=sys.stderr)
    if resident and not args.check:
        update_on_the_way_out()
    del roots
    return code


if __name__ == "__main__":
    sys.exit(main())
