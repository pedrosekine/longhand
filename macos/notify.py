"""A notification on macOS, as `notify-send TITLE BODY` gives one on Omarchy.

`pomo` says a session ran out this way. With Longhand running in the menu bar,
this hands the message over its Unix domain socket so the running Longhand
shows it; without it, `osascript` posts a native macOS notification safely via
argv (no string interpolation into AppleScript).

    notify.py TITLE BODY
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
    LaunchAgent, Spotlight, and a terminal on macOS. An explicit path in /tmp
    (scoped by uid and config hash) lets every caller reach the same host and
    stays well under macOS's 104-byte sun_path limit.
    """
    config = os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")
    digest = hashlib.md5(os.path.abspath(config).encode("utf-8")).hexdigest()[:12]
    uid = os.getuid() if hasattr(os, "getuid") else 0
    return f"/tmp/longhand-{uid}-{digest}.sock"


def to_longhand(title: str, body: str) -> bool:
    """Deliver to the running Longhand host over its Unix domain socket."""
    path = instance_name()
    if not os.path.exists(path):
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.0)
            s.connect(path)
            s.sendall((json.dumps({"do": "notify", "title": title, "body": body}) + "\n").encode("utf-8"))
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


def notify(title: str, body: str) -> bool:
    return to_longhand(title, body) or osascript_notify(title, body)


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    return 0 if notify(argv[0], argv[1]) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
