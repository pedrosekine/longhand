"""longhand-window's cold start (linux/omarchy-window/longhand-window), with
Quickshell played by a script: the first call starts the page's process and
the process it leaves running does not hold the start lock. On 2026-12-09 the
daemonized Quickshell had inherited the lock's descriptor and held
.start.lock for as long as it ran, so had it ever stalled, every later
longhand-window would have waited on the lock for good.

Everything in a throwaway folder (LONGHAND_WINDOW_ROOT, OMARCHY_PATH, the
fake quickshell on PATH); no Quickshell, no window. Linux only.

Run: python3 tests/run_all.py window_launcher
"""
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
LAUNCHER = ROOT / "linux" / "omarchy-window" / "longhand-window"
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


# quickshell, as far as longhand-window asks it: `ipc -p ROOT call page ...`
# answers once the "process" is up; `-n -d -p ROOT` forks one that writes
# where its descriptor 9 points, then waits to be killed.
FAKE_QUICKSHELL = r'''#!/usr/bin/env python3
import os, sys, time
args = sys.argv[1:]
root = args[args.index("-p") + 1]
up = os.path.join(root, ".fake-up")
if args[0] == "ipc":
    try:
        os.kill(int(open(up).read()), 0)
    except (OSError, ValueError):
        sys.exit(1)
    print("{}")
    sys.exit(0)
if os.fork():
    sys.exit(0)
os.setsid()
try:
    fd9 = os.readlink("/proc/self/fd/9")
except OSError:
    fd9 = ""
open(os.path.join(root, ".fake-fd9"), "w").write(fd9)
open(up, "w").write(str(os.getpid()))
time.sleep(60)
'''


def main() -> int:
    if not sys.platform.startswith("linux") or not shutil.which("flock"):
        print("skip: longhand-window is Omarchy's (Linux, util-linux's flock)")
        return 0
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-window-test-"))
    bindir, shell, root = tmp / "bin", tmp / "omarchy" / "shell", tmp / "run" / "longhand-window"
    bindir.mkdir()
    (shell / "Commons").mkdir(parents=True)
    (shell / "Ui").mkdir()
    fake = bindir / "quickshell"
    fake.write_text(FAKE_QUICKSHELL)
    fake.chmod(0o755)
    env = dict(os.environ, PATH=f"{bindir}{os.pathsep}{os.environ.get('PATH', '')}", OMARCHY_PATH=str(tmp / "omarchy"),
               LONGHAND_WINDOW_ROOT=str(root), LONGHAND_PAGE_DIR=str(ROOT / "plugin-page"),
               XDG_RUNTIME_DIR=str(tmp / "run"), XDG_CONFIG_HOME=str(tmp / "config"), XDG_STATE_HOME=str(tmp / "state"))
    pid = None
    try:
        r = subprocess.run([str(LAUNCHER), "warm"], env=env, stdin=subprocess.DEVNULL, capture_output=True,
                           text=True, timeout=30)
        check(r.returncode == 0, f"warm starts the page's process ({r.returncode}: {r.stderr.strip()})")
        up = root / ".fake-up"
        pid = int(up.read_text()) if up.exists() else None
        fd9 = (root / ".fake-fd9").read_text() if (root / ".fake-fd9").exists() else "?"
        check(pid is not None and not fd9.endswith(".start.lock"),
              f"…and the process it leaves running does not hold the start lock (fd 9: {fd9 or 'closed'})")
        lock = root / ".start.lock"
        free = subprocess.run(["flock", "-n", str(lock), "true"], stdin=subprocess.DEVNULL, timeout=10)
        check(free.returncode == 0, "…the lock is free once the page answers")
        r = subprocess.run([str(LAUNCHER), "summon", "{}"], env=env, stdin=subprocess.DEVNULL, capture_output=True,
                           text=True, timeout=30)
        check(r.returncode == 0, "a second call is answered by the running process")
        # A folder that is not the person's own (here a link to another,
        # as another user could leave in /tmp): refused, nothing put in it.
        other = tmp / "other"
        other.mkdir()
        (tmp / "linked").symlink_to(other)
        r = subprocess.run([str(LAUNCHER), "warm"], env=dict(env, LONGHAND_WINDOW_ROOT=str(tmp / "linked")),
                           stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30)
        check(r.returncode == 1 and "is not yours" in r.stderr and not any(other.iterdir()),
              f"a root folder that is a link is refused, nothing written there ({r.returncode}: {r.stderr.strip()})")
        check(root.stat().st_mode & 0o077 == 0, "…and the one it makes is its owner's alone")
    finally:
        if pid:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass
        shutil.rmtree(tmp, ignore_errors=True)
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
