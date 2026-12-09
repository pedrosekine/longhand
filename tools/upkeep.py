#!/usr/bin/env python3
"""upkeep — `longhand update` and `longhand uninstall`, the same words on
every system (2026-11-29; docs/install.md).

Until then nothing updated Longhand as a whole. On Omarchy the commands are
links into the checkout but the plugins are copies (tools/install-plugins),
so a `git pull` left the page as it was; on macOS and Windows a Longhand
running kept the old code, and a dependency changed needed `pip install`
again. Nothing said so. And on Linux nothing took Longhand away.

`longhand update` (cli/longhand on Omarchy, the host's `longhand` on macOS
and Windows), in a git checkout:
  1. Refuses, saying why, when the checkout has changes of the person's own
     (commit or stash them), is on no branch, or its branch follows no
     remote one; then `git pull --ff-only`, which refuses a branch that has
     moved on both sides.
  2. On macOS and Windows, quits the Longhand running (what is typed is
     saved as it quits), so nothing of the old code holds a file pip would
     replace.
  3. `tools/install --no-open` again, which is idempotent: the plugins
     copied and the links made again, `pip install -e` (quiet; only what
     changed is fetched), `longhand-agent install` when the config has a
     model (it refreshes the agent's definitions; a prompt changed that has
     not passed its eval cases is held back, as always), then the doctor.
     The person's earlier choices are kept: no start with the session, or
     no commands on PATH, when those are not there now.
  4. Starts Longhand again where it was running (in the menu bar or the
     tray). On Omarchy nothing is restarted: the shell picks up a plugin
     changed in its folder by itself, and the page reloads.
  5. Says the commits, old → new, or that it was the newest already, and
     then only what the install ended with: the doctor's rows that do not
     pass, and its last block (how to open Longhand, its keys). The
     install's whole output is kept in the state folder's update.log, and
     said whole when it fails. Until 2026-11-29 an update printed the whole
     install again, 34 lines, "up to date" twice among them.
In a copy the one-line install made (a RELEASE file at its top, no .git;
install.sh, install.ps1, 2026-11-29), the installer that came with the copy
fetches the newest release and puts it in this one's place, the copy's
Python moved into it: on macOS and Linux `sh install.sh` here, the Longhand
running quit first and started again after, as above; on Windows, which
will not rename a folder whose programs run (this Python is in it), the
Longhand running quit and install.ps1 started from a temporary copy in a
PowerShell window of its own, which goes on once this ends. Then the
releases, old → new.

`longhand update --from-app` is the same update chosen in the page or the
menu (2026-11-29): in a process of its own, its words in update-app.log
and its end in update-result.json, which the page reads ("from the app",
below).

`longhand uninstall` on Linux (macOS and Windows have theirs in
macos/shortcuts.py and windows/shortcuts.py) takes away what tools/install
and the page put outside the checkout, and only what is Longhand's:
  - the keys the page keeps in Hyprland (hyprkeys.py release: longhand.lua
    gone, bindings.lua as it was, the person's own lines it commented out
    back);
  - the three plugins in shell.json's plugins[] and bar.layout (the file as
    it was kept beside it first, as tools/install does), and their folders;
  - the launcher's entry and icon when they are Longhand's (a link into
    this checkout, or the entry tools/theme_icon.py writes), the themed
    icons, and theme_icon's theme-set hook;
  - the links in ~/.local/bin that point into this checkout;
  - the agent's definitions in opencode's folder (`longhand-agent install`
    writes them, on every system).
With a terminal it asks once (y/N; `--yes` does not ask). Every uninstall
then says what it leaves (`left_behind`): the notes, the config, the state
folder, Longhand's Python, the checkout (or the release copy), the copies
of shell.json kept before each change. A release copy is said with its
size (its .venv, Qt and all, is about 700 MB), and the line that removes it
(`rm -rf …`, on Windows `Remove-Item …`); from a terminal, on macOS and
Linux, it asks whether to remove it now (y/N, No unless y; `--yes` never
removes it, nor ever the notes or the config). Until 2026-11-29 the copy
and app.old stayed with no size said and no command given.
"""
from __future__ import annotations

import datetime
import importlib.util
import json
import os
import pathlib
import shlex
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
WINDOWS = os.name == "nt"
MACOS = sys.platform == "darwin"


def linux_host() -> bool:
    """Linux run by the PySide6 host, as macOS and Windows are, not by
    Omarchy's shell: chosen as tools/install chooses it (qt_host_wanted),
    so an update quits and starts the host again there too (2026-11-29)."""
    if WINDOWS or MACOS:
        return False
    if os.environ.get("LONGHAND_QT_HOST") == "1":
        return True
    return not shutil.which("omarchy-shell") and os.environ.get("LONGHAND_SKIP_SHELL_CHECK") != "1"


def hosted() -> bool:
    """A Longhand of its own to quit and start again: the host's."""
    return WINDOWS or MACOS or linux_host()

# What tools/install links into ~/.local/bin on Omarchy, by name.
COMMANDS = ("pomo", "longhand-agent", "longhand-check", "longhand-read", "longhand-doctor", "longhand", "longhand-window")
PLUGINS = ("longhand.page", "longhand.pomo", "longhand.deadline")
# What `longhand-agent install` writes into opencode's agent folder (cmd_install).
AGENT_DEFINITIONS = ("longhand.md", "longhand-plan.md", "longhand-judge.md", "longhand-day.md")


def _say(out):
    return lambda line: print(line, file=out or sys.stdout, flush=True)


# How far an update has got, for the card that shows it (2026-12-05, the
# update card): "fetch" (git pull, or a release's download and install
# together), "install", "restart" (Longhand started again, or the page
# reloading). Nothing unless the update was chosen in the page: app_update
# sets it to write update-progress.json.
on_step = None


def step(name: str) -> None:
    if on_step:
        try:
            on_step(name)
        except OSError:
            pass


def config_home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or pathlib.Path.home() / ".config")


def state_home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local" / "state")


def data_home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local" / "share")


# ------------------------------------------------------------ update


def reload_window() -> None:
    """The page's window runs in a process of its own on Omarchy
    (linux/omarchy-window), which, unlike the shell, does not pick up the
    page's files changing: started again on them, its window opened again
    if it was open, and kept running (warm) if nothing was."""
    window = pathlib.Path(os.environ.get("LONGHAND_WINDOW") or pathlib.Path.home() / ".local" / "bin" / "longhand-window")
    if window.exists():
        try:
            subprocess.run([str(window), "restart"], capture_output=True, timeout=30, stdin=subprocess.DEVNULL)
        except (OSError, subprocess.TimeoutExpired):
            pass


def git(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True,
                          stdin=subprocess.DEVNULL, encoding="utf-8", errors="replace")


def why_not_update() -> str:
    """Why this checkout cannot be pulled as it is; "" when it can."""
    if not shutil.which("git"):
        return "git is not here, and the update is a `git pull`: install git, then `longhand update` again"
    if git("rev-parse", "--git-dir").returncode != 0:
        return (f"{ROOT} is neither a git checkout nor a copy the one-line install made (no RELEASE file in it): "
                "install Longhand again with the one line (README → Install)")
    branch = git("symbolic-ref", "-q", "--short", "HEAD").stdout.strip()
    if not branch:
        return (f"the checkout ({ROOT}) is on no branch (a commit or a tag is checked out): "
                f"`git -C \"{ROOT}\" switch main`, then `longhand update` again")
    if git("rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}").returncode != 0:
        return (f"the branch {branch} follows no remote branch: "
                f"`git -C \"{ROOT}\" branch --set-upstream-to=origin/{branch}`, then `longhand update` again")
    changed = [line[3:] for line in git("status", "--porcelain", "--untracked-files=no").stdout.splitlines() if line]
    if changed:
        shown = ", ".join(changed[:3]) + (f" and {len(changed) - 3} more" if len(changed) > 3 else "")
        return (f"the checkout has changes of yours ({shown}): commit them, or `git -C \"{ROOT}\" stash`, "
                "then `longhand update` again")
    return ""


def head() -> str:
    return git("rev-parse", "--short", "HEAD").stdout.strip()


def release_copy() -> bool:
    """A copy the one-line install made (install.sh, install.ps1): the
    RELEASE file it writes at the top, and no .git."""
    return (ROOT / "RELEASE").is_file() and not (ROOT / ".git").exists()


def release_tag() -> str:
    """The release this copy is, from its RELEASE file (`tag=v0.1.0`)."""
    try:
        for line in (ROOT / "RELEASE").read_text(encoding="utf-8").splitlines():
            if line.startswith("tag="):
                return line[4:].strip()
    except OSError:
        pass
    return ""


def shortcuts():
    """macos/shortcuts.py or windows/shortcuts.py, by its path (the two
    share a name; longhand_host.mac_module); on Linux's host,
    windows/linux_desktop.py, which has the same autostart, bin_dir and
    quit_running."""
    folder = ROOT / ("macos" if MACOS else "windows")
    if WINDOWS and str(folder) not in sys.path:
        sys.path.insert(0, str(folder))          # its pyshim
    name = "linux_desktop.py" if linux_host() else "shortcuts.py"
    spec = importlib.util.spec_from_file_location("longhand_upkeep_shortcuts", folder / name)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def kept_choices() -> list[str]:
    """The install's flags that keep what the person chose at install, on
    macOS and Windows: not started with the session, the commands not on
    PATH."""
    if not hosted():
        return []
    try:
        sc = shortcuts()
        flags = [] if sc.autostart() else ["--no-autostart"]
        placed = sc.bin_dir() / ("longhand.exe" if WINDOWS else "longhand")
        if not (placed.exists() or placed.is_symlink()):
            flags.append("--no-path")
        return flags
    except Exception:  # noqa: BLE001 — the install's defaults, then
        return []


def console_python() -> str:
    """The Python to run the install with: on Windows the console one
    beside pythonw.exe (`longhand` is a program with no console)."""
    exe = pathlib.Path(sys.executable)
    if WINDOWS and exe.stem.lower() == "pythonw" and exe.with_name("python.exe").is_file():
        return str(exe.with_name("python.exe"))
    return sys.executable


def quit_running() -> bool:
    """The Longhand running on macOS or Windows asked to quit; whether one
    ran. On Windows in a process of its own: the question goes through Qt,
    whose files pip may have to replace once this one holds them."""
    try:
        if MACOS or linux_host():
            return shortcuts().quit_running()
        if WINDOWS:
            code = (f"import sys; sys.path.insert(0, {str(ROOT / 'windows')!r}); import shortcuts; "
                    "sys.exit(0 if shortcuts.quit_running() else 3)")
            return subprocess.run([console_python(), "-c", code], stdin=subprocess.DEVNULL,
                                  capture_output=True, timeout=60).returncode == 0
    except (Exception, subprocess.SubprocessError):  # noqa: BLE001 — none to quit, then
        pass
    return False


def start_again(say, page: bool = False) -> None:
    """Longhand again, in the menu bar or the tray, as it starts with the
    session; `page`: with its window open, for an update the person chose
    in the page (app_update), so they see it is back, and what is new."""
    scripts = pathlib.Path(sys.executable).parent
    exe = scripts / ("longhand.exe" if WINDOWS else "longhand")
    argv = [str(exe)] if page else [str(exe), "--tray"]
    try:
        if WINDOWS:
            flags = getattr(subprocess, "DETACHED_PROCESS", 0) | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
            subprocess.Popen(argv, creationflags=flags, stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            subprocess.Popen(argv, start_new_session=True, stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        say("Longhand started again" + (" (by the clock)" if WINDOWS else " (in the menu bar)" if MACOS else " (in the tray)"))
    except OSError as e:
        say(f"Longhand did not start again ({e}): open it as you always do")


def powershell() -> str:
    """Windows PowerShell, which every Windows has."""
    found = shutil.which("powershell")
    if found:
        return found
    return os.path.join(os.environ.get("SystemRoot") or r"C:\Windows", "System32", "WindowsPowerShell", "v1.0",
                        "powershell.exe")


def start_window(argv: list[str], env: dict, cwd: pathlib.Path, log: pathlib.Path | None = None) -> int | None:
    """install.ps1 in a process of its own, which goes on once this one
    ends (a seam for the test); its folder `cwd`, never the one it moves.
    For `longhand update` typed in a terminal, a console window of its own,
    which says how it went and waits for Enter. With `log` (the update
    chosen in the page, or on the way out) no window at all: what it says
    goes to that file, and nothing waits for a key. Its process id."""
    group = getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
    if log is None:
        flags = getattr(subprocess, "CREATE_NEW_CONSOLE", 0) | group
        return subprocess.Popen(argv, env=env, cwd=str(cwd), creationflags=flags, close_fds=True).pid
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0) | group
    breakaway = getattr(subprocess, "CREATE_BREAKAWAY_FROM_JOB", 0)
    with open(log, "wb") as f:
        kw = {"env": env, "cwd": str(cwd), "stdin": subprocess.DEVNULL, "stdout": f, "stderr": subprocess.STDOUT,
              "close_fds": True}
        try:
            return subprocess.Popen(argv, creationflags=flags | breakaway, **kw).pid
        except OSError:
            if not breakaway:
                raise
            return subprocess.Popen(argv, creationflags=flags, **kw).pid    # a job that refuses breakaway


def tidy_update_folders(keep: pathlib.Path) -> None:
    """The temporary folders of updates before (install.ps1 copied out,
    tempfile's longhand-update-*) gone, when a day old: install.ps1 takes
    its own away as it ends, but one cut short may have left it."""
    for old in keep.parent.glob("longhand-update-*"):
        try:
            if old != keep and old.is_dir() and time.time() - old.stat().st_mtime > 24 * 3600:
                shutil.rmtree(old, ignore_errors=True)
        except OSError:
            pass


def run_install(argv: list[str], env: dict | None = None) -> tuple[int, str]:
    """The install run again, what it says kept (an update says only its
    end, `install_end`, unless it fails) and written to the state folder's
    update.log."""
    try:
        r = subprocess.run(argv, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                           encoding="utf-8", errors="replace")
        code, said = r.returncode, (r.stdout or "") + (r.stderr or "")
    except OSError as e:
        code, said = 1, f"longhand update: {argv[0]} did not start ({e.strerror or e})\n"
    try:
        log = state_home() / "longhand" / "update.log"
        log.parent.mkdir(parents=True, exist_ok=True)
        log.write_text(said, encoding="utf-8")
    except OSError:
        pass
    return code, said


def install_end(said: str) -> list[str]:
    """What an update says of the install it ran: the doctor's rows that do
    not pass (its summary, tools/doctor --summary), then the block the
    install ends with (tools/install's done_block). [] when either is not
    there: the whole output is said then."""
    lines = said.rstrip("\n").splitlines()
    doctor = [i for i, line in enumerate(lines) if line.startswith("longhand doctor: ")]
    done = [i for i, line in enumerate(lines) if line.startswith("Longhand ") and " is installed" in line]
    if not doctor or not done or done[-1] < doctor[-1]:
        return []
    problems = [line for line in lines[doctor[-1]:done[-1]] if line.startswith(("WARN", "FAIL"))]
    return problems + [""] + lines[done[-1]:]


def say_install(say, code: int, said: str) -> None:
    """The install's end, or all of it when it failed."""
    end = install_end(said) if code == 0 else []
    if end:
        for line in end:
            say(line)
        return
    if said.strip():
        say("")
        say(said.rstrip("\n"))
    if code != 0:
        log = state_home() / "longhand" / "update.log"
        say(f"the install did not end well: what it said is above (and in {log})")


def update_release(say, out, ended=None, restart: bool = True) -> int:
    """`longhand update` in a release copy (module docstring): the installer
    that came with it, LONGHAND_HOME this copy. `ended(code, old, new)`
    before Longhand is started again (app_update's result). A release got
    ready in the background (prepare) is installed from its archive, with
    nothing to download; `restart` False: Longhand is not started again
    (it quit for this, after_quit)."""
    old = release_tag() or "?"
    env = dict(os.environ, LONGHAND_HOME=str(ROOT), LONGHAND_UPDATE="1")
    got = ready_now()
    if got and got.get("kind") == "release":
        env["LONGHAND_TARBALL"] = str(got["file"])
        env["LONGHAND_VERSION"] = str(got["tag"])
        say(f"{got['tag']} was got ready earlier: installed from {got['file']} (nothing to download)")
    running = hosted() and quit_running()
    if WINDOWS:
        return update_windows(say, old, env, running, ended, restart)
    if running:
        say("quit the Longhand running: it starts again once updated")
    step("fetch")
    code, said = run_install(["sh", str(ROOT / "install.sh"), "--no-open", *kept_choices()], env)
    new = release_tag() or "?"
    if code == 0:
        clear_ready()
    if old != new and code == 0:
        home = str(pathlib.Path.home())
        before = str(ROOT) + ".old"
        say(f"Longhand updated: {old} → {new} (the copy before it: "
            f"{'~' + before[len(home):] if not WINDOWS and before.startswith(home + os.sep) else before})")
        if not hosted():
            step("restart")
            reload_window()
            say("the page reloads by itself: Omarchy's shell picks up the plugins changed in its folder (nothing restarted)")
    elif old != new:
        # install.sh puts the copy before back when the install fails; this
        # is when that too could not be done.
        say(f"longhand update: {new} is in place, but its install did not end well (the copy before it, {old}, "
            f"is in {ROOT}.old)")
    elif code == 0:
        say(f"Longhand is already the newest ({new})")
    else:
        say(f"Longhand is as it was ({old})")
    if ended:
        ended(code, old, new)
    if running and restart:
        step("restart")
        start_again(say, page=ended is not None)
    say_install(say, code, said)
    return code


# The update handed to install.ps1 on Windows (update_windows): its process
# holds update.lock from then, and app_update leaves the lock to it.
handed_off = False


def update_windows(say, old: str, env: dict, running: bool, ended=None, restart: bool = True) -> int:
    """update_release on Windows. This Python runs from the folder
    install.ps1 swaps, and Windows will not rename it while it runs: the
    update goes on in install.ps1, copied out to a temporary folder, once
    this ends (it waits for every program in the copy to end).
    Typed in a terminal, in a PowerShell window of its own that says how it
    went and waits for Enter. Chosen in the page or on the way out
    (`ended`), with no window and nothing waited for: install.ps1 says how
    it ended in update-result.json itself, once it has (until 2026-12-09
    this wrote ok before it had begun), starts Longhand again with its
    window open, and holds update.lock until it ends. Either way it takes
    away its temporary folder, and what was got ready once installed."""
    global handed_off
    folder = pathlib.Path(tempfile.mkdtemp(prefix="longhand-update-"))
    tidy_update_folders(folder)
    script = folder / "install.ps1"
    shutil.copy2(ROOT / "install.ps1", script)
    env["LONGHAND_UPDATE_TEMP"] = str(folder)
    if env.get("LONGHAND_TARBALL"):
        env["LONGHAND_READY_FILE"] = str(_updates().ready_path())
        env["LONGHAND_READY_DIR"] = str(ready_folder())
    unattended = ended is not None
    log = None
    if unattended:
        log = app_folder() / "update.log"
        env["LONGHAND_RESULT"] = str(app_folder() / "update-result.json")
        env["LONGHAND_RESULT_LOG"] = str(log)
        env["LONGHAND_LOCK"] = str(app_folder() / LOCK)
        if running and restart:
            env["LONGHAND_START_AFTER"] = "1"
            env["LONGHAND_START_PAGE"] = "1"
    else:
        env["LONGHAND_PAUSE_AT_END"] = "1"
        if running:
            env["LONGHAND_START_AFTER"] = "1"
    argv = [powershell(), "-NoProfile", *(["-NonInteractive"] if unattended else []), "-ExecutionPolicy", "Bypass",
            "-File", str(script), "--no-open", *kept_choices()]
    if unattended:
        say(f"Longhand {old}: the update goes on in install.ps1, in a process of its own with no window, once this "
            f"ends (Windows will not replace Longhand's folder while a program in it runs); what it says goes to {log}"
            + (", and it starts Longhand again." if running and restart else "."))
    else:
        say(f"Longhand {old}: the update goes on in a PowerShell window of its own, once this ends (Windows "
            "will not replace Longhand's folder while a program in it runs). It says the release it moved to"
            + (", and starts Longhand again." if running else "."))
    try:
        pid = start_window(argv, env, folder.parent, log)
    except OSError as e:
        shutil.rmtree(folder, ignore_errors=True)
        say(f"longhand update: PowerShell did not start ({e.strerror or e}); nothing changed")
        if ended:
            ended(1, old, old)
        return 1
    if unattended:
        handed_off = True
        if isinstance(pid, int):
            hold_lock(pid)
    return 0


def update(out=None, ended=None, restart: bool = True) -> int:
    """`longhand update` (module docstring). `ended(code, old, new)` is
    told how it ended before a Longhand quit for it is started again: the
    update chosen in the page (app_update) keeps its result there.
    `restart` False: a Longhand that quit for it is not started again
    (after_quit)."""
    say = _say(out)
    if ended is None and update_running():
        # Typed while the update chosen in Longhand is on its way (its
        # lock, held): the two would swap the same folders under each
        # other (until 2026-12-09 nothing stopped this one).
        say("longhand update: an update chosen in Longhand is on its way already: wait for it to end. Nothing changed.")
        return 1
    tidy_ready()
    if release_copy():
        return update_release(say, out, ended, restart)
    problem = why_not_update()
    if problem:
        say(f"longhand update: {problem}. Nothing changed.")
        if ended:
            ended(1, head(), head())
        return 1
    old = head()
    upstream = git("rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}").stdout.strip()
    got = ready_now()
    step("fetch")
    if got and got.get("kind") == "clone":
        # Fetched in the background (prepare): only the merge, nothing to download.
        say(f"{got['tag']} was got ready earlier: git merge --ff-only {str(got['commit'])[:9]} ({upstream})")
        r = git("merge", "--ff-only", str(got["commit"]))
    else:
        say(f"git pull --ff-only ({upstream})")
        r = git("pull", "--ff-only")
    if r.returncode != 0:
        say(f"longhand update: git pull --ff-only failed, nothing changed:\n{(r.stderr or r.stdout).strip()}\n"
            f"(when the branch and {upstream} have each moved on, merge or rebase by hand, then `longhand update`)")
        if ended:
            ended(1, old, old)
        return 1
    new = head()
    running = hosted() and quit_running()
    if running:
        say("quit the Longhand running: it starts again once updated" if restart else "quit the Longhand running")
    step("install")
    code, said = run_install([console_python(), str(ROOT / "tools" / "install"), "--no-open", *kept_choices()])
    if code == 0:
        clear_ready()
    if old == new:
        say(f"Longhand is already the newest ({new})")
    else:
        count = git("rev-list", "--count", f"{old}..{new}").stdout.strip() or "?"
        say(f"Longhand updated: {old} → {new} ({count} commit{'' if count == '1' else 's'})")
        if not hosted() and code == 0:
            step("restart")
            reload_window()
            say("the page reloads by itself: Omarchy's shell picks up the plugins changed in its folder (nothing restarted)")
    if ended:
        ended(code, old, new)
    if running and restart:
        step("restart")
        start_again(say, page=ended is not None)
    say_install(say, code, said)
    return code


# ------------------------------------------------------------ got ready


# Got ready in the background (2026-12-09, Settings → Updates, "Get it
# ready" and "Install when I quit"; tools/updates.py, MODES). Once the look
# has seen a newer release, the page asks `longhand update --prepare`:
#   - in a release copy, the release's archive (what install.sh or
#     install.ps1 would fetch) downloaded into the state folder's ready/,
#     checked to be a release of Longhand's, and kept apart from the copy
#     running until the update, which installs from it (LONGHAND_TARBALL);
#   - in a clone, `git fetch`: the update is then a `git merge --ff-only`
#     of the commit fetched, nothing downloaded.
# What is ready is written to update-ready.json ({"tag", "kind", "file" or
# "commit", "at"}); `longhand version --json` says it (`ready`), until the
# update has taken it or a newer release replaces it.
ARCHIVE = "https://github.com/pedrosekine/longhand/archive/refs/tags/{tag}.{ext}"
PREPARE_LOCK = "prepare.lock"


def _updates():
    """tools/updates.py, beside this."""
    if str(ROOT / "tools") not in sys.path:
        sys.path.insert(0, str(ROOT / "tools"))
    import updates
    return updates


def ready_now() -> dict | None:
    """What is got ready and still to install (updates.ready)."""
    try:
        u = _updates()
        return u.ready(u.installed(ROOT))
    except Exception:  # noqa: BLE001 — nothing ready, then: the update downloads as before
        return None


def ready_folder() -> pathlib.Path:
    return app_folder() / "ready"


def clear_ready() -> None:
    """What was got ready, gone: taken by the update, or replaced. Not
    while another process is getting one ready (its lock held): an update
    run meanwhile took away the folder it was downloading into."""
    try:
        if _updates().preparing():
            return
    except OSError:
        pass
    drop_ready()


def drop_ready() -> None:
    try:
        _updates().ready_path().unlink(missing_ok=True)
    except OSError:
        pass
    shutil.rmtree(ready_folder(), ignore_errors=True)


def tidy_ready() -> None:
    """A download that is no longer of use (this one is as new, or a newer
    release came out since) taken away."""
    try:
        if _updates().ready_path().exists() and not ready_now():
            clear_ready()
    except OSError:
        pass


def archive_url(tag: str) -> str:
    """Where a release's archive is: GitHub's, as the installers fetch it
    (.zip for install.ps1, .tar.gz for install.sh); LONGHAND_ARCHIVE_URL
    names another, the tests' file://."""
    return (os.environ.get("LONGHAND_ARCHIVE_URL") or ARCHIVE).format(tag=tag, ext="zip" if WINDOWS else "tar.gz")


def a_release(path: pathlib.Path) -> bool:
    """Whether the archive is one of Longhand's releases, as the
    installers check it: one folder at the top, tools/install in it; and
    whole, every file's checksum as the archive gives it (a zip's CRC, the
    gzip stream's), so a download cut short or spoilt is not kept as
    ready. GitHub's archives of a tag come with no SHA-256 to check them
    against (a release's own assets do; Longhand's have none)."""
    import gzip
    import tarfile
    import zipfile
    import zlib
    try:
        if zipfile.is_zipfile(path):
            with zipfile.ZipFile(path) as z:
                if z.testzip() is not None:
                    return False
                names = z.namelist()
        else:
            with gzip.open(path, "rb") as g:
                while g.read(1 << 20):
                    pass
            with tarfile.open(path, "r:gz") as t:
                names = t.getnames()
    except (OSError, tarfile.TarError, zipfile.BadZipFile, EOFError, ValueError, zlib.error):
        return False
    tops = {n.lstrip("./").split("/", 1)[0] for n in names if n.lstrip("./")}
    if len(tops) != 1:
        return False
    top = next(iter(tops))
    return any(n.lstrip("./") == f"{top}/tools/install" for n in names)


def download(url: str, to: pathlib.Path, timeout: float = 60) -> None:
    import urllib.request
    req = urllib.request.Request(url, headers={"User-Agent": "Longhand"})
    tmp = to.with_name(to.name + ".part")
    with urllib.request.urlopen(req, timeout=timeout) as r, open(tmp, "wb") as f:   # noqa: S310 — GitHub's, or the tests' file
        shutil.copyfileobj(r, f, 1 << 16)
    os.replace(tmp, to)


def prepare(out=None) -> int:
    """`longhand update --prepare`: the newer release the look saw, got
    ready (above). 0 when it is ready (or there is nothing newer); 1, and
    why, when it could not be."""
    say = _say(out)
    u = _updates()
    mine = u.installed(ROOT)
    latest = str(u.read_state().get("latest") or "")
    if not u.newer(latest, mine["base"] or mine["version"]):
        tidy_ready()
        say("nothing to get ready: this Longhand is the newest the look has seen")
        return 0
    if u.ready(mine):
        say(f"{latest} is ready already")
        return 0
    lock = app_folder() / PREPARE_LOCK
    if u.preparing():
        say(f"{latest} is being got ready already")
        return 0
    if update_running():
        say("longhand update: an update is on its way; nothing got ready beside it")
        return 1
    try:
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text(f"{os.getpid()}\n", encoding="utf-8")
    except OSError as e:
        say(f"longhand update: the state folder could not be written ({e.strerror or e})")
        return 1
    try:
        drop_ready()                 # this one's lock is held: clear_ready would leave it
        if mine["kind"] == "release":
            folder = ready_folder()
            folder.mkdir(parents=True, exist_ok=True)
            url = archive_url(latest)
            path = folder / f"longhand-{latest}.{'zip' if WINDOWS else 'tar.gz'}"
            say(f"getting {latest} ready: {url}")
            try:
                download(url, path)
            except Exception as e:  # noqa: BLE001 — offline, refused, cut short
                shutil.rmtree(folder, ignore_errors=True)
                say(f"longhand update: {latest} could not be downloaded ({type(e).__name__}); the update will download it")
                return 1
            if not a_release(path):
                shutil.rmtree(folder, ignore_errors=True)
                say(f"longhand update: what came from {url} is not a release of Longhand's; the update will download it")
                return 1
            ready = {"tag": latest, "kind": "release", "file": str(path), "at": time.time()}
        else:
            problem = why_not_update()
            if problem:
                say(f"longhand update: {problem}")
                return 1
            r = git("fetch", "--quiet")
            if r.returncode != 0:
                say(f"longhand update: git fetch failed ({(r.stderr or r.stdout).strip()[:200]}); the update will fetch it")
                return 1
            commit = git("rev-parse", "@{u}").stdout.strip()
            if not commit or commit == git("rev-parse", "HEAD").stdout.strip():
                say("longhand update: the branch has nothing new yet")
                return 1
            if git("merge-base", "--is-ancestor", "HEAD", commit).returncode != 0:
                say("longhand update: the branch and its remote have each moved on: merge or rebase by hand")
                return 1
            ready = {"tag": latest, "kind": "clone", "commit": commit, "at": time.time()}
        u.write_json(u.ready_path(), ready)
        say(f"{latest} is ready: one restart to finish")
        return 0
    finally:
        lock.unlink(missing_ok=True)


# ------------------------------------------------------------ from the app


# The update chosen in the page or the menu (2026-11-29: "update" in the
# line under the date, What's new, the menu's "Update to …"). It is
# `longhand update`, the same on every system, in a process of its own
# that outlives the Longhand it quits: a session of its own (on Windows,
# detached), so neither Longhand quitting nor Omarchy's shell reloading
# the page takes it along. What it says goes to the state folder's
# update-app.log (the install's whole output after it), and how it ended
# to update-result.json, written before Longhand is started again; the
# page reads it, and an update that did not end well is said there with
# the log's path. A Longhand quit for it comes back with its window open
# (start_again's `page`), where what is new is shown.
APP_LOG = "update-app.log"
PROGRESS = "update-progress.json"     # how far it has got: {"step", "at"} (step above)
LOCK = "update.lock"
LOCK_STALE = 30 * 60        # seconds: a lock older than this is a run that died
spawn = subprocess.Popen    # a seam for the tests


def app_folder() -> pathlib.Path:
    return state_home() / "longhand"


def write_result(data: dict) -> None:
    path = app_folder() / "update-result.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def update_running() -> bool:
    """Another update from the app on its way: its lock not too old, and
    the process it names (app_update's, or on Windows install.ps1's
    PowerShell) still running."""
    try:
        return _updates().lock_held(app_folder() / LOCK, LOCK_STALE)
    except Exception:  # noqa: BLE001 — tools/updates.py unreadable: the lock's age, as before
        try:
            return time.time() - (app_folder() / LOCK).stat().st_mtime < LOCK_STALE
        except OSError:
            return False


def hold_lock(pid: int) -> None:
    """update.lock said to be `pid`'s: the process the update goes on in."""
    try:
        (app_folder() / LOCK).write_text(f"{pid}\n", encoding="utf-8")
    except OSError:
        pass


def start_app_update(out=None, after_quit: int | None = None) -> int:
    """`longhand update --from-app`: app_update started in a process of its
    own, and at once {"started": true} said as JSON for the page (or
    {"error": why}). `after_quit`: the Longhand quitting (its process id),
    waited for, and not started again (after_quit below)."""
    say = _say(out)
    if update_running():
        say(json.dumps({"error": "an update is on its way already"}))
        return 1
    folder = app_folder()
    try:
        folder.mkdir(parents=True, exist_ok=True)
        (folder / LOCK).write_text(f"{os.getpid()}\n", encoding="utf-8")
        (folder / "update-result.json").unlink(missing_ok=True)      # a run before's end is not this one's
        (folder / PROGRESS).unlink(missing_ok=True)
    except OSError as e:
        say(json.dumps({"error": f"the state folder could not be written ({e.strerror or e})"}))
        return 1
    argv = [console_python(), str(ROOT / "tools" / "upkeep.py"), "app-update"]
    if after_quit:
        argv += ["--after-quit", str(after_quit)]
    kw: dict = {"stdin": subprocess.DEVNULL, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL,
                "cwd": str(folder), "close_fds": True}
    breakaway = getattr(subprocess, "CREATE_BREAKAWAY_FROM_JOB", 0)
    if WINDOWS:
        kw["creationflags"] = (getattr(subprocess, "DETACHED_PROCESS", 0)
                               | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0) | breakaway)
    else:
        kw["start_new_session"] = True
    try:
        try:
            child = spawn(argv, **kw)
        except OSError:
            if not (WINDOWS and breakaway):
                raise
            kw["creationflags"] &= ~breakaway          # a job that refuses breakaway: detached all the same
            child = spawn(argv, **kw)
    except OSError as e:
        (folder / LOCK).unlink(missing_ok=True)
        say(json.dumps({"error": f"the update did not start ({e.strerror or e})"}))
        return 1
    # The lock is the update's, not this process's, which ends now.
    if isinstance(getattr(child, "pid", None), int):
        hold_lock(child.pid)
    say(json.dumps({"started": True, "log": str(folder / APP_LOG)}))
    return 0


def gone(pid: int, wait: float = 30.0) -> bool:
    """Whether the process `pid` has ended, waiting up to `wait` seconds."""
    until = time.monotonic() + wait
    if WINDOWS:
        import ctypes
        kernel = ctypes.windll.kernel32
        handle = kernel.OpenProcess(0x00100000, False, pid)        # SYNCHRONIZE
        if not handle:
            return True
        try:
            return kernel.WaitForSingleObject(handle, int(wait * 1000)) == 0
        finally:
            kernel.CloseHandle(handle)
    while time.monotonic() < until:
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        except OSError:
            return True
        time.sleep(0.2)
    return False


def after_quit(pid: int | None = None) -> bool:
    """Longhand quitting, by the person's choice (the menu's Quit, Cmd+Q;
    not `longhand quit`, which an update itself asks, nor the session
    ending): with "Install when I quit" in Settings and a newer version
    ready, its update started now, in a process of its own that waits for
    this one to end and does not start Longhand again. What's new shows
    the next time Longhand opens. Whether it started."""
    try:
        u = _updates()
        if u.mode() != "quit" or update_running() or not u.ready(u.installed(ROOT)):
            return False
        last = u.last_update()
        if last and last.get("ok") is False:
            return False            # one that did not finish is said first, not tried again unseen
    except Exception:  # noqa: BLE001 — Longhand quits as it always did
        return False
    import io
    return start_app_update(io.StringIO(), after_quit=pid or os.getpid()) == 0


def app_update(after_quit_pid: int | None = None) -> int:
    """The update itself, in the process start_app_update made: what it
    says to update-app.log, how it ended to update-result.json.
    `after_quit_pid`: the Longhand that quit for it, waited for first, and
    not started again."""
    global on_step, handed_off
    folder = app_folder()
    folder.mkdir(parents=True, exist_ok=True)
    handed_off = False
    hold_lock(os.getpid())            # the lock this run's, whoever started it
    log = folder / APP_LOG
    begun = time.time()
    code = 1
    told: list[bool] = []
    try:
        with open(log, "w", encoding="utf-8", buffering=1) as f:
            heard: list[str] = []

            class Out:
                def write(self, text: str) -> None:
                    f.write(text)
                    heard.append(text)

                def flush(self) -> None:
                    f.flush()

            def ended(code: int, old: str, new: str) -> None:
                told.append(True)
                lines = "".join(heard).splitlines()
                why = next((line[len("longhand update: "):] for line in lines if line.startswith("longhand update: ")), "")
                if code != 0 and not why:
                    why = "the install did not end well"
                try:
                    write_result({"ok": code == 0, "from": old, "to": new, "why": why[:400],
                                  "log": str(log), "at": time.time()})
                except OSError:
                    pass

            def stepped(name: str) -> None:
                path = folder / PROGRESS
                tmp = path.with_name(path.name + ".tmp")
                tmp.write_text(json.dumps({"step": name, "at": time.time()}) + "\n", encoding="utf-8")
                os.replace(tmp, path)

            when = "as Longhand quit" if after_quit_pid else "chosen in the page"
            f.write(f"longhand update, {when}, {datetime.datetime.now():%Y-%m-%d %H:%M}\n")
            if after_quit_pid and not gone(after_quit_pid):
                f.write("Longhand did not quit within 30 seconds: the update waits for the next time\n")
                return 1
            on_step = stepped
            try:
                code = update(out=Out(), ended=ended, **({"restart": False} if after_quit_pid else {}))
            except Exception as e:  # noqa: BLE001 — said, and the page told
                import traceback
                f.write(traceback.format_exc())
                if not told:
                    heard.append(f"longhand update: it stopped on an error ({type(e).__name__}: {e})\n")
                    ended(1, "", "")
                code = 1
            whole = folder / "update.log"
            try:
                if not handed_off and whole.stat().st_mtime >= begun - 1:
                    f.write("\n— what the install said, whole —\n" + whole.read_text(encoding="utf-8", errors="replace"))
            except OSError:
                pass
    finally:
        on_step = None
        if not handed_off:            # on Windows install.ps1 holds it until it ends
            (folder / LOCK).unlink(missing_ok=True)
    return code


# ------------------------------------------------------------ uninstall


def left_behind() -> list[str]:
    """What uninstall leaves, on every system, so that nothing surprises:
    the person's own, and what a reinstall would use again."""
    config = config_home() / "longhand"
    state = state_home() / "longhand"
    vault = ""
    try:
        vault = str(json.loads((config / "config.json").read_text(encoding="utf-8")).get("vault") or "")
    except (OSError, ValueError, AttributeError):
        pass
    python = pathlib.Path(sys.prefix)
    in_copy = release_copy() and (python == ROOT or ROOT in python.parents)     # said with the copy, and its size
    backups = sorted((config_home() / "omarchy").glob("shell.json.bak-longhand-*"))
    lines = [f"  your notes: {os.path.expanduser(vault)}" if vault else "",
             f"  the config: {config}" if config.exists() else "",
             f"  Longhand's state (the agent's runs, the timer, logs): {state}" if state.exists() else "",
             f"  Longhand's Python: {python}" if sys.prefix != getattr(sys, "base_prefix", sys.prefix) and not in_copy else "",
             code_left(),
             (f"  the copies of shell.json kept before each change: {backups[0].parent / 'shell.json.bak-longhand-*'}"
              f" ({len(backups)})") if backups else ""]
    return [line for line in lines if line]


def release_copies() -> list[pathlib.Path]:
    """The copies of Longhand the one-line install made: this one, and the
    one before it (app.old); none in a git checkout."""
    if not release_copy():
        return []
    before = ROOT.with_name(ROOT.name + ".old")
    return [ROOT] + ([before] if before.is_dir() else [])


def size(path: pathlib.Path) -> int:
    """The bytes under `path`, links not followed."""
    total = 0
    for folder, _, files in os.walk(path):
        for name in files:
            try:
                total += os.lstat(os.path.join(folder, name)).st_size
            except OSError:
                pass
    return total


def megabytes(n: int) -> str:
    return "under 1 MB" if n < 1_000_000 else f"{n / 1_000_000:,.0f} MB"


def code_left() -> str:
    """Longhand's own code: a git checkout, or the copy the one-line install
    made (and the one before it, kept by the last update), with its size:
    its .venv, Qt and all, is most of it."""
    copies = release_copies()
    if not copies:
        return f"  the code: {ROOT}"

    def said(path: pathlib.Path) -> str:
        python = ", Qt and its Python in it" if (path / ".venv").is_dir() else ""
        return f"{path} ({megabytes(size(path))}{python})"
    return f"  the copy of Longhand in {said(copies[0])}" + (f", and the one before it, {said(copies[1])}"
                                                           if len(copies) > 1 else "")


def remove_line(copies: list[pathlib.Path]) -> str:
    """The line that removes the copies, as this system's shell takes it."""
    if WINDOWS:
        return "Remove-Item -Recurse -Force " + ", ".join(f"'{p}'" for p in copies)
    return "rm -rf " + " ".join(shlex.quote(str(p)) for p in copies)


def say_left_behind(say, lines: list[str] | None = None, ask: bool = True) -> None:
    """What uninstall leaves, then for a release copy the line that removes
    it, or from a terminal (not on Windows, where this Python runs from the
    copy) the question whether to remove it now: No unless y. The notes
    and the config are never removed."""
    say("left as they are (delete them yourself to remove everything):")
    for line in (left_behind() if lines is None else lines):
        say(line)
    copies = release_copies()
    if not copies:
        return
    if WINDOWS:
        say(f"to remove the copy of Longhand too, once this has ended (in PowerShell):\n  {remove_line(copies)}")
        return
    if ask and sys.stdin is not None and sys.stdin.isatty():
        try:
            answer = input(f"Remove the copy of Longhand too ({megabytes(sum(size(p) for p in copies))})? "
                           "Your notes and settings stay. [y/N] ")
        except EOFError:
            answer = ""
        if answer.strip().lower() in ("y", "yes"):
            for path in copies:
                remove(path, say)
            return
    say(f"to remove the copy of Longhand too:  {remove_line(copies)}")


def remove_agent_definitions(say) -> None:
    """The agent's definitions `longhand-agent install` wrote into
    opencode's folder; nothing else of opencode's."""
    folder = config_home() / "opencode" / "agent"
    for name in AGENT_DEFINITIONS:
        path = folder / name
        try:
            path.unlink()
            say(f"removed {path}")
        except FileNotFoundError:
            pass
        except OSError as e:
            say(f"not removed: {path} ({e.strerror or e})")


def into_checkout(path: pathlib.Path) -> bool:
    """A link that points into this checkout."""
    if not path.is_symlink():
        return False
    target = pathlib.Path(os.path.realpath(path))
    return target == ROOT or ROOT in target.parents


def unregister_plugins(xdg_cfg: pathlib.Path, say) -> None:
    """The three ids out of shell.json's plugins[] and every bar.layout
    section, the file as it was kept beside it first (register_plugins in
    tools/install, the other way)."""
    shell_json = xdg_cfg / "omarchy" / "shell.json"
    try:
        sh = json.loads(shell_json.read_text())
    except FileNotFoundError:
        return
    except (OSError, ValueError) as e:
        say(f"{shell_json} could not be read ({e}): Longhand's plugins may still be named in it")
        return
    if not isinstance(sh, dict):
        return

    def ours(w):
        return str(w.get("id") if isinstance(w, dict) else w) in PLUGINS

    changed = False
    if isinstance(sh.get("plugins"), list) and any(ours(p) for p in sh["plugins"]):
        sh["plugins"] = [p for p in sh["plugins"] if not ours(p)]
        changed = True
    layout = (sh.get("bar") or {}).get("layout") if isinstance(sh.get("bar"), dict) else None
    if isinstance(layout, dict):
        for section, side in layout.items():
            if isinstance(side, list) and any(ours(w) for w in side):
                layout[section] = [w for w in side if not ours(w)]
                changed = True
    if not changed:
        return
    backup = shell_json.with_name(f"shell.json.bak-longhand-{datetime.datetime.now():%Y%m%d-%H%M%S}")
    if backup.exists():                         # the install's, of this same second: kept too
        backup = backup.with_name(backup.name + "-uninstall")
    shutil.copy2(shell_json, backup)
    tmp = shell_json.with_name("shell.json.tmp")
    tmp.write_text(json.dumps(sh, indent=2, ensure_ascii=False) + "\n")
    os.replace(tmp, shell_json)
    say(f"switched off in {shell_json}: {', '.join(PLUGINS)} (the file as it was: {backup.name})")


def launcher_ours(entry: pathlib.Path, icons: pathlib.Path) -> bool:
    """The launcher's entry is Longhand's: a link into this checkout, or the
    file tools/theme_icon.py writes (its Icon= in Longhand's icon folder, or
    the repo's entry with only Icon= changed)."""
    if entry.is_symlink():
        return into_checkout(entry)
    try:
        text = entry.read_text(errors="replace")
        repo = (ROOT / "launcher" / "longhand.desktop").read_text(errors="replace")
    except OSError:
        return False
    if f"Icon={icons}" in text:
        return True
    strip = lambda s: [line for line in s.splitlines() if not line.startswith("Icon=")]  # noqa: E731
    return strip(text) == strip(repo)


def hyprkeys():
    spec = importlib.util.spec_from_file_location("longhand_upkeep_hyprkeys", ROOT / "plugin-page" / "hyprkeys.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def remove(path: pathlib.Path, say) -> None:
    try:
        if path.is_dir() and not path.is_symlink():
            shutil.rmtree(path)
        else:
            path.unlink()
        say(f"removed {path}")
    except FileNotFoundError:
        pass
    except OSError as e:
        say(f"not removed: {path} ({e.strerror or e})")


def interactive() -> bool:
    """Whether a person can answer on stdin. On Windows NUL (a pipe from
    nowhere, `stdin=DEVNULL`) says isatty() too, being a character device;
    a console's handle is the one GetConsoleMode answers for."""
    if sys.stdin is None or not sys.stdin.isatty():
        return False
    if not WINDOWS:
        return True
    try:
        import ctypes
        import msvcrt
        handle = msvcrt.get_osfhandle(sys.stdin.fileno())
        mode = ctypes.c_ulong()
        return bool(ctypes.windll.kernel32.GetConsoleMode(ctypes.c_void_p(handle), ctypes.byref(mode)))
    except (OSError, ValueError, AttributeError):
        return False


def declined(what: str, say, ask: bool = True) -> bool:
    """From a terminal, `longhand uninstall` asks once before it removes
    anything, the same on every system (2026-11-29: macOS, Windows and
    other Linux desktops removed at once). True when the answer was not
    yes: nothing is removed, and that is said. No terminal, or `--yes`:
    not asked."""
    if not ask or not interactive():
        return False
    try:
        answer = input(f"Take Longhand off this computer ({what})?\nYour notes and settings stay. [y/N] ")
    except EOFError:
        answer = ""
    if answer.strip().lower() in ("y", "yes"):
        return False
    say("nothing removed")
    return True


def uninstall(yes: bool = False, out=None) -> int:
    """`longhand uninstall` on Linux (module docstring)."""
    say = _say(out)
    if declined("its commands, launcher entry, plugins and keys", say, ask=not yes):
        return 1
    xdg_cfg, xdg_data, home = config_home(), data_home(), pathlib.Path.home()
    code = 0

    # 1. The keys the page keeps in Hyprland, the person's own lines back.
    try:
        done = hyprkeys().release()
    except Exception as e:  # noqa: BLE001 — the rest is still taken away
        done = f"error: {e}"
    if done.startswith("error: "):
        say(f"the page's Hyprland keys were not given back: {done[7:]}")
        code = 1
    elif done:
        say(done)

    # 2. The page's window, in its own process (linux/omarchy-window): saved
    # and stopped before the page it runs is taken away.
    # A window that does not answer (or a launcher that will not run) is
    # said, and the rest is still taken away.
    window = pathlib.Path.home() / ".local" / "bin" / "longhand-window"
    if window.exists():
        try:
            subprocess.run([str(window), "quit"], capture_output=True, stdin=subprocess.DEVNULL, timeout=30)
        except (OSError, subprocess.TimeoutExpired) as e:
            say(f"the page's window did not quit ({'no answer in 30 s' if isinstance(e, subprocess.TimeoutExpired) else e})")

    # The plugins: out of shell.json, then their folders.
    unregister_plugins(xdg_cfg, say)
    for pid in PLUGINS:
        folder = xdg_cfg / "omarchy" / "plugins" / pid
        if folder.exists() or folder.is_symlink():
            remove(folder, say)

    # 3. The launcher's entry and icon, the themed icons, the theme-set hook.
    icons = state_home() / "longhand" / "icon"
    entry = xdg_data / "applications" / "longhand.desktop"
    if entry.exists() or entry.is_symlink():
        if launcher_ours(entry, icons):
            remove(entry, say)
        else:
            say(f"left: {entry} (not the one this checkout installed)")
    icon = xdg_data / "icons" / "hicolor" / "scalable" / "apps" / "longhand.svg"
    if into_checkout(icon):
        remove(icon, say)
    for themed in sorted(icons.glob("longhand-*.svg")) if icons.is_dir() else ():
        remove(themed, say)
    if icons.is_dir() and not any(icons.iterdir()):
        icons.rmdir()
    hook = home / ".config" / "omarchy" / "hooks" / "theme-set.d" / "longhand-icon"
    try:
        if str(ROOT / "tools" / "theme_icon.py") in hook.read_text(errors="replace"):
            remove(hook, say)
    except OSError:
        pass

    # 4. The commands: only the links into this checkout.
    bindir = home / ".local" / "bin"
    for name in COMMANDS:
        path = bindir / name
        if into_checkout(path):
            remove(path, say)
        elif path.is_symlink() and "longhand" in os.path.realpath(path):
            say(f"left: {path} → {os.path.realpath(path)} (another checkout's)")

    # 5. The agent's definitions.
    remove_agent_definitions(say)

    say("Longhand is off this computer.")
    say_left_behind(say, ask=not yes)
    return code


if __name__ == "__main__":
    # `python tools/upkeep.py app-update`: start_app_update's process.
    if sys.argv[1:] == ["app-update"]:
        sys.exit(app_update())
    # …and as Longhand quit (after_quit): the process to wait for first.
    if sys.argv[1:2] == ["app-update"] and sys.argv[2:3] == ["--after-quit"] and len(sys.argv) == 4 and sys.argv[3].isdigit():
        sys.exit(app_update(int(sys.argv[3])))
    print("upkeep: run by `longhand update` and `longhand uninstall`", file=sys.stderr)
    sys.exit(2)
