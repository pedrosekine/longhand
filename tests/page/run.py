#!/usr/bin/env python3
"""The page's own logic, driven live: bound lines, cancelling, catching up with
the deadline store, outside edits, going to a line, agent accepts.

Needs a Hyprland session with quickshell and the omarchy shell modules. It
builds a throwaway config, vault and deadline store under /tmp, starts a
Hyprland of its own nested in yours, drawing on a headless output
(tests/desktop.py → Private), opens the page there as a window titled "Page
scratch", and talks to it over IPC — no key is ever pressed. Nothing shows
on your screen; your notes, store, running shell and Hyprland rules are not
touched; and it runs with the lid shut, the screen off or the session locked.

Run: python3 tests/page/run.py              # the window shape, as used most
     python3 tests/page/run.py --overlay    # also the overlay

On Windows (or with no quickshell) it runs over the Windows host instead
(`--host qt`: tests/page/qt_host.py, PySide6, offscreen; windows/README.md).
PAGE_LOG=file keeps what the page says; PAGE_KEEP=1 keeps the throwaway
vault, state and logs to read after a failure.
"""
import argparse
import datetime as dt
import hashlib
import json
import os
import pathlib
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
if os.name == "nt":
    # Shebang execution, LF line endings, and Windows process helpers even when
    # tests/page/run.py is invoked directly outside tests/run_all.py.
    sys.path.insert(0, str(ROOT / "tests" / "windows"))
    import sitecustomize as _win_sc  # noqa: E402, F401
    sys.path.pop(0)

    # The page writes a note by renaming a new copy over it. Linux lets a
    # reader in at any moment; Windows refuses one (PermissionError) for the
    # instant the old file is being replaced. What this reads is tried again.
    def _patient(read):
        def again(self, *args, **kwargs):
            for wait in (0.01, 0.02, 0.05, 0.1, 0.2, 0.4, None):
                try:
                    return read(self, *args, **kwargs)
                except PermissionError:
                    if wait is None:
                        raise
                    time.sleep(wait)
        return again
    pathlib.Path.read_text = _patient(pathlib.Path.read_text)
    pathlib.Path.read_bytes = _patient(pathlib.Path.read_bytes)
sys.path.insert(0, str(ROOT / "agent"))
import blocks  # noqa: E402
import lifespan  # noqa: E402
import engines  # noqa: E402
sys.path.insert(0, str(ROOT / "tests"))
import desktop  # noqa: E402

# A question to the page answers in well under a second; one that takes
# this long means the page has frozen, and every check after it would wait.
CALL_TIMEOUT = 30



# On a Mac the page has a Mac's keys for what macOS keeps or its text keys
# are (Shortcuts.js macDefaults): what this file presses as on Omarchy is
# pressed there as the page has it. Only the keys of actions moved; a
# word's Ctrl+←/→ and the rest are sent as written.
MAC_KEYS = sys.platform == "darwin"
_C, _A, _S, _M = 0x04000000, 0x08000000, 0x02000000, 0x10000000
_LT, _UP, _RT, _DN, _F11 = 0x01000012, 0x01000013, 0x01000014, 0x01000015, 0x0100003a
MAC_KEY = {
    (_LT, _A): (_LT, _C | _A), (_RT, _A): (_RT, _C | _A),                       # the panes
    (_LT, _A | _S): (_LT, _C | _A | _S), (_RT, _A | _S): (_RT, _C | _A | _S),   # the pane's width
    (_LT, _C | _A): (0x5b, _C), (_RT, _C | _A): (0x5d, _C),                     # back, on: Cmd+[ Cmd+]
    (_UP, _C): (_UP, _C | _A), (_DN, _C): (_DN, _C | _A),                       # the block's edges
    (_UP, _C | _S): (_UP, _C | _A | _S), (_DN, _C | _S): (_DN, _C | _A | _S),
    (0x48, _C): (0x48, _C | _S),                                                # today: Cmd+Shift+H
    (_F11, 0): (0x46, _C | _M),                                                 # full screen: Ctrl+Cmd+F
    (0x60, _C): (0x45, _C),                                                     # inline code: Cmd+E
    # Option types on a Mac (2026-11-29): its Alt keys with a character
    # moved to Control and Option's digits (a project) and Cmd+Opt (the rest).
    # A project: Ctrl+Opt+1…9 since 2026-12-09 (Control's digits alone are
    # Mission Control's desktops).
    **{(d, _A): (d, _M | _A) for d in range(0x31, 0x3a)},
    (0x5a, _A): (0x5a, _C | _A),                                                # reading ↔ discussing
    (0x5b, _A): (0x5b, _C | _A), (0x5d, _A): (0x5d, _C | _A),                   # the day before, after
    (0x3d, _A): (0x3d, _C | _A), (0x2d, _A): (0x2d, _C | _A),                   # helpful, not
    # A project's lists (2026-12-09): week, Get all, Add a paper on Cmd+Opt,
    # its page Cmd+Opt+Shift+P (Cmd+Opt+P is the window's pin).
    (0x57, _A): (0x57, _C | _A), (0x41, _A): (0x41, _C | _A), (0x4e, _A): (0x4e, _C | _A),
    (0x50, _A): (0x50, _C | _A | _S),
}


def mac_keys(fn, args):
    """(…, key, modifiers, …) as a Mac's page has the key: the first two
    whole numbers in a row that MAC_KEY knows are the key and its modifiers."""
    out = list(args)
    for i in range(len(out) - 1):
        try:
            pair = (int(out[i]), int(out[i + 1]))
        except (TypeError, ValueError):
            continue
        if pair in MAC_KEY:
            out[i], out[i + 1] = MAC_KEY[pair]
            break
    return tuple(out)

class PageFrozen(Exception):
    pass


# What the runner writes when the student talks to a block: both turns, the
# way `longhand-agent chat` records them. Enough for the page to settle the
# message it was holding and draw the answer.
CHAT_STUB = """import datetime, json, os, pathlib, sys, time

at = datetime.datetime.now().isoformat(timespec="seconds")   # as the runner does: the one conversation orders by it
daily, args = pathlib.Path(sys.argv[1]), sys.argv[2:]
h = args[args.index("--hash") + 1]
# The page sends `--message=…`, so a message starting with "-" is not read
# as an option (2026-12-09).
msg = next((a[len("--message="):] for a in args if a.startswith("--message=")), None)
if msg is None:
    msg = args[args.index("--message") + 1]
stem = args[args.index("--date") + 1]
path = daily / (stem + ".json")
# With `fail` in the stub's folder, the run fails before writing anything,
# as a model that is down does.
if os.path.exists(os.path.join(os.environ.get("STUB_DIR", ""), "fail")):
    print("error: the model is down", file=sys.stderr)
    sys.exit(1)
state = json.loads(path.read_text()) if path.exists() else {"date": stem, "blocks": {}}
rec = state["blocks"].setdefault(h, {"state": "seen"})
rec.setdefault("chat", []).append({"role": "student", "text": msg, "at": at})
if "--refs" in args:                    # kept as sent; the runner names them (tests/test_convo.py)
    rec["chat"][-1]["refs"] = json.loads(args[args.index("--refs") + 1])
rec["chat"].append({"role": "agent", "text": "stub answer to: " + msg, "at": at})
rec["state"] = "reply"
rec["read"] = False
rec.setdefault("reply", "")
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text(json.dumps(state))
# With `linger` in the stub's folder, the run goes on a moment after its
# answer is written, as a run's process closing does (longer on Windows).
if os.path.exists(os.path.join(os.environ.get("STUB_DIR", ""), "linger")):
    time.sleep(2.5)
"""

# What the runner does for a block's ask (`run --trigger …`): nothing, as
# before, unless a test asks otherwise. With `run-fail` in the stub's
# folder, the ask fails as `longhand-agent run` does: "could not answer"
# recorded on each block of the submission, the model's words on stderr
# (the file's, or Claude Code's for a key gone). With `run-quiet`, the
# agent had nothing to add, and the runner says so.
RUN_STUB = """import datetime, json, os, pathlib, sys

at = datetime.datetime.now().isoformat(timespec="seconds")
daily, args = pathlib.Path(sys.argv[1]), sys.argv[2:]
stub = os.environ.get("STUB_DIR", "")
hashes = [h for h in (args[args.index("--hash") + 1] if "--hash" in args else "").split(",") if h]
stem = args[args.index("--date") + 1]
trigger = args[args.index("--trigger") + 1]
fail = os.path.join(stub, "run-fail")
if os.path.exists(fail) and hashes:
    said = open(fail, encoding="utf-8").read().strip() or "Claude Code refused the run: Invalid API key \\u00b7 Please run /login"
    path = daily / (stem + ".json")
    state = json.loads(path.read_text()) if path.exists() else {"date": stem, "blocks": {}, "runs": []}
    for h in hashes:
        rec = state["blocks"].setdefault(h, {})
        rec.update({"state": "seen", "trigger": trigger, "reply": "", "proposals": [], "read": False, "at": at})
        rec.setdefault("chat", []).append({"role": "agent", "text": "", "error": said, "at": at, "trigger": trigger})
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(state))
    print("error: " + said, file=sys.stderr)
    sys.exit(1)
if os.path.exists(os.path.join(stub, "run-quiet")) and hashes:
    print("quiet: nothing to add", file=sys.stderr)
"""

# The planner's model, for the page's own tests: it answers only once a
# test has turned it on (plan-on in its folder), so the dashboard's other
# tests see no proposals. It proposes the first box it is offered for
# tomorrow (or its due day, if sooner), and asks one question.
PLAN_STUB = """#!/usr/bin/env python3
import json, os, re, sys
d = os.environ["STUB_DIR"]
# `opencode models`: what models.txt says (the first run's opencode models).
if sys.argv[1:2] == ["models"]:
    f = os.path.join(d, "models.txt")
    sys.stdout.write(open(f, encoding="utf-8").read() if os.path.exists(f) else "")
    sys.exit(0)
payload = sys.stdin.read()
reply = {"proposals": [], "questions": [], "knowledge": []}
if os.path.exists(os.path.join(d, "plan-on")) and payload.startswith("# Plan") \\
        and json.loads(re.search(r"```json\\n(.*?)\\n```", payload, re.S).group(1))["candidates"]:
    data = json.loads(re.search(r"```json\\n(.*?)\\n```", payload, re.S).group(1))
    c = data["candidates"][0]
    day = data["fortnight"][1]["date"]
    # Asked for another day (the box's tomorrow was declined, and the
    # planner never offers a declined day again).
    if os.path.exists(os.path.join(d, "plan-later")):
        day = data["fortnight"][2]["date"]
    if c["due"] and c["due"][:10] < day:
        day = c["due"][:10]
    reply["proposals"].append({"kind": "do-date", "key": c["key"], "date": day, "why": "Tomorrow is free."})
    reply["questions"].append({"key": "", "question": "Do you work on weekends?", "recommended": "No"})
# A scripted reply (slice 5): its "key_of" names a box by its words.
if os.path.exists(os.path.join(d, "plan-reply.json")) and payload.startswith("# Plan"):
    data = json.loads(re.search(r"```json\\n(.*?)\\n```", payload, re.S).group(1))
    reply = json.load(open(os.path.join(d, "plan-reply.json")))
    open(os.path.join(d, "plan-data.json"), "w").write(json.dumps(data))
    for p in reply["proposals"]:
        if "key_of" in p:
            want = p.pop("key_of")
            p["key"] = next((b["key"] for b in data["open_boxes"] if b["title"] == want), "")
# Talking about a proposal (2026-10-20): the reply is talk-reply.json's;
# "revise": "another day" moves a do-date to another day it may have.
if "talk with you about one of your proposals" in sys.argv[-1]:
    path = os.path.join(d, "talk-reply.json")
    reply = json.load(open(path)) if os.path.exists(path) else {"reply": "stub talk"}
    if reply.get("revise") == "another day":
        prop = json.loads(re.search(r"# The proposal the student wants to talk about\\n\\n```json\\n(.*?)\\n```", payload, re.S).group(1))
        data = json.loads(re.search(r"```json\\n(.*?)\\n```", payload, re.S).group(1))
        c = next(x for x in data["candidates"] if x["key"] == prop["key"])
        day = next(f["date"] for f in data["fortnight"] if f["date"] != prop["date"] and (not c["due"] or f["date"] <= c["due"][:10]))
        reply["revise"] = {"kind": "do-date", "key": prop["key"], "date": day, "why": "the day you asked for"}
# The day conversation (2026-10-21): the day agent says back what it was told.
args = sys.argv[1:]
if "--agent" in args and args[args.index("--agent") + 1] == "longhand-day" \
        and "talk with you about one of your proposals" not in args[-1]:   # a talk is the one agent's too (slice 3)
    said = re.findall(r"# The student says\\n\\n(.*?)(?:\\n\\nAnswer|\\n*$)", payload if payload.strip() else args[-1], re.S)
    reply = {"reply": "day: " + (said[-1].strip() if said else ""), "knowledge": [], "read": []}
    # What it may propose about, as last given (slice 3); a scripted
    # day-reply.json proposes, its "key_of" naming a box by its words.
    seen = re.search(r"# What you may propose[^\\n]*\\n\\n[^\\n]*\\n\\n```json\\n(.*?)\\n```", payload + args[-1], re.S)
    if seen:
        open(os.path.join(d, "day-data.json"), "w").write(seen.group(1))
    if os.path.exists(os.path.join(d, "day-reply.json")):
        data = json.load(open(os.path.join(d, "day-data.json")))
        reply["proposals"] = json.load(open(os.path.join(d, "day-reply.json")))
        for p in reply["proposals"]:
            if "key_of" in p:
                want = p.pop("key_of")
                p["key"] = next((b["key"] for b in data["open_boxes"] if b["title"] == want), "")
    # …and what it opens (slice 4 of "One conversation"): day-open.json.
    if os.path.exists(os.path.join(d, "day-open.json")):
        reply["open"] = json.load(open(os.path.join(d, "day-open.json")))
ev = lambda t, part: print(json.dumps({"type": t, "sessionID": "ses_page", "part": part}))
ev("text", {"type": "text", "text": "```json\\n" + json.dumps(reply) + "\\n```"})
ev("step_finish", {"type": "step-finish", "cost": 0.0001, "tokens": {"input": 1, "output": 1, "reasoning": 0, "total": 2}})
"""

# The student's Hyprland bindings, as the throwaway config has them: the six
# keys for the page, the timer and the deadlines, hand-written.
BINDINGS = """o.bind("SUPER + SHIFT + T", "Todoist", { webapp = "https://app.todoist.com/app/today", focus = true })
o.bind("SUPER + ALT + P", "Pomo toggle", "pomo toggle")
o.bind("SUPER + ALT + N", "Pomo skip", "pomo skip")
o.bind("SUPER + ALT + O", "Pomo popup", "omarchy-shell longhand.pomo toggle")
o.bind("SUPER + ALT + U", "Deadlines popup", "omarchy-shell longhand.deadline toggle")
o.bind("SUPER + ALT + equal", "Page (today's note)", "omarchy-shell shell toggle longhand.page '{}'")
o.bind("SUPER + ALT + backslash", "Page alongside", "omarchy-shell shell summon longhand.page '{\\"shape\\":\\"alongside\\"}'")
"""

TODAY = dt.date.today().strftime("%Y.%m.%d")
YDAY = (dt.date.today() - dt.timedelta(days=1)).strftime("%Y.%m.%d")
TODAY_ISO = dt.date.today().isoformat()
failures = 0
HOST = "quickshell"          # set in main(): "quickshell" on Omarchy, "qt" on Windows / headless PySide6

SYNTH_THEME_A = (
    'background = "#1a1b26"\nforeground = "#c0caf5"\naccent = "#7aa2f7"\n'
    'red = "#f7768e"\nyellow = "#e0af68"\norange = "#ff9e64"\ngreen = "#9ece6a"\n'
    'blue = "#7aa2f7"\nmagenta = "#bb9af7"\ncyan = "#7dcfff"\n'
    'muted = "#565f89"\nlight_foreground = "#a9b1d6"\ndark_foreground = "#565f89"\ndark_background = "#16161e"\n'
)
SYNTH_THEME_B = (
    'background = "#282828"\nforeground = "#ebdbb2"\naccent = "#fabd2f"\n'
    'red = "#fb4934"\nyellow = "#fabd2f"\norange = "#fe8019"\ngreen = "#b8bb26"\n'
    'blue = "#83a598"\nmagenta = "#d3869b"\ncyan = "#8ec07c"\n'
    'muted = "#928374"\nlight_foreground = "#d5c4a1"\ndark_foreground = "#a89984"\ndark_background = "#1d2021"\n'
)

# The bash runner (Page), in Python, for the Qt host: no bash on Windows.
# Page puts the paths it needs first in its arguments.
PY_RUNNER = """
import os, subprocess, sys, time
calls, stub, agent, chatstub, daily = sys.argv[1:6]
argv = sys.argv[6:]
cmd = argv[0] if argv else ""
arg3 = argv[2] if len(argv) > 2 else ""
# Stopped as the page stops a run. On Linux the page's SIGTERM ends the bash
# runner in its sleep, before the stub answers. Windows has no such signal:
# the host sets a named event, and ends outright only what has not said it
# listens, after three seconds (windows/qs_io.py, `signal`) -- longer than
# the stub's two. So this listens, as the real runner does
# (agent/winproc.py), and ends what it started.
child = []
if os.name == "nt":
    sys.path.insert(0, os.path.dirname(agent))
    import winproc
    def stopped():
        for c in child:
            c.kill()
        os._exit(143)
    winproc.listen_for_stop(stopped)
def run(cmdline):
    c = subprocess.Popen(cmdline)
    child.append(c)
    return c.wait()
# One line of the log, whole. Runners start side by side and append at
# once; a file opened for appending is a seek and a write on Windows, and
# one runner's line overwrote another's ("start plan" lost, 2026-11-25).
# Opened for appending only (FILE_APPEND_DATA), Windows appends a write
# whole, as O_APPEND does on Linux.
def log(line):
    data = line.encode("utf-8")
    if os.name != "nt":
        with open(calls, "ab") as f:
            f.write(data)
        return
    import ctypes
    from ctypes import wintypes
    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    k32.CreateFileW.restype = wintypes.HANDLE
    k32.CreateFileW.argtypes = (wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p,
                                wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE)
    h = k32.CreateFileW(calls, 0x0004, 0x7, None, 4, 0x80, None)   # append only, shared, open always
    try:
        done = wintypes.DWORD()
        k32.WriteFile(wintypes.HANDLE(h), data, len(data), ctypes.byref(done), None)
    finally:
        k32.CloseHandle(wintypes.HANDLE(h))
log(f"{time.time():.6f} start {cmd} {arg3}\\n")
if cmd == "projects":
    if os.path.exists(os.path.join(stub, "slow-fetch")):
        time.sleep(2)
    rc = run([sys.executable, agent, *argv])
    log(f"{time.time():.6f} end {cmd}\\n")
    sys.exit(rc)
# The days' tasks read slowly, as on a busy Windows runner: what the page
# does with a list read before its last write landed (2026-12-07). The
# file holds the seconds, else 2.
if cmd == "next" and os.path.exists(os.path.join(stub, "slow-next")):
    time.sleep(float(open(os.path.join(stub, "slow-next")).read().strip() or 2))
LOCAL = {"accept", "projects", "project", "project-page", "sections", "next", "dated", "tasks", "box", "timetable",
         "plan", "proposals", "proposal", "talk", "thread", "rate", "notebook", "autonomy", "day", "search", "horizon",
         "note", "export", "checkin", "conversation", "find", "shelf"}
if cmd in LOCAL:
    sys.exit(run([sys.executable, agent, *argv]))
# The notes' folder looked at and changed (moved_vault_pass); the rest of
# setup (detect: the machine's own vaults and programs) stays out.
if cmd == "setup" and len(argv) > 1 and argv[1] in ("check", "vault", "complete"):
    sys.exit(run([sys.executable, agent, *argv]))
# A sign-in that waits on the browser, never a real one.
if cmd == "setup" and len(argv) > 1 and argv[1] == "login":
    time.sleep(30)
    sys.exit(1)
if cmd == "run":
    time.sleep(2)
    sys.exit(run([sys.executable, os.path.join(os.path.dirname(chatstub), "runstub.py"), daily, *argv]))
if cmd == "chat":
    time.sleep(2)
    sys.exit(run([sys.executable, chatstub, daily, *argv]))
sys.exit(0)
"""


failed_checks: list[str] = []


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1
        failed_checks.append(what)


def summary() -> None:
    """PASS, or how many failed and which: a run prints thousands of lines,
    and the failures are what one scrolls for."""
    if failures == 0:
        print("PASS")
        return
    if failed_checks:
        print("failed:")
        for what in failed_checks:
            print("  FAIL " + what.splitlines()[0][:200])
    print(f"{failures} FAILED")


class Page:
    def __init__(self, fake_home=False, host=None, configured=True, omarchy_colors=True):
        # configured=False: no config.json, as on a first run (the setup
        # sheet), with a home of its own holding Obsidian's list of vaults.
        fake_home = fake_home or not configured
        self.host = host or HOST
        self.qt = self.host == "qt"
        self._sock = None
        self._sock_f = None
        self._after_call_stat = None
        self.tmp = pathlib.Path(tempfile.mkdtemp(prefix="page-test-"))
        self.shell = self.tmp / "shell"
        self.shell.mkdir()
        if not self.qt:
            for mod in ("Commons", "Ui"):
                (self.shell / mod).symlink_to(f"/usr/share/omarchy/shell/{mod}")
            (self.shell / "page").symlink_to(ROOT / "plugin-page")
            shutil.copy(ROOT / "tests" / "page" / "harness.qml", self.shell / "shell.qml")
        else:
            page_url = (ROOT / "plugin-page").as_uri().rstrip("/")
            qml = (ROOT / "tests" / "page" / "harness.qml").read_text(encoding="utf-8")
            qml = qml.replace('import "page"', f'import "{page_url}"')
            qml = qml.replace('import "page/', f'import "{page_url}/')
            qml = qml.replace('Qt.resolvedUrl("page/', f'Qt.resolvedUrl("{page_url}/')
            (self.shell / "shell.qml").write_text(qml, encoding="utf-8")
        self.vault = self.tmp / "vault"
        self.daily = self.vault / "Daily"
        self.daily.mkdir(parents=True)
        self.state = self.tmp / "state"
        (self.state / "longhand").mkdir(parents=True)
        # The page opens on the week (2026-12-01); the checks below were
        # written for the order by what each row asks, kept for a page.json
        # that asks for it once the week has been offered (`dashViews`), and
        # 12f walks to the others.
        (self.state / "longhand" / "page.json").write_text('{"dashOrder": "ask", "dashViews": 1}\n')
        # A page in use for a while: the weekly check-in is asked only once
        # the page's first use is a week back (2026-11-29).
        (self.state / "longhand" / "usage.tsv").write_text(
            f"{int((dt.datetime.now() - dt.timedelta(days=10)).timestamp())}\topen\t\n")
        self.store =self.state / "longhand" / "deadlines.tsv"
        cfg = self.tmp / "config"
        (cfg / "longhand").mkdir(parents=True)
        if not self.qt:
            (cfg / "omarchy").symlink_to(pathlib.Path.home() / ".config" / "omarchy")   # the theme
        self.runner = self.tmp / ("runner.py" if self.qt else "runner")
        self.played = self.tmp / "played.log"
        self.calls = self.tmp / "calls.log"
        self.stub = self.tmp / "stub"
        self.stub.mkdir()
        bindir = self.tmp / "bin"
        bindir.mkdir()
        chatstub = self.tmp / "chatstub.py"
        chatstub.write_text(CHAT_STUB)
        runstub = self.tmp / "runstub.py"
        runstub.write_text(RUN_STUB)

        if self.qt:
            # Cross-platform stubs: no symlinks, no bash required. On Windows
            # tests/windows/sitecustomize.py starts extensionless #! scripts
            # directly via python.exe without cmd.exe (preserving newlines in args).
            (bindir / "opencode").write_text(PLAN_STUB)
            (bindir / "hyprctl").write_text(
                f'#!/usr/bin/env python3\nimport subprocess, sys\n'
                f'sys.exit(subprocess.run([sys.executable, {str(ROOT / "tests" / "fake_hyprctl.py")!r}, *sys.argv[1:]]).returncode)\n'
            )
            if os.name != "nt":
                (bindir / "opencode").chmod(0o755)
                (bindir / "hyprctl").chmod(0o755)
                (bindir / "pomo").symlink_to(ROOT / "cli" / ("pomo.py" if sys.platform == "darwin" else "pomo"))
            # One Python, not a wrapper starting another: on Windows each
            # start costs a few hundred milliseconds, and the page starts the
            # runner for nearly everything it asks.
            baked = [str(self.calls), str(self.stub), str(ROOT / "agent" / "longhand-agent"), str(chatstub),
                     str(self.vault / "agents" / "longhand" / "daily")]
            self.runner.write_text(f"#!/usr/bin/env python3\nimport sys\nsys.argv[1:1] = {baked!r}\n" + PY_RUNNER)
            if os.name != "nt":
                self.runner.chmod(0o755)
        else:
            (bindir / "pomo").symlink_to(ROOT / "cli" / "pomo")
            (bindir / "pw-play").write_text(f'#!/bin/sh\necho "$@" >> "{self.played}"\n')
            (bindir / "pw-play").chmod(0o755)
            real_shell = shutil.which("omarchy-shell") or "false"
            (bindir / "omarchy-shell").write_text('#!/bin/sh\n[ "$1 $2" = "notifications isDnd" ] && { echo off; exit 0; }\n'
                                                  f'exec "{real_shell}" "$@"\n')
            (bindir / "omarchy-shell").chmod(0o755)
            (bindir / "opencode").write_text(PLAN_STUB)
            (bindir / "opencode").chmod(0o755)
            (bindir / "hyprctl").write_text(f'#!/bin/sh\nexec python3 "{ROOT}/tests/fake_hyprctl.py" "$@"\n')
            (bindir / "hyprctl").chmod(0o755)
            self.runner.write_text(f"""#!/bin/bash
echo "$(date +%s.%N) start $1 $3" >> "{self.calls}"
if [ "$1" = projects ]; then
  [ -e "{self.stub}/slow-fetch" ] && sleep 2
  "{ROOT}/agent/longhand-agent" "$@"; rc=$?
  echo "$(date +%s.%N) end $1" >> "{self.calls}"
  exit $rc
fi
[ "$1" = next ] && [ -e "{self.stub}/slow-next" ] && {{ s=$(cat "{self.stub}/slow-next"); sleep "${{s:-2}}"; }}
case "$1" in
  accept|projects|project|project-page|sections|next|dated|tasks|box|timetable|plan|proposals|proposal|talk|thread|rate|notebook|autonomy|day|search|horizon|note|export|checkin|conversation|find|shelf) exec "{ROOT}/agent/longhand-agent" "$@" ;;
  # The notes' folder looked at and changed (moved_vault_pass); the rest
  # of setup (detect: the machine's own vaults and programs) stays out.
  setup) case "$2" in check|vault|complete) exec "{ROOT}/agent/longhand-agent" "$@" ;;
    login) sleep 30; exit 1 ;; esac ;;          # a sign-in waiting on the browser, never a real one
  run) sleep 2; exec python3 "{runstub}" "{self.vault}/agents/longhand/daily" "$@" ;;
  chat) sleep 2; exec python3 "{chatstub}" "{self.vault}/agents/longhand/daily" "$@" ;;
esac
""")
            self.runner.chmod(0o755)

        self.cfg_file = cfg / "longhand" / "config.json"
        (cfg / "longhand" / "config.json").write_text(json.dumps({
            "vault": self.vault.as_posix(), "daily": {"dir": "Daily", "format": "YYYY.MM.DD"}, "horizon": "2000-01-01",
            # The stub by its path, not its name: on Windows a name is looked
            # up with PATHEXT (the agent's `_program_cmd`), which passes over the
            # stub (no extension) for an opencode installed on the machine.
            "opencode": (bindir / "opencode").as_posix(),
            "runner": self.runner.as_posix(), "check": (ROOT / "cli" / "longhand-check").as_posix(),
            "read": (ROOT / "cli" / "longhand-read").as_posix(), "weekStart": "monday",
            # This checkout's `longhand`, not the one an install linked
            # (tools/updates.py: the version the page says is this one's).
            # On Linux the host runs it as written, and longhand_host.py is
            # no program there (no #!, no x bit): cli/longhand, as on Omarchy.
            "longhand": (ROOT / ("windows/longhand_host.py" if self.qt and (os.name == "nt" or sys.platform == "darwin")
                                 else "cli/longhand")).as_posix(),
            "inbox": (self.tmp / "Downloads").as_posix(),
            # No Zotero but the test's own (2026-12-07: on a machine with
            # Zotero running, the real library filled the @ list): a dead
            # local API and an empty data folder, unless a pass gives one.
            "zotero": {"url": "http://127.0.0.1:9/api", "dir": (self.tmp / "no-zotero").as_posix()},
            "export": {"author": "A. Student", "dir": (self.tmp / "Downloads").as_posix()}}))
        (self.tmp / "Downloads").mkdir()
        # Hyprland, played over a throwaway hypr folder: the keys sheet's
        # writes, reloads and submap never reach the real one.
        self.hypr = cfg / "hypr"
        self.hypr.mkdir()
        (self.hypr / "bindings.lua").write_text(BINDINGS)
        extra_path = [str(bindir)]
        if os.name == "nt" or sys.platform == "darwin":
            extra_path.append(str(pathlib.Path(sys.executable).parent))
        self.env = dict(os.environ, XDG_CONFIG_HOME=cfg.as_posix(), XDG_STATE_HOME=self.state.as_posix(),
                        STUB_DIR=str(self.stub),
                        PATH=os.pathsep.join(extra_path + [os.environ["PATH"]]), FAKE_HYPR_DIR=str(self.hypr),
                        FAKE_HYPR_REAL=shutil.which("hyprctl") or "")
        self.env.pop("LONGHAND_SILENT", None)
        # doi.org (agent/pdfkeys.py looks up a vault PDF's DOI as it opens):
        # never the real one from a test; a pass that wants one serves it.
        self.env.setdefault("LONGHAND_DOI_URL", "http://127.0.0.1:9/doi")
        # The PDF engines (agent/engines.py): the person's own when they are
        # fetched, read where they are; else none, and never fetched from a
        # test (the page says so instead of writing).
        if engines.path("typst") and engines.path("pandoc"):
            self.env["LONGHAND_ENGINES"] = str(engines.home())
        else:
            self.env["LONGHAND_ENGINES"] = str(self.tmp / "engines")
            self.env["LONGHAND_NO_FETCH"] = "1"
        # GitHub's newest release, played by a file (tools/updates.py,
        # LONGHAND_UPDATES_URL): the page's daily look never reaches the
        # network from a test. An old one: no line under the date unless a
        # check writes a newer one here.
        self.release = self.tmp / "release.json"
        self.release.write_text(json.dumps({"tag_name": "v0.0.1", "html_url": "https://example.invalid/r", "body": ""}))
        self.env["LONGHAND_UPDATES_URL"] = self.release.as_uri()
        self.env["LONGHAND_INSTALLED"] = INSTALLED    # not the checkout's tags, which CI's has none of
        # A release's archive, got ready in the background (2026-12-09,
        # tools/upkeep.py prepare): from the test's own folder, never GitHub.
        self.env["LONGHAND_ARCHIVE_URL"] = (self.tmp / "archives").as_uri() + "/{tag}.{ext}"
        # Every deadline the check cancels, and why (cli/longhand-check,
        # `trace`): said in the failures that come from a line lost.
        self.cancels = self.tmp / "cancels.log"
        self.env["LONGHAND_CHECK_LOG"] = str(self.cancels)
        if fake_home or self.qt:
            # A home of its own, holding a theme palette, so a theme switch can
            # be replayed without touching the real one (and on Qt host without
            # an Omarchy install, a synthetic palette provides every role).
            self.home = self.tmp / "home"
            self.theme = self.home / ".local" / "state" / "omarchy" / "current" / "theme"
            self.theme.mkdir(parents=True)
            real = pathlib.Path.home() / ".local" / "state" / "omarchy" / "current" / "theme"
            copied = False
            for name in ("colors.toml", "shell.toml"):
                if (real / name).exists():
                    shutil.copy(real / name, self.theme / name)
                    copied = True
            if not copied:
                (self.theme / "colors.toml").write_text(SYNTH_THEME_A)
            if self.qt and not omarchy_colors:
                # As on a Mac or Windows: no Omarchy colors.toml, the page
                # drawn in the theme Settings picks (themes/README.md).
                for name in ("colors.toml", "shell.toml"):
                    (self.theme / name).unlink(missing_ok=True)
            self.env["HOME"] = self.home.as_posix()
            if os.name == "nt":
                self.env["USERPROFILE"] = str(self.home)     # what Path.home() and Qt read there
        if not configured:
            self.first_run_home()
        self._log = open(os.environ["PAGE_LOG"], "w") if os.environ.get("PAGE_LOG") else None
        log = self._log if self._log is not None else subprocess.DEVNULL
        if self.qt:
            self.env["LONGHAND_PLAY_LOG"] = str(self.played)
            if not os.environ.get("PAGE_SHOW"):
                self.env["QT_QPA_PLATFORM"] = "offscreen"
                # Offscreen Qt on Windows finds no fonts and draws every glyph
                # as a box of one width, so the measure (80 characters) is
                # off; given Windows' own folder it lays text out as on screen.
                if os.name == "nt" and not self.env.get("QT_QPA_FONTDIR"):
                    self.env["QT_QPA_FONTDIR"] = str(pathlib.Path(os.environ.get("WINDIR", "C:/Windows")) / "Fonts")
            # Qt's warnings on stderr, for PAGE_LOG: on Windows it sends them
            # to the debugger instead when no console is attached.
            self.env["QT_FORCE_STDERR_LOGGING"] = "1"
            if os.name == "nt":
                py_path = [str(ROOT / "tests" / "windows"), str(ROOT / "windows" / "pyshim")]
                old_pp = self.env.get("PYTHONPATH", "")
                self.env["PYTHONPATH"] = os.pathsep.join(py_path + ([old_pp] if old_pp else []))
                self.env["PYTHONUTF8"] = "1"
                self.env["PYTHONIOENCODING"] = "utf-8"
            self.proc = subprocess.Popen(
                [sys.executable, str(ROOT / "tests" / "page" / "qt_host.py"), str(self.shell), "701", "850"],
                env=self.env, stdout=log, stderr=log)
            port_file = self.shell / ".qt-ipc-port"
            # A ceiling, not a wait: on Windows the suite starts this beside
            # 84 other files on two cores, and Qt and the page took more than
            # 15 s to load once (2026-11-26). A host that starts is not slowed.
            end = time.time() + (45 if os.name == "nt" else 15)
            while time.time() < end and not port_file.is_file():
                if self.proc.poll() is not None:
                    raise PageFrozen(f"qt_host exited early ({self.proc.returncode})")
                time.sleep(0.05)
            if not port_file.is_file():
                raise PageFrozen("qt_host never wrote its IPC port")
            port = int(port_file.read_text().strip())
            self._sock = socket.create_connection(("127.0.0.1", port), timeout=CALL_TIMEOUT)
            self._sock.settimeout(CALL_TIMEOUT)
            self._sock_f = self._sock.makefile("r", encoding="utf-8")
            self.wait(lambda: self.call("state").startswith("{"), 10)
            # Push the synthetic/copied colors.toml into Commons.Color so
            # ThemeColors and the shell palette agree from the start.
            if (self.theme / "colors.toml").is_file():
                import base64
                c64 = base64.b64encode((self.theme / "colors.toml").read_bytes()).decode()
                s64 = base64.b64encode((self.theme / "shell.toml").read_bytes()).decode() if (self.theme / "shell.toml").is_file() else ""
                self.call("applyTheme", c64, s64)
        else:
            subprocess.run(["hyprctl", "eval", 'hl.window_rule({ match = { title = "^Page scratch$" }, no_initial_focus = true })'],
                           capture_output=True)
            # A known size, whatever else is open on the workspace (tiled into a
            # full one, the window can be a few pixels wide).
            subprocess.run(["hyprctl", "eval", 'hl.window_rule({ match = { title = "^Page scratch$" }, float = true, size = { 701, 850 } })'],
                           capture_output=True)
            # PAGE_LOG=file keeps what the page says (its QML warnings), to read
            # when a run goes wrong.
            self.proc = subprocess.Popen(["quickshell", "-p", str(self.shell)], env=self.env, stdout=log, stderr=log)
            self.wait(lambda: self.call("state").startswith("{"), 10)

    def first_run_home(self) -> None:
        """No config, and in the page's own home: one Obsidian vault, its
        daily notes at its top (Obsidian's default), listed where Obsidian
        lists vaults on this system; the runner where tools/install links it
        (on Windows and macOS the host finds it by name)."""
        self.cfg_file.unlink()
        self.notes = self.tmp / "Notes"
        (self.notes / ".obsidian").mkdir(parents=True)
        if os.name == "nt":
            self.env["APPDATA"] = str(self.home / "AppData" / "Roaming")
            reg = self.home / "AppData" / "Roaming" / "obsidian"
        elif sys.platform == "darwin":
            reg = self.home / "Library" / "Application Support" / "obsidian"
        else:
            reg = pathlib.Path(self.env["XDG_CONFIG_HOME"]) / "obsidian"
        reg.mkdir(parents=True)
        (reg / "obsidian.json").write_text(json.dumps({"vaults": {"a1": {"path": str(self.notes), "ts": 1, "open": True}}}))
        if os.name != "nt" and sys.platform != "darwin":
            (self.home / ".local" / "bin").mkdir(parents=True, exist_ok=True)
            (self.home / ".local" / "bin" / "longhand-agent").symlink_to(ROOT / "agent" / "longhand-agent")
        # opencode, the one model program sure to be found on every system
        # (the stub, first on the PATH, whatever is installed here), chosen
        # later from Settings. Signed in to one provider, with no model of
        # its own: as after `opencode auth login`, the sheet asks which of
        # its models (2026-11-29); `opencode models` lists two providers'.
        # (Windows finds a program by its extension; the stub has none.)
        if os.name == "nt":
            (self.tmp / "bin" / "opencode.cmd").write_text(f'@"{sys.executable}" "{self.tmp / "bin" / "opencode"}" %*\r\n')
        oc = pathlib.Path(self.env["XDG_CONFIG_HOME"]) / "opencode"
        oc.mkdir(parents=True, exist_ok=True)
        (oc / "opencode.json").write_text(json.dumps({"$schema": "https://opencode.ai/config.json"}, indent=2))
        self.env["XDG_DATA_HOME"] = (self.tmp / "data").as_posix()     # never the real one's auth.json
        (self.tmp / "data" / "opencode").mkdir(parents=True)
        (self.tmp / "data" / "opencode" / "auth.json").write_text(json.dumps({"prov": {"type": "api", "key": "k"}}))
        (self.stub / "models.txt").write_text("other/x-1\nprov/m-1\nprov/m-2\nother/x-2\n")
        # Folders for Tab to complete in the typed path.
        for name in ("Alpha", "Alphabet", "Beta"):
            (self.tmp / "Folders" / name).mkdir(parents=True)
        # On Omarchy nothing opens the page from anywhere yet, so the sheet
        # asks about Hyprland's keys after the config; one line of the six
        # is the person's own, to be commented out, not lost.
        if os.name != "nt" and sys.platform != "darwin":
            (self.hypr / "bindings.lua").write_text("\n".join(BINDINGS.splitlines()[:2]) + "\n")

    def call(self, fn, *args):
        # A bool as QML spells it: Quickshell's IPC reads "true" and "false",
        # and Python's True came to it as "True", false (2026-12-05: the
        # update card's "Updating to…" check failed on Omarchy only).
        args = tuple(("true" if a else "false") if isinstance(a, bool) else a for a in args)
        if self.qt and MAC_KEYS and (fn.endswith("Key") or fn.startswith("key")):
            args = mac_keys(fn, args)
        if self.qt:
            try:
                req = json.dumps({"fn": fn, "args": [str(a) for a in args]}) + "\n"
                try:
                    self._sock.sendall(req.encode("utf-8"))
                    line = self._sock_f.readline()
                except (ConnectionResetError, ConnectionAbortedError, BrokenPipeError):
                    line = ""            # Windows: the host gone resets the socket
                if not line:
                    raise PageFrozen(f"qt_host closed IPC during {fn}{self.host_end()}")
                resp = json.loads(line)
                if not resp.get("ok"):
                    return ""
                today_file = self.daily / f"{TODAY}.md"
                try:
                    st = today_file.stat()
                    self._after_call_stat = (st.st_mtime_ns, st.st_size)
                except OSError:
                    self._after_call_stat = None
                return str(resp.get("out", ""))
            except (socket.timeout, TimeoutError):
                raise PageFrozen(f"the page stopped answering ({fn} {' '.join(map(str, args))}, {CALL_TIMEOUT}s)") from None
        try:
            r = subprocess.run(["quickshell", "ipc", "-p", str(self.shell), "call", "page", fn, *map(str, args)],
                               capture_output=True, text=True, env=self.env, timeout=CALL_TIMEOUT)
        except subprocess.TimeoutExpired:
            # Not asked again: a frozen page may still act on it once it
            # wakes, and a key would then be pressed twice.
            off = desktop.screens_off()
            raise PageFrozen(f"the page stopped answering ({fn} {' '.join(map(str, args))}, {CALL_TIMEOUT}s)"
                             + (f": the screen is off ({', '.join(off)}), so it gets no frames" if off else "")) from None
        out = r.stdout
        return out[:-1] if out.endswith("\n") else out   # only IPC's own newline: a note may start with one

    def host_end(self) -> str:
        """How the qt host ended, and the last of what it said (PAGE_LOG),
        for the job's own log: a host that dies on one runner only is read
        there, not guessed at (2026-12-05: it died opening the dashboard on
        macOS and Windows CI, now and then)."""
        try:
            code = self.proc.wait(5)
        except subprocess.TimeoutExpired:
            code = None
        said = ""
        if self._log:
            try:
                self._log.flush()
                lines = pathlib.Path(self._log.name).read_text(encoding="utf-8", errors="replace").splitlines()
                said = "\n".join("    " + l for l in lines[-40:])
            except OSError:
                pass
        return f" (exit {code})" + (f"; the host's last words:\n{said}\n" if said else "")

    def settled(self, read, still=0.4):
        """True when `read()` gives the same answer, not empty, over `still`
        seconds: something animating or being laid out has come to rest."""
        first = read()
        if not first:
            return False
        end = time.time() + still
        while time.time() < end:
            time.sleep(0.1)
            if read() != first:
                return False
        return True

    def wait(self, cond, timeout=6.0):
        # Process creation on Windows is slower than Linux fork(), so give
        # conditions a little more headroom without changing Linux timeouts.
        end = time.time() + (timeout * 2.0 if os.name == "nt" else timeout)
        while time.time() < end:
            try:
                if cond():
                    return True
            # TypeError: not asked yet (null); FileNotFoundError: a file the
            # page has not written yet (2026-11-26, Windows CI).
            except (ValueError, KeyError, IndexError, TypeError, json.JSONDecodeError, FileNotFoundError):
                pass
            time.sleep(0.15)
        return False

    def pomo(self, *args):
        cmd = [sys.executable, str(ROOT / "cli" / "pomo.py"), "deadline", *args] if (os.name == "nt" or sys.platform == "darwin") else ["pomo", "deadline", *args]
        return subprocess.run(cmd, capture_output=True, text=True, env=self.env).stdout

    def check(self):
        """The check, as the popup runs it after a change."""
        cmd = [sys.executable, str(ROOT / "cli" / "longhand-check"), "--quiet"]
        return subprocess.run(cmd, capture_output=True, text=True, env=self.env)

    def deadline(self, i):
        for line in (self.store.read_text().splitlines() if self.store.exists() else []):
            f = line.split("\t")
            if int(f[0]) == i:
                return {"title": f[2], "status": f[3], "grade": f[5] if len(f) > 5 else "",
                        "project": f[6] if len(f) > 6 else "", "link": f[7] if len(f) > 7 else ""}
        return None

    def note(self, stem=TODAY):
        p = self.daily / f"{stem}.md"
        return p.read_text() if p.exists() else ""

    def lines(self):
        return self.call("text").split("\n")

    def line_of(self, needle):
        return next(i for i, l in enumerate(self.lines()) if needle in l)

    def offset_of_line(self, i):
        return sum(len(l) + 1 for l in self.lines()[:i])

    def open_fresh(self, payload='{"shape":"alongside"}'):
        if self.qt:
            # Fast TCP IPC can reach write_text() + open_fresh() before a 300ms
            # saveTimer from the previous test fires; if the test just wrote a
            # fresh fixture to TODAY.md after the last IPC call, keep it from
            # being overwritten by closeAll() -> flush().
            today_file = self.daily / f"{TODAY}.md"
            try:
                st = today_file.stat()
                cur_stat = (st.st_mtime_ns, st.st_size)
            except OSError:
                cur_stat = None
            fixture = today_file.read_bytes() if (cur_stat is not None and cur_stat != self._after_call_stat) else None
            self.call("closeAll")
            if fixture is not None:
                # Put back once the page's last save has landed: on GitHub's
                # Windows machine a save from the edits before landed after
                # a fixed 50 ms, over the note put back (2026-11-25).
                self.wait(lambda: self.call("noteSaving") == "false", 5)
                today_file.write_bytes(fixture)
        else:
            self.call("closeAll")
        self.call("summon", payload)
        self.wait(lambda: json.loads(self.call("state"))["ready"])
        time.sleep(0.5)

    def resize(self, w, h):
        if self.qt:
            self.call("__resize", w, h)
        else:
            subprocess.run(["hyprctl", "eval",
                            f'hl.window_rule({{ match = {{ title = "^Page scratch$" }}, float = true, size = {{ {w}, {h} }} }})'],
                           capture_output=True)
        self.open_fresh()
        self.wait(lambda: abs(json.loads(self.call("sides"))["width"] - w) < 20, 4)

    def close(self):
        if self.qt and self._sock is not None:
            try:
                self.call("__quit")
            except Exception:  # noqa: BLE001
                pass
            try:
                self._sock_f.close()
                self._sock.close()
            except OSError:
                pass
        self.proc.terminate()
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()
        if getattr(self, "_log", None) is not None:
            self._log.close()
        if os.environ.get("PAGE_KEEP"):            # the vault, state and logs, to read after a failure
            print(f"     (kept {self.tmp})")
        else:
            shutil.rmtree(self.tmp, ignore_errors=True)


def header(stem):
    return f"[[agents/longhand/daily/{stem}|agent]]\n\n"


def contrast(a: str, b: str) -> float:
    """WCAG contrast between two "#rrggbb" colours, as ThemeColors.qml
    measures it."""
    def lum(c):
        def ch(x):
            x /= 255.0
            return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4
        h = c.lstrip("#")[-6:]
        r, g, bl = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(bl)
    la, lb = lum(a), lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def delta_e(a: str, b: str) -> float:
    """How far apart two colours look (CIE76), the way ThemeColors.qml
    measures it — contrast says nothing about this."""
    def lab(c):
        def lin(x):
            x /= 255.0
            return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
        def f(t):
            return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
        h = c.lstrip("#")[-6:]
        r, g, bl = (lin(int(h[i:i + 2], 16)) for i in (0, 2, 4))
        x = f((0.4124 * r + 0.3576 * g + 0.1805 * bl) / 0.95047)
        y = f(0.2126 * r + 0.7152 * g + 0.0722 * bl)
        z = f((0.0193 * r + 0.1192 * g + 0.9505 * bl) / 1.08883)
        return (116 * y - 16, 500 * (x - y), 200 * (y - z))
    p, q = lab(a), lab(b)
    return sum((p[i] - q[i]) ** 2 for i in range(3)) ** 0.5


def first_run() -> None:
    """No config yet (2026-11-29): the page asks where the notes are and
    which model answers, by keys alone, writes the config, and opens today's
    note. Obsidian's vault is offered first; its daily notes at its top are
    not Longhand's, so it says so and asks about Obsidian's setting.
    Another folder's path is completed by Tab. Then "not now" undone from
    Settings → The agent: the model alone changed in config.json, a copy
    kept, and the agent's folders and daily template made."""
    p = Page(configured=False)
    try:
        st = lambda: json.loads(p.call("setupState"))  # noqa: E731
        enter, down, up, esc, tab = 0x01000004, 0x01000015, 0x01000013, 0x01000000, 0x01000001
        p.call("summon", "{}")
        check(p.wait(lambda: st()["visible"] and st()["found"], 15), f"no config: the setup sheet, with what it found ({st()})")
        s = st()
        check(s["step"] == "notes" and s["titles"][0] == "Your Obsidian vault “Notes”" and "A new notes folder" in s["titles"],
              f"…Obsidian's vault first, a new folder offered too ({s['titles']})")
        # The home said as ~ (2026-11-29, the sheet looked at), and where
        # this run is, of the steps it shows: the vault picked asks about
        # Obsidian's daily notes, so three or four of them.
        new = s["details"][s["titles"].index("A new notes folder")]
        check(new.startswith("~") and not new.startswith(str(p.tmp)), f"…the new folder's path from ~ ({new!r})")
        check(s["mark"] in ("1 of 3", "1 of 4"), f"…the step said beside the question, of the steps this run shows ({s['mark']!r})")
        # Only the window's keys reach the page meanwhile (2026-11-29):
        # Ctrl+, opened Settings over a page with no notes.
        check(p.call("setupPageKey", 0x2c, 0x04000000) == "false" and p.call("settingsOpen") == "false" and st()["visible"],
              "…Ctrl+, opens no settings over it")
        # The buttons (2026-11-29, the buttons pass): none on the first
        # question, which has no way back and cannot be skipped.
        btn = lambda sheet="setup": {b["name"]: b for b in json.loads(p.call("setupButtons", sheet))}  # noqa: E731
        click = lambda name, sheet="setup": p.call("setupClick", sheet, name) == "true"  # noqa: E731
        check(btn() == {}, f"…no buttons on the first question: no Back, no Skip ({btn()})")
        p.call("setupKey", up)                          # from the first, up is the last: another folder
        p.call("setupKey", enter)
        check(st()["step"] == "path", f"…another folder: its path asked for ({st()['step']})")
        b = btn()
        check(set(b) == {"back", "continue"} and b["back"]["key"] == "Esc" and b["continue"]["key"] == "Enter"
              and not b["continue"]["on"], f"…Back (Esc) and Continue (Enter), Continue quiet with nothing typed ({b})")
        want = ["Choose it in " + ("Explorer…" if os.name == "nt" else "Finder…")] if os.name == "nt" or sys.platform == "darwin" else []
        check(st()["titles"] == want, f"…the system's folder picker beside it where there is one ({st()['titles']})")
        folders = (p.tmp / "Folders").as_posix()
        path = lambda: json.loads(p.call("setupPath"))  # noqa: E731
        p.call("setupType", folders + "/Al")
        p.call("setupPathKey", tab)
        check(p.wait(lambda: path()["text"] == folders + "/Alpha", 10) and path()["matches"] == ["Alpha", "Alphabet"],
              f"…Tab: as far as the folders agree, and their names ({path()})")
        p.call("setupType", folders + "/B")
        p.call("setupPathKey", tab)
        check(p.wait(lambda: path()["text"] == folders + "/Beta/", 10) and path()["matches"] == [],
              f"…one folder: the whole of it ({path()})")
        # Enter looks at the path first: not there, it is offered to be
        # made, and nothing is made unasked (2026-11-29).
        typed = p.tmp / "Typed" / "Notes"
        p.call("setupTypePath", str(typed))
        check(p.wait(lambda: st()["step"] == "missing", 15) and st()["titles"] == ["Make the folder"] and not typed.exists(),
              f"…a path with no folder: offered to be made, nothing made yet ({st()})")
        s = st()
        check(typed.as_posix() in s["explain"].replace("\\", "/") and not any(typed.name in d for d in s["details"]),
              f"…the path said once ({s['explain']!r}, {s['details']})")
        check(set(btn()) == {"back"}, f"…and Back, where \"another folder\" was a row ({btn()})")
        p.call("setupKey", esc)
        check(st()["step"] == "path", f"…Esc: back to the path ({st()['step']})")
        # Continue clicked is Enter: the path looked at, the same answer.
        check(click("continue") and p.wait(lambda: st()["step"] == "missing", 15), f"…Continue clicked: looked at, as Enter ({st()['step']})")
        check(click("back") and st()["step"] == "path" and p.wait(lambda: p.call("setupFocus", "setup") == "path", 3),
              f"…Back clicked: the path again, the keys in it ({st()['step']}, {p.call('setupFocus', 'setup')})")
        p.call("setupPathKey", esc)
        check(st()["step"] == "notes" and st()["pick"] == 0, f"…Esc: back to where the notes are ({st()})")
        p.call("setupKey", enter)
        check(st()["step"] == "daily", f"…daily notes at the vault's top: asked about Obsidian's setting ({st()})")
        # Back clicked, as Esc: where the notes are, the keys on the list.
        check(set(btn()) == {"back"} and click("back") and st()["step"] == "notes" and p.call("setupFocus", "setup") == "list",
              f"…Back clicked: where the notes are again, the keys on the list ({st()['step']}, {p.call('setupFocus', 'setup')})")
        p.call("setupKey", enter)
        # Obsidian left as it is first, picked: another program's settings
        # change only when asked (2026-11-29).
        s = st()
        check(s["question"] == "Where should the daily notes go?" and s["titles"][0] == "Leave Obsidian as it is" and s["pick"] == 0
              and "Daily/" in s["explain"], f"…asked where they go, Obsidian left as it is picked ({s})")
        p.call("setupKey", enter)                       # leave Obsidian as it is
        s = st()
        # Not now is a button, with its key, no longer the list's last row.
        b = btn()
        check(s["step"] == "agent" and "Not now" not in s["titles"] and set(b) == {"back", "skip"}
              and b["skip"]["label"] == "Not now" and b["skip"]["key"] == "S", f"…then the model, with Back and Not now (S) ({s['titles']}, {b})")
        # An error's buttons: Back (as Esc) to the step it came from; Try
        # again is Enter's (Settings' model, below).
        p.call("setupFail", "setup", "a test", "agent")
        check(set(btn()) == {"back", "retry"} and btn()["retry"]["key"] == "Enter" and click("back") and st()["step"] == "agent",
              f"…an error: Back and Try again; Back clicked, the model's question again ({st()['step']})")
        s = st()
        # It starts on a program ready to answer, never on one whose Enter
        # opens a sign-in (2026-11-29).
        check(not s["details"][s["pick"]].startswith("not signed in"), f"…picked: one signed in ({s['titles'][s['pick']]}: {s['details'][s['pick']]})")
        check("today's note (not its private parts)" in s["explain"], f"…what is sent, said ({s['explain']!r})")
        # A program not installed is named with the line that installs it
        # here (2026-11-29); opencode, found, is not. Claude Code and Codex
        # may be on the machine that runs this, so only their lines are held.
        lines = {"Claude Code": "irm https://claude.ai/install.ps1 | iex" if os.name == "nt" else "curl -fsSL https://claude.ai/install.sh | bash",
                 "Codex": "npm install -g @openai/codex"}
        check(not any(m.startswith("opencode") for m in s["missing"])
              and all(m.split("   ")[1] == lines.get(m.split("   ")[0]) for m in s["missing"]),
              f"…a model program not installed: the line that installs it ({s['missing']})")
        oc = next((d for t, d in zip(s["titles"], s["details"]) if t.startswith("opencode")), "")
        check(oc == "signed in; Enter picks which model", f"…opencode signed in, naming no model of its own: one to pick ({oc!r})")
        # Each line to install one is picked as a row is; C copies it.
        if s["missing"]:
            at = next(i for i, t in enumerate(s["titles"]) if t == s["missing"][0].split("   ")[0] and s["details"][i] == s["missing"][0].split("   ")[1])
            for _ in range(len(s["titles"])):
                if st()["pick"] == at:
                    break
                p.call("setupKey", down)
            p.call("setupKey", 0x43)                    # C
            check(st()["copied"] == s["missing"][0].split("   ")[1], f"…C on an install line copies it ({st()['copied']!r})")
        # Not now, clicked, as a hand on a Mac takes it.
        check(click("skip"), "…Not now clicked")
        check(p.wait(lambda: p.cfg_file.is_file(), 15), "…and the config written")
        cfg = json.loads(p.cfg_file.read_text()) if p.cfg_file.is_file() else {}
        check(cfg.get("vault") == p.notes.resolve().as_posix() and cfg.get("daily", {}).get("dir") == "Daily"
              and cfg.get("model") == "none" and not (p.notes / ".obsidian" / "daily-notes.json").exists(),
              f"…the vault, Daily/, no model, Obsidian's settings untouched ({cfg})")
        omarchy = os.name != "nt" and sys.platform != "darwin"
        if omarchy:
            # Then, on Omarchy, the keys that open it from anywhere
            # (2026-11-29, the first five minutes): kept by Enter, through
            # hyprkeys.py adopt, as the keys sheet's last row keeps them.
            check(p.wait(lambda: st()["step"] == "keys", 15) and st()["visible"],
                  f"…then, nothing opening the page from anywhere yet, Hyprland's keys asked about ({st()['step']})")
            s = st()
            check(s["question"] == "Open Longhand from anywhere with Alt+Super+=?" and s["titles"] == ["Use these keys"]
                  and "Alt+Super+\\" in s["details"][0] and "longhand.lua" in s["details"][0] and "(Ctrl+/) adds them any time" in s["explain"],
                  f"…the page's key asked about, the window's and the file in its row, or later from the keys sheet ({s})")
            b = btn()
            check(set(b) == {"skip"} and b["skip"]["label"] == "Not now" and b["skip"]["key"] == "Esc",
                  f"…Not now (Esc) its one button: the config is written, nothing to go back to ({b})")
            check("commented out, not deleted" in s["details"][0], f"…the person's own line for one of them said to be kept ({s['details'][0]!r})")
            check(s["mark"] == "4 of 4", f"…the last of the four steps this run showed ({s['mark']!r})")
            # The config is written by now: still the sheet's moment, so no
            # door in the header around it, and Ctrl held shows nothing over
            # it (2026-12-09).
            p.call("ctrlHold", "true")
            check(p.call("inSetup") == "true" and p.call("ctrlShown") == "false",
                  f"…the header's doors and the held Ctrl's keys wait for the sheet ({p.call('inSetup')}, {p.call('ctrlShown')})")
            p.call("setupKey", enter)
            ours, binds = p.hypr / "longhand.lua", p.hypr / "bindings.lua"
            check(p.wait(lambda: ours.is_file() and 'o.bind("SUPER + ALT + equal", "Page (today\'s note)"' in ours.read_text(), 15)
                  and 'o.bind("SUPER + ALT + backslash", "Page alongside"' in ours.read_text(),
                  "…Enter: the page's keys written into longhand.lua")
            # Hyprland is reloaded just after longhand.lua is written: waited
            # for, not read at once (it was there a moment late on Ubuntu's
            # CI, 2026-11-29).
            calls = p.hypr / "calls"
            reloaded = p.wait(lambda: calls.is_file() and "reload config-only" in calls.read_text(), 15)
            b = binds.read_text()
            check("hypr.longhand" in b and '-- o.bind("SUPER + ALT + P"' in b and "Todoist" in b and reloaded,
                  f"…bindings.lua loads it, the person's own line commented out, the rest kept, Hyprland reloaded ({b!r})")
        check(p.wait(lambda: json.loads(p.call("state"))["ready"] and not st()["visible"], 15),
              "…and today's note is open, ready to write")
        check(not (p.notes / "agents").exists(), "…with no model, nothing of the agent's in the vault")
        # The empty first note says what to do, faintly, until the first
        # key: with no model, nothing of asking the agent.
        wl = lambda: json.loads(p.call("welcome"))  # noqa: E731
        page_json = p.state / "longhand" / "page.json"
        check(p.wait(lambda: wl()["shown"], 10) and wl()["lines"][0].startswith("Write anything")
              and "The agent is off; Settings → The agent → Model turns it on." in wl()["lines"]
              and not any("asks the agent" in line or "Asking sends" in line for line in wl()["lines"]),
              f"…the empty note's welcome: the agent off, and where it is turned on ({wl()})")
        # Hold Ctrl's keys said there, not in the status line, where the
        # window cut it off (2026-11-29).
        check(any(line.endswith("lists them all.") and line.startswith("Hold ") for line in wl()["lines"])
              and "hold" not in p.call("hint").lower(), f"…the held Ctrl's keys in it, not in the status line ({wl()['lines']}, {p.call('hint')!r})")
        if omarchy:
            check(p.wait(lambda: any("Alt+Super+= opens Longhand from anywhere" in line for line in wl()["lines"]), 10),
                  f"…naming the key just kept ({wl()['lines']})")
        if os.name == "nt":
            check(any("under its ^ arrow" in line for line in wl()["lines"]), f"…and where Windows' tray hides the icons ({wl()['lines']})")
        check(p.wait(lambda: '"welcome":true' in page_json.read_text(), 5), "…kept in page.json, for a restart before anything is typed")
        p.call("type", "x")
        check(p.wait(lambda: not wl()["shown"] and not wl()["armed"] and '"welcome"' not in page_json.read_text(), 5),
              f"…gone with the first key, and for good ({wl()})")

        ms = lambda: json.loads(p.call("modelState"))  # noqa: E731
        p.call("settings")
        p.call("settingsPick", "model")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ms()["visible"] and ms()["found"], 15) and ms()["view"] == "model",
              f"Settings → the model: the model question again ({ms()})")
        s = ms()
        # "No model" is the last choice; programs not installed (CI's
        # machines have neither Claude Code nor Codex) are listed after it,
        # as lines to install them with.
        nm = s["titles"].index("No model") if "No model" in s["titles"] else -1
        check(s["step"] == "agent" and nm >= 0 and s["current"][nm] and s["pick"] == nm,
              f"…no model picked, as it is now ({s})")
        # From Settings "No model" is a row, an answer: no Not now, and S
        # is nothing; Back goes back to Settings, as Esc does.
        b = btn("model")
        check(set(b) == {"back"} and p.call("modelKey", 0x53) == "false" and ms()["step"] == "agent",
              f"…from Settings: Back only, S nothing ({b})")
        check(click("back", "model") and p.wait(lambda: ms()["view"] == "main", 5), f"…Back clicked: Settings again ({ms()['view']})")
        p.call("settingsPick", "model")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ms()["visible"] and ms()["found"] and ms()["step"] == "agent", 15), f"…and the model question again ({ms()})")
        # Left by the crumb mid sign-in: the sign-in stops, as Esc stops it
        # (it went on with no sheet to say so, 2026-12-09).
        p.call("modelSignIn", "claude")
        check(p.wait(lambda: ms()["signing"] == "claude" and p.call("modelSigning") == "true", 5), f"(a sign-in waiting on the browser: {ms()['signing']!r})")
        p.call("modelLeave")
        check(p.wait(lambda: ms()["view"] == "main", 5) and p.wait(lambda: ms()["signing"] == "" and p.call("modelSigning") == "false", 5),
              f"…left by the crumb mid sign-in: the sign-in stopped ({ms()['view']}, {ms()['signing']!r})")
        p.call("settingsPick", "model")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ms()["visible"] and ms()["found"] and ms()["step"] == "agent", 15), f"…and the model question again ({ms()})")
        # An error's Try again clicked runs the step's command again, as
        # Enter does: `setup model` with the model it had (none, as it is).
        p.call("setupFail", "model", "a test", "agent")
        b = btn("model")
        check(set(b) == {"back", "retry"} and click("retry", "model") and p.wait(lambda: ms()["view"] == "main", 15)
              and json.loads(p.cfg_file.read_text()).get("model") == "none",
              f"…an error's Try again clicked: `setup model` again, back in Settings ({b}, {ms()['view']})")
        cfg = json.loads(p.cfg_file.read_text())
        p.call("settingsPick", "model")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ms()["visible"] and ms()["found"] and ms()["step"] == "agent", 15), f"…the model question once more ({ms()})")
        s = ms()
        check(any(t.startswith("opencode") for t in s["titles"]), f"…opencode offered ({s['titles']})")

        # To opencode's row by the arrows, its place read afresh each step
        # and each step waited for: the rows can still move as the programs
        # installed are found, and Enter on the row beside it once started a
        # real Codex sign-in, on a machine that has Codex (2026-12-05).
        def to_opencode() -> bool:
            for _ in range(3 * len(ms()["titles"]) + 3):
                s2 = ms()
                w = next((i for i, t in enumerate(s2["titles"]) if t.startswith("opencode")), -1)
                if w >= 0 and s2["pick"] == w:
                    if p.settled(lambda: json.dumps([ms()["titles"], ms()["pick"]]), 0.5):
                        return True
                    continue
                prev = s2["pick"]
                p.call("modelKey", down if w < 0 or prev < w else up)
                p.wait(lambda: ms()["pick"] != prev, 1)
            return False
        at_opencode = to_opencode()
        check(at_opencode, f"…the arrows reach opencode's row ({ms()['titles']}, {ms()['pick']})")
        before = cfg
        # opencode names no model of its own (2026-11-29): Enter asks which
        # of its models, those of the provider signed in, in its order.
        # Never Enter on another row: that one may sign in for real.
        if at_opencode:
            p.call("modelKey", enter)
        check(ms()["step"] == "models", f"…Enter on opencode: which of its models ({ms()['step']})")
        check(p.wait(lambda: not ms()["looking"], 20) and ms()["titles"] == ["prov/m-1", "prov/m-2"],
              f"…the provider signed in's models, not the other's ({ms()})")
        check(ms()["explain"] == "Signed in to prov · 2 models" and ms()["pick"] == 0, f"…the provider said, the first picked ({ms()['explain']!r})")
        p.call("modelType", "M-2")
        check(ms()["titles"] == ["prov/m-2"] and ms()["pick"] == 0, f"…typing narrows the list, whatever the case ({ms()['titles']})")
        p.call("modelType", "nothing like it")
        check(ms()["titles"] == [] and "No model's name" in ms()["explain"], f"…and says when nothing is left ({ms()['explain']!r})")
        p.call("modelType", "")
        p.call("modelFilterKey", 0x01000011)            # End
        check(ms()["pick"] == 1, f"…End: the last ({ms()['pick']})")
        p.call("modelFilterKey", 0x01000010)            # Home
        check(ms()["pick"] == 0, f"…Home: the first ({ms()['pick']})")
        p.call("modelFilterKey", esc)
        s = ms()
        check(s["step"] == "agent" and s["titles"][s["pick"]].startswith("opencode") and json.loads(p.cfg_file.read_text()).get("model") == "none",
              f"…Esc: back to the model question, opencode's row picked, nothing written ({s['step']}, {s['pick']})")
        on_opencode = lambda: ms()["step"] == "agent" and ms()["titles"][ms()["pick"]].startswith("opencode")  # noqa: E731
        if on_opencode():
            p.call("modelKey", enter)
        check(p.wait(lambda: ms()["step"] == "models" and ms()["titles"] == ["prov/m-1", "prov/m-2"], 20),
              f"…Enter again: its models again ({ms()['titles']})")
        p.call("modelFilterKey", down)
        p.call("modelFilterKey", enter)
        read = lambda: json.loads(p.cfg_file.read_text()) if p.cfg_file.is_file() else {}  # noqa: E731
        check(p.wait(lambda: read().get("model") == "prov/m-2", 15), f"…Enter: the model picked in the config ({read()})")
        cfg = read()
        bak = p.cfg_file.with_name("config.json.bak")
        check(bak.is_file() and json.loads(bak.read_text()) == before, "…config.json as it was kept first")
        check({k: v for k, v in cfg.items() if k not in ("model", "daily")} == {k: v for k, v in before.items() if k not in ("model", "daily", "variant")}
              and cfg["daily"] == dict(before["daily"], template="agents/longhand/templates/daily"),
              f"…nothing else changed but the daily template, there now ({cfg})")
        # `setup model` writes the config, then runs `install`: the config
        # read back can come before the template (Windows CI, beside the
        # other files, 2026-11-29).
        check(p.wait(lambda: (p.notes / "agents" / "longhand" / "templates" / "daily.md").is_file(), 30),
              "…and from no model, the agent's folders and the template made")
        check(p.wait(lambda: ms()["view"] == "main" and "opencode (prov/m-2)" in ms()["said"], 10),
              f"…back in Settings, saying which model answers ({ms()['view']}, {ms()['said']})")
        # Again from Settings: opencode answering now, its model picked in
        # the list; Enter on it changes nothing.
        p.call("settingsPick", "model")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ms()["visible"] and ms()["step"] == "agent" and ms()["current"][ms()["pick"]]
                     and ms()["titles"][ms()["pick"]].startswith("opencode"), 15), f"…the model question again, opencode picked ({ms()})")
        s = ms()
        check("(prov/m-2)" in s["details"][s["pick"]], f"…opencode answering now, its model said ({s['details']})")
        if on_opencode():
            p.call("modelKey", enter)
        check(p.wait(lambda: ms()["step"] == "models" and not ms()["looking"], 20) and ms()["titles"][ms()["pick"]] == "prov/m-2"
              and ms()["details"][ms()["pick"]] == "answering now", f"…its models, the one answering now picked ({ms()})")
        p.call("modelFilterKey", enter)
        check(p.wait(lambda: ms()["view"] == "main", 10) and read().get("model") == "prov/m-2",
              f"…Enter on it: back in Settings, nothing changed ({ms()['view']}, {read().get('model')})")

        # Settings → Your notes (2026-11-29): the folder question again,
        # another folder made and taken, the model kept, the old one left.
        ns = lambda: json.loads(p.call("notesState"))  # noqa: E731
        check(p.notes.name in ns()["said"] or str(p.notes) in ns()["said"], f"Settings says where the notes are ({ns()['said']})")
        p.call("settingsPick", "notes")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ns()["visible"] and ns()["found"], 15) and ns()["view"] == "notes" and ns()["step"] == "notes",
              f"Settings → Your notes: where the notes are, asked again ({ns()})")
        check("Your notes are in" in ns()["explain"] and "nothing in this one is moved" in ns()["explain"],
              f"…saying where they are now, and that nothing there moves ({ns()['explain']!r})")
        p.call("notesKey", esc)
        check(p.wait(lambda: ns()["view"] == "main", 5) and read().get("vault") == cfg["vault"], "…Esc: back in Settings, nothing changed")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ns()["visible"] and ns()["step"] == "notes", 15), "…Enter: asked again")
        # Its first question has Back, as Esc (2026-11-29, the buttons pass).
        check(set(btn("notes")) == {"back"} and click("back", "notes") and p.wait(lambda: ns()["view"] == "main", 5)
              and read().get("vault") == cfg["vault"], f"…Back clicked: Settings again, nothing changed ({ns()['view']})")
        p.call("settingsKey", enter, 0)
        check(p.wait(lambda: ns()["visible"] and ns()["step"] == "notes", 15), "…Enter: asked again")
        other = ns()["titles"].index("Another folder")
        for _ in range(len(ns()["titles"])):
            if ns()["pick"] == other:
                break
            p.call("notesKey", down)
        p.call("notesKey", enter)
        check(p.wait(lambda: ns()["step"] == "path", 5), f"…another folder: its path ({ns()['step']})")
        moved = p.notes.parent / "moved-notes"
        p.call("notesTypePath", str(moved))
        check(p.wait(lambda: ns()["step"] == "missing", 15), f"…a folder not there yet: offered to be made ({ns()['step']})")
        # Words in the note as the folder changes (2026-12-09): they go to
        # the note they were typed in, and the page opens the new folder's.
        st = lambda: json.loads(p.call("setupState"))  # noqa: E731
        old_note = st()["svc"]["note"]
        p.call("insert", "words before the move\n")
        p.call("notesKey", enter)
        check(p.wait(lambda: read().get("vault", "").rstrip("/").endswith("moved-notes"), 20) and read().get("model") == "prov/m-2",
              f"…made and taken: the vault changed in the config, the model kept ({read().get('vault')}, {read().get('model')})")
        check(p.wait(lambda: ns()["view"] == "main" and "moved-notes" in ns()["said"], 10)
              and (moved / "Daily").is_dir() and (p.notes / "agents" / "longhand").is_dir(),
              f"…back in Settings, saying the new folder; the old folder left as it was ({ns()['view']}, {ns()['said']})")
        # By its folder's name: on Windows the page says C:/…, Python C:\… (or RUNNER~1).
        check(p.wait(lambda: "/moved-notes/" in st()["svc"]["note"].replace("\\", "/") and st()["svc"]["ready"], 10)
              and "words before the move" not in p.call("text"),
              f"…and the page with it: today's note in the new folder open ({st()['svc']['note']})")
        check(str(moved) not in old_note and "words before the move" in pathlib.Path(old_note).read_text(),
              f"…what was typed before written to the note it was typed in ({old_note})")
    finally:
        p.close()


def first_run_keys() -> None:
    """The first run's Not now by its key (2026-11-29, the buttons pass):
    S on the model's question, as its button says, writes the config with
    no model; on Omarchy Esc on Hyprland's keys is their Not now, and
    nothing is written to Hyprland. first_run clicks them instead."""
    p = Page(configured=False)
    try:
        st = lambda: json.loads(p.call("setupState"))  # noqa: E731
        enter, esc = 0x01000004, 0x01000000
        p.call("summon", "{}")
        check(p.wait(lambda: st()["visible"] and st()["found"], 15), f"no config, by the keys: the setup sheet ({st()['step']})")
        p.call("setupKey", enter)                       # Obsidian's vault
        check(p.call("setupKey", 0x53) == "false" and st()["step"] == "daily", "…S on Obsidian's daily notes: nothing, it is no Not now")
        p.call("setupKey", enter)                       # leave Obsidian as it is
        check(st()["step"] == "agent", f"…the model's question ({st()['step']})")
        check(p.call("setupKey", 0x53) == "true", "…S: Not now")
        check(p.wait(lambda: p.cfg_file.is_file(), 15) and json.loads(p.cfg_file.read_text()).get("model") == "none",
              "…the config written, no model")
        if os.name != "nt" and sys.platform != "darwin":
            check(p.wait(lambda: st()["step"] == "keys", 15), f"…Hyprland's keys asked about ({st()['step']})")
            p.call("setupKey", esc)
            check(p.wait(lambda: not st()["visible"], 15) and not (p.hypr / "longhand.lua").exists(),
                  "…Esc: their Not now, nothing written to Hyprland")
        check(p.wait(lambda: json.loads(p.call("state"))["ready"] and not st()["visible"], 15), "…and today's note is open")
    finally:
        p.close()


def theme_switch() -> None:
    """Replay `omarchy theme set` the way it runs: the new theme is staged,
    the old folder removed, the new one moved in, then the colours pushed
    to the shell over IPC. The page must repaint at once."""
    import base64
    themes = pathlib.Path("/usr/share/omarchy/themes")
    target = next((t for t in ("tokyo-night", "gruvbox", "nord") if (themes / t / "colors.toml").exists()), None)
    next_colors = (themes / target / "colors.toml").read_text() if target else SYNTH_THEME_B
    next_shell = (themes / target / "shell.toml").read_text() if (target and (themes / target / "shell.toml").exists()) else ""
    label = target or "synthetic-gruvbox"
    want = re.search(r'^accent\s*=\s*"(#[0-9A-Fa-f]{6})"', next_colors, re.M).group(1).lower()
    p = Page(fake_home=True)
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "# heading\n")
        p.open_fresh()
        before = p.call("palette")
        nxt = p.theme.parent / "next-theme"
        nxt.mkdir()
        (nxt / "colors.toml").write_text(next_colors)
        if next_shell:
            (nxt / "shell.toml").write_text(next_shell)
        shutil.rmtree(p.theme)
        nxt.rename(p.theme)
        moved = time.time()
        file_only = p.wait(lambda: f"accent={want}" in p.call("palette"), 1.5)
        b64 = lambda n: base64.b64encode((p.theme / n).read_bytes()).decode() if (p.theme / n).exists() else ""
        sent = time.time()
        p.call("applyTheme", b64("colors.toml"), b64("shell.toml"))
        repainted = p.wait(lambda: f"accent={want}" in p.call("palette"), 3)
        took = time.time() - sent
        print(f"     (file watch alone caught it: {file_only}; after the shell's push: {took:.2f}s)")
        check(f"accent={want}" not in before and repainted and took < 1.0, f"a theme switch repaints the page at once ({label})")
        heads = p.call("palette").split(" h=")[1].split(" ")[0].split(",")
        # H1 is the new accent, deepened if that accent sat too near the text:
        # the same colour, never another one.
        check(len(set(heads)) == 4 and delta_e(heads[0], want) < 25,
              f"…and the new theme's accent leads the heading ramp ({','.join(heads)}, {delta_e(heads[0], want):.0f} ΔE off {want})")

        # How Longhand feels, once a week (2026-11-18): the dashboard says it
        # is due, F opens it, the keys answer it, Enter keeps it, and the
        # keys are back on the list; the week is answered in the vault.
        ci = lambda: json.loads(p.call("checkin"))  # noqa: E731
        p.call("closePanes")
        if json.loads(p.call("panes"))["center"] != "dash":
            p.call("dash")
        check(p.wait(lambda: ci()["due"], 6), "the week's check-in is due, said on the dashboard")
        p.call("dashKey", 0x46, 0)                      # F
        check(p.wait(lambda: ci()["view"] == "checkin", 2), f"F opens it ({ci()})")
        p.call("checkinKey", 0x01000004)                # Enter, nothing answered
        check(ci()["view"] == "checkin" and "8 lines to go" in p.call("hint"), f"…Enter with lines left says so ({p.call('hint')!r})")
        for k in "66564565":
            p.call("checkinKey", ord(k))
        check(ci()["answers"] == [6, 6, 5, 6, 4, 5, 6, 5], f"…a digit answers a line and moves on ({ci()['answers']})")
        p.call("checkinKey", 0x01000004)                # Enter
        # Enter keeps the week through `longhand-agent checkin`, a Python
        # started cold: on a busy Windows runner that alone has taken more
        # than the 4 s this waited (2026-11-24, three times: twice here
        # beside other runs, once in CI). Waited for longer; still a check.
        check(p.wait(lambda: not ci()["due"] and ci()["view"] == "", 15) and ci()["center"] == "dash",
              f"…Enter keeps the week, and the keys are back on the dashboard ({ci()})")
        logs = list((p.vault / "agents" / "longhand" / "checkins").glob("*.jsonl"))
        check(len(logs) == 1 and '"answers": [6, 6, 5, 6, 4, 5, 6, 5]' in logs[0].read_text(),
              "…kept in this machine's log in the vault")
        # Opened again the same week (2026-11-28, the settings pass): its
        # answers, to change, not eight empty lines; Backspace clears a
        # line; Del asks before letting a kept week go, and Esc keeps it.
        p.call("dashKey", 0x46, 0)                      # F
        check(p.wait(lambda: ci()["view"] == "checkin", 2) and p.wait(lambda: ci()["answers"] == [6, 6, 5, 6, 4, 5, 6, 5], 6),
              f"opened again this week, it shows the week's answers ({ci()})")
        p.call("checkinFocus", 2)
        p.call("checkinKey", 0x01000003)                # Backspace
        check(ci()["answers"][2] == 0 and ci()["view"] == "checkin", f"…Backspace clears the picked line, and stays ({ci()})")
        p.call("checkinKey", 0x01000012)                # ←, on the empty line
        check(ci()["answers"][2] == 4, f"…the first ← on an empty line is the middle ({ci()['answers']})")
        check(p.call("checkinKey", 0x01000007) == "true" and p.call("checkinAsking") == "true" and ci()["view"] == "checkin",
              "…Del asks before skipping a kept week")
        check(p.call("checkinKey", 0x01000000) == "true" and p.call("checkinAsking") == "false" and ci()["view"] == "checkin"
              and '"skipped": true' not in logs[0].read_text(), "…Esc keeps answering, nothing skipped")
        p.call("checkinKey", 0x01000000)                # Esc: back to the dashboard
        check(p.wait(lambda: ci()["view"] == "" and ci()["center"] == "dash", 3), f"…and Esc goes back to the dashboard ({ci()})")
    finally:
        p.close()


def main() -> int:
    global HOST
    ap = argparse.ArgumentParser(description="Drive Longhand's live page over IPC.")
    ap.add_argument("--overlay", action="store_true", help="also test the overlay shape")
    ap.add_argument("--host", choices=("auto", "quickshell", "qt"), default="auto",
                    help="host backend: quickshell (Omarchy/Hyprland) or qt (PySide6 offscreen, default on Windows)")
    ap.add_argument("--smoke", action="store_true", help="run only the theme-switch & weekly check-in smoke pass")
    ap.add_argument("--updates", action="store_true", help="run only the pass of what's new and the update")
    ap.add_argument("--shots", type=pathlib.Path, help="with --updates: pictures of the line and the card here")
    ap.add_argument("--only", metavar="PASS", help="run only one self-contained pass, e.g. one_state, one_chat")
    args = ap.parse_args()
    global SHOTS
    SHOTS = args.shots
    HOST = ("qt" if (os.name == "nt" or not shutil.which("quickshell")) else "quickshell") if args.host == "auto" else args.host
    if args.updates and HOST == "qt":
        updates_pass()
        summary()
        return 1 if failures else 0
    if args.only:
        fn = globals().get(args.only + "_pass")
        if fn is None:
            ap.error(f"no pass named {args.only!r}")
        def only() -> int:
            fn()
            summary()
            return 1 if failures else 0
        if HOST == "qt":
            return only()
        desktop.reach("the page", wake_screen=False)
        with desktop.Private():
            return only()
    if HOST == "qt":
        if args.smoke:
            theme_switch()
            first_run()
            first_run_keys()
            summary()
            return 1 if failures else 0
        return checks()
    # The page draws in a Hyprland of its own, on a headless output: never on
    # your screen, and drawn whatever the session is doing (lid shut, screen
    # off, locked: then a window on it gets no frames and the page freezes).
    desktop.reach("the page", wake_screen=False)
    with desktop.Private():
        if args.smoke:
            theme_switch()
            first_run()
            first_run_keys()
            summary()
            return 1 if failures else 0
        return checks()


SHOTS = None


# The version the page is said to be, for the updates' checks: a release's
# tag with a CHANGELOG.md section (2026-11-29).
INSTALLED = "v0.1.0"


def updates_pass() -> None:
    """What's new and the update (2026-11-29; Updates.qml, tools/updates.py):
    the line under the date when GitHub's newest is newer, once a day at
    most, put away per version; the card's notes and words; the daily look
    off asks nothing; what's new in this version once; an update that did
    not end well said with its log. No update is run: start_app_update and
    app_update are tests/test_updates.py's."""
    sys.path.insert(0, str(ROOT / "tools"))
    import updates as upd
    os.environ["LONGHAND_INSTALLED"] = INSTALLED       # as the page's own (Page.env)
    try:
        mine = upd.installed()
    finally:
        os.environ.pop("LONGHAND_INSTALLED", None)
    p = Page()
    state = p.state / "longhand" / "updates.json"

    def u():
        return json.loads(p.call("updates"))

    def shot(name):
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(0.4)
            p.call("shot", str(SHOTS / f"{name}.png"))
            time.sleep(0.6)

    def release(tag, body=""):
        p.release.write_text(json.dumps({"tag_name": tag, "html_url": f"https://example.invalid/{tag}", "body": body,
                                         "published_at": "2026-12-10T09:00:00Z"}))
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Plan for the week.\n")
        p.open_fresh()
        check(p.wait(lambda: u()["version"] == mine["version"], 8), f"the page says the version installed ({u()['version']!r}, {mine})")
        check(p.wait(lambda: state.is_file() and json.loads(state.read_text()).get("latest") == "v0.0.1", 8),
              "opened, it looked once (the stand-in's v0.0.1, older)")
        check(not u()["line"], f"…and an older release says nothing under the date ({u()['lineMode']})")

        # Newer, once a day passed: the line.
        release("v9.0.0", "A calmer way to update\n\n## Highlights\n- **One thing.** You will `see` it\n- Two, in [a link](https://example.invalid)\n"
                "\n## Fixed\n- **Three.** Under the fold\n")
        st = json.loads(state.read_text())
        st["checked"] = time.time() - 2 * 86400
        state.write_text(json.dumps(st))
        p.call("updatesDue")
        check(p.wait(lambda: u()["line"] and u()["lineMode"] == "notice", 8), f"a day later, v9.0.0 is out: the line under the date ({u()['lineMode']})")
        shot("update-line")
        release("v9.1.0")
        p.call("updatesDue")
        time.sleep(1.5)
        check(json.loads(state.read_text())["latest"] == "v9.0.0", "…and asked again within the day, GitHub is not asked")

        # The card: the release's notes, and its words.
        p.call("updateLineDo", "whatsNew")
        check(p.wait(lambda: u()["cardShown"], 3), "what's new opens the card")
        x = u()
        check(x["mode"] == "release" and x["headline"] == "A calmer way to update", f"…the release's, its headline ({x['mode']}, {x['headline']!r})")
        check(x["notes"] == ["One thing. You will see it", "Two, in a link", "Fixed", "Three. Under the fold"],
              f"…its notes, highlights first, Markdown's marks off ({x['notes']})")
        check(x["acts"] == ["whatsNewUpdate", "Esc", "whatsNewHide", "whatsNewRelease"], f"…every button with a key, Update now first ({x['acts']})")
        check(not x["all"] and x["highlights"] == 2, f"…the highlights shown, the rest folded ({x['all']}, {x['highlights']})")
        shot("whats-new-release")
        check(x["url"] == "https://example.invalid/v9.0.0", f"…GitHub: the release's page ({x['url']})")
        check(p.call("whatsNewKey", 0x01000001, 0) == "true" and p.wait(lambda: u()["all"], 2), "Tab: every change")    # Tab
        check(p.wait(lambda: u()["fits"], 2), "…the card, its foot too, inside the page")
        shot("whats-new-release-all")
        p.call("whatsNewKey", 0x01000001, 0)
        check(p.call("whatsNewKey", 0x01000007, 0) == "true", "Del in the card")      # Del: not this version
        check(p.wait(lambda: not u()["card"] and not u()["line"], 3), f"…puts the line away and closes ({u()['line']}, {u()['card']})")
        check(json.loads(state.read_text()).get("dismissed") == "v9.0.0", "…for v9.0.0 only")

        # Looked for now: a newer one says itself again.
        p.call("whatsNew", "installed")
        check(p.wait(lambda: u()["cardShown"] and u()["mode"] == "installed", 3), "the version installed's card")
        if mine["base"]:
            shown = u()["shown"]
            p.call("whatsNewKey", 0x01000014, 0)                               # →: the version after (not installed yet)
            check(p.wait(lambda: u()["shown"] not in ("", shown), 2), f"→ steps to the version after ({shown} → {u()['shown']})")
            check(u()["url"].endswith(u()["shown"]), f"…GitHub: that version's page ({u()['url']})")
            p.call("whatsNewKey", 0x01000012, 0)                               # ←: back
            check(p.wait(lambda: u()["shown"] == shown, 2), f"…← back ({u()['shown']})")
            check(u()["url"].endswith(shown) and u()["url"] != u()["status"]["url"],
                  f"…GitHub: this version's page, not the newest's ({u()['url']})")
        if mine["base"]:
            laid = upd.outline(upd.section(upd.changelog(), mine["base"]))
            first = laid["groups"][0]["items"][0]
            check(u()["headline"] == (laid["title"] or f"Longhand {mine['base']}")
                  and u()["notes"][:1] == [(first["lead"] + ". " + first["text"] if first["lead"] else first["text"]).replace("`", "")],
                  f"…its CHANGELOG.md section: its headline, its first item ({u()['headline']!r}, {u()['notes'][:1]})")
        # A key that takes the keys elsewhere closes the card first: Ctrl+2
        # and Ctrl+, moved them behind it (2026-12-09).
        # Ctrl+2 there flips the note and the dashboard, as without the card.
        check(p.call("whatsNewKey", 0x32, 0x04000000) == "true" and p.wait(lambda: not u()["card"], 2) and u()["here"] == "center"
              and p.call("dashOpen") == "true",
              f"Ctrl+2 in the card: closed, then what Ctrl+2 does ({u()['card']}, {u()['here']!r})")
        p.call("closePanes")
        p.call("whatsNew", "installed")
        check(p.wait(lambda: u()["cardShown"], 3) and p.call("whatsNewKey", 0x2C, 0x04000000) == "true"
              and p.wait(lambda: not u()["card"] and u()["settings"], 2),
              f"…Ctrl+,: closed, Settings open ({u()['card']}, {u()['settings']})")
        p.call("settings")
        p.wait(lambda: not u()["settings"], 2)
        p.call("whatsNew", "installed")
        p.wait(lambda: u()["cardShown"], 3)
        p.call("whatsNewKey", 0x52, 0x04000000)                                # Ctrl+R: look now
        check(p.wait(lambda: u()["looked"] and u()["status"]["latest"] == "v9.1.0", 8), f"Ctrl+R asks now ({u()['status']['latest']})")
        check(u()["notice"], "…and v9.1.0, newer than the one put away, has its line again")
        x = u()
        check(x["mode"] == "release" and x["headline"] == "Longhand v9.1.0 is out" and "whatsNewUpdate" in x["acts"],
              f"…and the card becomes v9.1.0's, not the version installed's under its name ({x['mode']}, {x['headline']!r})")
        p.call("whatsNewKey", 0x01000000, 0)                                   # Esc
        check(p.wait(lambda: not u()["card"] and u()["line"], 3), "Esc closes the card; the line is there")
        # The line's "not now": gone until tomorrow (or the next start), the
        # version not skipped (it was, as the card's Del is, 2026-12-09).
        p.call("updateLineDo", "hide")
        check(p.wait(lambda: not u()["line"], 3) and u()["notice"] and json.loads(state.read_text()).get("dismissed") != "v9.1.0",
              f"the line's not now: gone, v9.1.0 not skipped ({u()['line']}, {json.loads(state.read_text()).get('dismissed')})")
        p.call("updatesPutOffYesterday")
        check(p.wait(lambda: u()["line"], 3), "…and back the next day")

        # The daily look off: nothing is asked.
        p.call("settings")
        p.call("settingsPick", "updateCheck")
        p.call("settingsKey", 0x01000004, 0)                                   # Enter
        settings = p.tmp / "config" / "longhand" / "settings.json"
        check(p.wait(lambda: settings.is_file() and json.loads(settings.read_text()).get("updateCheck") is False, 3),
              "Settings → Updates, Enter: the daily look off (updateCheck false)")
        if SHOTS:                    # the rows, scrolled to once Settings has filled in above them
            time.sleep(1.0)
            p.call("settingsPick", "version")
            p.call("settingsPick", "updateCheck")
        shot("settings-updates")
        p.call("settings")
        release("v9.2.0")
        st = json.loads(state.read_text())
        st["checked"] = time.time() - 3 * 86400
        state.write_text(json.dumps(st))
        p.call("updatesDue")
        time.sleep(1.5)
        check(json.loads(state.read_text())["latest"] == "v9.1.0", "…and with it off, a day later, GitHub is not asked")

        # What's new in this version, once (a version seen before this one).
        if mine["base"]:
            st = json.loads(state.read_text())
            st["seen"] = "v0.0.1"
            state.write_text(json.dumps(st))
            p.call("updatesRefresh")
            check(p.wait(lambda: u()["card"] and u()["mode"] == "installed", 5), "after an update, what's new opens by itself")
            check(u()["headline"] == f"You're on {mine['base']}", f"…\"You're on\" it ({u()['headline']!r})")
            check(p.wait(lambda: json.loads(state.read_text()).get("seen") == mine["base"], 3), "…and is kept as seen")
            shot("whats-new-installed")
            p.call("whatsNewKey", 0x01000000, 0)
            p.call("updatesRefresh")
            time.sleep(1.0)
            check(not u()["card"], "…once: not again")

        # An update that did not end well: said, with its log, until seen.
        (p.state / "longhand" / "update-result.json").write_text(json.dumps(
            {"ok": False, "from": "v0.1.0", "to": "v0.1.0", "why": "the checkout has changes of yours", "log": str(p.tmp / "update-app.log")}))
        p.call("updatesRefresh")
        check(p.wait(lambda: u()["line"] and u()["lineMode"] == "failed", 5), f"a failed update is said under the date ({u()['lineMode']})")
        shot("update-failed")
        p.call("whatsNew", "release")
        check(p.wait(lambda: u()["cardShown"] and u()["headline"] == "The update didn't finish", 3),
              f"…and the card says it stopped, and why ({u()['headline']!r})")
        check("whatsNewLog" in u()["acts"], f"…with its log a key away ({u()['acts']})")
        shot("update-failed-card")
        p.call("whatsNewKey", 0x01000000, 0)
        p.call("updateLineDo", "ack")
        check(p.wait(lambda: u()["lineMode"] != "failed", 5), "…until it is seen")

        # An update on its way: each step as it goes (update-progress.json, tools/upkeep.py).
        (p.state / "longhand" / "update-progress.json").write_text(json.dumps({"step": "install", "at": time.time()}))
        p.call("updatesWorking", "true")
        p.call("updatesRefresh")
        p.call("whatsNew", "release")
        check(p.wait(lambda: u()["cardShown"] and u()["headline"].startswith("Updating to ") and u()["step"] == "install", 5),
              f"an update on its way: the card says the step it is on ({u()['headline']!r}, {u()['step']!r})")
        shot("update-progress")
        p.call("updatesWorking", "false")
        # Another started: the step before is not shown, even for a moment.
        (p.state / "longhand" / "update-progress.json").unlink()
        p.call("updatesBegun", json.dumps({"started": True}))
        check(u()["updating"] and u()["step"] == "", f"…another started: the steps start over at once ({u()['step']!r})")
        p.call("updatesWorking", "false")
        p.call("whatsNewKey", 0x01000000, 0)
        # One that did not start: said in the card, and not again once closed.
        p.call("updatesBegun", json.dumps({"error": "an update is on its way already"}))
        p.call("whatsNew", "release")
        check(p.wait(lambda: u()["cardShown"] and u()["standing"].startswith("It did not start: an update is on its way"), 3),
              f"an update that did not start: the card says why ({u()['standing']!r})")
        check(not u()["steps"], "…and no steps: nothing was done, none ticked (a tick by \"saved\" said otherwise)")
        p.call("whatsNewKey", 0x01000000, 0)
        check(p.wait(lambda: not u()["card"], 2) and u()["startError"] == "", "…closed, it is not said again")

        # How it updates (2026-12-09, Settings → Updates): get it ready
        # downloads the newer release in the background (the test's own
        # archive), and the line and the card say a restart finishes it;
        # install on quit says nothing under the date while it waits.
        import tarfile
        arch = p.tmp / "archives"
        top = p.tmp / "release-src" / "longhand-9.1.0"
        (top / "tools").mkdir(parents=True)
        (top / "tools" / "install").write_text("#!/bin/sh\n")
        arch.mkdir(exist_ok=True)
        if os.name == "nt":                  # install.ps1's kind of archive there
            shutil.make_archive(str(arch / "v9.1.0"), "zip", top.parent)
        else:
            with tarfile.open(arch / "v9.1.0.tar.gz", "w:gz") as t:
                t.add(top, arcname=top.name)
        st = json.loads(state.read_text())
        st.pop("dismissed", None)
        state.write_text(json.dumps(st))
        check(u()["updateMode"] == "tell" and not u()["isReady"], f"tell me, unless chosen; nothing downloaded ({u()['updateMode']})")
        p.call("settings")
        p.call("settingsPick", "updateMode")
        check(p.call("settingsKey", 0x01000014, 0) == "true", "Settings → Updates, how it updates: → steps")      # →
        check(p.wait(lambda: json.loads(settings.read_text()).get("updateMode") == "ready", 3), "…to get it ready (updateMode in settings.json)")
        check(p.wait(lambda: u()["isReady"], 10), f"…and v9.1.0 is got ready in the background ({u()['prepareError']!r})")
        ready = p.state / "longhand" / "update-ready.json"
        check(ready.is_file() and json.loads(ready.read_text())["tag"] == "v9.1.0"
              and pathlib.Path(json.loads(ready.read_text())["file"]).is_file(), "…its archive kept in the state folder")
        if SHOTS:
            time.sleep(0.8)
            p.call("settingsPick", "updateMode")
        shot("settings-update-mode")
        p.call("settings")
        check(p.wait(lambda: u()["lineMode"] == "notice" and "is ready" in u()["lineWords"], 5),
              f"the line under the date: ready, one restart to finish ({u()['lineWords']!r})")
        shot("update-line-ready")
        p.call("whatsNew", "release")
        # Omarchy's shell quits nothing: Update now there, a few seconds; elsewhere a restart.
        word = "Update now" if u()["inShell"] else "Restart to update"
        check(p.wait(lambda: u()["cardShown"] and u()["actWords"][:1] == [word] and "downloaded" in u()["standing"], 3),
              f"…the card: {word}, nothing to download ({u()['actWords']}, {u()['standing']!r})")
        shot("whats-new-ready")
        p.call("whatsNewKey", 0x01000000, 0)
        p.call("settings")
        p.call("settingsPick", "updateMode")
        p.call("settingsKey", 0x01000014, 0)                                   # →: install on quit
        check(p.wait(lambda: json.loads(settings.read_text()).get("updateMode") == "quit", 3), "→ again: install on quit")
        p.call("settings")
        check(p.wait(lambda: u()["status"]["mode"] == "quit" and not u()["line"], 5),
              f"…and the line under the date is quiet: it installs when Longhand quits ({u()['lineMode']})")
        p.call("settings")
        p.call("settingsPick", "updateMode")
        p.call("settingsKey", 0x01000012, 0)                                   # ←
        p.call("settingsKey", 0x01000012, 0)
        check(p.wait(lambda: json.loads(settings.read_text()).get("updateMode") == "tell", 3), "← ←: back to tell me")
        p.call("settings")
    finally:
        p.close()


def one_chat_pass() -> None:
    """The one chat (2026-12-01, docs/agent.md "One chat, a paper's room, and
    sittings"): a new sitting after an hour without a turn, the pane
    opening at it and the earlier ones above; today's chat beside another
    day's note; Ctrl+Enter attaching the block as a chip, nothing sent; a
    day before the horizon attached on purpose only while Settings allows;
    the switch kept in settings.json."""
    CTRL = 0x04000000
    p = Page()
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Plan for the week.\n\nA paragraph about the method.\n")
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "Yesterday's thought.\n")
        iso = TODAY_ISO
        turns = [{"role": "student", "text": "first sitting, a question", "at": f"{iso}T00:01:00"},
                 {"role": "agent", "text": "first sitting, an answer", "at": f"{iso}T00:01:05"},
                 {"role": "student", "text": "second sitting, a question", "at": f"{iso}T02:30:00"},
                 {"role": "agent", "text": "second sitting, an answer", "at": f"{iso}T02:30:06"}]
        st = p.vault / "agents" / "longhand" / "daily"
        st.mkdir(parents=True, exist_ok=True)
        (st / f"{TODAY}.json").write_text(json.dumps({"date": TODAY, "blocks": {}, "day": {"session": "", "turns": turns}}))
        p.open_fresh()
        sit = lambda: json.loads(p.call("sittings"))  # noqa: E731
        view = lambda: json.loads(p.call("dayView"))  # noqa: E731
        midday = dt.datetime.combine(dt.date.today(), dt.time(2, 45)).timestamp() * 1000
        p.call("pageKey", 0x7c, CTRL)                  # Ctrl+|: the agent's pane
        check(p.wait(lambda: p.call("dayShown") == "true"), "Ctrl+| opens the one chat")
        p.call("setSittingClock", str(midday))
        check(p.wait(lambda: sit()["starts"] == {"t:2": "02:30"} and sit()["pending"] == "" and sit()["newest"] == "t:2"),
              f"an hour between two turns begins a new sitting, under a rule with its time ({sit()})")
        check(p.wait(lambda: view()["sitting"] > 0 and abs(view()["y"] - view()["sitting"]) <= 2 and view()["room"] > 0),
              f"…the pane opens at it, the first sitting above, out of sight until scrolled to ({view()})")
        later = dt.datetime.combine(dt.date.today(), dt.time(4, 0)).timestamp() * 1000
        p.call("setSittingClock", str(later))
        check(p.wait(lambda: sit()["pending"] == "04:00" and sit()["newest"] == "pending"),
              f"coming back after an hour: a sitting not begun yet, at the clock's time ({sit()})")
        check(p.wait(lambda: view()["sittingLabel"] == "04:00" and abs(view()["y"] - view()["sitting"]) <= 2),
              f"…the pane opens clean at it, the earlier sittings above, nothing hidden ({view()})")
        check(json.loads(p.call("dayTurns"))[:2] == ["student: first sitting, a question", "agent: first sitting, an answer"],
              "…the earlier turns still in the chat, to scroll up to")
        # Beside another day's note the chat is still today's.
        p.call("openDay", YDAY)
        check(p.wait(lambda: "Yesterday's thought." in p.call("text")) and p.wait(lambda: p.call("dayShown") == "true")
              and "student: second sitting, a question" in json.loads(p.call("dayTurns")) and view()["title"] == "",
              f"beside another day's note the one chat is today's, with no header ({p.call('dayTurns')}, {view()['title']!r})")
        p.call("openDay", TODAY)
        p.wait(lambda: "A paragraph about the method." in p.call("text"))
        # Ctrl+Enter on a block: the one chat with the block attached, nothing sent.
        p.call("closePanes")
        p.call("cursor", p.call("text").index("A paragraph about") + 4)
        n = len(json.loads(p.call("dayTurns")))
        p.call("askBlock")
        refs = lambda: json.loads(p.call("dayRefs"))  # noqa: E731
        check(p.wait(lambda: p.call("dayShown") == "true") and p.wait(lambda: [r.get("head", "")[:11] for r in refs()] == ["A paragraph"])
              and not json.loads(p.call("panel"))["margin"],
              f"Ctrl+Enter on a block: the one chat, the block attached as a chip, no chat of the block's own ({refs()})")
        check(len(json.loads(p.call("dayTurns"))) == n and p.call("ask") == "null", "…and nothing is sent until you write")
        # The horizon's switch: on by default, kept as horizonAttach: false when off.
        settings = p.tmp / "config" / "longhand" / "settings.json"
        p.call("closePanes")
        p.wait(lambda: json.loads(p.call("horizon"))["data"] is not None, 8)
        check(p.call("horizonAttach") == "true", "a day before the horizon may be attached on purpose, by default")
        p.call("setHorizonAttach", "false")
        check(p.wait(lambda: settings.is_file() and json.loads(settings.read_text()).get("horizonAttach") is False)
              and p.wait(lambda: json.loads(p.call("horizon"))["data"].get("attach") is False, 8),
              "Settings may say never: kept in settings.json, the runner reading it")
        p.call("setHorizonAttach", "true")
        check(p.wait(lambda: "horizonAttach" not in json.loads(settings.read_text()))
              and p.wait(lambda: json.loads(p.call("horizon"))["data"].get("attach") is True, 8), "…and back to the default")
    finally:
        p.close()


def one_state_pass() -> None:
    """One thing, one state (2026-12-02): a box on screen in two places at
    once says the same in both, in the same frame. A box bound to a
    deadline, its line in yesterday's note, ticked with Ctrl+L on its
    dashboard row while its card is open: the card says done at once (it
    waited for the next check, minutes away), and the line in yesterday's
    note is ticked now, not then. A step ticked on its own row: done in its
    parent's card at once. tests/test_one_state.py keeps the views to it."""
    CTRL, KEY_L, KEY_RETURN, KEY_ESC = 0x04000000, 0x4c, 0x01000004, 0x01000000
    p = Page()
    try:
        out = p.pomo("add", "Essay draft", "2030-01-05")
        eid = int(re.search(r"#(\d+)", out).group(1))
        p.pomo("set", str(eid), "--link", f"[[{YDAY}#^d{eid}]]")
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + f"- [ ] Essay draft 📅 2030-01-05 ^d{eid}\n"
                                            "  - [ ] outline it\n  - [ ] write the intro\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Today's page.\n")
        p.open_fresh()
        p.call("dash")
        rows = lambda: json.loads(p.call("dashRows"))  # noqa: E731
        card = lambda: json.loads(p.call("taskCard"))  # noqa: E731

        def at(text, kind=None):
            return next((n for n, r in enumerate(rows()) if r.get("text") == text and (kind is None or r.get("kind") == kind)), -1)
        check(p.wait(lambda: at("Essay draft", "deadline") >= 0 and at("outline it", "task") >= 0, 8),
              f"the bound box is a deadline's row, its steps rows of their own ({[(r.get('kind'), r.get('text')) for r in rows()]})")
        p.call("dashFocus", at("Essay draft", "deadline"))
        p.call("dashKey", KEY_RETURN, 0)
        check(p.wait(lambda: card()["task"] == "Essay draft" and len(card()["steps"]) == 2, 8),
              f"Enter opens its card beside, its steps under it ({card()})")
        check(not card()["shut"] and not any(s["shut"] for s in card()["steps"]), "…open, and so are its steps")

        # Ctrl+L on its row, the card open: both say done, in the same frame.
        p.call("dashFocus", at("Essay draft", "deadline"))
        check(p.call("dashKey", KEY_L, CTRL) == "true", "Ctrl+L on the bound box's row is taken")
        now = card()
        check(p.call("dashShut", at("Essay draft", "deadline")) == "true" and now["shut"],
              f"…its row and its card say done in the same frame ({now})")
        check(p.wait(lambda: p.deadline(eid)["status"] == "done", 5), f"…the deadline is done ({p.deadline(eid)})")
        ticked = re.compile(r"- \[x\] Essay draft 📅 2030-01-05 ✅ " + dt.date.today().isoformat() + r"( \^t\w+)? \^d" + str(eid))
        check(p.wait(lambda: ticked.search(p.note(YDAY)) is not None, 5),
              f"…and its line in yesterday's note is ticked now, not at the next check ({p.note(YDAY)!r})")
        check(p.wait(lambda: card()["shut"], 3) and (time.sleep(1.0) or card()["shut"]),
              f"…and the card stays done once the list is read again ({card()})")

        # A step ticked on its own row: done in its parent's card at once.
        p.call("dashFocus", at("outline it", "task"))
        check(p.call("dashKey", KEY_L, CTRL) == "true", "Ctrl+L on a step's row is taken")
        now = card()
        check(now["steps"][0]["shut"] and not now["steps"][1]["shut"],
              f"…the step is done in its parent's card in the same frame ({now['steps']})")
        check(p.wait(lambda: "  - [x] outline it" in p.note(YDAY), 5), f"…its line ticked ({p.note(YDAY)!r})")
        check(p.wait(lambda: card()["steps"][0]["shut"], 3) and (time.sleep(1.0) or card()["steps"][0]["shut"]),
              f"…and still done once the card is read again ({card()['steps']})")

        # And back: Ctrl+L again on the bound box opens it everywhere.
        p.call("dashFocus", at("Essay draft", "deadline"))
        p.call("dashKey", KEY_L, CTRL)
        check(p.wait(lambda: p.deadline(eid)["status"] == "open" and not card()["shut"], 5)
              and p.wait(lambda: re.search(r"- \[ \] Essay draft 📅 2030-01-05( \^t\w+)? \^d" + str(eid), p.note(YDAY)) is not None, 5),
              f"Ctrl+L again: open on its row, its card and its line ({card()}, {p.note(YDAY)!r})")
        p.call("talkKey", KEY_ESC, 0)
    finally:
        p.close()


def moved_vault_pass() -> None:
    """The notes folder moved or renamed (2026-12-09): the page says it is
    not there and asks where it is now, as Settings → Your notes does; it
    said to copy config.example.json, a path only a clone has, and to edit
    JSON. Chosen again, the page is back on the notes there."""
    down, enter = 0x01000015, 0x01000004
    p = Page()
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Still here.\n")
        cfg = json.loads(p.cfg_file.read_text())
        gone = p.tmp / "gone-notes"
        p.cfg_file.write_text(json.dumps(dict(cfg, vault=gone.as_posix())))
        p.call("summon", "{}")
        pr = lambda: json.loads(p.call("problem"))  # noqa: E731
        check(p.wait(lambda: pr()["missing"] == gone.as_posix(), 15) and "not there" in pr()["problem"]
              and "config.example.json" not in pr()["problem"], f"a folder not there: said so ({pr()})")
        p.call("chooseNotes")
        ns = lambda: json.loads(p.call("notesState"))  # noqa: E731
        check(p.wait(lambda: ns()["visible"] and ns()["found"] and ns()["step"] == "notes", 15)
              and "not there now" in ns()["explain"], f"…its button: where the notes are, asked again ({ns()})")
        other = ns()["titles"].index("Another folder")
        for _ in range(len(ns()["titles"])):
            if ns()["pick"] == other:
                break
            p.call("notesKey", down)
        p.call("notesKey", enter)
        p.call("notesTypePath", p.vault.as_posix())
        if p.wait(lambda: ns()["step"] == "daily", 5):
            p.call("notesKey", enter)                   # Obsidian left as it is
        check(p.wait(lambda: json.loads(p.cfg_file.read_text())["vault"].rstrip("/") == p.vault.resolve().as_posix(), 20),
              f"…the folder found again, in the config ({json.loads(p.cfg_file.read_text())['vault']})")
        check(p.wait(lambda: pr()["problem"] == "" and pr()["missing"] == "", 10), f"…and nothing is wrong now ({pr()})")
        check(p.wait(lambda: "Still here." in p.call("text"), 10) and json.loads(p.cfg_file.read_text())["daily"]["format"] == "YYYY.MM.DD",
              f"…today's note there open, its daily notes' names as they were ({p.call('text')[:60]!r})")
    finally:
        p.close()


def board_drag_pass() -> None:
    """Carrying a task to another day on the board (2026-12-10, Pedro: "the
    ability of dragging items from one column to another… let's make this
    a beautiful experience"). A card is its line: a drop on a day writes its
    ⏳ there and nothing else; Unplanned takes it off; inside a day the card
    stays where it was put (Pedro's pick A), kept beside the notes and not
    in them; Shift and the arrows carry it the same way, and one Ctrl+Z
    takes back a whole carry."""
    SHIFT, CTRL = 0x02000000, 0x04000000
    LEFT, UP, RIGHT, DOWN, KEY_Z = 0x01000012, 0x01000013, 0x01000014, 0x01000015, 0x5A
    day = lambda n: (dt.date.today() + dt.timedelta(days=n)).isoformat()  # noqa: E731
    p = Page()
    try:
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "## Errands\n\n"
                                            "- [ ] Call the landlord\n"
                                            "- [ ] Renew the ticket\n"
                                            f"- [ ] Book the plotter ⏳ {day(0)}\n"
                                            f"- [ ] Print the poster ⏳ {day(0)}\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Today's page.\n")
        p.open_fresh()
        p.resize(1406, 850)
        # A deadline, due the day after tomorrow, bound as its line is left.
        due = dt.date.today() + dt.timedelta(days=2)
        p.call("cursorEnd")
        p.call("type", f"- [ ] Essay outline due {due.strftime('%a').lower()} 17:00")
        p.call("cursor", 1)
        check(p.wait(lambda: "^d1" in p.note() and f"📅 {day(2)}" in p.note(), 8), f"a deadline due {day(2)} ({p.note()!r})")
        p.call("dash")
        p.call("setOrder", "board")
        cols = lambda: {c["id"]: c["titles"] for c in json.loads(p.call("boardCols"))}  # noqa: E731
        st = lambda: json.loads(p.call("boardState"))  # noqa: E731
        line = lambda words: next((ln for ln in p.note(YDAY).splitlines() if words in ln), "")  # noqa: E731
        check(p.wait(lambda: cols().get("none") == ["Call the landlord", "Renew the ticket"] and len(cols().get(day(0), [])) == 2, 8),
              f"the board: two tasks with no day, two today ({cols()})")

        def shot(name):
            if SHOTS:
                SHOTS.mkdir(parents=True, exist_ok=True)
                time.sleep(0.5)
                p.call("shot", str(SHOTS / f"board-{name}.png"))
                time.sleep(0.5)

        # The mouse: from Unplanned to tomorrow.
        check(p.call("boardPress", "Call the landlord") == "true", "a card is pressed")
        check(p.call("boardMove", day(1), -1) == "true", "…and carried over tomorrow")
        s = st()
        check(s["lifted"] and s["over"] == day(1) and s["slotCol"] == day(1) and s["at"] == 0,
              f"…it is lifted, and a room opens in tomorrow ({s})")
        check(s["words"].get(day(1)) == "do tomorrow", f"…whose head says what a drop does ({s['words']})")
        shot("1-carried")
        p.call("boardRelease")
        check(p.wait(lambda: f"Call the landlord ⏳ {day(1)}" in line("Call the landlord"), 5),
              f"let go there: its line has tomorrow's ⏳, and nothing else changed ({line('Call the landlord')!r})")
        check(p.wait(lambda: cols().get(day(1)) == ["Call the landlord"], 5), f"…and it is in tomorrow's column ({cols()})")
        check("do tomorrow" in p.call("hint"), f"…said under the list ({p.call('hint')!r})")
        check(p.wait(lambda: not st()["lifted"], 3), "…and it has landed")

        # Into a day, above the card there.
        p.call("boardDrag", "Book the plotter", day(1), 0)
        check(p.wait(lambda: cols().get(day(1)) == ["Book the plotter", "Call the landlord"], 5),
              f"dropped above the card in tomorrow, it stands above it ({cols()})")
        check(f"⏳ {day(1)}" in line("Book the plotter"), f"…its line moved to tomorrow ({line('Book the plotter')!r})")

        # Inside a day: only its place, which the note never holds.
        before = p.note(YDAY)
        p.call("boardDrag", "Call the landlord", day(1), 0)
        check(p.wait(lambda: cols().get(day(1)) == ["Call the landlord", "Book the plotter"], 5),
              f"inside a day, a card stays where it is put ({cols()})")
        check(p.note(YDAY) == before, "…and the note is as it was")
        check(len(st()["order"].get(day(1), [])) == 2, f"…the order kept beside it ({st()['order']})")
        check(p.call("dashKey", KEY_Z, CTRL) == "true", "Ctrl+Z on the board")
        check(p.wait(lambda: cols().get(day(1)) == ["Book the plotter", "Call the landlord"], 5),
              f"…puts it back where it was in the day ({cols()})")

        # The keys: Shift carries the card the cursor is on.
        rows = json.loads(p.call("dashRows"))
        at = next((n for n, r in enumerate(rows) if r.get("text") == "Print the poster"), -1)
        p.call("dashFocus", at)
        check(p.call("dashKey", RIGHT, SHIFT) == "true", "Shift+→ carries the task a day later")
        check(p.wait(lambda: f"⏳ {day(1)}" in line("Print the poster"), 5), f"…its line says so ({line('Print the poster')!r})")
        p.call("dashKey", RIGHT, SHIFT)
        check(p.wait(lambda: f"⏳ {day(2)}" in line("Print the poster"), 5), f"…and again, a day more ({line('Print the poster')!r})")
        check(p.wait(lambda: "Print the poster" in cols().get(day(2), []), 5), f"…drawn on that day ({cols()})")
        p.call("dashKey", KEY_Z, CTRL)
        check(p.wait(lambda: f"⏳ {day(0)}" in line("Print the poster"), 5),
              f"one Ctrl+Z takes the whole carry back ({line('Print the poster')!r})")
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next((n for n, r in enumerate(rows) if r.get("text") == "Print the poster"), -1))
        p.call("dashKey", LEFT, SHIFT)
        check(p.wait(lambda: "⏳" not in line("Print the poster"), 5),
              f"Shift+← from today: no day, its ⏳ taken off ({line('Print the poster')!r})")
        check(p.wait(lambda: "Print the poster" in cols().get("none", []), 5), f"…and it is in Unplanned ({cols()})")
        p.call("dashKey", KEY_Z, CTRL)
        check(p.wait(lambda: f"⏳ {day(0)}" in line("Print the poster"), 5), "…Ctrl+Z, back on today")
        # Up and down a day.
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next((n for n, r in enumerate(rows) if r.get("text") == "Call the landlord"), -1))
        before = p.note(YDAY)
        p.call("dashKey", UP, SHIFT)
        check(p.wait(lambda: cols().get(day(1)) == ["Call the landlord", "Book the plotter"], 5),
              f"Shift+↑ carries it up its day ({cols()})")
        check(p.note(YDAY) == before, "…which the note does not hold")
        p.call("dashKey", DOWN, SHIFT)
        check(p.wait(lambda: cols().get(day(1)) == ["Book the plotter", "Call the landlord"], 5), f"…Shift+↓ down again ({cols()})")

        # A deadline keeps its day: never Unplanned; on another day only
        # the day to work on it (⏳) is written, its date (📅) stays; past
        # its date the board says so; on its own day again, ⏳ comes off.
        dline = lambda: next((ln for ln in p.note().splitlines() if "Essay outline" in ln), "")  # noqa: E731
        check(p.wait(lambda: "Essay outline" in cols().get(day(2), []), 5), f"the deadline is on its day ({cols()})")
        was = dline()
        p.call("boardPress", "Essay outline")
        p.call("boardMove", day(3), -1)
        s = st()
        check(s["words"].get(day(3)) == "after it is due" and s["words"].get(day(2)) == "due",
              f"carried past its day: “after it is due”, and its day marked ({s['words']})")
        shot("3-deadline-late")
        p.call("boardMove", "none", -1)
        check(st()["slotCol"] == day(2), f"…over Unplanned no room opens: it would go back ({st()})")
        p.call("boardRelease")
        check(p.wait(lambda: "a deadline keeps its day" in p.call("hint"), 3), f"let go there, it is put back and told why ({p.call('hint')!r})")
        check(dline() == was, f"…its line as it was ({dline()!r})")
        p.call("boardDrag", "Essay outline", day(3), -1)
        check(p.wait(lambda: f"⏳ {day(3)}" in dline() and f"📅 {day(2)}" in dline() and dline().endswith("^d1"), 5),
              f"on a later day, its ⏳ is written and its 📅 stays ({dline()!r})")
        check(p.wait(lambda: "Essay outline" in cols().get(day(3), []), 5), f"…drawn there ({cols()})")
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next((n for n, r in enumerate(rows) if r.get("text") == "Essay outline"), -1))
        p.call("dashKey", LEFT, SHIFT)
        check(p.wait(lambda: "⏳" not in dline() and f"📅 {day(2)}" in dline(), 5),
              f"Shift+← onto its own day: ⏳ comes off, its line as written ({dline()!r})")
        p.call("dashKey", LEFT, SHIFT)
        check(p.wait(lambda: f"⏳ {day(1)}" in dline(), 5), f"…a day before it is due: ⏳ {day(1)} ({dline()!r})")
        shot("2-after")
    finally:
        p.close()


def card_rename_pass() -> None:
    """A task's words rewritten in its card (2026-12-07, Pedro: "this
    accent box over text does not look good"): Ctrl+E writes over the
    title where it stands, in its size, with nothing selected and the line
    under it (where it was written) below the words, not under them."""
    CTRL, KEY_E, KEY_RETURN, KEY_ESC, KEY_END = 0x04000000, 0x45, 0x01000004, 0x01000000, 0x01000011
    p = Page()
    try:
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "## Prep for the seminar\n\n"
                                            "- [ ] Experiment Design - Group Task 1\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Today's page.\n")
        p.open_fresh()
        p.resize(1406, 850)
        p.call("dash")
        rows = lambda: json.loads(p.call("dashRows"))  # noqa: E731
        at = lambda: next((n for n, r in enumerate(rows()) if r.get("text") == "Experiment Design - Group Task 1"), -1)  # noqa: E731
        check(p.wait(lambda: at() >= 0, 8), "the task has its row")
        p.call("dashFocus", at())
        p.call("dashKey", KEY_RETURN, 0)
        check(p.wait(lambda: json.loads(p.call("card"))["open"], 8), "Enter opens its card")
        def shot(name):
            if SHOTS:
                SHOTS.mkdir(parents=True, exist_ok=True)
                time.sleep(1.0)
                p.call("shot", str(SHOTS / f"card-{name}.png"))
                time.sleep(0.6)
        shot("1-title")
        check(p.call("cardKey", KEY_E, CTRL) == "true", "Ctrl+E in the card renames")
        head = lambda: json.loads(p.call("cardHead"))  # noqa: E731
        check(p.wait(lambda: head()["kind"] == "rename", 4), f"…its words open ({head()})")
        h = head()
        check(not h["titleVisible"] and h["fieldX"] == h["titleX"] and h["fieldSize"] == h["titleSize"],
              f"…written over the title where it stands, in its size ({h})")
        check(h["selected"] == "" and h["cursor"] == len(h["text"]), f"…nothing selected, the cursor after the words ({h})")
        check(h["crumbTop"] >= h["fieldBottom"], f"…the line under it below the words, not under them ({h})")
        shot("2-rename")
        p.call("cardType", "Experiment Design - Group Task 1 (draft)")
        check(p.wait(lambda: "- [ ] Experiment Design - Group Task 1 (draft)" in p.note(YDAY), 5),
              f"Enter writes the words on its line ({p.note(YDAY)!r})")
        p.call("talkKey", KEY_ESC, 0)
    finally:
        p.close()


def archive_pass() -> None:
    """Archived projects (2026-12-06, docs/explorations/archive): Del on a
    project asks first, on its row, and says what leaves the dashboard;
    Enter archives it (one `Archived:` line in its file), Esc keeps it and
    leaves the sidebar open. It folds under the list, out of Alt+digit, #
    and the dashboard's undated boxes; Ctrl+Z takes it back; Del on it in
    the fold brings it back. Letters typed and the switcher still reach
    it. A quiet project only says so."""
    KEY_DEL, KEY_RETURN, KEY_ESC, KEY_DOWN, KEY_Z, CTRL = 0x01000007, 0x01000004, 0x01000000, 0x01000015, 0x5a, 0x04000000
    p = Page()
    try:
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        pd.mkdir(parents=True, exist_ok=True)
        (pd / "thesis.md").write_text("# Master Thesis\n\n- Tag: `#thesis`\n")
        (pd / "msc1.md").write_text("# First Master Thesis\n\n- Tag: `#msc1`\n\nNotes from 2023.\n")
        (pd / "stats.md").write_text("# Statistics\n\n- Tag: `#stats`\n")
        long_ago = time.time() - 120 * 86400
        for f in ("thesis.md", "msc1.md", "stats.md"):
            os.utime(pd / f, (long_ago, long_ago))
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "# Thesis #thesis\n\n- [ ] read Moser\n\n"
                                             "# Old #msc1\n\n- [ ] an old note box\n- [ ] an old box with a day ⏳ 2030-01-07\n")
        p.open_fresh()
        p.call("sidebar")
        st = lambda: json.loads(p.call("archiveState"))  # noqa: E731
        check(p.wait(lambda: sorted(st()["current"]) == ["msc1", "stats", "thesis"], 10), f"three projects listed ({st()})")
        check(p.wait(lambda: st()["quiet"] == ["stats"]), f"the one with nothing for 60 days says it is quiet ({st()['quiet']})")
        check(st()["fold"] == -1, "nothing archived: no fold")
        shot = lambda name: (SHOTS.mkdir(parents=True, exist_ok=True), time.sleep(0.5), p.call("shot", str(SHOTS / f"archive-{name}.png")), time.sleep(0.6)) if SHOTS else None  # noqa: E731
        shot("1-quiet")

        p.call("sidePut", st()["current"].index("msc1"))
        check(p.call("sideKey", KEY_DEL, 0) == "true" and st()["asking"] == "msc1", f"Del on a project asks first ({st()})")
        check(p.wait(lambda: st()["cost"] == {"boxes": 1, "deadlines": 1}, 10),
              f"…and counts what leaves the dashboard and what stays ({st()['cost']})")
        shot("2-asking")
        check(p.call("sideKey", KEY_ESC, 0) == "true" and st()["asking"] == "" and st()["sidebar"]
              and "msc1" in st()["current"], f"Esc keeps it, and the sidebar stays open ({st()})")
        check("Archived" not in (pd / "msc1.md").read_text(), "…nothing written")

        p.call("sideKey", KEY_DEL, 0)
        check(p.call("sideKey", KEY_RETURN, 0) == "true" and "msc1" not in st()["current"]
              and st()["archived"] == [f"msc1|{dt.date.today().isoformat()}"], f"Enter archives it ({st()})")
        check(p.wait(lambda: f"- Archived: {dt.date.today().isoformat()}" in (pd / "msc1.md").read_text()),
              f"…one line in its file ({(pd / 'msc1.md').read_text()!r})")
        check(st()["at"] in ("thesis", "stats") and st()["fold"] == 3 and st()["undo"],
              f"…the keys on the next current row, the fold under the list, undo offered ({st()})")
        check("archived" in p.call("hint") and ("Cmd+Z" if MAC_KEYS else "Ctrl+Z") in p.call("hint"), f"…and it says how to take it back ({p.call('hint')!r})")
        titles = json.loads(p.call("dashTitles"))
        check("an old note box" not in titles and "an old box with a day" in titles and "read Moser" in titles,
              f"its undated box leaves the dashboard, its dated one stays ({titles})")
        shot("3-archived")

        check(p.call("sideKey", KEY_Z, CTRL) == "true" and p.wait(lambda: "msc1" in st()["current"]),
              f"Ctrl+Z brings it back ({st()})")
        check(p.wait(lambda: "Archived" not in (pd / "msc1.md").read_text()), "…its line taken out")
        p.call("sidePut", st()["current"].index("msc1"))
        p.call("sideKey", KEY_DEL, 0)
        p.call("sideKey", KEY_RETURN, 0)
        check(p.wait(lambda: "Archived:" in (pd / "msc1.md").read_text()), "archived again")

        p.call("sidePut", st()["fold"])
        check(p.call("sideKey", KEY_RETURN, 0) == "true" and st()["open"], "Enter on the fold opens it")
        p.call("sideKey", KEY_DOWN, 0)
        check(st()["at"] == "msc1", f"↓ onto the archived project ({st()})")
        shot("4-fold")
        check(p.call("sideKey", KEY_DEL, 0) == "true" and "msc1" in st()["current"] and st()["asking"] == "",
              f"Del on an archived one brings it back at once, no question ({st()})")
        check(p.wait(lambda: "Archived" not in (pd / "msc1.md").read_text()), "…its line out")
        p.call("sideKey", KEY_Z, CTRL)
        check(p.wait(lambda: "msc1" not in st()["current"] and "Archived:" in (pd / "msc1.md").read_text()),
              f"…and Ctrl+Z archives it again ({st()})")

        # The mouse's ways (2026-12-06, the archive polish): an archive box on
        # the hovered row, the question's two buttons, Undo on the fold, and
        # restore on a hovered archived row.
        today = dt.date.today().isoformat()
        check(p.call("sideHover", "proj:thesis") == "true", "the pointer on a project's row")
        time.sleep(0.3)
        shot("5-hover")
        check(p.call("sideAction", "proj:thesis") == "true" and p.wait(lambda: st()["asking"] == "thesis"),
              f"…its archive box shows, and a click on it asks first ({st()})")
        p.call("sideHoverOff")
        shot("6-asking-mouse")
        time.sleep(0.6)              # apart from the last click: no double click
        check(p.call("sideButton", "proj:thesis", "Keep") == "true" and st()["asking"] == "" and "thesis" in st()["current"],
              f"…Keep keeps it ({st()})")
        # Apart, so no two clicks make a double click.
        time.sleep(0.6)
        p.call("sideHover", "proj:thesis")
        p.call("sideAction", "proj:thesis")
        time.sleep(0.6)
        check(p.call("sideButton", "proj:thesis", "Archive") == "true" and p.wait(lambda: "thesis" not in st()["current"]),
              f"…Archive archives it ({st()})")
        check(p.wait(lambda: f"- Archived: {today}" in (pd / "thesis.md").read_text()), "…its line written")
        shot("7-undo")
        time.sleep(0.6)
        check(p.call("sideAction", "fold") == "true" and p.wait(lambda: "thesis" in st()["current"]),
              f"Undo on the fold brings it back ({st()})")
        check(p.wait(lambda: "Archived" not in (pd / "thesis.md").read_text()), "…its line taken out")
        time.sleep(0.6)
        if not st()["open"]:
            check(p.call("sideClick", "fold") == "true" and p.wait(lambda: st()["open"]), f"a click on the fold opens it ({st()})")
        time.sleep(0.5)              # the list done moving to show the fold
        check(p.call("sideHover", "away:msc1") == "true", "the pointer on an archived row")
        time.sleep(0.3)
        shot("8-restore-hover")
        time.sleep(0.6)
        check(p.call("sideAction", "away:msc1") == "true" and p.wait(lambda: "msc1" in st()["current"]),
              f"…its restore box brings it back ({st()})")
        check(p.wait(lambda: "Archived" not in (pd / "msc1.md").read_text()), "…its line out")
        p.call("sideHoverOff")
        p.call("archiveSet", "msc1", today)
        check(p.wait(lambda: "Archived:" in (pd / "msc1.md").read_text() and "msc1" not in st()["current"]), "msc1 archived again")

        p.call("sidePut", 0)
        p.call("sideType", "msc")
        check(st()["matches"] == ["msc1"], f"letters typed still find it ({st()['matches']})")
        p.call("sideKey", KEY_ESC, 0)
        check(st()["at"] == "msc1" and st()["open"], f"…and stopping there opens its fold, the keys on it ({st()})")

        p.call("sideKey", KEY_ESC, 0)
        p.call("cursorEnd")
        p.call("type", "\nmore on #ms")
        time.sleep(0.4)
        check("msc1" not in p.call("mention"), f"# no longer offers it ({p.call('mention')})")
        p.call("switcherOpen", "#msc")
        check(p.wait(lambda: json.loads(p.call("switcher"))["matches"] == ["msc1"]), f"the switcher still reaches it ({p.call('switcher')})")
        # Inside an archived project: it says so, and Restore names its key.
        p.call("switcherKey", KEY_ESC, 0)
        p.call("sidebar")
        time.sleep(0.4)
        if not st()["open"]:
            p.call("sideClick", "fold")
            time.sleep(0.5)
        check(p.call("sideClick", "away:msc1") == "true", "a click on an archived row opens it")
        time.sleep(0.6)
        shot("9-inside")
        check(p.call("sideButton", "", "Restore") == "true" and p.wait(lambda: "msc1" in st()["current"]),
              f"…and Restore in its header brings it back ({st()})")
        check(p.wait(lambda: "Archived" not in (pd / "msc1.md").read_text()), "…its line out")
    finally:
        p.close()


def fonts_pass() -> None:
    """Settings' font lists (2026-12-05; Faces.js): "System" first, then
    the page's own, then one row a family; System taken follows the
    desktop's face; a variant typed for is found; Backspace goes back to
    the page's own. tests/tst_faces.qml has the families themselves."""
    CTRL, KEY_COMMA, KEY_RETURN, KEY_UP, KEY_ESC, KEY_BACKSPACE = 0x04000000, 0x2c, 0x01000004, 0x01000013, 0x01000000, 0x01000003
    p = Page()
    settings_json = p.tmp / "config" / "longhand" / "settings.json"
    fonts = lambda: json.loads(p.call("fonts"))  # noqa: E731
    saved = lambda: json.loads(settings_json.read_text()) if settings_json.exists() else {}  # noqa: E731
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Plan for the week.\n")
        p.open_fresh()
        check(p.call("pageKey", KEY_COMMA, CTRL) == "true" and p.call("settingsOpen") == "true", "Ctrl+, opens settings")
        own = fonts()["family"]
        p.call("settingsPick", "font")
        p.call("settingsKey", KEY_RETURN, 0)
        f = fonts()
        check(f["picking"] == "font" and [r["label"] for r in f["rows"][:2]] == ["System", "The page's own"]
              and f["focus"] == 1, f"the writing font's list: System, then the page's own, in use ({f['rows'][:3]}, {f['focus']})")
        labels = [r["label"] for r in f["rows"]]
        check(len(labels) == len(set(labels)), f"…one row a family ({labels})")
        # ↑ to System, Enter takes it.
        p.call("settingsKey", KEY_UP, 0)
        check(fonts()["focus"] == 0, "↑: System")
        p.call("settingsKey", KEY_RETURN, 0)
        check(p.wait(lambda: saved().get("font") == "system"), f"…Enter keeps \"system\" in settings.json ({saved()})")
        f = fonts()
        check(f["family"] == f["system"] and f["shown"] == "System · " + f["systemName"] and f["systemName"] not in ("", "monospace"),
              f"…the note is in the system's face, and the row says which ({f['family']}, {f['shown']})")
        # The code font: System is its own, a single row.
        f = fonts()
        check(f["codeShown"].startswith("System · ") and f["code"] == f["systemCode"],
              f"an unchosen code font is the system's monospace, and says so ({f['codeShown']}, {f['code']})")
        p.call("settingsPick", "codeFont")
        p.call("settingsKey", KEY_RETURN, 0)
        f = fonts()
        check(f["picking"] == "codeFont" and f["rows"][0]["label"] == "System" and f["focus"] == 0
              and "The page's own" not in [r["label"] for r in f["rows"]],
              f"…its list: System first and in use, no second row the same ({f['rows'][:3]})")
        p.call("settingsKey", KEY_ESC, 0)
        # Backspace on the writing font: back to the page's own.
        p.call("settingsPick", "font")
        p.call("settingsKey", KEY_BACKSPACE, 0)
        check(p.wait(lambda: "font" not in saved()) and fonts()["family"] == own,
              f"Backspace: the page's own again ({fonts()['family']}, {saved()})")
    finally:
        p.close()


def theme_edit_pass() -> None:
    """Your own theme's colours, changed in Settings (2026-12-09; Page.qml
    editTheme, themes/README.md): Ctrl+E on a theme makes your own from it
    and opens its colours; ↑↓ pick one, Enter opens its sliders, ←→ move
    the one picked and the theme's file follows, the page with it; Ctrl+Z
    takes it back; # types a hex; Del gives a key back to the page; Tab
    edits the other mode; Esc steps out. Off Omarchy here (the host's
    list); on Omarchy the same functions, the page watching the file."""
    W, H = int(os.environ.get("LAPTOP_W", "1406")), int(os.environ.get("LAPTOP_H", "850"))
    CTRL, SHIFT = 0x04000000, 0x02000000
    ENTER, ESC, TAB, UP, DOWN, LEFT, RIGHT, DEL = 0x01000004, 0x01000000, 0x01000001, 0x01000013, 0x01000015, 0x01000012, 0x01000014, 0x01000007
    # The page's own colours from the theme picked, not from an Omarchy
    # colors.toml, which would win over it (themes/README.md).
    p = Page(omarchy_colors=False)
    st = lambda: json.loads(p.call("themeEditState"))  # noqa: E731
    key = lambda k, m=0, t="": p.call("themeEditKey", k, m, t) == "true"  # noqa: E731
    own = p.tmp / "config" / "longhand" / "themes"

    def shot(name):
        if not SHOTS:
            return
        SHOTS.mkdir(parents=True, exist_ok=True)
        time.sleep(0.8)
        p.call("shot", str(SHOTS / f"theme-edit-{name}.png"))
        time.sleep(0.6)

    def filed(mode):
        f = own / "catppuccin-mine" / f"{mode}.toml"
        return {k: v.lower() for k, v in re.findall(r'^\s*([a-z_]+)\s*=\s*"(#[0-9A-Fa-f]{6})"', f.read_text(), re.M)} if f.exists() else {}
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Plan for the week.\n")
        p.open_fresh()
        p.resize(W, H)
        if p.call("themesHere") != "true" and not p.wait(lambda: int(p.call("themesListed")) > 1, 3):
            check(False, "a theme list to make one from")
            return
        p.call("settings")
        p.call("settingsPick", "theme")
        p.call("settingsKey", ENTER, 0)
        p.call("themeTry", "catppuccin")
        check(key(0x45, CTRL), "Ctrl+E on Catppuccin")
        check(p.wait(lambda: st()["editing"], 8), f"…makes your own from it and opens its colours ({st()['id']}, {st()['name']})")
        s0 = st()
        check(s0["id"] == "catppuccin-mine" and s0["kept"] == "catppuccin-mine" and s0["both"] and s0["rows"] == 15
              and s0["row"] == 0 and not s0["open"], f"…its own, kept, both modes, 15 colours, Paper picked ({s0})")
        mode = "dark" if s0["dark"] else "light"
        check(s0["sampleBg"] == filed(mode)["background"] and (not p.qt or s0["pageBg"] == filed(mode)["background"]),
              f"…the note beside and the page drawn in it ({s0['sampleBg']}, {s0['pageBg']})")
        check("pick a colour" in s0["foot"] and "Esc back to the themes" in s0["foot"], f"…the foot says its keys ({s0['foot']})")
        shot("1-colours")
        # ↓↓ to the accent, Enter opens it.
        key(DOWN); key(DOWN)
        check(st()["key"] == "accent", f"↓↓: the accent ({st()['key']})")
        check(key(ENTER) and st()["open"] and st()["part"] == 0 and st()["panel"], "Enter opens it, on its hue")
        was = filed(mode)["accent"]
        check(st()["shown"] == was and "on the paper" in st()["says"], f"…its colour and what the page makes of it ({st()['says']})")
        shot("2-accent-open")
        h0 = st()["hsl"][0]
        check(key(RIGHT, SHIFT) and abs(((st()["hsl"][0] - h0) % 360) - 10) < 1.01, f"Shift+→: the hue by ten ({h0} → {st()['hsl'][0]})")
        moved = st()["keys"]["accent"]
        check(moved != was and st()["sampleH1"] != s0["sampleH1"], f"…the note beside at once ({was} → {moved}, H1 {st()['sampleH1']})")
        check(p.wait(lambda: filed(mode).get("accent") == moved, 4), f"…the file a moment later ({filed(mode).get('accent')})")
        check(p.wait(lambda: st()["pageAccent"] == moved, 4), f"…and the page itself ({st()['pageAccent']})")
        key(DOWN); key(DOWN)
        l0 = st()["hsl"][2]
        for _ in range(5):
            key(LEFT)
        check(st()["part"] == 2 and round(st()["hsl"][2]) == round(l0) - 5, f"↓↓ to lightness, ← five times: 5% darker ({l0} → {st()['hsl'][2]})")
        p.call("themeEditDrag", 1, 20)
        check(st()["part"] == 1 and round(st()["hsl"][1]) == 20 and st()["field"] == st()["keys"]["accent"],
              f"a drag on saturation sets it, the hex box with it ({st()['hsl'][1]}, {st()['field']})")
        shot("3-accent-moved")
        check(key(0x5a, CTRL) and st()["keys"]["accent"] != was and st()["keys"]["accent"] != moved,
              f"Ctrl+Z takes back the drag, a step of its own ({st()['keys']['accent']})")
        check(key(0x5a, CTRL) and st()["keys"]["accent"] == was and p.wait(lambda: filed(mode).get("accent") == was, 4),
              f"…again: the keys moved while it was open, one step; the accent as it was, in the file too ({filed(mode).get('accent')})")
        # # types its hex.
        check(key(0x23, 0, "#") and st()["part"] == 3 and p.wait(lambda: st()["fieldFocus"], 2), "# goes to its hex, the box typed in")
        p.call("themeEditType", "#2a5bd7")
        check(st()["keys"]["accent"] == "#2a5bd7", f"…six digits typed are taken as they are typed ({st()['keys']['accent']})")
        p.call("themeEditType", "#36c")
        check(st()["keys"]["accent"] == "#2a5bd7", "…three, maybe the start of six, wait for Enter")
        shot("4-hex")
        check(p.call("themeEditFieldKey", ENTER, 0) == "true" and not st()["open"] and st()["keys"]["accent"] == "#3366cc",
              "…Enter takes them (#3366cc) and closes the colour")
        check(p.wait(lambda: filed(mode).get("accent") == "#3366cc", 4), "…into the file")
        # Enter on what is not a colour: said, the colour still open to put it right.
        key(0x23, 0, "#")
        p.call("themeEditType", "#zz")
        check(p.call("themeEditFieldKey", ENTER, 0) == "true" and st()["open"] and st()["keys"]["accent"] == "#3366cc",
              "Enter on what is no colour: nothing taken, the colour still open")
        check(p.call("themeEditFieldKey", ESC, 0) == "true" and not st()["open"], "…Esc closes it as it was")
        # Del: the page's own.
        key(DOWN); key(DOWN)
        check(st()["key"] == "dark_foreground", f"↓↓: the faint words ({st()['key']})")
        check(key(DEL) and "dark_foreground" not in st()["keys"] and st()["says"].startswith("the page's own"),
              f"Del gives it back to the page ({st()['says']})")
        check(p.wait(lambda: "dark_foreground" not in filed(mode), 4), "…its key out of the file")
        # Tab: the other mode, its own file.
        other = "light" if mode == "dark" else "dark"
        before_other, before_mode = filed(other), filed(mode)
        check(key(TAB) and st()["dark"] == (other == "dark") and st()["sampleBg"] == before_other["background"],
              f"Tab: the {other} colours, the note beside in them ({st()['sampleBg']})")
        p.call("themeEditClick", 0)
        check(st()["open"] and st()["key"] == "background", "a click on Paper opens it")
        check(key(DEL) and "background" in st()["keys"] and filed(other).get("background"),
              "Del on Paper: the paper stays (a theme of one colors.toml left the list without it)")
        key(DOWN); key(DOWN)
        key(RIGHT, SHIFT)
        check(p.wait(lambda: filed(other).get("background") not in (None, before_other["background"]), 4)
              and filed(mode) == {k: v for k, v in before_mode.items()},
              f"…a change there is the {other} file's alone ({filed(other).get('background')})")
        shot("5-other-mode")
        # Esc, Esc: out of the colour, out of the editor, still on it.
        key(ESC)
        check(not st()["open"] and st()["editing"], "Esc closes the colour")
        key(ESC)
        check(not st()["editing"] and st()["view"] == "theme" and st()["kept"] == "catppuccin-mine", "…Esc again: the list, on your own")
        check(key(0x45, CTRL) and st()["editing"] and st()["id"] == "catppuccin-mine" and not (own / "catppuccin-mine-2").exists(),
              "Ctrl+E on your own opens its colours, no copy made")
        key(ESC)
        p.call("themeTry", "longhand")
        check(not json.loads(p.call("themeState"))["shown"] == "catppuccin-mine", "the list still walks")
        key(ESC)
    finally:
        p.close()


def text_pdf(path: pathlib.Path, title: str, pages: int = 3) -> None:
    """A small PDF with words on its pages (a title, then lines of text),
    written by hand so the reader and the peek's first page have something
    to draw. Test words only, not a real paper's."""
    line = "This page stands in for a paper in the live page test. It has lines of words, nothing more."
    objs = ["<< /Type /Catalog /Pages 2 0 R >>", None, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    kids = []
    for n in range(pages):
        rows = [f"BT /F1 20 Tf 72 720 Td ({title}) Tj ET" if n == 0 else ""]
        rows += [f"BT /F1 10 Tf 72 {680 - 16 * i} Td ({line}) Tj ET" for i in range(36)]
        rows.append(f"BT /F1 9 Tf 300 40 Td ({n + 1}) Tj ET")
        stream = "\n".join(r for r in rows if r)
        objs.append(f"<< /Length {len(stream)} >>\nstream\n{stream}\nendstream")
        objs.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents {len(objs)} 0 R >>")
        kids.append(f"{len(objs)} 0 R")
    objs[1] = f"<< /Type /Pages /Kids [{' '.join(kids)}] /Count {pages} >>"
    out, offs = "%PDF-1.4\n", []
    for i, o in enumerate(objs):
        offs.append(len(out))
        out += f"{i + 1} 0 obj\n{o}\nendobj\n"
    xref = len(out)
    out += f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n" + "".join(f"{o:010d} 00000 n \n" for o in offs)
    out += f"trailer\n<< /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n"
    path.write_bytes(out.encode("latin-1"))


def cite_library(p, real_pdf: bool = False) -> pathlib.Path:
    """A Zotero library as last read (Zotero closed): Gero 1996 with its PDF
    here, two more papers; a project, #adaptable. Returns the PDF's path."""
    data = p.tmp / "Zotero"
    paper = data / "storage" / "ATTAAAAA" / "Gero - 1996 - Design prototypes.pdf"
    paper.parent.mkdir(parents=True)
    if real_pdf:
        text_pdf(paper, "Design prototypes (a stand-in)")
    else:
        paper.write_bytes(b"%PDF-1.4\n%%EOF\n")
    cfg = json.loads(p.cfg_file.read_text())
    cfg["zotero"] = {"url": "http://127.0.0.1:9/api", "dir": data.as_posix()}
    p.cfg_file.write_text(json.dumps(cfg))

    def it(key, title, authors, year, colls, cite, pdfs=(), venue=""):
        return {"key": key, "type": "journalArticle", "title": title, "authors": authors, "year": year, "doi": "", "url": "",
                "venue": venue, "collections": colls, "given": "", "citekey": cite, "pdfs": list(pdfs), "pages": [], "links": [],
                "label": f"{authors} {year}"}
    lib = {"shape": 5, "version": "3", "dir": str(data),
           "collections": {"COLLAAAA": {"key": "COLLAAAA", "name": "Adaptable Design", "parent": ""}},
           "items": {"ITEMAAAA": it("ITEMAAAA", "Design prototypes", "Gero", "1996", ["COLLAAAA"], "gero1996design", ["ATTAAAAA"],
                                    "AI Magazine" if real_pdf else ""),
                     "ITEMBBBB": it("ITEMBBBB", "Towards a theory of designing as situated acts", "Gero", "2002", [], ""),
                     "ITEMCCCC": it("ITEMCCCC", "The core of design thinking", "Dorst", "2011", ["COLLAAAA"], "dorst2011core")},
           "pdfs": {"ATTAAAAA": {"key": "ATTAAAAA", "item": "ITEMAAAA", "path": paper.as_posix(), "synced": True, "url": ""}}}
    (p.state / "longhand" / "zotero.json").write_text(json.dumps(lib))
    projs = p.vault / "agents" / "longhand" / "knowledge" / "projects"
    projs.mkdir(parents=True, exist_ok=True)
    (projs / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
    return paper


def get_all_pass() -> None:
    """All of To get with one key (2026-12-08; docs/zotero.md, Next 1):
    Alt+A inside a project gets every PDF of To get into Zotero at once,
    nothing opened; one the web gives moves to the Shelf, one behind a
    sign-in waits for the person (its row and card say so, Enter opens its
    page), a paper of the project folder's .bib gets its PDF beside the
    .bib, and one line says what came and what waits. Against the
    stand-in for Zotero's local API and the web of tests/test_getpdf.py."""
    from test_getpdf import World, serve as serve_world, pdf_bytes
    ALT, ENTER = 0x08000000, 0x01000004
    p = Page()
    try:
        data = p.tmp / "Zotero"
        filler = ["Abstract. " + "Products that adapt to changing needs are studied here at length. " * 4] * 3
        web = {"lost.pdf": pdf_bytes(p.tmp, "lost.pdf", ["Modularity in adaptable", "machines", *filler]), "wall": 403,
               "bib.pdf": pdf_bytes(p.tmp, "bib.pdf", ["Reconfigurable product", "platforms", *filler])}
        world = World(data, web)
        base = serve_world(world)
        world.base = base + "/api"
        world.tops = [t for t in world.tops if t["key"] in ("ITEMLOST", "ITEMWALL")]
        for a in world.atts:
            a["data"]["url"] = base + "/web/" + a["data"]["url"][4:]
        cfg = json.loads(p.cfg_file.read_text())
        cfg["zotero"] = {"url": world.base, "dir": data.as_posix()}
        p.cfg_file.write_text(json.dumps(cfg))
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        pd.mkdir(parents=True, exist_ok=True)
        (pd / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "# Reading #adaptable\n\nTo read.\n")
        # A paper of the project folder's own bibliography, not in Zotero.
        folder = p.vault / "projects" / "adaptable"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "references.bib").write_text(
            "@article{koren2024reconfigurable,\n  author = {Koren, Yoram},\n  title = {Reconfigurable product platforms},\n"
            f"  year = {{2024}},\n  url = {{{base}/web/bib.pdf}}\n}}\n")
        p.open_fresh()
        p.call("sidebar")
        st = lambda: json.loads(p.call("archiveState"))  # noqa: E731
        check(p.wait(lambda: "adaptable" in st()["current"], 10), f"the project is listed ({st()})")
        p.call("openProject", st()["current"].index("adaptable"))
        rows = lambda: json.loads(p.call("projectRows"))["rows"]  # noqa: E731
        check(p.wait(lambda: "fold|fold:get" in rows(), 15), f"its To get fold: two of Zotero, one of the .bib ({rows()})")
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            p.call("projectPick", "fold:get")
            p.call("projectOpenRow")
            p.call("projectPick", "z:bib:koren2024reconfigurable")
            time.sleep(0.8)
            p.call("shot", str(SHOTS / "getall-0-bib.png"))
            p.call("projectPick", "fold:get")
            p.call("projectOpenRow")
        check(p.call("sideKey", 0x41, ALT) == "true", "Alt+A inside the project")
        gets = lambda: json.loads(p.call("zoteroGets"))  # noqa: E731
        check(p.wait(lambda: p.call("hint").startswith("1 PDF into Zotero and on the Shelf"), 60),
              f"…one line says what came and what waits ({p.call('hint')!r})")
        check("1 needs your browser: Enter on it" in p.call("hint"), f"…the one behind a sign-in, for Enter ({p.call('hint')!r})")
        check("1 PDF saved beside its bibliography" in p.call("hint") and (folder / "koren2024reconfigurable.pdf").is_file(),
              f"…the .bib's paper saved beside it, named by its key ({p.call('hint')!r})")
        check(p.wait(lambda: any(r.startswith("fold|fold:shelf") or r.startswith("paper|p:") or r.startswith("read|") for r in rows()), 15)
              and (data / "storage" / "ATTLOSTX").is_dir(),
              f"…the PDF the web gave is in Zotero, the paper on the Shelf ({rows()})")
        g = gets()
        check(g.get("ITEMWALL", {}).get("state") == "browser" and "ITEMLOST" not in g,
              f"…the one behind a sign-in waits for the person ({g})")
        check("needs your browser" in p.call("rowSaid", "ITEMWALL"), f"…and its row says so ({p.call('rowSaid', 'ITEMWALL')!r})")
        # What to tidy in Zotero (2026-12-08, Next 2): both articles lack a
        # DOI; the one on the Shelf now too, the .bib's paper never.
        check(p.wait(lambda: "fold|fold:tidy" in rows(), 10), f"a To tidy in Zotero fold ({rows()})")
        p.call("projectPick", "fold:tidy")
        p.call("projectOpenRow")
        check(p.wait(lambda: {"paper|t:ITEMLOST", "paper|t:ITEMWALL"} <= set(rows()), 10)
              and not any("koren" in r for r in rows() if r.startswith("paper|t:")),
              f"…its papers, Zotero's only ({rows()})")
        if SHOTS:
            p.call("projectPick", "t:ITEMWALL")
            time.sleep(0.8)
            p.call("shot", str(SHOTS / "tidy-0-card.png"))
        p.call("projectPick", "fold:tidy")
        p.call("projectOpenRow")
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            p.call("projectPick", "fold:get")
            p.call("projectOpenRow")
            p.call("projectPick", "z:ITEMWALL")
            time.sleep(0.8)
            p.call("shot", str(SHOTS / "getall-1-after.png"))
            time.sleep(0.6)
    finally:
        p.close()


def add_paper_pass() -> None:
    """A paper added by its DOI (2026-12-08; agent/addpaper.py), in a card
    (2026-12-09, Pedro: "but where do I paste the DOI?"): Alt+N inside the
    project opens it, its field filled in when a DOI was copied; pasted, it
    says what it found and where it goes; Enter adds it to the project's
    Zotero collection and gets its PDF, which opens, and the project lists
    it under Just added. Against the stand-in for Zotero, doi.org and the
    web of tests/test_getpdf.py."""
    from test_getpdf import World, serve as serve_world, pdf_bytes
    ALT = 0x08000000
    # doi.org and OpenAlex stood in for before the page starts: its runs
    # take the page's environment.
    own = pathlib.Path(tempfile.mkdtemp(prefix="page-add-paper-"))
    data = own / "Zotero"
    filler = ["Abstract. " + "Products that adapt to changing needs are studied here at length. " * 4] * 3
    web = {"reconf.pdf": pdf_bytes(own, "reconf.pdf", ["Reconfigurable product platforms", *filler])}
    world = World(data, web)
    base = serve_world(world)
    world.base = base + "/api"
    # A look that says what it found a second before it ends, as on a slow
    # Windows runner (2026-12-09): Enter then must still add it.
    os.environ.update(LONGHAND_DOI_URL=base + "/doi", LONGHAND_OPENALEX_URL=base + "/openalex", LONGHAND_EUROPEPMC_URL=base + "/epmc",
                      LONGHAND_TEST_LINGER="1.5")
    try:
        p = Page()
    finally:
        for k in ("LONGHAND_DOI_URL", "LONGHAND_OPENALEX_URL", "LONGHAND_EUROPEPMC_URL", "LONGHAND_TEST_LINGER"):
            os.environ.pop(k, None)
    try:
        world.tops = [t for t in world.tops if t["key"] == "ITEMLOST"]
        world.atts = [a for a in world.atts if a["data"]["parentItem"] == "ITEMLOST"]
        world.dois["10.9999/reconf"] = {"type": "article-journal", "title": "Reconfigurable product platforms", "DOI": "10.9999/reconf",
                                        "author": [{"family": "Koren", "given": "Yoram"}], "issued": {"date-parts": [[2024]]},
                                        "container-title": "Journal of Platforms"}
        world.free["10.9999/reconf"] = base + "/web/reconf.pdf"
        cfg = json.loads(p.cfg_file.read_text())
        cfg["zotero"] = {"url": world.base, "dir": data.as_posix()}
        p.cfg_file.write_text(json.dumps(cfg))
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        pd.mkdir(parents=True, exist_ok=True)
        (pd / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "# Reading #adaptable\n\nTo read.\n")
        p.open_fresh()
        p.call("sidebar")
        st = lambda: json.loads(p.call("archiveState"))  # noqa: E731
        check(p.wait(lambda: "adaptable" in st()["current"], 10), f"the project is listed ({st()})")
        p.call("openProject", st()["current"].index("adaptable"))
        ad = lambda: json.loads(p.call("addState"))  # noqa: E731
        # For the mouse too: a row of its own in the project's list, its key on it.
        check(p.wait(lambda: ad()["offered"], 10), f"the project offers Add a paper as a row ({ad()})")
        # Nothing to find a paper by on the clipboard: the card, its field
        # empty and taking the keys, saying what to paste there.
        p.call("clip", "just a sentence I was writing")
        check(p.call("sideKey", 0x4E, ALT) == "true" and p.wait(lambda: ad()["shown"], 5),
              f"Alt+N opens the card to add a paper ({ad()})")
        a = ad()
        check(a["text"] == "" and a["phase"] == "" and a["focus"] and a["enter"] == "Find it",
              f"…its field empty (a sentence is no paper), and the keys in it ({a})")
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(0.6)
            p.call("shot", str(SHOTS / "add-paper-1-empty.png"))
        # Pasted into it: looked up at once, what it found and where it
        # goes said before anything is written to Zotero.
        n = len(world.tops)
        p.call("addType", "https://doi.org/10.9999/reconf")
        check(p.wait(lambda: ad()["phase"] == "found", 30), f"a DOI pasted into the field: looked up ({ad()})")
        a = ad()
        check(a["state"] == "new" and a["title"] == "Reconfigurable product platforms" and a["collection"] == "Adaptable Design"
              and a["enter"] == "Add to Zotero" and len(world.tops) == n,
              f"…its title, where it goes, and Enter's words; nothing in Zotero yet ({a})")
        if SHOTS:
            time.sleep(0.6)
            p.call("shot", str(SHOTS / "add-paper-2-found.png"))
        p.call("addEnter")
        check(p.wait(lambda: len(world.tops) == n + 1, 30), f"Enter: the paper is added to Zotero ({ad()})")
        new = world.tops[-1]["data"] if len(world.tops) > n else {}
        check(new.get("title") == "Reconfigurable product platforms" and new.get("collections") == ["COLLAAAA"],
              f"…as doi.org has it, in the project's collection ({new})")
        check(p.wait(lambda: any(s.startswith("✓ Added to Zotero") for s in ad()["steps"]), 10),
              f"…its steps said on the card as they pass ({ad()['steps']})")
        check(p.wait(lambda: str(p.call("pdfOpen")).endswith(".pdf") and "storage" in str(p.call("pdfOpen")), 60),
              f"…its PDF got into Zotero, and opened ({p.call('pdfOpen')!r}, {ad()})")
        check(p.wait(lambda: not ad()["open"], 5), f"…and the card goes once it is open ({ad()})")
        check(p.wait(lambda: any(t.startswith("on the Shelf · new in Zotero · today") for t in ad()["rows"]), 15),
              f"the project lists it under Just added: where it is, how it came, when ({ad()['rows']})")
        # The same DOI again: the project has it, nothing added; Esc closes.
        p.call("clip", "10.9999/reconf")
        p.call("sideKey", 0x4E, ALT)
        check(p.wait(lambda: ad()["phase"] == "found", 30) and ad()["state"] == "there" and ad()["enter"] == "Show it in the list",
              f"copied before Alt+N: filled in and looked up; the project has it already ({ad()})")
        p.call("addEsc")
        check(p.wait(lambda: not ad()["open"], 5) and len(world.tops) == n + 1, f"Esc closes it, nothing added ({ad()})")
        if SHOTS:
            time.sleep(0.6)
            p.call("shot", str(SHOTS / "add-paper-3-just-added.png"))
    finally:
        p.close()


def pdf_keys_pass() -> None:
    """A PDF of the vault Zotero and no .bib know (2026-12-09; agent/pdfkeys.py):
    opened, it is looked up by the DOI on its first page and its foot shows
    its key, a click copying [@key]; one with no DOI says so, and a click
    there opens a box to paste its DOI into; the key is then offered by @.
    Against the stand-in for doi.org of tests/test_getpdf.py."""
    from test_getpdf import World, serve as serve_world, pdf_bytes
    own = pathlib.Path(tempfile.mkdtemp(prefix="page-pdf-keys-"))
    world = World(own / "Zotero", {})
    base = serve_world(world)
    world.base = base + "/api"
    world.tops, world.atts = [], []
    world.dois["10.1609/aimag.v11i4.854"] = {"type": "article-journal", "DOI": "10.1609/aimag.v11i4.854",
                                            "title": "Design prototypes: a knowledge representation schema for design",
                                            "author": [{"family": "Gero", "given": "John S."}], "issued": {"date-parts": [[1990]]},
                                            "container-title": "AI Magazine"}
    world.dois["10.1016/j.destud.2011.07.006"] = {"type": "article-journal", "DOI": "10.1016/j.destud.2011.07.006",
                                                 "title": "The core of 'design thinking' and its application",
                                                 "author": [{"family": "Dorst", "given": "Kees"}], "issued": {"date-parts": [[2011]]}}
    os.environ.update(LONGHAND_DOI_URL=base + "/doi")
    try:
        p = Page()
    finally:
        os.environ.pop("LONGHAND_DOI_URL", None)

    def shot(name):
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(0.6)
            p.call("shot", str(SHOTS / f"pdf-key-{name}.png"))
    try:
        cfg = json.loads(p.cfg_file.read_text())
        cfg["zotero"] = {"url": world.base, "dir": (own / "Zotero").as_posix()}
        p.cfg_file.write_text(json.dumps(cfg))
        lit = p.vault / "projects" / "adaptable" / "literature"
        lit.mkdir(parents=True)
        filler = ["Abstract. " + "Products that adapt to changing needs are studied here at length. " * 4] * 3
        (lit / "gero.pdf").write_bytes(pdf_bytes(own, "gero.pdf", ["Design prototypes: a knowledge representation",
                                                                   "schema for design", "John S. Gero", "doi:10.1609/aimag.v11i4.854", *filler]))
        (lit / "dorst.pdf").write_bytes(pdf_bytes(own, "dorst.pdf", ["The core of design thinking and its application", *filler]))
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Reading\n\nAs \n")
        p.open_fresh()
        cite = lambda: json.loads(p.call("pdfCite") or "null") or {}  # noqa: E731
        p.call("openFile", "projects/adaptable/literature/gero.pdf", "false")
        check(p.wait(lambda: cite().get("word") == "·  @gero1990design", 30),
              f"a vault PDF opens and is given its key by the DOI on its first page, shown in its foot ({cite()})")
        check("Design prototypes" in cite()["tip"] and "Copy [@gero1990design]" in cite()["tip"],
              f"…its tip says what it was found to be, and that a click copies it ({cite()['tip']})")
        shot("1-found")
        p.call("pdfCiteClick", "false")
        time.sleep(0.3)
        check(not cite().get("asking"), f"…a click on a key copies it, no box opened ({cite()})")
        p.call("openFile", "projects/adaptable/literature/dorst.pdf", "false")
        check(p.wait(lambda: cite().get("word") == "·  no citation key: give its DOI", 30),
              f"one with no DOI on its pages says so in its foot ({cite()})")
        p.call("pdfCiteClick", "false")
        check(p.wait(lambda: cite().get("asking") and cite().get("focus"), 3), f"…a click opens a box to paste its DOI into ({cite()})")
        shot("2-give-doi")
        p.call("pdfCiteGive", "https://doi.org/10.1016/j.destud.2011.07.006")
        check(p.wait(lambda: cite().get("word") == "·  @dorst2011core", 30), f"…pasted: its key ({cite()})")
        shot("3-given")
        p.open_fresh()
        p.call("cursor", p.call("text").index("As ") + 3)
        p.call("type", "@dor")
        mention = lambda: json.loads(p.call("mention") or "null")  # noqa: E731
        check(p.wait(lambda: "@dorst2011core" in (mention() or []), 10), f"@ offers it to cite ({mention()})")
    finally:
        p.close()
        shutil.rmtree(own, ignore_errors=True)


def zotero_write_pass() -> None:
    """Your reading written into Zotero (2026-12-09; agent/zoteronotes.py): a
    mark on a PDF Zotero keeps becomes, a moment later, one note on its
    paper in Zotero, and the PDF's foot says it is there; a note changed in
    Zotero is left alone and said so. Against the stand-in for Zotero of
    tests/test_zoteronotes.py, never the person's own."""
    from test_zoteronotes import Noted
    from test_getpdf import att as zatt, item as zitem, pdf_bytes, serve as serve_world
    own = pathlib.Path(tempfile.mkdtemp(prefix="page-zotero-write-"))
    data = own / "Zotero"
    world = Noted(data, {})
    base = serve_world(world)
    world.base = base + "/api"
    world.tops = [zitem("ITEMREAD", "Can Pahl and Beitz be a model of designing?")]
    pdf = data / "storage" / "ATTREAD1" / "Jensen - 2021 - Can Pahl.pdf"
    pdf.parent.mkdir(parents=True)
    filler = ["Filler words about design processes and their models, at some length here."] * 4
    pdf.write_bytes(pdf_bytes(own, "read.pdf", ["Procedures are adapted to the task.", "Designers follow the model loosely.", *filler]))
    world.atts = [zatt("ATTREAD1", "ITEMREAD", pdf.name, md5="0" * 32)]
    p = Page()
    try:
        cfg = json.loads(p.cfg_file.read_text())
        cfg["zotero"] = {"url": world.base, "dir": data.as_posix()}
        p.cfg_file.write_text(json.dumps(cfg))
        p.open_fresh()
        p.call("openFile", pdf.as_posix(), "false")
        sent = lambda: json.loads(p.call("pdfSent") or "null") or {}  # noqa: E731
        check(p.wait(lambda: json.loads(p.call("pdf"))["ready"] and bool(json.loads(p.call("pdfMarks"))["read"].get("zotero")), 20)
              and sent().get("on"), f"a PDF Zotero keeps opens, known as Zotero's ({sent()})")
        check(sent().get("word") == "" and not world.notes, f"…nothing marked: nothing in its foot, nothing written ({sent()})")
        p.call("pdfMarkText", "0", "Procedures are adapted to the task.", "h")
        check(p.wait(lambda: len(world.notes) == 1, 30), f"a mark: a moment later, one note on the paper in Zotero ({sent()})")
        check(p.wait(lambda: sent().get("word") == "·  in Zotero ✓", 10), f"…and the foot says it is there ({sent()})")
        n = next(iter(world.notes.values()))["data"]
        check(n.get("parentItem") == "ITEMREAD" and "Procedures are adapted to the task." in n.get("note", ""),
              f"…under its paper, the highlight in it ({n.get('parentItem')})")
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(0.8)
            p.call("shot", str(SHOTS / "zotero-write-1-sent.png"))
        # Changed in Zotero: the next mark leaves it, and the foot says so.
        key = next(iter(world.notes))
        world.version += 1
        world.notes[key]["data"]["note"] += "<p>mine</p>"
        world.notes[key]["version"] = world.version
        p.call("pdfMarkText", "0", "Designers follow the model loosely.", "h")
        check(p.wait(lambda: sent().get("state") == "changed", 30) and "<p>mine</p>" in world.notes[key]["data"]["note"],
              f"a note changed in Zotero is left as it is; the foot says so ({sent()})")
        p.call("pdfSentClick", "true")
        check(p.wait(lambda: sent().get("state") == "sent" and "<p>mine</p>" not in world.notes[key]["data"]["note"], 30),
              f"…a right click writes Longhand's over it ({sent()})")
    finally:
        p.close()
        shutil.rmtree(own, ignore_errors=True)


def zotero_pdf_pass() -> None:
    """A PDF Zotero keeps (2026-12-08, Pedro: "Yes, any Zotero PDF"): what
    was marked in Zotero's own reader is drawn on its pages beside
    Longhand's, and the paper has its chat like one of the vault, kept as
    `zotero:<key>`. Against the stand-in for Zotero's local API of
    tests/test_zotero_chat.py."""
    from test_zotero_chat import Annotated
    from test_zotero import serve as serve_zotero
    from test_read import pdf as lined_pdf
    p = Page()
    try:
        data = p.tmp / "Zotero"
        fake = Annotated()
        _srv, url = serve_zotero(fake)
        eckert = data / "storage" / "ATTAAAAA" / "Eckert and Clarkson - 2003 - Can Pahl.pdf"
        lined_pdf(eckert, [["Designers follow the model only loosely.", "Procedures are adapted to the task."] + ["filler one"] * 8,
                           ["The second page says why.", "Models describe, they do not prescribe."] + ["filler two"] * 8])
        cfg = json.loads(p.cfg_file.read_text())
        cfg["zotero"] = {"url": url, "dir": data.as_posix()}
        p.cfg_file.write_text(json.dumps(cfg))
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        pd.mkdir(parents=True, exist_ok=True)
        (pd / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
        p.open_fresh()
        p.call("openFile", eckert.as_posix(), "false")
        z = lambda: json.loads(p.call("zoteroPdf"))  # noqa: E731
        check(p.wait(lambda: json.loads(p.call("pdf"))["ready"] and z()["annotations"] == 3, 20),
              f"a PDF Zotero keeps opens, with what was marked in Zotero's own reader ({z()})")
        check(p.wait(lambda: z()["drawn"] == 1, 10), f"…the highlight drawn on its first page, the drawing (no place) not ({z()})")
        check(z()["askable"] and z()["shown"] and z()["talk"] == "zotero:ATTAAAAA",
              f"…and the paper is the agent's to talk about, its chat kept by its Zotero key ({z()})")
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(1.0)
            p.call("shot", str(SHOTS / "zotero-pdf-0-marks.png"))
            time.sleep(0.6)
    finally:
        p.close()


def cite_pass() -> None:
    """Citing a paper while writing (2026-12-06; docs/zotero.md, "Citing";
    Cites.js): `[@` lists the library's papers, the note's project's first,
    narrowing as it is typed; Enter writes `[@key]` and closes the bracket,
    Tab writes `[@key, p. ]`; a citation is drawn letter for letter and its
    line still reads back as written after typing beside it; a key no
    paper has is not known; Alt+Enter opens a paper's PDF here, at its page.
    The library is Zotero's as last read (Zotero closed), as on a train."""
    ENTER, TAB, ESC, ALT = 0x01000004, 0x01000001, 0x01000000, 0x08000000
    p = Page()
    paper = cite_library(p)

    def shot(name):
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(0.5)
            p.call("shot", str(SHOTS / f"cite-{name}.png"))
            time.sleep(0.6)
    try:
        # A note citing only in the text, opened before anything read the
        # library (2026-12-09): its bare @key reads as the paper all the same.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\nAs @gero1996design shows\n")
        p.open_fresh()
        i = next(k for k, l in enumerate(p.lines()) if l.startswith("As "))
        check(p.wait(lambda: json.loads(p.call("citeViews", i)) == ["Gero (1996)"], 3),
              f"a note's bare @key reads as its paper when it opens ({p.call('citeViews', i)})")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\nThe procedure is adapted\n")
        p.open_fresh()
        p.call("cursor", p.call("text").index("is adapted") + len("is adapted"))
        p.call("type", " [@")
        cites = lambda: json.loads(p.call("cites") or "null")  # noqa: E731
        check(p.wait(lambda: (cites() or {}).get("loaded")), f"[@ lists the library's papers ({cites()})")
        c = cites()
        check(c and c["keys"][:2] == ["gero1996design", "dorst2011core"] and c["mine"][:2] == [True, True] and c["keys"][2] == "gero2002theory",
              f"…the note's project's papers first, then the rest ({c})")
        p.call("type", "ger")
        check(p.wait(lambda: (cites() or {}).get("keys") == ["gero1996design", "gero2002theory"]), f"…narrowed as the key is typed ({cites()})")
        shot("1-list")
        check(p.call("pageKey", ENTER, 0) == "true", "Enter takes the paper")
        line = lambda: next(l for l in p.lines() if l.startswith("The procedure"))  # noqa: E731
        check(p.wait(lambda: line() == "The procedure is adapted [@gero1996design]"), f"…written as [@key], the bracket closed ({line()!r})")
        check(cites() is None and p.call("cursorAt") == str(p.call("text").index("[@gero1996design]") + len("[@gero1996design]")),
              "…the list gone, the cursor after the bracket")
        i = p.lines().index(line())
        d = json.loads(p.call("drawn", i))
        shown = p.call("shown", i)
        views = json.loads(p.call("citeViews", i))
        check(d["rich"] and d["plain"] == line() and d["len"] == len(line()) and "letter-spacing:" in shown and views == ["(Gero 1996)"],
              f"a citation reads as it will print, (Gero 1996), over its letters, which read back as written ({d}, {views}, {shown[-160:]!r})")
        p.call("typeField", ". Then")
        check(p.wait(lambda: line() == "The procedure is adapted [@gero1996design]. Then"),
              f"…typing beside it keeps its square brackets on disk ({line()!r})")
        # Tab: a page to write.
        p.call("type", " [@dor")
        p.wait(lambda: (cites() or {}).get("keys") == ["dorst2011core"])
        check(p.call("pageKey", TAB, 0) == "true", "Tab takes the paper too")
        p.call("type", "12")
        check(p.wait(lambda: line().endswith("[@dorst2011core, p. 12]")), f"…and stands at its page ({line()!r})")
        p.call("cursor", p.call("text").index("p. 12]") + len("p. 12]"))
        check(p.call("citeKnown", "gero1996design") == "true" and p.call("citeKnown", "nobody2020") == "false",
              "a key the library has is known; one it has not, not")
        p.call("type", " [@")
        p.wait(lambda: cites() is not None)
        check(p.call("pageKey", ESC, 0) == "true" and cites() is None, "Esc closes the list, the words stay")
        p.call("backspace", 3)
        p.call("type", " Unknown [@nobody2020].")
        p.call("cursor", 0)
        i = p.lines().index(line())
        views = json.loads(p.call("citeViews", i))
        check(views[:2] == ["(Gero 1996)", "(Dorst 2011, p. 12)"] and "nobody2020" in views[2] and "color:" in views[2],
              f"…a locator kept, a key no paper has shown as written, faint ({views})")
        shot("2-drawn")
        # The cursor in the first citation: what it names, and Alt+Enter.
        at = p.call("text").index("[@gero1996design]") + 5
        p.call("cursor", at)
        here = lambda: json.loads(p.call("citeHere") or "null")  # noqa: E731
        check(p.wait(lambda: (here() or {}).get("label") == "Gero 1996"), f"the cursor in a citation: the paper it names ({here()})")
        shot("3-cursor-in")
        p.call("pageKey", ENTER, ALT)
        peeked = lambda: json.loads(p.call("peek") or "null")  # noqa: E731
        check(p.wait(lambda: (peeked() or {}).get("kind") == "paper") and p.call("pdfOpen") == "",
              f"Alt+Enter on it peeks first: the paper's card, nothing opened ({peeked()})")
        p.call("pageKey", ENTER, ALT)
        check(p.wait(lambda: (json.loads(p.call("beside") or "null") or {}).get("rel") == paper.as_posix()),
              f"…Alt+Enter again opens its PDF, as a tab ({p.call('beside')})")
        p.call("closeBeside")

        # One `@` for everything (2026-12-06, Pedro: "@, [@ and [[ … isn't
        # that a really bad experience?"): `@` lists projects, then papers,
        # then notes; Enter writes each the way the file keeps it.
        (p.vault / "Gero reading notes.md").write_text("# Gero\n")
        time.sleep(0.5)
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\n")
        p.open_fresh()
        p.call("cursorEnd")
        p.call("type", "As @ada")
        mention = lambda: json.loads(p.call("mention") or "null")  # noqa: E731
        check(p.wait(lambda: mention() == ["adaptable"]), f"@ still offers a project first ({mention()})")
        p.call("backspace", 3)
        p.call("type", "ger")
        check(p.wait(lambda: mention() == ["@gero1996design", "@gero2002theory", "[[Gero reading notes", "+ger"]),
              f"…and the papers and notes by that name, no [@ or [[ to remember; a new project last ({mention()})")
        check(json.loads(p.call("mentionWhy"))[0] == "in #adaptable", f"…each row saying why it is high ({p.call('mentionWhy')})")
        shot("4-one-at")
        check(p.call("pageKey", ENTER, 0) == "true", "Enter on a paper cites it")
        check(p.wait(lambda: p.lines()[-1] == "As [@gero1996design]"), f"…written [@key], as [@ would ({p.lines()[-1]!r})")
        p.call("type", " argues, see @gero")
        p.wait(lambda: "[[Gero reading notes" in (mention() or []))
        p.call("mentionPick", mention().index("[[Gero reading notes"), "false")
        check(p.wait(lambda: p.lines()[-1] == "As [@gero1996design] argues, see [[Gero reading notes]]"),
              f"…and Enter on a note links it, [[note]] ({p.lines()[-1]!r})")
        # `@` alone: what this moment points at (Mention.js): what the note
        # cites and tags first, the rest of its project after.
        p.call("type", " @")
        check(p.wait(lambda: set((mention() or [])[:4]) >= {"@gero1996design", "[[Gero reading notes", "adaptable"}),
              f"@ alone offers what the note already cites, links and its project ({mention()}, {p.call('mentionWhy')})")
        check("cited above" in json.loads(p.call("mentionWhy")), f"…saying so ({p.call('mentionWhy')})")
        shot("5-at-alone")
        p.call("backspace", 2)
        p.call("type", " @dor")
        p.wait(lambda: mention() == ["@dorst2011core"])
        check(p.call("pageKey", TAB, 0) == "true", "Tab on a paper cites it at a page")
        p.call("type", "7")
        check(p.wait(lambda: p.lines()[-1].endswith("[@dorst2011core, p. 7]")), f"…the page typed in place ({p.lines()[-1]!r})")
        # A line that is only a citation (2026-12-06, Pedro's screenshot: the
        # next line fell over it, the cursor after it a dot): a line's height,
        # the cursor a line high.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\n[@gero1996design]\nasdf\n")
        p.open_fresh()
        time.sleep(1.0)
        i = p.lines().index("[@gero1996design]")
        p.call("cursor", p.call("text").index("[@gero1996design]") + len("[@gero1996design]"))
        time.sleep(0.6)
        b, nxt = json.loads(p.call("rowBox", i)), json.loads(p.call("rowBox", i + 1))
        check(json.loads(p.call("citeViews", i)) == ["(Gero 1996)"] and b["field"] >= b["line"] - 1 and b["caret"] >= b["line"] * 0.6
              and nxt["y"] >= b["y"] + b["line"] - 1,
              f"a line that is only a citation is a line high, the cursor after it too, the next line below it ({b}, {nxt})")
        shot("6-cite-alone")
        # The mouse on it (2026-12-06, Pedro: "my mouse on top of @ for
        # notes work, not for papers"): its tip, and a click opens its card.
        if HOST == "qt":
            t6 = p.call("text")
            mid = json.loads(p.call("windowAt", t6.index("[@gero1996design]") + 5))
            p.call("__mouse", "move", mid["x"], mid["y"])
            check(p.wait(lambda: (json.loads(p.call("linkHover")) or {}).get("kind") == "cite", 2),
                  f"the mouse over a citation finds it ({p.call('linkHover')})")
            p.call("__mouse", "click", mid["x"], mid["y"])
            check(p.wait(lambda: p.call("peek") != "null", 3), f"…a click opens its card ({p.call('peek')[:120]})")
            p.call("pageKey", 0x01000000, 0)

        # (2026-12-06, Pedro's video): the hidden letters' width measured.
        check(p.wait(lambda: all(abs(g) <= 1 for g in json.loads(p.call("citeGaps", i)) or [9]), 3),
              f"…the cursor after it where its reading ends ({p.call('citeGaps', i)})")
        # One piece (2026-12-06, Pedro: the arrows go to its other side,
        # Backspace deletes the whole reference, never the inside shown).
        LEFT, RIGHT, BKSP, DEL = 0x01000012, 0x01000014, 0x01000003, 0x01000007
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\nAs [@gero1996design] argues\n")
        p.open_fresh()
        time.sleep(1.0)
        t0 = p.call("text")
        a0, b0 = t0.index("[@gero1996design]"), t0.index("[@gero1996design]") + len("[@gero1996design]")
        p.call("cursor", b0)
        p.call("noteKey", LEFT, 0)
        check(p.call("cursorAt") == str(a0), f"← after a citation: before it, over it whole ({p.call('cursorAt')} vs {a0})")
        p.call("noteKey", RIGHT, 0)
        check(p.call("cursorAt") == str(b0), f"→ before it: after it ({p.call('cursorAt')} vs {b0})")
        i = next(k for k, l in enumerate(p.lines()) if l.startswith("As "))
        check(json.loads(p.call("citeViews", i)) == ["(Gero 1996)"], f"…never opened to its key as the cursor passes ({p.call('citeViews', i)})")
        p.call("noteKey", BKSP, 0)
        check(p.wait(lambda: p.lines()[i] == "As  argues"), f"Backspace after it deletes it whole ({p.lines()[i]!r})")
        p.call("noteKey", 0x5a, 0x04000000)            # Ctrl+Z
        check(p.wait(lambda: p.lines()[i] == "As [@gero1996design] argues"), f"…Ctrl+Z brings it back ({p.lines()[i]!r})")
        p.call("cursor", a0)
        p.call("noteKey", DEL, 0)
        check(p.wait(lambda: p.lines()[i] == "As  argues"), f"Delete before it deletes it whole ({p.lines()[i]!r})")
        # Edited on purpose (2026-12-07, the review: "Edit it: Alt+click"
        # did nothing): F2 at it writes it out, the cursor before its
        # bracket; leaving it draws it again.
        p.call("noteKey", 0x5a, 0x04000000)
        p.wait(lambda: p.lines()[i] == "As [@gero1996design] argues")
        p.call("cursor", b0)
        p.call("pageKey", 0x01000031, 0)                # F2
        check(p.wait(lambda: p.call("cursorAt") == str(b0 - 1) and json.loads(p.call("citeViews", i)) == [], 2),
              f"F2 after a citation: written out, the cursor before its ] ({p.call('cursorAt')}, {p.call('citeViews', i)})")
        p.call("type", ", p. 4")
        check(p.wait(lambda: p.lines()[i] == "As [@gero1996design, p. 4] argues"), f"…typed into it ({p.lines()[i]!r})")
        p.call("cursorEnd")
        check(p.wait(lambda: json.loads(p.call("citeViews", i)) == ["(Gero 1996, p. 4)"], 2),
              f"…the cursor gone from it: drawn again, with its page ({p.call('citeViews', i)})")
        if HOST == "qt":
            t7 = p.call("text")
            mid = json.loads(p.call("windowAt", t7.index("[@gero1996design") + 5))
            p.call("__mouse", "click", mid["x"], mid["y"], "alt")
            check(p.wait(lambda: json.loads(p.call("citeViews", i)) == [] and p.call("peek") == "null", 2),
                  f"Alt and a click on it: written out to edit, no card ({p.call('citeViews', i)})")
        # In the text (2026-12-09, Pedro: "go ahead with the two"): Shift+Enter
        # on a paper in the @ list writes the bare key, drawn "Gero (1996)";
        # Shift+F2 switches a citation between the two forms; an @ the
        # library does not know (a handle, an address) stays as written.
        SHIFT, F2 = 0x02000000, 0x01000031
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\nAsk @nobody or me@gero1996design.org.\n")
        p.open_fresh()
        time.sleep(0.8)
        p.call("cursor", p.call("text").index(".org.") + 5)
        p.call("type", " As @ger")
        mention = lambda: json.loads(p.call("mention") or "null")  # noqa: E731
        p.wait(lambda: (mention() or [])[:1] == ["@gero1996design"])
        shot("7-in-text-chip")
        check(p.call("pageKey", ENTER, SHIFT) == "true", "Shift+Enter on a paper cites it in the text")
        last = lambda: next(l for l in p.lines() if l.startswith("Ask"))  # noqa: E731
        check(p.wait(lambda: last().endswith(" As @gero1996design")), f"…written as the bare @key ({last()!r})")
        p.call("type", " shows")
        i = p.lines().index(last())
        check(p.wait(lambda: json.loads(p.call("citeViews", i)) == ["Gero (1996)"], 2),
              f"…drawn as the name, the year in brackets; @nobody and an address not taken for one ({p.call('citeViews', i)})")
        shot("8-in-text")
        p.call("cursor", p.call("text").index("@gero1996design shows") + len("@gero1996design"))
        p.call("pageKey", F2, SHIFT)
        check(p.wait(lambda: last().endswith(" As [@gero1996design] shows")), f"Shift+F2 puts it in brackets ({last()!r})")
        p.call("cursor", p.call("text").index("[@gero1996design] shows") + 3)
        p.call("pageKey", F2, SHIFT)
        check(p.wait(lambda: last().endswith(" As @gero1996design shows")), f"…and Shift+F2 again back in the text ({last()!r})")
        # F2 on one in the text (2026-12-09): the cursor after its key, not
        # inside it, and the key written out while it stays there.
        at = p.call("text").index("@gero1996design shows")
        p.call("cursor", at + 3)
        p.call("pageKey", F2, 0)
        check(p.wait(lambda: p.call("cursorAt") == str(at + len("@gero1996design")) and json.loads(p.call("citeViews", i)) == [], 2),
              f"F2 on a citation in the text: written out, the cursor after its key ({p.call('cursorAt')}, {p.call('citeViews', i)})")
        # Shift+F2 from brackets keeps it a citation: against a word it
        # takes a space (else an address), and a key no paper has stays in
        # brackets (in the text it would be a word).
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\nSee foo[@gero1996design] and [@nobody2020x].\n")
        p.open_fresh()
        time.sleep(0.8)
        seen = lambda: next(l for l in p.lines() if l.startswith("See"))  # noqa: E731
        p.call("cursor", p.call("text").index("[@gero1996design]") + 3)
        p.call("pageKey", F2, SHIFT)
        check(p.wait(lambda: seen().startswith("See foo @gero1996design and [@nobody2020x].")), f"…after a word, a space before it ({seen()!r})")
        p.call("cursor", p.call("text").index("[@nobody2020x]") + 3)
        p.call("pageKey", F2, SHIFT)
        time.sleep(0.3)
        check(seen().startswith("See foo @gero1996design and [@nobody2020x]."), f"…an unknown key stays in brackets ({seen()!r})")
    finally:
        p.close()


def peek_pass() -> None:
    """Peek, beside and back (2026-12-06, Pedro's picks 1A + 2A + 3A on the
    canvas; docs/explorations/peek-beside): a click or Alt+Enter on a
    citation or a link opens its card under the line, nothing opened; Esc
    closes it; Shift+Enter opens it beside the note, a second sheet in the
    middle, the note narrowed beside it; Alt+→ moves the keys into it, Esc
    there closes it and gives them back to the note; Alt+Enter twice opens it in a tab, Enter in
    its card here, and the header then says the way back and its key; Ctrl and a
    click opens straight away."""
    ENTER, ESC, ALT, SHIFT, CTRL = 0x01000004, 0x01000000, 0x08000000, 0x02000000, 0x04000000
    BRACKET = 0x5b
    p = Page()
    paper = cite_library(p, real_pdf=True)
    (p.vault / "Method chapter notes.md").write_text(
        "# Method chapter notes\n\n## What the chapter must say\n\n- The procedure is adapted to each brief.\n"
        "- Prototypes carry what one project learned into the next.\n- Name what the brief leaves open before sketching.\n\n"
        "## Sources\n\nGero on prototypes; Dorst on framing.\n")

    def shot(name):
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(0.8)
            p.call("shot", str(SHOTS / f"peek-{name}.png"))
            time.sleep(0.6)
    peeked = lambda: json.loads(p.call("peek") or "null")  # noqa: E731
    beside = lambda: json.loads(p.call("beside") or "null")  # noqa: E731
    panes = lambda: json.loads(p.call("panes"))  # noqa: E731
    try:
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        pd.mkdir(parents=True, exist_ok=True)
        (pd / "thesisdraft.md").write_text("# Thesis draft\n\n- Tag: `#thesisdraft`\n")
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "# Reading #thesisdraft\n\nGero, then Dorst.\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #adaptable\n\n"
            "Designers adapt the procedure to the task [@gero1996design], and the [[Method chapter notes]] say how.\n\n"
            "Prototypes carry what a project learned into the next one, so the second step is to\n")
        p.open_fresh()
        # A big screen: room for the note, a sheet and the chat side by side
        # (on the laptop they are tabs in one pane: the laptop pass).
        p.resize(2400, 1300)
        text = lambda: p.call("text")  # noqa: E731
        cite_at = text().index("[@gero1996design]") + 5
        p.call("cursor", cite_at)
        check(p.wait(lambda: (json.loads(p.call("citeHere") or "null") or {}).get("label") == "Gero 1996", 8),
              "the library is read (the cursor's citation names its paper)")
        # 1A: a click peeks.
        check(p.call("clickLink", cite_at, False) == "true", "a click on the citation")
        check(p.wait(lambda: (peeked() or {}).get("kind") == "paper") and p.call("pdfOpen") == "",
              f"…opens its card, nothing opened ({peeked()})")
        shot("1-paper")
        check(p.call("pageKey", ESC, 0) == "true" and peeked() is None, "Esc closes the card")
        link_at = text().index("[[Method chapter notes]]") + 4
        # A link waits for the vault's names, read once after the page opens.
        for _ in range(10):
            p.call("clickLink", link_at, False)
            if p.wait(lambda: peeked() is not None, 1.5):
                break
        check(p.wait(lambda: (peeked() or {}).get("kind") == "note"), f"a click on a note's link: the note's card ({peeked()})")
        shot("2-note")
        check(p.wait(lambda: "What the chapter must say" in (peeked() or {}).get("text", "")) and not peeked()["text"].startswith("#"),
              f"…its lines as words, a heading a bold line, not the file as written ({(peeked() or {}).get('text', '')!r})")
        # 2A: Shift+Enter, beside.
        check(p.call("pageKey", ENTER, SHIFT) == "true", "Shift+Enter in the card")
        b = beside()
        check(b and b["kind"] == "note" and b["on"] and not b["place"]["alone"] and peeked() is None,
              f"…opens the note beside, the card gone ({b})")
        check(p.wait(lambda: (beside() or {}).get("text", 0) > 0) and json.loads(p.call("panes"))["here"] == "center",
              "…its words shown, the keys still in the note")
        place = json.loads(p.call("notePlace"))
        check(place["x"] + place["width"] <= b["place"]["x"], f"…the note to its left ({place}, {b['place']})")
        shot("3-beside-note")
        # A paper beside, from the keys: Alt+Enter peeks, Shift+Enter puts it beside.
        p.call("cursor", cite_at)
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: (peeked() or {}).get("kind") == "paper")
        p.call("pageKey", ENTER, SHIFT)
        check(p.wait(lambda: (beside() or {}).get("kind") == "pdf") and p.call("pdfOpen") == "",
              f"the paper beside, a tab beside the note shown there; the middle still the note ({beside()})")
        check("beside" in panes()["panes"], f"…a pane of its own ({panes()})")
        time.sleep(1.5)
        shot("4-beside-paper")
        p.call("movePane", 1)
        check(p.wait(lambda: panes()["here"] == "beside"), f"Alt+→ moves the keys into it ({panes()})")
        shot("5-keys-beside")
        # Esc backs out one level (2026-12-07, the review): to the note,
        # the paper kept as its tab; Ctrl+W closes the tab, Back opens it
        # again at its page.
        p.call("besideKey", ESC, 0)
        check(p.wait(lambda: (beside() or {}).get("kind") == "pdf" and panes()["here"] == "center"),
              f"Esc there goes back to the note, the paper still open as its tab ({beside()}, {panes()})")
        p.call("movePane", 1)
        p.wait(lambda: panes()["here"] == "beside")
        p.call("besideKey", 0x57, CTRL)
        check(p.wait(lambda: (beside() or {}).get("kind") == "note" and panes()["here"] == "beside"),
              f"Ctrl+W closes its tab: the note's tab beside shown, the keys in it ({beside()}, {panes()})")
        p.call("pageKey", BRACKET, CTRL)
        check(p.wait(lambda: (beside() or {}).get("kind") == "pdf" and panes()["here"] == "beside"),
              f"…Back (Ctrl+[) opens the closed tab again, the keys in it ({beside()}, {panes()})")
        p.call("besideKey", 0x57, CTRL)
        p.wait(lambda: (beside() or {}).get("kind") == "note")
        p.call("besideKey", 0x57, CTRL)
        check(p.wait(lambda: beside() is None and panes()["here"] == "center"), f"…Ctrl+W on the last closes it, the keys back in the note ({panes()})")
        # Alt+Enter twice: a tab. Then the header says the way back.
        # A paper opens one way, as a tab (2026-12-06, Pedro: "open here
        # seems unnecessary"): Alt+Enter twice, Enter in its card, Ctrl and a click.
        p.call("cursor", cite_at)
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: peeked() is not None)
        p.call("pageKey", ENTER, ALT)
        check(p.wait(lambda: (beside() or {}).get("kind") == "pdf") and p.call("pdfOpen") == "",
              f"Alt+Enter twice on a citation opens its paper as a tab, the note kept ({beside()}, {p.call('pdfOpen')!r})")
        # Ctrl+Tab / Ctrl+Shift+Tab (2026-12-07, Pedro): the next tab, the
        # one before, round, the keys in it.
        TAB, BACKTAB = 0x01000001, 0x01000002
        p.call("focusCenter")
        time.sleep(0.3)
        check(p.call("pageKey", TAB, CTRL) == "true" and p.wait(lambda: panes()["here"] == "beside"),
              f"Ctrl+Tab from the note: the paper's tab, the keys in it ({panes()})")
        check(p.call("besideKey", TAB, CTRL) in ("true", "True") and p.wait(lambda: panes()["here"] == "center"),
              f"…again: round to the note's ({panes()})")
        p.call("pageKey", BACKTAB, CTRL | SHIFT)
        check(p.wait(lambda: panes()["here"] == "beside"), f"…Ctrl+Shift+Tab: the one before ({panes()})")
        p.call("focusCenter")
        time.sleep(0.3)
        # Over the dashboard the tabs are hidden: Ctrl+Tab leaves the keys
        # there, never in a sheet not shown (the review, 2026-12-09).
        p.call("dash")
        p.wait(lambda: p.call("dashOpen") == "true", 3)
        p.call("dashKey", TAB, CTRL)
        time.sleep(0.5)
        check(panes()["here"] == "center", f"…over the dashboard Ctrl+Tab keeps the keys there ({panes()}, {p.call('hint')!r})")
        p.call("dash")
        p.wait(lambda: p.call("dashOpen") == "false", 3)
        p.call("focusCenter")
        time.sleep(0.3)
        p.call("closeBeside")
        p.wait(lambda: beside() is None)
        p.call("clickLink", cite_at, True)
        check(p.wait(lambda: (beside() or {}).get("kind") == "pdf") and peeked() is None and p.call("pdfOpen") == "",
              f"Ctrl and a click: its tab straight away ({beside()})")
        p.call("closeBeside")
        p.wait(lambda: beside() is None)
        # Alt+Enter twice on a note's link: a tab too (2026-12-07, one rule:
        # Alt+Enter, Ctrl+click, a middle click open in a tab, from anywhere).
        day_rel = p.call("noteRel")
        p.call("cursor", link_at)
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: peeked() is not None)
        p.call("pageKey", ENTER, ALT)
        check(p.wait(lambda: (beside() or {}).get("kind") == "note" and "Method chapter notes" in (beside() or {}).get("rel", ""))
              and p.call("noteRel") == day_rel,
              f"Alt+Enter twice on a note's link opens it in a tab, the note kept ({beside()}, {p.call('noteRel')!r})")
        # Opened in a tab again while it is the tab shown: its words stay
        # (the review, 2026-12-09: they went to "…", its file not read again).
        p.call("openInTab", "Method chapter notes.md")
        time.sleep(0.5)
        check((beside() or {}).get("text", 0) > 0, f"…opened in a tab again: its words still shown ({beside()})")
        # Ctrl+Shift+C in it: its path, not the note's.
        p.call("focusPane", "beside")
        p.wait(lambda: panes()["here"] == "beside", 3)
        check(p.call("exportPath").endswith("/Method chapter notes.md"), f"…the path copied in its tab is its own ({p.call('exportPath')!r})")
        p.call("focusCenter")
        # Enter in a note's tab: written in, the day taking its tab.
        p.call("showBeside", (beside() or {}).get("rel", ""))
        time.sleep(0.3)
        p.call("besideKey", ENTER, 0)
        check(p.wait(lambda: "Method chapter notes" in p.call("noteRel") and (beside() or {}).get("rel") == day_rel
                     and panes()["here"] == "center"),
              f"…Enter in its tab writes in it: the note swaps in, the day takes its tab ({p.call('noteRel')!r}, {beside()}, {panes()})")
        # …and again from the day's tab: back as they were.
        p.call("showBeside", day_rel)
        time.sleep(0.3)
        p.call("besideKey", ENTER, 0)
        check(p.wait(lambda: p.call("noteRel") == day_rel and "Method chapter notes" in (beside() or {}).get("rel", "")),
              f"…and Enter in the day's tab swaps them back ({p.call('noteRel')!r}, {beside()})")
        p.call("closeBeside")
        p.wait(lambda: beside() is None)
        time.sleep(0.5)
        p.call("focusCenter")
        # Enter in its card: here, and the header says the way back.
        p.call("cursor", link_at)
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: peeked() is not None)
        p.call("pageKey", ENTER, 0)
        check(p.wait(lambda: "Method chapter notes" in p.call("noteRel")), f"Enter in a note's card opens it here ({p.call('noteRel')!r})")
        chip = json.loads(p.call("backChip"))
        check(chip["shown"] and chip["label"] != "", f"…and the header says the way back ({chip})")
        check("goes back to" in p.call("hint"), f"…and the first jumps say its key ({p.call('hint')!r})")
        shot("6-back-hint")
        p.wait(lambda: p.call("hint") == "", 10)
        shot("7-back-chip")
        p.call("pageKey", BRACKET, CTRL)
        check(p.wait(lambda: "Method chapter notes" not in p.call("noteRel")), "Ctrl+[ goes back to the note")
        time.sleep(1.0)
        p.call("focusCenter")
        # Every list opens in a tab too (2026-12-07, Pedro, of the sidebar's
        # project: "there is no way to open in a different tab"): Alt+Enter
        # on a project's section, a Files row, a Ctrl+O row, a calendar day.
        KEY_1 = 0x31
        fs = lambda: json.loads(p.call("files"))  # noqa: E731
        day_rel = p.call("noteRel")
        tabbed = lambda part: part in (beside() or {}).get("rel", "") and p.call("noteRel") == day_rel  # noqa: E731
        p.call("pageKey", KEY_1, CTRL)
        p.wait(lambda: fs()["open"] and fs()["here"] == "left")
        projs_now = lambda: [x.split("|")[0] for x in json.loads(p.call("projects"))]  # noqa: E731
        p.wait(lambda: "thesisdraft" in projs_now(), 8)
        projs = projs_now()
        check("thesisdraft" in projs, f"yesterday's section makes a project ({projs})")
        if "thesisdraft" in projs:
            p.call("openProject", projs.index("thesisdraft"))
            # Yesterday is under the fold of the earlier days: Enter opens it.
            # Not folded (the pass run alone, the project's only day): Enter
            # there would open the section itself, here.
            if p.wait(lambda: "fold|fold:earlier" in json.loads(p.call("projectRows"))["rows"], 8):
                p.call("pickProjectRow", "fold:earlier")
                p.call("sideKey", ENTER, 0)
            p.wait(lambda: any(r.startswith("section|") for r in json.loads(p.call("projectRows"))["rows"]), 8)
            prow = json.loads(p.call("projectRows"))["rows"]
            check(any(r.startswith("section|") for r in prow), f"the project lists yesterday's section ({prow})")
            sec = ([r for r in prow if r.startswith("section|")] or ["section|"])[0]
            p.call("pickProjectRow", sec.split("|", 1)[1])
            p.call("sideKey", ENTER, ALT)
            check(p.wait(lambda: tabbed(YDAY)), f"a project's section: Alt+Enter opens its day in a tab, the note kept ({beside()}, {p.call('noteRel')!r}, {p.call('hint')!r}, {sec}, {p.call('projectRows')})")
            shot("10-project-tab")
            p.call("closeBeside")
            p.wait(lambda: beside() is None)
            p.call("pageKey", KEY_1, CTRL) if fs()["here"] != "left" else None
            p.call("sideKey", 0x01000003, 0)          # Backspace: out of the project
        p.wait(lambda: fs()["here"] == "left")
        p.call("sideKey", KEY_1, CTRL | ALT)
        p.wait(lambda: fs()["space"] == "files")
        check(p.wait(lambda: "Method chapter notes" in fs()["rows"]), f"Files lists the note ({fs()['rows']})")
        if "Method chapter notes" in fs()["rows"]:
            p.call("filesFocus", fs()["rows"].index("Method chapter notes"))
            p.call("filesKey", ENTER, ALT)
            check(p.wait(lambda: tabbed("Method chapter notes")), f"Files: Alt+Enter opens the note in a tab, the note kept ({beside()})")
            p.call("closeBeside")
            p.wait(lambda: beside() is None)
        p.call("pageKey", KEY_1, CTRL) if fs()["open"] else None
        p.call("switcherOpen", "Method chapter")
        rows = lambda: json.loads(p.call("switcherState"))["rows"]  # noqa: E731
        p.wait(lambda: any("Method chapter notes" in r["path"] for r in rows()))
        at = [i for i, r in enumerate(rows()) if "Method chapter notes" in r["path"]]
        if at:
            p.call("switcherPickAt", at[0])
            p.call("switcherKey", ENTER, ALT)
        check(p.wait(lambda: tabbed("Method chapter notes")), f"Ctrl+O: Alt+Enter opens it in a tab, the note kept ({beside()})")
        # Opened plainly while it has a tab (2026-12-09, Pedro: "switch to
        # the tab"): its tab shown, the note's place kept, no second copy.
        if beside():
            tab_rel = beside()["rel"]
            p.call("focusCenter")
            p.call("openRelHere", tab_rel, "")
            check(p.wait(lambda: tabbed("Method chapter notes") and "open in a tab" in p.call("hint")),
                  f"a note open in a tab, opened again: its tab shown, not a second copy ({beside()}, {p.call('noteRel')!r}, {p.call('hint')!r})")
            # …and opened for a place in it (2026-12-09, the review): the
            # place goes to its tab; nothing is left for the note's place to
            # land on later, and Back gains no step (the note did not move).
            pend = lambda: json.loads(p.call("pendings"))  # noqa: E731
            steps = pend()["back"]
            p.call("focusCenter")
            p.call("followTo", "Method chapter notes", "Sources")
            check(p.wait(lambda: tabbed("Method chapter notes") and (beside() or {}).get("heading") == "Sources"),
                  f"[[note#Heading]], the note in a tab: its tab, at the heading ({beside()}, {p.call('noteRel')!r})")
            check(pend()["link"] is None and pend()["line"] == -1 and pend()["words"] == "" and pend()["back"] == steps,
                  f"…nothing left waiting for the note's place, no step back ({pend()}, {steps})")
            # Over a PDF in the middle a note with a tab is shown in its tab,
            # the PDF left for the note (a step back to it), not opened twice.
            tp = "Readings/tabpaper.pdf"
            (p.vault / "Readings").mkdir(exist_ok=True)
            text_pdf(p.vault / tp, "A paper in a tab", pages=4)
            p.call("freshIndex")
            p.call("openPdfHere", tp)
            p.wait(lambda: p.call("pdfOpen") == tp)
            p.call("openFile", tab_rel, False)
            check(p.wait(lambda: p.call("pdfOpen") == "" and tabbed("Method chapter notes") and pend()["backPdf"] == tp),
                  f"a note with a tab, opened over a PDF: its tab, the PDF a step back ({p.call('pdfOpen')!r}, {beside()}, {pend()})")
            # A paper's #page=N link, the paper in a tab: its tab, at that
            # page; the middle's reader is not left to go there later.
            p.call("openInTab", tp)
            p.wait(lambda: (beside() or {}).get("rel") == tp)
            p.call("focusCenter")
            p.call("followTo", tp, "page=3")
            check(p.wait(lambda: (beside() or {}).get("rel") == tp and pend()["besidePage"] == 3 and p.call("pdfOpen") == "", 8),
                  f"[[paper.pdf#page=3]], the paper in a tab: its tab at p. 3, nothing opened here ({beside()}, {pend()}, {p.call('pdfOpen')!r})")
            check(pend()["pageAfter"] is None, f"…the middle's reader not left a page to go to ({pend()})")
            # The calendar's Enter on a day with a tab: that tab.
            yrel = day_rel.rsplit("/", 1)[0] + f"/{YDAY}.md"
            p.call("openInTab", yrel)
            p.wait(lambda: (beside() or {}).get("rel") == yrel)
            p.call("focusCenter")
            p.call("showBeside", tab_rel)
            y, m, d = (int(x) for x in YDAY.split("."))
            p.call("calendarOpen", y, m, d)
            check(p.wait(lambda: tabbed(YDAY) and "open in a tab" in p.call("hint")),
                  f"the calendar's Enter on a day with a tab: that tab, the note kept ({beside()}, {p.call('noteRel')!r}, {p.call('hint')!r})")
            for _ in range(4):
                if beside() is None:
                    break
                p.call("closeBeside")
                p.wait(lambda: beside() is None, 1)
        p.call("closeBeside")
        p.wait(lambda: beside() is None)
        # The note already in the note's tab: shown there, not twice.
        check(p.call("openInTab", day_rel) == "true" and beside() is None and "already" in p.call("hint"),
              f"what the note's tab has is shown there, not opened twice ({beside()}, {p.call('hint')!r})")
        p.call("focusCenter")
        if fs()["open"]:
            p.call("pageKey", KEY_1, CTRL)
            check(p.wait(lambda: not fs()["open"]), f"…the sidebar closed again ({fs()})")
        p.call("focusCenter")
        time.sleep(0.5)
        # A thesis's own bibliography (2026-12-06, Pedro: "I am mentioning
        # notes, not the paper, but I cannot find the paper"): its papers
        # are offered by `@` as papers, ahead of their reading notes and of
        # letters merely in order; a link to the reading notes peeks as the
        # paper.
        lit = p.vault / "projects" / "thesis"
        (lit / "pdf").mkdir(parents=True, exist_ok=True)
        (lit / "references.bib").write_text(
            "@article{moser2023individual,\n  author = {Moser, Martin and Resch, Bernd and Ehrhart, Max},\n"
            "  title = {An Individual-Oriented Algorithm},\n  journal = {Sensors},\n  year = {2023},\n}\n")
        text_pdf(lit / "pdf" / "moser2023individual.pdf", "An Individual-Oriented Algorithm")
        (p.vault / "Readings").mkdir(exist_ok=True)
        (p.vault / "Readings" / "moser2023individual.md").write_text(
            '---\npdf: "[[projects/thesis/pdf/moser2023individual.pdf]]"\n---\n#thesis\n\n'
            "> ten acoustic stressors — [[projects/thesis/pdf/moser2023individual.pdf#page=5|p. 5]] · 2026-11-22 ^h1\n")
        (p.vault / "Motivation letter summer school.md").write_text("# Motivation\n")
        p.call("loadCites", "true")
        p.call("freshIndex")                # the vault's names read again: the reading notes are new
        p.call("cursorEnd")
        p.call("type", "\n\n")
        p.call("cursorEnd")
        mention = lambda: json.loads(p.call("mention") or "null") or []  # noqa: E731
        # Only letters in order (2026-12-07: on a real library "@thes" listed
        # eight such papers above "+thes"): making the project comes first.
        p.call("type", "@grsg")
        check(p.wait(lambda: mention()[:2] == ["+grsg", "@gero1996design"], 8),
              f"@ matching only letters in order: making it first, the loose paper after ({mention()})")
        for _ in range(5):
            p.call("noteKey", 0x01000003, 0)
        p.call("pageKey", 0x01000000, 0)
        p.call("type", "As @moser")
        check(p.wait(lambda: mention()[:1] == ["@moser2023individual"], 8)
              and "[[moser2023individual" not in mention() and not any("Motivation" in m for m in mention()),
              f"@moser offers the bibliography's paper, not its reading notes nor letters merely in order ({mention()})")
        p.call("pageKey", ENTER, 0)
        check(p.wait(lambda: "As [@moser2023individual]" in text()), f"…Enter cites it ({text()[-60:]!r})")
        p.call("cursor", text().index("[@moser2023individual]") + 4)
        check(p.wait(lambda: (json.loads(p.call("citeHere") or "null") or {}).get("label") == "Moser et al. 2023"),
              f"…drawn as its authors and year ({p.call('citeHere')})")
        p.call("cursorEnd")
        p.call("type", " and [[moser2023individual]]")
        link = text().index("[[moser2023individual]]") + 4
        p.call("clickLink", link, False)
        check(p.wait(lambda: (peeked() or {}).get("kind") == "paper" and peeked()["name"] == "Moser et al. 2023"),
              f"a link to its reading notes peeks as the paper ({peeked()})")
        check(p.wait(lambda: (peeked() or {}).get("marks") == ["p. 5 · ten acoustic stressors"]),
              f"…its card lists the reading notes' marks, page and words ({(peeked() or {}).get('marks')})")
        shot("8-bib-paper")
        p.call("pageKey", ESC, 0)
        # …and reads as the paper (2026-12-07, the review: one paper had two
        # names in one line), written out while the cursor is in it.
        li = next(k for k, l in enumerate(p.lines()) if "[[moser2023individual]]" in l)
        p.call("cursor", text().index("As [@moser2023individual]"))
        check(p.wait(lambda: [re.sub(r"<[^>]+>", "", v) for v in json.loads(p.call("citeViews", li))] == ["(Moser et al. 2023)", "Moser et al. 2023"], 3),
              f"a link to the reading notes reads as the paper ({p.call('citeViews', li)})")
        check(p.wait(lambda: all(abs(g) <= 1 for g in json.loads(p.call("citeGaps", li)) or [9]), 3),
              f"…what follows it where its name ends ({p.call('citeGaps', li)})")
        shot("9-reading-link")
        p.call("cursor", link)
        check(p.wait(lambda: json.loads(p.call("citeViews", li)) == ["(Moser et al. 2023)"], 3),
              f"…the cursor in it: written as it is ({p.call('citeViews', li)})")
    finally:
        p.close()


def laptop_pass() -> None:
    """Screenshots at the laptop's size (2026-12-06, Pedro: notes, a paper
    and the chat side by side work on the monitor, not on the laptop):
    the note, a paper beside it, the agent's pane, at 1406 x 850 (the page
    window on his laptop). Pictures only; checks only that it ran."""
    W, H = int(os.environ.get("LAPTOP_W", "1406")), int(os.environ.get("LAPTOP_H", "850"))
    ENTER, ALT, SHIFT, CTRL = 0x01000004, 0x08000000, 0x02000000, 0x04000000
    p = Page()
    cite_library(p, real_pdf=True)
    lit = p.vault / "projects" / "thesis"
    (lit / "pdf").mkdir(parents=True, exist_ok=True)
    (lit / "references.bib").write_text(
        "@article{moser2023individual,\n  author = {Moser, Martin and Resch, Bernd and Ehrhart, Max},\n"
        "  title = {An Individual-Oriented Algorithm for Stress Detection},\n  journal = {Sensors},\n  year = {2023},\n}\n")
    text_pdf(lit / "pdf" / "moser2023individual.pdf", "An Individual-Oriented Algorithm for Stress Detection", pages=6)
    with open(lit / "references.bib", "a") as bib:
        bib.write("@article{resch2024geosocial,\n  author = {Resch, Bernd and Kolokoussis, Polychronis},\n"
                  "  title = {Geo-social Media and Emotions},\n  journal = {Cities},\n  year = {2024},\n}\n")
    text_pdf(lit / "pdf" / "resch2024geosocial.pdf", "Geo-social Media and Emotions", pages=4)
    (p.vault / "Readings").mkdir(exist_ok=True)
    # Marks on the paper, in its reading note (2026-12-06, Pedro: "how to
    # see the notes that a person made about an article"): a highlight with
    # its note, a question waiting, another highlight.
    mp = "projects/thesis/pdf/moser2023individual.pdf"
    (p.vault / "Readings" / "moser2023individual.md").write_text(
        f'---\npdf: "[[{mp}]]"\n---\n#thesis\n\n'
        f"> An Individual-Oriented Algorithm for Stress Detection\n> — [[{mp}#page=1|p. 1]] · 2026-11-22 ^h1\n\n"
        "the stressor design, for the method chapter\n\n"
        f"> [!question]\n> It has lines of words\n> — [[{mp}#page=2|p. 2]] · 2026-11-23 ^h2\n\n"
        "why a four second window?\n\n"
        f"> This page stands in for a paper\n> — [[{mp}#page=3|p. 3]] · 2026-11-23 ^h3\n")
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Method #thesis\n\n"
            "Stress shows in the skin before it shows anywhere else [@moser2023individual], and the individual baseline is what "
            "makes it readable at all: the mean and spread of each person's own signal.\n\n"
            "The detection window of four seconds after a stressor was chosen because\n\n"
            "Emotions in place are read from geo-social media [@resch2024geosocial].\n")
        p.open_fresh()
        p.resize(W, H)
        p.call("loadCites", "true")
        time.sleep(1.5)
        text = lambda: p.call("text")  # noqa: E731
        at = text().index("[@moser2023individual]") + 4
        def shot(name):
            if not SHOTS:
                time.sleep(0.6)
                return
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(1.2)
            p.call("shot", str(SHOTS / f"laptop-{W}-{name}.png"))
            time.sleep(0.6)
        shot("1-note")
        p.call("cursor", at)
        check(p.call("citeHere") != "null", "the cursor in a citation: it knows the paper (nothing drawn under the line)")
        if p.call("hoverHere") == "true":
            shot("1b-cite-hover")
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: p.call("peek") != "null", 6)
        p.call("pageKey", ENTER, SHIFT)
        p.wait(lambda: p.call("beside") != "null", 6)
        time.sleep(1.5)
        KEY_3 = 0x33
        tb = lambda: json.loads(p.call("tabs"))  # noqa: E731
        small = W < 1700
        # Tabs always (2026-12-07, the review): on the laptop the note and
        # the paper share one pane, the paper's tab shown, chat or no chat.
        t = tb()
        if small:
            check(t["on"] and t["front"] == "beside" and t["besideShown"] and t["here"] == "beside",
                  f"a paper beside on the laptop: a tab beside the note's, shown, the keys in it ({t})")
        shot("2-note-paper-beside")
        p.call("movePane", -1)                         # Alt+←: the note's tab
        p.wait(lambda: tb()["front"] == "middle", 3)
        p.call("pageKey", KEY_3, CTRL)                 # Ctrl+3: the chat, the middle as it was
        p.wait(lambda: p.call("dayShown") == "true", 6)
        time.sleep(1.2)
        t = tb()
        if small:
            check(t["on"] and t["here"] == "right" and t["front"] == "middle" and not t["besideShown"],
                  f"the chat open: still the one pane with tabs, the note's shown; nothing moved ({t})")
            check(t["pane"]["x"] + t["pane"]["width"] <= t["chatX"], f"…the chat on the right, beside the pane ({t})")
        shot("3-tabs-note-chat")
        p.call("paneFlip")                             # Alt+Z: the split, as ever
        time.sleep(0.4)
        p.call("paneFlip")
        time.sleep(0.4)
        p.call("movePane", -1)                         # Alt+←: from the chat into the tab shown
        time.sleep(0.8)
        p.call("movePane", 1)                          # Alt+→: the paper's tab
        p.wait(lambda: tb()["front"] == "beside", 3)
        time.sleep(0.8)
        t2 = tb()
        if small:
            check(t2["on"] and t2["front"] == "beside" and t2["here"] == "beside" and t2["besideShown"],
                  f"…Alt+→ from the note: the paper's tab ({t2})")
        shot("4-tabs-paper")
        p.call("movePane", 1)                          # Alt+→: the chat, the paper's tab stays shown
        time.sleep(0.8)
        t3 = tb()
        if small:
            check(t3["here"] == "right" and t3["front"] == "beside" and t3["besideShown"],
                  f"…Alt+→ again: the chat, the paper still shown ({t3})")
        room = lambda: json.loads(p.call("chatRoom"))  # noqa: E731
        if small:
            r = room()
            check(r["room"] and r["held"].endswith("moser2023individual.pdf") and r["label"] == "Moser et al. 2023",
                  f"…the chat follows the tab: on the paper's, the paper's own chat ({r})")
            # …opened on the paper's marks, each with its note (Pedro's pick,
            # 2026-12-06: "Marks list in the paper's chat").
            pa = lambda: json.loads(p.call("paper"))  # noqa: E731
            check(p.wait(lambda: pa()["room"] and pa()["list"] and pa()["rows"] == ["h1", "h2", "h3"], 4),
                  f"…opened on the paper's marks, in page order ({pa()})")
            check(pa()["waiting"] == ["h2"] and pa()["askable"], f"…its question waiting, the paper askable ({pa()})")
            check(p.wait(lambda: p.call("paperListHasKeys") == "true", 3), "…the keys on the list")
            p.call("paperKey", 0x01000015, 0)          # ↓: the first mark, shown in the paper beside
            check(p.wait(lambda: pa()["picked"] == "h1", 3), f"…↓ picks the first mark in the paper beside ({pa()})")
            shot("5a-tabs-paper-marks")
            p.call("besideKey", ENTER, 0)              # Enter on it in the paper: its chat, the mark attached
            check(p.wait(lambda: pa()["marks"] == ["h1"] and not pa()["list"], 3),
                  f"…Enter on the mark in the paper: the paper's chat, the mark attached ({pa()})")
            # Where you were in it, kept (2026-12-06, Pedro: "every time I
            # change tabs and come back to the paper, it comes back to the
            # overview"): its chat, the box empty, after the note's tab.
            p.call("movePane", -1)                     # the paper
            p.call("movePane", -1)                     # the note's tab
            p.wait(lambda: not room()["room"], 3)
            p.call("movePane", 1)                      # the paper's tab again
            check(p.wait(lambda: pa()["room"] and not pa()["list"] and pa()["marks"] == ["h1"], 3),
                  f"…back on the paper's tab: its chat as it was left, not the marks again ({pa()})")
            p.call("movePane", 1)                      # the chat
            p.call("paperShowList")
            check(p.wait(lambda: pa()["list"], 2), f"…and the marks a click away ({pa()})")
            p.call("movePane", -1)
            p.call("movePane", -1)
            p.wait(lambda: not room()["room"], 3)
            p.call("movePane", 1)
            check(p.wait(lambda: pa()["room"] and pa()["list"] and pa()["focus"] == 0, 3),
                  f"…left on the marks: the marks, at the same mark ({pa()})")
            p.call("movePane", 1)
            p.call("typeDay", "what window did they use?")
            p.call("movePane", -1)                     # back into the paper
            p.call("movePane", -1)                     # the note's tab: the day's chat, the paper's words kept
            p.wait(lambda: not room()["room"], 3)
            r = room()
            check(not r["room"] and r["draft"] == "", f"…on the note's tab, the day's chat ({r})")
            p.call("movePane", 1)
            p.wait(lambda: room()["room"], 3)
            check(room()["draft"] == "what window did they use?", f"…and back on the paper's, what was written there ({room()})")
            p.call("movePane", 1)
            time.sleep(0.6)
        shot("5-tabs-paper-chat")
        p.call("sidebar")
        time.sleep(1.0)
        shot("6-tabs-sidebar")
        p.call("sidebar")
        p.call("closePanes")                           # the chat closed: the middle as it was
        time.sleep(1.0)
        t4 = tb()
        if small:
            check(t4["on"] and t4["pane"]["width"] > t["pane"]["width"],
                  f"the chat closed: still tabs, the pane wider, nothing rearranged ({t4})")
        shot("7-chat-closed")
        # A second paper (2026-12-06, Pedro: "I tried to open a second paper
        # and nothing happens"): a tab beside the first, shown.
        bs = lambda: json.loads(p.call("besides"))  # noqa: E731
        p.call("focusCenter")
        p.call("cursor", text().index("[@resch2024geosocial]") + 4)
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: p.call("peek") != "null", 6)
        p.call("pageKey", ENTER, SHIFT)
        p.wait(lambda: len(bs()["list"]) == 2, 6)
        time.sleep(1.5)
        b = bs()
        check(len(b["list"]) == 2 and b["shown"].endswith("resch2024geosocial.pdf") and b["bar"] and len(b["tabs"]) == 3
              and b["lit"] == ([b["list"][1]] if small else ["middle", b["list"][1]]),
              f"a second paper beside: a tab of its own, shown; the first a tab away ({b})")
        shot("7b-two-papers")
        p.call("movePane", 1)                          # Alt+→ into the second paper
        p.wait(lambda: bs()["here"] == "beside", 3)
        p.call("movePane", -1)                         # Alt+←: the first paper's tab
        p.wait(lambda: bs()["shown"].endswith("moser2023individual.pdf"), 3)
        check(bs()["shown"].endswith("moser2023individual.pdf") and bs()["here"] == "beside",
              f"…Alt+← from it: the first paper's tab, the keys in it ({bs()})")
        p.call("pageKey", KEY_3, CTRL)                 # the chat: one tab at a time
        p.wait(lambda: p.call("dayShown") == "true", 6)
        time.sleep(1.2)
        b = bs()
        check(tb()["on"] == small and len(b["tabs"]) == 3 and b["lit"] == ([b["list"][0]] if small else ["middle", b["list"][0]]),
              f"…the chat open: three tabs, the paper's shown (beside the note's on a big screen); nothing moved ({b})")
        shot("7c-two-papers-chat")
        p.call("closePanes")
        time.sleep(0.6)
        p.call("focusPane", "beside")
        p.call("besideKey", 0x01000000, 0)             # Esc on a paper: back to the note, the tab kept
        time.sleep(0.6)
        b = bs()
        check(len(b["list"]) == 2 and b["here"] == "center", f"…Esc on a paper: the note, both tabs kept ({b})")
        shot("7d-tab-close")
        p.call("closeTab", b["list"][0])               # its tab's ×
        time.sleep(0.8)
        b = bs()
        check(len(b["list"]) == 1 and b["shown"].endswith("resch2024geosocial.pdf") and b["bar"],
              f"…the first tab's ×: the other kept, its tab still there ({b})")
        if small:
            # Its chat open on the paper's tab, the tab closed (the review,
            # 2026-12-09): the pane back to the day's chat, held to nothing,
            # so it follows the tabs again (held to a tab gone, it never did).
            p.call("focusPane", "beside")
            p.call("pageKey", KEY_3, CTRL)
            p.wait(lambda: p.call("dayShown") == "true", 6)
            p.wait(lambda: room()["held"].endswith("resch2024geosocial.pdf"), 4)
            held = room()["held"]
            p.call("closeTab", bs()["shown"])
            check(p.wait(lambda: not room()["room"] and room()["held"] == "", 3) and held.endswith("resch2024geosocial.pdf"),
                  f"…a paper's tab closed with its chat open: the day's chat again ({held} → {room()})")
            p.call("closePanes")
            time.sleep(0.4)
        p.call("closeBeside")
        p.call("pageKey", 0x01000000, 0)
        time.sleep(0.6)
        # A paper's tab and the day's chat (Ctrl+|): what was written in the
        # paper's chat stays in it (2026-12-07: it showed in the day's).
        p.call("cursor", at)
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: p.call("peek") != "null", 6)
        p.call("pageKey", ENTER, ALT)
        p.wait(lambda: p.call("pdfOpen") != "", 6)
        time.sleep(1.5)
        shot("8-paper-here")
        p.call("pageKey", 0x7c, CTRL)
        p.wait(lambda: p.call("dayShown") == "true", 6)
        time.sleep(1.0)
        if small:
            ok_box = lambda r: (r["draft"] == "what window did they use?") == bool(r["room"])  # noqa: E731
            check(p.wait(lambda: ok_box(room()), 3),
                  f"…the chat opened on the paper's tab: the paper's words only in the paper's chat ({room()})")
        shot("9-paper-chat")
        p.call("sidebar")
        shot("10-paper-chat-sidebar")
        # The header on another day, Back going to today (2026-12-07, Pedro:
        # "elements on top of each other"): one way to today, nothing under
        # the seal, at the laptop's width and a narrow one.
        p.call("closePanes")
        while json.loads(p.call("besides"))["list"]:
            p.call("closeBeside")
            time.sleep(0.3)
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "Yesterday's thought.\n")
        p.call("focusCenter")
        p.call("openDay", YDAY)
        check(p.wait(lambda: "Yesterday's thought." in p.call("text"), 6), f"yesterday's note open ({p.call('noteRel')})")
        for ww in (W, 760):
            p.resize(ww, H)
            time.sleep(1.0)
            p.wait(lambda: "backChip" in json.loads(p.call("headerBoxes")), 10)   # once the first-jump hint has gone
            hb = json.loads(p.call("headerBoxes"))
            seal = hb.get("seal", {}).get("x", 10 ** 6)
            left = [k for k in ("backChip", "dateText", "backToday") if k in hb]
            check("backChip" in hb and "backToday" not in hb and all(hb[k]["x"] + hb[k]["w"] <= seal - 4 for k in left),
                  f"…another day, Back to today: the chip alone says it, nothing under the seal at {ww} px ({hb})")
            shot(f"11-header-back-{ww}")
        p.resize(W, H)
        check(True, "the laptop's pictures taken")
    finally:
        p.close()


def agent_asks_pass() -> None:
    """What the agent asks, read whole without the board moving (2026-12-16,
    Pedro's pick F on the canvas, docs/explorations/agent-asks.md): a
    document's card says the thing first ("◇ file it in hf?"); a card or a
    ◇ line keeps its height while the keys or the mouse pass over it;
    Alt+Enter or a click shows it whole beside it, Esc or moving on puts it
    away; and a task's card says what the agent asks about it, with its
    answers."""
    ALT = 0x08000000
    ENTER, ESC, DOWN, LEFT, UP, DEL, RIGHT = 0x01000004, 0x01000000, 0x01000015, 0x01000012, 0x01000013, 0x01000007, 0x01000014
    day = lambda n: (dt.date.today() + dt.timedelta(days=n)).isoformat()  # noqa: E731
    sys.path.insert(0, str(ROOT / "tests"))
    from test_documents import pdf
    p = Page()
    try:
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        pd.mkdir(parents=True, exist_ok=True)
        (pd / "hf.md").write_text("# Human Factors & Ergonomics\n\n- Tag: `#hf`\n")
        (pd / "oeh.md").write_text("# Students Union\n\n- Tag: `#oeh`\n")
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "## Errands\n\n- [ ] Call the landlord\n"
                                            f"- [ ] Read Wickens ch. 3 #hf ⏳ {day(0)}\n"
                                            f"- [ ] ÖH Christmas Party #oeh ⏳ {day(1)}\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Morning notes.\n")
        pdf(p.tmp / "Downloads" / "05_ITU_HF_Experimental_Design_Performance_and_Physiology.pdf",
            ["Human Factors & Ergonomics", "Lecture 05"], pages=38, creator="PowerPoint")
        p.open_fresh()
        p.resize(1406, 850)
        p.call("dash")
        p.call("setOrder", "board")
        rows = lambda: json.loads(p.call("dashRows"))  # noqa: E731
        at = lambda f: next((n for n, r in enumerate(rows()) if f(r)), -1)  # noqa: E731
        check(p.wait(lambda: at(lambda r: r.get("text") == "ÖH Christmas Party") >= 0, 10), f"the board ({rows()})")
        check(p.wait(lambda: p.call("taskKey", "ÖH Christmas Party") != "", 10), "…the party's box has its key")
        key = p.call("taskKey", "ÖH Christmas Party")
        question = ("Are ‘ÖH Christmas Party’ tomorrow and ‘Students Union: end-of-term evening’ on Friday the same event? "
                    "If so I'd keep one line and drop the other.")
        led = p.state / "longhand" / "proposals.json"
        led.parent.mkdir(parents=True, exist_ok=True)
        led.write_text(json.dumps({"next": 9200, "items": [{
            "kind": "question", "id": 9101, "key": key, "status": "open", "at": f"{day(0)}T07:30:00",
            "question": question, "recommended": "Yes, the same: keep tomorrow's"}]}))
        p.call("refreshProposals")
        doc = lambda: next((r for r in rows() if r["kind"] == "proposal" and r.get("file")), None)  # noqa: E731
        check(p.wait(lambda: at(lambda r: r["kind"] == "question") >= 0 and doc() is not None, 20),
              f"the agent asks about the party, and proposes to file the document ({[r['kind'] for r in rows()]})")
        fid = doc()["id"]

        # The document's card: the thing first, then the ask in few words.
        words = p.call("boardAskWords", fid)
        check("05 ITU HF Experimental Design Performance and Physiology" in words and "file it in hf?" in words
              and f"{TODAY_ISO} 05" not in words and ".pdf" not in words,
              f"the document's card: its own name, then “◇ file it in hf?” ({words!r})")
        check("38 pages" in words, f"…and what it is ({words!r})")

        # The keys onto it: nothing grows, nothing opens.
        h0 = json.loads(p.call("boardAsk", fid))["h"]
        p.call("dashFocus", at(lambda r: r.get("file")))
        time.sleep(0.4)
        check(json.loads(p.call("boardAsk", fid))["h"] == h0 and not json.loads(p.call("askPeekState"))["shown"],
              f"the keys on the document's card: it keeps its height, and nothing opens ({p.call('boardAsk', fid)}, {h0})")
        check("see it whole" in p.call("dashKeysLine"), f"…the foot says how to see it whole ({p.call('dashKeysLine')!r})")
        check(p.call("dashKey", ENTER, ALT) == "true" and p.wait(lambda: json.loads(p.call("askPeekState"))["shown"], 3),
              "Alt+Enter: its peek opens")
        st = json.loads(p.call("askPeekState"))
        check(st["id"] == fid and "File it in Human Factors & Ergonomics?" in st["words"] and "read it" in st["words"]
              and "38 pages" in st["words"], f"…saying it whole, with its answers ({st['words']!r})")
        p.call("dashKey", ESC, 0)
        check(p.wait(lambda: not json.loads(p.call("askPeekState"))["shown"], 3) and p.call("dashOpen") == "true",
              "Esc puts the peek away, the dashboard stays")

        # The ◇ line under the party: the same.
        qid = 9101
        q0 = json.loads(p.call("boardAsk", qid))["h"]
        p.call("dashFocus", at(lambda r: r.get("text") == "ÖH Christmas Party"))
        p.call("dashKey", DOWN, 0)
        check(p.wait(lambda: rows()[int(p.call("dashFocusAt"))]["kind"] == "question", 3), "↓ from the task: on its ◇ line")
        time.sleep(0.4)
        check(json.loads(p.call("boardAsk", qid))["h"] == q0 and not json.loads(p.call("askPeekState"))["shown"],
              f"…which keeps its height: the cards below stay put ({p.call('boardAsk', qid)}, {q0})")
        p.call("dashKey", ENTER, ALT)
        check(p.wait(lambda: json.loads(p.call("askPeekState"))["id"] == qid, 3), "Alt+Enter on it: its peek")
        st = json.loads(p.call("askPeekState"))
        check(question in st["words"] and "Recommended: Yes, the same: keep tomorrow's" in st["words"]
              and "about ÖH Christmas Party" in st["words"], f"…the whole question, its recommendation, its box ({st['words']!r})")
        p.call("dashFocus", at(lambda r: "Wickens" in str(r.get("text"))))
        check(p.wait(lambda: not json.loads(p.call("askPeekState"))["shown"], 3), "the keys moving on put it away")
        check(p.call("boardAskClick", qid) == "true" and p.wait(lambda: json.loads(p.call("askPeekState"))["id"] == qid, 3),
              "a click on the ◇ line shows it whole too")
        p.call("dashKey", ESC, 0)

        # The task's card says it, and answers it.
        p.call("dashFocus", at(lambda r: r.get("text") == "ÖH Christmas Party"))
        p.call("dashKey", ENTER, 0)
        check(p.wait(lambda: p.call("cardOpen") == "true", 5), "Enter on the task: its card")
        check(p.wait(lambda: [x["question"] for x in json.loads(p.call("cardAskState"))] == [question], 5),
              f"…saying what the agent asks about it ({p.call('cardAskState')})")
        # Its keys start on it, and are the board's: Space, Del; Tab into the chat.
        ck = lambda: json.loads(p.call("cardAskKeys"))  # noqa: E731
        check(p.wait(lambda: ck()["on"] == 0, 3), f"…with the card's keys on it ({ck()})")
        w = ck()["words"]
        check("Space | accept the recommended" in w and "Del | decline" in w and "Tab | answer in your words" in w,
              f"…its answers saying their keys ({w!r})")
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(1)
            p.call("shot", str(SHOTS / "agent-asks-card.png"))
        # The arrows go through the card as drawn: → the fields, ← back,
        # ↓ the chat box, and ↑ from the start of the box back up.
        check(p.call("cardKey", RIGHT, 0) == "true" and ck()["on"] == -1 and ck()["field"] == 0
              and p.call("cardKey", LEFT, 0) == "true" and ck()["on"] == 0, f"→ to its fields, ← back onto the ask ({ck()})")
        check(p.call("cardKey", DOWN, 0) == "true" and p.wait(lambda: p.call("chatHasKeys") == "true", 3),
              f"↓ from the ask: into the chat box ({ck()})")
        p.call("chatBoxType", "maybe")
        p.call("chatBoxKey", UP)
        time.sleep(0.2)
        check(p.call("chatHasKeys") == "true", "↑ with the caret after words stays in the box")
        p.call("chatBoxCaret", 0)
        p.call("chatBoxKey", UP)
        check(p.wait(lambda: ck()["on"] == 0, 3) and p.call("chatBoxText") == "maybe",
              f"↑ from the box's start: back onto the ask, the words kept ({ck()})")
        p.call("chatBoxClear")
        p.call("cardKey", DOWN, 0)
        check(p.call("cardAskClick", "answer in your words") == "true" and p.wait(lambda: ck()["away"], 3),
              f"“answer in your words”: the keys in its chat ({ck()})")
        check("answer by keys" in ck()["words"] and "Space" not in ck()["words"],
              f"…and the box says how to answer by keys again ({ck()['words']!r})")
        check(p.call("cardAskClick", "answer by keys") == "true" and p.wait(lambda: ck()["on"] == 0, 3),
              f"…which puts the keys back on it ({ck()})")
        check(p.call("cardKey", DEL, 0) == "true"
              and p.wait(lambda: next(x for x in json.loads(led.read_text())["items"] if x["id"] == qid)["status"] == "declined", 8),
              f"Del there declines it ({led.read_text()[:300]})")
        check(p.wait(lambda: json.loads(p.call("cardAskState")) == [], 8), "…and the card no longer shows it")
    finally:
        p.close()


def pad_pass() -> None:
    """The overlay as a pad (2026-12-10, Pedro's A2; sketches in the
    project's notepad/ folder): Super+Alt+= brings the note alone, 430 px
    wide and at most 760 tall, in the screen's bottom-right corner, nothing
    dimmed; anything more than the note (the sidebar, the dashboard) opens
    in the window; Esc slides it out; F11 keeps it as the window. It takes
    the keyboard while it is up, so it runs with --overlay (or --only pad)."""
    CTRL, KEY_1, KEY_ESC, KEY_F11 = 0x04000000, 0x31, 0x01000000, 0x0100003a
    p = Page()

    def shape():
        return json.loads(p.call("state"))

    def panes():
        return json.loads(p.call("panes"))

    def pad_layer():
        """The pad's layer as Hyprland has it: its place and size, and its
        monitor's size, the layer's place counted from that monitor."""
        try:
            mons = json.loads(subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True).stdout)
            layers = json.loads(subprocess.run(["hyprctl", "layers", "-j"], capture_output=True, text=True).stdout)
        except (ValueError, OSError):
            return {}
        for name, mon in layers.items():
            for level in mon.get("levels", {}).values():
                for lay in level:
                    if lay.get("namespace") == "longhand-page":
                        m = next((x for x in mons if x.get("name") == name), None)
                        if not m:
                            return {}
                        scale = m.get("scale") or 1
                        return {"x": lay["x"] - m["x"], "y": lay["y"] - m["y"], "w": lay["w"], "h": lay["h"],
                                "screen": {"w": round(m["width"] / scale), "h": round(m["height"] / scale)}}
        return {}

    def shot(name):
        if SHOTS:
            SHOTS.mkdir(parents=True, exist_ok=True)
            time.sleep(0.8)
            p.call("shot", str(SHOTS / f"pad-{name}.png"))
            time.sleep(0.4)
    try:
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "# Reading for the seminar\n\nThe place to write should come to the reader.\n\n"
                                            "- [ ] ask Ana for the sensor files\n- [ ] essay draft\n")
        p.call("closeAll")
        p.call("summon", "{}")
        check(p.wait(lambda: shape()["overlay"] and shape()["ready"]), f"{{}} brings the pad up ({shape()})")
        time.sleep(0.5)
        pb = lambda: json.loads(p.call("padBox"))  # noqa: E731
        b = pb()
        check(b["shown"] and b["padH"] <= b["padW"] * 760 / 430 + 1 and b["sheet"]["cw"] == b["padW"] and b["sheet"]["ch"] == b["padH"],
              f"the pad: 430 wide, at most 760 tall ({b})")
        if "x" not in b and HOST != "qt":
            # quickshell's PanelWindow has no x and y: Hyprland says where
            # the layer is, on which monitor.
            b = dict(b, **pad_layer())
        if b.get("screen") and "x" in b and not b["inScreen"]:
            check(abs(b["w"] - b["padW"]) <= 1 and abs(b["h"] - b["padH"]) <= 1
                  and abs(b["x"] + b["w"] + b["gap"] - b["screen"]["w"]) <= 2 and abs(b["y"] + b["h"] + b["gap"] - b["screen"]["h"]) <= 2,
                  f"…its window that size, in the screen's bottom-right corner ({b})")
        check(b["sheet"]["x"] == 0 and b["sheet"]["w"] == b["sheet"]["cw"], f"…the note fills it ({b['sheet']})")
        # The seal after the short date, its own size (2026-12-10: swapped
        # anchors stretched it into a huge seal in the middle).
        sl, dt = b["seal"], b["date"]
        check(sl and dt and sl["w"] <= dt["h"] * 1.2 and sl["x"] >= dt["x"] + dt["w"],
              f"…the seal beside the day, at its size ({sl}, {dt})")
        shot("1-open")
        lay = json.loads(p.call("layout"))
        check(lay["chars"] >= 30 and lay["bar"]["x"] + lay["bar"]["w"] <= lay["x"] + lay["w"],
              f"…its lines hold {lay['chars']:.0f} characters, the scroll bar inside it ({lay})")
        hw = lambda: json.loads(p.call("headerWords"))  # noqa: E731
        check(p.wait(lambda: "window" in hw(), 2), f"the pad's header offers \"window\", the way to the rest ({hw()})")
        # Anything more than the note moves the sheet to the window,
        # where it opens: the sidebar's key here.
        p.call("pageKey", KEY_1, CTRL)
        check(p.wait(lambda: shape()["window"] and not shape()["overlay"], 3) and p.wait(lambda: panes()["panes"][0] == "left", 2),
              f"Ctrl+1 in the pad: the window, the sidebar open in it ({shape()}, {panes()})")
        p.call("closePanes")
        # The dashboard asked for (the bar glyph's right button) opens
        # in the window, never in the pad.
        p.call("closeAll")
        p.call("summon", '{"view":"dashboard"}')
        check(p.wait(lambda: shape()["window"] and not shape()["overlay"], 3) and p.wait(lambda: panes()["center"] == "dash", 3),
              f"the dashboard asked for: the window, on the dashboard ({shape()}, {panes()})")
        p.call("dash")
        # Esc puts the pad away, once it has slid out.
        p.call("closeAll")
        p.call("summon", "{}")
        check(p.wait(lambda: shape()["overlay"] and shape()["ready"], 3), f"the pad again ({shape()})")
        time.sleep(0.4)
        p.call("pageKey", KEY_ESC, 0)
        check(p.wait(lambda: not shape()["overlay"], 2) and not pb()["leaving"], f"Esc: the pad slides out and goes ({pb()})")
        p.call("summon", "{}")
        check(p.wait(lambda: shape()["overlay"] and shape()["ready"], 3), f"…and comes back ({shape()})")
        time.sleep(0.4)
        sl, dt = pb()["seal"], pb()["date"]
        check(sl and dt and sl["w"] <= dt["h"] * 1.2 and sl["x"] >= dt["x"] + dt["w"],
              f"…after the window, the seal still beside the day, at its size ({sl}, {dt})")
        check(p.call("pageKey", KEY_F11, 0) == "true" and p.wait(lambda: shape()["window"] and not shape()["overlay"], 3),
              f"F11: from the pad to the window ({shape()})")
        # In the window F11 is full screen, the compositor's: the window
        # stays a window and the overlay does not come back (2026-11-27).
        p.call("pageKey", KEY_F11, 0)
        time.sleep(0.5)
        check(shape()["window"] and not shape()["overlay"], f"…F11 in the window: still the window, not the overlay ({shape()})")
        p.call("pageKey", KEY_F11, 0)
        time.sleep(0.5)
        # The window in front with the keys: the overlay's key leaves it be.
        if shape()["active"]:
            p.call("summon", "{}")
            time.sleep(0.3)
            check(shape()["window"] and not shape()["overlay"],
                  f"the overlay asked for over the window in front: the window stays ({shape()})")
        p.call("closeAll")
        p.call("summon", "{}")
        check(p.wait(lambda: shape()["overlay"], 3), f"{{}} again: the overlay ({shape()})")
        p.call("summon", '{"shape":"alongside"}')
        check(p.wait(lambda: shape()["window"] and not shape()["overlay"], 3),
              f"the window asked for takes the sheet back from the overlay ({shape()})")
    finally:
        p.close()


def checks() -> int:
    theme_switch()
    first_run()
    first_run_keys()
    updates_pass()
    one_chat_pass()
    one_state_pass()
    moved_vault_pass()
    card_rename_pass()
    archive_pass()
    fonts_pass()
    cite_pass()
    get_all_pass()
    zotero_pdf_pass()
    add_paper_pass()
    pdf_keys_pass()
    zotero_write_pass()
    if "--overlay" in sys.argv:
        pad_pass()
    p = Page()
    try:
        # 0. The first open after the shell starts asks the note for the keys
        # before it has been read: they are in the note once it is. Until
        # 2026-11-24 the overlay left them in the closed settings sheet's
        # key catcher, and what was typed went to hidden settings.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Plan for the week.\n")
        p.call("summon", "{}")
        p.wait(lambda: json.loads(p.call("state"))["ready"])
        check(p.wait(lambda: p.call("noteHasKeys") == "true", 3), "the first open: the keys are in the note once it is read")

        # The page's face is Adwaita Sans on every machine: its own, from
        # plugin-page/fonts, where none is installed (2026-11-27). Its bold
        # and the title's named cut are wider than its regular: real cuts,
        # found by weight and by name alike.
        f = json.loads(p.call("face"))
        check(f["family"] == "Adwaita Sans" and f["style"] == "", f"the page reads in Adwaita Sans, no cut pinned ({f})")
        check(f["bold"] > f["regular"] and f["heading"] > f["regular"] and f["semi"] != f["regular"],
              f"its bold, the title's and a heading's cuts are its own ({f})")

        # 1. a checkbox written with a date at its end lights up, and binds
        # when it is left — no question asked
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Plan for the week.\n")
        p.open_fresh()
        p.call("cursorEnd")
        p.call("type", "- [ ] chapter 2 draft #thesis due fri 17:00")
        check(p.call("pending", p.line_of("chapter 2")) == "true", "the date lights up as it is typed")
        check(p.call("ask") == "null", "nothing is asked")
        p.call("cursor", 1)
        check(p.wait(lambda: "#thesis 📅 " in p.note() and p.note().rstrip().endswith("17:00 ^d1")), "left, the line is bound: 📅 date ^d1")
        # The store is written a moment after the note: waited for.
        p.wait(lambda: (p.deadline(1) or {}).get("link") == f"[[{TODAY}#^d1]]", 5)
        d = p.deadline(1)
        check(d and d["project"] == "thesis" and d["link"] == f"[[{TODAY}#^d1]]", f"store has it, with project and link ({d})")

        # 2. ticking the line marks it done; 3. its words rename it
        p.call("tick", p.line_of("chapter 2 draft"))
        check(p.wait(lambda: p.deadline(1)["status"] == "done"), "ticking the line marks the deadline done")
        # Staging went on 2026-10-15: a tick leaves no mark saying the block
        # "could be sent", and the tick is still a sign Ctrl+Enter can send.
        check(json.loads(p.call("marks")) == [], f"a tick marks nothing in the gutter ({p.call('marks')})")
        p.call("cursor", p.offset_of_line(p.line_of("chapter 2 draft")) + 8)
        check(p.wait(lambda: p.call("trigger") == "tick"), f"a ticked box is still a sign for Ctrl+Enter ({p.call('trigger')})")
        check(p.call("ask") == "null", "…and nothing was asked on the way")
        i = p.line_of("chapter 2 draft")
        p.call("cursor", p.offset_of_line(i) + len("- [x] chapter 2 draft #thesis"))
        p.call("insert", " v2")
        p.call("cursor", 1)
        check(p.wait(lambda: p.deadline(1)["title"] == "chapter 2 draft v2"), "editing the words renames it")
        i = p.line_of("chapter 2 draft")
        p.call("cursor", p.offset_of_line(i) + len("- [x] chapter 2 draft #thesis v2"))
        p.call("type", "   ")
        p.call("cursor", 1)
        check(p.wait(lambda: "#thesis v2 📅 " in p.note()), "spaces left at the end of a bound line's words go when it is left")

        # 4. Ctrl+D binds a plain line — as an undo step of its own. The
        # student goes on writing while its date is read and its deadline
        # added; the binding lands inside that run of typing, and the
        # Backspace after it, undone, brings back what it deleted and only
        # that (until 2026-10-17 it took the binding back too, and with it
        # the deadline: docs/tasks.md).
        p.call("cursor", p.offset_of_line(p.line_of("Plan for the week")))
        p.call("insert", "then\n")                 # above it: no 📅 before it to count
        p.call("ctrlD")
        time.sleep(0.3)
        p.call("cursor", p.offset_of_line(p.line_of("then")) + len("then"))
        p.call("type", ".")                         # the run starts before the date is given
        p.call("when", "tomorrow")
        for _ in range(40):
            if p.call("typeUnless", ".", "^d2") != "true":
                break
            time.sleep(0.1)
        check("Plan for the week. 📅 " in p.call("text") and "^d2" in p.call("text"), "Ctrl+D + when binds a plain line")
        typed = p.lines()[p.line_of("then")]
        p.call("backspace", 1)
        p.call("undo")
        check(p.lines()[p.line_of("then")] == typed and "Plan for the week. 📅 " in p.lines()[p.line_of("Plan for the week")],
              f"Ctrl+Z after a Backspace brings back only what it deleted ({p.lines()[p.line_of('Plan for the week')]!r})")
        time.sleep(0.5)
        check(p.deadline(2)["status"] == "open", f"…and the binding's deadline stays ({p.deadline(2)})")

        # 5. deleting a bound line cancels its deadline and says so; nothing
        # is asked, and the line coming back brings it back (docs/tasks.md)
        p.call("removeLine", p.line_of("^d1"))
        check(p.wait(lambda: p.deadline(1)["status"] == "cancelled"), "deleting a bound line cancels its deadline")
        # The check writes the store before it exits and says what it did:
        # the hint comes a moment after the store (longer on Windows, where
        # a Python takes longer to end).
        check(p.wait(lambda: "cancelled" in p.call("hint"), 3) and p.call("ask") == "null",
              f"…said under the cursor, nothing asked ({p.call('hint')!r})")
        check("brings it back" in p.call("hint"), f"…with the way back, the page's own edit ({p.call('hint')!r})")
        bound = p.lines()[p.line_of("^d2")]
        p.call("undo")
        check(p.wait(lambda: p.deadline(1)["status"] == "done"), "Ctrl+Z brings the line back, and its deadline as it was")
        # …and only that: the Ctrl+D binding before the deletion is a step
        # of its own, so the line keeps it and its deadline stays open.
        check(p.lines()[p.line_of("Plan for the week.")] == bound and p.note().count("^d2") == 1,
              f"Ctrl+Z after a deletion takes back only the deletion ({p.lines()[p.line_of('Plan for the week.')]!r})")
        time.sleep(0.5)
        check(p.deadline(2)["status"] == "open", f"…and the binding's deadline is untouched ({p.deadline(2)})")
        # A line pasted back, tag and all, brings its deadline back.
        # (The Ctrl+D line, deleted for it.)
        p.call("removeLine", p.line_of("^d2"))
        check(p.wait(lambda: p.deadline(2)["status"] == "cancelled"), "deleting the Ctrl+D line cancels its deadline")
        p.call("cursor", p.offset_of_line(p.line_of("then")) + len(p.lines()[p.line_of("then")]))
        p.call("insert", "\n- [ ] Plan for the week. 📅 2030-01-01 ^d2")
        p.call("cursor", 1)
        check(p.wait(lambda: p.deadline(2)["status"] == "open" and "^d2" in p.note()),
              f"a bound line pasted in brings its deadline back ({p.deadline(2)}, {p.call('checkState')})")
        # A block with two of them: both, not the last one only.
        lo, hi = sorted((p.line_of("^d1"), p.line_of("^d2")))
        p.call("removeLines", lo, hi)
        check(p.wait(lambda: p.deadline(1)["status"] == "cancelled" and p.deadline(2)["status"] == "cancelled"),
              "deleting several bound lines cancels every one of their deadlines")
        check(p.wait(lambda: "2 deadlines" in p.call("hint")), f"…and says how many ({p.call('hint')!r})")

        # 6. changes made outside reach the lines when their note opens
        p.pomo("add", "from cli", "friday")
        p.pomo("add", "goes away", "friday")
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "- [ ] from cli 📅 2030-01-01 ^d3\n- [ ] goes away 📅 2030-01-01 ^d4\n")
        p.check()   # the line is the task: the store takes its date
        p.pomo("done", "3")
        p.pomo("set", "3", "friday")
        p.pomo("rm", "4")
        p.call("openDay", YDAY)
        check(p.wait(lambda: "- [x] from cli 📅 2030-01-01" not in p.note(YDAY) and "- [x] from cli 📅 " in p.note(YDAY)),
              "a deadline done and moved elsewhere is ticked and redated on open")
        check(p.wait(lambda: "- [ ] goes away 📅 2030-01-01\n" in p.note(YDAY)), "one removed elsewhere keeps its date, loses its anchor")
        # A line deleted outside (Obsidian): cancelled when its note opens,
        # said — but never with Ctrl+Z, which holds nothing of it here
        # (2026-11-28, the deadlines pass).
        gone = int(p.pomo("add", "deleted in obsidian", "friday").split("#")[1].split()[0])
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))
        note = p.daily / f"{YDAY}.md"
        note.write_text(note.read_text() + f"- [ ] deleted in obsidian 📅 2030-01-01 ^d{gone}\n")
        p.check()
        note.write_text(note.read_text().replace(f"- [ ] deleted in obsidian 📅 2030-01-01 ^d{gone}\n", ""))
        p.call("openDay", YDAY)
        check(p.wait(lambda: p.deadline(gone)["status"] == "cancelled"), "a line deleted outside cancels its deadline on open")
        check(p.wait(lambda: "no note holds its line" in p.call("hint"), 3) and "brings it back" not in p.call("hint"),
              f"…said without a Ctrl+Z that could not bring it back ({p.call('hint')!r})")

        # 7. a store that cannot be read is unknown, not empty
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))
        p.store.replace(p.store.with_suffix(".away"))
        time.sleep(0.6)
        p.call("openDay", YDAY)
        time.sleep(1.5)
        check("^d3" in p.note(YDAY), f"with the store unreadable, opening a note keeps its anchors ({p.note(YDAY)!r})")
        p.store.with_suffix(".away").replace(p.store)

        # 8. an edit made outside the page while it is open is kept
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))
        f = p.daily / f"{TODAY}.md"
        f.write_text(f.read_text() + "written in obsidian\n")
        check(p.wait(lambda: "written in obsidian" in p.call("text")), "the page re-reads a note changed outside")
        p.call("cursorEnd")
        p.call("insert", "and then here")
        check(p.wait(lambda: "written in obsidian" in p.note() and "and then here" in p.note()), "…and its next save keeps both")
        tmpf = f.with_suffix(".tmp")
        tmpf.write_text(f.read_text() + "written by rename\n")
        tmpf.replace(f)
        check(p.wait(lambda: "written by rename" in p.call("text")), "…also when written by rename (atomic save)")
        # The line the keys are in, taken away outside (2026-11-17): its
        # field is rebuilt, and the keys went with it — every shortcut deaf
        # until a click. A line must still hold them.
        p.call("cursor", p.offset_of_line(p.line_of("written by rename")))
        check(json.loads(p.call("noteFocus"))["active"], "the keys are in the line about to go")
        f.write_text(f.read_text().replace("written by rename\n", ""))
        check(p.wait(lambda: "written by rename" not in p.call("text")), "the page re-reads a line taken away outside")
        kept = json.loads(p.call("noteFocus"))
        check(kept["active"], f"…and a line of the note still has the keys ({kept})")
        # Saves that overlap (2026-11-15): a save begun over one still on its
        # way was taken as landed when the older did, and the check read
        # the note a write too early (a line Ctrl+Z had just brought back
        # read cancelled, and its deadline was cancelled again).
        p.call("cursorEnd")
        p.call("insert", "\n")
        knew = p.call("saveBurst", "overlapping saves")
        check(knew == "true", f"a save that overtakes one still on its way is known to be on its way ({knew}): "
              "the check must not read the note before it lands")
        check(p.wait(lambda: p.note().rstrip().endswith("overlapping saves") and p.call("text").rstrip().endswith("overlapping saves")),
              f"saves that overlap: the last is what the file holds ({p.note()[-30:]!r} / {p.call('text')[-30:]!r})")
        time.sleep(1.0)
        check(p.note().rstrip().endswith("overlapping saves") and p.call("text").rstrip().endswith("overlapping saves"),
              f"…and the page stays on it, not on one of its own earlier saves ({p.note()[-30:]!r} / {p.call('text')[-30:]!r})")

        # 8b. a change made outside is one edit (2026-11-28, the navigation
        # pass): the cursor carried with its line, not put back at its count
        # of characters, and one undo takes the change back — the history
        # before it kept. Until then the disk's text was loaded over the
        # page's: undo started over, the cursor slid into another line.
        p.call("cursorEnd")
        p.call("insert", "\nmy own last line")
        p.wait(lambda: "my own last line" in p.note())
        time.sleep(0.5)                            # its save landed: the change below is the disk's alone
        f.write_text(f.read_text().replace("written in obsidian\n", "written in obsidian\nadded above, outside\n"))
        check(p.wait(lambda: "added above, outside" in p.call("text")), "a line added outside, above the cursor, reaches the page")
        at_line = p.lines()[int(p.call("cursorLine"))]
        check("my own last line" in at_line, f"…and the cursor stays in its own line ({at_line!r})")
        check("changed outside" in p.call("hint"), f"…and the page says the note changed ({p.call('hint')!r})")
        p.call("undo")
        check(p.wait(lambda: "added above, outside" not in p.call("text") and "my own last line" in p.call("text")),
              "one undo takes the outside change back, and only it")
        p.call("undo")
        check(p.wait(lambda: "my own last line" not in p.call("text")), "…and the undo before it is still there")
        p.wait(lambda: "my own last line" not in p.note())

        # 8c. a note deleted outside while open (Obsidian, a move): its
        # words stay in the page, nothing is written back by looking at it or
        # leaving it, and the next word typed writes it again. Today's was
        # seeded from the template again at once.
        gone_stem = (dt.date.today() - dt.timedelta(days=9)).strftime("%Y.%m.%d")
        gone = p.daily / f"{gone_stem}.md"
        gone.write_text(header(gone_stem) + "words of a note about to go\n")
        p.call("openDay", gone_stem)
        p.wait(lambda: "about to go" in p.call("text"))
        gone.unlink()
        check(p.wait(lambda: "deleted or moved" in p.call("hint")), f"a note deleted outside: the page says so ({p.call('hint')!r})")
        time.sleep(1.0)
        check(not gone.exists() and "about to go" in p.call("text"), "…keeps its words, and writes nothing back")
        p.call("cursorEnd")
        p.call("insert", " and one more")
        check(p.wait(lambda: gone.exists() and "about to go" in gone.read_text() and "and one more" in gone.read_text()),
              "…until a word is typed: then it is written again, its words with it")
        gone.unlink()
        p.wait(lambda: "deleted or moved" in p.call("hint"))
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))
        time.sleep(1.0)
        check(not gone.exists(), "…and leaving it, unchanged since it went, does not bring it back")

        # 8d. going back inside a note, and a heading reached as Obsidian
        # writes its link (markup aside). A jump within one note was never
        # remembered (one note was one place), and a place was a count of
        # characters: written above, back landed in another line.
        hop_stem = (dt.date.today() - dt.timedelta(days=8)).strftime("%Y.%m.%d")
        (p.daily / f"{hop_stem}.md").write_text(header(hop_stem) + "see [[#Target heading]] here\n" + "filler\n" * 40
                                                + "## **Target** heading\nbelow it\n")
        p.call("openDay", hop_stem)
        p.wait(lambda: "see [[#Target" in p.call("text"))
        CTRL_ALT, ALT_ = 0x04000000 | 0x08000000, 0x08000000
        KEY_RET, KEY_LT, KEY_RT = 0x01000004, 0x01000012, 0x01000014
        link_line = p.line_of("see [[#Target")
        p.call("cursor", p.offset_of_line(link_line) + 8)
        p.call("keyPage", KEY_RET, ALT_)
        check(p.wait(lambda: "Target** heading" in p.lines()[int(p.call("cursorLine"))]),
              f"[[#Target heading]] reaches “## **Target** heading” ({p.call('hint')!r})")
        p.call("keyPage", KEY_LT, CTRL_ALT)
        check(p.wait(lambda: int(p.call("cursorLine")) == link_line), "back from a heading in the same note: to the link's line")
        p.call("keyPage", KEY_RT, CTRL_ALT)
        p.wait(lambda: "Target** heading" in p.lines()[int(p.call("cursorLine"))])
        p.call("cursor", 0)
        p.call("insert", "a line written above\n")
        p.call("cursorEnd")
        p.call("keyPage", KEY_LT, CTRL_ALT)
        check(p.wait(lambda: "see [[#Target" in p.lines()[int(p.call("cursorLine"))]),
              f"…and back finds the link's line by its words, written above since ({p.lines()[int(p.call('cursorLine'))]!r})")
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))

        # 9. the popup's `o`: opening on a deadline's line
        p.open_fresh(json.dumps({"shape": "alongside", "goto": f"[[{YDAY}#^d3]]"}))
        check(p.wait(lambda: "from cli" in p.lines()[int(p.call("cursorLine"))]),
              f"goto opens the note on the deadline's line ({p.call('cursorLine')}, {p.lines()[:8]})")

        # 10. accepting an agent proposal binds the block's checkbox
        line = "- [ ] one-pager by friday"
        h = blocks.split(line)[0]["hash"]
        (p.vault / "agents" / "longhand" / "daily").mkdir(parents=True, exist_ok=True)
        (p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").write_text(json.dumps({"blocks": {h: {
            "state": "reply", "reply": "Friday?", "read": True,
            "proposals": [{"kind": "deadline", "title": "one-pager", "when": "friday", "project": "DORO"}]}}}))
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + line + "\n")
        p.open_fresh()
        p.call("cursor", 3)
        time.sleep(0.4)
        p.call("acceptAt", 0)
        check(p.wait(lambda: "- [ ] one-pager 📅 " in p.note() and "^d" in p.note(), 8), "an accepted proposal binds its line, cue replaced")

        # 10b. a list is one submission: a proposal binds the line it is about,
        # wherever the cursor is, and is accepted once for the whole list
        lst = ["- [ ] Roles Planned by 30 oct", "- [ ] Initial paper by 30 nov", "- [ ] A0 poster"]
        hs = [blocks.split(l)[0]["hash"] for l in lst]
        props = [{"kind": "deadline", "title": "Roles planned", "when": "30 Oct", "project": "intsem"},
                 {"kind": "deadline", "title": "Initial paper", "when": "30 Nov", "project": "intsem"},
                 {"kind": "deadline", "title": "Conference", "when": "03 Feb", "project": "intsem"}]
        (p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").write_text(json.dumps({"blocks": {
            h: {"state": "reply", "reply": "Dates.", "read": True, "group": hs, "proposals": props} for h in hs}}))
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "\n".join(lst) + "\n")
        p.open_fresh()
        before = len(p.store.read_text().splitlines())
        p.call("cursor", p.offset_of_line(p.line_of("Roles Planned")) + 8)
        time.sleep(0.4)
        p.call("acceptAt", 1)
        check(p.wait(lambda: "- [ ] Initial paper 📅 " in p.note() and "^d" in p.note(), 8),
              "accepted from the first item, a proposal binds the item it names")
        check("- [ ] Roles Planned by 30 oct\n" in p.note() and "- [ ] A0 poster\n" in p.note(), "…and leaves the others as written")
        p.call("cursor", p.offset_of_line(p.line_of("A0 poster")) + 8)
        time.sleep(0.4)
        p.call("acceptAt", 1)
        p.call("acceptAt", 2)
        # Both written before anything below touches the store (each is a
        # `pomo` of its own, later on Windows: one landing after the store
        # is written by hand below would write it back without that line);
        # then a moment more for a third that must not come.
        p.wait(lambda: len(p.store.read_text().splitlines()) >= before + 2, 8)
        time.sleep(1.5)
        check(len(p.store.read_text().splitlines()) == before + 2, "another item offers it no more; a proposal naming no line adds once")
        check("- [ ] A0 poster\n" in p.note() and "Conference" not in p.note(), "…and that one takes no line")

        # 10b'. a block's chat drops what is already there (2026-11-15): its
        # cards from the one list sit in the margin; Enter on "drop it" for a
        # deadline with no line cancels it in the store, as Del on its row
        # does; Del on a card declines it, in the one list.
        line = "- [ ] AI Literacy course"
        h = blocks.split(line)[0]["hash"]
        due = int(time.mktime((dt.date.today() + dt.timedelta(days=3)).timetuple())) + 86340
        p.store.write_text(p.store.read_text() + f"77\t{due}\tAI Literacy course\topen\t0\t\t\t\n")
        ledger_path = p.state / "longhand" / "proposals.json"
        led = json.loads(ledger_path.read_text()) if ledger_path.exists() else {"next": 1, "items": []}
        nid = led["next"]
        now_at = dt.datetime.now().isoformat(timespec="seconds")
        led["items"] += [{"kind": "drop", "key": "", "deadline": 77, "title": "AI Literacy course", "project": "",
                          "why": "a copy", "from": "margin", "id": nid, "status": "open", "at": now_at},
                         {"kind": "drop", "key": "", "deadline": 77, "title": "AI Literacy course (again)", "project": "",
                          "why": "asked twice", "from": "margin", "id": nid + 1, "status": "open", "at": now_at}]
        led["next"] = nid + 2
        ledger_path.write_text(json.dumps(led))
        cards = [{"kind": "drop", "key": "", "deadline": 77, "title": "AI Literacy course", "why": "a copy", "ledger": nid, "at": now_at},
                 {"kind": "drop", "key": "", "deadline": 77, "title": "AI Literacy course (again)", "why": "asked twice",
                  "ledger": nid + 1, "at": now_at}]
        (p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").write_text(json.dumps({"blocks": {h: {
            "state": "reply", "reply": "Dropping the copy.", "read": True, "proposals": cards,
            "chat": [{"role": "student", "text": "remove the one from the 18th", "at": now_at},
                     {"role": "agent", "text": "Dropping the copy with no line.", "at": now_at, "proposals": [0, 1]}]}}}))
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + line + "\n")
        p.open_fresh()
        p.call("cursor", 3)
        p.call("refreshProposals")
        check(p.wait(lambda: [c["live"] for c in json.loads(p.call("marginListed"))] == [True, True], 8),
              f"a block's day and drop cards are open while the one list has them ({p.call('marginListed')})")
        p.call("declineAt", 1)
        check(p.wait(lambda: any(x["id"] == nid + 1 and x["status"] == "declined" for x in json.loads(ledger_path.read_text())["items"])),
              "Del on one declines it, in the one list")
        p.call("acceptAt", 0)
        check(p.wait(lambda: p.deadline(77)["status"] == "cancelled", 8),
              f"Enter on a drop of a deadline with no line cancels it in the store ({p.deadline(77)})")
        # The cards hear of it when the one list is read again, after the
        # ledger: both waited for.
        check(p.wait(lambda: any(x["id"] == nid and x["status"] == "accepted" for x in json.loads(ledger_path.read_text())["items"])
                     and json.loads(p.call("marginListed")) == [{"kind": "drop", "live": False, "state": "accepted"},
                                                                 {"kind": "drop", "live": False, "state": "declined"}]),
              f"…accepted in the one list, and both cards say how they were settled ({p.call('marginListed')})")
        check(line + "\n" in p.note(), "…and no note was written: it had no line")

        # 10c. ways to keep a date as words, and old lines left alone
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "- [ ] essay\n- [ ] old line by friday\nnext item\n")
        p.open_fresh()
        count = len(p.store.read_text().splitlines())
        p.call("cursor", p.offset_of_line(p.line_of("old line")) + 8)
        p.call("cursor", p.offset_of_line(p.line_of("next item")) + 2)
        time.sleep(1)
        check("old line by friday\n" in p.note() and len(p.store.read_text().splitlines()) == count,
              "moving through an old dated line does not bind it")
        p.call("cursor", p.offset_of_line(p.line_of("essay")) + len("- [ ] essay"))
        p.call("type", " by the 19th of Feb")
        p.call("ctrlD")
        check(p.call("pending", p.line_of("essay")) == "false", "Ctrl+D on a lit-up date keeps it as words")
        p.call("cursor", p.offset_of_line(p.line_of("next item")) + 2)
        # The words on disk first (a save can take longer than a second on
        # GitHub's Windows machine), then a moment for a binding that must
        # not come.
        p.wait(lambda: "essay by the 19th of Feb\n" in p.note(), 5)
        time.sleep(1)
        check("essay by the 19th of Feb\n" in p.note() and len(p.store.read_text().splitlines()) == count,
              f"…and leaving does not bind it ({[l for l in p.note().splitlines() if 'essay' in l]}, "
              f"store {len(p.store.read_text().splitlines())} lines for {count})")
        p.call("cursor", p.offset_of_line(p.line_of("essay")) + 8)
        p.call("ctrlD")
        check(p.wait(lambda: "- [ ] essay 📅 " in p.note() and "^d" in p.note()), "Ctrl+D again makes it the deadline")
        # Ctrl+Z right after a binding: the words come back, the deadline goes
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "- [ ] read ch.7\nnext item\n")
        p.open_fresh()
        count = len(p.store.read_text().splitlines())
        p.call("cursor", p.offset_of_line(p.line_of("read ch.7")) + len("- [ ] read ch.7"))
        p.call("type", " by tomorrow")
        p.call("cursor", p.offset_of_line(p.line_of("next item")) + 2)
        check(p.wait(lambda: "read ch.7 📅 " in p.note() and len(p.store.read_text().splitlines()) == count + 1), "bound as it was left")
        p.call("undo")
        check(p.wait(lambda: "- [ ] read ch.7 by tomorrow\n" in p.note() and len(p.store.read_text().splitlines()) == count),
              f"Ctrl+Z: the words are back and the deadline it made is gone ({p.note()[-60:]!r}; "
              f"store {len(p.store.read_text().splitlines())} lines for {count}: {p.store.read_text().splitlines()[-2:]}; "
              f"{p.call('checkState')})")
        p.call("cursor", p.offset_of_line(p.line_of("read ch.7")) + 8)
        p.call("cursor", p.offset_of_line(p.line_of("next item")) + 2)
        time.sleep(1)
        check("read ch.7 by tomorrow\n" in p.note(), "…and it is not bound again")

        # A date meant but not read (2026-11-28, the deadlines pass): never
        # bound, never in silence. Said as the line is left; Ctrl+D asks
        # for one with its words in the box, and the date given takes their
        # place on the line.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "- [ ] lab report\nnext item\n")
        p.open_fresh()
        count = len(p.store.read_text().splitlines())
        p.call("cursor", p.offset_of_line(p.line_of("lab report")) + len("- [ ] lab report"))
        p.call("type", " due friday 17")
        check(p.call("pending", p.line_of("lab report")) == "true", "a date meant but not read is lit, as not a date yet")
        p.call("cursor", p.offset_of_line(p.line_of("next item")) + 2)
        check(p.wait(lambda: "did not read as a date" in p.call("hint"), 3), f"…said as the line is left ({p.call('hint')!r})")
        time.sleep(0.5)
        check(len(p.store.read_text().splitlines()) == count, "…and nothing is bound")
        p.call("cursor", p.offset_of_line(p.line_of("lab report")) + 8)
        p.call("ctrlD")
        check(p.call("whenText") == "friday 17", f"Ctrl+D asks, the words in the box ({p.call('whenText')!r})")
        p.call("when", "friday 17:00")
        check(p.wait(lambda: re.search(r"^- \[ \] lab report 📅 \d{4}-\d\d-\d\d 17:00 \^d\d+$", p.lines()[p.line_of("lab report")])),
              f"…and the date given takes their place ({p.lines()[p.line_of('lab report')]!r})")

        # 10c, Tab: it takes a lit date there and then, and the line goes on
        # being written: typing right after it, before the store has
        # answered with the number, lands in the words and the number at
        # the end; Enter right after it steps over the date.
        TAB = 0x01000001
        # Offsets as the page counts them: 📅 is two UTF-16 units there.
        at = lambda i: sum(len(l.encode("utf-16-le")) // 2 + 1 for l in p.lines()[:i])
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "- [ ] call mum\nnext item\n")
        p.open_fresh()
        count = len(p.store.read_text().splitlines())
        p.call("cursor", p.offset_of_line(p.line_of("call mum")) + len("- [ ] call mum"))
        p.call("type", " by fri 17:00")
        check(p.call("pageKey", TAB, 0) == "true", "Tab on a lit date is taken")
        p.call("type", "about the trip")
        line = lambda: p.lines()[p.line_of("call mum")]
        check(p.wait(lambda: re.search(r"^- \[ \] call mum about the trip +📅 \d{4}-\d\d-\d\d 17:00 \^d\d+$", line())),
              f"…the date is the deadline, the words typed after Tab are the line's ({line()!r})")
        check(len(p.store.read_text().splitlines()) == count + 1, "…one deadline added")
        n = int(re.search(r"\^d(\d+)", line()).group(1))
        p.call("cursor", at(p.line_of("next item")) + 2)
        check(p.wait(lambda: p.deadline(n)["title"] == "call mum about the trip" and "call mum about the trip 📅 " in p.note()),
              f"left, its words are the deadline's title ({p.deadline(n)})")
        check(p.call("pageKey", TAB, 0) == "false", "Tab on a line with nothing lit is the line's own (nesting)")
        p.call("cursor", at(p.line_of("next item")) + len("next item"))
        p.call("enter")
        p.call("type", "- [ ] essay due mon")
        p.call("pageKey", TAB, 0)
        p.call("enter")
        p.call("type", "outline")
        check(p.wait(lambda: re.search(r"^- \[ \] essay 📅 \S+ \^d\d+$", p.lines()[p.line_of("essay")]) is not None),
              f"Enter right after Tab: the box keeps its date and number ({p.lines()[p.line_of('essay')]!r})")
        check(p.lines()[p.line_of("essay") + 1] == "- [ ] outline", f"…and the new line is the next box ({p.lines()[p.line_of('essay') + 1]!r})")
        # Ctrl+Z after Tab: the words come back, the deadline goes.
        p.call("cursor", at(p.line_of("outline")) + len("- [ ] outline"))
        p.call("type", " by tomorrow")
        count = len(p.store.read_text().splitlines())
        p.call("pageKey", TAB, 0)
        check(p.wait(lambda: re.search(r"outline +📅 \S+ \^d\d+", p.call("text")) is not None and len(p.store.read_text().splitlines()) == count + 1),
              "Tab binds it")
        p.call("undo")
        check(p.wait(lambda: "- [ ] outline by tomorrow\n" in p.note() and len(p.store.read_text().splitlines()) == count),
              "Ctrl+Z after Tab: the words are back and the deadline it made is gone")
        # Enter at the end of a bound line's words: the new line, and the
        # cursor in it (until 2026-10-27 the cursor stayed behind).
        p.call("cursor", at(p.line_of("essay")) + len("- [ ] essay"))
        p.call("enter")
        p.call("type", "bound too")
        check(p.lines()[p.line_of("essay") + 1] == "- [ ] bound too", f"Enter after a bound line's words: typing goes on in the new line ({p.lines()[p.line_of('essay') + 1]!r})")

        # 10e. a list written with dates: every item is bound as it is left,
        # and the list goes to the agent only after that
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Dates\n")
        p.open_fresh()
        p.call("cursorEnd")
        p.call("enter")
        for item in ("Roles planned by 30 oct", "Initial paper by 30 nov", "final paper by 15 jan"):
            p.call("type", ("- [ ] " if item.startswith("Roles") else "") + item)
            p.call("enter")
        p.call("enter")   # the empty item: leaving the list
        # The send prompt went on 2026-10-15: leaving a list interrupts
        # nothing, and the dates bind all the same.
        check(p.call("ask") == "null", "leaving the list asks nothing")
        check(p.wait(lambda: p.call("text").count(" ^d") == 3), "…and every dated item is bound")
        text = p.call("text")
        check("by 30 oct" not in text and "by 15 jan" not in text,
              f"…with its cue words gone ({text.count(' ^d')} of 3)")
        # Ctrl+Enter reads the sign on the block under the cursor.
        p.call("cursor", p.offset_of_line(p.line_of("Initial paper")) + 10)
        check(p.wait(lambda: p.call("sign") == "checkbox"), f"a box is a sign the header can see ({p.call('sign')})")
        p.call("cursor", 1)
        check(p.wait(lambda: p.call("sign") == ""), "a line with no sign offers nothing")
        p.call("askNow")
        check(p.wait(lambda: json.loads(p.call("panes"))["right"] == "day") and p.call("ask") == "null"
              and len(json.loads(p.call("dayRefs"))) == 1,
              f"…and chatting anyway opens the one chat, the block attached, nothing sent ({p.call('panes')}, {p.call('dayRefs')})")
        p.call("closePanes")

        # 10d. one line, one deadline: the page's own binding and the agent's
        # proposal for the same line do not make two, in either order
        p.pomo("add", "Canvas course and thesis suggestions", "today")   # accepted, not yet bound
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "- [ ] Take a look into the Canvas course and thesis suggestions\nnext\n")
        p.open_fresh()
        count = len(p.store.read_text().splitlines())
        p.call("cursor", p.offset_of_line(p.line_of("Canvas")) + len("- [ ] Take a look into the Canvas course and thesis suggestions"))
        p.call("type", " by today")
        p.call("cursor", p.offset_of_line(p.line_of("next")) + 2)
        check(p.wait(lambda: "suggestions 📅 " in p.note() and "^d" in p.note()) and len(p.store.read_text().splitlines()) == count,
              "written and left, it binds the deadline already there, adds none")
        line = next(l for l in p.lines() if "Canvas" in l)
        h = blocks.split(line)[0]["hash"]
        (p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").write_text(json.dumps({"blocks": {h: {
            "state": "reply", "reply": "Today?", "read": True,
            "proposals": [{"kind": "deadline", "title": "Take a look into the Canvas course and thesis suggestions",
                           "when": f"today ({dt.date.today():%Y-%m-%d})", "project": "respro"}]}}}))
        p.call("cursor", p.offset_of_line(p.line_of("Canvas")) + 8)
        time.sleep(0.4)
        p.call("acceptAt", 0)
        time.sleep(1.5)
        check(len(p.store.read_text().splitlines()) == count, "accepting the agent's proposal for it afterwards adds none either")

        # 11. projects in the sidebar: the tags that exist, a class started
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        pd.mkdir(parents=True, exist_ok=True)
        soon = dt.date.today() + dt.timedelta(days=1)
        (pd / "intsem.md").write_text(f"# Interdisciplinary Seminar\n\n- Tag: `#intsem`\n  - {soon:%a %d %b}: 10:45–12:15 (Gold)\n")
        (pd / "dtm.md").write_text("# Design Theory & Methods\n\n- Tag: `#dtm`\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Morning notes.\n")
        p.open_fresh()
        p.call("openDay", YDAY)
        p.wait(lambda: p.call("header") != "" and not p.call("header").startswith(dt.date.today().strftime("%A")))
        p.call("sidebar")
        check(p.wait(lambda: json.loads(p.call("projects")) == ["intsem|tomorrow 10:45 · Gold", "dtm|"]),
              f"the sidebar lists the projects, soonest first ({p.call('projects')})")
        p.call("startClass", 0)
        check(p.wait(lambda: p.note().endswith("Morning notes.\n\n# Interdisciplinary Seminar #intsem\n")),
              "starting a class from another day writes its heading at the end of today's note")
        check(p.call("header").startswith(dt.date.today().strftime("%A")) and int(p.call("cursorLine")) == len(p.lines()) - 1,
              "…opens today with the cursor under it")
        p.call("insert", "first point")
        check(p.call("projectKey", 1, 0x01000004, 0x04000000) == "true", "Ctrl+Enter on a project in the sidebar is taken")
        check(p.wait(lambda: "first point #dtm " in p.call("text")), "…and puts just its tag at the cursor")

        # 11b. a project's notes: every section of its tag, newest first,
        # opened in place. The claiming rule is the runner's; what matters
        # here is that the list is right and Enter lands on the heading.
        p.call("closeAll")
        (p.daily / f"{YDAY}.md").write_text(
            header(YDAY)
            + "# Interdisciplinary Seminar #intsem\nGabriel on sovereignty\n"
            + "## Learning goals\n- [ ] send the email\n"
            + "# Design Theory & Methods #dtm\n## Methods\nnot intsem's\n")
        (p.daily / f"{TODAY}.md").write_text(
            header(TODAY) + "Morning notes.\n\n# Interdisciplinary Seminar #intsem\n## Today's seminar\nthe second week\n")
        p.open_fresh()
        p.call("sidebar")
        p.wait(lambda: len(json.loads(p.call("projects"))) == 2)
        # Enter on a project opens its notes; writing into the note is the
        # shifted pair (inverted 2026-10-15).
        p.call("projectEnter", 0, "false", "false")
        check(p.wait(lambda: len(json.loads(p.call("sections"))) == 2),
              f"the project's sections, both days ({p.call('sections')})")
        se = json.loads(p.call("sections"))
        check(se[0].startswith(TODAY) and se[1].startswith(YDAY), f"newest first ({se})")
        check(se[0].split("|")[1] == "Interdisciplinary Seminar", f"the heading without its tag ({se[0]})")
        check(se[0].split("|")[2] == "Today's seminar" and "Learning goals" in se[1],
              f"what is under it, as its index ({se})")
        check("Methods" not in p.call("sections"), "another H1's section is not in the list")
        check(json.loads(p.call("panel"))["project"] is True and json.loads(p.call("panel"))["margin"] is False,
              "the project is in the sidebar, and the agent's margin stays shut")
        p.call("openSection", 1)
        check(p.wait(lambda: p.call("header") != "" and not p.call("header").startswith(dt.date.today().strftime("%A"))),
              "Enter on an older section opens its day")
        check(p.wait(lambda: p.lines()[int(p.call("cursorLine"))] == "# Interdisciplinary Seminar #intsem"),
              f"…with the cursor on that section's heading ({p.lines()[int(p.call('cursorLine'))]!r})")
        check(json.loads(p.call("panel"))["project"] is True,
              "…and the list stays, as the calendar does after opening a day")
        # Only the project's part of that day is drawn (Focus.js, 2026-11-11).
        check(p.wait(lambda: p.call("focusTag") == "intsem"), f"…and only #intsem's part of it is drawn ({p.call('focusTag')!r})")
        shown = json.loads(p.call("shownLines"))
        check("# Interdisciplinary Seminar #intsem" in shown and "- [ ] send the email" in shown
              and "## Methods" not in shown and "not intsem's" not in shown,
              f"…its section, not the other course's ({shown})")
        p.call("unfocus")
        check(p.call("focusTag") == "" and "## Methods" in json.loads(p.call("shownLines")), "…and the whole day comes back")
        p.call("toggleFocus")
        check(p.call("focusTag") == "intsem", "the key focuses on the section the cursor is in")
        # The list follows the note (2026-11-11): what is written in the
        # section shows in its row once saved, the highlight still on it.
        t = p.call("text")
        p.call("cursor", t.index("- [ ] send the email") + len("- [ ] send the email"))
        p.call("insert", "\n- [ ] read the paper")
        check(p.wait(lambda: json.loads(p.call("sectionCounts"))[1:] == ["2 open"]),
              f"a box written in the section is counted in the project's list ({p.call('sectionCounts')})")
        check(p.call("sectionFocus") == "1", f"…the highlight still on that day's section ({p.call('sectionFocus')})")
        p.call("unfocus")
        p.call("leaveProject")
        check(p.wait(lambda: json.loads(p.call("sections")) == []), "← goes back to the projects")
        before = p.note()
        check(p.call("projectKey", 0, 0x53, 0) == "false" and p.note() == before,
              "s on a project writes nothing now (letters find a project)")
        check(p.call("projectKey", 0, 0x01000004, 0x02000000) == "true", "Shift+Enter on a project is taken")
        check(p.wait(lambda: p.note().rstrip().endswith("# Interdisciplinary Seminar #intsem")),
              "…and starts a new section for it")
        check(json.loads(p.call("panel"))["project"] is False, "…and does not open the project")
        p.call("openProject", 1)
        check(p.wait(lambda: json.loads(p.call("sections")) == [f"{YDAY}|Design Theory & Methods|Methods"]),
              f"the other project has its own one ({p.call('sections')})")
        p.open_fresh()
        check(json.loads(p.call("panel"))["margin"] is False,
              "a page opened from nothing shows the note alone, not the last panel")

        # 11c. private: the note the agent may not see. The mark is one line
        # of frontmatter, because that is what the runner reads; the page
        # never offers the agent while it is there.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Dear diary.\n")
        p.open_fresh()
        check(p.call("isPrivate") == "false" and p.call("agentOn") == "true", "a note starts open to the agent")
        # The header's right side (2026-11-26, the header pass): the words
        # to click, then the saved dot; the agent's status only while it
        # has one.
        hw = lambda: json.loads(p.call("headerWords"))
        # In the window there is no other shape to offer: no "window", no
        # "pin" (2026-11-27, the shape pass).
        check(p.wait(lambda: hw()[-2:] == ["private", "●"] or hw()[-4:-2] == ["private", "|"]),
              f"the header reads private, the saved dot: no \"chat\" (2026-12-02) ({hw()})")
        check("pin" not in hw() and "window" not in hw(), f"…and in the window, no word for the shape ({hw()})")
        # Ctrl+Enter on a block with no sign for the agent: the one chat
        # opens with the block attached (2026-12-01).
        p.call("cursorEnd")
        p.call("askNow")
        check(p.wait(lambda: json.loads(p.call("panes"))["right"] == "day" and len(json.loads(p.call("dayRefs"))) == 1),
              f"Ctrl+Enter opens the one chat, the block attached ({p.call('panes')}, {p.call('dayRefs')})")
        # Made private with the one chat open on its block, the block's chip
        # is let go: the agent sees nothing of it.
        p.call("togglePrivate")
        check(p.wait(lambda: p.call("isPrivate") == "true"), "the header's word marks the note private")
        check(p.wait(lambda: p.note().startswith("---\nagent: false\n---\n")),
              f"…by writing the line the runner reads ({p.note()[:40]!r})")
        check("Dear diary." in p.note() and "|agent]]" in p.note(), "…leaving the note and its link line alone")
        check(p.call("agentOn") == "false", "…and the page stops offering the agent at all")
        check(p.wait(lambda: json.loads(p.call("dayRefs")) == []), f"…and the chip of its block is let go ({p.call('dayRefs')})")
        p.call("closePanes")
        check(p.wait(lambda: "private" in " ".join(hw()) and not any(w in ("chat", "chat about this note") for w in hw())),
              f"…the header offers no chat at all: a private note has none (2026-12-01) ({hw()})")
        # The plan and the briefs are passes of their own, started when the
        # page opened; one may still be writing its payload a second later
        # (on Windows, where the agent is slower to start, it was): not an
        # ask, so not counted.
        def asked():
            pl = p.state / "longhand" / "payloads"
            return {x.name for x in pl.glob("*") if not re.search(r"-(plan|brief-[\d-]+)\.md$", x.name)} if pl.is_dir() else set()
        before = asked()
        p.call("cursorEnd")
        p.call("type", " Is this ok?")
        p.call("askNow")
        time.sleep(1)
        after = asked()
        check(after == before, f"asking on a private note runs nothing ({len(before)} → {len(after)}: {sorted(after - before)})")
        p.call("togglePrivate")
        check(p.wait(lambda: p.call("isPrivate") == "false"), "turning it off puts the day back")
        check(p.wait(lambda: not p.note().startswith("---")), f"…with no frontmatter left behind ({p.note()[:20]!r})")

        # 11d. `@` calls a project, the same vocabulary as the sidebar's list
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Notes.\n")
        p.open_fresh()
        p.wait(lambda: len(json.loads(p.call("projects"))) == 2)
        p.call("cursorEnd")
        p.call("type", "today in @")
        check(p.wait(lambda: json.loads(p.call("mention")) == ["intsem", "dtm"]),
              f"@ offers the projects ({p.call('mention')})")
        check(p.wait(lambda: json.loads(p.call("room"))["row"] == p.line_of("today in @")),
              f"…in room the line opens under it, nothing drawn over ({p.call('room')})")
        p.call("type", "dt")
        check(p.wait(lambda: json.loads(p.call("mention")) == ["dtm"]), f"…narrowing as you type ({p.call('mention')})")
        p.call("mentionPick", 0, "false")
        check(p.wait(lambda: "today in #dtm " in p.call("text")), f"Enter writes its tag where the @ was ({p.call('text')[-30:]!r})")
        check(p.call("mention") == "null", "…and the list is done")
        check(p.wait(lambda: json.loads(p.call("room"))["row"] == -1), "…and the room it opened closes")
        p.call("enter")
        p.call("type", "@ints")
        check(p.wait(lambda: json.loads(p.call("mention")) == ["intsem"]), "@ at a line's start offers the same")
        p.call("mentionPick", 0, "true")
        check(p.wait(lambda: "# Interdisciplinary Seminar #intsem" in p.call("text")),
              f"Shift+Enter starts the class there ({p.call('text')[-40:]!r})")
        p.call("enter")
        p.call("type", "mail me at pedro@it")
        check(p.call("mention") == "null", "an address is not a call")

        # `#` offers the tags that exist (2026-10-18): the projects', then the
        # ones written in the notes; not for a heading, not for a tag done.
        p.call("enter")
        p.call("type", "#")
        time.sleep(0.3)
        check(p.call("mention") == "null", "a lone # (a heading on its way) offers nothing")
        p.call("type", "d")
        check(p.wait(lambda: (json.loads(p.call("mention")) or [""])[0] == "dtm"),
              f"#d offers the tags that exist, the one starting so first ({p.call('mention')})")
        p.call("mentionPick", 0, "true")
        check(p.wait(lambda: p.call("text").endswith("#dtm ")), f"…Enter (even shifted) writes it ({p.call('text')[-20:]!r})")
        p.call("type", "and #intsem")
        time.sleep(0.3)
        check(p.call("mention") == "null", "…and a tag written in full is left as it is: Enter stays a new line")

        # 11d'. making a project (2026-10-22): when nothing matches, a tag
        # nothing goes by yet. Under `@` Enter makes it; under `#` the row
        # waits for ↓, so Enter stays a new line. The runner writes its file.
        pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        KEY_DOWN, KEY_ENTER = 0x01000015, 0x01000004
        p.call("enter")
        p.call("type", "for the @thes")
        check(p.wait(lambda: json.loads(p.call("mention")) == ["+thes"]) and int(p.call("mentionFocus")) == 0,
              f"@ with nothing matching offers to make it, ready for Enter ({p.call('mention')})")
        p.call("type", "is")
        check(p.wait(lambda: json.loads(p.call("mention")) == ["+thesis"]), "…as you type on")
        p.call("mentionPick", 0, "false")
        check(p.wait(lambda: (json.loads(p.call("askingName")) or {}).get("tag") == "thesis"), "Enter asks its name")
        check(p.wait(lambda: json.loads(p.call("room"))["row"] == p.line_of("for the @thesis")),
              f"…under the line, in the room it opens ({p.call('room')})")
        p.call("projectName", "Master Thesis")
        check(p.wait(lambda: "for the #thesis " in p.call("text")), f"the tag is written where the @ was ({p.call('text')[-30:]!r})")
        check(p.wait(lambda: (pd / "thesis.md").exists()) and (pd / "thesis.md").read_text() == "# Master Thesis\n\n- Tag: `#thesis`\n",
              "…and the project made, its name as given")
        check(p.wait(lambda: any(x.startswith("thesis|") for x in json.loads(p.call("projects")))), "…in the projects the sidebar lists")
        check(p.wait(lambda: p.call("hint") == "#thesis is a project now"), f"…and says so ({p.call('hint')!r})")
        p.call("enter")
        p.call("type", "an idea #bikes")
        check(p.wait(lambda: json.loads(p.call("mention")) == ["+bikes"]) and int(p.call("mentionFocus")) == -1,
              f"a new # offers it too, waiting ({p.call('mention')}, {p.call('mentionFocus')})")
        check(p.call("keyPage", KEY_ENTER, 0) == "false", "…Enter is still the note's")
        check(p.call("keyPage", KEY_DOWN, 0) == "true" and int(p.call("mentionFocus")) == 0, "↓ chooses it")
        p.call("keyPage", KEY_ENTER, 0)
        check(p.wait(lambda: (json.loads(p.call("askingName")) or {}).get("tag") == "bikes"), "…then Enter asks its name")
        p.call("closeProjectName")
        time.sleep(0.4)
        check(p.call("askingName") == "null" and "an idea #bikes" in p.call("text") and not (pd / "bikes.md").exists(),
              "Esc leaves the tag as written, and makes nothing")
        p.call("type", " #12")
        time.sleep(0.3)
        check(p.call("mention") == "null", "a tag that is a number is never offered as a project")
        p.call("sidebarProject", "Bikeability in Linz #bikes")
        check(p.wait(lambda: (pd / "bikes.md").exists()) and (pd / "bikes.md").read_text() == "# Bikeability in Linz\n\n- Tag: `#bikes`\n"
              and p.call("addingProject") == "false", "the sidebar's field makes one: its name, and its #tag")
        # Made and read back before the next: its file is written before the
        # runner ends, and one asked meanwhile is "still making the last one"
        # (a slower end on Windows; 2026-11-25 on GitHub's machine).
        p.wait(lambda: any(t.startswith("bikes|") for t in json.loads(p.call("projects"))), 10)
        p.call("sidebarProject", "#DTM")
        check(p.wait(lambda: p.call("hint") == "#DTM is a project already"), f"…never one that exists ({p.call('hint')!r})")
        for f in ("thesis.md", "bikes.md"):
            (pd / f).unlink()

        # 11e. emphasis: Ctrl+B writes the markers the file keeps, and the
        # sidebar moved to the shifted pair to make room for it.
        CTRL, SHIFT, KEY_B = 0x04000000, 0x02000000, 0x42
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "read chapter seven\n")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("read chapter")) + 9)
        check(p.call("keyPage", KEY_B, CTRL) == "true", "Ctrl+B is taken by the note")
        check(p.wait(lambda: "read **chapter** seven" in p.call("text")),
              f"…and bolds the word under the cursor ({p.call('text')!r})")
        check(json.loads(p.call("panel"))["project"] is False and p.call("keyPage", 0x5c, CTRL) == "true",
              "Ctrl+\\ is taken too")
        check(p.wait(lambda: "**chapter**" in p.note()), "…and does not touch the words")
        # Words selected inside one line are the field's own selection, not
        # the editor's: they are what is wrapped, never the word after them
        # (2026-11-04), and a space at the edge stays outside the markers.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "Many biases are available\n")
        p.open_fresh()
        at = p.offset_of_line(p.line_of("Many biases"))
        p.call("selectInLine", at + 5, at + 16)
        p.call("keyPage", KEY_B, CTRL)
        check(p.wait(lambda: "Many **biases are** available" in p.call("text")),
              f"Ctrl+B bolds the words selected in a line, its space left out ({p.call('text')!r})")
        p.call("selectInLine", at, at + 5)
        p.call("keyPage", 0x49, CTRL)
        check(p.wait(lambda: "*Many* **biases are** available" in p.call("text")),
              f"…and Ctrl+I makes them italic the same way ({p.call('text')!r})")

        # 11e'. Ctrl+K makes a link (2026-10-28): words selected become its
        # text and the cursor waits between the parentheses for the address;
        # with none, `[]()` and the cursor between the brackets.
        KEY_K = 0x4b
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "see the reading list\n")
        p.open_fresh()
        at = p.offset_of_line(p.line_of("see the reading"))
        p.call("selectSpan", at + 8, at + 20)
        check(p.call("keyPage", KEY_K, CTRL) == "true", "Ctrl+K is taken by the note")
        check(p.wait(lambda: "see the [reading list]()" in p.call("text")), f"…and makes the words selected a link ({p.call('text')!r})")
        check(int(p.call("cursorAt")) == at + 23, f"…the cursor between its parentheses ({p.call('cursorAt')} vs {at + 23})")
        p.call("cursorEnd")
        end = int(p.call("cursorAt"))
        p.call("keyPage", KEY_K, CTRL)
        check(p.wait(lambda: p.call("text")[end:end + 4] == "[]()") and int(p.call("cursorAt")) == end + 1,
              f"…with nothing selected, an empty one and the cursor between the brackets ({p.call('text')[-12:]!r}, {p.call('cursorAt')})")
        p.call("closeAll")                 # closing saves the link just made: write after it
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "see the reading list\n")
        p.open_fresh()
        p.call("selectInLine", at + 8, at + 20)
        p.call("keyPage", KEY_K, CTRL)
        check(p.wait(lambda: "see the [reading list]()" in p.call("text")) and int(p.call("cursorAt")) == at + 23,
              f"…and words selected inside one line are its text too ({p.call('text')!r}, {p.call('cursorAt')})")

        # 11f. emphasis, drawn: the markers go to nothing and the words
        # carry the weight, while the field underneath still holds the line
        # character for character — every offset in the editor counts on it.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "read **chapter** seven\nplain 2 * 3 line\n")
        p.open_fresh()
        rich = json.loads(p.call("drawn", p.line_of("read **chapter**")))
        check(rich["rich"] is True, "a line with emphasis is drawn, not shown")
        check(rich["plain"] == "read **chapter** seven" and rich["len"] == 22,
              f"…over the line as it is on disk ({rich!r})")
        flat = json.loads(p.call("drawn", p.line_of("plain 2 *")))
        check(flat["rich"] is False, "arithmetic is not emphasis")
        # Break the pair and the markers come back: that is how you edit them.
        # A marker is one thing to the cursor: it never stands inside one.
        # Where it stands is right after the letter on its left, as in Google
        # Docs (2026-11-27): before a bold word outside its stars, after the
        # word inside them, so what is typed takes the left letter's look.
        at = p.offset_of_line(p.line_of("read **chapter**"))
        for asked, rests, why in ((at + 6, at + 5, "between the opening stars"),
                                  (at + 5, at + 5, "before them"),
                                  (at + 15, at + 14, "between the closing stars"),
                                  (at + 16, at + 14, "after them")):
            p.call("cursor", asked)
            got = int(p.call("cursorAt"))
            check(got == rests, f"a cursor put {why} rests after the letter on its left ({got} vs {rests})")

        star = p.offset_of_line(p.line_of("read **chapter**")) + 15
        p.call("erase", star, star + 1)           # one star of the closing pair
        check(p.wait(lambda: "read **chapter* seven" in p.call("text")),
              f"a marker can be deleted ({p.call('text')!r})")
        check(p.wait(lambda: json.loads(p.call("drawn", p.line_of("read **chapter*")))["rich"] is False),
              "…and a broken pair shows itself again")

        # 11f'. arrows, drawn: `->`, `<-` and `<->` show as one arrow each,
        # the file keeps what was typed, and the cursor takes each arrow as
        # the one character it looks like.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "home -> work <- bed <-> sofa `a->b`\n")
        p.open_fresh()
        line = p.line_of("home ->")
        arrows = json.loads(p.call("drawn", line))
        check(arrows["rich"] is True and arrows["plain"] == "home -> work <- bed <-> sofa `a->b`" and arrows["len"] == 35,
              f"a line with arrows is drawn over the line as it is on disk ({arrows!r})")
        check("\u2192" in p.call("shown", line) and "\u2190" in p.call("shown", line) and "\u2194" in p.call("shown", line)
              and "a-&gt;b" in p.call("shown", line), f"…as →, ← and ↔, never in code ({p.call('shown', line)!r})")
        at = p.offset_of_line(line)
        for asked, rests, why in ((at + 6, at + 7, "inside ->"), (at + 21, at + 23, "inside <->")):
            p.call("cursor", asked)
            got = int(p.call("cursorAt"))
            check(got == rests, f"a cursor put {why} rests after it ({got} vs {rests})")
        p.call("cursor", at + 7)
        check(p.call("lineKey", 0x01000003, 0) == "true"
              and p.wait(lambda: "home  work <- bed" in p.call("text")), f"Backspace takes the arrow whole ({p.call('text')!r})")
        p.call("cursor", p.offset_of_line(line) + 18)
        check(p.call("lineKey", 0x01000007, 0) == "true"
              and p.wait(lambda: "bed  sofa" in p.call("text")), f"…and so does Delete ({p.call('text')!r})")
        p.call("cursor", p.offset_of_line(line) + 4)
        p.call("typeField", "!")
        check(p.wait(lambda: "home!  work <- bed" in p.call("text")), f"typing beside an arrow keeps it as typed ({p.call('text')!r})")

        # 11g. the agent, away: asking marks the block from the moment of the
        # ask and the mark goes when the answer is back. The page used to
        # look identical whether a pass was in flight or had died.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "@ what did I say about reviews?\n")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("@ what")) + 2)
        check(p.wait(lambda: p.call("sign") != ""),
              f"the block carries a sign for the agent ({p.call('sign')!r})")
        p.call("askNow")
        check(p.wait(lambda: "sending" in p.call("marks"), 4), f"asking marks the block ({p.call('marks')})")
        check(p.wait(lambda: "sending" not in p.call("marks"), 8), "…and the mark goes when it is back")

        # 11g'. a first ask that fails (2026-11-29, the first day with a
        # model): the reason in plain words with where to fix it, not the
        # model's raw line for six seconds; and it stays, in the block's
        # conversation, its mark in the gutter.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "what should I focus on today?\n")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("what should")) + 2)
        p.wait(lambda: p.call("sign") != "")
        (p.stub / "run-fail").write_text("")
        p.call("askNow")
        check(p.wait(lambda: "could not answer" in p.call("hint"), 10)
              and "sign-in was refused" in p.call("hint") and "Settings (" in p.call("hint")
              and "Invalid API key" not in p.call("hint"),
              f"a failed ask says why in plain words, and where to fix it ({p.call('hint')!r})")
        check(p.wait(lambda: "failed" in p.call("marks"), 4), f"…its block keeps a mark in the gutter ({p.call('marks')})")
        (p.stub / "run-fail").unlink()
        p.call("openReply")
        check(p.wait(lambda: json.loads(p.call("panel"))["margin"] is True, 4)
              and any(t.startswith("agent: could not answer: its model sign-in was refused") for t in json.loads(p.call("chat"))),
              f"…and its gutter bar opens what came of it, the failure in it ({p.call('chat')})")
        p.call("marginOpen", "false")
        p.wait(lambda: json.loads(p.call("panel"))["margin"] is False)
        # The model's words, as each route says them, in plain ones.
        for raw, want in (("Claude Code refused the run: Invalid API key · Please run /login", "sign-in was refused"),
                          ("longhand-agent: Codex is not signed in for Longhand: run `CODEX_HOME=/x codex login` once", "sign-in was refused"),
                          ("Codex: unexpected status 401 Unauthorized", "sign-in was refused"),
                          ("Codex: You exceeded your current quota, please check your plan and billing details", "out of credit"),
                          ("429 Too Many Requests: rate limit", "hit its limit"),
                          ("getaddrinfo ENOTFOUND api.anthropic.com", "could not be reached"),
                          ("Codex timed out after 600s", "timed out"),
                          ("model: claude-nope not_found_error", "was not found"),
                          ("Codex not found (codex)", "Codex is not installed"),
                          ("something else entirely", "the model said: something else")):
            got = p.call("sayError", raw)
            fixable = want in ("sign-in was refused", "out of credit", "was not found", "Codex is not installed")
            check(want in got and (("Settings (" in got) == fixable), f"plain words for {raw[:40]!r}: {got!r}")
        # An ask the agent has nothing for is never met with silence.
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "is it raining?\n")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("is it raining")) + 2)
        p.wait(lambda: p.call("sign") != "")
        (p.stub / "run-quiet").write_text("")
        p.call("askNow")
        check(p.wait(lambda: "nothing to add" in p.call("hint"), 10), f"an ask with no answer says so ({p.call('hint')!r})")
        (p.stub / "run-quiet").unlink()

        # 11h. the conversation. A block the agent has answered is not asked
        # again: Ctrl+Enter opens the chat on it, cursor in the box. The
        # hash is of the block's text, so an unchanged block would send the
        # identical question and — a run overwrites the record — throw the
        # first answer away (2026-10-15).
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "@ what should I read first?\n")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("@ what")) + 2)
        p.wait(lambda: p.call("sign") != "")
        p.call("sendChat", "is there a shorter way?")
        check(json.loads(p.call("chat")) == ["student: is there a shorter way?"],
              f"the message is in the chat at once ({p.call('chat')})")
        check(p.call("answering") == "true", "…with the agent thinking under it")
        check(p.wait(lambda: "agent: stub answer to: is there a shorter way?" in p.call("chat"), 8),
              f"…and the answer lands there ({p.call('chat')})")
        check(json.loads(p.call("chat")).count("student: is there a shorter way?") == 1
              and p.call("heldTurn") == "null",
              f"…the held turn let go of, never drawn twice ({p.call('chat')})")
        check(p.wait(lambda: p.call("answering") == "false"), "…and the thinking stops")
        # Stopped mid-answer (2026-11-18, plan item 22's "stop"): "thinking"
        # says how to stop it; Esc in the box ends the run, what was sent is
        # back in the box, nothing is written, and Esc again backs out.
        p.call("sendChat", "and the long version?")
        stop = json.loads(p.call("stopShown"))
        check(p.call("answering") == "true" and p.call("thinkingSays").startswith("thinking")
              and stop["square"] and stop["placeholder"] == "Esc stops",
              f"thinking, a stop square in the box, and the empty box says Esc stops ({stop})")
        p.call("chatBoxKey", 0x01000000)          # Esc in the box while it thinks
        check(p.wait(lambda: p.call("answering") == "false", 2), "Esc in the box while it thinks stops it at once")
        check(p.call("chatBoxText") == "and the long version?" and "back in the box" in p.call("hint"),
              f"…what was sent is back in the box, and the page says so ({p.call('chatBoxText')!r}, {p.call('hint')!r})")
        time.sleep(2.5)
        check("and the long version?" not in p.call("chat"), f"…and nothing was written ({p.call('chat')})")
        p.call("chatBoxClear")
        # …and with the mouse: the pill beside "thinking" does the same.
        p.call("sendChat", "or the short one?")
        check(p.call("answering") == "true", "another message: thinking")
        p.call("clickStop")
        check(p.wait(lambda: p.call("answering") == "false", 2) and p.call("chatBoxText") == "or the short one?"
              and not json.loads(p.call("stopShown"))["square"],
              f"a click on the square stops it too, the words back in the box, the square gone ({p.call('chatBoxText')!r})")
        p.call("chatBoxClear")
        # Answered while its run is still ending (its process closing, most
        # of a second on Windows; here the stub lingers): the thinking stops
        # with the answer, and Esc in the box stops nothing (2026-11-25: it
        # stopped the finished run and put the message back in the box).
        (p.stub / "linger").write_text("")
        p.call("sendChat", "and once more?")
        check(p.wait(lambda: "agent: stub answer to: and once more?" in p.call("chat"), 10)
              and p.call("answering") == "false" and not json.loads(p.call("stopShown"))["square"],
              f"answered while its run still ends: no more thinking, no stop square ({p.call('answering')}, {p.call('stopShown')})")
        hint, ending = p.call("hint"), p.call("runnerRunning")
        p.call("chatBoxKey", 0x01000000)
        check(ending == "true" and p.call("hint") == hint and p.call("chatBoxText") == ""
              and "agent: stub answer to: and once more?" in p.call("chat"),
              f"…and Esc there, the run still ending ({ending}), stops nothing: the answer stays, the box empty "
              f"({p.call('hint')!r}, {p.call('chatBoxText')!r})")
        (p.stub / "linger").unlink()
        p.wait(lambda: p.call("runnerRunning") == "false", 6)    # the lingering run ends
        # A run that fails (2026-11-28, the agent pane pass): what was sent
        # comes back to the box as a stop gives it back, and is not drawn as
        # sent (it was lost: the box empty, the message gone).
        (p.stub / "fail").write_text("")
        p.call("sendChat", "will this one fail?")
        check(p.wait(lambda: p.call("chatBoxText") == "will this one fail?", 10) and p.call("answering") == "false"
              and "back in the box" in p.call("hint") and "will this one fail?" not in p.call("chat"),
              f"a run that fails gives what was sent back to the box ({p.call('chatBoxText')!r}, {p.call('hint')!r}, {p.call('chat')})")
        (p.stub / "fail").unlink()
        p.call("chatBoxClear")

        before = len(list((p.state / "longhand" / "payloads").glob("*"))) \
            if (p.state / "longhand" / "payloads").is_dir() else 0
        p.call("askNow")
        time.sleep(1)
        after = len(list((p.state / "longhand" / "payloads").glob("*"))) \
            if (p.state / "longhand" / "payloads").is_dir() else 0
        check(after == before, f"asking an answered block runs nothing again ({before} → {after})")
        check(p.wait(lambda: json.loads(p.call("panes"))["right"] == "day" and len(json.loads(p.call("dayRefs"))) == 1)
              and json.loads(p.call("panes"))["here"] == "right",
              f"…it opens the one chat instead, the block attached, the keys in its box ({p.call('panes')}, {p.call('dayRefs')})")
        # Alt+→ in the note with nothing to its right: the one chat with the
        # block attached (until 2026-12-01 the block's own conversation),
        # and nothing sent.
        p.call("closePanes")
        p.call("marginOpen", "false")
        p.call("cursor", p.call("cursorAt"))
        check(p.wait(lambda: json.loads(p.call("panes"))["right"] == ""), "the pane closed")
        check(p.call("keyPage", 0x01000014, 0x08000000) == "true" and p.wait(lambda: json.loads(p.call("panes"))["right"] == "day")
              and not json.loads(p.call("panel"))["margin"],
              "Alt+→ in the note, nothing to its right: the one chat, the block attached")
        p.call("closePanes")
        after2 = len(list((p.state / "longhand" / "payloads").glob("*")))
        check(after2 == after, f"…without asking anything ({after} → {after2})")

        # 11i. a box answered, then ticked, is the same block to its
        # conversation: found by its words, whatever its box and facts
        # (2026-10-17). It used to vanish with the tick.
        q = "- [ ] should I buy a scooter?"
        qh = blocks.split(q)[0]["hash"]
        (p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").write_text(json.dumps({"blocks": {qh: {
            "state": "reply", "reply": "What would you use it for?", "read": True, "head": q,
            "chat": [{"role": "student", "text": "commuting"}, {"role": "agent", "text": "a bike will do"}]}}}))
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + q + "\n")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("scooter")) + 8)
        check(p.wait(lambda: p.call("reply") == "What would you use it for?"), "an answered box shows its reply")
        # The student's word on it (the improvement loop): from the margin,
        # kept on the block; the same word again takes it back.
        day_state = p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json"
        rating = lambda: (json.loads(day_state.read_text())["blocks"][qh].get("rating") or {}).get("value")
        p.call("rate", "down")
        check(p.wait(lambda: rating() == "down"), "a reply rated not helpful from the margin is kept on its block")
        p.call("rate", "down")
        check(p.wait((lambda: rating() is None)), "…and the same word again takes it back")
        p.call("tick", p.line_of("scooter"))
        check(p.wait(lambda: "- [x] should I buy a scooter?" in p.call("text")), "…ticked")
        check(p.wait(lambda: p.call("reply") == "What would you use it for?") and p.call("askWord") == "reply",
              f"…and the ticked box still has its conversation ({p.call('reply')!r}, {p.call('askWord')})")
        check("reply" in p.call("marks"), f"…still marked as answered ({p.call('marks')})")
        p.call("sendChat", "and in winter?")
        check(p.wait(lambda: "agent: stub answer to: and in winter?" in p.call("chat"), 8)
              and "agent: a bike will do" in p.call("chat"),
              f"…and talking to it carries on the same conversation ({p.call('chat')})")
        p.call("cursor", p.offset_of_line(p.line_of("scooter")) + len(p.lines()[p.line_of("scooter")]))
        p.call("insert", " ⏫")
        p.call("cursor", p.offset_of_line(p.line_of("scooter")) + 8)
        check(p.wait(lambda: "scooter? ⏫" in p.call("text")) and p.wait(lambda: "agent: a bike will do" in p.call("chat")),
              f"…a priority set on it leaves it too ({p.lines()[p.line_of('scooter')]!r})")
        p.call("cursor", p.offset_of_line(p.line_of("scooter")) + len("- [x] should I buy a scooter?"))
        p.call("insert", " now")
        p.call("cursor", p.offset_of_line(p.line_of("scooter")) + 8)
        # Its words changed (2026-10-18): still the block its conversation is
        # about, carried on its line in the layer (threads.json).
        check(p.wait(lambda: "scooter? now ⏫" in p.call("text")) and p.wait(lambda: p.call("askWord") == "reply")
              and "agent: a bike will do" in p.call("chat"),
              f"…and so do other words: the conversation stays ({p.lines()[p.line_of('scooter')]!r}, {p.call('askWord')})")
        threads = p.state / "longhand" / "threads.json"
        check(p.wait(lambda: threads.exists() and qh in threads.read_text() and "should I buy a scooter? now" in threads.read_text()),
              "…kept in the layer by the line's new words, never in the note")
        p.call("closeAll")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("scooter")) + 8)
        check(p.wait(lambda: p.call("askWord") == "reply") and p.wait(lambda: "agent: a bike will do" in p.call("chat")),
              "…and found again when the note is opened again")

        # 11j. what the page shows under a line opens room there: Ctrl+D's
        # "when?" pushes the next line down rather than covering it, and a
        # passing word goes to the header's status line (2026-10-17).
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "- [ ] first\n- [ ] second\n")
        p.open_fresh()
        a, b = p.line_of("first"), p.line_of("second")
        p.call("cursor", p.offset_of_line(a) + 6)
        time.sleep(0.3)
        before = float(p.call("rowY", b))
        p.call("ctrlD")
        check(p.wait(lambda: json.loads(p.call("room"))["row"] == a), f"Ctrl+D opens room under its line ({p.call('room')})")
        def below():
            rm = json.loads(p.call("room"))
            after = float(p.call("rowY", b))
            return after >= before + rm["height"] - 1 and after >= rm["top"] + rm["height"] - 1
        check(p.wait(below, 3), f"…and the next line moves below the question ({before} → {p.call('rowY', b)}, {p.call('room')})")
        p.call("closeWhen")
        check(p.wait(lambda: abs(float(p.call("rowY", b)) - before) < 1), "…and back when it is answered or left")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "> [!private]\n> just words\n")
        p.open_fresh()
        p.call("cursor", p.call("text").index("just words") + 3)
        p.call("askNow")
        check(p.wait(lambda: p.call("status").startswith("private: the agent sees nothing")), f"a passing word is in the status line ({p.call('status')!r})")

        # A run of list items is one submission, but the mark is on the line
        # the student asked from — the whole list lighting up read as the
        # page leaving rather than the line (2026-10-15).
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) +
            "- [ ] drill the verbs\n- [ ] read chapter 7\n- [ ] hand in the sheet\n")
        p.open_fresh()
        p.call("cursor", p.offset_of_line(p.line_of("read chapter 7")) + 8)
        p.wait(lambda: p.call("sign") != "")
        p.call("askNow")
        check(p.wait(lambda: "sending" in p.call("marks"), 4), "a checkbox in a list marks too")
        check(json.loads(p.call("marks")).count("sending") == 1,
              f"…only the line it was asked from ({p.call('marks')})")

        # 12. the theme: roles come from the Omarchy palette, and the four
        # heading levels are four kinds of thing (2026-10-16) — the theme's
        # chroma, that colour halfway home, the prose, the quiet grey. Each
        # rung has to be plainly not the one under it, which is a perceptual
        # distance and not a contrast ratio: the first ramp was legible at
        # every step and still read as one colour.
        pal = p.call("palette")
        heads = pal.split(" h=")[1].split(" ")[0].split(",")
        fg = pal.split(" fg=")[1].split(" ")[0]
        bg = pal.split(" bg=")[1].split(" ")[0]
        dim = pal.split(" dim=")[1].split(" ")[0]
        check("keys=0" not in pal and len(set(heads)) == 4, f"the page draws in the theme's palette ({pal[:60]}…)")
        check(pal.split(" eh=")[1].split(" ")[0] == ",".join(heads), "…and the editor draws headings with them")
        check(heads[2] == fg and heads[3] == dim,
              f"the deep levels are the prose and the grey below it ({heads[2]}, {heads[3]})")
        rgb = [int(heads[0].lstrip("#")[-6:][i:i + 2], 16) for i in (0, 2, 4)]
        check(max(rgb) - min(rgb) >= 38, f"H1 carries the theme's colour, not a grey ({heads[0]})")
        check(contrast(heads[0], bg) >= 4.4, f"…and reads at 4.5:1 ({contrast(heads[0], bg):.1f}:1)")
        gaps = [delta_e(heads[i], heads[i + 1]) for i in range(3)]
        check(min(gaps) >= 15, f"no level is mistakable for the next ({[round(g) for g in gaps]} ΔE)")

        # 12b. the measure: 80 characters at any zoom, centred; a window too
        # narrow for them wraps instead (the window is 701 wide)
        p.open_fresh()
        for z in (0.75, 1):
            p.call("zoom", z)
            time.sleep(0.4)
            lay = json.loads(p.call("layout"))
            check(79.5 <= lay["chars"] <= 80.5 and lay["x"] > 0, f"at zoom {z} a line holds 80 characters, centred ({lay})")
            check(lay["bar"]["shown"] and abs(lay["bar"]["x"] + lay["bar"]["w"] - lay["room"]) < 1
                  and lay["bar"]["x"] > lay["x"] + lay["w"],
                  f"…its scroll bar at the window's edge, out past the column, not against the words ({lay})")
        # (1.5: at 1.25 the measure counted on real prose, 2026-11-19, still
        # fits the 701 px window)
        p.call("zoom", 1.5)
        time.sleep(0.4)
        lay = json.loads(p.call("layout"))
        check(40 < lay["chars"] < 80 and lay["x"] == 0, f"zoomed past the window, the column fills it and wraps ({lay})")
        p.call("zoom", 1)

        # 12. the dashboard (2026-10-15): every open box in one place, each
        # row saying where it came from, and the three verbs an old box never
        # had. Ticking here ticks the line in the day it was written.
        KEY_RETURN, KEY_DELETE, KEY_Z, KEY_ESC = 0x01000004, 0x01000007, 0x5a, 0x01000000
        (p.daily / f"{YDAY}.md").write_text(header(YDAY)
            + "# Design Theory #dtm\n\n## Essay 2\n\n- [ ] draft the intro\n- [ ] ask about the rubric\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY)
            + "# Interdisciplinary Seminar #intsem\n\n- [ ] slides ⏳ 2030-01-02\n"
              "- [ ] read the paper ⏫\n- [ ] loose thought\n")
        p.open_fresh()
        # A line written and the dashboard opened at once: the list waits
        # for the note to be saved (it was read before, and the line was
        # missing until something else asked again, 2026-10-25).
        p.call("cursorEnd")
        p.call("insert", "\n- [ ] just written ⏫")
        p.call("dash")
        check(p.call("dashOpen") == "true", "Ctrl+T opens the dashboard")
        check(p.wait(lambda: any(r.get("text") == "just written" for r in json.loads(p.call("dashRows")))),
              f"a line written a moment before is on it (on disk: {'just written' in p.note()}; "
              f"the list's reads: {p.call('tasksTrace')})")
        p.call("dash")
        p.call("removeLine", p.line_of("just written"))
        p.wait(lambda: "just written" not in p.note())
        p.call("dash")

        def heads():
            return [r["text"] for r in json.loads(p.call("dashRows")) if r["kind"] == "head"]

        def row_now(title):
            return next((r for r in json.loads(p.call("dashRows")) if r.get("text") == title), {})

        def row(title, until=None):
            # The list is rebuilt whenever a line changes, so a row's index
            # is only good once it has stopped moving — and, after an edit,
            # once the row says what the edit made (`until`): the list is
            # read again by `longhand-agent tasks`, which on Windows takes
            # most of a second to start, and a key pressed on the row as it
            # was undoes what the last one did.
            def at():
                rows = json.loads(p.call("dashRows"))
                return next((n for n, r in enumerate(rows) if r.get("text") == title), -1), rows
            i, rows = at()
            for _ in range(20):
                time.sleep(0.3)
                j, rows = at()
                if i == j and j >= 0 and (until is None or until(rows[j])):
                    break
                i = j
            p.call("dashFocus", i)
            return rows[i] if i >= 0 else {}

        check(p.wait(lambda: heads()[-4:] == ["DOING", "TO SCHEDULE",
                                              "Interdisciplinary Seminar", "Design Theory & Methods"]),
              f"grouped by what it asks of you, then by project ({heads()})")
        rows = json.loads(p.call("dashRows"))
        band = next(r for r in rows if r["kind"] == "head" and r["text"] == "Interdisciplinary Seminar")
        check(band["tag"] == "#intsem", f"a band carries the course's own name, its tag beside it ({band})")
        check(any(r["kind"] == "month" for r in rows),
              f"the dated rows are banded by month ({[r['text'] for r in rows if r['kind'] == 'month']})")
        intro = row("draft the intro")
        check("Design Theory & Methods › Essay 2" in intro["where"],
              f"a row says where it came from, the course in full ({intro['where']!r})")
        check("written yesterday" in intro["where"], "…and when it was written")
        check("16 Oct" not in intro["where"] and "do " not in intro["where"],
              "…but not its dates, which are pills as they are in the note")
        check(row("slides")["when"] == "2030-01-02" and row("read the paper")["prio"] == 2,
              "a do-date and a priority are read off the line")

        heard = int(p.call("ticksHeard"))
        row("draft the intro")
        check(p.call("dashKey", 0x20, 0) == "true", "Space is the act that settles a row")
        check(int(p.call("ticksHeard")) == heard + 1, "…and the tick asks for its sound")
        check(p.wait(lambda: p.played.exists() and "tick.wav" in p.played.read_text()),
              "…and the sound is really played (pw-play, given tick.wav)")
        check(p.wait(lambda: "- [x] draft the intro" in (p.daily / f"{YDAY}.md").read_text()),
              "…and it ticks the line in the day it was written")
        done_on = dt.date.today().isoformat()
        check(p.wait(lambda: f"- [x] draft the intro ✅ {done_on}" in (p.daily / f"{YDAY}.md").read_text()),
              "…with the day it was done, as Obsidian Tasks writes it")
        check(p.wait(lambda: any(r.get("text") == "draft the intro" and r.get("done") for r in json.loads(p.call("dashRows")))),
              "…and it stays in the dashboard, done, rather than vanishing")
        row("draft the intro")
        p.call("dashKey", 0x4c, CTRL)
        check(p.wait(lambda: "- [ ] draft the intro\n" in (p.daily / f"{YDAY}.md").read_text()),
              "Ctrl+L on a box done today opens it again, the day taken off")
        check(int(p.call("ticksHeard")) == heard + 1, "…with no sound: an untick is not a tick")
        p.call("tickSoundToggle")
        row("draft the intro", lambda r: not r["done"])
        p.call("dashKey", 0x4c, CTRL)
        check(p.wait(lambda: "- [x] draft the intro" in (p.daily / f"{YDAY}.md").read_text())
              and int(p.call("ticksHeard")) == heard + 1, "with the sound turned off in Settings, a tick is silent")
        p.call("tickSoundToggle")
        row("draft the intro", lambda r: r["done"])
        p.call("dashKey", 0x4c, CTRL)
        p.wait(lambda: "- [ ] draft the intro\n" in (p.daily / f"{YDAY}.md").read_text())

        row("ask about the rubric")
        check(p.call("dashType", "t") == "true", "t asks when")
        check(p.wait(lambda: json.loads(p.call("dashWhenField"))["focus"]),
              f"…and the field to say it in takes the keys ({p.call('dashWhenField')})")
        p.call("dashWhen", "tomorrow")
        tomorrow = (dt.date.today() + dt.timedelta(days=1)).isoformat()
        check(p.wait(lambda: f"⏳ {tomorrow}" in (p.daily / f"{YDAY}.md").read_text()),
              f"…read by the note's own parser, written as a day with no hour ({(p.daily / f'{YDAY}.md').read_text()!r}, {p.call('editQueue')})")
        check(p.wait(lambda: any(r.get("text") == "ask about the rubric" and r["when"] == tomorrow
                                 for r in json.loads(p.call("dashRows")))),
              f"…and the row moves to DOING ({[r for r in json.loads(p.call('dashRows')) if r.get('text') == 'ask about the rubric']})")

        row("loose thought")
        check(p.call("dashType", "p") == "true", "p is taken")
        check(p.wait(lambda: "- [ ] loose thought ⏫" in p.call("text")),
              f"p gives it a priority, written as Obsidian reads it ({p.call('text')[-40:]!r})")
        # Its priority is not its identity: the cursor stays on it as the
        # row moves (2026-11-27: it fell to the next row, and the second p
        # changed that one).
        check(p.wait(lambda: p.call("focusedDashRow") == "task/loose thought" and row_now("loose thought").get("prio") == 2),
              f"…and the cursor stays on it as it moves ({p.call('focusedDashRow')})")
        check(p.call("dashKey", KEY_Z, CTRL) == "true" and p.wait(lambda: "- [ ] loose thought\n" in p.call("text")),
              "Ctrl+Z takes a priority back")
        check("priority" in p.call("hint"), f"…and says what it took back ({p.call('hint')!r})")
        row("loose thought", lambda r: r["prio"] == 0)
        p.call("dashType", "p")
        row("loose thought", lambda r: r["prio"] == 2)
        p.call("dashType", "p")
        check(p.wait(lambda: "- [ ] loose thought 🔽" in p.call("text")), "…and walks the three levels")
        row("loose thought", lambda r: r["prio"] == -1)
        p.call("dashType", "p")
        check(p.wait(lambda: "- [ ] loose thought\n" in p.call("text")), "…back round to none")

        # The days' tasks read slowly from here to the tick on the board
        # (2026-12-07, Windows CI most runs, here on every system): Space
        # comes before the list has read Ctrl+Z's taking back of the drop.
        # It "brought back" a box already open and ticked nothing, and the
        # Ctrl+Z after it took back the priority before.
        (p.stub / "slow-next").write_text("1.2")
        row("loose thought", lambda r: r["prio"] == 0)
        check(p.call("dashKey", KEY_DELETE, 0) == "true", "Delete drops it")
        gone = f"- [-] loose thought ❌ {dt.date.today().isoformat()}"
        check(p.wait(lambda: gone in p.call("text")), f"…cancelled, with the day it was dropped ({p.call('text')[-45:]!r})")
        check(p.wait(lambda: row_now("loose thought").get("cancelled") is True and row_now("loose thought").get("pills") == []),
              f"…and it stays until tomorrow, cancelled, as a deadline does ({row_now('loose thought')})")
        check(("Cmd+Z" if sys.platform == "darwin" else "Ctrl+Z") in p.call("hint"), f"…saying how it comes back ({p.call('hint')!r})")
        check(p.call("dashKey", KEY_Z, CTRL) == "true", "Ctrl+Z takes a drop back")
        check(p.wait(lambda: "- [ ] loose thought\n" in p.call("text")), "…with no mark left on the line")
        check(p.wait(lambda: "took back" in p.call("hint")), f"…and says so ({p.call('hint')!r})")
        # On the board (2026-12-02): a box with no day, ticked in the rail,
        # goes done into Today, earlier in the list than the rail. The
        # cursor stays in the rail, on the box that came after it (it
        # followed the done one into Today, a column away).
        p.call("setOrder", "board")
        def after_loose():
            rows = json.loads(p.call("dashRows"))
            at = next((n for n, r in enumerate(rows) if r.get("text") == "loose thought"), -1)
            return next((r["text"] for r in rows[at + 1:] if r["kind"] == "task" and not r["done"] and not r["cancelled"]), "") if at >= 0 else ""
        p.wait(lambda: after_loose() != "")
        # The row after it read once the list stops moving (row() waits for
        # that): Ctrl+Z's re-read can still land after the order is set
        # (a slow `longhand-agent tasks` on the Mac and Windows runners).
        row("loose thought", lambda r: not r["done"])
        nxt = after_loose()
        check(p.call("dashKey", 0x20, 0) == "true" and p.wait(lambda: "- [x] loose thought" in p.call("text"))
              and p.wait(lambda: row_now("loose thought").get("done") is True and p.call("focusedDashRow") == f"task/{nxt}"),
              f"on the board, a box with no day ticked: the cursor goes on to the next one ({nxt!r}), not with it into Today ({p.call('focusedDashRow')})")
        check(p.call("dashKey", KEY_Z, CTRL) == "true" and p.wait(lambda: "- [ ] loose thought\n" in p.call("text")),
              "…and Ctrl+Z takes the tick back")
        (p.stub / "slow-next").unlink()
        p.call("setOrder", "ask")
        # Esc backs out one step: the search first, then the dashboard.
        p.call("dashQuerySet", "loose")
        p.wait(lambda: json.loads(p.call("strip"))["query"] == "loose")
        p.call("dashKey", KEY_ESC, 0)
        check(p.wait(lambda: json.loads(p.call("strip"))["query"] == "") and p.call("dashOpen") == "true",
              "Esc on the list clears the search first, the dashboard still open")

        # 12f. the course strip (2026-11-03): ↑ from the first row climbs
        # onto it; moving along it shows each course at once; Space adds
        # one; Enter unfolds it; ⌕ takes what is typed; O orders the list.
        KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN = 0x01000012, 0x01000013, 0x01000014, 0x01000015

        def strip():
            return json.loads(p.call("strip"))

        def courses_shown():
            return [r["tag"] for r in json.loads(p.call("dashRows")) if r["kind"] == "head" and r.get("tag")]

        st = strip()
        check("intsem" in st["chips"] and st["at"] == -1 and st["shown"] == st["total"],
              f"the strip has a chip for each course with something open, the list not narrowed ({st})")
        p.call("dashFocus", 0)
        p.call("dashKey", KEY_DOWN, 0)
        p.call("dashKey", KEY_UP, 0)
        p.call("dashKey", KEY_UP, 0)
        check(strip()["at"] == 1, f"↑ from the first row climbs onto the strip, on All ({strip()})")
        p.call("dashKey", KEY_RIGHT, 0)
        first = strip()["chips"][0]
        check(p.wait(lambda: strip()["lens"] == [first] and set(courses_shown()) <= {"#" + first}),
              f"→ shows the first course at once, and only it ({strip()}, {courses_shown()})")
        check(strip()["shown"] < strip()["total"], "…the line under the strip says how much of the list it shows")
        p.call("dashKey", KEY_RIGHT, 0)
        second = strip()["chips"][1]
        check(strip()["lens"] == [second], f"→ again shows the next one instead ({strip()})")
        p.call("dashKey", 0x20, 0)
        p.call("dashKey", KEY_LEFT, 0)
        check(strip()["lens"] == [second], f"Space keeps it: moving on no longer changes what is shown ({strip()})")
        p.call("dashKey", 0x20, 0)
        check(strip()["lens"] == [second, first], f"…and Space on another adds it ({strip()})")
        p.call("dashKey", 0x20, 0)
        check(strip()["lens"] == [second], f"…or takes it out again ({strip()})")
        p.call("dashKey", KEY_LEFT, 0)
        p.call("dashKey", 0x20, 0)
        p.call("dashKey", KEY_RIGHT, 0)
        p.call("dashKey", KEY_RETURN, 0)
        check(strip()["open"] and strip()["pick"] == 1, f"Enter unfolds it, on the course the cursor was on ({strip()})")
        p.call("dashKey", KEY_DOWN, 0)
        p.call("dashKey", KEY_RETURN, 0)
        check(not strip()["open"] and strip()["lens"] == [second], f"…and Enter there shows only that one ({strip()})")
        check(p.call("dashKey", KEY_ESC, 0) == "true" and strip()["lens"] == [] and strip()["at"] == 1,
              f"Esc on the strip clears the courses first ({strip()})")
        p.call("dashKey", KEY_ESC, 0)
        check(strip()["at"] == -1 and p.call("dashOpen") == "true", "…then gives the keys back to the list, the dashboard still open")
        check(p.call("dashType", "/") == "true" and strip()["at"] == 0, "/ goes to the strip's ⌕")
        # ⌕ is a line of text of its own (2026-11-13): it has the keys, its
        # words narrow the list a frame later, → past the last letter goes
        # on to All and ← comes back into it, Esc clears it.
        sf = lambda: json.loads(p.call("dashSearchField"))
        check(p.wait(lambda: sf()["focus"], 2), f"…and gives the keys to its line of text ({sf()})")
        p.call("dashSearchInsert", "rub")
        check(p.wait(lambda: strip()["query"] == "rub" and not sf()["pending"], 2), f"what is typed there narrows the list ({sf()})")
        p.call("dashSearchCursor", 1)
        check(p.call("dashSearchKey", KEY_RIGHT, 0) == "false" and strip()["at"] == 0, "→ inside the words moves the caret, not the strip")
        p.call("dashSearchCursor", 3)
        check(p.call("dashSearchKey", KEY_RIGHT, 0) == "true" and strip()["at"] == 1 and p.wait(lambda: not sf()["focus"], 2),
              f"→ past the last letter goes on to All ({strip()}, {sf()})")
        p.call("dashKey", KEY_LEFT, 0)
        check(p.wait(lambda: sf()["focus"] and sf()["text"] == "rub", 2), f"← comes back into the words ({sf()})")
        p.call("dashSearchKey", KEY_ESC, 0)
        check(strip()["query"] == "" and sf()["text"] == "" and strip()["at"] == 0, f"Esc there clears them ({sf()})")
        drawn = lambda: json.loads(p.call("dashDrawn"))

        def settled():
            # A read of the list asked for by the edits above may still land
            # and draw rows anew (each read starts a Python: later on
            # Windows). Taken once two looks a moment apart agree.
            last = drawn()
            for _ in range(20):
                time.sleep(0.5)
                now = drawn()
                if now["shown"] == last["shown"] and now["fresh"] == 0:
                    break
                last = now
            return now
        everything = settled()["shown"]
        for ch in "rubric":
            p.call("dashType", ch)
        check(p.wait(lambda: [r.get("text") for r in json.loads(p.call("dashRows")) if r["kind"] == "task"] == ["ask about the rubric"]),
              f"typed there, words narrow the list ({strip()}, {[r.get('text') for r in json.loads(p.call('dashRows'))]})")
        # Typing never draws the list anew (2026-11-13): what the words
        # leave out is hidden, and comes back as it was.
        now = drawn()
        check(any(x.startswith("ask about the rubric") for x in now["shown"]) and len(now["shown"]) < len(everything) and now["fresh"] == 0,
              f"…the rows it keeps are the ones drawn before, none made anew ({now})")
        p.call("dashKey", 0x01000003, CTRL)                # Ctrl+Backspace
        check(strip()["query"] == "", f"Ctrl+Backspace takes the word typed, not a letter ({strip()})")
        now = drawn()
        check(now["shown"] == everything and now["fresh"] == 0, f"…and the whole list is back, the same rows ({now})")
        for ch in "rubric":
            p.call("dashType", ch)
        p.call("dashKey", KEY_ESC, 0)
        check(strip()["query"] == "" and strip()["at"] == 0, "Esc clears what was typed")
        p.call("dashKey", KEY_ESC, 0)
        # The views (2026-12-01): W the week, B the board, O the next of the
        # week, the board and by course; by date and by kind are still drawn
        # for a page.json that asks for them, and offered no more.
        p.call("dashType", "w")
        check(strip()["order"] == "week" and any(r["kind"] == "band" and r["id"] == "d0" and r["text"].endswith("today")
                                                 for r in json.loads(p.call("dashRows"))),
              f"W shows the week, a band a day, today first ({strip()})")
        p.call("dashType", "b")
        check(strip()["order"] == "board", "B shows the board")
        p.call("dashType", "o")
        check(strip()["order"] == "course" and json.loads(p.call("dashRows"))[0]["kind"] == "head"
              and json.loads(p.call("dashRows"))[0].get("tag"), f"O after the board orders the list by course ({strip()})")
        p.call("dashType", "o")
        check(strip()["order"] == "week", f"…and O again comes back to the week ({strip()})")
        p.call("setOrder", "date")
        check(strip()["order"] == "date", "…by date, still drawn when asked for")
        # The cursor in the list, no order is drawn as the cursor: the two not
        # shown have no stop of their own (-1), which is what stripAt is in the
        # list, and both were drawn filled (2026-11-25).
        check(strip()["at"] == -1 and json.loads(p.call("orderLit")) == [],
              f"in the list, no order is drawn as the cursor ({p.call('orderLit')}, {strip()})")
        # By date the bands fold: → on a folded one opens it, ← on a row
        # climbs to its band and ← again folds it; Shift and an arrow, all.
        def bands():
            return [r for r in json.loads(p.call("dashRows")) if r["kind"] == "band"]
        check(p.wait(lambda: any(b["id"] == "today" for b in bands())), f"by date, the bands, today among them ({bands()})")
        p.call("dashKey", KEY_RIGHT, SHIFT)
        check(p.wait(lambda: all(b["open"] for b in bands())), f"Shift+→ expands every band ({bands()})")
        p.call("dashKey", KEY_LEFT, SHIFT)
        check(p.wait(lambda: all(not b["open"] for b in bands() if b["count"] > 0 and b["id"] != "late")),
              f"Shift+← collapses them, all but what is late ({bands()})")
        rows = json.loads(p.call("dashRows"))
        at = int(p.call("dashAt"))
        check(rows[at]["kind"] == "band" and not rows[at]["open"], f"…the cursor on a folded band ({rows[at]})")
        p.call("dashKey", KEY_RIGHT, 0)
        check(p.wait(lambda: json.loads(p.call("dashRows"))[at]["open"]), "→ opens it")
        p.call("dashKey", KEY_RIGHT, 0)
        check(int(p.call("dashAt")) == at + 1, "→ again steps into it")
        p.call("dashKey", KEY_LEFT, 0)
        check(int(p.call("dashAt")) == at, "← climbs back to its band")
        p.call("dashKey", KEY_LEFT, 0)
        check(p.wait(lambda: not json.loads(p.call("dashRows"))[at]["open"]), "…and ← there folds it")
        check(json.loads((p.state / "longhand" / "page.json").read_text()).get("dashFolds", {}).get("*") is False,
              "the folds are kept in page.json")
        p.call("dashKey", KEY_RIGHT, SHIFT)
        p.call("setOrder", "ask")
        check(strip()["order"] == "ask" and p.wait(lambda: heads()[-4:] == ["DOING", "TO SCHEDULE",
                                                                             "Interdisciplinary Seminar", "Design Theory & Methods"]),
              f"…and back to what it asks ({heads()})")
        p.call("dashType", "1")
        check(strip()["lens"] == [first], f"1 shows the strip's first course from the list ({strip()})")
        p.call("dashType", "0")
        check(strip()["lens"] == [], "0 shows every course again")

        row("read the paper")
        p.call("dashKey", KEY_RETURN, 0x02000000)            # Shift+Enter (Enter opens its space, 2026-12-01)
        check(p.wait(lambda: p.call("dashOpen") == "false"), "Shift+Enter leaves the dashboard for the line")
        check(int(p.call("cursorLine")) == p.line_of("read the paper"),
              f"…with the cursor on it (cursor {p.call('cursorLine')}, line {p.line_of('read the paper')}, text {p.call('text')!r})")

        # 12a. one copy of a task (docs/tasks.md, 2026-10-17): Enter reaches
        # a line on any day; Ctrl+E renames; a deadline is cancelled through
        # its line; one that no note holds waits as the agent's, and Enter
        # writes it in.
        KEY_E = 0x45
        p.call("dash")
        row("ask about the rubric")
        p.call("dashKey", KEY_RETURN, 0x02000000)            # Shift+Enter
        check(p.wait(lambda: p.call("dashOpen") == "false" and "ask about the rubric" in p.call("text")),
              "Shift+Enter on a task written on another day opens that day's note")
        check(p.wait(lambda: int(p.call("cursorLine")) == p.line_of("ask about the rubric")),
              f"…with the cursor on its line ({p.call('cursorLine')})")
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))

        p.call("dash")
        row("read the paper")
        check(p.call("dashKey", KEY_E, CTRL) == "true", "Ctrl+E renames")
        p.call("dashWhen", "read the whole paper")
        check(p.wait(lambda: "- [ ] read the whole paper ⏫" in p.call("text")),
              f"…the line's words, its facts kept ({p.call('text')[-60:]!r})")
        # The rest of the map (2026-10-28): F2 renames too, Shift+T takes
        # the day to work on it off, `?` shows the keys.
        KEY_F2, KEY_T, KEY_QUESTION = 0x01000031, 0x54, 0x3f
        row("read the whole paper")
        check(p.call("dashKey", KEY_F2, 0) == "true", "F2 renames as well")
        p.call("dashWhen", "read the paper")
        check(p.wait(lambda: "- [ ] read the paper ⏫" in p.call("text")), f"…the same way ({p.call('text')[-60:]!r})")
        row("read the paper")
        p.call("dashKey", KEY_T, 0)
        p.call("dashWhen", "2030-01-05")
        check(p.wait(lambda: "read the paper ⏫ ⏳ 2030-01-05" in p.call("text")), f"t gives it a day ({p.call('text')[-60:]!r})")
        row("read the paper", lambda r: r["when"] == "2030-01-05")
        check(p.call("dashKey", KEY_T, SHIFT) == "true", "Shift+T is taken")
        check(p.wait(lambda: "- [ ] read the paper ⏫\n" in p.call("text")),
              f"…and takes the day off again, the rest of the line kept ({p.call('text')[-60:]!r})")
        check(p.call("dashKey", KEY_QUESTION, SHIFT) == "true" and p.call("keysOpen") == "true", "? in the dashboard shows the keys")
        p.call("keys")
        if p.call("dashOpen") != "true":
            p.call("dash")

        # A deadline's row shows what its line holds, as a task's does
        # (2026-10-25): the day to work on it, the priority, the estimate;
        # and t and p write them on its line.
        out = p.pomo("add", "the lab notes", "2030-01-08")
        pid = int(re.search(r"#(\d+)", out).group(1))
        p.call("cursorEnd")
        p.call("insert", f"\n- [ ] the lab notes [est:: 2h] 🔽 ⏳ 2030-01-03 📅 2030-01-08 ^d{pid}")
        p.call("cursor", 1)
        p.wait(lambda: p.deadline(pid)["link"] != "")
        # Opened afresh, the list is read again with the new line in it.
        if p.call("dashOpen") == "true":
            p.call("dash")
        p.call("dash")
        def labnotes():
            return next((r for r in json.loads(p.call("dashRows")) if r.get("text") == "the lab notes"), {})
        check(p.wait(lambda: labnotes().get("kind") == "deadline" and labnotes()["mark"] == "▽"
                     and labnotes()["pills"][0].startswith("do ") and labnotes()["pills"][-1] == "2h"),
              f"a deadline's row draws its do-date, priority and estimate ({labnotes()})")
        row("the lab notes")
        check(p.call("dashType", "p") == "true", "p on a deadline row is taken")
        check(p.wait(lambda: f"- [ ] the lab notes [est:: 2h] ⏳ 2030-01-03 📅 2030-01-08 ^d{pid}" in p.call("text")),
              f"…and walks its line's priority ({p.call('text')[-80:]!r})")
        row("the lab notes", lambda r: r["mark"] != "▽")
        check(p.call("dashType", "t") == "true", "t on a deadline row asks when")
        p.call("dashWhen", "2030-01-04")
        check(p.wait(lambda: f"⏳ 2030-01-04 📅 2030-01-08 ^d{pid}" in p.call("text")),
              f"…the day to work on it, its due date kept ({p.call('text')[-80:]!r})")
        p.call("removeLine", p.line_of(f"^d{pid}"))
        p.wait(lambda: p.deadline(pid)["status"] == "cancelled")

        out = p.pomo("add", "essay outline", "2030-01-05")
        eid = int(re.search(r"#(\d+)", out).group(1))
        p.call("cursorEnd")
        p.call("insert", f"\n- [ ] essay outline 📅 2030-01-05 ^d{eid}")
        p.call("cursor", 1)
        check(p.wait(lambda: p.deadline(eid)["link"] != ""), "a line written with a tag is the deadline's line")
        p.call("dash")
        row("essay outline")
        check(p.call("dashKey", KEY_DELETE, 0) == "true", "Delete on a deadline row is taken")
        check(p.wait(lambda: "- [-] essay outline 📅 2030-01-05 ❌" in p.call("text")),
              f"…its line is cancelled, words kept ({p.call('text')[-70:]!r})")
        check(p.wait(lambda: p.deadline(eid)["status"] == "cancelled"), "…and so is the deadline")
        p.call("dashKey", KEY_Z, CTRL)
        check(p.wait(lambda: p.deadline(eid)["status"] == "open" and f"- [ ] essay outline 📅 2030-01-05 ^d{eid}" in p.call("text")),
              f"Ctrl+Z brings both back ({p.deadline(eid)}, {p.call('text')[-80:]!r}, {p.call('checkState')})")

        # Ctrl+L ticks a deadline in the sidebar's list for its day, as in
        # the note and the dashboard: the store and its line together.
        KEY_L = 0x4c
        p.call("dash")
        p.call("sidebar")
        p.call("calDay", 2030, 1, 5)
        check(p.call("dueKey", 0, KEY_L, CTRL) == "true", "Ctrl+L in the sidebar's deadline list is taken")
        check(p.wait(lambda: p.deadline(eid)["status"] == "done"
                     and f"- [x] essay outline 📅 2030-01-05 ✅ {dt.date.today().isoformat()} ^d{eid}" in p.call("text")),
              f"…the deadline is done and its line ticked ({p.deadline(eid)}, {p.call('text')[-80:]!r})")
        p.call("dueKey", 0, KEY_L, CTRL)
        check(p.wait(lambda: p.deadline(eid)["status"] == "open" and f"- [ ] essay outline 📅 2030-01-05 ^d{eid}" in p.call("text")),
              f"…and again, open ({p.deadline(eid)}, {p.call('text')[-80:]!r})")
        # …and it stays so once the check has read the note (2026-11-15: a
        # check that read the note while the save was still on its way saw
        # the line cancelled, and cancelled its deadline again).
        def settled_open():
            st = json.loads(p.call("checkState"))
            return (not st["wanted"] and not st["checking"] and p.deadline(eid)["status"] == "open"
                    and f"- [ ] essay outline 📅 2030-01-05 ^d{eid}" in p.note())
        time.sleep(1.0)
        check(p.wait(settled_open) and (time.sleep(1.0) or settled_open()),
              f"…and stays open once the check has read the note ({p.deadline(eid)}, {p.call('checkState')}, {p.note()[-70:]!r})")
        # Ctrl+L twice at once, before the store has written the first: a
        # tick and its undo, never two ticks (2026-11-26: the second read
        # the list as it was, open, and ticked again; Windows CI caught it).
        p.call("dueKey", 0, KEY_L, CTRL)
        p.call("dueKey", 0, KEY_L, CTRL)
        time.sleep(1.0)
        check(p.wait(settled_open) and (time.sleep(1.0) or settled_open()),
              f"Ctrl+L twice at once: ticked and unticked, open again ({p.deadline(eid)}, {p.note()[-70:]!r})")
        p.call("sidebar")
        p.call("dash")

        out = p.pomo("add", "Registered topic and supervisor", "2030-01-06")
        wid = int(re.search(r"#(\d+)", out).group(1))
        check(p.wait(lambda: "NOT IN A NOTE YET" in heads()), f"a deadline no note holds waits in its own band ({heads()})")
        row("Registered topic and supervisor")
        p.call("dashKey", KEY_RETURN, 0)
        check(p.wait(lambda: f"Registered topic and supervisor 📅 2030-01-06 ^d{wid}" in p.call("text")),
              "Enter writes it into today's note")
        check(p.wait(lambda: p.deadline(wid)["link"] != ""), "…and the store knows its line")
        # …and is the agent's, though no check ran while it waited (it is
        # written in at once): the page tells the check where it came from.
        led = p.state / "longhand" / "ledger.json"
        check(p.wait(lambda: (json.loads(led.read_text())["deadlines"].get(str(wid)) or {}).get("origin") == "agent"),
              f"…and the ledger keeps it as the agent's ({json.loads(led.read_text())['deadlines'].get(str(wid))})")

        # 12c. lifespans (2026-10-17): a box counts down through the last
        # quarter of its life and then waits under "not now"; `s` puts one
        # there by hand, `s` or `r` brings it back, and the note is never
        # touched. A deadline counts down to stepping aside, and `g` grades.
        KEY_S, KEY_R, KEY_G = 0x53, 0x52, 0x47
        old = (dt.date.today() - dt.timedelta(days=20)).strftime("%Y.%m.%d")
        oldnote = p.daily / f"{old}.md"
        oldnote.write_text(header(old) + "# Design Theory #dtm\n\n- [ ] a fading thought\n- [ ] an old aside\n")
        silence = p.state / "longhand" / "silence.json"
        clock = lifespan.load(silence) or {"checked": dt.date.today().isoformat(), "boxes": {}}
        for words, days in (("a fading thought", 6), ("an old aside", 9)):
            clock["boxes"][lifespan.key_of({"project": "dtm", "text": words})] = {
                "touched": (dt.date.today() - dt.timedelta(days=days)).isoformat()}
        lifespan.save(silence, clock)
        before = oldnote.read_text()
        if p.call("dashOpen") == "false":
            p.call("dash")
        check(p.wait(lambda: "goes quiet tomorrow" in row("a fading thought").get("where", "")),
              f"a box in its last day says so on its row ({row('a fading thought')})")
        def band(name):
            return next(((n, r) for n, r in enumerate(json.loads(p.call("dashRows"))) if r["kind"] == "band" and r["id"] == name),
                        (-1, {}))
        check(p.wait(lambda: band("shelf")[1].get("open") is False and row("an old aside") == {}),
              "a box whose silence ran out leaves the list, folded into a band")
        p.call("dashFocus", band("shelf")[0])
        p.call("dashKey", KEY_RETURN, 0)
        check(p.wait(lambda: band("shelf")[1].get("open") is True and "gone quiet" in row("an old aside").get("where", "")),
              f"Enter unfolds it: there to be found ({band('shelf')})")
        p.call("dashFocus", band("shelf")[0])
        p.call("dashKey", KEY_RETURN, 0)
        check(p.wait(lambda: band("shelf")[1].get("open") is False and row("an old aside") == {}),
              "…and folds it again (until 2026-11-27 it stayed open until the dashboard closed)")
        p.call("dashFocus", band("shelf")[0])
        p.call("dashKey", KEY_RETURN, 0)
        p.wait(lambda: band("shelf")[1].get("open") is True)
        row("an old aside")
        check(p.call("dashKey", KEY_S, 0) == "true", "s is taken")
        check(p.wait(lambda: row("an old aside").get("away") == ""), "s on a box that is away brings it back")
        row("a fading thought")
        p.call("dashKey", KEY_S, 0)
        check(p.wait(lambda: row("a fading thought").get("away") == "shelved"), "s puts a live box aside")
        row("a fading thought")
        check(p.call("dashKey", KEY_R, 0) == "true", "r is taken")
        check(p.wait(lambda: row("a fading thought").get("away") == ""
                     and "goes quiet" not in row("a fading thought").get("where", "")),
              "r keeps it: back, its clock started again")
        # Two boxes put aside in a row, faster than the first is written:
        # both are (the second was lost, 2026-10-25). The list read once it
        # has stopped moving after `r` (2026-11-26: read while it moved, the
        # rows were not where the keys went, on Windows CI).
        row("an old aside")
        row("a fading thought")
        rows_now = json.loads(p.call("dashRows"))
        i1, i2 = (next(n for n, r in enumerate(rows_now) if r.get("text") == w) for w in ("a fading thought", "an old aside"))
        p.call("dashFocus", i1)
        p.call("dashKey", KEY_S, 0)
        p.call("dashFocus", i2)
        p.call("dashKey", KEY_S, 0)
        check(p.wait(lambda: row("a fading thought").get("away") == "shelved" and row("an old aside").get("away") == "shelved"),
              f"s on two boxes in a row puts both aside ({row('a fading thought').get('away')!r}, {row('an old aside').get('away')!r})")
        for w in ("a fading thought", "an old aside"):
            row(w)
            p.call("dashKey", KEY_R, 0)
            p.wait(lambda: row(w).get("away") == "")
        check(oldnote.read_text() == before, "the decay is in the view: the note is never touched")

        late = int(re.search(r"#(\d+)", p.pomo("add", "Late essay",
                                               (dt.date.today() - dt.timedelta(days=12)).isoformat())).group(1))
        check(p.wait(lambda: re.search(r"steps aside in \d days", row("Late essay").get("where", ""))),
              f"a deadline in its last days before stepping aside counts them down ({row('Late essay')})")
        lab = int(re.search(r"#(\d+)", p.pomo("add", "Lab report", "2030-01-07")).group(1))
        p.pomo("done", str(lab), "--at", str(int(time.time()) - 2 * 86400))
        check(p.wait(lambda: band("grading")[1].get("open") is False), "a done deadline with no grade waits, folded")
        p.call("dashFocus", band("grading")[0])
        p.call("dashKey", KEY_RETURN, 0)
        check(p.wait(lambda: band("grading")[1].get("open") is True), "…and unfolds")
        row("Lab report")
        check(p.call("dashKey", KEY_G, 0) == "true", "g is taken")
        p.call("dashWhen", "7.5")
        check(p.wait(lambda: p.deadline(lab)["grade"] == "7.5"), f"g grades it ({p.deadline(lab)})")
        p.pomo("hide", str(late))
        p.call("dash")

        # 12c'. the day conversation (2026-10-21): the seal, at the header's
        # centre, opens and closes it; the date opens the sidebar; Ctrl+J
        # from anywhere; Ctrl+Shift+Enter points at the block; a block's
        # room returns to the day.
        if p.call("dashOpen") == "true":
            p.call("dash")
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))
        was = p.call("sidebarOpen")
        # The seal is home ↔ the dashboard (2026-12-02); the agent's door
        # opens the day's conversation.
        p.call("seal")
        check(p.wait(lambda: p.call("dashOpen") == "true") and p.call("sidebarOpen") == was and p.call("dayShown") == "false",
              "the seal opens the dashboard, and nothing else")
        sa = json.loads(p.call("sealAt"))
        check(abs(sa["note"]["x"] - sa["dash"]["x"]) <= 1.5 and abs(sa["note"]["y"] - sa["dash"]["y"]) <= 1.5 and sa["note"]["w"] == sa["dash"]["w"],
              f"…where the seal stands in the same place, the same size: the one fixed point ({sa})")
        p.call("seal")
        check(p.wait(lambda: p.call("dashOpen") == "false")
              and p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A"))),
              "…and, on the dashboard, takes you back to the note")
        p.call("agentDoor")
        check(p.wait(lambda: p.call("dayShown") == "true") and p.call("sidebarOpen") == was,
              "the agent's door opens the day's conversation, and nothing else")
        p.call("agentDoor")
        check(p.wait(lambda: p.call("dayShown") == "false"), "…and closes it")
        p.call("dateClick")
        check(p.wait(lambda: p.call("sidebarOpen") != was), "the date opens or closes the sidebar")
        p.call("dateClick")
        check(p.wait(lambda: p.call("sidebarOpen") == was), "…and again, back as it was")
        KEY_J, KEY_ENTER = 0x4a, 0x01000004
        check(p.call("pageKey", 0x7c, CTRL) == "true" and p.wait(lambda: p.call("dayShown") == "true"),
              "Ctrl+| opens the day's chat from the note")
        p.call("daySend", "what comes first today?")
        check(p.wait(lambda: json.loads(p.call("dayTurns"))[-2:] == ["student: what comes first today?",
                                                                    "agent: day: what comes first today?"], timeout=12),
              f"a message to the day is answered, and kept in the day's state ({p.call('dayTurns')})")
        # The answer is drawn once it is written, a moment before the run's
        # process ends (longer on Windows); Esc while it runs stops it.
        p.wait(lambda: p.call("agentBusy", "day") == "false", 5)
        p.call("dayKey", 0x01000000, 0)
        check(p.wait(lambda: p.call("dayShown") == "false"), "Esc closes it")
        note_before = p.note()
        p.call("cursorEnd")
        p.call("type", "\n\nShould I ask the dean about the shortlist")
        p.wait(lambda: "ask the dean" in p.note())
        p.call("cursor", p.offset_of_line(p.line_of("ask the dean")) + 6)
        check(p.call("pageKey", KEY_ENTER, CTRL | SHIFT) == "true" and p.wait(lambda: p.call("dayShown") == "true")
              and p.call("dayBlockText") == "",
              f"Ctrl+Shift+Enter in a block opens the day's chat, pointing at nothing ({p.call('dayBlockText')!r})")
        p.call("dayType", "@dean")
        check(p.wait(lambda: json.loads(p.call("dayMention"))) and p.call("dayKey", KEY_ENTER, 0) == "true"
              and "ask the dean" in p.call("dayBlockText"), f"…@ points at the block ({p.call('dayBlockText')!r})")
        p.call("daySend", "and this one?")
        check(p.wait(lambda: json.loads(p.call("dayTurns"))[-1] == "agent: day: and this one?", timeout=12)
              and p.call("dayBlockText") == "", "…the block goes with the message, and the box lets go of it")
        st = json.loads((p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").read_text())
        check(st["day"]["turns"][-2].get("block", "") != "", "…and the message keeps which block it pointed at")
        # One conversation, slice 2 (2026-11-18): what a message is about is a
        # row of chips above the box, seen before it is sent and removable.
        # The cursor's block, when it is a task, attaches itself (dimmer)
        # and follows the selection until typing starts; `@` adds a block
        # or an open task of another day; Backspace in the empty box lets
        # go of the last; the turn keeps them.
        chips = lambda: json.loads(p.call("dayChips"))
        check([(c["kind"], c.get("auto")) for c in chips()] == [("block", True)] and "ask the dean" in chips()[0]["head"],
              f"the paragraph under the cursor attaches itself too, as a block (the student's call, 2026-11-18) ({chips()})")
        p.call("dayKey", 0x01000000, 0)
        p.call("cursorEnd")
        p.call("type", "\n\n- [ ] email the dean about the shortlist")
        p.wait(lambda: "email the dean" in p.note())
        p.call("cursor", p.offset_of_line(p.line_of("email the dean")) + 8)
        p.call("pageKey", 0x7c, CTRL)
        check(p.wait(lambda: p.call("dayShown") == "true" and [(c["kind"], c.get("auto")) for c in chips()] == [("task", True)])
              and "email the dean" in chips()[0]["head"],
              f"the task under the cursor attaches itself to the day's chat, as its automatic chip ({chips()})")
        p.call("dayType", "@Should")
        p.wait(lambda: json.loads(p.call("dayMention")))
        heads = json.loads(p.call("dayMention"))
        check(len(heads) == 1 and "ask the dean" in heads[0] and p.call("dayKey", KEY_ENTER, 0) == "true"
              and p.wait(lambda: [c["kind"] for c in chips()] == ["task", "block"]),
              f"@ adds a second thing to point at, beside the automatic one ({chips()})")
        check(p.call("dayKey", 0x01000003, 0) == "true" and [c["kind"] for c in chips()] == ["task"]
              and p.call("dayKey", 0x01000003, 0) == "true" and chips() == [],
              f"Backspace in the empty box lets go of the last chip, then of the automatic one ({chips()})")
        p.call("dayType", "x")
        p.call("dayType", "")
        check(chips() == [], "…and it stays let go while the selection has not moved")

        # Backspace at the box's start with words after it (2026-11-30): the
        # first press marks the chip, the second lets it go, the words kept;
        # the line under the box says so while it applies.
        p.call("dayType", "@Should")
        p.wait(lambda: json.loads(p.call("dayMention")))
        p.call("dayKey", KEY_ENTER, 0)
        check(p.wait(lambda: [c["kind"] for c in chips()] == ["block"]), f"@ puts a chip back ({chips()})")
        p.call("dayType", "about this")
        p.call("dayCursor", 0)
        check(p.wait(lambda: "Backspace marks the chip" in p.call("dayFoot")), f"at the box's start, the line names Backspace ({p.call('dayFoot')!r})")
        check(p.call("dayKey", 0x01000003, 0) == "true" and [c["kind"] for c in chips()] == ["block"] and p.call("chipMarked") == "day"
              and p.wait(lambda: "Backspace again lets it go" in p.call("dayFoot")),
              f"…Backspace there marks the last chip, and lets go of nothing yet ({chips()}, {p.call('dayFoot')!r})")
        check(p.call("dayKey", 0x01000003, 0) == "true" and chips() == [] and p.call("chipMarked") == ""
              and p.call("dayText") == "about this",
              f"…again lets it go, the words still in the box ({chips()}, {p.call('dayText')!r})")
        p.call("dayType", "@Should")
        p.wait(lambda: json.loads(p.call("dayMention")))
        p.call("dayKey", KEY_ENTER, 0)
        p.wait(lambda: len(chips()) == 1)
        p.call("dayType", "about this")
        p.call("dayCursor", 0)
        p.call("dayKey", 0x01000003, 0)
        p.call("dayKey", 0x41, 0)                         # any other key
        check(p.call("chipMarked") == "" and len(chips()) == 1, "…and another key takes the mark back, the chip kept")
        p.call("dayType", "")
        p.call("dayKey", 0x01000003, 0)

        # The line under the box graduates (docs/hints.md G): a key used three
        # times is no longer said; the keys sheet always is.
        p.call("learn", "chatSend", 0)
        check(p.wait(lambda: " sends" in p.call("dayFoot")), f"a key not yet learnt is said under the box ({p.call('dayFoot')!r})")
        p.call("learn", "chatSend", 3)
        foot = p.call("dayFoot")
        check(" sends" not in foot and foot.endswith(" keys"), f"…used three times, it is not, and the keys sheet still is ({foot!r})")
        for k in ("mention", "chatAnswer", "paneFlip"):
            p.call("learn", k, 3)
        foot = p.call("dayFoot")
        check("·" not in foot and foot.endswith(" keys"), f"…all learnt, the line is only the way to every key ({foot!r})")
        for k in ("chatSend", "mention", "chatAnswer", "paneFlip"):
            p.call("learn", k, 0)
        p.call("dayKey", 0x01000000, 0)
        p.call("cursor", p.offset_of_line(p.line_of("ask the dean")) + 6)
        p.call("cursor", p.offset_of_line(p.line_of("email the dean")) + 8)
        p.call("pageKey", 0x7c, CTRL)
        check(p.wait(lambda: p.call("dayShown") == "true" and len(chips()) == 1), "…the selection moved: it attaches itself again")
        p.call("dayType", "@Should")
        p.wait(lambda: json.loads(p.call("dayMention")))
        p.call("dayKey", KEY_ENTER, 0)
        p.call("dayType", "these two")
        p.call("daySend", "these two")
        check(p.wait(lambda: json.loads(p.call("dayTurns"))[-1] == "agent: day: these two", timeout=12),
              f"a message with two chips is answered ({p.call('dayTurns')})")
        st = json.loads((p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").read_text())
        refs = st["day"]["turns"][-2].get("refs") or []
        check([r["kind"] for r in refs] == ["task", "block"] and "email the dean" in refs[0]["head"],
              f"…and its turn keeps what it pointed at ({refs})")
        # Replying to passages of the agent's (2026-11-18, design A): words
        # picked make the box a reply to them, what it held set aside; Enter
        # attaches it (a pill) and gives the box back; a second is attached
        # beside the first, never in its place; a pill clicked is back in
        # the box to change; Esc cancels; Enter with none open sends them
        # all, each under its passage; a quote followed back lights its answer.
        reps = lambda: [(r["quote"], r["text"]) for r in json.loads(p.call("replies", "day"))]
        # Words selected in an answer, Ctrl+R in the box: the box is a reply
        # to them, tied to that answer (the offer over the box is gone,
        # 2026-11-22: it redrew and moved the chat on every drag).
        at0 = p.call("lastAgentAt")
        got = p.call("selectInAnswer", "these two")
        took = p.call("dayKey", 0x52, CTRL)
        check(got == "selected" and took == "true"
              and p.wait(lambda: (json.loads(p.call("replying", "day")) or {}).get("quote") == "these two")
              and json.loads(p.call("replying", "day"))["at"] == at0,
              f"words selected in an answer, Ctrl+R makes the box a reply to them ({got}, {took}, {p.call('replying', 'day')})")
        if json.loads(p.call("replying", "day")):
            p.call("dayKey", 0x01000000, 0)   # Esc: cancelled, for the checks after
        # Ctrl+R with the keys on the PDF or a paper's marks, as they stay
        # when words are dragged over in an answer (2026-11-19): the same.
        for where in ("pdfKey", "paperKey"):
            p.call("selectInAnswer", "these two")
            took = p.call(where, 0x52, CTRL)
            check(took == "true" and p.wait(lambda: (json.loads(p.call("replying", "day")) or {}).get("quote") == "these two"),
                  f"Ctrl+R from {where[:-3]} replies to the words selected in an answer ({took}, {p.call('replying', 'day')})")
            if json.loads(p.call("replying", "day")):
                p.call("dayKey", 0x01000000, 0)
        check(p.call("pdfKey", 0x52, CTRL) == "false", "…and with none selected, Ctrl+R there is not taken")
        rep_open = lambda: json.loads(p.call("replying", "day"))
        at = p.call("lastAgentAt")
        p.call("dayType", "anything else?")
        p.call("answerPassage", "day", "day: these two", at)
        check(rep_open() and rep_open()["quote"] == "day: these two" and p.call("dayFieldText") == "",
              f"reply picks a passage: the box is a reply to it, what it held set aside ({rep_open()})")
        check(json.loads(p.call("marksOf", "day", at)) == [{"quote": "day: these two", "n": 1, "state": "open"}],
              "…the passage lit and numbered in the answer while it is written")
        p.call("dayType", "yes, both")
        check(p.call("dayKey", KEY_RETURN, 0) == "true" and reps() == [("day: these two", "yes, both")] and not rep_open()
              and p.call("dayFieldText") == "anything else?",
              f"Enter attaches the reply, nothing sent, the box's own words back ({reps()}, {p.call('dayFieldText')!r})")
        p.call("answerPassage", "day", "these", at)
        p.call("dayType", "and why these?")
        p.call("answerPassage", "day", "two", at)
        check(reps() == [("day: these two", "yes, both"), ("these", "and why these?")] and rep_open()["quote"] == "two",
              f"a second reply goes beside the first; picking a third attaches the one open ({reps()})")
        check(p.call("dayKey", 0x01000000, 0) == "true" and not rep_open() and p.call("dayFieldText") == "anything else?"
              and p.call("dayShown") == "true", "Esc cancels the reply open, the box's words back, the pane still open")
        p.call("editReply", "day", 0)
        check(rep_open()["quote"] == "day: these two" and p.call("dayFieldText") == "yes, both" and len(reps()) == 1,
              "a pill clicked is back in the box, to change")
        # Esc on it keeps it, where it was (2026-11-28: Esc lost it).
        check(p.call("dayKey", 0x01000000, 0) == "true" and not rep_open()
              and reps() == [("day: these two", "yes, both"), ("these", "and why these?")],
              f"…Esc puts it back as it was, in its place ({reps()})")
        p.call("editReply", "day", 0)
        p.call("dayType", "yes, both of them")
        p.call("dayKey", KEY_RETURN, 0)
        check(reps() == [("day: these two", "yes, both of them"), ("these", "and why these?")],
              f"…and Enter keeps it in its place, its number kept ({reps()})")
        p.call("dayKey", KEY_RETURN, 0)       # none open: sends
        sent = "anything else?\n\n> day: these two\nyes, both of them\n\n> these\nand why these?"
        check(p.wait(lambda: json.loads(p.call("dayTurns"))[-2:-1] == ["student: " + sent], timeout=12) and reps() == [],
              f"Enter with no reply open sends the box's words and every reply, each under its passage ({json.loads(p.call('dayTurns'))[-2:]})")
        parts = json.loads(p.call("partsOf", sent))
        check([(x["quote"], x["text"]) for x in parts] == [("", "anything else?"), ("day: these two", "yes, both of them"), ("these", "and why these?")],
              f"…and it reads back as its parts ({parts})")
        check(sorted((m["quote"], m["n"], m["state"]) for m in json.loads(p.call("marksOf", "day", at)))
              == [("day: these two", 1, "sent"), ("these", 2, "sent")],
              f"…the answer keeps both passages numbered as the message numbered them ({p.call('marksOf', 'day', at)})")
        # The answer to it, in its parts (design A2): each under the reply it
        # answers, by number; a part's bubble under the pointer lights its
        # passage in the earlier answer.
        split = lambda: json.loads(p.call("lastAnswerParts"))
        check(p.wait(lambda: split() and [(x["n"], x["reply"]) for x in split()["parts"]] == [(1, "yes, both of them"), (2, "and why these?")], timeout=10)
              and split()["intro"] == "day: anything else?",
              f"the answer to several replies is in its parts, each under the reply it answers ({split()})")
        p.call("hoverOn", "these")
        check(("these", "hover") in [(m["quote"], m["state"]) for m in json.loads(p.call("marksOf", "day", at))],
              f"…a part under the pointer lights its passage in the earlier answer ({p.call('marksOf', 'day', at)})")
        p.call("hoverOn", "")
        p.call("followPassage", "day", "day: these two")
        check(p.wait(lambda: p.call("litPassage").endswith("|day")), f"a reply followed back lights the answer it came from ({p.call('litPassage')!r})")
        # One voice (slice 3): what the agent said on opening the page is a
        # turn in its place among the day's, answered in the box like any.
        st = json.loads((p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").read_text())
        turns = st["day"]["turns"]
        st.setdefault("observations", []).append({"text": "Two things are due this week.", "trigger": "open",
                                                  "at": turns[1]["at"] if len(turns) > 1 and turns[1].get("at") else f"{TODAY}T00:00:01"})
        (p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json").write_text(json.dumps(st))
        # Before the first turn said after it (several may share a second).
        o_at = st["observations"][-1]["at"]
        place = next((k for k, x in enumerate(turns) if str(x.get("at") or "9") > o_at), len(turns))
        want = [["Two things are due this week."] if k == place else [] for k in range(4)]
        check(p.wait(lambda: json.loads(p.call("dayOpenings")) == want, timeout=8),
              f"what was said on opening the page is a turn in its place, after the turns said by then ({p.call('dayOpenings')})")
        # One chat that scrolls up into the days before (2026-11-21): the
        # last few days drawn whole above today, a rule between days; their
        # other places a line each; more on scrolling up; an earlier answer
        # can be replied to and found again.
        sys.path.insert(0, str(ROOT / "agent"))
        import convo as convolib
        back = [(dt.date.today() - dt.timedelta(days=k)).isoformat() for k in (5, 4, 3, 2, 1)]
        task_s, paper_s = "task:thesis\t- ask the dean", "paper:papers/dean.pdf"
        nm = {task_s: "ask the dean", paper_s: "dean2024"}
        seeded = []
        for k, d in enumerate(back):
            seeded += [convolib.turn("day", f"day:{d}", "student", f"question of day {k}", f"{d}T09:00:00",
                                     [f"day:{d}"] + ([task_s] if k == 4 else []), nm),
                       convolib.turn("day", f"day:{d}", "agent", f"answer of day {k}: the second option is the short one.",
                                     f"{d}T09:00:05", [f"day:{d}"], nm)]
        seeded += [convolib.turn("paper", paper_s, "student", "what is the sample?", f"{back[-1]}T10:00:00", [paper_s], nm),
                   convolib.turn("paper", paper_s, "agent", "Twelve interviews.", f"{back[-1]}T10:00:09", [paper_s], nm)]
        convolib.Log(p.vault / "agents" / "longhand" / "conversation", "elsewhere").append(seeded)
        # Back to the foot (Alt+↓ past the last question) from the answer
        # followed back above: scrolled up, the pane stays where it is read
        # (2026-11-28), as the days come in over it.
        p.call("dayKey", 0x01000015, 0x08000000)
        p.call("loadConvo")
        hist = lambda: json.loads(p.call("historyRows"))  # noqa: E731
        check(p.wait(lambda: any(r["kind"] == "turn" and r["text"] == "question of day 4" for r in hist()), timeout=10),
              f"the days before are drawn above today's chat, said whole ({[r.get('text') or r.get('label') for r in hist()][:6]})")
        h = hist()
        days = [r for r in h if r["kind"] == "day"]
        yrow = next(r for r in h if r["kind"] == "turn" and r["text"] == "question of day 4")
        check(len(days) == 3 and days[-1]["date"] == back[-1] and h[0]["kind"] == "day"
              and [r["text"] for r in h if r["kind"] == "turn"][:2] == ["question of day 2", "answer of day 2: the second option is the short one."],
              f"…the last three days, each under its rule, the oldest first ({[d['label'] for d in days]})")
        check(yrow["chips"] == ["task · ask the dean"] and not any(r["kind"] == "fold" for r in h)
              and not any(r["kind"] == "turn" and r["text"] in ("what is the sample?", "Twelve interviews.") for r in h)
              and p.call("todayLabel").startswith("Today · "),
              f"…a message keeps what it pointed at; a paper's chat is no part of it (2026-12-01); today has its rule "
              f"({yrow['chips']}, {p.call('todayLabel')!r})")
        view = lambda: json.loads(p.call("dayView"))  # noqa: E731
        check(view()["title"] == "", f"today's whole chat has no header: its first line is today's rule ({view()['title']!r})")
        check(p.wait(lambda: view()["top"] > 0 and view()["y"] >= view()["top"] - 2
                     and (view()["room"] == 0 or abs(view()["y"] - view()["top"]) <= 2)),
              f"at rest the days before are out of sight: a short day opens at today's rule, a long one at its foot ({view()})")
        check(not any(r["key"].startswith("g:") and r["key"] != "g::asks" for r in json.loads(p.call("convoRows"))),
              f"…and ↑ from the box finds no other place's line ({p.call('convoRows')})")
        check(p.call("moreHistory") == "true" and len([r for r in hist() if r["kind"] == "day"]) == 5
              and p.call("moreHistory") == "false",
              "scrolling to the top brings the days before, until there are no more")
        yans = next(r for r in hist() if r["kind"] == "turn" and r["text"].startswith("answer of day 4"))
        p.call("answerPassage", "day", "the second option is the short one", yans["at"])
        check(p.wait(lambda: (json.loads(p.call("replying", "day")) or {}).get("at") == yans["at"]),
              f"an answer of yesterday's can be replied to: the reply goes with today's message ({p.call('replying', 'day')})")
        p.call("dayKey", 0x01000000, 0)
        p.call("followPassage", "day", "the second option is the short one")
        check(p.wait(lambda: p.call("litPassage") == yans["at"] + "|day"),
              f"…and a quote of it is followed back to yesterday's answer ({p.call('litPassage')!r})")

        # The one chat draws only its own turns (2026-12-01): today's other
        # places — a task's space, a paper's chat — are no lines of it.
        p.call("loadConvo")
        time.sleep(1)
        check(not any(r["key"].startswith("g::") and r["key"] != "g::asks" for r in json.loads(p.call("convoRows"))),
              f"today's other places are no lines of the one chat ({p.call('convoRows')})")
        # A block's chat is a chip in it: Ctrl+Enter on a task's line attaches it.
        p.call("cursor", p.offset_of_line(p.line_of("ask the dean")) + 6)
        p.call("askBlock")
        check(p.wait(lambda: p.call("dayShown") == "true" and any("ask the dean" in r.get("head", "") for r in json.loads(p.call("dayRefs"))))
              and not json.loads(p.call("panel"))["margin"],
              f"Ctrl+Enter on a block: the one chat, the block attached, no room of its own ({p.call('dayRefs')})")
        p.call("dayType", "")
        p.call("dayKey", 0x01000003, 0)       # Backspace in the empty box lets go of it
        p.call("dayKey", 0x01000000, 0)
        # "About this" (slice 2, the rest): a task's chat beside the
        # dashboard is one stream, its own turns and what the day's chat said
        # about it, read from the log; `@` there adds a task of another day
        # as a chip, sent with the message.
        p.call("closePanes")
        p.call("dash")
        p.wait(lambda: any(r.get("text") == "email the dean about the shortlist" for r in json.loads(p.call("dashRows"))), 10)
        p.call("dashFocus", next(i for i, r in enumerate(json.loads(p.call("dashRows"))) if r.get("text") == "email the dean about the shortlist"))
        p.call("dashKey", 0x43, 0)          # C: its chat
        stream = lambda: json.loads(p.call("talkStream"))
        check(p.wait(lambda: any(s["elsewhere"] and s["text"] == "these two" for s in stream()), timeout=12),
              f"a task's chat shows what the day's chat said about it, in one stream ({stream()})")
        check(any(s["elsewhere"] and s["place"] == "in the day's chat" for s in stream()), "…each such turn saying where it was said")
        p.call("chatBoxType", "@rubric")
        check(p.wait(lambda: any("task · ask about the rubric" in h for h in json.loads(p.call("marginMention")))),
              f"@ in a task's chat offers a task of another day ({p.call('marginMention')})")
        p.call("chatBoxKey", 0x01000004)    # Enter: picked
        check(p.wait(lambda: [r["head"] for r in json.loads(p.call("marginRefs"))] == ["ask about the rubric"])
              and p.call("chatBoxText") == "", f"…picked, it is a chip of its own, the words gone from the box ({p.call('marginRefs')})")
        p.call("chatBoxKey", 0x01000003)    # Backspace in the empty box
        check(json.loads(p.call("marginRefs")) == [], "…Backspace in the empty box lets go of it")
        p.call("chatBoxType", "@rubric")
        p.wait(lambda: json.loads(p.call("marginMention")))
        p.call("chatBoxKey", 0x01000004)
        p.call("talkSend", "with the rubric?")
        st_path = p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json"
        def asked_refs():
            for rec in json.loads(st_path.read_text())["blocks"].values():
                for tt in rec.get("chat") or []:
                    if tt.get("text") == "with the rubric?":
                        return tt.get("refs") or []
            return None
        check(p.wait(lambda: asked_refs() and asked_refs()[0].get("date") == YDAY and "line" in asked_refs()[0], timeout=15)
              and json.loads(p.call("marginRefs")) == [],
              f"…sent with the message, kept on its turn, the box letting go of it ({asked_refs()})")
        p.call("closePanes")
        # The note as the sections after this one expect it.
        (p.daily / f"{TODAY}.md").write_text(note_before)
        p.open_fresh()

        # Words, not numbers (the UX evaluation's re-run, F5): what an answer
        # left out said as the student would; a move named by its task; a
        # row done or dropped shows no line of its chat.
        check(p.call("leftOutSample")
              == "a day for a box that is not on the list; dropping a deadline that is not open; a deadline for “made up”; "
                 "moving a deadline that is not open, or to a day it cannot have",
              f"what an answer left out reads as what it would have done, no numbers ({p.call('leftOutSample')})")
        check("#61" not in p.call("moveSaid", "row") and "Finish the Themenvorschlag" in p.call("moveSaid", "row")
              and "#61" not in p.call("moveSaid", "under"), f"a move's row names its task, not its number ({p.call('moveSaid', 'row')})")
        check(p.call("rowClosedOf", "deadline", "done") == "true" and p.call("rowClosedOf", "task", "cancelled") == "true"
              and p.call("rowClosedOf", "deadline", "open") == "false" and p.call("rowClosedOf", "task", "open") == "false",
              "a row done or dropped is closed, and says no more of its chat")

        # 12c''. what the day may search (slice 2): Settings → Ctrl+F lists the
        # vault's folders, the daily notes' own on; a switch is kept in
        # settings.json; a citation in an answer opens the note at its line.
        KEY_F, KEY_SPACE = 0x46, 0x20
        p.call("settings")
        # Ctrl+F in Settings finds a setting (2026-11-30, the settings page);
        # until then it was no key of its own there.
        check(p.call("settingsKey", KEY_F, CTRL) == "true" and p.call("settingsFinding") == "true", "Ctrl+F in settings finds a setting")
        p.call("settingsFind", "may search")
        check(p.wait(lambda: p.call("settingsPicked") == "search") and p.call("settingsShown", "search") == "true"
              and p.call("settingsShown", "sound") == "false",
              f"…what is typed picks the first it finds, and only what it finds is drawn ({p.call('settingsPicked')})")
        check(p.call("settingsFindKey", KEY_ESC, 0) == "true" and p.call("settingsFinding") == "false"
              and p.call("settingsShown", "sound") == "false" and p.call("settingsSection") == "agent",
              "…Esc empties the box, on the row it found, in its section")
        p.call("settingsPick", "search")
        check(p.call("settingsKey", KEY_RETURN, 0) == "true" and p.call("settingsView") == "search",
              "Enter on what the agent may search opens it")
        check(p.wait(lambda: "Daily=on" in json.loads(p.call("searchFolders"))),
              f"…every folder of the vault, the daily notes' own on ({p.call('searchFolders')})")
        i = json.loads(p.call("searchFolders")).index("Daily=on")
        p.call("searchFocus", i)
        p.call("searchKey", KEY_SPACE, 0)
        settings_json = p.tmp / "config" / "longhand" / "settings.json"
        check(p.wait(lambda: settings_json.exists() and json.loads(settings_json.read_text()).get("searchFolders", {}).get("Daily") is False),
              "Space switches a folder off, kept in settings.json")
        p.call("searchKey", KEY_SPACE, 0)
        check(p.wait(lambda: json.loads(settings_json.read_text())["searchFolders"]["Daily"] is True), "…and on again")
        # 12c, the horizon (docs/files.md, 2026-10-26): the row above the
        # folders moves it by a month, Backspace puts it back; a day before
        # it has no agent, and the header says why.
        KEY_LEFT, KEY_BACKSPACE = 0x01000012, 0x01000003
        check(p.wait(lambda: (json.loads(p.call("horizon"))["data"] or {}).get("horizon") == "2000-01-01"),
              f"the horizon is read from the runner ({p.call('horizon')})")
        p.call("searchFocus", -1)
        p.call("searchKey", KEY_LEFT, 0)
        check(p.wait(lambda: json.loads(settings_json.read_text()).get("horizon") == "1999-12-01"),
              "← on the horizon moves it a month earlier, kept in settings.json")
        p.call("searchKey", KEY_BACKSPACE, 0)
        check(p.wait(lambda: "horizon" not in json.loads(settings_json.read_text())), "…and Backspace puts the default back")
        check(p.wait(lambda: (json.loads(p.call("horizon"))["data"] or {}).get("before", -1) >= 0),
              f"…and the days before it are counted again ({p.call('horizon')})")
        p.call("searchKey", 0x01000000, 0)
        p.call("settingsKey", 0x01000000, 0)
        cur = json.loads(settings_json.read_text())
        settings_json.write_text(json.dumps(dict(cur, horizon=dt.date.today().isoformat())))
        p.call("loadHorizon")
        p.call("openDay", YDAY)
        check(p.wait(lambda: json.loads(p.call("horizon"))["before"] and not json.loads(p.call("horizon"))["agentOn"]),
              f"a day before the horizon: the agent is off for it ({p.call('horizon')})")
        check(p.wait(lambda: json.loads(p.call("privateLook"))["sunk"]), "…and its sheet is the sunk paper")
        settings_json.write_text(json.dumps(cur))
        p.call("loadHorizon")
        p.call("openDay", TODAY)
        check(p.wait(lambda: not json.loads(p.call("horizon"))["before"]), "…and today is not")
        link = p.call("linkCitations", f"You wrote it in `Daily/{YDAY}.md` line 3.")
        check(f"(cite:Daily%2F{YDAY}.md#3)" in link and f"[{YDAY} · line 3]" in link,
              f"a citation in an answer becomes a link ({link!r})")
        p.call("openCitation", f"cite:Daily%2F{YDAY}.md#3")
        check(p.wait(lambda: p.call("header") != "" and not p.call("header").startswith(dt.date.today().strftime("%A")))
              and p.wait(lambda: p.call("cursorLine") == "2"), f"…which opens that day's note at its line ({p.call('cursorLine')})")
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))

        # 12d. Settings → Calendar (2026-10-17): the timetable's address
        # pasted in the page, saved to settings.json, fetched at once, and
        # what came of it said — never the address itself.
        import http.server, threading
        soon = dt.date.today() + dt.timedelta(days=2)
        feed = ("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:s1\r\n"
                f"DTSTART:{soon:%Y%m%d}T090000\r\nDTEND:{soon:%Y%m%d}T103000\r\n"
                "SUMMARY:A seminar\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n").encode()

        class Uni(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                # /locked plays IT:U's feed on 2026-10-17: a redirect to its
                # sign-in, and a sign-in page where the calendar should be.
                if self.path.startswith("/locked"):
                    self.send_response(307)
                    self.send_header("Location", "/sso/login?id=1")
                    self.end_headers()
                    return
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b"<html><title>Sign in to your account</title></html>"
                                 if self.path.startswith("/sso") else feed)

            def log_message(self, *a):
                pass

        uni = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Uni)
        threading.Thread(target=uni.serve_forever, daemon=True).start()
        settings_json = p.tmp / "config" / "longhand" / "settings.json"
        KEY_COMMA, KEY_BACKSPACE = 0x2c, 0x01000003
        check(p.call("pageKey", KEY_COMMA, CTRL) == "true" and p.call("settingsOpen") == "true", "Ctrl+, opens settings")
        check(p.wait(lambda: any("No calendar yet" in l for l in json.loads(p.call("settingsLines")))),
              f"…which says there is no calendar yet ({p.call('settingsLines')})")
        p.call("settingsSave", "not a link")
        check("not a calendar address" in p.call("settingsNote")
              and (not settings_json.exists() or not json.loads(settings_json.read_text()).get("calendars")),
              "something that is not an address is refused, and nothing is written")

        def cals():
            return json.loads(settings_json.read_text()).get("calendars", [])

        url = f"http://127.0.0.1:{uni.server_port}/feed.ics?token=SECRET"
        p.call("settingsSave", url)
        check(p.wait(lambda: settings_json.exists() and [c["url"] for c in cals()] == [url]),
              "a calendar added goes to settings.json, beside the config")
        check(cals()[0]["agent"] == "classes", "…and starts narrow: the agent sees its classes only")
        check(p.wait(lambda: any(l.startswith("Working · fetched just now · 1 event ahead") for l in json.loads(p.call("settingsLines"))), timeout=10),
              f"…is fetched at once, and says what came of it ({p.call('settingsLines')})")
        lines = json.loads(p.call("settingsLines"))
        check(lines[0] == f"127.0.0.1:{uni.server_port} · 127.0.0.1:{uni.server_port}/…" and "SECRET" not in json.dumps(lines),
              f"…named for where it goes, never with its token ({lines[0]})")
        check("The agent sees its classes only" in lines, "…saying what the agent sees of it")
        check(json.loads(p.call("surfaces")).keys() >= {"settings"} and "sheet" not in json.loads(p.call("surfaces")),
              f"settings takes the sheet's place ({p.call('surfaces')})")
        KEY_A = 0x41
        check(p.call("settingsKey", KEY_A, CTRL | SHIFT) == "true", "Ctrl+Shift+A is taken")
        check(p.wait(lambda: cals()[0]["agent"] == "all"
                     and any(l.startswith("The agent sees everything in it") for l in json.loads(p.call("settingsLines")))),
              "…and shares the picked calendar whole: titles, times and places")

        p.call("settingsSave", f"http://127.0.0.1:{uni.server_port}/locked.ics?token=SECRET")
        check(p.wait(lambda: len(cals()) == 2 and json.loads(p.call("settingsLines"))[4].startswith("Not working yet"), timeout=10),
              f"a second calendar, landing on a sign-in page, says it is not working ({p.call('settingsLines')})")
        # Waited on as one reading: "Not working yet" comes before its
        # reason does (2026-11-26, Windows CI read between the two).
        said = lambda: json.loads(p.call("settingsLines"))  # noqa: E731
        check(p.wait(lambda: (lambda l: "sign-in page" in l[4] and l[1].startswith("Working"))(said())),
              f"…why, in words, while the first still works ({said()})")
        check(p.call("settingsKey", KEY_BACKSPACE, CTRL | SHIFT) == "false", "Ctrl+Shift+Backspace is no longer a key in settings")
        check(p.call("settingsPicked") == "calendar" and p.call("settingsKey", KEY_DELETE, 0) == "true"
              and p.call("settingsAsking") == "1" and len(cals()) == 2,
              f"Del on the picked calendar asks first, removing nothing yet ({p.call('settingsAsking')}, {len(cals())})")
        check(p.call("settingsKey", KEY_ESC, 0) == "true" and p.call("settingsAsking") == "-1"
              and p.call("settingsOpen") == "true" and len(cals()) == 2, "…Esc keeps it, and settings stays open")
        # The question and a rename are about one calendar (2026-11-28, the
        # settings pass): Enter on the next one picked removed or renamed
        # the first.
        KEY_F2 = 0x01000031
        p.call("settingsKey", KEY_DELETE, 0)
        p.call("settingsFocus", 0)
        check(p.call("settingsAsking") == "-1", "picking another calendar lets Del's question go")
        p.call("settingsFocus", 1)
        p.call("settingsKey", KEY_DELETE, 0)
        check(p.call("settingsKey", KEY_F2, 0) == "true" and p.call("settingsAsking") == "-1"
              and json.loads(p.call("settingsField"))["kind"] == "add" and len(cals()) == 2,
              f"…and a key not its answer keeps the calendar, doing nothing more ({p.call('settingsField')})")
        draft = "https://draft.example/cal.ics"
        p.call("settingsType", draft)
        p.call("settingsFocus", 1)
        p.call("settingsKey", KEY_F2, 0)
        named = cals()[1]["name"]
        check(json.loads(p.call("settingsField")) == {"kind": "rename", "text": named},
              f"F2 renames the picked calendar in the field ({p.call('settingsField')})")
        p.call("settingsFocus", 0)
        check(json.loads(p.call("settingsField")) == {"kind": "add", "text": draft} and p.call("settingsPicked") == "calendar",
              f"…picking another lets the rename go, the address typed before back in the field ({p.call('settingsField')})")
        p.call("settingsType", "")
        p.call("settingsFocus", 1)
        p.call("settingsKey", KEY_DELETE, 0)
        check(p.call("settingsKey", KEY_RETURN, 0) == "true", "…Del again, then Enter")
        check(p.wait(lambda: [c["url"] for c in cals()] == [url]), "…removes the picked calendar, the new one")
        p.wait(lambda: len(json.loads(p.call("settingsLines"))) < 5)
        p.call("settingsFocus", 0)
        p.call("settingsKey", KEY_DELETE, 0)
        p.call("settingsKey", KEY_RETURN, 0)
        check(p.wait(lambda: cals() == [] and any("No calendar yet" in l for l in json.loads(p.call("settingsLines")))),
              "…and the last one, back to no calendar")
        # Settings is a list (2026-10-28): ↑↓ walk every setting, Space or
        # Enter changes the picked one, typing picks the address field.
        KEY_SPACE, KEY_DOWN, KEY_S = 0x20, 0x01000015, 0x53
        check(p.call("settingsKey", KEY_S, CTRL | SHIFT) == "false", "Ctrl+Shift+S is no longer the sound in settings")
        p.call("settingsPick", "sound")
        was = p.call("tickSoundOn")
        check(p.call("settingsKey", KEY_SPACE, 0) == "true" and p.wait(lambda: p.call("tickSoundOn") != was),
              "Space on the picked sound turns it off or on")
        p.call("settingsKey", KEY_SPACE, 0)
        check(p.wait(lambda: p.call("tickSoundOn") == was), "…and back")
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "pointer", "↓ walks on to the pointer")
        check(p.call("settingsSection") == "general" and p.call("settingsShown", "pointer") == "true"
              and p.call("settingsShown", "notes") == "false", "…both in General, the section drawn alone")
        mode = p.call("pointerMode")
        p.call("settingsKey", KEY_RETURN, 0)
        check(p.wait(lambda: p.call("pointerMode") != mode), f"…and Enter changes it ({mode} → {p.call('pointerMode')})")
        p.call("settingsKey", KEY_RETURN, 0)
        p.call("settingsKey", KEY_RETURN, 0)
        check(p.wait(lambda: p.call("pointerMode") == mode), "…round to where it was")
        # Sections (2026-11-30): ↓ past a section's last row is the next
        # one's first; Tab and Shift+Tab a section at a time; End the last.
        KEY_TAB, KEY_BACKTAB, KEY_END, KEY_LEFT, KEY_RIGHT = 0x01000001, 0x01000002, 0x01000011, 0x01000012, 0x01000014
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "weekStart", "↓ walks on to the week's first day")
        before = p.call("firstDow")
        p.call("settingsKey", KEY_RIGHT, 0)
        check(p.wait(lambda: p.call("firstDow") != before and "weekStart" in json.loads(settings_json.read_text())),
              f"…→ changes it, kept in settings.json ({before} → {p.call('firstDow')})")
        p.call("settingsKey", KEY_LEFT, 0)
        check(p.wait(lambda: p.call("firstDow") == before), "…← back")
        p.call("settingsPick", "codeFont")
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "notes" and p.call("settingsSection") == "notes",
              "↓ past Appearance's last row is Notes' first, Notes drawn")
        check(p.call("settingsKey", KEY_TAB, 0) == "true" and p.call("settingsSection") == "calendars",
              "Tab: the next section")
        check(p.call("settingsKey", KEY_BACKTAB, SHIFT) == "true" and p.call("settingsSection") == "notes"
              and p.call("settingsPicked") == "notes", "…Shift+Tab: the one before, on its first row")
        p.call("settingsGo", "advanced")
        check(p.call("settingsSection") == "advanced" and p.call("settingsPicked") == "languages", "a section from the rail, on its first row")
        # A row with a box is walked past (2026-12-09): its box takes the
        # keys once Enter goes into it, and Esc comes out, Settings open.
        check(p.call("settingsKey", KEY_RETURN, 0) == "true" and p.call("settingsKey", KEY_END, 0) == "false",
              "…Enter into a row's box, which keeps End for its field")
        check(p.call("settingsKey", KEY_ESC, 0) == "true" and p.call("settingsOpen") == "true" and p.call("settingsPicked") == "languages",
              "…Esc out of the box, on its row, Settings still open")
        p.call("settingsPick", "shareProposals")
        check(p.call("settingsKey", KEY_END, 0) == "true" and p.call("settingsPicked") == "files", "End: the last row")
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "files", "…the last row stays the last")
        p.call("settingsPick", "exportAuthor")
        p.call("settingsAuthorType", "Ada Lovelace")
        p.call("settingsKey", KEY_DOWN, 0)
        check(p.wait(lambda: json.loads(settings_json.read_text()).get("export", {}).get("author") == "Ada Lovelace"),
              "a name typed for the exports, kept when its row is left")
        p.call("settingsPick", "shareProposals")
        p.call("settingsKey", KEY_SPACE, 0)
        check(p.wait(lambda: json.loads(settings_json.read_text()).get("shareProposals") is False), "Space turns proposals on every machine off")
        p.call("settingsKey", KEY_SPACE, 0)
        check(p.wait(lambda: json.loads(settings_json.read_text()).get("shareProposals") is True), "…and on")
        # Zotero (2026-12-06): looked for as Settings opens; on a machine
        # with none, its row says so rather than staying blank.
        said = lambda: p.call("zoteroSaid") or ""
        check(p.wait(lambda: said() not in ("", "Not looked for yet.", "Looking for Zotero…")),
              f"Settings looks for Zotero and its row says what it found ({said()!r})")
        p.call("settingsPick", "inbox")
        was_on = p.call("settingsShown", "inboxDir") == "true"
        p.call("settingsKey", KEY_SPACE, 0)
        check(p.wait(lambda: bool(json.loads(settings_json.read_text()).get("inbox")) != was_on)
              and p.call("settingsShown", "inboxDir") == ("false" if was_on else "true"),
              f"papers filed from a folder: Space turns it {'off' if was_on else 'on'}, its folder's row with it")
        p.call("settingsKey", KEY_SPACE, 0)
        check(p.wait(lambda: bool(json.loads(settings_json.read_text()).get("inbox")) == was_on)
              and p.call("settingsShown", "inboxDir") == ("true" if was_on else "false"),
              "…and back, the folder it had kept")
        p.call("settingsPick", "pointer")
        # Updates' rows, a section of their own (2026-11-29, SettingsUpdates.qml;
        # 2026-11-30, the settings page; 2026-12-05, the recent versions), before Advanced.
        p.call("settingsGo", "updates")
        check(p.call("settingsSection") == "updates" and p.call("settingsPicked") == "version", "Updates' first row: the version")
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "updateMode", "…how it updates")
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "updateCheck", "…and its daily look")
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "history", "…and the recent versions")
        check(p.call("settingsKey", KEY_DOWN, 0) == "true" and p.call("settingsPicked") == "languages" and p.call("settingsSection") == "advanced",
              "…↓ past it is Advanced's first row")
        # The theme (2026-11-29, themes/README.md): its list one key from
        # the row, each theme shown as ↓ reaches it (the shell's palette told
        # at once), Esc back to the one kept, Enter keeping one in
        # settings.json. On Omarchy too since 2026-12-05 (page_themes.py):
        # following Omarchy first, the page drawn from the file of the one
        # the list is on, the shell left as it is.
        if p.call("themesHere") == "true" or p.wait(lambda: int(p.call("themesListed")) > 1, 3):
            th = lambda: json.loads(p.call("themeState"))  # noqa: E731
            p.call("settingsPick", "theme")
            check(p.call("settingsPicked") == "theme" and p.call("settingsSection") == "appearance",
                  "Settings has a theme row, in Appearance")
            p.call("settingsKey", KEY_RETURN, 0)
            first = th()
            check(first["view"] == "theme" and first["shown"] == first["kept"] == first["drawn"],
                  f"…Enter opens the list, on the theme kept ({first})")
            check(p.call("themeKey", KEY_DOWN, 0) == "true", "↓ in the list")
            moved = th()
            check(moved["shown"] != first["kept"] and moved["drawn"] == moved["shown"] and moved["saved"] == first["saved"],
                  f"…shows the next theme on the page at once, keeping nothing ({moved})")
            # Beside the list, a note in the theme the list is on
            # (2026-12-01): in the page's mode, and Tab shows it in the
            # theme's other one, the page itself unchanged.
            # Here the window is narrow (701 px): the list alone; the
            # note itself is seen on a wide one, below.
            ts = lambda: json.loads(p.call("themeSample"))  # noqa: E731
            sm = ts()
            check(not sm["shown"] and sm["dark"] == sm["shownDark"],
                  f"…on a narrow window the list alone, no note beside it ({sm})")
            if sm["both"]:
                check(p.call("themeKey", 0x01000001, 0) == "true", "Tab in the list")
                fl = ts()
                check(fl["dark"] != fl["shownDark"] and fl["paper"] != fl["page"] and th()["drawn"] == moved["shown"],
                      f"…shows the note in the theme's other mode, the page as it was ({fl})")
                p.call("themeKey", 0x01000001, 0)
                check(ts()["dark"] == ts()["shownDark"], "…and Tab again, back to the page's mode")
            check(p.call("themeKey", 0x01000000, 0) == "true", "Esc in the list")
            back = th()
            check(back["view"] == "main" and back["shown"] == back["drawn"] == first["kept"] and back["saved"] == first["saved"],
                  f"…goes back to Settings and to the theme kept ({back})")
            p.call("settingsKey", KEY_RETURN, 0)
            p.call("themeKey", KEY_DOWN, 0)
            p.call("themeKey", KEY_DOWN, 0)
            want = th()["shown"]
            check(p.call("themeKey", KEY_RETURN, 0) == "true"
                  and p.wait(lambda: th()["saved"] == want and th()["kept"] == want == th()["drawn"] and th()["view"] == "main"),
                  f"Enter keeps the theme shown, in settings.json ({th()})")
            check(p.call("themeKeep", first["kept"]) == first["kept"] and p.wait(lambda: th()["saved"] == first["kept"]),
                  "…and a click on the first keeps it again")
            p.call("settingsPick", "sound")
        p.call("settingsType", "w")
        check(p.call("settingsPicked") == "field" and p.call("settingsSection") == "calendars",
              "typing from any row picks the address field, in Calendars")
        check(p.call("settingsKey", KEY_SPACE, 0) == "false", "…where Space is typed")
        p.call("settingsType", "")
        # ? over Settings (2026-11-28, the settings pass): the keys over
        # them, as over the dashboard, and Esc back to the row it was on.
        p.call("settingsPick", "sound")
        check(p.call("settingsKey", 0x3f, 0) == "true" and p.call("keysOpen") == "true" and p.call("settingsOpen") == "true"
              and json.loads(p.call("panes"))["center"] == "keys" and "settings" not in json.loads(p.call("surfaces")),
              f"? in settings shows the keys over them ({p.call('surfaces')})")
        p.call("keysKey", 0x01000000, 0)
        check(p.wait(lambda: p.call("keysOpen") == "false") and json.loads(p.call("panes"))["center"] == "settings"
              and p.call("settingsPicked") == "sound", "…and Esc comes back to settings, on the row it was on")
        check(p.call("settingsKey", 0x01000000, 0) == "true" and p.call("settingsOpen") == "false", "Esc goes back")
        # The whole window (2026-11-30, the settings page): the sidebar steps
        # aside while Settings is open, and Ctrl+1 closes Settings onto it.
        if p.call("sidebarOpen") == "false":
            p.call("sidebar")
        check(p.wait(lambda: p.call("leftShown") == "true"), "the sidebar open")
        p.call("settings")
        check(p.call("settingsOpen") == "true" and p.call("leftShown") == "false" and p.call("sidebarOpen") == "true",
              "…Settings open: the sidebar steps aside, still open behind it")
        p.call("settingsKey", 0x31, CTRL)
        check(p.wait(lambda: p.call("settingsOpen") == "false" and p.call("leftShown") == "true"),
              "…Ctrl+1: Settings closes, the sidebar is there")
        p.call("sidebar")
        check(p.wait(lambda: p.call("sidebarOpen") == "false"), "…and closed again")
        uni.shutdown()

        # 12c'. the calendars and the first pass of the day (2026-10-18): what
        # reads the calendars waits for the fetch the same opening started.
        (p.stub / "slow-fetch").write_text("")
        # A plan still running from before is the day's plan, and the
        # opening asks for no other (runPlan): let it end first, or the
        # opening's never starts and its start was in the log cleared here
        # (slower on Windows, 2026-11-25).
        p.wait(lambda: p.call("planRunning") == "false", 30)
        p.call("closeAll")
        p.calls.write_text("")
        (p.state / "longhand" / "plan.json").unlink(missing_ok=True)
        p.open_fresh()
        def order():
            # Runners started side by side append to the log at once; on
            # Windows an append is a seek and a write, not one step, so a
            # line can come torn: passed over.
            rows = [l.split(" ", 2) for l in p.calls.read_text().splitlines() if l.strip()]
            return [(float(r[0]), r[1], r[2].strip()) for r in rows
                    if len(r) == 3 and re.fullmatch(r"\d+\.\d+", r[0]) and r[1] in ("start", "end")]
        p.wait(lambda: any(r[2].startswith("plan") for r in order()) and any(r[2] == "run open" for r in order()), timeout=12)
        o = order()
        fetch_end = next((t for t, w, r in o if w == "end" and r == "projects"), None)
        first = {r: t for t, w, r in reversed(o) if w == "start"}
        check(fetch_end is not None and first.get("run open", 0) > fetch_end,
              f"the open pass starts after the opening's fetch has ended ({o})")
        check(fetch_end is not None and first.get("plan", 0) > fetch_end, "…and so does the day's plan")
        (p.stub / "slow-fetch").unlink()

        # 12d'. Settings → what the agent knows (slice 3, 2026-10-18): the
        # notebook line by line; forget and correct, kept in corrections.md.
        know = p.vault / "agents" / "longhand" / "knowledge"
        know.mkdir(parents=True, exist_ok=True)
        (know / "profile.md").write_text("# Profile\n\n- Lives in Vienna.\n  - Commutes by train.\n- Grading scale not yet confirmed.\n")
        p.call("settings")
        p.call("settingsPick", "notebook")
        check(p.call("settingsKey", KEY_RETURN, 0) == "true" and p.wait(lambda: p.call("settingsView") == "notebook"),
              "Enter on what the agent knows, in settings, opens it")
        check(p.wait(lambda: any(r["text"] == "Lives in Vienna." for r in json.loads(p.call("notebookRows")))),
              "…its notes, line by line")
        rows = json.loads(p.call("notebookRows"))
        check(rows[0]["kind"] == "head" and rows[0]["text"] == "Profile" and rows[int(p.call("notebookPicked"))]["kind"] == "line",
              "…under each file's title, the first line picked")
        p.call("notebookFocus", next(i for i, r in enumerate(rows) if r["text"] == "Lives in Vienna."))
        check(p.call("notebookKey", KEY_DELETE, 0) == "true" and p.call("notebookAsking") == "true",
              "Del on the picked line asks first")
        check(p.call("notebookKey", KEY_ESC, 0) == "true" and p.call("settingsView") == "notebook"
              and "Vienna" in (know / "profile.md").read_text(), "…Esc keeps it, and stays in the notebook")
        p.call("notebookKey", KEY_DELETE, 0)
        check(p.call("notebookKey", KEY_RETURN, 0) == "true", "…Del again, then Enter forgets it")
        check(p.wait(lambda: "Vienna" not in (know / "profile.md").read_text()), "…taken out of the agent's file, with what hung off it")
        check(p.wait(lambda: "forget · profile.md: «Lives in Vienna.»" in (know / "corrections.md").read_text()),
              "…and recorded in corrections.md, so it stays forgotten")
        check(p.wait(lambda: "stays forgotten" in p.call("notebookNote")), f"…and the page says so ({p.call('notebookNote')})")
        p.wait(lambda: not any(r["text"] == "Lives in Vienna." for r in json.loads(p.call("notebookRows"))))
        rows = json.loads(p.call("notebookRows"))
        p.call("notebookFocus", next(i for i, r in enumerate(rows) if r["text"].startswith("Grading")))
        p.call("notebookKey", KEY_RETURN, 0)
        check(p.call("notebookCorrecting") == "true", "Enter on a line starts correcting it")
        p.call("notebookType", "Grades run 1 to 5; 4 passes.")
        p.call("notebookKey", KEY_RETURN, 0)
        check(p.wait(lambda: "- Grades run 1 to 5; 4 passes.\n" in (know / "profile.md").read_text()),
              f"…Enter puts the student's words in its place (note: {p.call('notebookNote')!r}; "
              f"correcting: {p.call('notebookCorrecting')}; file: {(know / 'profile.md').read_text()!r})")
        check(p.wait(lambda: any(r["kind"] == "correction" and "4 passes" in r["text"] for r in json.loads(p.call("notebookRows")))),
              "…and the correction is listed under the student's corrections")
        check(p.call("notebookKey", KEY_ESC, 0) == "true" and p.call("settingsView") == "main" and p.call("settingsOpen") == "true",
              "Esc goes back to settings")
        p.call("settingsKey", KEY_ESC, 0)

        # 12e. a tick in the note, as in the dashboard: the day it was done
        # on the line, and the sound asked for; an untick takes the day off
        # and is silent.
        if p.call("dashOpen") == "true":
            p.call("dash")
        # A line of its own at the very start (the end of the note may hold
        # a bound line whose hidden tail an insert would land before).
        p.call("cursor", 0)
        p.call("insert", "- [ ] a box ticked in the note\n")
        heard = int(p.call("ticksHeard"))
        p.call("tick", p.line_of("a box ticked in the note"))
        check(p.wait(lambda: f"- [x] a box ticked in the note ✅ {dt.date.today().isoformat()}" in p.call("text")),
              f"Ctrl+L in the note ticks with the day it was done ({p.call('text')[-60:]!r})")
        check(int(p.call("ticksHeard")) == heard + 1, "…and asks for the tick's sound")
        p.call("tick", p.line_of("a box ticked in the note"))
        check(p.wait(lambda: "- [ ] a box ticked in the note" in p.call("text") and "note ✅" not in p.call("text")),
              "…and Ctrl+L again opens it, the day off, in silence")
        check(int(p.call("ticksHeard")) == heard + 1, "…no sound for the untick")

        # 12f. who made it (docs/agent.md): a line the agent made keeps its
        # mark through a tick, becomes "together" when the person changes its
        # words, follows its line, is found again when the note is read, and
        # shows in the dashboard; a deadline the agent proposed is the
        # agent's once written in.
        if p.call("dashOpen") == "true":
            p.call("dash")
        check(p.wait(lambda: p.call("authorOf", p.line_of("Registered topic and supervisor")) == "agent"),
              f"a deadline the agent proposed, written into the note, is the agent's ({p.call('authorOf', p.line_of('Registered topic and supervisor'))!r})")
        # On an empty line: a cursor is never inside a box's own markers, so
        # an insert at the start of a box's line would land in that line.
        p.call("cursor", p.offset_of_line(p.lines().index("")))
        p.call("insert", "- [ ] steps the agent wrote\n")
        ln = p.line_of("steps the agent wrote")
        p.call("markAgent", ln)
        check(p.call("authorOf", ln) == "agent", "a line marked as the agent's is drawn as the agent's")
        check(p.wait(lambda: '"author":"agent"' in p.call("authorsStore").replace(" ", "")),
              "…and kept in the layer, by its words")
        authors_file = p.state / "longhand" / "authors.json"
        check(p.wait(lambda: authors_file.exists() and "steps the agent wrote" in authors_file.read_text()),
              "…written to authors.json, never into the note")
        check("agent" not in p.note().split("steps the agent wrote")[1].split("\n")[0], "…with nothing added to the line")
        p.call("tick", ln)
        check(p.wait(lambda: "- [x] steps the agent wrote ✅" in p.call("text")) and p.call("authorOf", ln) == "agent",
              f"a tick is a fact: still the agent's ({p.call('authorOf', ln)!r}, line {ln}, {p.call('text')[:90]!r})")
        p.call("tick", ln)
        p.wait(lambda: "- [ ] steps the agent wrote\n" in p.call("text"))
        at = p.offset_of_line(ln) + len("- [ ] steps the agent wrote")
        p.call("cursor", at)
        p.call("type", " fully")
        check(p.wait(lambda: p.call("authorOf", p.line_of("steps the agent wrote fully")) == "together"),
              "the person's words in it make it made together")
        p.call("cursor", p.offset_of_line(p.lines().index("")))
        p.call("insert", "A line above it.\n\n")
        check(p.wait(lambda: p.call("authorOf", p.line_of("steps the agent wrote fully")) == "together"),
              "lines added above: the mark follows its line")
        check(p.call("authorOf", p.line_of("A line above it.")) == "", "…and prose is the person's")
        p.call("openDay", YDAY)
        p.wait(lambda: "ask about the rubric" in p.call("text"))
        p.call("openDay", TODAY)
        check(p.wait(lambda: "steps the agent wrote fully" in p.call("text")
                     and p.call("authorOf", p.line_of("steps the agent wrote fully")) == "together"),
              "the note read again: found again by its words")
        p.call("dash")
        def author_row(title):
            rows = json.loads(p.call("dashRows"))
            i = next((n for n, r in enumerate(rows) if r.get("text") == title), -1)
            return p.call("rowAuthor", i) if i >= 0 else None
        check(p.wait(lambda: author_row("steps the agent wrote fully") == "together"),
              f"the dashboard draws it too ({author_row('steps the agent wrote fully')!r})")
        check(p.wait(lambda: author_row("Registered topic and supervisor") == "agent"),
              "…and the agent's deadline there")
        p.call("dash")

        # 12g. the agent plans (docs/agent.md, slice 2): its do-date is a row
        # under the box it is about, accepted with the app's own key, written
        # on the box's line by the page; its question is answered in words;
        # a decline is recorded; nothing is written without the person.
        (p.stub / "plan-on").write_text("")
        if p.call("dashOpen") == "false":
            p.call("dash")
        p.call("plan", "true")

        def asks():
            return [(n, r) for n, r in enumerate(json.loads(p.call("dashRows"))) if r["kind"] in ("proposal", "question")]
        check(p.wait(lambda: any(r["kind"] == "proposal" for _, r in asks()) and any(r["kind"] == "question" for _, r in asks()), timeout=15),
              f"a plan asked for: a do-date and a question arrive as rows ({asks()})")
        rows = json.loads(p.call("dashRows"))
        i, prop = next((n, r) for n, r in asks() if r["kind"] == "proposal")
        check(rows[i - 1]["kind"] in ("task", "deadline") and rows[i - 1]["text"] == prop["under"],
              f"the do-date sits right under the box it is about ({rows[i - 1].get('text')!r} / {prop['under']!r})")
        check(p.call("rowAuthor", i) == "agent", "…marked as the agent's")

        # Whose turn (2026-10-23): what arrived since the dashboard was last
        # left is new, counted on the agent's chip; N walks the queue, round again.
        check(all(r["fresh"] for _, r in asks()) and json.loads(p.call("dashAgent"))["fresh"] == 2,
              f"what arrived since the last visit is new, and counted ({p.call('dashAgent')}; {p.call('newSince')})")
        ask_rows = [n for n, _ in asks()]
        p.call("dashFocus", 0)
        p.call("dashType", "n")
        check(int(p.call("dashAt")) == ask_rows[0], f"N goes to the first thing to settle ({p.call('dashAt')} / {ask_rows})")
        p.call("dashType", "n")
        check(int(p.call("dashAt")) == ask_rows[1], "…N again to the next")
        p.call("dashType", "n")
        check(int(p.call("dashAt")) == ask_rows[0], "…and round again at the end")
        p.call("dashKey", 0x4e, SHIFT)
        check(int(p.call("dashAt")) == ask_rows[1], "Shift+N goes back")
        p.call("dashFocus", 0)
        check(int(p.call("clickAgentChip")) == ask_rows[0], f"the agent's chip, clicked, goes there as N does ({p.call('dashAt')} / {ask_rows})")
        p.call("dash")
        p.call("dash")
        check(not any(r["fresh"] for _, r in asks()) and json.loads(p.call("dashAgent"))["fresh"] == 0,
              f"left and opened again: nothing is new ({p.call('dashAgent')})")
        ledger_file = p.state / "longhand" / "proposals.json"
        notes_before = {f.name: f.read_text() for f in p.daily.glob("*.md")}
        check(all(f.read_text() == notes_before[f.name] for f in p.daily.glob("*.md")), "proposing wrote nothing into a note")
        p.call("dashFocus", i)
        check(p.call("dashKey", 0x20, 0) == "true", "Space on the proposal accepts it")
        when = prop["date"]
        check(p.wait(lambda: any(f"⏳ {when}" in f.read_text() for f in p.daily.glob("*.md"))),
              f"…and the page writes the do-date on the box's line (⏳ {when})")
        check(p.wait(lambda: any(x["kind"] == "do-date" and x["status"] == "accepted"
                                 for x in json.loads(ledger_file.read_text())["items"])), "…recorded as accepted")
        # Its row, by its id: the planner, still on, may have proposed again.
        check(p.wait(lambda: not any(r["kind"] == "proposal" and r["id"] == prop["id"] for _, r in asks())),
              f"…and the row goes ({prop['id']}; {[(r['kind'], r['id']) for _, r in asks()]})")
        qi = next(n for n, r in asks() if r["kind"] == "question")
        p.call("dashFocus", qi)
        p.call("dashKey", KEY_RETURN, 0)
        t = json.loads(p.call("talk"))
        check(t["open"] and t["item"] == "Do you work on weekends?", f"Enter on a question opens a conversation on it ({t})")
        (p.stub / "talk-reply.json").write_text(json.dumps({"reply": "Sundays it is.", "settle": "accept", "answer": "Sometimes, on Sundays"}))
        p.call("talkSend", "sometimes, on sundays")
        answers = p.vault / "agents" / "longhand" / "knowledge" / "answers.md"
        check(p.wait(lambda: answers.exists() and "Do you work on weekends? → Sometimes, on Sundays" in answers.read_text(), 10),
              "…and answering it there, agreed, keeps the answer for the agent")
        check(p.wait(lambda: json.loads(p.call("talk"))["settled"] == "answered" and not any(r["kind"] == "question" for _, r in asks())),
              f"…the question settled, its row gone ({p.call('talk')})")
        check(p.wait(lambda: json.loads(p.call("talk"))["turns"][-1:] == ["agent: Sundays it is."]), "…the planner's last word still in the margin")
        (p.stub / "talk-reply.json").unlink()
        p.call("talkKey", KEY_ESC, 0)
        p.call("plan", "true")
        check(p.wait(lambda: any(r["kind"] == "proposal" for _, r in asks()), timeout=15), "planning again proposes for the next box")
        i2 = next(n for n, r in asks() if r["kind"] == "proposal")
        p.call("dashFocus", i2)
        check(p.call("dashKey", KEY_DELETE, 0) == "true", "Delete on the proposal declines it")
        check(p.wait(lambda: any(x["kind"] == "do-date" and x["status"] == "declined"
                                 for x in json.loads(ledger_file.read_text())["items"])), "…recorded as declined")

        # 12g'. talking with the planner about a proposal (2026-10-20): Enter
        # on its row opens the margin beside the dashboard, on the box's one
        # conversation; the planner answers, revises, and an agreement
        # settles it — written by the page like any accept.
        p.call("cursor", len(p.call("text")))
        p.call("type", "\n- [ ] talk it over ⏫\n- [ ] talk it over again ⏫")
        p.wait(lambda: "talk it over again" in p.note())
        p.call("dash")                            # the dashboard opened again reads the new boxes
        p.call("dash")
        p.wait(lambda: any(r.get("text") == "talk it over again" for r in json.loads(p.call("dashRows"))))
        # The first box is the one whose day was just declined: another day
        # for it, since a declined day is never proposed again.
        (p.stub / "plan-later").write_text("")
        p.call("plan", "true")
        def offered():
            plans = sorted((p.state / "longhand" / "payloads").rglob("*-plan.md")) if (p.state / "longhand" / "payloads").exists() else []
            if not plans:
                return "no plan payload"
            data = json.loads(re.search(r"```json\n(.*?)\n```", plans[-1].read_text(), re.S).group(1))
            led = json.loads(ledger_file.read_text())["items"] if ledger_file.exists() else []
            return {"candidates": [(c["title"], c["due"]) for c in data.get("candidates", [])][:4],
                    "ledger": [(x["kind"], x.get("title"), x.get("date"), x["status"]) for x in led][-6:]}
        check(p.wait(lambda: any(r["kind"] == "proposal" for _, r in asks()), timeout=15), f"a proposal to talk about ({offered()})")
        (p.stub / "plan-later").unlink()
        wide = json.loads(p.call("talk"))["dashWidth"]
        ti = next(n for n, r in asks() if r["kind"] == "proposal")
        p.call("dashFocus", ti)
        check(p.call("dashKey", KEY_RETURN, 0) == "true", "Enter on the proposal")
        t = json.loads(p.call("talk"))
        check(t["open"] and t["visible"] and t["item"].startswith("do ") and t["thread"] != "",
              f"…opens the margin on it, the proposal pinned ({t})")
        check(t["dashWidth"] < wide and t["marginX"] >= t["dashX"] + t["dashWidth"],
              f"…beside the dashboard, which gives up the room ({wide} → {t['dashWidth']}, margin at {t['marginX']})")
        check(p.call("dashOpen") == "true" and p.wait(lambda: json.loads(p.call("talk"))["chatFocus"]),
              "…the dashboard still open, the conversation box ready")
        first = t["id"]
        (p.stub / "talk-reply.json").write_text(json.dumps({"reply": "Tomorrow is free and nothing is due."}))
        p.call("talkSend", "why that day?")
        check(p.wait(lambda: json.loads(p.call("talk"))["turns"] == ["student: why that day?", "agent: Tomorrow is free and nothing is due."], 10),
              f"the planner answers in the margin ({json.loads(p.call('talk'))['turns']})")
        (p.stub / "talk-reply.json").write_text(json.dumps({"reply": "Another day, then.", "revise": "another day"}))
        p.call("talkSend", "I can't, another day please")
        check(p.wait(lambda: json.loads(p.call("talk"))["id"] not in (first, -1), 10),
              f"a revision takes the proposal's place, the conversation following it ({p.call('talk')})")
        revised = next(x for x in json.loads(ledger_file.read_text())["items"] if x["id"] == json.loads(p.call("talk"))["id"])
        check(p.wait(lambda: json.loads(p.call("talk"))["item"].startswith("do " + p.call("sayDate", revised["date"]) + " · ")),
              f"…pinned with its new day ({json.loads(p.call('talk'))['item']})")
        check(any(r["kind"] == "proposal" and r.get("date") == revised["date"] for _, r in asks()),
              "…and its row in the dashboard says so too")
        (p.stub / "talk-reply.json").write_text(json.dumps({"reply": "Good, it is on its line.", "settle": "accept"}))
        p.call("talkSend", "ok, that works")
        check(p.wait(lambda: any(f"⏳ {revised['date']}" in f.read_text() for f in p.daily.glob("*.md")), 10),
              f"agreeing settles it: the page writes the do-date on the box's line (⏳ {revised['date']}; status {p.call('status')!r}; "
              f"calls: {p.calls.read_text().splitlines()[-6:]}; talk: {p.call('talk')})")
        got = next(x for x in json.loads(ledger_file.read_text())["items"] if x["id"] == revised["id"])
        check(p.wait(lambda: next(x for x in json.loads(ledger_file.read_text())["items"] if x["id"] == revised["id"])["status"] == "accepted")
              and next(x for x in json.loads(ledger_file.read_text())["items"] if x["id"] == revised["id"]).get("reason") == "ok, that works",
              f"…accepted, the student's words kept as the reason ({got.get('status')}, {got.get('reason')!r})")
        # The margin hears of it when the talk is read again, after the ledger.
        check(p.wait(lambda: json.loads(p.call("talk"))["settled"] == "accepted"
                     and "Good, it is on its line." in json.loads(p.call("talk"))["turns"][-1]),
              f"…and the margin says how it ended, after the planner's last word ({p.call('talk')[:300]})")
        check(p.call("talkKey", KEY_ESC, 0) == "true" and not json.loads(p.call("talk"))["open"]
              and json.loads(p.call("talk"))["dashWidth"] == wide and p.call("dashOpen") == "true",
              "Esc: back to the list, the dashboard whole again")
        settled = {first, revised["id"]}
        # Ctrl+Shift+Enter on the task's own row (Alt+→ until 2026-10-23):
        # the agent summoned to think it through, on the task's one
        # conversation — the planner's turns in it — and a message there
        # goes to the margin, about the task's block.
        ALT, KEY_RIGHT_ = 0x08000000, 0x01000014
        talked = revised["title"]
        def task_row():
            # A task's row, or — bound to the store by now — its deadline's.
            return next((n for n, r in enumerate(json.loads(p.call("dashRows")))
                         if r.get("kind") in ("task", "deadline") and r.get("text") == talked), -1)
        check(p.wait(lambda: task_row() >= 0),
              f"the task talked about has its row ({talked!r} in {[r.get('text') for r in json.loads(p.call('dashRows')) if r.get('kind') in ('task', 'deadline')]})")
        p.call("dashFocus", task_row())
        check(p.call("dashKey", 0x43, 0) == "true", "C on a task's row")
        check(p.wait(lambda: "student: why that day?" in json.loads(p.call("talk"))["turns"]),
              f"…opens the task's conversation beside the dashboard, what was said with the planner in it ({p.call('talk')})")
        check(json.loads(p.call("talk"))["item"] == "", "…nothing pinned to accept: it is the task itself")
        p.call("talkSend", "help me think it through")
        check(p.wait(lambda: "agent: stub answer to: help me think it through" in json.loads(p.call("talk"))["turns"], 10),
              f"…a message there is answered by the margin agent, in the same conversation ({json.loads(p.call('talk'))['turns'][-3:]})")
        th_key = json.loads(p.call("talk"))["thread"]
        # A task's own talk is its card (2026-12-01, docs/explorations/
        # task-card): one window over the darkened page, the dashboard as
        # wide as it was, the conversation drawn inside the window.
        def card():
            return json.loads(p.call("card"))
        def card_row(rid):
            return next(r for r in card()["rows"] if r["id"] == rid)["value"]
        def hint():
            return json.loads(p.call("checkState"))["hint"]
        c = card()
        check(c["open"] and json.loads(p.call("talk"))["dashWidth"] == wide,
              f"a task's talk is a card over the page, the dashboard as wide as it was ({c}, {wide})")
        check({k: c["chat"][k] for k in "xywh"} == c["rect"] and c["chat"]["z"] > 0
              and 0 < c["rect"]["x"] and c["rect"]["x"] + c["rect"]["w"] < c["width"]
              and 0 < c["rect"]["y"] and c["rect"]["y"] + c["rect"]["h"] < c["height"],
              f"…its conversation inside the window, over the page ({c})")
        check(c["chatFocus"] and not c["keys"], f"C: the keys start in its chat ({c})")
        check(c["title"] == talked, f"…the card is the task's ({c['title']!r})")
        p.call("talkKey", KEY_ESC, 0)
        check(p.wait(lambda: not card()["open"]) and p.call("dashOpen") == "true", "Esc leaves the card, back on the list")
        # Enter: the same card, the keys on its fields.
        CARD_TAB, CARD_DOWN, CARD_UP, CARD_SHIFT, CARD_CTRL = 0x01000001, 0x01000015, 0x01000013, 0x02000000, 0x04000000
        def card_line():
            return next((l for l in p.lines() if re.match(r"- \[.\] " + re.escape(talked) + r"( |$)", l)), "")
        was_line = card_line()
        p.call("dashFocus", task_row())
        check(p.call("dashKey", KEY_RETURN, 0) == "true" and p.wait(lambda: card()["open"] and card()["keys"] and not card()["chatFocus"]),
              f"Enter on a task opens its card, the keys on its fields ({card()})")
        check(card()["field"] == 0 and p.call("cardKey", CARD_DOWN, 0) == "true" and card()["field"] == 1
              and p.call("cardKey", CARD_UP, 0) == "true" and card()["field"] == 0, f"↓ and ↑ walk its fields ({card()})")
        # P: its priority, written on its line.
        was_prio = card_row("prio")
        check(p.call("cardKey", 0x50, 0) == "true" and p.wait(lambda: card_row("prio") != was_prio and card()["field"] == 2),
              f"P changes its priority in the card ({was_prio!r} → {card_row('prio')!r})")
        check(p.wait(lambda: card_line() != was_line), f"…on its line in the note ({card_line()!r})")
        # T: the day, in the card's own field, over the row it changes.
        later = (dt.date.today() + dt.timedelta(days=5)).isoformat()
        check(p.call("cardKey", 0x54, 0) == "true" and p.wait(lambda: card()["editing"] and card()["kind"] == "when" and card()["fieldFocus"]),
              f"T opens the day's field in the card ({card()})")
        # The keys off the field (a click beside it): Esc still ends it.
        p.call("cardKeys")
        check(p.call("cardKey", KEY_ESC, 0) == "true" and p.wait(lambda: not card()["editing"]) and card()["open"],
              f"Esc with the keys beside an open field ends the field, not the card ({card()})")
        p.call("cardKey", 0x54, 0)
        p.wait(lambda: card()["editing"] and card()["fieldFocus"])
        p.call("cardType", "not a day at all")
        check(p.wait(lambda: card()["error"] != "") and card()["editing"], f"…words that are no date stay, said so ({card()})")
        p.call("cardType", "in 5 days")
        check(p.wait(lambda: "⏳ " + later in card_line()) and p.wait(lambda: card()["keys"] and not card()["editing"]),
              f"…a day typed is written on its line, the keys back on the card ({card_line()!r}, {card()})")
        # D: a due date, on a plain box; a deadline's is its line's for now.
        if card()["anchor"] > 0:
            check(p.call("cardKey", 0x44, 0) == "true" and not card()["editing"] and "deadline" in hint(),
                  f"D on a deadline's line says where its date is changed ({hint()!r})")
        else:
            check(p.call("cardKey", 0x44, 0) == "true" and p.wait(lambda: card()["editing"] and card()["kind"] == "due"), f"D opens the due field ({card()})")
            p.call("cardType", "in 6 days")
            due = (dt.date.today() + dt.timedelta(days=6)).isoformat()
            check(p.wait(lambda: "📅 " + due in card_line()), f"…a due date typed is written on its line ({card_line()!r})")
            check(p.call("cardKey", 0x5a, CARD_CTRL) == "true" and p.wait(lambda: "📅 " + due not in card_line()), "…Ctrl+Z takes it back")
        # Ctrl+Z, twice: the day and the priority as they were.
        p.call("cardKey", 0x5a, CARD_CTRL)
        p.call("cardKey", 0x5a, CARD_CTRL)
        check(p.wait(lambda: card_line() == was_line), f"Ctrl+Z takes each change back ({card_line()!r}, was {was_line!r})")
        # N: a line of the student's own under it, written into its note
        # after what it has, one level in.
        check(p.call("cardKey", 0x4e, 0) == "true" and p.wait(lambda: card()["editing"] and card()["kind"] == "under" and card()["fieldFocus"]),
              f"N opens a line to write under the task ({card()})")
        p.call("cardType", "asked Bernd again  after the seminar")
        def under_it():
            ls = p.lines()
            at = next((i for i, l in enumerate(ls) if re.match(r"- \[.\] " + re.escape(talked) + r"( |$)", l)), -1)
            out = []
            for l in ls[at + 1:] if at >= 0 else []:
                if l.strip() == "":
                    continue
                if not l.startswith("  "):
                    break
                out.append(l)
            return out
        check(p.wait(lambda: under_it()[-1:] == ["  - asked Bernd again after the seminar"]),
              f"…written under it in the note, after what it had, one level in ({under_it()})")
        check(p.wait(lambda: "- asked Bernd again after the seminar" in json.loads(p.call("talkDetails")), 8) and p.wait(lambda: card()["keys"]),
              f"…and listed in the card, the keys back on it ({p.call('talkDetails')})")
        p.call("cardKey", 0x4e, 0)
        p.call("cardType", "a second line")
        check(p.wait(lambda: under_it()[-2:] == ["  - asked Bernd again after the seminar", "  - a second line"]),
              f"…a second one goes after the first ({under_it()})")
        # L: a link under it. A web address goes as a link named by its
        # site; the names typed are matched against the notes and papers.
        def held():
            return json.loads(p.call("cardShelf"))
        check(p.call("cardKey", 0x4c, 0) == "true" and p.wait(lambda: held()["picking"] and not held()["marginShown"] and card()["fieldFocus"]),
              f"L opens a link to pick, its matches in the conversation's place ({held()})")
        p.call("cardType", "https://www.example.org/diary/template?x=1")
        check(p.wait(lambda: under_it()[-1:] == ["  - [example.org](https://www.example.org/diary/template?x=1)"]),
              f"…a web address is written under the task as a link named by its site ({under_it()[-1:]})")
        check(p.wait(lambda: not held()["picking"] and held()["marginShown"] and card()["keys"]), "…and the conversation is back, the keys on the card")
        check(p.wait(lambda: "link: example.org" in held()["rows"] and held()["rows"][0] == "# Links", 8),
              f"…and the card lists it under Links ({held()['rows']})")
        # A paper picked by a few letters of its name (2026-12-03: Enter on
        # a picked name threw, the row's path read as `file`, not `rel`).
        sys.path.insert(0, str(ROOT / "tests"))
        from test_documents import pdf as make_pdf
        jones = p.vault / "projects" / "respro" / "docs" / "Jones 2021 The Rise of Research Teams.pdf"
        jones.parent.mkdir(parents=True, exist_ok=True)
        make_pdf(jones, "Teams in economics.")
        check(p.call("cardKey", 0x4c, 0) == "true" and p.wait(lambda: held()["picking"]), "L again, for a paper")
        p.call("cardFieldText", "jones teams")
        check(p.wait(lambda: held()["matches"][:1] == ["Jones 2021 The Rise of Research Teams"], 8),
              f"…a few letters of its name find the paper ({held()['matches']})")
        p.call("cardType", "jones teams")
        check(p.wait(lambda: under_it()[-1:] == ["  - [[Jones 2021 The Rise of Research Teams.pdf]]"]),
              f"…Enter writes it under the task as a link to the PDF ({under_it()[-1:]})")
        check(p.wait(lambda: not held()["picking"] and any(r.startswith("link: ") and "Jones 2021" in r for r in held()["rows"]), 8),
              f"…and the card lists it under Links ({held()['rows']})")
        jones.unlink()                                 # the papers the checks after this count are their own
        # The documents the agent made for it (agent/shelf.py): listed, read
        # in the card, each version, and back to one.
        sys.path.insert(0, str(ROOT / "agent"))
        import shelf as shelflib
        tid = re.search(r" \^t([a-z0-9]{6})", card_line()).group(1)
        folder = p.vault / "agents" / "longhand" / "tasks" / f"t-{tid}"
        shelflib.write(folder, "Checklist", "# Checklist\n\n- one\n", "agent", "make a checklist", "2026-12-01T10:00:00")
        shelflib.write(folder, "Checklist", "# Checklist\n\n- one\n- two\n", "agent", "add a second point", "2026-12-01T10:05:00")
        p.call("cardKey", 0x4e, 0)                    # a line written: the card reads its task again
        p.call("cardType", "a third line")
        check(p.wait(lambda: "doc: Checklist" in held()["rows"] and "# Documents" in held()["rows"], 8),
              f"a document made for the task is on its card ({held()['rows']})")
        # A link the agent added in the card (2026-12-03): on its shelf, not
        # in the note; listed under Links with the student's own, and Del
        # takes it off. A link of the student's own is not taken that way.
        shelflib.link(folder, "https://agent.example.net/guide", "find me a guide", "2026-12-03T10:00:00")
        p.call("cardKey", 0x4e, 0)
        p.call("cardType", "a line before the agent's link")
        check(p.wait(lambda: "link: agent.example.net" in held()["rows"], 8) and "agent.example.net" not in "\n".join(p.lines()),
              f"a link the agent added is on the card, under Links, and not in the note ({held()['rows']})")
        plain_rows = lambda: [r for r in held()["rows"] if not r.startswith("# ")]  # noqa: E731
        own = held()["fields"] + plain_rows().index("link: example.org")
        for _ in range((own - card()["field"]) % (held()["fields"] + len(plain_rows()))):
            p.call("cardKey", CARD_DOWN, 0)
        check(card()["field"] == own and p.call("cardKey", 0x01000007, 0) == "true" and "link: example.org" in held()["rows"],
              "Del on the student's own link leaves it: it is the note's")
        mine = held()["fields"] + plain_rows().index("link: agent.example.net")
        for _ in range((mine - card()["field"]) % (held()["fields"] + len(plain_rows()))):
            p.call("cardKey", CARD_DOWN, 0)
        check(card()["field"] == mine and p.call("cardKey", 0x01000007, 0) == "true"
              and p.wait(lambda: "link: agent.example.net" not in held()["rows"], 8) and shelflib.links(folder, "task") == [],
              f"Del on the agent's link takes it off the card and its shelf ({held()['rows']})")
        at = held()["fields"] + plain_rows().index("doc: Checklist")
        for _ in range((at - card()["field"]) % (held()["fields"] + len(plain_rows()))):
            p.call("cardKey", CARD_DOWN, 0)
        check(card()["field"] == at and p.call("cardKey", KEY_RETURN, 0) == "true"
              and p.wait(lambda: held()["doc"] and held()["doc"]["n"] == 2 and "- two" in held()["doc"]["text"], 8),
              f"↓ reaches it and Enter reads it in the card, as it is now ({held()['doc']})")
        check(held()["doc"]["versions"] == [1, 2] and not held()["marginShown"], "…its versions known, the conversation out of its way")
        # The card is that file while it is open (2026-12-02): its name in
        # the head, its words drawn by the note's editor, read-only, to be
        # selected and copied; its versions at the side, the newest first.
        cdoc = lambda: json.loads(p.call("cardDoc"))  # noqa: E731
        check(p.wait(lambda: cdoc() and cdoc()["text"] == "# Checklist\n\n- one\n- two", 5) and cdoc()["head"] == "Checklist"
              and cdoc()["kinds"] == ["heading", "blank", "bullet", "bullet"] and cdoc()["readOnly"] and cdoc()["versions"] == [2, 1] and cdoc()["now"],
              f"an open document is a file: its name in the head, a heading and bullets as a note draws them, its versions beside it ({cdoc()})")
        check(cdoc()["cardKeys"] and p.call("cardKey", 0x43, CARD_CTRL) == "true"
              and p.wait(lambda: cdoc()["clip"] == "# Checklist\n\n- one\n- two\n" and "whole document" in cdoc()["hint"], 5),
              f"Ctrl+C with nothing selected copies the whole of it, as markdown ({cdoc()})")
        p.call("cardDocSelect", 2, 11)
        check(p.wait(lambda: cdoc()["selected"] == "Checklist" and cdoc()["keys"], 5) and p.call("cardDocTextKey", 0x43, CARD_CTRL) == "true"
              and p.wait(lambda: cdoc()["clip"] == "Checklist", 5),
              f"words selected in it are copied by Ctrl+C, they alone ({cdoc()})")
        p.call("cardDocCursor", 11)
        check(p.call("cardDocTextKey", 0x01000003, 0) == "true" and p.call("cardDocTextKey", 0x01000007, 0) == "true"
              and cdoc()["text"] == "# Checklist\n\n- one\n- two" and held()["doc"]["n"] == 2 and (folder / "Checklist.md").exists(),
              f"Backspace and Del in its words change nothing, and take nothing off the shelf ({cdoc()})")
        p.call("cardDocSelect", 2, 11)
        check(p.wait(lambda: cdoc()["selected"] == "Checklist", 5) and p.call("cardDocTextKey", KEY_ESC, 0) == "true"
              and p.wait(lambda: cdoc() and cdoc()["selected"] == "" and cdoc()["keys"], 5) and held()["doc"]["n"] == 2,
              f"Esc with words selected lets go of them, as in a note: the document stays ({p.call('cardDoc')})")
        check(p.call("cardDocTextKey", KEY_ESC, 0) == "true" and p.wait(lambda: held()["doc"] is None and card()["open"] and card()["keys"], 5),
              f"Esc with the cursor in its words is back at the task, the keys on its card ({held()['doc']}, {card()['keys']})")
        check(p.call("cardKey", KEY_RETURN, 0) == "true" and p.wait(lambda: held()["doc"] and held()["doc"]["n"] == 2 and cdoc() and cdoc()["cardKeys"], 8),
              "…and Enter reads it again")
        check(p.call("cardKey", 0x01000012, 0) == "true" and p.wait(lambda: held()["doc"]["n"] == 1 and "- two" not in held()["doc"]["text"], 8),
              f"← shows the version before ({held()['doc']})")
        check(p.call("cardKey", 0x52, 0) == "true" and p.wait(lambda: held()["doc"]["n"] == 3 and held()["doc"]["versions"] == [1, 2, 3]
                                                               and "- two" not in held()["doc"]["text"], 10),
              f"R goes back to it as a new version, the one after kept ({held()['doc']})")
        check((folder / "Checklist.md").read_text() == "# Checklist\n\n- one\n" and shelflib.read(folder, "Checklist", 2).endswith("- two\n"),
              "…on the shelf: the file is version 1's words again, version 2 still there")
        check(p.call("cardKey", KEY_ESC, 0) == "true" and p.wait(lambda: held()["doc"] is None and held()["marginShown"]) and card()["open"] and card()["keys"],
              f"Esc leaves the document for the card, not the card ({held()}, {card()})")
        # A key that takes the keys elsewhere leaves the card first: they
        # never go to rows under the dark.
        check(p.call("pageKey", 0x32, CARD_CTRL) == "true" and p.wait(lambda: not card()["open"] and p.call("dashFocused") == "true"),
              f"Ctrl+2 in a card leaves it for the rows ({card()})")
        p.call("dashFocus", task_row())
        p.call("dashKey", KEY_RETURN, 0)
        p.wait(lambda: card()["open"] and card()["keys"])
        # Tab: into its chat; Esc there leaves the card.
        check(p.call("cardKey", CARD_TAB, 0) == "true" and p.wait(lambda: card()["chatFocus"] and not card()["keys"]), f"Tab goes into its chat ({card()})")
        p.call("talkKey", KEY_ESC, 0)
        check(p.wait(lambda: not card()["open"] and p.call("dashFocused") == "true"), "…and Esc there leaves the card, the keys back on the rows")
        # Its row, in brief (slice 2): the gutter bar's state, and where the
        # chat left off. Read while it was open, so not unread.
        def chat_row():
            return json.loads(p.call("dashRows"))[task_row()]
        p.call("dash")
        p.call("dash")
        thread_last = json.loads(subprocess.run([str(p.runner), "thread", "--key", th_key], capture_output=True, text=True,
                                                env=p.env).stdout)["turns"][-1]["text"].split("\n")[0]
        check(p.wait(lambda: chat_row().get("chat") == "read" and chat_row().get("last") == thread_last),
              f"the row says its chat was read, and where it left off: the one conversation's last turn ({chat_row()}, {thread_last!r})")
        led = json.loads(ledger_file.read_text())
        led["threads"][th_key]["turns"].append({"role": "agent", "text": "One more thing.\nand a second line", "at": "2099-01-01T00:00:00"})
        ledger_file.write_text(json.dumps(led))
        p.call("dash")
        p.call("dash")
        check(p.wait(lambda: chat_row().get("chat") == "unread" and chat_row().get("last") == "One more thing."),
              f"…a newer word from the agent: unread, its first line ({chat_row()})")
        p.call("dashFocus", task_row())
        p.call("dashKey", 0x43, 0)
        p.wait(lambda: "agent: One more thing.\nand a second line" in json.loads(p.call("talk"))["turns"])
        p.call("talkKey", KEY_ESC, 0)
        check(p.wait(lambda: chat_row().get("chat") == "read"), f"…read once its chat is opened ({chat_row()})")
        check(json.loads((p.state / "longhand" / "page.json").read_text()).get("chatSeen", {}).get(th_key) == "2099-01-01T00:00:00",
              "…and remembered in page.json")
        quiet = [r for r in json.loads(p.call("dashRows")) if r.get("kind") == "task" and r.get("text") != talked and not r.get("priv")]
        check(quiet and any(r.get("chat") == "" for r in quiet), "a box never talked about shows nothing")
        p.call("dash")
        p.call("cursor", p.offset_of_line(next(i for i, l in enumerate(p.lines()) if re.match(r"- \[.\] " + re.escape(talked) + r"( |$)", l))) + 8)
        # The box's own chat is read when the cursor lands on it: a cold
        # `longhand-agent` on the macOS runner took past the 6 s (2026-12-03).
        shown = p.wait(lambda: "planner agent: Another day, then." in p.call("noteTurns")
                       and "agent: stub answer to: help me think it through" in p.call("noteTurns"), 15)
        if not shown:   # where the box's chat comes from, for a failure seen only on the macOS runner
            at, lines = p.call("cursorLine"), p.lines()
            print(f"     the box's chat source: thread {th_key!r} → "
                  f"{subprocess.run([str(p.runner), 'thread', '--key', th_key], capture_output=True, text=True, env=p.env).stdout[-600:]!r}; "
                  f"line {lines[int(at)] if at.isdigit() and int(at) < len(lines) else at!r}", flush=True)
        check(shown,
              f"the note's margin on the box shows the same one conversation ({p.call('noteTurns')}; chat {p.call('chat')}; line {p.call('cursorLine')})")
        p.call("dash")
        # A box never proposed about. The first candidate by date is the
        # deadline whose do-date was declined; until 2026-11-03 its line was
        # written at the note's end, inside #intsem's section, which changed
        # its key and let the planner offer the declined proposal again.
        (p.stub / "plan-reply.json").write_text(json.dumps({"proposals": [
            {"kind": "do-date", "key_of": "read the paper", "date": (dt.date.today() + dt.timedelta(days=1)).isoformat(),
             "why": "Tomorrow is free."}], "questions": [], "knowledge": []}))
        p.call("plan", "true")
        def planned():
            f = p.stub / "plan-data.json"
            data = json.loads(f.read_text()) if f.exists() else {}
            return {"open": [(b.get("title"), b.get("key"), b.get("due"), b.get("when")) for b in data.get("open_boxes", [])],
                    "candidates": [(c.get("title"), c.get("key")) for c in data.get("candidates", [])],
                    "ledger": [(x["id"], x.get("key"), x.get("date"), x["status"]) for x in json.loads(ledger_file.read_text())["items"]][-5:]}
        check(p.wait(lambda: any(r["kind"] == "proposal" and r["id"] not in settled for _, r in asks()), timeout=15),
              f"another proposal ({planned()}; cancelled by the check: "
              f"{p.cancels.read_text()[-1500:] if p.cancels.exists() else 'nothing'})")
        (p.stub / "plan-reply.json").unlink()
        p.call("dashFocus", next(n for n, r in asks() if r["kind"] == "proposal" and r["id"] not in settled))
        p.call("dashKey", KEY_RETURN, 0)
        other = json.loads(p.call("talk"))["id"]
        check(p.call("talkKey", KEY_DELETE, 0) == "true"
              and p.wait(lambda: next(x for x in json.loads(ledger_file.read_text())["items"] if x["id"] == other)["status"] == "declined"),
              f"Delete on the pinned proposal declines it, as on its row ({p.call('talk')}; calls: {p.calls.read_text().splitlines()[-6:]}; "
              f"ledger: {[(x['id'], x['status']) for x in json.loads(ledger_file.read_text())['items']][-4:]})")
        check(json.loads(p.call("talk"))["settled"] == "declined", "…and the margin says so")
        p.call("dash")
        kept = json.loads(p.call("talk"))["thread"]
        check(not json.loads(p.call("talk"))["open"] and kept != "", "closing the dashboard puts its conversation away with it")
        p.call("dash")
        check(p.wait(lambda: json.loads(p.call("talk"))["open"] and json.loads(p.call("talk"))["thread"] == kept),
              "…and opening it again brings the conversation back (docs/navigation.md: a task's belongs to the dashboard)")
        p.call("talkKey", KEY_ESC, 0)
        check(p.wait(lambda: json.loads(p.call("talk"))["thread"] == ""), "Esc in it closes it")
        p.call("dash")
        p.call("dash")
        (p.stub / "talk-reply.json").unlink()

        (p.stub / "plan-on").unlink()
        for n, r in asks():
            p.call("dashFocus", n)
            p.call("dashKey", KEY_DELETE, 0)

        # 12h. documents (docs/agent.md, slice 4): a PDF in the inbox that
        # names a course is a row to file it; accepting moves it into the
        # course's documents, which the project in the sidebar lists. An
        # invoice beside it is never shown.
        sys.path.insert(0, str(ROOT / "tests"))
        from test_documents import pdf
        inbox = p.tmp / "Downloads"
        pdf(inbox / "DTM_handout.pdf", "Week two")
        pdf(inbox / "Rechnung_4711.pdf", "Invoice")
        p.call("refreshProposals")
        def filing():
            return [(n, r) for n, r in enumerate(json.loads(p.call("dashRows"))) if r["kind"] == "proposal" and r.get("file")]
        check(p.wait(lambda: len(filing()) == 1), f"a document in the inbox arrives as a row to file it ({filing()}; "
              f"runner: {subprocess.run([str(p.runner), 'proposals'], capture_output=True, text=True, env=p.env).stdout[:400]!r})")
        fi, frow = filing()[0]
        check(frow["file"] == f"{TODAY_ISO} DTM handout.pdf" and "its name says Design Theory" in frow["why"],
              f"…named, and saying why it is the course's ({frow})")
        check("Rechnung" not in p.call("dashRows"), "…and the invoice beside it is not listed")
        check(p.call("rowAuthor", fi) == "agent", "…as the agent's proposal")
        p.call("dashFocus", fi)
        # Known without opening it (2026-12-10): the foot says where it is
        # and what it is. Then looked at in the page's own reader, not in
        # another program, its foot saying the answers.
        check(p.call("dashPlace").startswith("Downloads/DTM_handout.pdf  ·  1 page  ·  "),
              f"the foot says where the document is and what it is ({p.call('dashPlace')!r})")
        src = str(inbox / "DTM_handout.pdf").replace("\\", "/")
        check(p.call("dashKey", KEY_RETURN, 0) == "true" and p.wait(lambda: p.call("pdfOpen").replace("\\", "/") == src)
              and p.call("dashOpen") == "false" and p.call("pdfAsking") == "true",
              f"Enter opens it in the page's reader ({p.call('pdfOpen')!r})")
        check(p.wait(lambda: "e file it in Design Theory" in p.call("pdfStatus") and "d decline" in p.call("pdfStatus")),
              f"…its foot says the answers and their keys ({p.call('pdfStatus')!r})")
        check(src not in p.call("recentRels"),
              "…and it is not kept among the recent files: it is about to move")
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: p.call("dashOpen") == "true") and p.call("pdfOpen") == ""
              and json.loads(p.call("dashRows"))[int(p.call("dashFocusAt"))].get("file") == frow["file"],
              "Esc goes back to the dashboard, on its row")
        p.call("dashKey", KEY_RETURN, 0)
        p.wait(lambda: p.call("pdfAsking") == "true")
        check(p.call("pdfKey", 0x45, 0) == "true" and p.wait(lambda: p.call("dashOpen") == "true") and p.call("pdfOpen") == "",
              "E in the reader files it, back on the dashboard")
        filed = p.vault / "projects" / "dtm" / "docs" / f"{TODAY_ISO} DTM handout.pdf"
        check(p.wait(lambda: filed.is_file() and not (inbox / "DTM_handout.pdf").exists()),
              "…moved from the inbox into projects/dtm/docs/")
        check((inbox / "Rechnung_4711.pdf").exists(), "…and nothing else moved")
        # Filed by a key pressed in passing (2026-11-18): Ctrl+Z on the
        # dashboard puts it back where it came from, and it is not offered
        # again.
        check(json.loads(p.call("lastUndo")).get("unfile") == frow["id"], "…with Ctrl+Z ready to put it back")
        check(p.call("dashKey", 0x5a, CTRL) == "true"
              and p.wait(lambda: (inbox / "DTM_handout.pdf").is_file() and not filed.exists(), timeout=10),
              "Ctrl+Z puts the document back in the inbox")
        p.call("refreshProposals")
        time.sleep(1.5)
        check(not filing(), f"…and it is not offered again ({filing()})")
        (inbox / "DTM_handout.pdf").replace(filed)       # filed again by hand, as the checks after this expect
        time.sleep(1)                                    # the put-back's own read of the projects, done
        p.call("refreshProjects")
        p.call("dash")
        side_was = p.call("sidebarOpen")
        check(p.wait(lambda: "dtm|" in "".join(json.loads(p.call("projects")))), "the projects are listed")
        p.call("openProject", next(n for n, x in enumerate(json.loads(p.call("projects"))) if x.startswith("dtm|")))
        check(p.wait(lambda: [d["name"] for d in json.loads(p.call("projectDocs"))] == [f"{TODAY_ISO} DTM handout"]),
              f"the project in the sidebar lists its documents ({p.call('projectDocs')})")
        # Since the one-list view (ProjectView.js, 2026-11-16) its files
        # are folded at the foot, a key away.
        prows = lambda: json.loads(p.call("projectRows"))["rows"]
        check(p.wait(lambda: "fold|fold:files" in prows()), f"…folded under Files at the foot ({prows()})")
        p.call("projectPick", "fold:files")
        p.call("projectOpenRow")
        check(p.wait(lambda: any(r.startswith("f|") or (r.startswith("doc|") and "DTM handout" in r) for r in prows())),
              f"…which unfolds to them ({prows()})")
        # The project's page (plan.md item 5): P gathers the project into one
        # note outside the vault, opened read-only.
        dash_was = p.call("dashOpen")
        p.call("sideKey", 0x50, 0x08000000)                 # Alt+P (bare P finds a project since 2026-11-25)
        fl = lambda: json.loads(p.call("files"))
        check(p.wait(lambda: fl()["filePath"].replace("\\", "/").endswith("/longhand/pages/dtm.md") and fl()["readOnly"]
                     and "Working files" in p.call("text") and "DTM handout" in p.call("text"), 20),
              f"Alt+P inside a project opens its page, read-only, its documents on it ({fl()}, {p.call('text')[:300]!r})")
        check(fl()["filePath"].startswith(str(p.state)), "…written in the state folder, not the vault")
        if p.call("dashOpen") != dash_was:
            p.call("dash")
        p.call("leaveProject")
        if p.call("sidebarOpen") != side_was:
            p.call("sidebar")
        read = {"documents": [{"document": "Seven Myths", "words": "autonomy", "found": True, "pages": [1, 4]},
                              {"document": "Brief", "words": "", "found": True, "whole": True},
                              {"document": "Rechnung", "words": "", "found": False}]}
        check(p.call("sayReads", json.dumps(read)) == "read: Seven Myths (p. 1, 4) · Brief (whole)",
              f"under a reply, what the agent read for it, with the pages ({p.call('sayReads', json.dumps(read))})")
        check(p.call("sayReads", json.dumps({"reply": "x"})) == "", "…and nothing when it read nothing")

        # 12i. the agent's other actions (docs/agent.md, slice 5): steps and
        # a deadline proposed and accepted, written by the page as the
        # agent's; a priority raised to "do it and tell me" done on its own,
        # told, and undone with one key; the levels set in Settings.
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header") != "" and p.call("header").startswith(dt.date.today().strftime("%A")))
        p.call("cursor", len(p.call("text")))
        p.call("type", "\n- [ ] write the essay")
        check(p.wait(lambda: "- [ ] write the essay" in p.note()), "a box to work on")
        poster_day = (dt.date.today() + dt.timedelta(days=20)).isoformat()
        (p.stub / "plan-reply.json").write_text(json.dumps({"proposals": [
            {"kind": "priority", "key_of": "write the essay", "priority": 2, "why": "due soonest"},
            {"kind": "steps", "key_of": "write the essay", "steps": ["outline it", "draft the intro"], "why": "a big box"},
            {"kind": "deadline", "title": "Poster", "date": poster_day, "project": "", "why": "the note says so"},
            {"kind": "project", "name": "Bikeability", "tag": "bikeability", "why": "the notes keep coming back to it"}],
            "questions": [], "knowledge": []}))
        p.call("setAutonomy", "priority", "do")
        settings_json = p.tmp / "config" / "longhand" / "settings.json"
        check(p.wait(lambda: settings_json.exists() and json.loads(settings_json.read_text()).get("autonomy") == {"priority": "do"}),
              "a level set in Settings is kept in settings.json")
        p.call("dash")
        p.call("plan", "true")
        def acts():
            return [(n, r) for n, r in enumerate(json.loads(p.call("dashRows"))) if r["kind"] in ("proposal", "told")]
        def essay_record():
            led = json.loads((p.state / "longhand" / "proposals.json").read_text())["items"]
            return [(x["id"], x["kind"], x.get("title"), x.get("date") or x.get("priority"), x["status"], x.get("auto"), x["at"][11:19])
                    for x in led if "essay" in (x.get("title") or "")]
        check(p.wait(lambda: {r.get("ask") for _, r in acts()} >= {"steps", "deadline", "priority", "project"}, timeout=15),
              f"four kinds arrive as rows ({[(r['kind'], r.get('ask')) for _, r in acts()]}; ledger: {essay_record()}; "
              f"line: {[l for l in p.note().splitlines() if 'write the essay' in l]}; "
              f"runner: {subprocess.run([str(p.runner), 'proposals'], capture_output=True, text=True, env=p.env).stdout[:600]!r}; "
              f"plan: {(p.state / 'longhand' / 'plan.json').read_text() if (p.state / 'longhand' / 'plan.json').exists() else ''!r}; "
              f"stub: {[f.name for f in p.stub.iterdir()]})")
        check(p.wait(lambda: re.search(r"- \[ \] write the essay ⏫", p.note())), "the priority, at do it and tell me, is set on its own")
        told = next(r for _, r in acts() if r.get("ask") == "priority")
        check(told["kind"] == "told" and told["say"].startswith("done: priority ▲ high"), f"…and told ({told['say']!r})")
        check(next(r for _, r in acts() if r.get("ask") == "steps")["say"] == "steps: outline it · draft the intro",
              "steps are proposed under their box")
        # The cursor on the deadline's row while the steps are accepted (by
        # mouse, say): the rows they add above must not move it.
        p.call("dashFocus", next(n for n, r in acts() if r.get("ask") == "deadline"))
        check(p.call("acceptRow", "proposal", "steps") == "true", "the steps accepted")
        check(p.wait(lambda: "  - [ ] outline it" in p.note()) and p.wait(lambda: p.call("focusedDashRow") == "proposal/deadline")
              and p.call("focusedDashRow") == "proposal/deadline",
              f"rows added above the cursor do not move it off its row ({p.call("focusedDashRow")})")
        check(p.wait(lambda: re.search(r"- \[ \] write the essay ⏫[^\n]*\n  - \[ \] outline it\n  - \[ \] draft the intro\n", p.note() + "\n")),
              f"accepting writes the steps under the box, one level in ({p.note()[-160:]!r})")
        check(p.wait(lambda: p.call("authorOf", p.line_of("- [ ] outline it")) == "agent"), "…as the agent's (◇)")
        p.wait(lambda: not any(r.get("ask") == "steps" for _, r in acts()))
        check(p.call("dashKeyOn", "proposal", "deadline", 0x20, 0) == "true", "Space accepts the deadline")
        check(p.wait(lambda: f"- [ ] Poster 📅 {poster_day}" in p.note()),
              f"accepting a deadline found in the writing writes its box (rows now: "
              f"{[(r['kind'], r.get('ask'), r.get('say')) for _, r in acts()]}; text has it: {'Poster' in p.call('text')}; "
              f"note tail: {p.note()[-160:]!r}; ledger: {[(x['kind'], x['status']) for x in json.loads(ledger_file.read_text())['items'][-4:]]})")
        check(p.wait(lambda: p.call("authorOf", p.line_of("Poster 📅")) == "agent"), "…the agent's too")
        p.wait(lambda: not any(r.get("ask") == "deadline" for _, r in acts()))
        made = p.vault / "agents" / "longhand" / "knowledge" / "projects" / "bikeability.md"
        check(next(r for _, r in acts() if r.get("ask") == "project")["say"] == "make it a project: Bikeability #bikeability"
              and not made.exists(), "a new project is proposed, and nothing made until it is accepted")
        check(p.call("acceptRow", "proposal", "project") == "true", "the project accepted")
        check(p.wait(lambda: made.exists()) and made.read_text() == "# Bikeability\n\n- Tag: `#bikeability`\n",
              "…makes it, by the runner")
        check(p.wait(lambda: any(x.startswith("bikeability|") for x in json.loads(p.call("projects")))), "…and the page lists it")
        made.unlink()
        check(p.call("dashKeyOn", "told", "priority", KEY_RETURN, 0) == "true"
              and json.loads(p.call("talk"))["item"].startswith("done: priority"),
              f"Enter on what it did on its own opens a conversation too ({json.loads(p.call('talk'))['item']!r})")
        p.call("talkKey", KEY_ESC, 0)
        check(p.call("dashKeyOn", "told", "priority", KEY_DELETE, 0) == "true", "Delete on what it did undoes it")
        check(p.wait(lambda: re.search(r"- \[ \] write the essay(?! ⏫)[^\n⏫]*\n  - \[ \] outline it", p.note())),
              f"…the priority comes off the line ({p.note()[-200:]!r})")
        check(p.wait(lambda: any(x["kind"] == "priority" and x["status"] == "undone"
                                 for x in json.loads(ledger_file.read_text())["items"])), "…recorded as undone")
        (p.stub / "plan-reply.json").unlink()
        p.call("dash")
        p.call("settings")
        KEY_M, KEY_RIGHT = 0x4d, 0x01000014
        p.call("settingsPick", "autonomy")
        check(p.call("settingsKey", KEY_RETURN, 0) == "true" and p.call("settingsView") == "autonomy", "Enter on what the agent may do opens it")
        check(p.wait(lambda: "priority=do" in p.call("autonomyKinds") and len(json.loads(p.call("autonomyKinds"))) == 11),
              f"…every kind with its level ({p.call('autonomyKinds')})")
        p.call("autonomyFocus", 0)
        p.call("autonomyKey", KEY_RIGHT, 0)
        check(p.wait(lambda: json.loads(settings_json.read_text())["autonomy"].get("do-date") == "do"),
              "→ raises the picked kind one level")
        last = json.loads(p.call("autonomyKinds")).index("done=ask")
        p.call("autonomyFocus", last)
        p.call("autonomyKey", KEY_RIGHT, 0)
        check(p.wait(lambda: json.loads(settings_json.read_text())["autonomy"].get("done") == "never"),
              "…a question only goes from ask me straight to never")
        p.call("autonomyKey", 0x01000000, 0)
        p.call("settingsKey", 0x01000000, 0)
        settings_json.write_text(json.dumps({k: v for k, v in json.loads(settings_json.read_text()).items() if k != "autonomy"}))

        # 12i'. the day conversation's @ and its cards (slice 3): `@` lists
        # the note's blocks and points at one; what the day proposes is
        # checked as the planner's are and shows as a card under the answer,
        # the same item as the dashboard's row: ↑ from the empty box onto
        # the cards, Enter does it, Del declines.
        if p.call("dashOpen") == "true":
            p.call("dash")
        (p.daily / f"{TODAY}.md").write_text(p.note().rstrip("\n") + "\n\n- [ ] read the ethics chapter\n")
        p.open_fresh()
        p.wait(lambda: "read the ethics chapter" in p.call("text"))
        p.call("agentDoor")
        p.wait(lambda: p.call("dayShown") == "true")
        p.call("dayType", "about @ethics")
        check(p.wait(lambda: json.loads(p.call("dayMention")) and "read the ethics chapter" in json.loads(p.call("dayMention"))[0]),
              f"@ in the day's box lists the note's blocks, narrowed as you type ({p.call('dayMention')})")
        check(p.call("dayKey", KEY_RETURN, 0) == "true" and p.call("dayBlockText").startswith("read the ethics chapter")
              and p.call("dayFieldText") == "about ", f"Enter points at it, and the @words leave the box ({p.call('dayFieldText')!r})")
        exam_day = (dt.date.today() + dt.timedelta(days=9)).isoformat()
        (p.stub / "day-reply.json").write_text(json.dumps([
            {"kind": "priority", "key_of": "read the ethics chapter", "priority": 1, "why": "the exam is close"},
            {"kind": "deadline", "title": "Ethics exam", "date": exam_day, "project": "", "source": "the note", "why": "said so"},
            {"kind": "do-date", "key": "no such box", "date": exam_day, "why": "made up"}]))
        p.call("dayType", "about PROPOSE what to do with it")
        p.call("dayKey", KEY_RETURN, 0)
        check(p.wait(lambda: json.loads(p.call("dayCards")) == [{"kind": "priority", "state": "open"}, {"kind": "deadline", "state": "open"}], timeout=15),
              f"what it proposes, checked, shows as cards under the answer ({p.call('dayCards')})")
        (p.stub / "day-reply.json").unlink()
        check(p.call("dayKey", 0x01000013, 0) == "true" and p.call("dayCardFocus") == "1", "↑ from the empty box: onto the last card")
        check(p.call("dayKey", 0x01000007, 0) == "true"
              and p.wait(lambda: [c["state"] for c in json.loads(p.call("dayCards"))] == ["open", "declined"]),
              f"Del declines it ({p.call('dayCards')})")
        check(p.wait(lambda: any(x["kind"] == "deadline" and x.get("from") == "day" and x["status"] == "declined"
                                 for x in json.loads(ledger_file.read_text())["items"])), "…in the one ledger")
        check(p.call("dayCardFocus") == "0" and p.call("dayKey", KEY_RETURN, 0) == "true"
              and p.wait(lambda: re.search(r"- \[ \] read the ethics chapter 🔼", p.note())),
              f"Enter does what the card says, written by the page ({p.note()[-120:]!r})")
        check(p.wait(lambda: [c["state"] for c in json.loads(p.call("dayCards"))] == ["accepted", "declined"])
              and p.call("dayCardFocus") == "-1", f"…the cards stay, faint, saying how; the keys back in the box ({p.call('dayCards')})")
        # Helpful or not (slice 5): Alt+= on the last answer, kept on its turn.
        day_state = p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json"
        check(p.call("dayKey", 0x3d, 0x08000000) == "true"
              and p.wait(lambda: (json.loads(day_state.read_text())["day"]["turns"][-1].get("rating") or {}).get("value") == "up"),
              "Alt+= says the day's last answer was helpful, kept on its turn")
        p.call("dayKey", 0x3d, 0x08000000)
        check(p.wait(lambda: "rating" not in json.loads(day_state.read_text())["day"]["turns"][-1]), "…and again takes it back")
        # Many at once (2026-12-02: "bring all of the ÖH tasks … for
        # today"): a card each, and one key for all of the answer's — boxes
        # with no date or priority, which a plan never gives a day.
        (p.daily / f"{TODAY}.md").write_text(p.note().rstrip("\n") + "\n- [ ] union stall 1\n- [ ] union stall 2\n- [ ] union stall 3\n")
        p.open_fresh()
        p.wait(lambda: "union stall 3" in p.call("text"))
        if p.call("dayShown") != "true":
            p.call("agentDoor")
        p.wait(lambda: p.call("dayShown") == "true")
        (p.stub / "day-reply.json").write_text(json.dumps([
            {"kind": "do-date", "key_of": f"union stall {i}", "date": TODAY_ISO, "why": "asked for today"} for i in (1, 2, 3)]))
        p.call("dayType", "PROPOSE the union stalls for today")
        p.call("dayKey", KEY_RETURN, 0)
        check(p.wait(lambda: json.loads(p.call("dayOpenCardKinds")) == ["do-date"] * 3, timeout=15),
              f"asked for three boxes at once, three cards, though none of them has a date or a priority ({p.call('dayCards')})")
        (p.stub / "day-reply.json").unlink()
        # On the board beside the chat (2026-12-02): what the cards would
        # do, shown before it is done, where it would stand; what has no
        # day, a tab until asked for.
        if p.call("dashOpen") != "true":
            p.call("dash")
        p.call("setOrder", "board")
        p.call("dayFieldFocus")
        board = lambda: json.loads(p.call("boardDrawn"))  # noqa: E731
        stalls_today = lambda: [x for x in board()["days"][0] if "union stall" in x]  # noqa: E731
        check(p.wait(lambda: board()["tab"] and not board()["rail"] and board()["named"] == 3),
              f"beside the chat, what has no day is a tab, saying three of it are in the chat ({board()})")
        check(p.call("dayKey", 0x01000013, 0) == "true"
              and p.wait(lambda: stalls_today() == ["~on union stall 1", "~on union stall 2", "~lit union stall 3"]),
              f"the keys on a card: each box of its answer stands dashed in Today, in the order written, its own lit ({stalls_today()})")
        p.call("dayKey", 0x55, 0)
        check(p.wait(lambda: board()["rail"] and [x for x in board()["railItems"] if "union stall" in x] == [f"union stall {i}" for i in (1, 2, 3)])
              and json.loads((p.state / "longhand" / "page.json").read_text()).get("railBeside") is True,
              f"U on a card shows what has no day beside the chat, and it is kept ({board()['railItems']})")
        # 2026-12-02: the cards ran their border under the scroll bars,
        # the rail's and the chat's. Whatever fills a list leaves the bar
        # its room (harness barOverlaps: every bar showing, all it covers).
        over = json.loads(p.call("barOverlaps"))
        check(over["bars"] and not over["over"],
              f"nothing is drawn under a scroll bar, on the board or in the chat ({over})")
        check(all(board()["asks"].get(f"union stall {i}") == ["do today"] for i in (1, 2, 3))
              and not any(x == "do today" for x in board()["railItems"]),
              f"what the agent proposes about a box is a line in the box's card, not a card of its own ({board()['asks']})")
        stall1 = next(i for i, r in enumerate(json.loads(p.call("dashRows"))) if r.get("text") == "union stall 1")
        p.call("dashFocus", stall1)
        p.call("dashKey", 0x01000015, 0)       # ↓
        check(p.wait(lambda: p.call("focusedDashRow") == "proposal/do-date"),
              f"↓ from the box: its line, where Space accepts and Del declines ({p.call('focusedDashRow')})")
        p.call("dayFieldFocus")
        p.call("dayKey", 0x55, 0)
        check(p.wait(lambda: board()["tab"] and not board()["rail"]), "…U again folds it to its tab")
        stalls = lambda: len(re.findall(r"- \[ \] union stall \d ⏳ " + TODAY_ISO, p.note()))  # noqa: E731
        check(p.call("dayKey", 0x01000013, 0) == "true" and p.call("dayKey", KEY_RETURN, 0x02000000) == "true"
              and p.wait(lambda: stalls() == 3, timeout=10),
              f"Shift+Enter on one of them accepts all three: each line has its day, written by the page ({p.note()[-200:]!r})")
        check(p.wait(lambda: stalls_today() == ["union stall 1", "union stall 2", "union stall 3"]),
              f"…and on the board they are where the copies stood, nothing moved ({stalls_today()})")
        p.call("setOrder", "week")
        p.call("dash")
        p.call("dayFieldFocus")
        check(p.wait(lambda: [c["state"] for c in json.loads(p.call("dayCards"))][-3:] == ["accepted"] * 3
                     and json.loads(p.call("dayOpenCardKinds")) == [])
              and p.wait(lambda: sum(1 for x in json.loads(ledger_file.read_text())["items"]
                                     if x["kind"] == "do-date" and x.get("from") == "day" and x["status"] == "accepted") >= 3),
              f"…the cards say so, and the one ledger ({p.call('dayCards')})")
        check(p.call("dayKey", 0x5a, 0x04000000) == "true" and p.wait(lambda: stalls() == 0, timeout=10),
              f"Ctrl+Z takes all three back, as they came ({p.note()[-200:]!r})")
        # What one message can do from anywhere (slice 4 of "One
        # conversation"): a task asked for, a card that writes it into
        # today's note under its course; a box ticked because the student
        # asked, done at once and told, one key undoing it; something opened.
        (p.stub / "day-reply.json").write_text(json.dumps([
            {"kind": "task", "title": "email the dean about the exam", "project": "", "why": "asked"},
            {"kind": "done", "key_of": "read the ethics chapter", "asked": True, "why": "asked"}]))
        p.call("dayType", "add a task and PROPOSE ticking the chapter")
        p.call("dayKey", KEY_RETURN, 0)
        check(p.wait(lambda: re.search(r"- \[x\] read the ethics chapter", p.note()), timeout=15),
              f"a box ticked because the student asked is ticked at once, by the page ({p.note()[-160:]!r})")
        check(p.wait(lambda: sorted(json.loads(p.call("dayOpenCardKinds"))) == ["done", "task"], timeout=8),
              f"…shown as a card to let stand or undo, beside the new task's ({p.call('dayCards')})")
        (p.stub / "day-reply.json").unlink()
        idx = json.loads(p.call("dayOpenCardKinds")).index("task")
        p.call("dayCardAt", idx)
        check(p.call("dayKey", KEY_RETURN, 0) == "true" and p.wait(lambda: "- [ ] email the dean about the exam" in p.note()),
              f"Enter on the task's card writes it into today's note ({p.note()[-160:]!r})")
        idx = json.loads(p.call("dayOpenCardKinds")).index("done")
        p.call("dayCardAt", idx)
        check(p.call("dayKey", 0x01000007, 0) == "true" and p.wait(lambda: re.search(r"- \[ \] read the ethics chapter", p.note())),
              f"Del on the tick undoes it: the box open again ({p.note()[-160:]!r})")
        (p.stub / "day-open.json").write_text(json.dumps([{"day": str(dt.date.today() - dt.timedelta(days=1))}]))
        p.call("dayType", "open yesterday")
        p.call("dayKey", KEY_RETURN, 0)
        yday = (dt.date.today() - dt.timedelta(days=1)).strftime("%Y.%m.%d")
        check(p.wait(lambda: p.call("noteDate") == yday, timeout=15), f"what it opens is opened when the answer arrives ({p.call('noteDate')})")
        (p.stub / "day-open.json").unlink()
        p.call("openDay", TODAY)
        p.call("dayKey", 0x01000000, 0)

        # 12b. the keys sheet: every key the page answers to, listed; one
        # moved through the sheet, kept in keys.json, and working in the note
        # (onto Ctrl+Shift+K, free since Ctrl+K became the link, 2026-10-28)
        KEY_B, KEY_K = 0x42, 0x4b
        keysjson = p.tmp / "config" / "longhand" / "keys.json"

        def keys_of(i):
            return json.loads(p.call("keysOf", i))

        def kshow(s):
            return s.replace("Ctrl+", "Cmd+").replace("Alt+", "Opt+") if sys.platform == "darwin" else s

        p.call("keys")
        check(p.call("keysOpen") == "true", "the keys sheet opens")
        over = json.loads(p.call("barOverlaps"))
        check("KeysSheet" in over["bars"] and not over["over"], f"…its rows clear of its scroll bar ({over})")
        check(keys_of("bold") == [kshow("Ctrl+B")] and keys_of("dashPriority") == ["p"], "…listing every key, bold on Ctrl+B")
        p.call("keysFind", "bold")
        p.call("keysKey", KEY_RETURN, 0)
        p.call("keysKey", KEY_K, CTRL | SHIFT)
        check(keys_of("bold") == [kshow("Ctrl+Shift+K")], "Enter, then a key: bold moves to it")
        check(p.wait(lambda: keysjson.exists() and json.loads(keysjson.read_text()) == {"bold": ["Ctrl+Shift+K"]}),
              "…and keys.json keeps only that")
        p.call("keysFind", "italic")
        p.call("keysKey", KEY_RETURN, 0)
        p.call("keysKey", KEY_K, 0)
        check("would be typed" in p.call("keysNote"), f"a letter alone is refused where you write ({p.call('keysNote')})")
        p.call("keysKey", KEY_K, CTRL | SHIFT)
        check("again" in p.call("keysNote") and keys_of("bold") == [kshow("Ctrl+Shift+K")], "a key bold has: asked first, not taken")
        p.call("keysKey", KEY_K, CTRL | SHIFT)
        check(keys_of("italic") == [kshow("Ctrl+Shift+K")] and keys_of("bold") == [], "…and taken on the second press")
        check(p.call("tip", "italic") == f"does   {kshow('Ctrl+Shift+K')}" and p.call("tip", "bold") == f"does   no key ({kshow('Ctrl+/')} gives it one)",
              f"a hover's hint names the moved key, or says there is none ({p.call('tip', 'bold')!r})")
        p.call("keysFind", "bold")
        p.call("keysKey", KEY_DELETE, 0)
        check(keys_of("bold") == [kshow("Ctrl+B")], "Del gives bold its own key back")
        check(p.wait(lambda: json.loads(keysjson.read_text()) == {"italic": ["Ctrl+Shift+K"]}), "…and the file follows")
        # Shift+Del clears a key to none; Ctrl+Z undoes it right back.
        p.call("keysKey", KEY_DELETE, SHIFT)
        check(keys_of("bold") == [], "Shift+Del clears a key to none")
        p.call("keysKey", KEY_Z, CTRL)
        check(keys_of("bold") == [kshow("Ctrl+B")], "Ctrl+Z undoes the last key change")
        # Del with the cursor inside the filter box edits the filter instead of resetting the row.
        p.call("keysFieldSet", "italic", 2)
        check(p.call("keysKey", KEY_DELETE, 0) == "false" and keys_of("italic") == [kshow("Ctrl+Shift+K")],
              "Del mid-filter leaves the row alone so the filter can forward-delete")
        p.call("keysFieldSet", "italic", 6)
        check(p.call("keysKey", KEY_DELETE, 0) == "true" and keys_of("italic") == [kshow("Ctrl+I")],
              "…at the filter's end, Del resets the row")
        # Clear filter, test PgDn / End / Home and mouse click-to-select + fixed stops listening.
        p.call("keysFieldSet", "", 0)
        p.call("keysKey", 0x01000017, 0)   # PgDn
        mid = json.loads(p.call("keysFocus"))
        p.call("keysKey", 0x01000011, 0)   # End
        end_row = json.loads(p.call("keysFocus"))
        p.call("keysKey", 0x01000010, 0)   # Home
        top_row = json.loads(p.call("keysFocus"))
        check(mid["id"] != top_row["id"] and end_row["id"] != top_row["id"], "PgDn, End and Home move through the list")
        all_rows = json.loads(p.call("keyRows"))
        second_act = next(i for i, r in enumerate(all_rows) if r["kind"] == "action" and r["id"] != top_row["id"])
        fixed_idx = next(i for i, r in enumerate(all_rows) if r["kind"] == "fixed")
        p.call("keysClick", second_act, "false")
        check(p.call("keysListening") == "false" and json.loads(p.call("keysFocus"))["id"] == all_rows[second_act]["id"],
              "clicking an unselected row selects it without listening yet")
        p.call("keysClick", second_act, "false")
        check(p.call("keysListening") == "true", "…clicking the selected row again waits for the new key")
        p.call("keysClick", fixed_idx, "false")
        check(p.call("keysListening") == "false" and "text field" in p.call("keysNote"),
              "…clicking a fixed row stops waiting and explains why it stays")
        p.call("keysKey", KEY_ESC, 0)
        check(p.call("keysOpen") == "false", "Esc closes the sheet when the filter is clear")

        # Edited by hand, read again; the moved key works in the note;
        # deleting or breaking keys.json is handled live.
        keysjson.write_text(json.dumps({"bold": ["ctrl+shift+k"]}))
        check(p.wait(lambda: keys_of("bold") == [kshow("Ctrl+Shift+K")]), "keys.json edited by hand is read again")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "a word here\n")
        p.open_fresh()
        p.wait(lambda: "a word here" in p.call("text"))
        p.call("cursor", p.call("text").index("word") + 1)
        check(p.call("pageKey", KEY_B, CTRL) == "false", "Ctrl+B is nothing once bold has moved")
        check(p.call("pageKey", KEY_K, CTRL | SHIFT) == "true", "…and Ctrl+Shift+K is bold")
        check(p.call("tip", "ask") == f"does   {kshow('Ctrl+Enter')}" and p.call("tip", "bold") == f"does   {kshow('Ctrl+Shift+K')}", "…and the hints say so")
        check(p.wait(lambda: "a **word** here" in p.call("text")), f"…on the word ({p.call('text')!r})")
        keysjson.unlink()
        check(p.wait(lambda: keys_of("bold") == [kshow("Ctrl+B")]), "deleting keys.json restores every key live")
        keysjson.write_text("{broken json")
        p.call("keys")
        check(p.wait(lambda: "could not be read" in p.call("keysNote")), "a broken keys.json says so in the sheet")
        p.call("keys")
        keysjson.write_text("{}\n")
        check(p.wait(lambda: keys_of("bold") == [kshow("Ctrl+B")]), "an empty keys.json is every key its own")

        # 12b. The panes (docs/navigation.md): the digits are the sidebar,
        # the middle and the agent's pane, from any box; a pane's number goes
        # there, opening it, and in it switches what the pane shows; Ctrl+\
        # and Ctrl+| open and close the side panes; Esc closes what it is
        # in. The window never has the keyboard, but the page's own focus is
        # real in it, so where the keys land (`here`) is checked; the frame
        # and the pointer are not.
        KEY_1, KEY_2, KEY_3, KEY_BS, KEY_BAR = 0x31, 0x32, 0x33, 0x5c, 0x7c
        def panes():
            return json.loads(p.call("panes"))
        p.call("closePanes")
        check(panes()["panes"] == ["center"] and panes()["center"] == "note", f"the note alone ({panes()})")
        # At 701 px (narrow window), side panes are mutually exclusive so the
        # note stays readable: opening one closes the opposite.
        check(p.call("pageKey", KEY_1, CTRL) == "true" and panes()["panes"] == ["left", "center"] and panes()["here"] == "left",
              f"Ctrl+1 opens the sidebar, the keys in it ({panes()})")
        check(p.call("pageKey", KEY_3, CTRL) == "true" and panes()["panes"] == ["center", "right"] and panes()["here"] == "right",
              f"on a narrow window, Ctrl+3 closes the sidebar so the note stays readable ({panes()})")
        check(p.call("pageKey", KEY_1, CTRL) == "true" and panes()["panes"] == ["left", "center"] and panes()["here"] == "left",
              f"…and Ctrl+1 closes the agent's pane ({panes()})")
        p.call("closePanes")
        # Wide enough for both side panes beside a >= 420 px note:
        p.resize(1150, 850)
        p.call("closePanes")
        # Settings → Theme on a wide window (2026-12-01): beside the list,
        # a note in the theme the list is on, in the page's own colours.
        if p.call("themesHere") == "true" or int(p.call("themesListed")) > 1:
            p.call("settings")
            p.call("settingsPick", "theme")
            p.call("settingsKey", KEY_RETURN, 0)
            p.call("themeKey", KEY_DOWN, 0)
            sm = json.loads(p.call("themeSample"))
            check(sm["shown"] and sm["paper"] == sm["page"] and sm["dark"] == sm["shownDark"],
                  f"Settings → Theme on a wide window: a note beside the list, in the theme it is on ({sm})")
            p.call("themeKey", 0x01000000, 0)
            p.call("settings")
            check(p.wait(lambda: p.call("settingsOpen") == "false"), "…and Esc, then Settings closed again")
            p.call("closePanes")
        check(p.call("pageKey", KEY_1, CTRL) == "true" and panes()["panes"] == ["left", "center"] and panes()["here"] == "left",
              f"Ctrl+1 opens the sidebar on a wide window ({panes()})")
        # Ctrl+1 in the sidebar closes it, and Ctrl+Alt+1 is its other space
        # (2026-12-05: Ctrl+1 switched the spaces until then).
        CTRL_ALT = CTRL | 0x08000000
        space = json.loads(p.call("files"))["space"]
        check(p.call("sideKey", KEY_1, CTRL_ALT) == "true" and json.loads(p.call("files"))["space"] != space and panes()["panes"] == ["left", "center"],
              f"…Ctrl+Alt+1 in it: the other space, nothing closed ({p.call('files')[:60]})")
        p.call("sideKey", KEY_1, CTRL_ALT)
        check(json.loads(p.call("files"))["space"] == space, "…and again, back")
        check(p.call("sideKey", KEY_1, CTRL) == "true" and panes()["panes"] == ["center"] and panes()["here"] == "center",
              f"…Ctrl+1 in it closes it, the keys back in the middle ({panes()})")
        check(p.call("pageKey", KEY_1, CTRL) == "true" and panes()["panes"] == ["left", "center"] and panes()["here"] == "left",
              f"…and Ctrl+1 opens it again ({panes()})")
        check(p.call("pageKey", KEY_3, CTRL) == "true" and panes()["panes"] == ["left", "center", "right"] and panes()["right"] == "day"
              and panes()["here"] == "right", f"Ctrl+3 opens the agent's pane, on the day, the keys in it ({panes()})")
        def against():
            sd = json.loads(p.call("sides"))
            return sd["left"] is not None and sd["right"] is not None \
                and sd["left"] == sd["edge"] and sd["rightEnd"] == sd["width"] - sd["edge"] \
                and sd["x"] >= sd["leftEnd"] + sd["gap"] and sd["x"] + sd["w"] + sd["gap"] <= sd["right"]
        check(p.wait(against, 2), f"both panes stand against the window's edges, the note between them ({p.call('sides')})")
        check(p.call("pageKey", KEY_2, CTRL) == "true" and panes()["here"] == "center" and panes()["center"] == "note",
              f"Ctrl+2 from the agent's pane: the keys to the middle, nothing flipped ({panes()})")
        check(p.call("pageKey", KEY_2, CTRL) == "true" and panes()["center"] == "dash" and panes()["right"] == "day",
              f"…and again in the middle: the dashboard, the day beside it ({panes()})")
        check(p.call("dashKey", KEY_ESC, 0) == "true" and panes()["center"] == "note" and panes()["right"] == "day",
              f"Esc on the dashboard: the note, the day still beside it ({panes()})")
        check(p.call("pageKey", KEY_3, CTRL) == "true" and panes()["here"] == "right", f"Ctrl+3 from the note: the keys to the day ({panes()})")
        check(p.call("dayKey", 0x48, CTRL) == "true" and panes()["here"] == "center" and panes()["center"] == "note"
              and panes()["right"] == "day", f"Ctrl+H from the agent's pane: home, today's note with the keys, the pane left open ({panes()})")
        check(p.call("pageKey", KEY_BS, CTRL) == "true" and panes()["panes"] == ["center", "right"] and panes()["here"] == "center",
              f"Ctrl+\\ with the keys in the middle closes the sidebar ({panes()})")
        check(p.call("pageKey", KEY_BAR, CTRL) == "true" and panes()["panes"] == ["center"],
              f"Ctrl+| closes the agent's pane, wherever the keys are ({panes()})")
        check(p.call("pageKey", KEY_BAR, CTRL) == "true" and panes()["right"] == "day" and panes()["here"] == "right",
              f"…and opens it again, on the day ({panes()})")
        check(p.call("pageKey", KEY_BS, CTRL) == "true" and panes()["panes"] == ["left", "center", "right"] and panes()["here"] == "left",
              f"Ctrl+\\ opens the sidebar, the keys in it ({panes()})")
        p.call("pageKey", KEY_3, CTRL)
        check(p.call("dayKey", KEY_ESC, 0) == "true" and panes()["panes"] == ["left", "center"],
              f"Esc in the day's chat closes the pane ({panes()})")
        # Ctrl+Alt+2: the dashboard from anywhere, in one press; it only
        # shows, so pressed on it it stays; it is a step back can undo.
        ALT2 = CTRL | 0x08000000
        p.call("pageKey", KEY_1, CTRL)
        check(panes()["here"] == "left" and panes()["center"] == "note", f"the keys in the sidebar, the note in the middle ({panes()})")
        check(p.call("sideKey", KEY_2, ALT2) == "true" and panes()["center"] == "dash" and panes()["here"] == "center",
              f"Ctrl+Alt+2 from the sidebar: the dashboard in one press, the keys on it ({panes()})")
        check(p.call("dashKey", KEY_2, ALT2) == "true" and panes()["center"] == "dash",
              f"…pressed on it, it stays ({panes()})")
        p.call("pageKey", KEY_1, CTRL)
        check(p.call("sideKey", KEY_2, ALT2) == "true" and panes()["center"] == "dash" and panes()["here"] == "center",
              f"…from the sidebar with the dashboard up: the keys to it, nothing flipped ({panes()})")
        p.call("dashKey", 0x2f, CTRL)
        check(panes()["center"] == "keys", f"the keys sheet over the dashboard ({panes()})")
        check(json.loads(p.call("keysFocus"))["group"] == "dash", "…opening from the dashboard lands on the dashboard's keys")
        check(p.call("keysKey", KEY_2, ALT2) == "true" and panes()["center"] == "dash" and p.call("keysOpen") == "false",
              f"…Ctrl+Alt+2 closes it, the dashboard back ({panes()})")
        check(p.call("dashKey", 0x5b, CTRL) == "true" and panes()["center"] == "note",
              f"Ctrl+[ after it: the note, one step back ({panes()})")
        p.call("pageKey", 0x2f, CTRL)
        check(p.call("keysKey", KEY_2, ALT2) == "true" and panes()["center"] == "dash" and p.call("keysOpen") == "false",
              f"Ctrl+Alt+2 from the keys over the note: the dashboard ({panes()})")
        p.call("dashKey", KEY_ESC, 0)
        # Off on Windows unless told otherwise (2026-11-25): it shows the
        # pointer while the keys move, so a warp looked like a jump.
        want_pointer = "off" if (os.name == "nt" or sys.platform == "darwin") else "panes"
        check(panes()["pointer"] == want_pointer, f"the pointer follows pane changes unless told otherwise ({want_pointer} here)")
        p.call("closePanes")

        # 12c. Hyprland's six: listed as Hyprland's until the page is let
        # keep them (Enter twice on the row that offers), then moved like
        # the rest — into hypr/longhand.lua, never a line the student wrote —
        # with Hyprland in a submap of the sheet's own while it waits.
        META, ALT, KEY_F, KEY_L, KEY_N = 0x10000000, 0x08000000, 0x46, 0x4c, 0x4e
        calls = p.hypr / "calls"
        ours = p.hypr / "longhand.lua"

        def hk():
            return json.loads(p.call("hyprKeys"))

        def hrow(i):
            return next(a for a in hk()["actions"] if a["id"] == i)["keys"]

        def last_call():
            return calls.read_text().splitlines()[-1]

        p.call("keys")
        check(p.wait(lambda: hrow("pomoToggle") == ["Alt+Super+P"]), "the sheet reads Hyprland's key for the timer")
        rows = json.loads(p.call("keyRows"))
        check(any(r["kind"] == "offer" for r in rows) and next(r for r in rows if r["id"] == "hypr:pomoToggle")["kind"] == "fixed",
              "…listed as Hyprland's, under a row that offers to keep them")
        p.call("keysFind", "pomo toggle")
        p.call("keysKey", KEY_RETURN, 0)
        check("Enter again" in p.call("keysNote") and not ours.exists(), "Enter on it says what it will write, and writes nothing")
        p.call("keysKey", KEY_ESC, 0)
        check(p.call("keysOpen") == "true" and p.call("keysNote") == "" and not ours.exists(),
              "Esc cancels the adopt prompt without closing the sheet")
        p.call("keysKey", KEY_RETURN, 0)
        p.call("keysKey", KEY_RETURN, 0)
        # The adopt waits behind the sheet's read of the keys (hyprQueue),
        # and writes, backs up and reloads: with three suites at once here
        # the two took 13 s (2026-11-25). Waited for longer.
        check(p.wait(lambda: hk()["owned"], 10), "…Enter again: the page keeps them")
        b = (p.hypr / "bindings.lua").read_text()
        check(b.count("hypr.longhand") == 1 and '-- o.bind("SUPER + ALT + P", "Pomo toggle"' in b and b.startswith('o.bind("SUPER + SHIFT + T"'),
              "…bindings.lua loads longhand.lua, the six commented out, the student's own line kept")
        check([x.read_text() for x in p.hypr.glob("bindings.lua.bak.*")] == [BINDINGS], "…after a backup of it as it was")
        p.call("keysFind", "pomo toggle")
        check(json.loads(p.call("keyRows"))[1]["kind"] == "hypr", "the timer's row moves now")
        p.call("keysKey", KEY_RETURN, 0)
        check(p.call("keysListening") == "true" and p.wait(lambda: 'hl.dsp.submap("longhand-keys"))' in last_call()),
              "Enter: Hyprland goes into the sheet's submap while it waits")
        p.call("keysKey", KEY_K, ALT)
        check(p.wait(lambda: "Super" in p.call("keysNote")) and p.call("keysListening") == "true",
              f"a key without Super is refused, still waiting ({p.call('keysNote')})")
        p.call("keysKey", KEY_K, ALT | META)
        check(p.wait(lambda: hrow("pomoToggle") == ["Alt+Super+K"]), "Super+Alt+K: the timer moves to it")
        check('o.bind("SUPER + ALT + K", "Pomo toggle", "pomo toggle")' in ours.read_text() and "reload config-only" in calls.read_text(),
              "…written into longhand.lua, and Hyprland reloaded")
        # (Not the very last call: the pointer following the keys asks
        # Hyprland too, docs/navigation.md.)
        def left_submap():
            ls = calls.read_text().splitlines()
            enter = max((n for n, l in enumerate(ls) if 'hl.dsp.submap("longhand-keys"))' in l), default=-1)
            return any(l.startswith("eval if hl.get_current_submap()") for l in ls[enter + 1:])
        check(p.wait(lambda: p.call("keysListening") == "false" and left_submap()),
              "…and out of the submap")
        p.call("keysKey", KEY_RETURN, 0)
        p.call("keysKey", KEY_F, ALT | META)
        check(p.wait(lambda: "Full width" in p.call("keysNote")) and hrow("pomoToggle") == ["Alt+Super+K"],
              "Super+Alt+F, Hyprland's Full width: asked first, not taken")
        p.call("keysKey", KEY_F, ALT | META)
        check(p.wait(lambda: hrow("pomoToggle") == ["Alt+Super+F"]), "…and taken on the second press")
        check('hl.unbind("SUPER + ALT + F")  -- was: Full width' in ours.read_text(), "…unbound in longhand.lua, saying what it was")
        p.call("keysKey", KEY_DELETE, 0)
        check(p.wait(lambda: hrow("pomoToggle") == ["Alt+Super+P"]), "Del gives the timer its own key back")
        check("hl.unbind" not in ours.read_text(), "…and Full width its own")
        # Intra-group conflict: taking another of the six asks first, then Ctrl+Z restores both.
        p.call("keysKey", KEY_RETURN, 0)
        p.call("keysKey", KEY_N, ALT | META)
        check("again" in p.call("keysNote") and hrow("pomoSkip") == ["Alt+Super+N"] and hrow("pomoToggle") == ["Alt+Super+P"],
              "Super+Alt+N, Pomo skip's key: asked first, not stolen silently")
        p.call("keysKey", KEY_N, ALT | META)
        check(p.wait(lambda: hrow("pomoToggle") == ["Alt+Super+N"] and hrow("pomoSkip") == []),
              "…and moved on the second press")
        p.call("keysKey", KEY_Z, CTRL)
        check(p.wait(lambda: hrow("pomoToggle") == ["Alt+Super+P"] and hrow("pomoSkip") == ["Alt+Super+N"], 6),
              "Ctrl+Z undoes a Hyprland key move, restoring both actions")
        (p.hypr / "break").write_text("SUPER + ALT + L")
        before = ours.read_text()
        p.call("keysKey", KEY_RETURN, 0)
        p.call("keysKey", KEY_L, ALT | META)
        check(p.wait(lambda: "refused" in p.call("keysNote")) and ours.read_text() == before and hrow("pomoToggle") == ["Alt+Super+P"],
              "a key Hyprland refuses: the file is put back, and the sheet says so")
        p.call("keysKey", KEY_ESC, 0)
        # Not the very last call, as above: the pointer asks Hyprland too.
        check(p.wait(lambda: p.call("keysListening") == "false" and left_submap()),
              "Esc stops waiting and leaves the submap")
        (p.hypr / "break").unlink()
        p.call("keysKey", KEY_ESC, 0)
        p.call("keysKey", KEY_ESC, 0)

        # 12d. days by key: the day before or after that has a note, and
        # today from anywhere, the dashboard included
        ALT, KEY_H, KEY_PGUP, KEY_LBRACKET, KEY_RBRACKET = 0x08000000, 0x48, 0x01000016, 0x5b, 0x5d
        p.call("closeAll")
        for old in p.daily.glob("*.md"):
            old.unlink()
        before = (dt.date.today() - dt.timedelta(days=3)).strftime("%Y.%m.%d")
        (p.daily / f"{before}.md").write_text(header(before) + "three days ago\n")
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "today's words\n")
        p.open_fresh()
        p.wait(lambda: "today's words" in p.call("text"))
        ALT_ = 0x08000000
        p.call("pageKey", KEY_LBRACKET, ALT_)
        check(p.wait(lambda: "three days ago" in p.call("text")), "Alt+[: the day before that has a note, days without one skipped")
        p.call("pageKey", KEY_PGUP, CTRL)
        check(p.wait(lambda: "no note before" in p.call("hint")), f"…and at the first note Ctrl+PgUp says so ({p.call('hint')!r})")
        p.call("pageKey", KEY_RBRACKET, ALT_)
        check(p.wait(lambda: "today's words" in p.call("text")), "Alt+]: the next one")
        p.call("pageKey", KEY_LBRACKET, ALT_)
        p.wait(lambda: "three days ago" in p.call("text"))
        p.call("dash")
        p.call("dashKey", KEY_H, CTRL)
        check(p.wait(lambda: "today's words" in p.call("text") and p.call("dashOpen") == "false"),
              "Ctrl+H from the dashboard: today's note, the dashboard closed")

        # A bound line moved with Alt+Up keeps its deadline; nothing asks.
        p.call("cursorEnd")
        p.call("enter")
        p.call("type", "- [ ] essay due fri 17:00")
        p.call("cursor", 1)
        p.wait(lambda: "essay 📅 " in p.note())
        def essay_line():
            return next(i for i, l in enumerate(p.call("text").split("\n")) if "essay" in l)
        was = essay_line()
        p.call("cursor", p.call("text").index("essay") + 1)
        p.call("moveLines", -1)
        check(p.wait(lambda: essay_line() == was - 1), f"Alt+Up moves the line up one ({p.call('text')!r})")
        check(p.call("ask") == "null" and "^d" in next(l for l in p.call("text").split("\n") if "essay" in l),
              "…with its deadline anchor, and nothing asked")

        # 12e. in the window, nothing is drawn on anything else: the sidebar
        # beside the note, the dashboard and the keys sheet; the margin never
        # over the dashboard
        def overlaps():
            sf = json.loads(p.call("surfaces"))
            names = sorted(sf)
            bad = [(a, b) for i, a in enumerate(names) for b in names[i + 1:]
                   if sf[a]["x"] < sf[b]["x"] + sf[b]["w"] and sf[b]["x"] < sf[a]["x"] + sf[a]["w"]]
            return sf, bad

        p.open_fresh()
        p.call("sidebar")
        for what, on, off in (("the note", None, None), ("the dashboard", "dash", "dash"), ("the keys sheet", "keys", "keys")):
            if on:
                p.call(on)
            time.sleep(0.3)
            sf, bad = overlaps()
            check("sidebar" in sf and not bad, f"the sidebar beside {what}, nothing over it ({sf})")
            if off:
                p.call(off)
        p.call("marginOpen", "true")
        p.call("dash")
        time.sleep(0.3)
        sf, bad = overlaps()
        check("margin" not in sf and not bad, f"a margin left open does not sit on the dashboard ({sf})")
        p.call("dash")
        p.call("marginOpen", "false")
        p.call("sidebar")

        # 14. the window's own, the shape the student uses most (2026-10-25):
        # Esc in the note leaves it open; Alt+←/→ walk the open panes and
        # stop at the edges; a sheet opened from a pane gives the keys back
        # to that pane when it closes (openedFrom, docs/navigation.md).
        ALT, KEY_LEFT, KEY_RIGHT_A, KEY_SLASH, KEY_F11 = 0x08000000, 0x01000012, 0x01000014, 0x2f, 0x0100003a
        def shape():
            return json.loads(p.call("state"))
        p.open_fresh()
        p.call("closePanes")
        check(p.call("pageKey", KEY_ESC, 0) == "true" and shape()["window"] and not shape()["overlay"],
              f"Esc in the note leaves the window open ({shape()})")
        p.call("pageKey", KEY_1, CTRL)
        p.call("pageKey", KEY_3, CTRL)
        check(panes()["panes"] == ["left", "center", "right"] and panes()["here"] == "right", f"three panes, the keys on the right ({panes()})")
        p.call("pageKey", KEY_LEFT, ALT)
        check(panes()["here"] == "center", f"Alt+←: the middle ({panes()})")
        p.call("pageKey", KEY_LEFT, ALT)
        check(panes()["here"] == "left", f"…Alt+← again: the sidebar ({panes()})")
        p.call("pageKey", KEY_LEFT, ALT)
        check(panes()["here"] == "left" and panes()["panes"] == ["left", "center", "right"],
              f"…and at the edge nothing opens or closes ({panes()})")
        p.call("pageKey", KEY_RIGHT_A, ALT)
        p.call("pageKey", KEY_RIGHT_A, ALT)
        check(panes()["here"] == "right", f"Alt+→ twice: back on the right ({panes()})")
        p.call("pageKey", KEY_RIGHT_A, ALT)
        check(panes()["here"] == "right" and panes()["panes"] == ["left", "center", "right"],
              f"…and at the right edge, from a pane, nothing opens ({panes()})")
        check(p.call("pageKey", KEY_SLASH, CTRL) == "true" and panes()["center"] == "keys", f"Ctrl+/ from the agent's pane: the keys ({panes()})")
        p.call("pageKey", KEY_SLASH, CTRL)
        check(p.wait(lambda: panes()["center"] == "note" and panes()["here"] == "right", 2),
              f"…closed, the keys go back to the pane they came from ({panes()})")
        p.call("closePanes")

        # 14b. the overlay, the pad since 2026-12-10: pad_pass, with --overlay.

        # 15. coming back where you left (docs/navigation.md, "Checkpoints"):
        # a pane closing gives the keys back to the pane they came from, at
        # its checkpoint — the note's cursor at the same letter — or to the
        # middle when that pane has closed since; and Esc out of a task's
        # conversation goes to the day's, when it is open (the Esc rule, 2).
        KEY_TAB, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PGDN = 0x01000001, 0x01000013, 0x01000015, 0x01000012, 0x01000014, 0x01000017
        def note_focus():
            return json.loads(p.call("noteFocus"))
        p.call("closeAll")
        for old in p.daily.glob("*.md"):
            old.unlink()
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "The morning, in long sentences.\n\n- [ ] write the intro ⏫\n")
        (p.daily / f"{YDAY}.md").write_text(header(YDAY) + "yesterday's words\n")
        p.open_fresh()
        p.call("closePanes")
        morning = p.line_of("The morning")
        at = p.offset_of_line(morning) + len("The morn")
        p.call("cursor", at)
        check(p.wait(lambda: note_focus() == {"row": morning, "at": at, "active": True}, 2), f"the cursor in a line, mid-word ({note_focus()})")
        p.call("dive")
        check(p.wait(lambda: panes()["right"] == "margin" and panes()["here"] == "right", 2), f"the block's conversation, with the keys ({panes()})")
        p.call("back")
        check(p.wait(lambda: panes()["here"] == "center" and note_focus() == {"row": morning, "at": at, "active": True}, 2),
              f"Esc there: the keys back in the note, the cursor at the same letter ({panes()}, {note_focus()})")
        p.call("pageKey", KEY_1, CTRL)
        check(p.call("sideKey", KEY_3, CTRL) == "true" and p.wait(lambda: panes()["here"] == "right" and panes()["right"] == "day", 2),
              f"Ctrl+3 from the sidebar: the day's chat ({panes()})")
        p.call("dayKey", KEY_ESC, 0)
        check(p.wait(lambda: panes()["panes"] == ["left", "center"] and panes()["here"] == "left", 2),
              f"…Esc: the keys back to the sidebar they came from ({panes()})")
        p.call("sideKey", KEY_3, CTRL)
        p.wait(lambda: panes()["here"] == "right", 2)
        p.call("sidebar")                          # closed under the keys, as a click on the date does
        check(panes()["panes"] == ["center", "right"] and panes()["here"] == "right", f"the sidebar closed, the keys still on the right ({panes()})")
        p.call("dayKey", KEY_ESC, 0)
        check(p.wait(lambda: panes()["panes"] == ["center"] and panes()["here"] == "center"
                     and note_focus() == {"row": morning, "at": at, "active": True}, 2),
              f"…Esc: the pane they came from has gone, so the keys go to the middle, the cursor where it was ({panes()}, {note_focus()})")
        p.resize(701, 850)

        p.call("dash")
        p.call("dashKey", KEY_3, CTRL)
        p.call("dashKey", KEY_2, CTRL)
        check(p.wait(lambda: panes()["center"] == "dash" and panes()["right"] == "day" and panes()["here"] == "center", 2),
              f"the dashboard, the day beside it, the keys on the rows ({panes()})")
        p.wait(lambda: any(r.get("text") == "write the intro" for r in json.loads(p.call("dashRows"))), 8)   # the rows read, not raced
        p.call("dashFocus", next(n for n, r in enumerate(json.loads(p.call("dashRows"))) if r.get("text") == "write the intro"))
        check(p.call("dashKey", KEY_3, CTRL) == "true" and panes()["here"] == "right" and panes()["right"] == "day",
              f"Ctrl+3 from the dashboard: the keys to the day beside it ({panes()})")
        (p.stub / "slow-next").write_text("")      # the days' tasks read slowly, until C below
        check(p.call("dayKey", KEY_3, CTRL | 0x08000000) == "true" and p.wait(lambda: panes()["right"] == "talk", 2),
              f"…Ctrl+Alt+3 in it: the selected task's chat ({panes()})")
        # (The margin asks the page's global keys first, as every place does;
        # the harness's talkKey is only the margin's own.)
        check(p.call("pageKey", KEY_3, CTRL | 0x08000000) == "true" and p.wait(lambda: panes()["right"] == "day", 2),
              f"…and again: the day's ({panes()})")
        p.call("pageKey", KEY_2, CTRL)
        check(p.wait(lambda: panes()["here"] == "center" and panes()["center"] == "dash", 2),
              f"Ctrl+2: back on the rows ({panes()})")
        # Before C the list is read again since Ctrl+Alt+3 gave the task its
        # id (the race of Windows CI's slow runner, here on every system):
        # C then has the task as it was read, id-less, and opened its card
        # for a second id, never written — no title, and nothing sent in it
        # (2026-12-07: the card's checks below failed on most Windows runs).
        check(p.call("taskTids", "write the intro") == '[""]',
              f"…the list not yet read again since the task was given its id ({p.call('taskTids', 'write the intro')})")
        check(p.call("dashKey", 0x43, 0) == "true" and p.wait(lambda: panes()["right"] == "talk" and panes()["here"] == "right", 2)
              and json.loads(p.call("card"))["open"] and json.loads(p.call("card"))["dayShown"],
              f"C on a task: its card, today's chat still in the pane under it ({panes()}, {p.call('card')})")
        (p.stub / "slow-next").unlink()
        check(p.wait(lambda: json.loads(p.call("card"))["title"] == "write the intro", 6)
              and len(re.findall(r"\^t[a-z0-9]{6}", next(l for l in p.call("text").splitlines() if "write the intro" in l))) == 1,
              f"…the task's own card, by the id its line has ({p.call('card')}, {[l for l in p.call('text').splitlines() if 'write the intro' in l]})")
        # Today's chat hands the task to its card (2026-12-01): with one
        # task attached, Ctrl+Enter in today's box opens its card and what
        # was written is sent there, not in today's chat.
        p.call("talkKey", KEY_ESC, 0)
        p.wait(lambda: not json.loads(p.call("card"))["open"], 2)
        p.call("pageKey", KEY_3, CTRL)
        check(p.wait(lambda: panes()["here"] == "right" and panes()["right"] == "day", 2) and p.wait(lambda: p.call("dayCardTask") == "write the intro", 3),
              f"in today's chat beside the dashboard, the task the list is on is the one attached ({p.call('dayCardTask')!r}, {p.call('dayFoot')!r})")
        check("its card" in p.call("dayFoot"), f"…and the line under the box names the card's key ({p.call('dayFoot')!r})")
        p.call("dayToCard", "plan this one with me")
        check(p.wait(lambda: json.loads(p.call("card"))["open"] and json.loads(p.call("card"))["title"] == "write the intro", 4),
              f"Ctrl+Enter there opens the task's card ({p.call('card')})")
        check(p.wait(lambda: "student: plan this one with me" in json.loads(p.call("talk"))["turns"], 10),
              f"…what was written is sent in the card ({json.loads(p.call('talk'))['turns'][-3:]})")
        check(p.wait(lambda: any("stub answer to: plan this one with me" in t for t in json.loads(p.call("talk"))["turns"]), 12),
              f"…and answered there ({json.loads(p.call('talk'))['turns'][-3:]})")
        # A card is left for the rows it was opened from (2026-12-01); until
        # then a task's chat was the pane's, and Esc went to the day's.
        check(p.call("talkKey", KEY_ESC, 0) == "true" and p.wait(lambda: panes()["right"] == "day" and panes()["here"] == "center", 2)
              and p.call("dashFocused") == "true",
              f"…Esc: the card leaves, the keys back on the rows, the day's chat beside them as it was ({panes()})")
        p.call("pageKey", KEY_3, CTRL)
        p.wait(lambda: panes()["here"] == "right", 2)
        p.call("dayKey", KEY_ESC, 0)
        check(p.wait(lambda: panes()["panes"] == ["center"] and panes()["center"] == "dash" and p.call("dashFocused") == "true", 2),
              f"…and Esc again closes the pane, the keys back on the dashboard ({panes()})")
        check(p.call("dashKey", KEY_RETURN, CTRL) == "true" and p.wait(lambda: panes()["right"] == "talk", 2)
              and not any("- [x] write the intro" in f.read_text() for f in p.daily.glob("*.md")),
              f"Ctrl+Enter on a task: the same chat, and not done ({panes()})")
        p.call("talkKey", KEY_ESC, 0)
        p.wait(lambda: panes()["panes"] == ["center"], 2)
        check(p.call("dashKey", KEY_RETURN, CTRL | SHIFT) == "true" and p.wait(lambda: panes()["right"] == "day", 2),
              f"Ctrl+Shift+Enter on the dashboard: the day's chat ({panes()})")
        p.call("dayKey", KEY_ESC, 0)
        p.wait(lambda: panes()["panes"] == ["center"], 2)

        # Cancelled rows stay on the dashboard until tomorrow, as done ones
        # do (docs/tasks.md, rule 5): one cancelled today is listed, one
        # cancelled yesterday is not — and is still in the store, as history.
        cid = int(re.search(r"#(\d+)", p.pomo("add", "cancelled this morning", "2030-02-01")).group(1))
        yid = int(re.search(r"#(\d+)", p.pomo("add", "cancelled yesterday", "2030-02-02")).group(1))
        p.pomo("cancel", str(cid))
        p.pomo("cancel", str(yid))
        noon = int(dt.datetime.combine(dt.date.today() - dt.timedelta(days=1), dt.time(12)).timestamp())
        p.store.write_text("".join(
            "\t".join(f[:4] + [str(noon)] + f[5:]) + "\n" if int(f[0]) == yid else "\t".join(f) + "\n"
            for f in (l.split("\t") for l in p.store.read_text().splitlines())))
        p.call("dash")
        p.call("dash")
        def deadline_rows():
            return {r["text"]: r["status"] for r in json.loads(p.call("dashRows")) if r["kind"] == "deadline"}
        check(p.wait(lambda: deadline_rows().get("cancelled this morning") == "cancelled"),
              f"a deadline cancelled today keeps its row on the dashboard ({deadline_rows()})")
        # Waited for, as the row above is: the dashboard can still be the one
        # read before the cancel and the store's rewrite (2026-11-29, macOS CI
        # twice: "cancelled yesterday" there, still open).
        check(p.wait(lambda: "cancelled yesterday" not in deadline_rows()) and p.deadline(yid)["status"] == "cancelled",
              f"…one cancelled yesterday is gone from it, and kept in the store ({deadline_rows()}, {p.deadline(yid)})")
        p.call("dash")

        # Beside a past day's note the pane is the one chat, today's
        # (2026-12-01): a past day has no chat of its own; its turns are
        # above today's, a scroll up, and the box takes words.
        (p.vault / "agents" / "longhand" / "daily").mkdir(parents=True, exist_ok=True)
        (p.vault / "agents" / "longhand" / "daily" / f"{YDAY}.json").write_text(json.dumps(
            {"date": YDAY, "blocks": {}, "day": {"turns": [{"role": "student", "text": "what was yesterday for?"},
                                                         {"role": "agent", "text": "the outline"}]}}))
        today_turns = json.loads(p.call("dayTurns"))
        p.call("openDay", YDAY)
        p.wait(lambda: "yesterday's words" in p.call("text"))
        p.call("pageKey", KEY_3, CTRL)
        check(p.wait(lambda: p.call("dayShown") == "true" and json.loads(p.call("dayTurns")) == today_turns
                     and "student: what was yesterday for?" not in json.loads(p.call("dayTurns"))),
              f"yesterday's note: the agent's pane is the one chat, today's ({p.call('dayTurns')[:120]})")
        check(p.call("dayReadOnly") == "false", "…its box takes words")
        p.call("dayType", "")
        p.call("openDay", TODAY)
        check(p.wait(lambda: p.call("dayReadOnly") == "false"), "back on today's note, the box takes words again")
        p.call("closePanes")

        # The calendar's keys (the sidebar): the arrows walk the days and
        # weeks, PgDn a month; Tab goes on to the day's deadlines, then the
        # projects, and Esc backs a list out to the calendar; Enter opens
        # the day; Esc on the calendar closes the sidebar.
        def side():
            return json.loads(p.call("sideFocus"))
        p.pomo("add", "the calendar's deadline", "2030-03-13")
        p.call("pageKey", KEY_1, CTRL)
        # (The sidebar comes back to the row it was left on, plan.md item
        # 19: out to the calendar first.)
        if side() != {"due": -1, "proj": -1}:
            p.call("sideKey", KEY_LEFT, 0)
        p.call("calDay", 2030, 3, 12)
        steps = [(KEY_RIGHT, "2030-03-13"), (KEY_LEFT, "2030-03-12"), (KEY_DOWN, "2030-03-19"), (KEY_UP, "2030-03-12"), (KEY_PGDN, "2030-04-12")]
        walked = [(p.call("sideKey", k, 0), p.call("calAt")) for k, _ in steps]
        check(walked == [("true", d) for _, d in steps], f"→ ← ↓ ↑ and PgDn walk the calendar ({walked})")
        p.call("calDay", 2030, 3, 13)
        # The deadline added above reaches the sidebar when the page reads the
        # store again: on macOS's runner that came after the Tab (2026-12-05).
        check(p.wait(lambda: int(p.call("focusDueCount")) == 1, 8), f"…the day's deadline is listed ({p.call('focusDueCount')})")
        check(p.call("sideKey", KEY_TAB, 0) == "true" and side() == {"due": 0, "proj": -1} and panes()["here"] == "left",
              f"Tab on a day with a deadline: into its list ({side()})")
        check(p.call("sideKey", KEY_LEFT, 0) == "true" and side() == {"due": -1, "proj": -1} and panes()["panes"] == ["left", "center"],
              f"…← backs out to the calendar, the sidebar open ({side()}, {panes()})")
        p.call("sideKey", KEY_TAB, 0)
        check(p.call("sideKey", KEY_TAB, 0) == "true" and side() == {"due": -1, "proj": 0}, f"Tab, Tab: on to the projects ({side()})")
        check(p.call("sideKey", 0x01000003, 0) == "true" and side() == {"due": -1, "proj": -1} and panes()["panes"] == ["left", "center"],
              f"…Backspace backs out to the calendar too ({side()}, {panes()})")
        # Esc from a list closes the sidebar in one press (2026-12-05): it
        # backed out one list at a time until then.
        p.call("sideKey", KEY_TAB, 0)
        check(p.call("sideKey", KEY_ESC, 0) == "true" and p.wait(lambda: "left" not in panes()["panes"], 2),
              f"Esc in a list closes the sidebar at once ({panes()})")
        p.call("pageKey", KEY_1, CTRL)
        if side() != {"due": -1, "proj": -1}:
            p.call("sideKey", KEY_LEFT, 0)
        p.call("calDay", 2030, 3, 14)
        check(p.call("sideKey", KEY_TAB, 0) == "true" and side() == {"due": -1, "proj": 0}, f"Tab on a day with none: straight to the projects ({side()})")
        check(p.call("sideKey", 0x3f, 0x02000000) == "true" and p.call("keysOpen") == "true", "? in the sidebar's lists shows the keys")
        p.call("keys")
        p.call("sideKey", KEY_LEFT, 0)

        # Reaching a project (plan.md item 19, 2026-11-17): under the
        # calendar the lists are one walk — ↓ goes on from the day's
        # deadlines into the projects, ↑ back, stopping at the top; Tab and
        # Shift+Tab skip a list; Shift+Tab in the calendar lands on the
        # projects; Home and End.
        KEY_BACKTAB, KEY_HOME_, KEY_END_, KEY_7 = 0x01000002, 0x01000010, 0x01000011, 0x37
        walk = lambda: json.loads(p.call("sideWalk"))
        p.call("calDay", 2030, 3, 13)
        p.call("sideKey", KEY_TAB, 0)
        check(p.call("sideKey", KEY_DOWN, 0) == "true" and side() == {"due": -1, "proj": 0},
              f"↓ at the end of the day's deadlines goes on into the projects ({side()})")
        check(p.call("sideKey", KEY_UP, 0) == "true" and side() == {"due": 0, "proj": -1}, f"…↑ back into the deadlines ({side()})")
        check(p.call("sideKey", KEY_UP, 0) == "true" and side() == {"due": 0, "proj": -1} and p.call("calAt") == "2030-03-13",
              f"…and ↑ at the top stays, the calendar's day unmoved ({side()})")
        nproj = len(walk()["order"])
        check(p.call("sideKey", KEY_END_, 0) == "true" and side() == {"due": -1, "proj": nproj - 1}, f"End: the last project ({side()})")
        check(p.call("sideKey", KEY_HOME_, 0) == "true" and side() == {"due": 0, "proj": -1}, f"Home: the first row ({side()})")
        check(p.call("sideKey", KEY_TAB, 0) == "true" and side() == {"due": -1, "proj": 0}, f"Tab skips to the next list ({side()})")
        check(p.call("sideKey", KEY_BACKTAB, SHIFT) == "true" and side() == {"due": 0, "proj": -1}, f"Shift+Tab to the list before ({side()})")
        check(p.call("sideKey", KEY_BACKTAB, SHIFT) == "true" and side() == {"due": -1, "proj": -1}, f"…and before the first, the calendar ({side()})")
        check(p.call("sideKey", KEY_BACKTAB, SHIFT) == "true" and side() == {"due": -1, "proj": 0}, f"Shift+Tab in the calendar: straight to the projects ({side()})")
        p.call("sideKey", KEY_LEFT, 0)
        # Type to go: `#` and the letters, Enter opens; the project used rises.
        # (The list read again first: a project made and taken away above
        # is still listed until the sidebar opens.)
        p.call("sidebar")
        p.call("sidebar")
        check(p.wait(lambda: len(walk()["order"]) == len(list(pd.glob("*.md")))), f"the projects read again ({walk()})")
        p.call("sideKey", KEY_LEFT, 0) if walk()["list"] != "" else None
        order = walk()["order"]
        last = order[-1]
        p.call("sideType", "#" + last[:2])
        check(walk()["typing"] and walk()["list"] == "proj" and order[walk()["at"]] == last,
              f"# and the letters pick the project, from the calendar ({walk()})")
        p.call("sideKey", KEY_RETURN, 0)
        check(p.wait(lambda: walk()["open"] == last) and not walk()["typing"] and panes()["here"] == "left",
              f"…Enter opens it, the keys in it ({walk()})")
        # Esc inside a project closes the sidebar at once (2026-12-05): it
        # backed out to the projects, then the calendar, then closed. The
        # sidebar opens again inside it; ← is the way out of it.
        check(p.call("sideKey", KEY_ESC, 0) == "true" and p.wait(lambda: "left" not in panes()["panes"], 2),
              f"…Esc inside the project closes the sidebar at once ({panes()})")
        p.call("pageKey", KEY_1, CTRL)
        check(p.wait(lambda: walk()["open"] == last and panes()["here"] == "left"), f"…Ctrl+1 opens it again, inside the project ({walk()}, {panes()})")
        p.call("sideKey", KEY_LEFT, 0)                      # out of the project, onto its row
        p.call("sidebar")
        p.call("sidebar")
        check(p.wait(lambda: (lambda w: w["list"] == "proj" and w["order"][w["at"]] == last)(walk())),
              f"the sidebar opened again comes back to the row it was left on ({walk()})")
        used_file = p.state / "longhand" / "projects-used.json"
        check(p.wait(lambda: used_file.exists() and last in json.loads(used_file.read_text())),
              "…its use kept, for the order (the most used first)")
        p.call("sideType", "#zzz")
        # One reading of the walk, waited on: the order may still be turning
        # over to the use just kept, and three readings could each see a
        # different one (2026-11-26).
        def kept_row():
            w = walk()
            return w["typing"] and w["order"][w["at"]] == last
        check(p.wait(kept_row), f"letters nothing has keep the row ({walk()})")
        p.call("sideKey", KEY_ESC, 0)
        check(not walk()["typing"] and walk()["list"] == "proj", f"…Esc stops typing, where it was ({walk()})")
        # Letters alone, with no `#` (2026-11-22): from the calendar too.
        p.call("sideKey", KEY_ESC, 0)
        first = walk()["order"][0]
        p.call("sideType", first[:2])
        check(p.wait(lambda: (lambda w: w["typing"] and w["list"] == "proj" and w["order"][w["at"]] == first)(walk())),
              f"letters alone find the project, from the calendar ({walk()})")
        p.call("sideKey", KEY_ESC, 0)
        p.call("sideKey", KEY_ESC, 0)
        p.call("sideType", "qqz")
        p.call("sideKey", KEY_RETURN, 0)
        check(p.wait(lambda: p.call("addingProject") == "true" and p.call("sidebarProjectText") == "qqz") and not walk()["typing"],
              f"…Enter on letters nothing has asks for a new project, its name in ({walk()})")
        p.call("closeSidebarProject")
        p.call("keysToSidebar")
        p.call("sideKey", KEY_ESC, 0)
        # A key per project, from anywhere: Alt and its place.
        p.call("pageKey", KEY_1, CTRL)
        p.call("pageKey", KEY_2, CTRL)
        second = walk()["order"][1]
        check(p.call("pageKey", 0x32, ALT_) == "true" and p.wait(lambda: walk()["open"] == second and panes()["here"] == "left"),
              f"Alt+2 from the note: the second project open, the keys on it ({walk()}, {panes()})")
        check(p.call("pageKey", KEY_7 + 2, ALT_) == "true" and p.wait(lambda: p.call("hint").startswith("the sidebar lists")),
              f"…Alt+9 with fewer projects says so ({p.call('hint')!r})")
        p.call("sideKey", KEY_ESC, 0)
        p.call("sideKey", KEY_ESC, 0)
        # The switcher (Ctrl+O): from the middle, "#" and letters, Enter.
        p.call("pageKey", KEY_2, CTRL)
        sw = lambda: json.loads(p.call("switcher"))
        # Both read the one list; read one after the other, a re-read of the
        # projects landing between them (the order by use, after Alt+2) can
        # part them for a moment (Windows CI, 2026-12-06).
        # Under the projects, the notes opened last (2026-12-09, the UX
        # audit): the projects lead, every one of them.
        check(p.call("pageKey", 0x4f, CTRL) == "true" and sw()["open"]
              and p.wait(lambda: sw()["matches"][:len(walk()["order"])] == walk()["order"]),
              f"Ctrl+O opens the switcher on every project ({sw()}, {walk()['order']})")
        p.call("switcherType", "#" + second[:2])
        check(sw()["matches"][0] == second, f"…typing narrows it ({sw()})")
        check(p.call("switcherKey", KEY_ESC, 0) == "true" and not sw()["open"] and panes()["here"] == "center",
              f"…Esc closes it, the keys back in the middle ({sw()}, {panes()})")
        p.call("pageKey", 0x4f, CTRL)
        p.call("switcherType", second)
        check(p.call("switcherKey", KEY_RETURN, 0) == "true" and p.wait(lambda: walk()["open"] == second and not sw()["open"]),
              f"…Enter opens the project in the sidebar ({walk()}, {sw()})")
        p.call("sideKey", KEY_ESC, 0)
        p.call("sideKey", KEY_ESC, 0)
        # The switcher pass (2026-11-28): `? words` typed fast is searched for
        # the last words, never "no note holds" while it looks; a hit picked
        # over Settings lands on its line, the words selected; a day picked
        # over the dashboard shows; a view picked open stays open; Shift+Tab
        # goes up; Ctrl+Shift+O over `?` closes, Esc back where the keys were.
        swx = lambda: json.loads(p.call("switcherState"))
        p.call("openDay", TODAY)
        p.call("settings")
        check(p.wait(lambda: p.call("settingsOpen") == "true"), "settings open, for the switcher over it")
        p.call("pageKey", 0x4f, CTRL | SHIFT)
        check(swx()["open"] and swx()["text"] == "? ", f"Ctrl+Shift+O opens the switcher on ? ({swx()})")
        p.call("switcherType", "? yesterd")
        p.call("switcherType", "? yesterday's wor")
        check("no note holds" not in swx()["status"], f"…while it looks it never says nothing was found ({swx()['status']!r})")
        check(p.wait(lambda: not swx()["finding"] and swx()["hitsFor"] == "yesterday's wor", 10),
              f"…typed fast, the last words are the ones searched ({swx()})")
        hit = next((i for i, r in enumerate(swx()["rows"]) if r["kind"] == "hit" and r["date"] == YDAY), -1)
        check(hit >= 0 and swx()["error"] == "", f"…yesterday's note is found ({swx()})")
        p.call("switcherPickAt", max(hit, 0))
        p.call("switcherKey", KEY_RETURN, 0)
        check(p.wait(lambda: "yesterday's words" in p.call("text") and p.call("settingsOpen") == "false" and panes()["here"] == "center"),
              f"…Enter over Settings: Settings gives way, the note open with the keys ({panes()})")
        check(p.wait(lambda: p.call("selection") == "yesterday's"), f"…the first of the words selected ({p.call('selection')!r})")
        p.call("dash")
        check(p.wait(lambda: p.call("dashOpen") == "true"), "the dashboard open, for the switcher over it")
        p.call("pageKey", 0x4f, CTRL)
        p.call("switcherType", TODAY)
        today_row = next((i for i, r in enumerate(swx()["rows"]) if r["kind"] == "file" and r["date"] == TODAY), -1)
        check(today_row >= 0, f"today's note is found by its name ({swx()['rows']})")
        p.call("switcherPickAt", max(today_row, 0))
        p.call("switcherKey", KEY_RETURN, 0)
        check(p.wait(lambda: p.call("dashOpen") == "false" and panes()["center"] == "note" and panes()["here"] == "center"),
              f"…picked over the dashboard, the day shows, with the keys ({panes()})")
        p.call("settings")
        p.wait(lambda: p.call("settingsOpen") == "true")
        p.call("pageKey", 0x4f, CTRL)
        p.call("switcherType", "settings")
        view = next((i for i, r in enumerate(swx()["rows"]) if r["kind"] == "view" and r["id"] == "settings"), -1)
        p.call("switcherPickAt", max(view, 0))
        p.call("switcherKey", KEY_RETURN, 0)
        check(view >= 0 and p.wait(lambda: not swx()["open"]) and p.call("settingsOpen") == "true",
              f"\"settings\" picked with Settings open keeps it open ({swx()})")
        p.call("settings")
        p.wait(lambda: p.call("settingsOpen") == "false")
        p.call("pageKey", 0x4f, CTRL)
        p.call("switcherType", "e")
        check(p.call("switcherKey", KEY_BACKTAB, SHIFT) == "true" and swx()["pick"] == len(swx()["rows"]) - 1 and swx()["open"],
              f"Shift+Tab goes up (round to the last), the switcher stays ({swx()['pick']}, {len(swx()['rows'])})")
        p.call("switcherKey", KEY_ESC, 0)
        p.call("pageKey", KEY_1, CTRL)
        check(panes()["here"] == "left", "Ctrl+1: in the sidebar, for the way back")
        p.call("pageKey", 0x4f, CTRL)
        p.call("switcherType", "#yest")
        p.call("pageKey", 0x4f, CTRL | SHIFT)
        check(swx()["open"] and swx()["text"] == "? yest" and swx()["from"] == "left",
              f"Ctrl+Shift+O over letters makes them the words, the way back kept ({swx()})")
        p.call("switcherType", "? ")
        p.call("pageKey", 0x4f, CTRL | SHIFT)
        check(not swx()["open"] and p.wait(lambda: panes()["here"] == "left"),
              f"…over ? it closes, the keys back in the sidebar ({swx()}, {panes()})")
        # Back out to the calendar, the sidebar open: ← out of the project
        # left open above, then out of its list (Esc would close it).
        for _ in range(3):
            if json.loads(p.call("sideWalk"))["open"] == "" and json.loads(p.call("sideWalk"))["list"] == "":
                break
            p.call("sideKey", KEY_LEFT, 0)
        p.call("openDay", TODAY)
        # (Not whether a line of the note has the keys: a note shorter than
        # the line the cursor was on drops them, 2026-10-25, a bug of its own.)
        y = dt.date.today() - dt.timedelta(days=1)
        p.call("calDay", y.year, y.month, y.day)
        check(p.call("sideKey", KEY_RETURN, 0) == "true" and p.wait(lambda: "yesterday's words" in p.call("text") and panes()["here"] == "center"),
              f"Enter opens the day in the sheet, the keys in the middle ({panes()}, {note_focus()})")
        p.call("pageKey", KEY_1, CTRL)
        check(panes()["here"] == "left", "Ctrl+1: back in the sidebar")
        check(p.call("sideKey", KEY_ESC, 0) == "true" and p.wait(lambda: panes()["panes"] == ["center"] and panes()["here"] == "center", 2),
              f"Esc on the calendar closes the sidebar, the keys back in the middle ({panes()})")
        p.call("openDay", TODAY)

        # 12h. the sidebar's spaces and the Files space (docs/files.md,
        # 2026-10-26): Ctrl+1, then Ctrl+Alt+1 in it, goes to Files; folders open as they are asked
        # for, hidden ones never listed; a file opens in the sheet, editable
        # and with no day's machinery; the agent's files read only; Ctrl+H
        # is home; a fresh open lands on Time.
        print("-- spaces and files")
        KEY_RIGHT, KEY_SLASH = 0x01000014, 0x2f
        course = p.vault / "Studies" / "Course A"
        course.mkdir(parents=True)
        (course / "Session 1.md").write_text("# Session 1\n\nNotes from the first session.\n")
        (p.vault / "_Attachments").mkdir()
        (p.vault / "_Attachments" / "hidden.md").write_text("never listed\n")
        kept = p.vault / "agents" / "longhand" / "knowledge"
        kept.mkdir(parents=True, exist_ok=True)
        (kept / "about-you.md").write_text("What the agent keeps.\n")
        fs = lambda: json.loads(p.call("files"))
        p.call("pageKey", KEY_1, CTRL)
        check(p.wait(lambda: fs()["open"] and fs()["here"] == "left" and fs()["space"] == "time"), f"Ctrl+1: the sidebar opens on Time ({fs()})")
        p.call("sideKey", KEY_1, CTRL_ALT)
        check(p.wait(lambda: fs()["space"] == "files" and fs()["open"] and fs()["here"] == "left"),
              f"…Ctrl+Alt+1: Files, the keys in it ({fs()})")
        check(p.wait(lambda: "> Studies" in fs()["rows"]), f"…your notes' first level listed ({fs()['rows']})")
        if p.qt:
            # Sideways on the sidebar turns its space (2026-12-05): a mouse's
            # side wheel (an MX Master's thumb wheel) and a touchpad's two
            # fingers, neither of which the sidebar's wheel handler heard
            # until then. Real wheel events, the swipe from a touchpad
            # device (qt_host.py, __wheel), over the files' own list.
            sd = json.loads(p.call("sides"))
            wx, wy = int((sd["left"] + sd["leftEnd"]) / 2), 300
            for _ in range(4):
                p.call("__wheel", wx, wy, 0, 0, -120, 0, 0)
            check(p.wait(lambda: fs()["space"] == "time", 2), f"a mouse's side wheel on the sidebar: the other space ({fs()['space']})")
            time.sleep(0.4)                                 # the gesture's rest: one space a gesture
            p.call("__wheel", wx, wy, 0, 0, 0, 0, 1)
            for _ in range(8):
                p.call("__wheel", wx, wy, -20, 0, -40, 0, 2)
            p.call("__wheel", wx, wy, 0, 0, 0, 0, 3)
            check(p.wait(lambda: fs()["space"] == "files", 2), f"…and two fingers sideways: back ({fs()['space']})")
            time.sleep(0.4)
        rows = fs()["rows"]
        check(not any(r.endswith("Daily") or "_Attachments" in r or r.endswith("agents") for r in rows),
              "the daily folder, _ folders and the agent's root are not among yours")
        p.call("filesFocus", rows.index("> Studies"))
        p.call("filesKey", KEY_RIGHT, 0)
        check(p.wait(lambda: "> Course A" in fs()["rows"]), f"→ opens a folder in place ({fs()['rows']})")
        p.call("filesFocus", fs()["rows"].index("> Course A"))
        p.call("filesKey", KEY_RIGHT, 0)
        check(p.wait(lambda: "Session 1" in fs()["rows"]), "…and the one inside it")
        p.call("filesFocus", fs()["rows"].index("Session 1"))
        p.call("filesKey", KEY_RETURN, 0)
        check(p.wait(lambda: fs()["filePath"] == "Studies/Course A/Session 1.md" and fs()["here"] == "center"
                     and "Notes from the first session." in p.call("text")),
              f"Enter opens the file in the sheet, the keys in it ({fs()})")
        f = fs()
        check(not f["dayNote"] and not f["agentOn"] and not f["readOnly"] and f["label"] == "Session 1",
              f"…a file, not a day: no agent, yours to edit, named in the header ({f})")
        p.call("cursorEnd")
        p.call("type", " More.")
        check(p.wait(lambda: "Notes from the first session.\n More." in (course / "Session 1.md").read_text()),
              "what is typed in it is saved to it")
        check("More." not in p.note(), "…and not to the day")
        # A note from Files has no chat of its own (2026-12-01, docs/agent.md
        # "One chat, a paper's room, and sittings"): it is a chip in the one
        # chat — by the header's "chat about this note", or attached by
        # itself while it is open — and the note is never written.
        nt = lambda: json.loads(p.call("noteTalk"))
        refs = lambda: json.loads(p.call("dayRefs"))  # noqa: E731
        rel = "Studies/Course A/Session 1.md"
        check(nt()["askable"] and not nt()["room"], f"a file can be talked about ({nt()})")
        p.call("askNote")
        check(p.wait(lambda: not nt()["room"] and nt()["shown"] and nt()["here"] == "right"),
              f"chat about this note: the one chat opens beside it, no chat of the note's own ({nt()})")
        check(p.wait(lambda: [r.get("file") for r in refs()] == [rel]), f"…the note attached as a chip ({refs()})")
        before = (course / "Session 1.md").read_text()
        today_state = p.vault / "agents" / "longhand" / "daily" / f"{TODAY}.json"

        def asked_about():
            try:
                turns = json.loads(today_state.read_text())["day"]["turns"]
            except (OSError, ValueError, KeyError):
                return None
            t = next((x for x in turns if x.get("text") == "what was the first session about?"), None)
            return t.get("refs") if t else None
        p.call("daySend", "what was the first session about?")
        check(p.wait(lambda: asked_about() and asked_about()[0].get("file") == rel, 15)
              and p.wait(lambda: any(t.startswith("agent: ") for t in json.loads(p.call("dayTurns"))), 15),
              f"…answered in today's chat, the turn keeping the note it was about ({asked_about()}, {p.call('dayTurns')})")
        check((course / "Session 1.md").read_text() == before, "…and the note is not written")
        p.wait(lambda: p.call("agentBusy", "day") == "false", 8)    # a run still ending takes Esc to stop it
        p.call("dayKey", KEY_ESC, 0)
        check(p.wait(lambda: not nt()["shown"] and nt()["here"] == "center"), f"Esc closes it, the keys back in the note ({nt()})")
        p.call("cursor", p.call("text").index("Notes from") + 3)
        p.call("pageKey", KEY_RETURN, CTRL | SHIFT)
        chips = lambda: json.loads(p.call("dayChips"))  # noqa: E731
        check(p.wait(lambda: nt()["shown"] and not nt()["room"]) and not any(c.get("file") == rel and c.get("auto") for c in chips()),
              f"Ctrl+Shift+Enter in a file: the one chat; a note in a folder the agent does not search is attached "
              f"only on purpose, never by itself ({nt()}, {chips()})")
        # A note marked private has no chat and is never attached.
        (course / "Mine.md").write_text("---\nagent: false\n---\nOnly mine.\n")
        p.call("dayKey", KEY_ESC, 0)
        p.call("openFile", "Studies/Course A/Mine.md", "false")
        check(p.wait(lambda: "Only mine." in p.call("text")) and p.wait(lambda: not nt()["askable"]),
              f"a note marked private cannot be talked about ({nt()})")
        p.call("askNote")
        check(p.wait(lambda: "private" in p.call("hint")) and not any(r.get("file", "").endswith("Mine.md") for r in refs()),
              f"…chat about it says so, and attaches nothing ({p.call('hint')!r})")
        p.call("pageKey", KEY_RETURN, CTRL | SHIFT)
        check(p.wait(lambda: nt()["shown"]) and not any(c.get("file", "").endswith("Mine.md") for c in chips()),
              f"…nor does the chat attach it by itself ({chips()})")
        p.call("dayKey", KEY_ESC, 0)
        p.call("pageKey", KEY_1, CTRL)
        p.call("filesKey", KEY_SLASH, 0)
        p.call("filesFilter", "session")
        check(p.wait(lambda: any(r.startswith("Session 1 @Studies/Course A") for r in fs()["rows"])),
              f"/ filters every note by name, its folder beside it ({fs()['rows']})")
        check(p.wait(lambda: not any("hidden" in r for r in fs()["rows"])) and (p.call("filesFilter", "hidden") or True)
              and p.wait(lambda: fs()["rows"] == []), "…never a hidden one")
        p.call("filesFilter", "")
        p.call("filesKey", KEY_ESC, 0)
        # How private looks (B · Paper): a private block sunk with a lock in
        # the gutter, the sheet itself sunk for a note marked private.
        (course / "Journal.md").write_text("Out loud.\n\n> [!private]\n> Only for me.\n\nOut loud again.\n")
        (course / "Locked.md").write_text("---\nagent: false\n---\nAll of it mine.\n")
        p.call("openFile", "Studies/Course A/Journal.md", "false")
        look = lambda: json.loads(p.call("privateLook"))
        check(p.wait(lambda: look() == {"sunk": False, "blocks": 1}), f"a private block is sunk, the sheet is not ({look()})")
        # Ctrl+P: the block the cursor is in, made private and back; the
        # cursor stays in its words; one undo takes it back.
        journal = course / "Journal.md"
        before = journal.read_text()
        p.call("cursor", p.call("text").index("Out loud again.") + 4)
        p.call("pageKey", 0x50, CTRL)                      # Ctrl+P
        # Two private blocks, only a blank line between: one sheet, one
        # lock (2026-11-13).
        check(p.wait(lambda: "> [!private]\n> Out loud again.\n" in journal.read_text() and look()["blocks"] == 1),
              f"Ctrl+P makes the block private, one sheet with the one above ({journal.read_text()!r}, {look()})")
        at = int(p.call("cursorAt"))
        check(p.call("text")[at - 4:at] == "Out ", f"…the cursor still in its words ({p.call('text')[at - 6:at + 6]!r})")
        p.call("pageKey", 0x50, CTRL)
        check(p.wait(lambda: journal.read_text() == before), f"again: not private, the note as it was ({journal.read_text()!r})")
        p.call("cursor", p.call("text").index("Only for me.") + 2)
        p.call("pageKey", 0x50, CTRL)
        check(p.wait(lambda: journal.read_text() == "Out loud.\n\nOnly for me.\n\nOut loud again.\n"),
              f"on a private block, Ctrl+P unwraps it ({journal.read_text()!r})")
        p.call("undo")
        check(p.wait(lambda: journal.read_text() == before), "…and one undo puts it back")
        # Backspace at the start of its first line does the same (2026-11-13):
        # taking that line's `> ` off used to leave the rest a quote of its
        # own, no longer private.
        p.call("cursor", p.call("text").index("Only for me."))
        p.call("lineKey", KEY_BACKSPACE, 0)
        check(p.wait(lambda: journal.read_text() == "Out loud.\n\nOnly for me.\n\nOut loud again.\n")
              and p.call("hint").startswith("not private"),
              f"Backspace on a private block's first line unwraps it, and says so ({journal.read_text()!r}, {p.call('hint')!r})")
        p.call("undo")
        check(p.wait(lambda: journal.read_text() == before), "…and one undo puts it back")
        # One under a list item, indented (2026-12-09): Ctrl+P unwraps it and
        # keeps its indent.
        nested = course / "Nested.md"
        nested.write_text("- a point\n  > [!private]\n  > Only mine.\n- the next\n")
        p.call("openFile", "Studies/Course A/Nested.md", "false")
        p.wait(lambda: "Only mine." in p.call("text"))
        p.call("cursor", p.call("text").index("Only mine.") + 2)
        p.call("pageKey", 0x50, CTRL)
        check(p.wait(lambda: nested.read_text() == "- a point\n  Only mine.\n- the next\n"),
              f"Ctrl+P unwraps a private callout under a list item, its indent kept ({nested.read_text()!r})")
        # A note the disk refuses again and again, and another asked for
        # (2026-12-09): its words are kept in the state folder, said, and the
        # other note opens; the refused one is left as it was on disk.
        if os.name != "nt" and not (hasattr(os, "geteuid") and os.geteuid() == 0):
            # Its folder made read-only: a write is refused on every host
            # (a read-only file alone is replaced by the Mac's, by a rename).
            held = course / "Held"
            held.mkdir(exist_ok=True)
            stuck = held / "Stuck.md"
            stuck.write_text("Before.\n")
            p.call("openFile", "Studies/Course A/Held/Stuck.md", "false")
            p.wait(lambda: "Before." in p.call("text"))
            held.chmod(0o555)
            try:
                p.call("cursor", len(p.call("text")))
                p.call("type", "Not on disk.")
                p.call("openFile", "Studies/Course A/Journal.md", "false")
                aside = lambda: sorted((p.state / "longhand").glob("unsaved Stuck *.md"))
                check(p.wait(lambda: bool(aside()) and "Not on disk." in aside()[-1].read_text() and "Out loud." in p.call("text"),
                             timeout=12),
                      f"refused twice, another note asked for: its words kept aside, the other opens ({aside()}, {p.call('hint')!r})")
                check("kept in" in p.call("hint"), f"…and it says where ({p.call('hint')!r})")
                check(stuck.read_text() == "Before.\n", "…the refused note left as it was")
            finally:
                held.chmod(0o755)
        p.call("openFile", "Studies/Course A/Locked.md", "false")
        check(p.wait(lambda: look()["sunk"]), f"a note marked private: the whole sheet is sunk ({look()})")
        # A box in a private block (2026-10-27): drawn as a box, never bound
        # to a deadline however dated, on the dashboard with a lock, and the
        # agent not offered on it.
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")))
        p.call("cursorEnd")
        p.call("type", "\n\n> [!private]\n> - [ ] therapy appointment by friday 17:00")
        line = p.line_of("therapy appointment")
        check(json.loads(p.call("rowKinds"))[line] == "task", "a box in a private block is a box")
        p.call("cursor", 1)
        p.wait(lambda: "therapy" in p.note(), 5)            # on disk first, then a moment for a binding
        time.sleep(1.2)
        check("^d" not in ([l for l in p.note().split("\n") if "therapy" in l] or ["^d (not saved)"])[0],
              f"…left with a date at its end, it is not bound ({[l for l in p.note().split(chr(10)) if 'therapy' in l]})")
        p.call("cursor", p.offset_of_line(line) + 8)
        p.call("askNow")
        check(p.wait(lambda: p.call("hint").startswith("private: the agent sees nothing of this block"))
              and json.loads(p.call("panes"))["right"] != "margin" and p.call("ask") == "null",
              f"Ctrl+Enter in it: no chat opens, nothing is sent ({p.call('hint')!r})")
        p.call("cursor", 1)
        p.call("dash")
        trow = lambda: next((r for r in json.loads(p.call("dashRows")) if r.get("text", "").startswith("therapy")), None)
        check(p.wait(lambda: (trow() or {}).get("priv") is True, 8), f"…on the dashboard, marked private ({trow()})")
        p.call("dashFocus", next(n for n, r in enumerate(json.loads(p.call("dashRows"))) if r.get("text", "").startswith("therapy")))
        p.call("dashKey", 0x43, 0)
        check(p.wait(lambda: p.call("hint").startswith("private: the agent sees nothing of this box")) and not json.loads(p.call("noteTalk"))["shown"],
              f"…and talking about it with the agent is refused ({p.call('hint')!r})")
        p.call("dash")
        # A PDF (step 5): listed with your notes, opened in the note's place,
        # found in, closed with Esc back to the note.
        sys.path.insert(0, str(ROOT / "tests"))
        from test_documents import pdf as make_pdf
        make_pdf(course / "Reading.pdf", "Reflexive thematic analysis is a method.")
        pd = lambda: json.loads(p.call("pdf"))
        # A file given to the page from outside it (2026-11-29: dropped on
        # it, on a Mac's Dock icon, opened with "Open With"): `{"open": path}`
        # in a summon, as `longhand summon` and the shell take it. In the
        # vault it opens as its files do; outside it, as it is, read only.
        p.call("summon", json.dumps({"shape": "alongside", "open": str(course / "Reading.pdf")}))
        check(p.wait(lambda: pd()["shown"] and pd()["label"] == "Reading"
                     and json.loads(p.call("pane"))["pdf"] == "Studies/Course A/Reading.pdf"),
              f"a PDF given to the page opens in the middle, by its place in the vault ({pd()})")
        elsewhere = p.tmp / "elsewhere"
        elsewhere.mkdir(exist_ok=True)
        (elsewhere / "Draft.md").write_text("# A draft from elsewhere\n\nKept outside the vault.\n", encoding="utf-8")
        p.call("summon", json.dumps({"open": (elsewhere / "Draft.md").as_posix()}))
        fl = lambda: json.loads(p.call("files"))
        check(p.wait(lambda: not pd()["shown"] and fl()["filePath"] == (elsewhere / "Draft.md").as_posix() and fl()["readOnly"]
                     and "Kept outside the vault." in p.call("text")),
              f"…a note from outside the vault opens as it is, read only ({fl()['filePath']} {fl()['readOnly']})")
        p.call("summon", json.dumps({"open": (elsewhere / "photo.jpg").as_posix()}))
        check(p.wait(lambda: "not a PDF or a note" in p.call("hint")) and fl()["filePath"] == (elsewhere / "Draft.md").as_posix(),
              f"…anything else is not opened, and that is said ({p.call('hint')!r})")
        # Put away, the paper in the middle is let go of (2026-11-29: its
        # document and pictures stayed loaded until the page opened again).
        p.call("summon", json.dumps({"shape": "alongside", "open": str(course / "Reading.pdf")}))
        check(p.wait(lambda: pd()["shown"] and pd()["ready"]), f"…(the PDF open again) ({pd()})")
        p.call("closeAll")
        check(p.wait(lambda: json.loads(p.call("pane"))["pdf"] == "" and not pd()["shown"]),
              f"a PDF put away with the page is let go of ({json.loads(p.call('pane'))['pdf']!r})")
        p.open_fresh()
        p.call("openFile", "Studies/Course A/Reading.pdf", "false")
        check(p.wait(lambda: pd()["shown"] and pd()["ready"] and pd()["pages"] == 1 and pd()["label"] == "Reading"),
              f"a PDF opens in the note's place, read and named ({pd()})")
        check(p.wait(lambda: pd()["here"] == "center"), "…the keys in it")
        p.call("pdfKey", 0x46, CTRL)                        # Ctrl+F
        p.call("pdfFind", "thematic")
        check(p.wait(lambda: pd()["finding"] and pd()["found"] >= 1), f"Ctrl+F finds in it ({pd()})")
        p.call("pdfFindKey", KEY_ESC, 0)
        check(p.wait(lambda: not pd()["finding"]), "Esc closes the find bar, the PDF stays")
        # Marks (plan.md, item 15): words selected, `m` keeps them in the
        # paper's reading note and draws them; clicked, `q` makes it a
        # question; `c` writes a comment under it; `x` removes it.
        mk = lambda: json.loads(p.call("pdfMarks"))
        check(p.wait(lambda: mk()["dressed"] >= 1 and mk()["markable"] and mk()["read"]["marks"] == []),
              f"a PDF never marked has no marks, and its pages can take them ({mk()})")
        check(mk()["dragPans"] is False, "a mouse drag on it selects, never moves the pages")
        p.call("keysToSidebar")
        check(p.wait(lambda: pd()["here"] == "left"), f"(the keys in the sidebar, as after opening it from the Files tree: {pd()['here']})")
        # The sidebar's opening slides the paper and may refit it: drag once
        # it holds still (a slow machine dragged across a moving page).
        check(p.wait(lambda: p.settled(lambda: p.call("pdfGeom", "0"))), f"(the paper holds still: {p.call('pdfGeom', '0')})")
        check(p.call("pdfDrag", "0", "73", "69", "200", "69") == "true" and p.wait(lambda: mk()["selected"] != ""),
              f"a mouse dragged across words selects them ({mk()})")
        check(p.wait(lambda: pd()["here"] == "center"), f"…bring the keys to it, so f reaches them ({pd()['here']})")
        picked = mk()["selected"]
        p.call("pdfKey", 0x46, 0)                           # f (2026-12-03: the left hand's, beside q; m still does it)
        check(p.wait(lambda: len(mk()["read"]["marks"]) == 1 and mk()["drawn"] >= 1 and mk()["selected"] == ""),
              f"f keeps them as a highlight, drawn on the page, the selection let go ({mk()})")
        m1 = mk()["read"]["marks"][0]
        reading = p.vault / mk()["read"]["note"]
        check(m1["kind"] == "h" and m1["placed"] and reading.is_file() and f"> {m1['text']}" in reading.read_text()
              and "Reflexive" in m1["text"] and m1["text"] in " ".join(picked.split()),
              f"…in the paper's reading note, as its words ({m1}, {reading})")
        check(mk()["lastMade"] == m1["id"], "…and it is the last one made")
        # Its project (plan.md item 15, step 1): nothing makes it plain (no
        # line it was followed from, no project's folder), so it is asked,
        # once; the choice goes into its reading note.
        ask = lambda: json.loads(p.call("pdfAsk"))
        check(p.wait(lambda: ask()["asking"] and len(ask()["choices"]) > 0),
              f"the paper's first mark asks which project it is for ({ask()})")
        first_tag = ask()["choices"][0]
        p.call("pdfChooseProject", first_tag)
        check(p.wait(lambda: ask()["tags"] == [first_tag] and f"#{first_tag}" in reading.read_text() and not ask()["asking"]),
              f"…chosen, the project's tag is kept in its reading note ({ask()})")
        # …and the project lists it among its papers.
        ppx = lambda: json.loads(p.call("projectPapers"))
        p.call("openProject", next(n for n, x in enumerate(json.loads(p.call("projects"))) if x.startswith(first_tag + "|")))
        check(p.wait(lambda: ppx()["open"] and "Reading" in ppx()["papers"]), f"the project's view lists the paper ({ppx()})")
        p.call("leaveProject")
        if p.call("sidebarOpen") == "true":
            p.call("sidebar")
        if p.call("sidebarOpen") == "true":
            p.call("sidebar")
        r = m1["boxes"][0]["rects"][0]
        p.call("pdfClick", "0", str(r[0] + r[2] / 2), str(r[1] + r[3] / 2))
        check(p.wait(lambda: mk()["picked"] == m1["id"]), f"a click on the mark picks it ({mk()['picked']!r})")
        p.call("pdfKey", 0x51, 0)                           # q
        check(p.wait(lambda: mk()["read"]["marks"][0]["kind"] == "q" and "> [!question]" in reading.read_text()),
              f"clicked, q makes it a question ({mk()})")
        p.call("pdfKey", 0x43, 0)                           # c (2026-12-05: a comment, `n` before)
        check(p.wait(lambda: mk()["noting"]), "c opens a line for a comment under it")
        p.call("pdfWriteNote", "the method, in one line")
        check(p.wait(lambda: mk()["read"]["marks"][0]["note"] == "the method, in one line" and not mk()["noting"]
                     and "the method, in one line" in reading.read_text()),
              f"…and Enter writes it under the quote ({mk()})")
        check(mk()["picked"] == m1["id"], "…which stays picked")
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: mk()["picked"] == "") and pd()["shown"], "Esc lets go of the mark clicked, and the PDF stays")
        p.call("pdfClick", "0", str(r[0] + r[2] / 2), str(r[1] + r[3] / 2))
        p.wait(lambda: mk()["picked"] == m1["id"])
        p.call("pdfClick", "0", str(r[0] + r[2] / 2), str(r[1] + r[3] + 120))
        check(p.wait(lambda: mk()["picked"] == "") and pd()["shown"], f"…as does a click on the page away from it ({mk()['picked']!r})")
        p.call("pdfPick", m1["id"])
        p.call("pdfKey", 0x58, 0)                           # x
        check(p.wait(lambda: mk()["read"]["marks"] == [] and mk()["drawn"] == 0 and m1["id"] not in reading.read_text()
                     and "the method, in one line" not in reading.read_text()),
              f"x removes it, with its note, from the page and the note ({mk()})")
        # u brings it back (2026-11-27): its name, its note, where it was.
        p.call("pdfKey", 0x55, 0)                           # u
        check(p.wait(lambda: [m["id"] for m in mk()["read"]["marks"]] == [m1["id"]] and mk()["drawn"] > 0
                     and mk()["read"]["marks"][0]["note"] == "the method, in one line"
                     and "the method, in one line" in reading.read_text()),
              f"u brings the mark removed back, with its name and note ({mk()})")
        p.call("pdfPick", m1["id"])
        p.call("pdfKey", 0x58, 0)                           # x, again
        p.wait(lambda: mk()["read"]["marks"] == [])
        # c on words selected (2026-12-05, Pedro: a comment "gets no agent
        # response, but is recorded nevertheless"): one press keeps them as
        # a highlight and opens its comment; Enter writes it, nothing asked.
        turns_before = p.call("dayTurns")
        p.call("pdfDrag", "0", "73", "69", "200", "69")
        p.wait(lambda: mk()["selected"] != "")
        p.call("pdfKey", 0x43, 0)                           # c
        check(p.wait(lambda: len(mk()["read"]["marks"]) == 1 and mk()["read"]["marks"][0]["kind"] == "h" and mk()["noting"]),
              f"c on words selected keeps them as a highlight and opens its comment ({mk()})")
        p.call("pdfWriteNote", "a comment, for me only")
        check(p.wait(lambda: mk()["read"]["marks"][0]["note"] == "a comment, for me only" and not mk()["noting"]
                     and "a comment, for me only" in reading.read_text()),
              f"…Enter writes it under the quote ({mk()})")
        time.sleep(1)
        check(p.call("dayTurns") == turns_before and p.call("agentBusy", "day") == "false",
              "…and nothing is sent to the agent")
        check(mk()["picked"] == mk()["read"]["marks"][0]["id"], f"…the mark stays picked ({mk()['picked']!r})")
        # A mark gone from under the pointer is hovered no more (2026-12-05:
        # its box, made again when the marks changed, never said it was
        # left, and the mark stayed "hovered", beating the one really under
        # the pointer; macOS and Windows CI, now and then).
        hovered = lambda: json.loads(p.call("pdfAcronyms"))["mark"]
        cid = mk()["read"]["marks"][0]["id"]
        cr = mk()["read"]["marks"][0]["boxes"][0]["rects"][0]
        p.call("setPointer", "off")
        p.call("pdfHover", "0", str(cr[0] + cr[2] / 2), str(cr[1] + cr[3] / 2))
        p.wait(lambda: hovered() == cid, 2)
        p.call("pdfKey", 0x58, 0)                           # x
        p.wait(lambda: mk()["read"]["marks"] == [])
        p.call("pdfHover", "0", "300", "600")
        check(p.wait(lambda: hovered() == "", 2), f"a mark removed under the pointer is hovered no more ({hovered()!r})")
        p.call("setPointer", "every")
        # The paper's room (plan.md item 15, step 2): beside the PDF, one
        # chat for the paper and its marks as a list. A question marked opens
        # the chat with it attached, nothing sent until Enter; Esc turns the
        # pane to the list; quotes in an answer show their words.
        pr = lambda: json.loads(p.call("paper"))
        p.call("pdfDrag", "0", "73", "69", "115", "69")
        p.wait(lambda: mk()["selected"] != "")
        p.call("pdfKey", 0x4D, 0)                           # m
        p.wait(lambda: len(mk()["read"]["marks"]) == 1)
        hid = mk()["read"]["marks"][0]["id"]
        p.call("pdfDrag", "0", "160", "69", "250", "69")
        p.wait(lambda: mk()["selected"] != "")
        p.call("pdfKey", 0x51, 0)                           # q
        check(p.wait(lambda: len(mk()["read"]["marks"]) == 2 and pr()["room"] and not pr()["list"] and len(pr()["marks"]) == 1
                     and pr()["here"] == "right"),
              f"q marks a question and opens the paper's chat with it attached, the keys in its box ({pr()})")
        qid = pr()["marks"][0]
        check(json.loads(p.call("dayTurns")) == [] and pr()["waiting"] == [qid], "…nothing sent: the question waits for its words")
        p.call("dayType", "what does this mean here?")
        p.call("dayKey", KEY_RETURN, 0)
        check(p.wait(lambda: qid in pr()["answered"] and pr()["waiting"] == [], 20),
              f"Enter asks it; answered, it waits no more ({pr()}, {p.call('dayTurns')})")
        paper_talk = p.vault / "agents" / "longhand" / "notes" / (hashlib.md5(b"Studies/Course A/Reading.pdf").hexdigest()[:16] + ".json")
        check(paper_talk.is_file() and json.loads(paper_talk.read_text())["turns"][-2].get("marks") == [qid],
              "…kept as the paper's conversation, the message pointing at the mark")
        check(pr()["marks"] == [], "…and the box lets go of it once sent")
        p.wait(lambda: p.call("agentBusy", "day") == "false", 5)    # Esc while it runs stops it (as above)
        p.call("dayKey", KEY_ESC, 0)
        check(p.wait(lambda: pr()["list"] and pr()["here"] == "right" and sorted(pr()["rows"]) == sorted([hid, qid])),
              f"Esc in the chat turns the pane to the marks ({pr()})")
        # A question hovered in the PDF shows its answer; Enter opens the
        # chat at that exchange, lit (2026-11-16). A highlight with no note
        # has nothing to say.
        ac = lambda: json.loads(p.call("pdfAcronyms"))
        # The pointer left where the test puts it: following the selection
        # it would move off the mark hovered.
        p.call("setPointer", "off")
        # At 701 px the chat covers the paper (one pane at a time): the keys
        # go back to the paper before the mouse rests on it, as below. It
        # was hovered through the chat while the chat's rows took no hover
        # (2026-11-25, the mouse pass: its rows light under the hand now).
        p.call("pageKey", KEY_2, CTRL)

        def rest_on_mark(mid, tip=True):
            m = next(x for x in mk()["read"]["marks"] if x["id"] == mid)
            r = m["boxes"][0]["rects"][0]
            for _ in range(6):
                p.call("pdfHover", "0", "300", "600")
                p.wait(lambda: ac()["mark"] == "", 2)
                p.call("pdfHover", "0", str(r[0] + r[2] / 2), str(r[1] + r[3] / 2))
                if p.wait(lambda: ac()["mark"] == mid and (ac()["tip"] or not tip), 2):
                    return True
            return False
        check(rest_on_mark(qid) and "opens it in the paper's chat" in ac()["says"]
              and ac()["says"].startswith("you asked: “what does this mean here?” | "),
              f"a question hovered shows what was asked, and its answer ({ac()['mark']!r}, {ac()['says']!r})")
        asked_at = next(n for n, t in enumerate(json.loads(p.call("dayTurns"))) if t.startswith("student: what does this mean"))
        p.call("pdfKey", KEY_RETURN, 0)
        check(p.wait(lambda: not pr()["list"] and pr()["pin"] == asked_at and pr()["lit"] == asked_at),
              f"…Enter opens the chat at that exchange, lit ({pr()}, asked at turn {asked_at})")
        # At 701 px a paper and its chat show one at a time (2026-11-22,
        # docs/navigation.md): the chat, keys in it, covers the paper, so the
        # keys go back to the paper before the mouse rests on it.
        p.call("pageKey", KEY_2, CTRL)
        p.call("pdfHover", "0", "300", "600")
        p.wait(lambda: ac()["mark"] == "", 2)
        rest_on_mark(hid, tip=False)
        p.wait(lambda: ac()["tip"], 1)
        check(ac()["mark"] == hid and not ac()["tip"], f"a highlight with no note shows no tip ({ac()['says']!r})")
        turns_before = len(json.loads(p.call("dayTurns")))
        p.call("pdfKey", KEY_RETURN, 0)
        check(p.wait(lambda: not pr()["list"] and pr()["marks"] == [hid])
              and len(json.loads(p.call("dayTurns"))) == turns_before,
              f"…Enter on it opens the paper's chat with it attached, nothing sent ({pr()})")
        p.call("pdfHover", "0", "300", "600")
        p.call("setPointer", "every")
        p.call("dayKey", KEY_ESC, 0)
        p.wait(lambda: pr()["list"])
        p.call("paperKey", 0x33, 0)                         # 3
        check(p.wait(lambda: pr()["filter"] == "q" and pr()["rows"] == [qid]), "3: only the questions")
        p.call("paperKey", 0x31, 0)                         # 1
        check(p.wait(lambda: pr()["focus"] == -1), "the first row is the paper as a whole")
        p.call("paperKey", KEY_RETURN, 0)
        check(p.wait(lambda: not pr()["list"] and pr()["marks"] == [] and pr()["here"] == "right"),
              f"Enter on it: the chat, nothing attached, to ask about the paper as a whole ({pr()})")
        p.call("dayKey", KEY_ESC, 0)
        p.wait(lambda: pr()["list"])
        p.call("paperKey", KEY_DOWN, 0)
        p.call("paperKey", KEY_DOWN, 0)
        check(p.wait(lambda: pr()["focus"] == 1 and pr()["picked"] == pr()["rows"][1]), f"↓: the marks below it, each picked in the PDF too ({pr()})")
        p.call("paperKey", KEY_RETURN, 0)
        check(p.wait(lambda: not pr()["list"] and pr()["marks"] == [pr()["rows"][1]]), f"Enter: the chat, that mark attached ({pr()})")
        p.call("dayKey", 0x01000003, 0)                     # Backspace in the empty box
        check(p.wait(lambda: pr()["marks"] == []), "Backspace in the empty box lets go of it")
        p.call("dayKey", KEY_ESC, 0)
        p.call("paperKey", KEY_RETURN, CTRL)
        check(p.wait(lambda: "no question is waiting" in pr()["hint"]), f"Ctrl+Enter with none waiting says so ({pr()['hint']!r})")
        # Another paper pointed at with `@` (2026-11-19, the student: "@ a
        # different paper so I can mention it to the agent"): offered from
        # the paper's own chat, a chip beside its marks, sent with the
        # message; a quote of it opens it there.
        make_pdf(course / "Other 2026.pdf", "Stress hotspots on the commute.")
        # One named by its key is shown as its bibliography has it (2026-11-19,
        # the student: "the meaningful names instead of the file names").
        make_pdf(course / "lee2020two.pdf", "Two riders, one road.")
        (course / "refs.bib").write_text('@article{lee2020two, author = {Lee, Ann and Park, Bo}, title = {Two of Us}, year = {2020}}\n')
        # The test vault's papers are in `Studies/`, which the agent does not
        # see unless switched on (search's default is `human/Studies`):
        # switched on for this part, as Settings → what the agent may search.
        sj = p.tmp / "config" / "longhand" / "settings.json"
        kept_settings = sj.read_text() if sj.exists() else None
        sset = json.loads(kept_settings) if kept_settings else {}
        sset.setdefault("searchFolders", {})["Studies"] = True
        sj.parent.mkdir(parents=True, exist_ok=True)
        sj.write_text(json.dumps(sset))
        p.call("paperKey", KEY_TAB, 0)
        p.wait(lambda: not pr()["list"])
        p.call("dayType", "@lee")
        check(p.wait(lambda: json.loads(p.call("dayMention")) == ["paper · Lee and Park 2020 · Two of Us"], 10),
              f"@ names a paper by its bibliography, its title beside it ({p.call('dayMention')})")
        p.call("dayType", "@Other")
        check(p.wait(lambda: json.loads(p.call("dayMention")) == ["paper · Other 2026"], 10),
              f"@ in a paper's chat offers the other papers, this one left out ({p.call('dayMention')})")
        check(p.call("dayKey", KEY_ENTER, 0) == "true"
              and p.wait(lambda: [(r["kind"], r["head"]) for r in json.loads(p.call("dayRefs"))] == [("paper", "Other 2026")]),
              f"…Enter makes it a chip ({p.call('dayRefs')})")
        # …and its name stays in the sentence, in the link's colour, tied to
        # the chip (2026-11-19, the student: "if I press backspace on the
        # name, the pill also disappears … so I can @ again").
        refs_heads = lambda: [r["head"] for r in json.loads(p.call("dayRefs"))]
        check(p.call("dayFieldText") == "Other 2026 " and json.loads(p.call("dayNames")) == ["Other 2026"]
              and ">Other 2026</span>" in p.call("dayDrawn"),
              f"…its name stays in the sentence, drawn as a link ({p.call('dayFieldText')!r}, {p.call('dayDrawn')!r})")
        p.call("dayInsert", "agree?")
        p.call("dayBackspace")
        check(p.call("dayFieldText") == "Other 2026 agree" and json.loads(p.call("dayNames")) == ["Other 2026"],
              f"…writing on after it leaves it a name ({p.call('dayFieldText')!r})")
        p.call("dayCursorAt", len("Other 2026 "))
        p.call("dayBackspace")
        check(p.call("dayFieldText") == "@Other agree" and refs_heads() == []
              and p.wait(lambda: json.loads(p.call("dayMention")) == ["paper · Other 2026"], 10),
              f"…Backspace after it takes the name and its chip, and gives back the @ with the list ({p.call('dayFieldText')!r}, {refs_heads()})")
        check(p.call("dayKey", KEY_ENTER, 0) == "true" and p.call("dayFieldText") == "Other 2026 agree"
              and refs_heads() == ["Other 2026"] and json.loads(p.call("dayNames")) == ["Other 2026"],
              f"…picked again, name and chip are back, one space ({p.call('dayFieldText')!r})")
        p.call("dayCursorAt", 3)
        p.call("dayInsert", "x")
        check(p.call("dayFieldText") == "Othxer 2026 agree" and refs_heads() == [] and json.loads(p.call("dayNames")) == []
              and p.call("dayDrawn") == "",
              f"…an edit inside the name leaves it words, and the chip goes ({p.call('dayFieldText')!r}, {refs_heads()})")
        p.call("dayType", "@Other")
        p.wait(lambda: json.loads(p.call("dayMention")) == ["paper · Other 2026"], 10)
        p.call("dayKey", KEY_ENTER, 0)
        p.call("dayInsert", "and the commute")
        p.call("dayChipDrop", 0)
        check(p.call("dayFieldText") == "and the commute" and refs_heads() == [],
              f"…the chip's × takes its name out of the sentence too ({p.call('dayFieldText')!r})")
        p.call("dayType", "@Other")
        p.wait(lambda: json.loads(p.call("dayMention")) == ["paper · Other 2026"], 10)
        p.call("dayKey", KEY_ENTER, 0)
        p.wait(lambda: refs_heads() == ["Other 2026"])
        p.call("daySend", "does Other agree?")
        check(p.wait(lambda: json.loads(paper_talk.read_text())["turns"][-1]["role"] == "agent"
                     and json.loads(paper_talk.read_text())["turns"][-2].get("text") == "does Other agree?", 20),
              "…the message is answered in the paper's chat")
        asked_other = json.loads(paper_talk.read_text())["turns"][-2]
        check(asked_other.get("refs") == [{"file": "Studies/Course A/Other 2026.pdf", "kind": "paper", "head": "Other 2026"}]
              and json.loads(p.call("dayRefs")) == [],
              f"…the turn keeps the paper it pointed at, and the box lets go of it ({asked_other.get('refs')})")
        # A task too (2026-12-03, the student: "in the paper chat … I cannot
        # mention (@) a task"): offered beside the papers, a chip, sent by
        # its line, kept on the turn by its day and block.
        open_tasks = [n for n in json.loads(p.call("openTaskNames")) if n]
        named = open_tasks[0] if open_tasks else "(no open task)"
        p.call("dayType", "@" + named.split()[-1])
        check(p.wait(lambda: "task · " + named in json.loads(p.call("dayMention")), 10),
              f"@ in a paper's chat offers a task ({named!r}: {p.call('dayMention')}, open: {open_tasks})")
        p.call("dayFocusMention", json.loads(p.call("dayMention")).index("task · " + named)
               if "task · " + named in json.loads(p.call("dayMention")) else 0)
        check(p.call("dayKey", KEY_ENTER, 0) == "true"
              and p.wait(lambda: [(r["kind"], r["head"]) for r in json.loads(p.call("dayRefs"))] == [("task", named)]),
              f"…Enter makes it a chip ({p.call('dayRefs')})")
        p.call("daySend", "is this what the rubric wants?")
        check(p.wait(lambda: json.loads(paper_talk.read_text())["turns"][-1]["role"] == "agent"
                     and json.loads(paper_talk.read_text())["turns"][-2].get("text") == "is this what the rubric wants?", 20),
              "…the message is answered in the paper's chat")
        asked_task = json.loads(paper_talk.read_text())["turns"][-2].get("refs") or []
        check(len(asked_task) == 1 and asked_task[0].get("kind") == "task" and asked_task[0].get("date")
              and asked_task[0].get("hash") and json.loads(p.call("dayRefs")) == [],
              f"…the turn keeps the task by its day and block, and the box lets go of it ({asked_task})")
        links = p.call("paperLinks", "It says “Stress hotspots on the commute” (`Studies/Course A/Other 2026.pdf`, p. 1).")
        check("[“Stress hotspots on the commute” (Other 2026, p. 1)](pquote:1:" in links and "cite:" not in links,
              f"a quote of the other paper is one link, by its name and page ({links})")
        links2 = p.call("paperLinks", "“Two riders, one road” (`Studies/Course A/lee2020two.pdf`, p. 1)")
        check("(Lee and Park 2020, p. 1)](pquote:1:" in links2, f"…by the name @ gave it ({links2})")
        p.call("openLink", re.search(r"\((pquote:[^)]+)\)", links).group(1))
        check(p.wait(lambda: pd()["label"] == "Other 2026" and pr()["flash"] > 0, 10),
              f"…opened, that paper shows, its words lit ({pd()['label']}, {pr()})")
        p.call("openFile", "Studies/Course A/Reading.pdf", "false")
        p.wait(lambda: pd()["label"] == "Reading" and pd()["ready"])
        p.call("pageKey", KEY_3, CTRL)
        check(p.wait(lambda: pr()["room"] and pr()["shown"]), f"…and back on the first paper, its room again ({pr()})")
        if not pr()["list"]:
            p.call("dayKey", KEY_ESC, 0)
            p.wait(lambda: pr()["list"])
        if kept_settings is None:
            sj.unlink()
        else:
            sj.write_text(kept_settings)
        # The paper's marks are read again as it comes back: the keys wait
        # for its rows (a process of their own, later on Windows).
        p.wait(lambda: pr()["rows"])
        p.call("paperKey", KEY_DOWN, 0)                     # as it was before: a mark picked, from the list
        p.call("paperKey", KEY_DOWN, 0)
        check(p.wait(lambda: pr()["picked"] != ""), f"↓ in the paper's list picks a mark again ({pr()})")
        links = p.call("paperLinks", "It says “Reflexive thematic analysis” (p. 1), plainly.")
        check("](quote:1:" in links and "[“Reflexive thematic analysis” (p. 1)]" in links, f"a quote with its page is a link ({links})")
        links = p.call("paperLinks", "It studied “Reflexive thematic analysis” (p. 1, `Studies/Course A/Reading.pdf`); still open.")
        check(links == "It studied [“Reflexive thematic analysis” (p. 1)](quote:1:Reflexive%20thematic%20analysis); still open.",
              f"…the page first and this paper's path after it: this paper's own quote, not a bare link to the file ({links})")
        links = p.call("paperLinks", "“Stress hotspots on the commute” (p. 1, `Studies/Course A/Other 2026.pdf`)")
        check("[“Stress hotspots on the commute” (Other 2026, p. 1)](pquote:1:" in links and "cite:" not in links,
              f"…another paper's, page first: a quote of that paper ({links})")
        links = p.call("paperLinks", "It says “stress (MOS) were found” (p. 1), plainly.")
        check(links.endswith("(quote:1:stress%20%28MOS%29%20were%20found), plainly."),
              f"…its own parentheses never close the link early ({links})")
        import urllib.parse
        p.call("openLink", "quote:1:" + urllib.parse.quote("Reflexive thematic analysis"))
        check(p.wait(lambda: pr()["flash"] > 0), f"…and opened, its words light where they are ({pr()})")
        p.call("openLink", "quote:1:" + urllib.parse.quote("words this paper never had"))
        check(p.wait(lambda: pr()["missed"] != ""), "…words that are not there are said to be missing")
        p.call("pageKey", KEY_3, CTRL | 0x08000000)
        check(p.wait(lambda: not pr()["room"] and pr()["shown"]), f"Ctrl+Alt+3 in the paper's room: the day's chat ({pr()})")
        p.call("pageKey", KEY_3, CTRL | 0x08000000)
        check(p.wait(lambda: pr()["room"] and pr()["shown"]), f"…and again: the paper's ({pr()})")
        p.call("paperKey", KEY_ESC, 0)
        check(p.wait(lambda: not pr()["shown"] and pd()["shown"]), "Esc on the marks closes the pane, the PDF stays")
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: pr()["picked"] == "" and pd()["shown"]), "…and Esc in the PDF lets go of the mark picked first")
        # The agent's pane as the middle moves (2026-11-22, the student's
        # rule): closed, it stays closed; open, it follows the middle — a
        # paper's chat beside a paper, a note's beside a note, the day's
        # beside a day; one the agent may not be given has the day's; words
        # typed and not sent keep it where it is; going where the middle
        # already is changes nothing in it. Following never takes the keys.
        pn = lambda: json.loads(p.call("pane"))
        make_pdf(course / "Second.pdf", "Commuting and stress, read again.")
        make_pdf(course / "Blank.pdf", "")
        (p.vault / "Personal").mkdir(exist_ok=True)
        make_pdf(p.vault / "Personal" / "Statement.pdf", "Balance carried forward.")
        reading_rel, second_rel = "Studies/Course A/Reading.pdf", "Studies/Course A/Second.pdf"
        p.call("dayType", "")                               # the name left in the box above, which would hold the pane
        p.call("openFile", second_rel, "false")
        check(p.wait(lambda: pd()["label"] == "Second" and pn()["fits"] == "room") and not pn()["open"] and pn()["here"] == "center",
              f"the pane closed, a paper opened: it stays closed ({pn()})")
        p.call("pageKey", KEY_3, CTRL)
        p.wait(lambda: pn()["room"] and pn()["here"] == "right")
        p.call("pageKey", KEY_3, CTRL | 0x08000000)         # in it, Ctrl+Alt+3: the day's chat
        p.wait(lambda: pn()["shown"] and not pn()["room"])
        p.call("pageKey", KEY_2, CTRL)                      # the keys back to the paper
        p.wait(lambda: pn()["here"] == "center")
        p.call("openFile", reading_rel, "false")
        check(p.wait(lambda: pd()["label"] == "Reading" and pn()["paperRoom"] and pn()["about"] == reading_rel and pn()["shown"])
              and pn()["here"] == "center",
              f"open on the day's chat, a paper opened: that paper's chat, the keys left on the paper ({pn()})")
        p.call("openFile", "Studies/Course A/Blank.pdf", "false")
        check(p.wait(lambda: pd()["label"] == "Blank" and pn()["fits"] == "day" and pn()["shown"] and not pn()["room"]),
              f"a PDF with no words: the day's chat beside it, never its own ({pn()})")
        p.call("openFile", second_rel, "false")
        p.wait(lambda: pn()["paperRoom"] and pn()["about"] == second_rel)
        p.call("openFile", "Personal/Statement.pdf", "false")
        check(p.wait(lambda: pd()["label"] == "Statement" and pn()["fits"] == "day" and pn()["shown"] and not pn()["room"]),
              f"…from a paper's chat, a private PDF: the day's ({pn()})")
        p.call("openFile", second_rel, "false")
        check(p.wait(lambda: pn()["paperRoom"] and pn()["about"] == second_rel and pn()["shown"]),
              f"…and a paper again: its chat ({pn()})")
        # Back to the paper already in the middle, Ctrl+[ in the chat's box
        # (seen 2026-11-22: it went to the page's back, opened the same
        # paper again and closed the pane): the pane as it was.
        p.call("pageKey", KEY_3, CTRL)
        p.wait(lambda: pn()["here"] == "right")
        if pr()["list"]:
            p.call("paperKey", KEY_TAB, 0)
        p.wait(lambda: not pr()["list"] and pn()["here"] == "right")
        p.call("pageKey", KEY_2, ALT2)                      # Ctrl+Alt+2: the dashboard, a step
        p.wait(lambda: panes()["center"] == "dash")
        p.call("pageKey", KEY_3, CTRL)
        p.wait(lambda: pn()["here"] == "right")
        steps = pn()["back"]
        check(p.call("dayKey", 0x5b, CTRL) == "true"         # Ctrl+[
              and p.wait(lambda: panes()["center"] == "note" and pn()["back"] == steps - 1)
              and p.wait(lambda: pn()["paperRoom"] and pn()["about"] == second_rel and pn()["shown"] and not pr()["list"], 3),
              f"Ctrl+[ in a paper's chat, back to the same paper: the chat stays open, as it was ({pn()}, {panes()})")
        p.call("pageKey", KEY_3, CTRL)
        p.wait(lambda: pn()["here"] == "right")
        # Words in the box, not sent: nothing switched under the hand.
        p.call("dayType", "half a thought")
        p.call("openFile", reading_rel, "false")
        check(p.wait(lambda: pd()["label"] == "Reading" and pn()["fits"] == "room")
              and p.wait(lambda: pn()["room"] and pn()["about"] == second_rel and not pn()["paperRoom"]
                         and pn()["words"] == "half a thought", 3),
              f"words typed in the paper's chat, another paper opened: the chat stays the first paper's ({pn()})")
        p.call("openFile", second_rel, "false")
        check(p.wait(lambda: pn()["paperRoom"] and pn()["about"] == second_rel and pn()["words"] == "half a thought"),
              f"…back on that paper, it is its room again, the words kept ({pn()})")
        p.call("dayType", "")
        p.call("pageKey", KEY_3, CTRL)                      # the keys to the pane…
        p.wait(lambda: pn()["here"] == "right")
        p.call("pageKey", KEY_3, CTRL | 0x08000000)         # …and Ctrl+Alt+3, the day's chat
        p.wait(lambda: pn()["shown"] and not pn()["room"])
        p.call("dayType", "about the day")
        p.call("openFile", reading_rel, "false")
        check(p.wait(lambda: pd()["label"] == "Reading" and pn()["fits"] == "room")
              and p.wait(lambda: pn()["shown"] and not pn()["room"] and pn()["words"] == "about the day", 3),
              f"…in the day's chat, a paper opened: still the day's ({pn()})")
        p.call("dayType", "")
        # Notes: a note from Files, a note marked private and a day, the one
        # chat (a note has no chat of its own since 2026-12-01). Closing the
        # paper is a move too.
        p.call("openFile", "Studies/Course A/Session 1.md", "false")
        check(p.wait(lambda: not pn()["room"] and pn()["note"] == "Studies/Course A/Session 1.md" and pn()["fits"] == "day" and pn()["shown"]),
              f"open, a note from Files opened: the one chat ({pn()})")
        p.call("openFile", "Studies/Course A/Locked.md", "false")
        check(p.wait(lambda: pn()["note"] == "Studies/Course A/Locked.md" and pn()["fits"] == "day" and pn()["shown"] and not pn()["room"]),
              f"…a note marked private: the day's ({pn()})")
        p.call("openFile", reading_rel, "false")
        p.wait(lambda: pn()["paperRoom"] and pn()["about"] == reading_rel)
        p.call("pageKey", KEY_2, CTRL)
        p.wait(lambda: pn()["here"] == "center")
        p.call("pdfKey", KEY_ESC, 0)                        # the paper closed: the note under it
        check(p.wait(lambda: not pd()["shown"] and pn()["fits"] in ("room", "day") and pn()["shown"] and pn()["follows"] is False)
              and (pn()["room"] == (pn()["fits"] == "room")),
              f"the paper closed, the pane open: it follows to the note under it ({pn()})")
        p.call("openDay", TODAY)
        check(p.wait(lambda: p.call("header").startswith(dt.date.today().strftime("%A")) and pn()["shown"] and not pn()["room"]),
              f"…a day: the day's chat ({pn()})")
        p.call("openFile", reading_rel, "false")
        p.wait(lambda: pn()["paperRoom"] and pn()["about"] == reading_rel)
        p.call("pageKey", KEY_BAR, CTRL)                    # closed, as before
        p.wait(lambda: not pn()["open"])
        p.call("pageKey", KEY_2, CTRL)
        p.wait(lambda: pd()["shown"] and pd()["here"] == "center")
        # Read today (plan.md item 15, step 3): the papers marked on the
        # calendar's day, under its deadlines; Enter opens one where it was
        # left. And a task linking a paper: Alt+Enter on its row opens it.
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        rt = lambda: json.loads(p.call("readToday"))
        p.call("keysToSidebar")
        check(p.wait(lambda: rt()["day"] == TODAY_ISO and "Reading · 1 highlight, 1 question" in rt()["rows"]),
              f"the sidebar's day lists the paper read that day, with its marks counted ({rt()})")
        for _ in range(3):
            if rt()["focus"] >= 0:
                break
            p.call("sideKey", 0x01000001, 0)                  # Tab
        check(rt()["focus"] == 0, f"Tab walks into it after the day's deadlines ({rt()})")
        p.call("sideKey", KEY_RETURN, 0)
        check(p.wait(lambda: pd()["shown"] and pd()["label"] == "Reading"), f"Enter opens it ({pd()['label']})")
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        if p.call("sidebarOpen") == "true":
            p.call("sidebar")
        today_note = p.daily / f"{TODAY}.md"
        kept_note = today_note.read_text()
        today_note.write_text(kept_note.rstrip("\n") + "\n- [ ] read [[Reading.pdf]] again\n")
        p.wait(lambda: "read [[Reading.pdf]] again" in p.call("text"))
        p.call("pageKey", KEY_2, CTRL)
        row = lambda: next((n for n, x in enumerate(json.loads(p.call("dashRows")))
                            if x.get("kind") == "task" and "again" in x.get("text", "")), -1)
        check(p.wait(lambda: row() >= 0, 10), "a task linking a paper is on the dashboard")
        p.call("dashFocus", str(row()))
        p.call("dashKey", KEY_RETURN, 0x08000000)              # Alt+Enter
        check(p.wait(lambda: pd()["shown"] and pd()["label"] == "Reading"),
              f"Alt+Enter on its row follows the link: the paper opens ({pd()['label']}, {p.call('hint')!r})")
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        today_note.write_text(kept_note)
        p.wait(lambda: "read [[Reading.pdf]] again" not in p.call("text"))
        if panes()["center"] != "note":
            p.call("pageKey", KEY_2, CTRL)
        p.wait(lambda: panes()["center"] == "note")
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: not pd()["shown"] and pd()["label"] != "Reading" and json.loads(p.call("files"))["filePath"] == ""
                     and "therapy appointment" in p.call("text")),
              f"Esc closes it, back to the note under it ({pd()})")
        # A waiting question in the project's list opens its paper on that
        # mark, and the next one picked moves to its own mark while the
        # paper is still open (2026-11-19: that second pick did nothing).
        from test_read import pdf as lined_pdf
        lined_pdf(course / "Asked.pdf", [["Stress is a reaction to a real threat."] + ["filler line"] * 40
                                         + ["Cycling lanes lower it a great deal."]])
        asked = "Studies/Course A/Asked.pdf"
        for words in ("Stress is a reaction", "Cycling lanes lower it"):
            subprocess.run([str(ROOT / "cli" / "longhand-read"), "mark", "--pdf", asked, "--page", "1", "--text", words,
                            "--kind", "q", "--tag", first_tag], capture_output=True, text=True, env=p.env, check=True)
        side_was = p.call("sidebarOpen")
        p.call("openProject", next(n for n, x in enumerate(json.loads(p.call("projects"))) if x.startswith(first_tag + "|")))
        asks = lambda: [r.split("|", 1)[1] for r in prows() if r.startswith("question|") and asked in r]
        check(p.wait(lambda: len(asks()) == 2), f"the project lists the paper's two waiting questions ({prows()})")
        q1, q2 = asks()
        p.call("projectPick", q1)
        p.call("projectOpenRow")
        check(p.wait(lambda: pd()["shown"] and pd()["label"] == "Asked" and mk()["picked"] == q1.rsplit(":", 1)[1]),
              f"the first opens the paper on its mark ({pd()['label']}, {mk()['picked']!r})")
        p.call("projectPick", q2)
        p.call("projectOpenRow")
        check(p.wait(lambda: mk()["picked"] == q2.rsplit(":", 1)[1] and pd()["label"] == "Asked"),
              f"…and the second, the paper open, moves to its own ({mk()['picked']!r})")
        p.call("projectPick", q1)
        p.call("projectOpenRow")
        check(p.wait(lambda: mk()["picked"] == q1.rsplit(":", 1)[1]), f"…and back to the first ({mk()['picked']!r})")
        p.call("leaveProject")
        if p.call("sidebarOpen") != side_was:
            p.call("sidebar")
        p.call("pdfKey", KEY_ESC, 0)
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        # Acronyms (plan.md item 18): hovered, one says what it stands for;
        # Enter goes to where the paper spells it out, Ctrl+[ comes back; `a`
        # lists them; one never spelled out is asked in the paper's chat.
        from test_read import pdf as lined_pdf
        lined_pdf(course / "Acronyms.pdf", [
            ["We measured heart rate variability (HRV) on bikes."],
            ["Nothing on this page but words."],
            ["HRV fell as the GPU ran.", "Another GPU ran too."]])
        ac = lambda: json.loads(p.call("pdfAcronyms"))
        p.call("setPointer", "off")
        p.call("openFile", "Studies/Course A/Acronyms.pdf", "false")
        check(p.wait(lambda: pd()["settled"] and "HRV=heart rate variability" in ac()["list"] and "GPU=?" in ac()["list"]),
              f"a paper's acronyms are read on opening: spelled out, and never ({ac()})")
        p.call("pdfKey", 0x01000011, 0)                    # End
        p.wait(lambda: ac()["page"] == 2)

        def view_rests():
            # The view where it stays: the same place read three times over.
            seen = [None]
            def still():
                now = pd()["at"]
                rest, seen[0] = now == seen[0], now
                return rest
            return p.wait(lambda: still() and still())

        def rest_on(a):
            # The pointer resting on it, off it first, once the view rests:
            # End, Enter and Ctrl+[ glide for 400 ms, and a word the pointer
            # is put on meanwhile slides from under it, so the page lets go
            # of it (2026-11-24: put there 200 ms after End, the word still
            # 20 to 30 px short of its place, it was let go of 10 times in
            # 12, now and then just after its tip showed). Again if it was
            # let go of all the same.
            for _ in range(6):
                view_rests()
                # Not written on this page (the paper left, its acronyms
                # gone): said by the check, the rest of the run goes on.
                r = next((x["r"] for x in ac()["spots"][2] if x["a"] == a), None)
                if r is None:
                    return False
                p.call("pdfHover", "2", "300", "400")
                p.wait(lambda: ac()["hover"] == "", 2)
                p.call("pdfHover", "2", str(r[0] + r[2] / 2), str(r[1] + r[3] / 2))
                if p.wait(lambda: ac()["hover"] == a and ac()["tip"], 2):
                    return True
            return False
        check(rest_on("HRV"), f"hovered, HRV says what it stands for ({ac()})")
        read_at = pd()["at"]
        same = lambda a: a and a["page"] == read_at["page"] and abs(a["frac"] - read_at["frac"]) < 0.05
        # Enter while it is under the pointer (rested on again if the page
        # let go of it meanwhile: Enter on nothing goes nowhere, and every
        # check after it failed with it, 2026-11-24).
        went, seen = False, []
        for _ in range(3):
            if ac()["hover"] != "HRV" and not rest_on("HRV"):
                continue
            seen.append((ac()["hover"], ac()["tip"]))
            p.call("pdfKey", KEY_RETURN, 0)
            if p.wait(lambda: ac()["page"] == 0 and ac()["back"] and ac()["flash"] == 1 and not ac()["tip"]):
                went = True
                break
        check(went, f"Enter: to page 1, where it is spelled out, lit a moment (before Enter {seen}; {ac()})")
        p.call("pdfKey", KEY_LBRACKET, CTRL)
        check(p.wait(lambda: same(pd()["at"]) and not ac()["back"] and pd()["shown"]),
              f"Ctrl+[: back to where it was read, the PDF still open ({pd()['at']}, read at {read_at})")
        p.call("pdfKey", 0x41, 0)                           # a
        p.call("pdfAcroType", "heart")
        check(p.wait(lambda: ac()["listing"] and ac()["choices"] == ["HRV"]),
              f"a: the paper's acronyms, narrowed by the words they stand for ({ac()})")
        p.call("pdfAcroEnter")
        check(p.wait(lambda: not ac()["listing"] and ac()["page"] == 0 and ac()["back"]), f"…Enter goes to it ({ac()})")
        p.call("pdfKey", KEY_LBRACKET, CTRL)
        check(p.wait(lambda: same(pd()["at"])), f"…and back again ({pd()['at']})")
        check(rest_on("GPU"), f"one never spelled out is hovered too ({ac()})")
        # Enter while it is under the pointer (rested on again if the page
        # let go of it meanwhile; what it was is said if it never asks).
        asked, seen = False, []
        for _ in range(3):
            if ac()["hover"] != "GPU" and not rest_on("GPU"):
                continue
            seen.append((ac()["hover"], ac()["tip"]))
            p.call("pdfKey", KEY_RETURN, 0)
            if p.wait(lambda: pr()["room"] and "“GPU”" in p.call("dayTurns"), 20):
                asked = True
                break
        check(asked, f"…and Enter asks the paper's chat what it stands for, as a guess "
                     f"(before Enter {seen}; {pr()}; {p.call('dayTurns')[:200]})")
        p.call("setPointer", "every")
        p.call("dayKey", KEY_ESC, 0)
        p.wait(lambda: pr()["list"])
        p.call("paperKey", KEY_ESC, 0)
        p.wait(lambda: not pr()["shown"])
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        # It opens again where it was left (PdfPlaces.js, pdfs.json): the
        # last page of four, then nothing kept once back at the top.
        KEY_HOME, KEY_END = 0x01000010, 0x01000011
        make_pdf(course / "Long reading.pdf", "Chapter one.", pages=4)
        places = p.state / "longhand" / "pdfs.json"
        long_rel = "Studies/Course A/Long reading.pdf"
        p.call("openFile", long_rel, "false")
        check(p.wait(lambda: pd()["ready"] and pd()["settled"] and pd()["pages"] == 4 and pd()["resumed"] is None),
              f"a PDF never opened before opens at its top ({pd()})")
        y0 = float(p.call("pdfWheel", "0"))
        check(float(p.call("pdfWheel", "-240")) > y0 + 50, "a mouse wheel scrolls it, its dragging turned off")
        p.call("pdfKey", KEY_HOME, 0)
        # End: as far down as it goes. The last page is shorter than the
        # window, so the top of the view rests in the page before it.
        p.call("pdfKey", KEY_END, 0)
        check(p.wait(lambda: (pd()["at"] or {}).get("page", 0) >= 2), f"End: the foot of it ({pd()})")
        # Where it rests once the glide is over: read while still gliding,
        # it was a place it only passed (the check below failed now and
        # then, 2026-11-22).
        seen_at = [None]
        def at_rest():
            now = pd()["at"]
            rest, seen_at[0] = now == seen_at[0], now
            return rest
        p.wait(lambda: at_rest() and at_rest())
        left = pd()["at"]
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: not pd()["shown"] and places.is_file()
                     and json.loads(places.read_text()).get(long_rel, {}).get("page") == left["page"]),
              f"closing it keeps its place in pdfs.json ({places.read_text() if places.is_file() else 'no file'})")
        p.call("openFile", long_rel, "false")
        check(p.wait(lambda: pd()["settled"] and (pd()["resumed"] or {}).get("page") == left["page"]
                     and (pd()["at"] or {}).get("page") == left["page"]
                     and abs((pd()["at"] or {}).get("frac", -1) - left["frac"]) < 0.05),
              f"opened again, it is back where it was left ({pd()}, left at {left})")
        p.call("pdfKey", KEY_HOME, 0)
        check(p.wait(lambda: (pd()["at"] or {}).get("page") == 0 and (pd()["at"] or {}).get("frac") == 0), f"Home: the top ({pd()})")
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: not pd()["shown"] and places.is_file() and long_rel not in json.loads(places.read_text())),
              "left at its top, nothing is kept for it")
        # A jump lands on its page after the PDF is made larger far down
        # (2026-11-22: a quote on page 14, clicked, went to page 16, the
        # foot saying 14; the fit to the text after opening where it was
        # left did it). Both a page the view holds and one it does not.
        make_pdf(course / "Twenty pages.pdf", "Chapter one.", pages=20)
        p.call("openFile", "Studies/Course A/Twenty pages.pdf", "false")
        check(p.wait(lambda: pd()["ready"] and pd()["settled"] and pd()["pages"] == 20), f"a PDF of twenty pages ({pd()})")
        laid_at = lambda i: float(p.call("pdfLaidAt", i))
        p.call("pdfJump", 16, 100)
        check(p.wait(lambda: abs(laid_at(16) - 100) < 3), f"a jump to page 17 ({laid_at(16)}, {pd()['at']})")
        p.call("pdfPinch", "1.15")
        check(p.wait(lambda: abs(pd()["zoom"] - 1.15) < 0.01 and (pd()["at"] or {}).get("page") == 16),
              f"made larger there, still on page 17 ({pd()})")
        for page_index, y, said in ((15, 300, "the page before"), (13, 200, "two pages back"), (2, 150, "far back"),
                                    (13, 200, "far on again")):
            p.call("pdfJump", page_index, y)
            check(p.wait(lambda: abs(laid_at(page_index) - y) < 3 and (pd()["at"] or {}).get("page") == page_index),
                  f"…a jump to page {page_index + 1} ({said}) lands there, as the foot says "
                  f"({laid_at(page_index)} pt down it, wanted {y}; {pd()['at']})")
        # The view lays every page where the heights before it add up to, at
        # any size (Longhand's own view, 2026-11-22: Qt's guessed, and kept
        # stale places after a rescale far down).
        tops = lambda: json.loads(p.call("pdfTops"))
        check(tops()["worst"] < 0.5 and abs(tops()["height"] - tops()["want"]) < 0.5,
              f"every page is laid where the pages' heights put it ({tops()})")
        p.call("pdfKey", 0x2B, 0)                           # +
        check(p.wait(lambda: abs(pd()["zoom"] - 1.15 * 1.2) < 0.01) and tops()["worst"] < 0.5,
              f"…made larger again, still ({tops()})")
        # A pinch keeps the words under the fingers under them, each step of
        # the way, and nothing moves when they lift (Qt's scaled one page
        # alone, then laid them all out again and centred them a moment
        # later).
        fx, fy = pd()["width"] * 0.4, 260
        seen = json.loads(p.call("pdfPinchAt", "1.3", fx, fy))
        check(all(s["page"] == seen[0]["page"] and abs(s["x"] - seen[0]["x"]) < 0.5 and abs(s["y"] - seen[0]["y"]) < 0.5
                  for s in seen), f"a pinch: what is under the fingers stays under them ({seen[0]} → {seen[1:]})")
        time.sleep(0.6)
        lifted = json.loads(p.call("pdfUnder", fx, fy))
        check(lifted["page"] == seen[0]["page"] and abs(lifted["x"] - seen[0]["x"]) < 0.5 and abs(lifted["y"] - seen[0]["y"]) < 0.5
              and abs(pd()["zoom"] - 1.15 * 1.2 * 1.3) < 0.01,
              f"…and once they lift, nothing moves, the size taken as the zoom ({lifted}, zoom {pd()['zoom']:.3f})")
        seen = json.loads(p.call("pdfPinchAt", str(1 / 1.3), fx, 500))
        check(all(abs(s["y"] - seen[0]["y"]) < 0.5 for s in seen), f"…pinched smaller too ({seen[0]} → {seen[-1]})")
        check(tops()["worst"] < 0.5, f"…every page still where its height puts it ({tops()})")
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        # Ctrl+F (2026-11-17): every place the words are, loosely, listed;
        # Enter goes on from where it is read, Esc leaves the view there
        # and Ctrl+[ goes back. The page said in the foot follows the view.
        from test_read import pdf as lined_pdf
        lined_pdf(course / "Bikes.pdf", [["Stress on bikes", "Riders felt stress at the junc-", "tion near the bridge."],
                                        ["The bridge again: stress rose.", "Nothing else here."],
                                        ["A last stress, at the end.", "Coda."]])
        fd = lambda: json.loads(p.call("pdfFound"))
        p.call("openFile", "Studies/Course A/Bikes.pdf", "false")
        check(p.wait(lambda: pd()["settled"] and pd()["pages"] == 3 and fd()["page"] == 0), f"a paper of three pages, at its first ({fd()})")
        p.call("pdfKey", 0x46, CTRL)                        # Ctrl+F
        check(p.wait(lambda: fd()["finding"] and fd()["focus"]), f"Ctrl+F: the find bar, the keys in it ({fd()})")
        p.call("pdfFind", "stress")
        check(p.wait(lambda: fd()["total"] == 4 and fd()["at"] == 0 and fd()["count"] == "1 of 4"),
              f"typed, every place is found, any case, the first shown ({fd()})")
        for _ in range(2):
            p.call("pdfFindKey", KEY_RETURN, 0)
        check(p.wait(lambda: fd()["at"] == 2 and fd()["page"] == 1), f"Enter, Enter: the third, on page 2, the page said ({fd()})")
        p.call("pdfFindKey", KEY_RETURN, SHIFT)
        check(p.wait(lambda: fd()["at"] == 1), f"Shift+Enter: the one before ({fd()})")
        for _ in range(3):
            p.call("pdfFindKey", KEY_RETURN, 0)
        check(p.wait(lambda: fd()["at"] == 0 and "from the top" in fd()["said"]), f"past the last, from the top again ({fd()})")
        p.call("pdfFind", "junction")
        check(p.wait(lambda: fd()["for"] == "junction" and fd()["hits"] == ["0:junc-tion"]),
              f"a word a line broke with a hyphen is found ({fd()})")
        p.call("pdfFind", "Stress")
        check(p.wait(lambda: fd()["for"] == "Stress" and fd()["total"] == 1 and fd()["cased"] and "capitals count" in fd()["says"]),
              f"a capital typed: the case counts ({fd()})")
        p.call("pdfFind", "zebra")
        check(p.wait(lambda: fd()["for"] == "zebra" and fd()["count"] == "none" and "not in this paper" in fd()["says"]),
              f"nothing found says so ({fd()})")
        p.call("pdfFind", "bridge")
        check(p.wait(lambda: fd()["total"] == 2 and fd()["at"] == 0), f"…typed again, found again ({fd()})")
        p.call("pdfFindKey", KEY_RETURN, 0)
        check(p.wait(lambda: fd()["at"] == 1 and fd()["page"] == 1), f"Enter: the second, on page 2 ({fd()})")
        p.call("pdfFindKey", KEY_ESC, 0)
        check(p.wait(lambda: not fd()["finding"] and fd()["total"] == 0 and fd()["back"] is not None and fd()["page"] == 1),
              f"Esc: the bar goes, the view stays where it was found, the way back kept ({fd()})")
        p.call("pdfKey", KEY_LBRACKET, CTRL)
        check(p.wait(lambda: fd()["page"] == 0 and (fd()["here"] or {}).get("frac", 1) < 0.05 and fd()["back"] is None),
              f"Ctrl+[: back to where the reading was ({fd()})")
        # Shift+Esc: closed, back where the reading was, at once (2026-11-27).
        p.call("pdfKey", 0x46, CTRL)                        # Ctrl+F
        p.call("pdfFind", "bridge")
        p.wait(lambda: fd()["total"] == 2 and fd()["at"] == 0)
        p.call("pdfFindKey", KEY_RETURN, 0)
        p.wait(lambda: fd()["at"] == 1 and fd()["page"] == 1)
        p.call("pdfFindKey", KEY_ESC, SHIFT)
        check(p.wait(lambda: not fd()["finding"] and fd()["page"] == 0 and fd()["back"] is None),
              f"Shift+Esc: the bar goes, back where the reading was, no way back kept ({fd()})")
        p.call("pdfKey", KEY_END, 0)
        check(p.wait(lambda: fd()["page"] == 2), f"the page said follows the view, not Qt's last jump ({fd()})")
        p.call("pdfKey", 0x01000016, 0)                     # PgUp
        check(p.wait(lambda: fd()["page"] == 1), f"PgUp: the page before the one read ({fd()})")
        p.call("pdfKey", KEY_HOME, 0)
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        # Fitted by its text (plan.md item 15, 2026-11-15): a paper's
        # margins out of view, the text across the column; `0` switches to
        # the whole page and back.
        from test_read import pdf as lined_pdf
        lined_pdf(course / "Paper.pdf", [[f"line {i} of a paper set in the middle of its page" for i in range(30)]] * 2)
        p.call("openFile", "Studies/Course A/Paper.pdf", "false")
        # Its text runs from 72 pt to 294 of 612: about the page's middle
        # (306) the farther side is 234 pt, and 14 are kept beside it.
        want = lambda: (pd()["width"] / 2) / (306 - 72 + 14)
        check(p.wait(lambda: pd()["ready"] and pd()["settled"] and pd()["span"] is not None
                     and abs(pd()["scale"] - want()) < 0.01),
              f"a paper is fitted by its text, about the page's middle ({pd()})")
        fitted = pd()["scale"]
        # Centred as it stands: the view's column measured at this size, not
        # the one before (2026-11-19: the text's page, wider than the
        # column, stood against its left and its right side was cut).
        centred = lambda: (abs(pd()["cw"] - max(pd()["width"], pd()["pageW"])) < 30 and abs(pd()["x"] - pd()["centredX"]) < 2
                           and (pd()["whole"] or pd()["x"] > 20))
        check(p.wait(centred), f"…its page's middle in the column's middle, the text in view ({pd()})")
        p.call("pdfKey", 0x30, 0)                           # 0
        check(p.wait(lambda: pd()["whole"] and pd()["scale"] < fitted * 0.95),
              f"0: the whole page, smaller ({fitted:.2f} → {pd()['scale']:.2f})")
        check(p.wait(centred), f"…centred too ({pd()})")
        p.call("pdfKey", 0x30, 0)
        check(p.wait(lambda: not pd()["whole"] and abs(pd()["scale"] - fitted) < 0.01), "0 again: its text")
        check(p.wait(centred), f"…centred again ({pd()})")
        # A jump glides up or down only (2026-11-19): Qt's own jump slid the
        # page sideways to its left edge after it had been centred, its
        # right side cut off beside the chat.
        p.call("pdfKey", KEY_END, 0)
        seen, until = [], time.time() + 0.9
        while time.time() < until:
            d = pd()
            seen.append((round(d["x"], 1), round(d["centredX"], 1), d["at"]["page"], d["at"]["frac"]))
        check(p.wait(lambda: pd()["at"]["page"] == 1 and pd()["at"]["frac"] < 0.02), f"End: the last page's top ({pd()['at']})")
        # …and with the shell's Reduce Motion on (Hyprland's animations off,
        # as on this test's own desktop) it is a jump, as every glide is then.
        if p.call("reduceMotion") == "true":
            check(not any(pg == 0 and fr > 0.05 for _, _, pg, fr in seen[1:]), f"…jumped, motion reduced ({seen[:8]})")
        else:
            check(any(pg == 0 and fr > 0.05 for _, _, pg, fr in seen), f"…glided to, not jumped ({seen[:8]})")
        check(all(abs(x - c) < 2 for x, c, _, _ in seen), f"…the page centred all the way ({seen[:8]})")
        p.call("pdfKey", KEY_HOME, 0)
        p.wait(lambda: pd()["at"]["page"] == 0 and pd()["at"]["frac"] < 0.02)
        # Ctrl and the wheel sizes it, as = and -; a pinch (Qt's own) is
        # taken as the zoom too, so the next fit keeps it.
        p.call("pdfCtrlWheel", "240")
        check(p.wait(lambda: abs(pd()["zoom"] - 1.21) < 0.01 and abs(pd()["scale"] - fitted * 1.21) < 0.02),
              f"Ctrl+wheel up: larger ({pd()['zoom']:.2f}, {pd()['scale']:.2f})")
        p.call("pdfCtrlWheel", "-240")
        check(p.wait(lambda: abs(pd()["zoom"] - 1) < 0.01), f"…and down: back ({pd()['zoom']:.2f})")
        p.call("pdfPinch", "1.5")
        check(p.wait(lambda: abs(pd()["zoom"] - 1.5) < 0.01), f"a pinch: its size taken as the zoom ({pd()['zoom']:.2f})")
        p.call("pdfFit")
        check(p.wait(lambda: abs(pd()["scale"] - fitted * 1.5) < 0.02), f"…kept through a fit ({pd()['scale']:.2f})")
        p.call("pdfKey", 0x30, 0)                           # 0
        check(p.wait(lambda: abs(pd()["zoom"] - 1) < 0.01 and abs(pd()["scale"] - fitted) < 0.01), "…and 0 fits it again")
        # A scan (plan.md item 15, step 5): no words of its own; r reads it
        # into a copy with words, which takes its place; then a drag
        # selects in it and m marks it, as in any paper.
        if all(shutil.which(x) for x in ("magick", "pdftoppm", "tesseract", "qpdf")):
            p.call("pdfKey", KEY_ESC, 0)
            p.wait(lambda: not pd()["shown"])
            lined_pdf(p.tmp / "typed.pdf", [["Reflexive thematic analysis is a method", "for finding patterns of meaning in data."]])
            subprocess.run(["pdftoppm", "-r", "150", "-png", "-singlefile", str(p.tmp / "typed.pdf"), str(p.tmp / "scanpage")], check=True)
            subprocess.run(["magick", str(p.tmp / "scanpage.png"), "-units", "PixelsPerInch", "-density", "150", str(course / "Scan.pdf")], check=True)
            sc = lambda: json.loads(p.call("pdfScan"))
            p.call("openFile", "Studies/Course A/Scan.pdf", "false")
            check(p.wait(lambda: pd()["ready"] and sc()["scanned"] and sc()["ocrable"] and not sc()["text"]),
                  f"a scan opens, said to have no words, r offered ({sc()})")
            p.call("pdfKey", 0x52, 0)                       # r
            check(p.wait(lambda: sc()["ocr"] != "" and sc()["text"] and sc()["progress"] is None, 60),
                  f"r reads it: a copy with words takes its place ({sc()})")
            check(p.wait(lambda: pd()["ready"] and sc()["url"].endswith(".pdf") and "reading/ocr" in sc()["url"]), "…the copy is what is shown")
            p.wait(lambda: mk()["dressed"] >= 1, 10)
            time.sleep(1)
            p.call("pdfDrag", "0", "73", "69", "200", "69")
            check(p.wait(lambda: mk()["selected"] != ""), f"…its words can be selected ({mk()['selected']!r})")
            p.call("pdfKey", 0x4D, 0)                       # m
            check(p.wait(lambda: len(mk()["read"]["marks"]) == 1 and mk()["read"]["marks"][0]["placed"]),
                  f"…and marked ({mk()['read']['marks']})")
            p.wait(lambda: not json.loads(p.call("pdfAsk"))["asking"] or p.call("pdfChooseProject", "") is not None)
            p.call("pdfKey", KEY_ESC, 0)
            p.wait(lambda: not pd()["shown"])
            p.call("openFile", "Studies/Course A/Paper.pdf", "false")
            p.wait(lambda: pd()["ready"] and pd()["label"] == "Paper")
        else:
            print("skip a scan read (magick, pdftoppm, tesseract or qpdf missing)")
        # Dark pages (plan.md item 15, step 4): i, kept for this paper.
        check(not pd()["dark"] and not pd()["darkDrawn"], "a paper opens as printed")
        p.call("pdfKey", 0x49, 0)                           # i
        check(p.wait(lambda: pd()["dark"] and pd()["darkDrawn"]), f"i: its pages in the theme's colours ({pd()})")
        p.call("pdfKey", KEY_ESC, 0)
        p.wait(lambda: not pd()["shown"])
        p.call("openFile", "Studies/Course A/Paper.pdf", "false")
        check(p.wait(lambda: pd()["ready"] and pd()["dark"] and pd()["darkDrawn"]), "…kept: opened again, it is dark")
        p.call("pdfKey", 0x49, 0)
        check(p.wait(lambda: not pd()["dark"] and not pd()["darkDrawn"]), "i again: as printed")
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: not pd()["shown"]), "…and Esc closes it")
        # The read view (step 4): a picture by name, a link followed to its
        # heading and back, a table drawn as one block.
        att = p.vault / "_Attachments"
        att.mkdir(exist_ok=True)
        import base64
        (att / "board.png").write_bytes(base64.b64decode(
            "iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAYAAAD0In+KAAAAEUlEQVR4nGP4z8DwHwQZGBgAJ+wE/Fa3oGAAAAAASUVORK5CYII="))
        (course / "Themes.md").write_text("# Themes\n\n## Built\n\nThemes are built, not found.\n")
        (course / "Links.md").write_text("# Links\n\n![[board.png]]\n\nSee [[Themes#Built|how themes are made]].\n\n"
                                         "| a | b |\n|---|---|\n| 1 | 2 |\n")
        p.call("openFile", "Studies/Course A/Links.md", "false")
        check(p.wait(lambda: json.loads(p.call("rowKinds"))[2] == "image" and "table" in json.loads(p.call("rowKinds"))),
              f"a picture's line and a table's lines are drawn as such ({p.call('rowKinds')})")
        img = lambda: json.loads(p.call("imageShown", 2))
        check(p.wait(lambda: (img() or {}).get("src", "").endswith("_Attachments/board.png") and (img() or {}).get("natural") == {"w": 2, "h": 1}),
              f"![[board.png]] is found by name, its size read from the file ({img()})")
        check(img()["width"] == 2, f"…and never drawn larger than it is ({img()})")
        at = p.call("text").index("how themes")
        p.call("cursor", at)
        # Alt+Enter peeks first (1A, 2026-12-06); Enter in its card opens it
        # here (Alt+Enter again: in a tab, the peek pass, 2026-12-07).
        p.call("pageKey", KEY_RETURN, 0x08000000)          # Alt+Enter
        check(p.wait(lambda: (json.loads(p.call("peek") or "null") or {}).get("name") == "Themes"),
              f"Alt+Enter peeks at the link's note ({p.call('peek')})")
        p.call("pageKey", KEY_RETURN, 0)                   # Enter in the card
        check(p.wait(lambda: fs()["filePath"] == "Studies/Course A/Themes.md" and p.call("cursorLine") == "2"),
              f"…Enter in its card follows the link, to its heading ({fs()['filePath']}, line {p.call('cursorLine')})")
        p.call("pageKey", 0x01000012, CTRL | 0x08000000)    # Ctrl+Alt+Left
        check(p.wait(lambda: fs()["filePath"] == "Studies/Course A/Links.md" and p.call("cursorAt") == str(at)),
              f"Ctrl+Alt+←: back where the link was, the cursor at it ({fs()['filePath']}, {p.call('cursorAt')})")
        p.call("openFile", "agents/longhand/knowledge/about-you.md", "true")
        check(p.wait(lambda: fs()["readOnly"] and "What the agent keeps." in p.call("text")), "the agent's file opens to read")
        p.call("cursorEnd")
        p.call("type", " typed")
        time.sleep(0.8)
        check((kept / "about-you.md").read_text() == "What the agent keeps.\n" and "typed" not in p.call("text"),
              "…and nothing typed reaches it")
        p.call("pageKey", 0x48, CTRL)                      # Ctrl+H
        check(p.wait(lambda: fs()["dayNote"] and fs()["filePath"] == ""), f"Ctrl+H: home to today ({fs()})")
        check(not nt()["askable"], "today has no \"ask about this note\": the day conversation reads it already")
        # One history (slice 4 of docs/keys-proposal.md): Ctrl+[ and Ctrl+]
        # go back and on through whatever the middle showed: a file, the
        # dashboard, a day.
        KEY_LB, KEY_RB = 0x5b, 0x5d
        p.call("pageKey", KEY_LB, CTRL)
        check(p.wait(lambda: fs()["filePath"] == "agents/longhand/knowledge/about-you.md"),
              f"Ctrl+[: back to the file Ctrl+H left ({fs()['filePath']!r})")
        p.call("pageKey", KEY_RB, CTRL)
        check(p.wait(lambda: fs()["dayNote"] and fs()["filePath"] == ""), f"Ctrl+]: on again, to today ({fs()})")
        p.call("pageKey", KEY_2, CTRL)
        check(p.wait(lambda: panes()["center"] == "dash"), f"Ctrl+2: the dashboard ({panes()})")
        p.call("dashKey", KEY_LB, CTRL)
        check(p.wait(lambda: panes()["center"] == "note" and fs()["dayNote"]), f"Ctrl+[ on the dashboard: back to the note ({panes()})")
        p.call("pageKey", KEY_RB, CTRL)
        check(p.wait(lambda: panes()["center"] == "dash"), f"…Ctrl+]: the dashboard again ({panes()})")
        p.call("dashKey", KEY_ESC, 0)
        p.wait(lambda: panes()["center"] == "note")
        today_label = fs()["label"]
        p.call("pageKey", KEY_LB, ALT)                     # Alt+[: the day before with a note
        check(p.wait(lambda: fs()["label"] != today_label), f"Alt+[: the day before ({fs()['label']!r})")
        p.call("pageKey", KEY_LB, CTRL)
        check(p.wait(lambda: fs()["label"] == today_label and panes()["center"] == "note"),
              f"…Ctrl+[: back to today, not to the dashboard Esc closed first ({fs()['label']!r}, {panes()})")
        p.call("pageKey", KEY_LB, CTRL)
        check(p.wait(lambda: panes()["center"] == "dash"), f"…and Ctrl+[ again: the dashboard, the step before ({panes()})")
        yday_note = p.daily / f"{YDAY}.md"
        yday_note.write_text(yday_note.read_text().rstrip("\n") + "\n\n- [ ] a task from the day before\n")
        p.call("dashKey", KEY_ESC, 0)
        p.wait(lambda: panes()["center"] == "note")
        p.call("pageKey", KEY_2, CTRL)
        def other_row():
            return next((n for n, r in enumerate(json.loads(p.call("dashRows")))
                         if r.get("kind") == "task" and r.get("text") == "a task from the day before"), -1)
        check(p.wait(lambda: panes()["center"] == "dash" and other_row() >= 0), "a task on another day, to go to")
        other = other_row()
        p.call("dashFocus", other)
        p.call("dashKey", KEY_RETURN, 0x02000000)            # Shift+Enter
        check(p.wait(lambda: panes()["center"] == "note" and fs()["label"] != today_label), f"Shift+Enter: its line, on its day ({fs()['label']!r})")
        p.call("pageKey", KEY_LB, CTRL)
        check(p.wait(lambda: panes()["center"] == "dash"),
              f"…one Ctrl+[: the dashboard, the move made of two (closing it, opening the day) one step ({panes()}, {fs()['label']!r})")
        p.call("dashKey", KEY_ESC, 0)
        p.open_fresh()
        check(fs()["space"] == "time" and not fs()["open"], "a fresh open lands on Time, the sidebar closed")

        # 12w. the agent's pane sized by hand (2026-11-22,
        # docs/explorations/chat-width): Alt+Z flips reading ↔ discussing,
        # Alt+Shift+←/→ nudge the edge, a drag sets it; each split is kept
        # per screen width and per middle (a paper apart from a note); a
        # paper keeps a readable column for the keys, a drag goes under it.
        # Too narrow for both: one at a time, following the keys.
        ALT = 0x08000000
        ps = lambda: json.loads(p.call("paneSize"))
        widths = p.state / "longhand" / "pane-widths.json"
        p.resize(1150, 850)
        p.call("openFile", reading_rel, "false")
        p.wait(lambda: json.loads(p.call("pdf"))["settled"], 10)
        p.call("pageKey", KEY_3, CTRL)
        check(p.wait(lambda: ps()["right"] == "day" and ps()["kind"] == "paper" and not ps()["alone"]),
              f"beside a paper, the agent's pane opens on reading ({ps()})")
        w0, st = ps()["width"], ps()
        check(st["split"] == "reading" and st["sizable"], f"…in the reading split ({st})")
        check(p.call("pageKey", KEY_Z, ALT) == "true" and p.wait(lambda: ps()["split"] == "discussing"), "Alt+Z: discussing")
        st = ps()
        check(st["width"] >= w0 and st["room"] - st["width"] >= min(st["floor"], st["room"] - w0),
              f"…the chat wider, the paper never under its readable floor by a key ({st})")
        wide = st["width"]
        p.call("pageKey", KEY_LEFT, ALT | SHIFT)
        check(ps()["width"] == wide, f"Alt+Shift+← at the paper's floor: no wider ({ps()})")
        p.call("pageKey", KEY_RIGHT, ALT | SHIFT)
        check(p.wait(lambda: ps()["width"] < wide), f"Alt+Shift+→: narrower ({ps()})")
        narrower = ps()["width"]
        check(p.wait(lambda: widths.is_file() and json.loads(widths.read_text())[st["screen"]]["paper"]["discussing"] == narrower),
              f"…kept for this screen and a paper ({widths.read_text() if widths.is_file() else 'no file'})")
        p.call("paneDrag", "300")
        st = ps()
        check(st["room"] - st["width"] < st["floor"] and st["width"] <= st["ceiling"],
              f"a drag goes under the paper's floor, never past what the chat can use ({st})")
        check(p.call("pageKey", KEY_Z, ALT) == "true" and p.wait(lambda: ps()["split"] == "reading" and ps()["width"] == w0),
              f"Alt+Z: back to reading, where it was ({ps()})")
        check(p.call("pageKey", KEY_Z, ALT) == "true" and p.wait(lambda: ps()["width"] == st["width"]),
              f"…and discussing again keeps where the drag left it ({ps()})")
        p.call("pageKey", KEY_Z, ALT)
        # The split's word pointed at (2026-12-02): a dashed line where the
        # other split would put the edge, and the flip puts it there.
        pv = lambda: json.loads(p.call("splitPreview"))  # noqa: E731
        check(ps()["split"] == "reading" and not pv()["on"], f"at rest, no preview ({pv()})")
        p.call("splitPeek", "true")
        st = pv()
        check(st["on"] and st["other"] == "discussing" and st["at"] < st["now"],
              f"the word pointed at while reading: the edge previewed to the left, in the paper ({st})")
        p.call("splitPeek", "false")
        check(p.wait(lambda: not pv()["on"]), "…and gone when the hand leaves")
        p.call("pageKey", KEY_Z, ALT)
        check(p.wait(lambda: ps()["split"] == "discussing" and abs(pv()["now"] - st["at"]) <= 1),
              f"…Alt+Z puts the edge where the preview drew it ({pv()}, {ps()})")
        p.call("splitPeek", "true")
        back = pv()
        check(back["on"] and back["other"] == "reading" and back["at"] > back["now"],
              f"pointed at while discussing: the edge previewed to the right, in the chat ({back})")
        p.call("splitPeek", "false")
        p.call("pageKey", KEY_Z, ALT)
        check(p.wait(lambda: ps()["split"] == "reading" and abs(pv()["now"] - back["at"]) <= 1), f"…and back ({pv()})")
        # Too narrow for the paper's floor and the pane's least: one at a
        # time, the other waiting in a strip at its edge (the carousel of
        # 2026-12-06 went with the review of 2026-12-07: tabs are the one
        # model, and here they take turns). Alt+Z has no split to flip.
        p.resize(701, 850)
        p.call("openFile", reading_rel, "false")
        p.wait(lambda: json.loads(p.call("pdf"))["settled"], 10)
        p.call("pageKey", KEY_3, CTRL)
        check(p.wait(lambda: ps()["alone"] and ps()["right"] == "day" and not ps()["tucked"] and panes()["here"] == "right"),
              f"a narrow window beside a paper: the chat alone, over it ({ps()})")
        p.call("splitPeek", "true")
        check(not json.loads(p.call("splitPreview"))["on"], "…its word pointed at draws no edge: there is no split")
        p.call("splitPeek", "false")
        check(p.call("pageKey", KEY_Z, ALT) == "true" and not ps()["tucked"] and "the chat" in p.call("hint"),
              f"Alt+Z: nothing moves, the keys that do are said ({p.call('hint')!r})")
        check(p.call("pageKey", KEY_LEFT, ALT) == "true" and p.wait(lambda: ps()["tucked"] and panes()["here"] == "center"),
              f"Alt+←: the paper, the chat waiting in its strip ({ps()})")
        check(p.call("pageKey", KEY_3, CTRL) == "true" and p.wait(lambda: not ps()["tucked"] and panes()["here"] == "right"),
              f"…and Ctrl+3: the chat again ({ps()})")
        p.call("closePanes")
        p.open_fresh()

        # 12z. hover hints (docs/hints.md): a key puts them away, a modifier
        # alone does not; a click names its key once a day, never a list's
        # Enter, never a key already used.
        KEY_CTRL, KEY_A, KEY_H, KEY_BACKSLASH = 0x01000021, 0x41, 0x48, 0x5c
        p.call("hand")
        p.call("keyPage", KEY_CTRL, CTRL)
        check(p.call("handOn") == "true", "holding Ctrl alone keeps the hover hints")
        p.call("keyPage", KEY_A, 0)
        check(p.call("handOn") == "false", "…a key puts them away until the hand moves the mouse")
        today_key = json.loads(p.call("keysOf", "today"))[0]
        p.call("untaught")      # the suite has pressed Ctrl+H often enough to know it
        p.call("clearHint")
        p.call("mouseDid", "today")
        check(p.call("hint") == "next time: " + today_key, f"a click on today names its key ({p.call('hint')!r})")
        p.call("clearHint")
        p.call("mouseDid", "today")
        check(p.call("hint") == "", "…once a day")
        p.call("mouseDid", "listOpen")
        check(p.call("hint") == "", "a list's Enter is never named")
        for _ in range(4):
            p.call("keyPage", KEY_BACKSLASH, CTRL)
        p.call("mouseDid", "sidebar")
        check(p.call("hint") == "", "a key used three times is not named again")
        KEY_CTRL_ALONE = 0x01000021
        p.call("keyPage", KEY_CTRL_ALONE, CTRL)
        check(p.wait(lambda: p.call("ctrlShown") == "true", 3), "Ctrl held a moment shows its keys")
        check(p.call("ctrlKey", "checkbox") == "L" and p.call("ctrlKey", "pin") == ("Ctrl+F" if MAC_KEYS else "Alt+P") and p.call("ctrlKey", "dashDone") == "L",
              f"…each the rest of its key after Ctrl ({p.call('ctrlKey', 'pin')!r})")
        check(any(i["words"] == "every key" for i in json.loads(p.call("ctrlStrip"))), "…and the strip names the rest")
        p.call("keyPage", KEY_A, 0)
        check(p.call("ctrlShown") == "false", "…another key puts them away")
        taught = p.state / "longhand" / "taught.json"
        check(p.wait(lambda: json.loads(taught.read_text())["today"]["said"] == TODAY_ISO
                     and json.loads(taught.read_text())["sidebar"]["keys"] >= 3),
              "…kept in the state folder (taught.json)")

        # 12y. export as a PDF (ExportSheet.qml; plan.md item 13): Ctrl+Shift+E
        # in a section lists its blocks in the note's place, a checkbox out;
        # Space, L and the title change what is written; Enter writes it to
        # Settings' folder and opens it where the note was.
        KEY_E, KEY_L, KEY_SPACE, KEY_DOWN, KEY_RETURN, KEY_ESC = 0x45, 0x4c, 0x20, 0x01000015, 0x01000004, 0x01000000
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "# Diary #studio\n- [ ] hand it in\n## What happened\n"
                                             "We met twice.\n\n# Other\nNot this.\n")
        p.wait(lambda: "We met twice." in p.call("text"))
        before = p.call("text")
        p.call("cursor", p.offset_of_line(p.line_of("We met twice.")))

        def ex():
            return json.loads(p.call("exportState"))
        check(p.call("keyPage", KEY_E, CTRL | SHIFT) == "true"
              and p.wait(lambda: ex()["open"] and not ex()["busy"] and len(ex()["rows"]) > 0, 15),
              f"Ctrl+Shift+E opens the export with the section's blocks ({ex()})")
        e = ex()
        check(e["title"] == "Diary" and [r["text"] for r in e["rows"]] == ["- [ ] hand it in", "## What happened", "We met twice."],
              f"…titled by its upmost heading, without the next section ({e['title']!r}, {[r['text'] for r in e['rows']]})")
        check([r["in"] for r in e["rows"]] == [False, True, True] and e["rows"][0]["why"] == "a checkbox" and e["words"] == 3,
              f"…the checkbox out and why, the words counted ({e['words']})")
        check(e["here"] == "center" and json.loads(p.call("pdf"))["shown"] is False, "…in the note's place, with the keys")
        check([r["show"] for r in e["rows"]] == ["- [ ] hand it in", "What happened", "We met twice."],
              f"…each row the words that go, without the marks ({[r['show'] for r in e['rows']]})")
        check(e["canWrite"] == (e["missing"] == "") and e["target"].replace("\\", "/").endswith("Downloads/Diary.pdf") and not e["replaces"],
              f"…and the footer names the file it will write ({e['target']!r})")
        check(re.search(re.escape(f"{TODAY}.md") + r":\d+$", p.call("exportPath")) is not None,
              f"Ctrl+Shift+C there: the note it reads, at the block's line ({p.call('exportPath')!r})")
        p.call("exportKey", KEY_SPACE, 0)
        check(ex()["rows"][0]["in"] and ex()["words"] == 6, f"Space puts the checkbox in, and its words count ({ex()['words']})")
        p.call("exportKey", KEY_SPACE, 0)
        p.call("exportKey", KEY_DOWN, 0)
        check(ex()["focus"] == 1, "↓ moves to the next block")
        p.call("exportKey", KEY_L, 0)
        check(ex()["look"] == "omarchy", "L: the Omarchy look")
        p.call("exportKey", KEY_L, 0)
        check(ex()["look"] == "minimal", "…and back to minimal")
        # W steps through the kinds of file (2026-12-08): PDF, Word, a .zip
        # for Overleaf, and back; the footer names each.
        KEY_W = 0x57
        kinds = []
        for _ in range(3):
            p.call("exportKey", KEY_W, 0)
            kinds.append((ex()["to"], ex()["target"].rsplit(".", 1)[-1], ex()["head"]))
        check(kinds == [("docx", "docx", "EXPORT FOR WORD"), ("overleaf", "zip", "EXPORT FOR OVERLEAF"),
                        ("pdf", "pdf", "EXPORT")],
              f"W: Word, then a .zip for Overleaf, then the PDF again ({kinds})")
        p.call("exportTitle", "Diary 1")
        check(ex()["target"].endswith("Diary 1.pdf"), f"…the file named as the title is typed ({ex()['target']!r})")
        p.call("exportAuthor", "C. Student")
        settings_json = p.tmp / "config" / "longhand" / "settings.json"
        check(p.wait(lambda: settings_json.exists() and json.loads(settings_json.read_text()).get("export", {}).get("author") == "C. Student")
              and ex()["author"] == "C. Student",
              "the name typed in the byline is kept in settings.json, for every export")
        picks_then = [r["in"] for r in ex()["rows"]]
        p.call("exportKey", KEY_RETURN, 0)
        out = p.tmp / "Downloads" / "Diary 1.pdf"
        # The PDF itself only where Typst and pandoc are fetched already
        # (agent/engines.py; the test never fetches them).
        if not p.env.get("LONGHAND_NO_FETCH"):
            p.call("exportKey", KEY_SPACE, 0)
            p.call("exportKey", KEY_L, 0)
            check(ex()["writing"] and [r["in"] for r in ex()["rows"]] == picks_then and ex()["look"] == "minimal"
                  and not ex()["canWrite"],
                  f"while it is written, Space and L change nothing ({ex()['writing']}, {ex()['look']})")
            check(p.wait(lambda: json.loads(p.call("pdf"))["shown"] and out.is_file(), 60),
                  f"Enter writes the PDF under its title, in Settings' folder ({ex()['error']!r})")
            check(p.wait(lambda: json.loads(p.call("pdf"))["ready"] and json.loads(p.call("pdf"))["label"] == "Diary 1"
                         and not ex()["open"]),
                  f"…and it opens where the note was, the export closed ({p.call('pdf')}, open: {ex()['open']})")
            check(p.call("hint").startswith("written to "), f"…saying where it went ({p.call('hint')!r})")
        else:
            print("skip the PDF itself: Typst and pandoc are not fetched on this computer")
            check(p.wait(lambda: "LONGHAND_NO_FETCH" in ex()["error"], 30) and not out.exists(),
                  f"…with the engines not here and not to be fetched, Enter says so and writes nothing ({ex()['error']!r})")
        p.call("pdfKey", KEY_ESC, 0)
        check(p.wait(lambda: not json.loads(p.call("pdf"))["shown"]) and p.call("text") == before,
              "Esc: back to the note, its words untouched")
        if out.is_file():
            p.call("cursor", p.offset_of_line(p.line_of("We met twice.")))
            p.call("keyPage", KEY_E, CTRL | SHIFT)
            check(p.wait(lambda: ex()["open"] and not ex()["busy"] and len(ex()["rows"]) > 0, 15)
                  and ex()["title"] == "Diary 1" and [r["in"] for r in ex()["rows"]] == picks_then
                  and ex()["target"].endswith("Diary 1.pdf") and ex()["replaces"],
                  f"exported again: the title and picks it was written with, the file it replaces ({ex()['title']!r}, {ex()['target']!r})")
            p.call("exportKey", 0x48, CTRL)
            check(p.wait(lambda: not ex()["open"]) and ex()["here"] == "center" and panes()["center"] == "note",
                  f"Ctrl+H over the export: it lets go, the keys in the note, not under it ({ex()['open']}, {panes()})")
        ahead = (dt.date.today() + dt.timedelta(days=40)).strftime("%Y.%m.%d")
        p.call("openDay", ahead)
        p.wait(lambda: p.call("text") == "")
        p.call("keyPage", KEY_E, CTRL | SHIFT)
        check(not ex()["open"] and p.call("hint") == "nothing is written on this day yet",
              f"a day not written yet: said, no sheet ({p.call('hint')!r})")
        p.call("openDay", TODAY)
        p.wait(lambda: p.call("text") == before)
        sel_from = p.offset_of_line(p.line_of("- [ ] hand it in"))
        p.call("selectInLine", sel_from + 6, sel_from + 10)
        p.call("keyPage", KEY_E, CTRL | SHIFT)
        check(p.wait(lambda: ex()["open"] and not ex()["busy"] and len(ex()["rows"]) > 0, 15)
              and [r["in"] for r in ex()["rows"]] == [True, False, False]
              and ex()["rows"][1]["why"] == "outside the selection",
              f"a selection inside one line: only its block is in, a checkbox too ({[(r['in'], r['why']) for r in ex()['rows']]})")
        p.call("exportKey", KEY_ESC, 0)
        check(not ex()["open"] and ex()["here"] == "center" and p.call("text") == before, "Esc closes it, back to the note")

        # …and from a deadline's row on the dashboard (slice 3): its section
        # found by its name among its course's, the PDF named after it, the
        # box left open; Esc goes back to the dashboard.
        due = (dt.date.today() + dt.timedelta(days=5)).isoformat()
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "# Diary #studio\nWe met twice.\n\n"
                                             f"- [ ] Diary 2 #studio 📅 {due}\n\n# Other\nNot this.\n")
        p.wait(lambda: "Diary 2" in p.call("text"))
        p.call("pageKey", KEY_2, CTRL)

        def diary_row():
            return next((n for n, r in enumerate(json.loads(p.call("dashRows")))
                         if r.get("kind") == "task" and r.get("text") == "Diary 2"), -1)
        check(p.wait(lambda: panes()["center"] == "dash" and diary_row() >= 0, 10),
              f"the deadline's row on the dashboard ({panes()}; rows: {[r.get('text') for r in json.loads(p.call('dashRows'))][:12]}; "
              f"on disk: {'Diary 2' in p.note()}; trace: {p.call('tasksTrace')[-600:]})")
        p.call("dashFocus", diary_row())
        p.call("dashKey", KEY_E, CTRL | SHIFT)
        check(p.wait(lambda: ex()["open"] and not ex()["busy"] and ex()["from"], 15)
              and ex()["title"] == "Diary 2" and ex()["from"]["heading"] == "Diary" and panes()["center"] == "note",
              f"Ctrl+Shift+E on it: its section, titled after it ({ex()['title']!r}, {ex()['from']})")
        check([r["text"] for r in ex()["rows"]] == ["We met twice.", f"- [ ] Diary 2 #studio 📅 {due}"]
              and [r["in"] for r in ex()["rows"]] == [True, False],
              "…the section's blocks, the deadline's own box out")
        p.call("exportKey", KEY_ESC, 0)
        check(p.wait(lambda: not ex()["open"] and panes()["center"] == "dash"), f"Esc: back to the dashboard ({panes()})")
        if not p.env.get("LONGHAND_NO_FETCH"):
            p.call("dashFocus", diary_row())
            p.call("dashKey", KEY_E, CTRL | SHIFT)
            p.wait(lambda: ex()["open"] and not ex()["busy"] and ex()["from"], 15)
            p.call("exportKey", KEY_RETURN, 0)
            check(p.wait(lambda: json.loads(p.call("pdf"))["shown"] and not ex()["open"], 60),
                  f"written from the deadline, its PDF opens ({ex()['error']!r})")
            p.call("pdfKey", KEY_ESC, 0)
            check(p.wait(lambda: not json.loads(p.call("pdf"))["shown"] and panes()["center"] == "dash"),
                  f"…and Esc from it goes back to the dashboard, to the deadline ({panes()})")
        check("- [ ] Diary 2" in p.note(), "…and the deadline is still open")
        p.call("dashKey", KEY_ESC, 0)
        p.wait(lambda: panes()["center"] == "note")

        # 12x. the tasks a day is for, written on any day (2026-11-14): a
        # box written yesterday "for today" is counted on today's page.
        iso = dt.date.today().isoformat()
        ahead = (dt.date.today() - dt.timedelta(days=2)).strftime("%Y.%m.%d")
        (p.daily / f"{ahead}.md").write_text(header(ahead) + f"- [ ] written ahead for today 📅 {iso}\n"
                                             f"- [x] already done for today ⏳ {iso}\n")
        p.call("openDay", TODAY)
        p.call("refreshDated")
        day = lambda: json.loads(p.call("dayTasks"))
        check(p.wait(lambda: {"written ahead for today", "already done for today"} <= set(day()["titles"])),
              f"a task written yesterday for today is on today's page ({day()})")
        check(day()["done"] >= 1 and day()["titles"].index("written ahead for today") < day()["titles"].index("already done for today"),
              f"…counted done or not, the open ones first ({day()})")
        was = day()["open"]
        check(p.call("keyPage", 0x54, 0x04000000 | 0x02000000) == "true" and p.wait(lambda: day()["open"] != was),
              "Ctrl+Shift+T unfolds the list, or folds it")
        p.call("keyPage", 0x54, 0x04000000 | 0x02000000)
        # 12y. the list by the keys (2026-11-28): Ctrl+Shift+T opens it onto
        # its first row, ↓ moves, Esc leaves it open with the keys back in the
        # note, Enter goes to the task's line on its own day — and back.
        CTRL_SHIFT, KEY_T = 0x04000000 | 0x02000000, 0x54
        KEY_DN, KEY_ESC_, KEY_RET_, KEY_LT_ = 0x01000015, 0x01000000, 0x01000004, 0x01000012
        if day()["open"]:
            p.call("keyPage", KEY_T, CTRL_SHIFT)
        p.wait(lambda: not day()["open"])
        p.call("keyPage", KEY_T, CTRL_SHIFT)
        check(p.wait(lambda: day()["open"] and day()["at"] == 0), f"Ctrl+Shift+T opens the day's tasks onto the first ({day()})")
        p.call("keyPage", KEY_DN, 0)
        check(p.wait(lambda: day()["at"] == 1), f"…↓ moves to the next ({day()})")
        p.call("keyPage", KEY_ESC_, 0)
        check(p.wait(lambda: day()["at"] == -1 and day()["open"]), f"…Esc gives the keys back to the note, the list left open ({day()})")
        p.call("keyPage", KEY_T, CTRL_SHIFT)
        check(p.wait(lambda: day()["at"] == 0 and day()["open"]), f"…Ctrl+Shift+T on the open list goes back into it ({day()})")
        target = day()["titles"].index("written ahead for today")
        while day()["at"] < target:
            p.call("keyPage", KEY_DN, 0)
        p.call("keyPage", KEY_RET_, 0)
        check(p.wait(lambda: p.call("noteDate") == ahead and "written ahead for today" in p.lines()[int(p.call("cursorLine"))]),
              f"…Enter goes to the task's line, on the day it was written ({p.call('noteDate')})")
        p.call("keyPage", KEY_LT_, 0x04000000 | 0x08000000)
        check(p.wait(lambda: p.call("noteDate") == TODAY), "…and back comes to today")
        if day()["open"]:
            p.call("keyPage", KEY_T, CTRL_SHIFT)
            p.call("keyPage", KEY_T, CTRL_SHIFT)

        # 12z. the week and the board (2026-12-01, docs/explorations/
        # dashboard-week): ← → go to the day before and after, in the week
        # to its first row, on the board as far down as it goes; ↑ ↓ on the
        # board stay in the day. What the arrows reach is the page's own
        # columns (weekCols), the rows other checks left on other days in them.
        KEY_LEFT_W, KEY_UP_W, KEY_RIGHT_W, KEY_DOWN_W = 0x01000012, 0x01000013, 0x01000014, 0x01000015
        dd = lambda n: (dt.date.today() + dt.timedelta(days=n)).isoformat()
        (p.daily / f"{TODAY}.md").write_text(header(TODAY) + "\n".join([
            f"- [ ] wk one ⏳ {dd(0)}", "  - start with section 2", f"- [ ] wk two ⏳ {dd(0)}",
            f"- [ ] wk three ⏳ {dd(1)}", f"- [ ] wk four ⏳ {dd(2)}", "- [ ] wk loose", f"- [ ] wk far ⏳ {dd(10)}"]) + "\n")
        # The agent's own question, about no box: the week lists it under
        # From the agent; the board does not draw it.
        props = p.state / "longhand" / "proposals.json"
        props_was = props.read_text() if props.exists() else None
        props.write_text(json.dumps({"items": [{"kind": "question", "id": 9101, "key": "thesis\t- no such box", "status": "open",
                                                "at": f"{dd(0)}T09:00:00", "question": "wk is the board on today?", "recommended": "yes"}]}))
        p.open_fresh()
        p.call("dash")
        wrows = lambda: json.loads(p.call("dashRows"))
        w_at = lambda t: next((i for i, r in enumerate(wrows()) if r.get("text") == t), -1)
        wcols = lambda: json.loads(p.call("weekCols"))
        col_of = lambda i: next((c for c in wcols()["cols"] if i in c), [])
        p.call("dashType", "w")
        check(p.wait(lambda: wcols()["order"] == "week" and w_at("wk four") >= 0, 8), f"W: the week ({wcols()['order']})")
        p.call("dashFocus", w_at("wk two"))
        p.call("dashKey", KEY_RIGHT_W, 0)
        check(p.wait(lambda: int(p.call("dashAt")) == col_of(w_at("wk three"))[0]),
              f"→ in the week: the next day's first row ({p.call('dashAt')}, {col_of(w_at('wk three'))})")
        p.call("dashKey", KEY_LEFT_W, 0)
        check(p.wait(lambda: int(p.call("dashAt")) == col_of(w_at("wk one"))[0]), "← in the week: the day before, its first row")
        # 2026-12-02: B with the cursor on what the board does not draw left
        # it lit nowhere, the board scrolled to a later day.
        ask_at = lambda: next((i for i, r in enumerate(wrows()) if r.get("kind") == "question"), -1)
        p.wait(lambda: ask_at() >= 0)       # read a moment later on a slow runner (Windows CI)
        ask = ask_at()
        check(ask >= 0, f"the agent's own question is in the week ({[r.get('kind') for r in wrows()]})")
        p.call("dashFocus", ask)
        p.call("dashType", "b")
        check(p.wait(lambda: wcols()["order"] == "board" and int(p.call("dashAt")) in wcols()["cols"][1 if wcols()["rail"] else 0]
                     and wcols()["first"] == 0),
              f"B from a row the board does not draw: the cursor on today's first card, today in view ({p.call('focusedDashRow')}, {wcols()})")
        if props_was is None:
            props.unlink()
        else:
            props.write_text(props_was)
        check(p.wait(lambda: wcols()["order"] == "board" and wcols()["days"] == 7), f"B: the board, seven days ({wcols()})")
        last = dt.date.today() + dt.timedelta(days=6)   # %-d is not Windows' strftime
        check(p.call("bandText", "later") == f"After {last:%a} {last.day}",
              f"what is past the week is named by the last day shown ({p.call('bandText', 'later')!r})")
        p.call("dashFocus", w_at("wk one"))
        today_col = col_of(w_at("wk one"))
        pos = today_col.index(w_at("wk one"))
        p.call("dashKey", KEY_DOWN_W, 0)
        check(p.wait(lambda: int(p.call("dashAt")) == today_col[min(pos + 1, len(today_col) - 1)]),
              "↓ on the board: the next card of the same day")
        pos = min(pos + 1, len(today_col) - 1)
        next_col = col_of(w_at("wk three"))
        p.call("dashKey", KEY_RIGHT_W, 0)
        check(p.wait(lambda: int(p.call("dashAt")) == next_col[min(pos, len(next_col) - 1)]),
              f"→ on the board: the next day, as far down as it goes ({p.call('dashAt')}, {next_col})")
        p.call("dashKey", KEY_LEFT_W, 0)
        check(p.wait(lambda: int(p.call("dashAt")) in today_col), "← on the board: back to the day before")
        # The board in time order (2026-12-02): what has no day in the rail
        # at the left, what is past the week a column after the last day;
        # U and A go to them, and again back where the keys were.
        cols = wcols()["cols"]
        check(w_at("wk loose") in cols[0] and w_at("wk far") in cols[-1] and wcols()["after"],
              f"on the board, Unplanned first and After the last day, a column of its own ({cols})")
        was = int(p.call("dashAt"))
        p.call("dashType", "a")
        check(p.wait(lambda: int(p.call("dashAt")) == wcols()["cols"][-1][0]), f"A: to the first task after the week ({p.call('dashAt')})")
        p.call("dashType", "a")
        check(p.wait(lambda: int(p.call("dashAt")) == was), "…A again: back where the keys were")
        p.call("dashType", "u")
        check(p.wait(lambda: int(p.call("dashAt")) == wcols()["cols"][0][0]), f"U: to the first task with no day ({p.call('dashAt')})")
        p.call("dashType", "u")
        check(p.wait(lambda: int(p.call("dashAt")) == was), "…U again: back")
        p.call("dashType", "w")
        check(json.loads((p.state / "longhand" / "page.json").read_text()).get("dashOrder") == "week",
              "the view is kept in page.json")
        # Enter opens the task's space beside the list (2026-12-01): its
        # conversation, and what its note says under it; it is given its id.
        p.call("dashFocus", w_at("wk one"))
        p.call("dashKey", KEY_RETURN, 0)
        check(p.wait(lambda: json.loads(p.call("talk"))["open"] and p.call("dashOpen") == "true", 6),
              f"Enter opens the task's space beside the list ({p.call('talk')[:200]})")
        check(p.wait(lambda: "start with section 2" in " ".join(json.loads(p.call("talkDetails"))), 8),
              f"…with what its note says under it ({p.call('talkDetails')})")
        check(p.wait(lambda: re.search(r"wk one ⏳ \S+ \^t[a-z0-9]{6}", p.note()) is not None, 6),
              "…and the task is given its id, on its line")
        p.call("talkKey", KEY_ESC, 0)
        check(p.wait(lambda: not json.loads(p.call("talk"))["open"]), "Esc: back to the list")
        p.call("dashFocus", w_at("wk one"))
        p.call("dashKey", KEY_RETURN, 0x02000000)
        check(p.wait(lambda: p.call("dashOpen") == "false" and p.lines()[int(p.call("cursorLine"))].startswith("- [ ] wk one")),
              "Shift+Enter: its line in the note")

        # 13. the usage log: written on close, event names only
        p.call("closeAll")
        usage = p.state / "longhand" / "usage.tsv"
        check(p.wait(lambda: "\tclose\t" in usage.read_text()), "closing the page writes its usage log")
        events = {line.split("\t")[1] for line in usage.read_text().splitlines()}
        check({"open", "close", "ctrl-d", "bound", "day", "drop", "rename"} <= events, f"…with what was used ({sorted(events)})")
        check(not any(w in usage.read_text() for w in ("chapter", "obsidian", "one-pager")), "…and none of the note's words")
    finally:
        p.close()
    summary()
    return 1 if failures else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except PageFrozen as e:
        check(False, f"{e}; stopped here, as every check after it would wait too")
        summary()
        sys.exit(1)

