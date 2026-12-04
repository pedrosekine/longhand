#!/usr/bin/env python3
"""Longhand's page in its own Quickshell process on Omarchy (linux/omarchy-window/).

In a Private Hyprland on a headless output, with a throwaway config and vault
(tests/page/run.py's Page), it checks:

  1. `longhand-window summon '{"shape":"alongside"}'` starts one Quickshell
     process with QS_APP_ID=longhand, so the window's Wayland app id
     (Hyprland's class and initialClass) is `longhand`, not `org.quickshell`;
  2. calling summon again raises the same window: still one process, one window;
  3. the page in it is the real page, ready, with today's note;
  4. `longhand-window toggle '{}'` opens and closes the full-screen overlay
     (PanelWindow) in that SAME process (no second copy in omarchy-shell);
  5. pinning the overlay moves the exact same note/editor into the `longhand`
     window — still one process, zero state handover needed;
  6. memory stays lean with lazy Tip.qml + lazy sheets/panes (PSS < 160 MB,
     well below the ~313 MB eager footprint);
  7. `PageStub.qml` (the tiny omarchy-shell overlay forwarder) forwards legacy
     `omarchy-shell shell toggle/summon longhand.page` payloads to
     `longhand-window` and immediately hides itself;
  8. `longhand-window restart` loads updated page files in a fresh process and
     reopens the open window;
  9. `longhand-window quit` saves and ends the process;
 10. `longhand-window warm` (the bar widget's, a little after login) starts
     the process with Omarchy's MALLOC_CONF and no file watcher, opens
     nothing, is idempotent, makes the next open quick, and a `restart`
     with nothing open keeps it warm.

Nothing shows on your screen; your notes, shell and Hyprland are not touched.
Run: python3 tests/page/window_app_id.py
"""
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tests"))
sys.path.insert(0, str(ROOT / "tests" / "page"))
import desktop  # noqa: E402
import run  # noqa: E402

LAUNCHER = ROOT / "linux" / "omarchy-window" / "longhand-window"
failures = 0


def check(cond, what):
    global failures
    print(("  ok   " if cond else "  FAIL ") + what)
    if not cond:
        failures += 1


def wait(cond, timeout=10.0):
    end = time.time() + timeout
    while time.time() < end:
        try:
            if cond():
                return True
        except Exception:  # noqa: BLE001
            pass
        time.sleep(0.1)
    return False


def pss_mb(pid: int) -> float:
    with open(f"/proc/{pid}/smaps_rollup", encoding="utf-8") as f:
        for line in f:
            if line.startswith("Pss:"):
                return round(int(line.split()[1]) / 1024.0, 1)
    return 0.0


def main() -> int:
    work = pathlib.Path(tempfile.mkdtemp(prefix="window-app-id-"))
    root = work / "window-root"
    page_copy = work / "page"
    shutil.copytree(ROOT / "plugin-page", page_copy, ignore=shutil.ignore_patterns("__pycache__"))

    # Throwaway config, vault, and state for the standalone process.
    cfg_home = work / "config"
    state_home = work / "state"
    vault = work / "vault"
    daily = vault / "Daily"
    daily.mkdir(parents=True)
    (cfg_home / "longhand").mkdir(parents=True)
    (cfg_home / "longhand" / "config.json").write_text(json.dumps({
        "vault": str(vault),
        "daily": {"dir": "Daily", "format": "YYYY.MM.DD"},
        "model": "none",
    }))
    note = daily / f"{run.TODAY}.md"
    note.write_text("# Today\n")

    desktop.reach("the page", wake_screen=False)
    with desktop.Private():
        env = dict(
            os.environ,
            XDG_CONFIG_HOME=str(cfg_home),
            XDG_STATE_HOME=str(state_home),
            XDG_CACHE_HOME=str(work / "cache"),
            LONGHAND_WINDOW=str(LAUNCHER),
            LONGHAND_WINDOW_ROOT=str(root),
            LONGHAND_PAGE_DIR=str(page_copy),
            LONGHAND_SILENT="1",
        )

        def win(*args):
            r = subprocess.run([str(LAUNCHER), *args], capture_output=True, text=True, env=env, timeout=40)
            out = r.stdout
            return r.returncode, (out[:-1] if out.endswith("\n") else out), r.stderr

        def ipc(fn, *args):
            r = subprocess.run(["quickshell", "ipc", "-p", str(root), "call", "page", fn, *args],
                               capture_output=True, text=True, env=env, timeout=30)
            return r.stdout[:-1] if r.stdout.endswith("\n") else r.stdout

        def state():
            code, out, _ = win("state")
            return json.loads(out) if code == 0 and out.startswith("{") else {}

        def clients():
            r = subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True, env=env, timeout=10)
            return json.loads(r.stdout or "[]")

        def ours():
            return [c for c in clients() if c["class"] == "longhand"]

        def processes():
            r = subprocess.run(["pgrep", "-f", f"quickshell .*-p {root}"], capture_output=True, text=True)
            return [int(x) for x in r.stdout.split() if x]

        stub_proc = None
        try:
            print("1. its own app id")
            code, _, err = win("summon", '{"shape":"alongside"}')
            check(code == 0, f"longhand-window summon answers{'' if code == 0 else ': ' + err.strip()}")
            check(wait(lambda: len(ours()) == 1), "a window of class `longhand` is mapped")
            if ours():
                check(ours()[0]["initialClass"] == "longhand", "its initial class is `longhand` too")
                check(ours()[0]["title"] == "Page — today's note", f"titled as the page titles it ({ours()[0]['title']!r})")

            print("2. a second call raises the same window")
            check(win("summon", '{"shape":"alongside"}')[0] == 0, "summon again answers")
            time.sleep(0.4)
            check(len(processes()) == 1, f"one page process (found {len(processes())})")
            check(len(ours()) == 1, "still one window")

            print("3. the real page, ready")
            check(wait(lambda: state().get("ready") is True), "the note is read and the editor takes keys")
            check(state().get("window") is True and state().get("overlay") is False, "open as a window, not the overlay")

            print("4. memory stays lean (lazy Tip.qml + lazy sheets/panes)")
            time.sleep(1.2)
            pids = processes()
            mem = pss_mb(pids[0]) if pids else 999.0
            check(0 < mem < 160.0, f"single-process PSS is lean ({mem} MB < 160 MB)")

            print("5. overlay and pin live in the same process")
            check(win("close")[0] == 0, "close puts the window away")
            check(wait(lambda: not ours() and state().get("window") is False), "window closed, process stays warm")
            check(win("toggle", "{}")[0] == 0, "toggle opens the overlay")
            check(wait(lambda: state().get("overlay") is True and state().get("window") is False), "overlay is open")
            check(len(processes()) == 1 and not ours(), "overlay runs in the same process with no dock window")
            ipc("insert", "written in the overlay\n")
            check(wait(lambda: "written in the overlay" in ipc("text")), "typing in the overlay reaches the editor")
            ipc("pin")
            check(wait(lambda: len(ours()) == 1 and state().get("window") is True and state().get("overlay") is False),
                  "pinning moves straight to the `longhand` window")
            check(len(processes()) == 1, "still one process after pin")
            check("written in the overlay" in ipc("text"), "same editor buffer preserved without handover")

            print("6. toggle puts the overlay away")
            check(win("close")[0] == 0 and wait(lambda: not ours()), "window closed")
            check(win("toggle", "{}")[0] == 0 and wait(lambda: state().get("overlay") is True), "overlay opened")
            check(win("toggle", "{}")[0] == 0 and wait(lambda: state().get("overlay") is False), "second toggle closes overlay")

            print("7. PageStub.qml forwards legacy omarchy-shell calls")
            stub_root = work / "stub-root"
            stub_root.mkdir()
            os.symlink(page_copy, stub_root / "page")
            (stub_root / "shell.qml").write_text('''import Quickshell
import Quickshell.Io
import QtQuick
import "page"
ShellRoot {
  property int hiddenCount: 0
  QtObject { id: fakeShell; function hide(id) { hiddenCount++; return true } }
  PageStub { id: stub; shell: fakeShell; manifest: ({ id: "longhand.page" }) }
  IpcHandler {
    target: "stub"
    function open(payload: string): void { stub.open(payload) }
    function hidden(): string { return String(hiddenCount) }
  }
}
''')
            stub_proc = subprocess.Popen(["quickshell", "-n", "-p", str(stub_root)], env=env,
                                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            check(wait(lambda: subprocess.run(
                ["quickshell", "ipc", "-p", str(stub_root), "call", "stub", "hidden"],
                env=env, capture_output=True).returncode == 0), "stub shell started")
            subprocess.run(["quickshell", "ipc", "-p", str(stub_root), "call", "stub", "open",
                            '{"shape":"alongside"}'], env=env, capture_output=True)
            check(wait(lambda: len(ours()) == 1), "PageStub forwards alongside summon to longhand-window")
            check(wait(lambda: subprocess.run(
                ["quickshell", "ipc", "-p", str(stub_root), "call", "stub", "hidden"],
                env=env, capture_output=True, text=True).stdout.strip() == "1"),
                "PageStub immediately hides itself in omarchy-shell")

            print("8. an update restarts the process onto the new page")
            before = processes()
            marker = page_copy / "Page.qml"
            marker.write_text(marker.read_text().replace("Page — today's note", "Page — after update"))
            code, _, err = win("restart")
            check(code == 0, f"restart answers{'' if code == 0 else ': ' + err.strip()}")
            check(wait(lambda: ours() and ours()[0]["title"] == "Page — after update"),
                  "the reopened window is running the new page")
            check(processes() != before and len(processes()) == 1,
                  "it is a fresh process, and still only one")

            print("9. quit saves and ends the process")
            check(wait(lambda: state().get("ready") is True), "restarted page is ready before typing")
            ipc("insert", "saved before quit\n")
            code, _, err = win("quit")
            check(code == 0, f"quit answers{'' if code == 0 else ': ' + err.strip()}")
            check(wait(lambda: not processes()), "the process has ended")
            check(wait(lambda: "saved before quit" in note.read_text()), "what was typed reached the file before it ended")

            print("10. warm starts the page without opening it")
            # As a key starts it: no MALLOC_CONF inherited from omarchy-shell.
            bare = {k: v for k, v in env.items() if k not in ("MALLOC_CONF", "QS_DISABLE_FILE_WATCHER")}
            r = subprocess.run([str(LAUNCHER), "warm"], capture_output=True, text=True, env=bare, timeout=40)
            check(r.returncode == 0 and r.stdout == "", f"warm answers, quietly{'' if r.returncode == 0 else ': ' + r.stderr.strip()}")
            warm = processes()
            check(len(warm) == 1, f"one page process (found {len(warm)})")
            check(not ours() and state().get("window") is False and state().get("overlay") is False, "nothing is open")
            if warm:
                penv = dict(x.split("=", 1) for x in pathlib.Path(f"/proc/{warm[0]}/environ").read_text().split("\0") if "=" in x)
                check("narenas:2" in penv.get("MALLOC_CONF", "") and "thp:never" in penv.get("MALLOC_CONF", ""),
                      f"it runs with Omarchy's MALLOC_CONF ({penv.get('MALLOC_CONF')!r})")
                check(penv.get("QS_DISABLE_FILE_WATCHER") == "1" and penv.get("QS_DISABLE_CRASH_HANDLER") == "1",
                      "with no file watcher and no crash handler")
            check(win("warm")[0] == 0 and processes() == warm, "warm again finds it up: the same process")
            t0 = time.time()
            win("summon", '{"shape":"alongside"}')
            check(wait(lambda: len(ours()) == 1), "summon after warm maps the window")
            took = time.time() - t0
            check(took < 1.0, f"and quickly ({took:.2f} s, against ~1.7 s from cold)")
            check(win("close")[0] == 0 and wait(lambda: not ours()), "closed again")
            check(win("restart")[0] == 0, "restart with nothing open answers")
            check(wait(lambda: len(processes()) == 1 and processes() != warm), "a fresh process is up: still warm")
            check(not ours() and state().get("window") is False and state().get("overlay") is False, "and nothing opened")
            check(win("quit")[0] == 0 and wait(lambda: not processes()), "quit ends it")
        finally:
            if stub_proc is not None:
                stub_proc.terminate()
                try:
                    stub_proc.wait(5)
                except subprocess.TimeoutExpired:
                    stub_proc.kill()
            subprocess.run([str(LAUNCHER), "quit"], env=env, capture_output=True)
            for pid in processes():
                subprocess.run(["kill", str(pid)], capture_output=True)
    shutil.rmtree(work, ignore_errors=True)
    print(f"\n{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
