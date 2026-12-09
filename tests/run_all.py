#!/usr/bin/env python3
"""Every test, one command: each tests/test_*.py and each tests/tst_*.qml
(offscreen), side by side, and — asked for, since it takes minutes — the
page itself, live, after them and alone.

Run: python3 tests/run_all.py                    # every offscreen test, in parallel (about 12s)
     python3 tests/run_all.py plan agent         # only these: test_plan.py, test_agent.py
     python3 tests/run_all.py 'day*' editor      # a glob, and a QML file (tst_editor.qml)
     python3 tests/run_all.py --failed           # only what failed last time
     python3 tests/run_all.py -j 1               # one at a time, as before
     python3 tests/run_all.py --list             # the names it knows
     python3 tests/run_all.py --page             # and the page, live, in the window shape
     python3 tests/run_all.py --page --overlay   # and the overlay too

A name is a file's own without test_/tst_ and the extension; a QML file and
a Python file may share one (threads), and then both run. `page` names the
live page test, the same as --page.

Every test file runs beside the others, so each must keep to itself: its
own folders from tempfile, its own XDG_STATE_HOME and XDG_CONFIG_HOME for
anything it starts, Hyprland played by fake_hyprctl.py, nothing written
into the repo or the home folder (README → Tests; test_parallel.py checks
what can be checked). A file that truly cannot goes in SERIAL with why, and
runs alone after the rest.

A summary at the end: what failed, by file, and the exit code is how many.
What failed is kept in tests/.last-failed for --failed.

On Windows the runner gives each file what Linux gives it for nothing
(`windows_env`: scripts started by their shebang, UTF-8, Git's sh), runs the
QML files with Qt Quick Test from PySide6, and passes over the files that
test Omarchy's own parts (NOT_ON_WINDOWS), saying so. A file there is run
through this runner, not alone: `python tests\\run_all.py check`.
"""
import argparse
import fnmatch
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = pathlib.Path(__file__).resolve().parent.parent
TESTS = ROOT / "tests"
QMLTEST = "/usr/lib/qt6/bin/qmltestrunner"
LAST_FAILED = TESTS / ".last-failed"
WINDOWS = os.name == "nt"
MACOS = sys.platform == "darwin"

# Files that test what Windows does not have, each with the reason. They are
# named and passed over there; everywhere else this is not read.
NOT_ON_WINDOWS: dict[str, str] = {
    "test_hyprkeys.py": "hyprkeys.py keeps Hyprland's keys for the page",
    "test_migrate.py": "tools/migrate-to-longhand moves an omarchy-student install",
    "test_popup.py": "the bar's popup, drawn by quickshell on a running Hyprland",
    "test_theme_icon.py": "tools/theme_icon.py tints the launcher's icon for an Omarchy theme",
}

NOT_ON_MACOS: dict[str, str] = {
    "test_hyprkeys.py": "hyprkeys.py keeps Hyprland's keys for the page",
    "test_migrate.py": "tools/migrate-to-longhand moves an omarchy-student install",
    "test_popup.py": "the bar's popup, drawn by quickshell on a running Hyprland",
    "test_theme_icon.py": "tools/theme_icon.py tints the launcher's icon for an Omarchy theme",
}


def macos_env() -> dict:
    """Put Longhand's venv bin first on PATH so `#!/usr/bin/env python3` finds
    Python 3.11+ (macOS's /usr/bin/python3 is 3.9) and `pomo` finds cli/pomo.py."""
    env = dict(os.environ, PYTHONUTF8="1", PYTHONIOENCODING="utf-8")
    front = [str(pathlib.Path(sys.executable).parent)]
    cur = [p for p in env.get("PATH", "").split(os.pathsep) if p]
    env["PATH"] = os.pathsep.join(front + [p for p in cur if p not in front])
    return env


def windows_env() -> dict:
    """What a test finds on Windows in place of what Linux gives it: a
    `subprocess` that starts a script by its shebang (tests/windows/), the
    stand-in for fcntl (windows/pyshim/), UTF-8 as every file's and pipe's
    encoding, and Git's bash and tools first on PATH — before Windows' own
    `find` and `sort`, and before the `bash` that is WSL's launcher, which a
    script's `env bash` would otherwise find."""
    env = dict(os.environ, PYTHONUTF8="1", PYTHONIOENCODING="utf-8")
    python_path = [str(TESTS / "windows"), str(ROOT / "windows" / "pyshim")]
    env["PYTHONPATH"] = os.pathsep.join(python_path + ([env["PYTHONPATH"]] if env.get("PYTHONPATH") else []))
    git = shutil.which("git")
    if git:
        root = pathlib.Path(git).resolve().parent.parent
        for tools in (root / "usr" / "bin", root.parent / "usr" / "bin"):
            if (tools / "bash.exe").is_file():
                env["PATH"] = str(tools) + os.pathsep + env.get("PATH", "")
                break
    return env

# Files that cannot run beside the others, each with the reason. Empty is
# the goal: fix the test before adding to it.
SERIAL: dict[str, str] = {}

# The longest files, longest first (GitHub's runners, 2026-12-09: on
# Windows test_pomo_port alone took 164 s of a 255 s run, started late in
# the alphabet). Started first, the rest fill the cores beside them, and
# the run ends sooner; the rest go in name order.
LONGEST = ("test_pomo_port.py", "test_read.py", "test_convo.py", "test_plan.py", "test_projects.py", "test_note.py",
           "test_agent.py", "test_qt_page_smoke.py", "test_dsync.py", "test_one_longhand.py", "test_one_line.py",
           "test_check.py", "test_shelf.py", "test_cites.py")


def short(path: pathlib.Path) -> str:
    stem = path.stem
    for prefix in ("test_", "tst_"):
        if stem.startswith(prefix):
            return stem[len(prefix):]
    return stem


def jobs() -> list[tuple[str, list[str], dict | None, int]]:
    """Every test the runner knows: (file, command, env, timeout)."""
    env = windows_env() if WINDOWS else macos_env() if MACOS else None
    # The port test runs the bash pomo 190 times; under Git's bash on Windows,
    # beside the other files, that is slow going.
    slow = {"test_pomo_port.py": 1800} if WINDOWS else {}
    first = {name: i for i, name in enumerate(LONGEST)}
    files = sorted(TESTS.glob("test_*.py"), key=lambda f: (first.get(f.name, len(first)), f.name))
    out = [(f.name, [sys.executable, str(f)], env, slow.get(f.name, 600)) for f in files]
    qml_env = dict(env or os.environ, QT_QPA_PLATFORM="offscreen")
    # Qt from PySide6 brings no qmltestrunner: Qt Quick Test, from Python.
    runner = [sys.executable, str(TESTS / "windows" / "qmltest.py")] if (WINDOWS or MACOS or not os.path.isfile(QMLTEST)) else [QMLTEST]
    out += [(f.name, [*runner, "-input", str(f)], qml_env, 600) for f in sorted(TESTS.glob("tst_*.qml"))]
    return out


def page_job(overlay: bool) -> tuple[str, list[str], dict | None, int]:
    args = ["--overlay"] if overlay else []
    env = windows_env() if WINDOWS else macos_env() if MACOS else None
    # Over the Windows/macOS host the page starts a Python for nearly everything
    # it asks, each slower to start than on Linux: a run takes longer there.
    return ("page/run.py", [sys.executable, str(TESTS / "page" / "run.py"), *args], env, 2400 if (WINDOWS or MACOS) else 900)


# The test files running now, so that a run stopped (Ctrl+C) stops them
# too: each is in a process group of its own, which the terminal's Ctrl+C
# does not reach.
running: set = set()
running_lock = threading.Lock()
stopping = threading.Event()


def kill_tree(p: subprocess.Popen) -> None:
    """A test file and everything it started: its process group (its own
    session) on Linux and macOS, its process tree on Windows."""
    try:
        if WINDOWS:
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30)
        else:
            os.killpg(p.pid, signal.SIGKILL)
    except (OSError, subprocess.SubprocessError):
        pass
    try:
        p.kill()
    except OSError:
        pass


def run(job) -> tuple[str, bool, float, str]:
    """One file, in a process group of its own, what it says going to a
    file rather than a pipe. Until 2026-12-09 a pipe: a file timed out on
    Windows whose processes it started still held the pipe hung the whole
    run, and only the file itself was killed."""
    name, cmd, env, timeout = job
    start = time.time()
    if stopping.is_set():
        return name, False, 0.0, "not run: the run was stopped"
    group = ({"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if WINDOWS else {"start_new_session": True})
    with tempfile.TemporaryFile() as said:
        # No test reads the terminal: side by side they would share it, and a
        # stub that waits for input would wait on the keyboard.
        p = subprocess.Popen(cmd, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=said, stderr=subprocess.STDOUT, env=env,
                             **group)
        with running_lock:
            running.add(p)
        try:
            p.wait(timeout=timeout)
            ok, late = p.returncode == 0, ""
        except subprocess.TimeoutExpired:
            kill_tree(p)
            try:
                p.wait(timeout=30)
            except subprocess.TimeoutExpired:
                pass
            ok, late = False, f"\ntimed out after {timeout}s"
        finally:
            with running_lock:
                running.discard(p)
        said.seek(0)
        out = said.read().decode("utf-8", errors="replace") + late
    if stopping.is_set():
        ok = False
    return name, ok, time.time() - start, out


def stop_all() -> None:
    """Ctrl+C: what runs stopped with the runner, nothing more started."""
    stopping.set()
    with running_lock:
        now = list(running)
    for p in now:
        kill_tree(p)


def report(name: str, ok: bool, took: float, out: str) -> None:
    lines = [f"{'ok  ' if ok else 'FAIL'} {name} ({took:.1f}s)"]
    if not ok:
        picked = [l for l in out.splitlines() if l.startswith(("FAIL", "MISMATCH", "Traceback", "  File", "AssertionError"))]
        lines += [f"       {l[:240]}" for l in (picked or out.splitlines())[-15:]]
    print("\n".join(lines), flush=True)


def read_failed() -> list[str]:
    try:
        return [l for l in LAST_FAILED.read_text().split() if l]
    except OSError:
        return []


def write_failed(ran: set[str], failed: set[str]) -> None:
    """What failed stays failed until it runs again, so a run of a few
    files does not forget the others."""
    keep = (set(read_failed()) - ran) | failed
    if keep:
        LAST_FAILED.write_text("".join(f"{n}\n" for n in sorted(keep)))
    else:
        LAST_FAILED.unlink(missing_ok=True)


def main() -> int:
    ap = argparse.ArgumentParser(description="Run longhand's tests, side by side.")
    ap.add_argument("names", nargs="*", help="tests to run: plan, 'day*', editor, page (default: every offscreen test)")
    ap.add_argument("-j", "--jobs", type=int, default=os.cpu_count() or 4, help="how many at once (default: one per core)")
    ap.add_argument("--failed", action="store_true", help="only what failed last time")
    ap.add_argument("--list", action="store_true", help="the names, and stop")
    ap.add_argument("--page", action="store_true", help="also the page, live, in a private Hyprland (minutes)")
    ap.add_argument("--overlay", action="store_true", help="with the page: the overlay too")
    a = ap.parse_args()

    known = jobs()
    if a.list:
        for name, *_ in known:
            print(f"{short(pathlib.Path(name)):<14} {name}")
        print(f"{'page':<14} page/run.py (the page, live: minutes)")
        return 0

    wanted = list(a.names)
    if a.failed:
        last = read_failed()
        if not last and not wanted:
            print("nothing failed last time")
            return 0
        # The live page's files (page/run.py, page/window_app_id.py) are
        # not names: --page runs them, so a failed one asks for that.
        wanted += [n for n in last if not n.startswith("page/")]
        if any(n.startswith("page/") for n in last):
            wanted.append("page")
    if "page" in wanted:
        wanted = [w for w in wanted if w != "page"]
        a.page = True
        if not wanted:
            known = []

    if wanted:
        picked, unknown = [], []
        for w in wanted:
            hits = [j for j in known if fnmatch.fnmatch(short(pathlib.Path(j[0])), w) or j[0] == w]
            (picked.extend(hits) if hits else unknown.append(w))
        if unknown:
            print(f"no test named {', '.join(unknown)} (python3 tests/run_all.py --list)", file=sys.stderr)
            return 2
        seen = set()
        known = [j for j in picked if not (j[0] in seen or seen.add(j[0]))]

    if WINDOWS:
        for j in known:
            if j[0] in NOT_ON_WINDOWS:
                print(f"skip {j[0]}: {NOT_ON_WINDOWS[j[0]]}", flush=True)
        known = [j for j in known if j[0] not in NOT_ON_WINDOWS]
    elif MACOS:
        for j in known:
            if j[0] in NOT_ON_MACOS:
                print(f"skip {j[0]}: {NOT_ON_MACOS[j[0]]}", flush=True)
        known = [j for j in known if j[0] not in NOT_ON_MACOS]

    # A PDF's contents need QtQuick.Pdf, which the system's Qt on Linux has
    # only with qt6-webengine (Arch's CI container has none; PySide6 brings it).
    if not (WINDOWS or MACOS) and os.path.isfile(QMLTEST) and not os.path.isdir("/usr/lib/qt6/qml/QtQuick/Pdf"):
        for j in known:
            if j[0] == "tst_pdfoutline.qml":
                print(f"skip {j[0]}: this Qt has no QtQuick.Pdf (qt6-webengine)", flush=True)
        known = [j for j in known if j[0] != "tst_pdfoutline.qml"]

    together = [j for j in known if j[0] not in SERIAL]
    alone = [j for j in known if j[0] in SERIAL]
    if a.page:
        alone.append(page_job(a.overlay))
        # The page's window in its own process, with Longhand's app id
        # (linux/omarchy-window): Omarchy's alone, in a private Hyprland too.
        if not (WINDOWS or MACOS):
            alone.append(("page/window_app_id.py", [sys.executable, str(TESTS / "page" / "window_app_id.py")], None, 600))

    start = time.time()
    results = []
    try:
        with ThreadPoolExecutor(max(1, a.jobs)) as pool:
            for fut in as_completed([pool.submit(run, j) for j in together]):
                results.append(fut.result())
                report(*results[-1])
        for j in alone:
            if j[0] in SERIAL:
                print(f"     {j[0]} runs alone: {SERIAL[j[0]]}", flush=True)
            results.append(run(j))
            report(*results[-1])
    except KeyboardInterrupt:
        stop_all()
        print("\nstopped: the test files running were stopped too", flush=True)
        return 130
    if not a.page and not a.names and not a.failed:
        print("skip page/run.py (the page, live: minutes): --page")

    failed = sorted(name for name, ok, _, _ in results if not ok)
    write_failed({name for name, *_ in results}, set(failed))
    took = f"{len(results)} file{'' if len(results) == 1 else 's'} in {time.time() - start:.1f}s"
    print(f"PASS ({took})" if not failed else f"{len(failed)} FAILED ({took}): {', '.join(failed)}")
    return len(failed)


if __name__ == "__main__":
    sys.exit(main())
