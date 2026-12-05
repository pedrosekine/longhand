"""A hidden window's graphics, given back after it has stayed hidden a while.

Qt keeps a Qt Quick window's graphics (its Metal device, swap chain and
scene graph) after the window is hidden, so showing it again is instant. On
a Mac that is ~64 MB of IOSurface held all day by a page that sits in the
menu bar (measured on the Air, 2026-12-05: 85 MB before the overlay was
first shown, 64 MB of IOSurface more after it was put away, still there
minutes later). On Windows (Direct3D 11, the ThinkPad's Intel UHD,
2026-12-05) a closed page held 64 MB of GPU memory and ~75 MB more private
memory for good; given back, a reopen after a long rest took ~100 ms
against ~75 ms. Here a window hidden for `after_ms` lets those go
(persistentGraphics and persistentSceneGraph off, then releaseResources),
and a window shown again takes the setting back at once, so a page put
away and called back within the delay is as quick as before; only a page
called back after a longer rest builds its graphics again.

LONGHAND_IDLE_GRAPHICS_S sets the delay in seconds (0: never give them
back). LONGHAND_IDLE_GRAPHICS_LOG names a file where each show says how
long it took to the first frame and whether the graphics had been given
back (for measuring; off by default).
"""
from __future__ import annotations

import os
import time

AFTER_MS = 120_000
SCAN_MS = 60_000


def _delay_ms() -> int:
    raw = os.environ.get("LONGHAND_IDLE_GRAPHICS_S", "").strip()
    if not raw:
        return AFTER_MS
    try:
        return max(0, int(float(raw) * 1000))
    except ValueError:
        return AFTER_MS


def install(app):
    """Watch the app's Qt Quick windows; returns the object to hold."""
    from PySide6.QtCore import QObject, QTimer
    from PySide6.QtQuick import QQuickWindow
    import shiboken6

    after = _delay_ms()
    log_path = os.environ.get("LONGHAND_IDLE_GRAPHICS_LOG", "").strip()

    def log(line: str) -> None:
        if not log_path:
            return
        try:
            with open(log_path, "a", encoding="utf-8") as f:
                f.write(time.strftime("%H:%M:%S ") + line + "\n")
        except OSError:
            pass

    class Watch(QObject):
        def __init__(self):
            super().__init__(app)
            self.seen: dict[int, dict] = {}
            self.scan_timer = QTimer(self)
            self.scan_timer.setInterval(SCAN_MS)
            self.scan_timer.timeout.connect(self.scan)
            if after > 0:
                self.scan_timer.start()
                QTimer.singleShot(0, self.scan)

        def scan(self) -> None:
            """Windows the page makes later (a pane's own window) are found here."""
            for w in app.topLevelWindows():
                if not isinstance(w, QQuickWindow):
                    continue
                key = shiboken6.getCppPointer(w)[0]
                if key in self.seen:
                    continue
                state = {"released": False, "shown_at": 0.0, "timer": QTimer(self)}
                state["timer"].setSingleShot(True)
                state["timer"].setInterval(after)
                state["timer"].timeout.connect(lambda w=w, s=state: self.release(w, s))
                self.seen[key] = state
                w.visibleChanged.connect(lambda v, w=w, s=state: self.visible(w, s, v))
                w.frameSwapped.connect(lambda w=w, s=state: self.drawn(w, s))
                w.destroyed.connect(lambda *_, k=key: self.forget(k))
                if not w.isVisible():
                    state["timer"].start()

        def forget(self, key: int) -> None:
            state = self.seen.pop(key, None)
            if state:
                state["timer"].stop()

        def visible(self, w, state, shown: bool) -> None:
            if shown:
                state["timer"].stop()
                if state["released"]:
                    w.setPersistentGraphics(True)
                    w.setPersistentSceneGraph(True)
                state["shown_at"] = time.perf_counter()
            else:
                state["timer"].start()

        def drawn(self, w, state) -> None:
            if state["shown_at"]:
                ms = (time.perf_counter() - state["shown_at"]) * 1000
                log(f"{w.title() or w.objectName() or 'window'}: first frame {ms:.0f} ms"
                    f" ({'graphics given back before' if state['released'] else 'graphics kept'})")
                state["shown_at"] = 0.0
                state["released"] = False

        def release(self, w, state) -> None:
            if w.isVisible() or state["released"]:
                return
            w.setPersistentGraphics(False)
            w.setPersistentSceneGraph(False)
            w.releaseResources()
            # On the Mac the IOSurfaces are the native window's (its NSView's Metal
            # layer), not Qt's renderer's: only the platform window going
            # lets them go (measured: releaseResources alone kept 64 MB).
            # Shown again, Qt makes it anew; the shims dress it again on
            # every show (configureOverlay, paintTitleBar).
            QTimer.singleShot(0, lambda: None if w.isVisible() else w.destroy())
            state["released"] = True
            log(f"{w.title() or w.objectName() or 'window'}: graphics given back after {after // 1000} s hidden")

    return Watch()
