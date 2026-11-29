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


def host() -> int:
    surroundings()
    sys.path.insert(0, str(HERE))
    sys.path.insert(0, str(REPO / "windows"))
    import longhand_host
    return longhand_host.main()
