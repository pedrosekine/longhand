"""What Qt says (QML warnings, TypeErrors in the page), into host.log.

On Windows, under pythonw (the Start menu's and the tray's Longhand), Qt
does not write its messages to stderr: it sends them to the debugger
channel (OutputDebugString), where nothing reads them, so a page throwing
on every redraw left host.log empty (found on the ThinkPad, 2026-12-05).
Here they go to the given stream instead (host.log, to_log()), each message
said at most REPEATS times, then once that it keeps being said, so a
warning on every redraw cannot fill the file.

Qt calls the handler from whichever thread speaks (the render thread, a
QML loader's), so the count and the write are under a lock. The count is
kept for at most SEEN different messages, then started again, so messages
that are each new (an address, a time in them) cannot grow it for good.
"""
from __future__ import annotations

import threading

REPEATS = 3
SEEN = 2000


def install(stream):
    """Qt's messages to `stream`; returns the handler (held by Qt as well)."""
    from PySide6.QtCore import qInstallMessageHandler

    seen: dict[str, int] = {}
    lock = threading.Lock()

    def said(mode, context, message: str) -> None:
        with lock:
            n = seen.get(message, 0) + 1
            if n == 1 and len(seen) >= SEEN:
                seen.clear()
            seen[message] = n
            if n > REPEATS + 1:
                return
            kind = getattr(mode, "name", str(mode)).removeprefix("Qt").removesuffix("Msg").lower()
            line = f"qt {kind}: {message}" if n <= REPEATS else \
                f"qt {kind}: (said again; not written any more this run) {message}"
            try:
                stream.write(line + "\n")
            except (OSError, ValueError, AttributeError):
                pass

    qInstallMessageHandler(said)
    return said
