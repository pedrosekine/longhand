"""A notification on macOS, as `notify-send TITLE BODY` gives one on Omarchy.

`pomo` says a session ran out this way. With Longhand running in the menu bar,
this hands the message over its Unix domain socket so the running Longhand
shows it; without it, `osascript` posts a native macOS notification safely via
argv (no string interpolation into AppleScript).

With `--sound FILE` (the timer's bell) the sound goes with it: Longhand.app
rings it as the notification's own sound, which macOS keeps quiet in a Focus
(macos/usernotify.py); with no Longhand to take it, it is rung here
(play_sound.py).

    notify.py [--sound FILE] TITLE BODY
"""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import socket
import subprocess
import sys
from pathlib import Path

APPLESCRIPT = (
    "on run argv\n"
    "  display notification (item 2 of argv) with title (item 1 of argv)\n"
    "end run\n"
)


def instance_name() -> str:
    """Stable Unix domain socket path for one Longhand config on macOS.

    Qt's QLocalServer puts relative names in $TMPDIR, which differs between a
    LaunchAgent, Spotlight, and a terminal on macOS. An explicit path, scoped
    by config hash, lets every caller reach the same host and stays under
    macOS's 104-byte sun_path limit. In the person's own
    ~/Library/Caches/Longhand (made 0700): until 2026-12-09 it was in /tmp,
    where another user of the Mac could make the socket or the lock beside
    it first, and keep Longhand from starting or answer in its place. /tmp
    under the uid only when that path is too long for a socket.
    """
    config = os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")
    digest = hashlib.md5(os.path.abspath(config).encode("utf-8")).hexdigest()[:12]
    folder = Path.home() / "Library" / "Caches" / "Longhand"
    path = str(folder / f"longhand-{digest}.sock")
    if len(path.encode("utf-8")) < 100:
        try:
            folder.mkdir(mode=0o700, parents=True, exist_ok=True)
            folder.chmod(0o700)         # made before by another (a cache's default 0755): its owner's alone
            return path
        except OSError:
            pass
    uid = os.getuid() if hasattr(os, "getuid") else 0
    return f"/tmp/longhand-{uid}-{digest}.sock"


def to_longhand(title: str, body: str, sound: str = "") -> bool:
    """Deliver to the running Longhand host over its Unix domain socket."""
    path = instance_name()
    if not os.path.exists(path):
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.0)
            s.connect(path)
            said = {"do": "notify", "title": title, "body": body}
            if sound:
                said["sound"] = sound
            s.sendall((json.dumps(said) + "\n").encode("utf-8"))
        return True
    except OSError:
        return False


def osascript_notify(title: str, body: str) -> bool:
    if sys.platform != "darwin":
        return False
    osa = shutil.which("osascript") or "/usr/bin/osascript"
    if not os.path.isfile(osa):
        return False
    try:
        r = subprocess.run([osa, "-", title, body], input=APPLESCRIPT, text=True,
                           capture_output=True, timeout=15)
        return r.returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def ring(sound: str) -> None:
    """The bell, by play_sound.py (afplay, quiet in a Focus it can read)."""
    player = Path(__file__).resolve().parent / "play_sound.py"
    try:
        subprocess.run([sys.executable, str(player), "--volume", "0.6", sound], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        pass


def notify(title: str, body: str, sound: str = "") -> bool:
    if to_longhand(title, body, sound):
        return True
    said = osascript_notify(title, body)
    if sound:
        ring(sound)
    return said


def main(argv: list[str]) -> int:
    sound = ""
    if len(argv) >= 2 and argv[0] == "--sound":
        sound, argv = argv[1], argv[2:]
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    return 0 if notify(argv[0], argv[1], sound) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
