"""What Qt says (QML warnings, TypeErrors in the page), into host.log.

On Windows, under pythonw (the Start menu's and the tray's Longhand), Qt
does not write its messages to stderr: it sends them to the debugger
channel (OutputDebugString), where nothing reads them, so a page throwing
on every redraw left host.log empty (found on the ThinkPad, 2026-12-05).
Here they go to the given stream instead (host.log, to_log()), each message
said at most REPEATS times, then once that it keeps being said, so a
warning on every redraw cannot fill the file.
"""
from __future__ import annotations

REPEATS = 3


def install(stream):
    """Qt's messages to `stream`; returns the handler (held by Qt as well)."""
    from PySide6.QtCore import qInstallMessageHandler

    seen: dict[str, int] = {}

    def said(mode, context, message: str) -> None:
        n = seen.get(message, 0) + 1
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
