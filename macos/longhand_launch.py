"""`pomo`, `longhand-agent`, `longhand-check`, `longhand-read`, `longhand-doctor`
and `longhand` on macOS.

Installing `macos/` (`pip install -e macos` into Longhand's Python 3.11+ venv)
places these commands beside that Python; `longhand install` links them into
~/.local/bin. Each runs the script directly in the repo so a git pull is the
update.

On macOS, `pomo` runs `cli/pomo.py` rather than the bash `cli/pomo` (macOS
ships Bash 3.2, BSD date/sed, and no flock). All commands also ensure Homebrew
paths (/opt/homebrew/bin, /usr/local/bin) and the venv bin folder are on PATH
so GUI-launched runs find node, gitleaks, poppler, pandoc, and model CLIs.
"""
from __future__ import annotations

import os
import runpy
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent


def surroundings() -> None:
    """Ensure Longhand's venv bin and standard macOS tool dirs are on PATH."""
    parts = [p for p in os.environ.get("PATH", "").split(os.pathsep) if p]
    front = [str(Path(sys.executable).parent)]
    extras = [
        str(Path.home() / ".local" / "bin"),
        "/opt/homebrew/bin",
        "/opt/homebrew/sbin",
        "/usr/local/bin",
        "/Library/TeX/texbin",
    ]
    new_front = [p for p in front if p and p not in parts]
    new_back = [p for p in extras if p and p not in parts and p not in new_front and os.path.isdir(p)]
    if new_front or new_back:
        os.environ["PATH"] = os.pathsep.join(new_front + parts + new_back)
    os.environ.setdefault("PYTHONUTF8", "1")
    os.environ.setdefault("PYTHONIOENCODING", "utf-8")


def run(relative: str) -> int:
    script = REPO / relative
    surroundings()
    sys.path.insert(0, str(script.parent))
    sys.argv[0] = str(script)
    try:
        runpy.run_path(str(script), run_name="__main__")
    except SystemExit as e:
        if e.code is None:
            return 0
        if isinstance(e.code, int):
            return e.code
        print(e.code, file=sys.stderr)
        return 1
    return 0


def pomo() -> int:
    return run("cli/pomo.py")


def agent() -> int:
    return run("agent/longhand-agent")


def check() -> int:
    return run("cli/longhand-check")


def read() -> int:
    return run("cli/longhand-read")


def doctor() -> int:
    return run("tools/doctor")


def through_app() -> None:
    """`longhand` from a terminal goes through Longhand.app when the app was
    made from this venv and is its own Python (macos/shortcuts.py): one
    Longhand, whose notifications are the app's (2026-11-29). The app is
    opened as the Dock opens it, by LaunchServices (`open`), and the
    terminal gets its prompt back: the app is nobody's child, so closing
    the terminal's tab does not quit it (it took the terminal over, and its
    SIGHUP quit Longhand), and what macOS asks (Downloads, notifications)
    is asked for Longhand, not for the terminal. Info.plist's LSEnvironment
    starts its Python; the arguments come as LONGHAND_ARGS, with what the
    terminal's environment says of Longhand (`open_argv`). Not for install,
    uninstall and update, which rewrite the app, nor for a `--check` run. Returns
    only when it does not go through the app.
    Called by longhand_host.main once the arguments are read (`--help` is
    answered before it) and no Longhand answered on the socket (`longhand quit`
    and a second `longhand` never start the app)."""
    if os.environ.get("LONGHAND_IN_APP") or os.environ.get("LONGHAND_NO_APP"):
        return
    if any(a in ("install", "uninstall", "update", "--check") for a in sys.argv[1:]):
        return
    import plistlib
    import subprocess
    apps = Path(os.environ.get("LONGHAND_APPS_DIR") or Path.home() / "Applications")
    bundle = apps / "Longhand.app"
    contents = bundle / "Contents"
    exe = contents / "MacOS" / "Longhand"
    try:
        info = plistlib.loads((contents / "Info.plist").read_bytes())
    except (OSError, ValueError):
        return
    env = info.get("LSEnvironment")
    made_from = info.get("LonghandVenv")
    if not env or not made_from or not os.access(exe, os.X_OK) or not os.access(OPEN, os.X_OK):
        return
    if os.path.realpath(made_from) != os.path.realpath(sys.prefix):
        return
    argv = open_argv(bundle, env, sys.argv[1:], os.getcwd())
    try:
        r = subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.SubprocessError) as e:
        print(f"longhand: could not open {bundle.name} ({e}); Longhand runs here instead", file=sys.stderr)
        return
    if r.returncode != 0:
        print(f"longhand: could not open {bundle.name} ({r.stderr.strip()}); Longhand runs here instead",
              file=sys.stderr)
        return
    raise SystemExit(0)


OPEN = "/usr/bin/open"
# What of the terminal's environment the app is given: what says where
# Longhand's config, state and keys are (a sandbox, a test), and Qt's own.
PASSED = ("LONGHAND_", "XDG_", "QT_")
# Options naming a file, read by an app whose working folder is not the
# terminal's (LaunchServices starts it in /).
PATH_OPTIONS = ("--sandbox", "--shot")


def absolute_args(args: list[str], cwd: str) -> list[str]:
    out: list[str] = []
    take = False
    for a in args:
        if take:
            a, take = os.path.join(cwd, os.path.expanduser(a)), False
        elif a in PATH_OPTIONS:
            take = True
        elif a.split("=", 1)[0] in PATH_OPTIONS and "=" in a:
            k, v = a.split("=", 1)
            a = k + "=" + os.path.join(cwd, os.path.expanduser(v))
        out.append(a)
    return out


def log_file() -> Path:
    """Where the app says what it says, as it does started at login
    (shortcuts.logs_dir)."""
    return Path(os.environ.get("LONGHAND_LOGS") or Path.home() / "Library" / "Logs" / "Longhand") / "longhand.log"


def open_argv(bundle: Path, env: dict, args: list[str], cwd: str) -> list[str]:
    """`open` for Longhand.app: a new one (`-n`: one running for another
    config, a sandbox's, is not this one, and it answered nothing on this
    one's socket), given the arguments and the environment `app_environment`
    merges (of the terminal's, only PASSED), what it says going where it
    goes when started at login."""
    merged = app_environment(env, absolute_args(args, cwd))
    given = {k: v for k, v in merged.items()
             if k in ("PATH", "LONGHAND_ARGS") or (k.startswith(PASSED) and k not in env)}
    argv = [OPEN, "-n", "-a", str(bundle)]
    for k, v in sorted(given.items()):
        argv += ["--env", f"{k}={v}"]
    log = log_file()
    try:
        log.parent.mkdir(parents=True, exist_ok=True)
        argv += ["--stdout", str(log), "--stderr", str(log)]
    except OSError:
        pass
    return argv


def app_environment(env: dict, args: list[str]) -> dict:
    """The terminal's environment with the app's over it, but one PATH: the
    app's first (what Longhand finds at login, where it was installed), then
    what this terminal has that it has not — a tool installed since, found
    as the terminal finds it (2026-11-29: the app's PATH replaced the
    terminal's)."""
    import json
    merged = {**os.environ, **env, "LONGHAND_ARGS": json.dumps(args)}
    ours = [p for p in str(env.get("PATH") or "").split(os.pathsep) if p]
    theirs = [p for p in os.environ.get("PATH", "").split(os.pathsep) if p and p not in ours]
    if ours or theirs:
        merged["PATH"] = os.pathsep.join(ours + theirs)
    return merged


def host() -> int:
    # `longhand` becomes Longhand.app once it has parsed what was asked and
    # found no Longhand running (longhand_host.main, through_app).
    surroundings()
    sys.path.insert(0, str(HERE))
    sys.path.insert(0, str(REPO / "windows"))
    import longhand_host
    return longhand_host.main()
