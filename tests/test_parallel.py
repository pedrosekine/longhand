#!/usr/bin/env python3
"""Every test file can run beside the others (tests/run_all.py runs them
side by side): what can be seen in the source, checked. A file writes only
into folders it made with tempfile, never a fixed /tmp path that another
file (or a second run) could share, never the home folder, never the repo.
A file that truly cannot run beside the others is listed in run_all.py's
SERIAL with its reason.

Run: python3 tests/test_parallel.py
"""
import importlib.util
import os
import pathlib
import re
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
TESTS = ROOT / "tests"
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


# The live page test runs alone after the rest, so it may keep a fixed folder.
FILES = sorted(TESTS.glob("test_*.py")) + [TESTS / "fakes.py", TESTS / "fake_hyprctl.py", TESTS / "desktop.py"]

FIXED_TMP = re.compile(r"""["'](/tmp|/var/tmp)(/|["'])""")
HOME = re.compile(r"Path\.home\(|expanduser\(|environ\[[\"']HOME[\"']\]|getenv\([\"']HOME[\"']")
INTO_REPO = re.compile(r"\bROOT\b.*\.(write_text|write_bytes|mkdir|unlink|touch|rename|replace)\(|rmtree\(\s*ROOT\b")


def offenders(pattern: re.Pattern) -> list[str]:
    out = []
    for f in FILES:
        for n, line in enumerate(f.read_text().splitlines(), 1):
            code = line.split("#", 1)[0]
            if pattern.search(code):
                out.append(f"{f.name}:{n}")
    return out


def alive(pid: int) -> bool:
    """A process still running (not a zombie waiting to be reaped)."""
    if os.name == "nt":
        r = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH"], capture_output=True, text=True,
                           stdin=subprocess.DEVNULL)
        return str(pid) in r.stdout
    try:
        with open(f"/proc/{pid}/stat") as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        pass
    try:
        os.kill(pid, 0)
    except OSError:
        return False
    state = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], capture_output=True, text=True,
                           stdin=subprocess.DEVNULL).stdout.strip()
    return bool(state) and not state.startswith("Z")


def main() -> int:
    bad = offenders(FIXED_TMP)
    check(not bad, f"no fixed /tmp path: each file makes its own with tempfile ({', '.join(bad)})")
    bad = offenders(HOME)
    check(not bad, f"nothing reads or writes the home folder: XDG_*_HOME point into the test's own ({', '.join(bad)})")
    bad = offenders(INTO_REPO)
    check(not bad, f"nothing is written into the repo, which every file shares ({', '.join(bad)})")

    spec = importlib.util.spec_from_file_location("run_all", TESTS / "run_all.py")
    run_all = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(run_all)
    names = {name for name, *_ in run_all.jobs()}
    check(all(n in names and why.strip() for n, why in run_all.SERIAL.items()),
          f"each file run alone is a real test, with its reason ({run_all.SERIAL})")
    order = [name for name, *_ in run_all.jobs() if name.endswith(".py")]
    check(order[0] == run_all.LONGEST[0] and all(n in names for n in run_all.LONGEST),
          f"the longest files start first ({order[:3]})")

    # A file that runs past its time, a process it started holding what it
    # writes to: stopped, that process too, and the run goes on (on Windows
    # such a one held the pipe, and the whole run waited for good).
    started = time.time()
    child = ("import subprocess, sys, time; p = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)']);"
             "print(p.pid, flush=True); time.sleep(60)")
    name, ok, _, out = run_all.run(("slow.py", [sys.executable, "-c", child], None, 2))
    took = time.time() - started
    grandchild = int(out.split()[0]) if out.split() and out.split()[0].isdigit() else 0
    time.sleep(0.5)
    gone = grandchild and not alive(grandchild)
    check(not ok and "timed out after 2s" in out and took < 20 and gone,
          f"a file past its time is stopped with what it started, at once ({took:.1f}s, {out.strip()[-80:]!r})")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
