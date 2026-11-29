"""One short sound, played and done: what `pw-play --volume=0.6 file` is on
Omarchy, and never while Focus / Do Not Disturb is active on macOS.

    play_sound.py [--volume 0.6] [--force] FILE

`--force`: a sound asked for by hand (Settings' "hear it"), played in a
Focus too, as the page plays it on Omarchy without asking the shell.

Uses macOS's built-in `/usr/bin/afplay -v <volume>`. Checks Focus / Do Not
Disturb in `~/Library/DoNotDisturb/DB/Assertions.json` (fail-open if macOS
denies read access to that folder, as it does to an app without Full Disk
Access). The timer's bell, from Longhand.app, is not played here: it rings
as its notification's sound, which macOS keeps quiet in a Focus itself
(macos/usernotify.py).
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit

VOLUME = 0.6


def path_of(named: str) -> str:
    if named.startswith("file:"):
        named = unquote(urlsplit(named).path)
    return named


def dnd_path() -> Path:
    override = os.environ.get("LONGHAND_DND_PATH")
    if override:
        return Path(override)
    return Path.home() / "Library" / "DoNotDisturb" / "DB" / "Assertions.json"


def silenced() -> bool:
    """Whether macOS Focus / Do Not Disturb has notifications silenced."""
    if os.environ.get("LONGHAND_SILENT"):
        return True
    p = dnd_path()
    try:
        raw = json.loads(p.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return False
    if not isinstance(raw, dict):
        return False
    for entry in raw.get("data") or []:
        if not isinstance(entry, dict):
            continue
        for record in entry.get("storeAssertionRecords") or []:
            # One kept on a schedule (night hours, synced from a phone) stays
            # in the file all day, on or not (2026-11-29: one from October
            # 19th silenced every sound at nine in the morning). Its hours are
            # not in the file: only a Focus turned on by hand counts.
            lifetime = ((record or {}).get("assertionDetails") or {}).get("assertionDetailsLifetime") or {}
            if lifetime.get("assertionDetailsLifetimeType") != "schedule":
                return True
    return False


def main(argv: list[str]) -> int:
    volume = VOLUME
    if len(argv) >= 2 and argv[0] == "--volume":
        try:
            volume = float(argv[1])
        except ValueError:
            pass
        argv = argv[2:]
    force = bool(argv) and argv[0] == "--force"
    if force:
        argv = argv[1:]
    if not argv:
        return 2
    path = path_of(argv[0])
    log = os.environ.get("LONGHAND_PLAY_LOG")
    if log:
        with open(log, "a", encoding="utf-8", newline="\n") as f:
            f.write(path + "\n")
        return 0
    if os.environ.get("LONGHAND_SILENT") or (not force and silenced()):
        return 0
    if sys.platform != "darwin":
        return 2
    player = shutil.which("afplay") or "/usr/bin/afplay"
    if not os.path.isfile(player):
        return 1
    v = max(0.0, min(1.0, volume))
    try:
        r = subprocess.run([player, "-v", f"{v:.3f}", path], stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15)
        return r.returncode
    except (OSError, subprocess.TimeoutExpired):
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
