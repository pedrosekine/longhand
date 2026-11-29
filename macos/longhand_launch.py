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
    Longhand, whose notifications are the app's (2026-11-29). The app's
    Python is started as macOS starts it (Info.plist's LSEnvironment), the
    arguments in LONGHAND_ARGS. Not for install and uninstall, which rewrite
    the app, nor for a `--check` run. Returns only when it does not.
    Called by longhand_host.main once the arguments are read (`--help` is
    answered before it) and no Longhand answered on the socket (`longhand quit`
    and a second `longhand` never start the app)."""
    if os.environ.get("LONGHAND_IN_APP") or os.environ.get("LONGHAND_NO_APP"):
        return
    if any(a in ("install", "uninstall", "--check") for a in sys.argv[1:]):
        return
    import plistlib
    apps = Path(os.environ.get("LONGHAND_APPS_DIR") or Path.home() / "Applications")
    contents = apps / "Longhand.app" / "Contents"
    exe = contents / "MacOS" / "Longhand"
    try:
        info = plistlib.loads((contents / "Info.plist").read_bytes())
    except (OSError, ValueError):
        return
    env = info.get("LSEnvironment")
    made_from = info.get("LonghandVenv")
    if not env or not made_from or not os.access(exe, os.X_OK):
        return
    if os.path.realpath(made_from) != os.path.realpath(sys.prefix):
        return
    os.execve(str(exe), [str(exe)], app_environment(env, sys.argv[1:]))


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
