"""One Longhand for a config, however many are started at once
(windows/longhand_host.py, the_one): the Qt host on Windows, macOS and
Linux desktops, offscreen, on a sandbox of its own.

On 2026-11-29 the one-line install on a Mac left two: the login item
(RunAtLoad, `--tray`) and the page opened at the install's end started in
the same second, neither was listening yet while Qt and the page loaded,
so each found none and listened, the second removing the first's socket.
Here three are started at once (`--tray`, `longhand`, `longhand summon`):
one stays, and it was handed both pages asked for; then `longhand quit`,
`longhand quit` with none running, and a Longhand that crashed, its lock
left behind.

Run: python3 tests/test_one_longhand.py
"""
import json
import os
import pathlib
import signal
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
HOST = ROOT / "windows" / "longhand_host.py"
MACOS = sys.platform == "darwin"
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def wait_for(cond, seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if cond():
            return True
        time.sleep(0.1)
    return cond()


def heard(log: pathlib.Path) -> list[dict]:
    try:
        return [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines() if line.strip()]
    except (OSError, ValueError):
        return []


def lock_pid(lock_file: str) -> int | None:
    """The pid of the Longhand holding the lock, as QLockFile writes it (its
    first line). Not Popen's pid: on Windows a venv's python.exe is a
    launcher that starts the real Python as its child (2026-11-29, CI)."""
    try:
        with open(lock_file, encoding="utf-8", errors="replace") as f:
            return int(f.readline().strip())
    except (OSError, ValueError):
        return None


def keys_off(config: pathlib.Path) -> None:
    """None of the keys from anywhere: a Longhand started here would take
    the real one's (Carbon's and Windows' keys are the session's)."""
    if MACOS:
        sys.path.insert(0, str(ROOT / "macos"))
        import mackeys
        name, actions = "macos-keys.json", mackeys.DEFAULTS
    elif os.name == "nt":
        sys.path.insert(0, str(ROOT / "windows"))
        import winkeys
        name, actions = "windows-keys.json", winkeys.DEFAULTS
    else:
        return                                  # a Linux desktop's keys are its settings'
    (config / "longhand").mkdir(parents=True, exist_ok=True)
    (config / "longhand" / name).write_text(json.dumps({a: "" for a in actions}), encoding="utf-8")


def main() -> int:
    if not (os.name == "nt" or MACOS or sys.platform.startswith("linux")):
        print("skip: the Qt host runs on Windows, macOS and Linux")
        return 0
    import importlib.util
    if importlib.util.find_spec("PySide6") is None:
        print("skip: no PySide6 here (Omarchy's shell, not the Qt host)")
        return 0
    # Resolved, as the host resolves --sandbox: on a Mac /var is /private/var,
    # and the socket's and the lock's names are hashed from the path.
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="one-longhand-")).resolve()
    box = tmp / "box"
    # The sandbox made before any starts, as the host makes it: three
    # writing its config.json at once is not what is tested.
    sys.path.insert(0, str(ROOT / "windows"))
    import longhand_host
    kept = dict(os.environ)
    try:
        longhand_host.sandbox(box)
        keys_off(box / "config")
    finally:
        os.environ.clear()
        os.environ.update(kept)
    log = tmp / "heard.log"
    home = tmp / "home"
    home.mkdir()
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", HOME=str(home), LONGHAND_HEARD_LOG=str(log),
               XDG_CONFIG_HOME=str(box / "config"), XDG_STATE_HOME=str(box / "state"),
               LONGHAND_NO_APP="1",              # macOS: here, not through a Longhand.app
               LONGHAND_LOGS=str(tmp / "logs"), QT_FORCE_STDERR_LOGGING="1")
    if os.name == "nt":
        env["USERPROFILE"] = str(home)
    if sys.platform.startswith("linux"):
        run = pathlib.Path(tempfile.mkdtemp(prefix="one-run-"))     # the socket's folder, short for sun_path
        env["XDG_RUNTIME_DIR"] = str(run)
    env.pop("LONGHAND_IN_APP", None)
    # Where the host's lock and socket are for this sandbox, asked as it asks.
    probe = subprocess.run([sys.executable, "-c", "import sys, os; sys.path.insert(0, sys.argv[1]); import longhand_host as h; "
                            "h.sandbox(__import__('pathlib').Path(sys.argv[2])); print(h.lock_path()); print(h.instance_name())",
                            str(ROOT / "windows"), str(box)], capture_output=True, text=True, env=env, timeout=60)
    lock_file, instance = (probe.stdout.splitlines() + ["", ""])[:2]
    check(probe.returncode == 0 and lock_file.endswith(".lock"), f"the lock's place for this sandbox ({lock_file} {probe.stderr[-200:]})")

    errs = []

    def start(*args: str) -> subprocess.Popen:
        err = open(tmp / f"host-{len(errs)}.log", "w", encoding="utf-8")
        errs.append(err)
        return subprocess.Popen([sys.executable, str(HOST), "--sandbox", str(box), *args], env=env,
                                stdin=subprocess.DEVNULL, stdout=err, stderr=subprocess.STDOUT)

    def said(n: int) -> str:
        try:
            return (tmp / f"host-{n}.log").read_text(encoding="utf-8", errors="replace")[-400:]
        except OSError:
            return ""

    procs: list[subprocess.Popen] = []
    try:
        # Three at once: the login item, the page the install opens, and
        # one more asked for a day.
        procs = [start("--tray"), start(), start("summon", '{"goto":"2026-11-28"}')]
        alive = lambda: [p for p in procs if p.poll() is None]  # noqa: E731
        summons = lambda: [m for m in heard(log) if m.get("do") == "summon"]  # noqa: E731
        settled = wait_for(lambda: len(alive()) <= 1 and len(summons()) >= 2, 90)
        left = alive()
        check(settled and len(left) == 1,
              f"three started at once: one stays ({len(left)} running; {[p.returncode for p in procs]})")
        ended = [p for p in procs if p not in left]
        check(all(p.returncode == 0 for p in ended),
              f"…the others end at once, saying nothing went wrong ({[p.returncode for p in ended]} "
              f"{[said(procs.index(p)) for p in ended if p.returncode]})")
        owner = lock_pid(lock_file)
        got = summons()
        check(len(got) == 2 and {m["pid"] for m in got} == {owner},
              f"…and the one that stays was handed both pages asked for, the other's too ({got})")
        check({m.get("payload") for m in got} == {'{"shape":"alongside"}', '{"goto":"2026-11-28"}'},
              f"…each as it was asked ({[m.get('payload') for m in got]})")
        check(os.path.exists(lock_file), "…holding the lock")

        # One already running: told, and gone.
        later = start("summon", '{"goto":"2026-11-27"}')
        code = later.wait(60)
        check(code == 0 and wait_for(lambda: any(m.get("payload") == '{"goto":"2026-11-27"}' and m["pid"] == owner
                                                 for m in heard(log)), 20),
              f"a `longhand` with one running tells it and ends ({code} {said(len(errs) - 1) if code else ''})")

        # A message that comes in two reads is still heard (it was dropped:
        # each read was taken for whole lines).
        if os.name != "nt":
            import socket as so
            with so.socket(so.AF_UNIX, so.SOCK_STREAM) as s:
                s.settimeout(5)
                s.connect(instance)
                whole = (json.dumps({"do": "summon", "payload": '{"goto":"2026-11-25"}'}) + "\n").encode()
                s.sendall(whole[:15])
                time.sleep(0.5)
                s.sendall(whole[15:])
                time.sleep(0.2)
            check(wait_for(lambda: any(m.get("payload") == '{"goto":"2026-11-25"}' for m in heard(log)), 20),
                  "a message that comes in two pieces is heard whole")

        # `longhand quit`: the one running goes, and its lock with it.
        q = start("quit")
        q.wait(60)
        check(wait_for(lambda: not alive(), 30), "`longhand quit` ends the one running")
        check(not os.path.exists(lock_file), f"…and lets go of the lock ({lock_file})")
        if os.name != "nt":
            check(not os.path.exists(instance), "…and of its socket")

        # `longhand quit` with none running starts none.
        before = len(heard(log))
        q = start("quit")
        code = q.wait(60)
        check(code == 0 and len(heard(log)) == before and not os.path.exists(lock_file),
              f"`longhand quit` with none running ends, starting none ({code}, {len(heard(log)) - before} heard)")

        # A Longhand that holds the lock and never answers (hung): the next
        # said nothing for 30 s and ended (2026-12-09). Now it says which,
        # and how to end it; from a terminal on a Mac or Linux it asks
        # whether to ask it to quit, and starts afresh once it has.
        hold = subprocess.Popen([sys.executable, "-c", "import sys, time\nfrom PySide6.QtCore import QLockFile\n"
                                 "l = QLockFile(sys.argv[1]); l.setStaleLockTime(0)\n"
                                 "print('held' if l.tryLock(0) else 'not held', flush=True); time.sleep(600)", lock_file],
                                env=env, stdout=subprocess.PIPE, stdin=subprocess.DEVNULL, text=True)
        procs.append(hold)
        check(hold.stdout.readline().strip() == "held", "(a hung Longhand holds the lock)")
        env["LONGHAND_STARTING"] = "2"
        stuck = start("summon", "alongside")
        code = stuck.wait(60)
        # Its pid: on Windows a venv's python.exe is a launcher, and the lock
        # is held by the python it starts, another pid.
        check(code == 1 and "does not answer" in said(len(errs) - 1) and hold.poll() is None
              and (os.name == "nt" or f"(pid {hold.pid}) does not answer" in said(len(errs) - 1)),
              f"one held by a Longhand that does not answer: said, with its pid, and left running ({code} {said(len(errs) - 1)})")
        if os.name != "nt":
            import pty
            leader, follower = pty.openpty()
            fresh = subprocess.Popen([sys.executable, str(HOST), "--sandbox", str(box), "--tray"], env=env,
                                     stdin=follower, stdout=follower, stderr=follower)
            os.close(follower)
            procs.append(fresh)
            heard_tty = b""
            end = time.monotonic() + 30
            while time.monotonic() < end and b"[y/N]" not in heard_tty:
                try:
                    heard_tty += os.read(leader, 1024)
                except OSError:
                    break
            os.write(leader, b"y\n")
            check(b"does not answer" in heard_tty and wait_for(lambda: hold.poll() is not None, 20),
                  f"…from a terminal, asked, and the hung one asked to quit ({heard_tty[-200:]!r})")
            up = wait_for(lambda: longhand_host_answers(env, box), 60) and fresh.poll() is None
            check(up and lock_pid(lock_file) not in (None, hold.pid), "…and a new one started in its place")
            start("quit").wait(60)
            wait_for(lambda: fresh.poll() is not None, 30)
            os.close(leader)
        else:
            hold.kill()
            hold.wait(30)
        env.pop("LONGHAND_STARTING")

        # A Longhand that crashed leaves its lock (and on a Mac or Linux its
        # socket): the next takes them over.
        crashed = start("--tray")
        procs.append(crashed)
        up = wait_for(lambda: os.path.exists(lock_file) and longhand_host_answers(env, box), 60)
        check(up, "(one started, to crash)" + ("" if up else f": {said(len(errs) - 1)}"))
        gone = lock_pid(lock_file)
        crashed.kill()
        crashed.wait(30)
        # On Windows Popen's process is the venv's launcher: the Longhand is
        # its child, which can outlive it a moment. Killed by its own pid,
        # and waited for until nothing answers (2026-11-29, CI).
        if gone and gone != crashed.pid:
            try:
                os.kill(gone, signal.SIGTERM)
            except OSError:
                pass
        check(wait_for(lambda: not longhand_host_answers(env, box), 30), "(it crashed: none answers)")
        check(os.path.exists(lock_file), "(it crashed: its lock is left behind)")
        after = start("--tray")
        procs.append(after)
        up = wait_for(lambda: longhand_host_answers(env, box), 60) and after.poll() is None
        taker = lock_pid(lock_file)
        check(taker is not None and taker != gone, f"…its pid in the lock now ({gone} → {taker})")
        check(up, "a lock left by a Longhand that crashed is taken over by the next"
              + ("" if up else f" ({after.poll()} {said(len(errs) - 1)})"))
        told = start("summon", '{"goto":"2026-11-26"}')
        procs.append(told)
        code = told.wait(60)
        check(code == 0 and wait_for(lambda: any(m.get("payload") == '{"goto":"2026-11-26"}' and m["pid"] == taker
                                                 for m in heard(log)), 20),
              f"…and is the one told after ({code} {said(len(errs) - 1)[-300:]})")
        start("quit").wait(60)
        check(wait_for(lambda: after.poll() is not None, 30), "…which quits as asked")
    finally:
        for p in procs:
            if p.poll() is None:
                p.kill()
                p.wait(30)
        for e in errs:
            e.close()
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


def longhand_host_answers(env: dict, box: pathlib.Path) -> bool:
    """Whether a Longhand for this sandbox answers on its socket, asked
    nothing (as `the_one` asks): in a Python of its own, with the sandbox's
    environment."""
    r = subprocess.run([sys.executable, "-c", "import sys; sys.path.insert(0, sys.argv[1]); import longhand_host as h; "
                        "h.sandbox(__import__('pathlib').Path(sys.argv[2])); "
                        "from PySide6.QtCore import QCoreApplication; app = QCoreApplication([]); "
                        "sys.exit(0 if h.tell_running(None) else 1)", str(ROOT / "windows"), str(box)],
                       capture_output=True, text=True, env=env, timeout=60)
    return r.returncode == 0


if __name__ == "__main__":
    sys.exit(main())
