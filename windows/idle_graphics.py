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
    from PySide6.QtCore import QObject, Qt, QTimer, Slot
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

    def name(w) -> str:
        return w.title() or w.objectName() or "window"

    class Watch(QObject):
        def __init__(self):
            super().__init__(app)
            # Each window's state, by its C++ address: the window itself (its
            # wrapper, checked with shiboken6.isValid before use), its timer,
            # whether its graphics are given back, and `gen`, bumped on every
            # show and hide so a step queued before one does not run after it.
            self.seen: dict[int, dict] = {}
            self.scan_timer = QTimer(self)
            self.scan_timer.setInterval(SCAN_MS)
            # A look for new windows once a minute need not be on the minute:
            # coarse, so the system may fold the wake into others.
            self.scan_timer.setTimerType(Qt.TimerType.VeryCoarseTimer)
            self.scan_timer.timeout.connect(self.scan)
            if after > 0:
                self.scan_timer.start()
                QTimer.singleShot(0, self, self.scan)

        def scan(self) -> None:
            """Windows the page makes later (a pane's own window) are found here."""
            for w in app.topLevelWindows():
                if not isinstance(w, QQuickWindow):
                    continue
                key = shiboken6.getCppPointer(w)[0]
                if key in self.seen:
                    continue
                timer = QTimer(self)
                timer.setSingleShot(True)
                timer.setInterval(after)
                timer.timeout.connect(lambda k=key: self.release(k))
                state = {"window": w, "timer": timer, "released": False, "gen": 0,
                         "shown_at": 0.0, "given_back": False, "timing": False}
                self.seen[key] = state
                w.visibleChanged.connect(lambda v, k=key: self.visible(k, v))
                w.destroyed.connect(lambda *_, k=key: self.forget(k))
                if not w.isVisible():
                    timer.start()

        def forget(self, key: int) -> None:
            state = self.seen.pop(key, None)
            if state:
                state["timer"].stop()
                state["timer"].deleteLater()

        def visible(self, key: int, shown: bool) -> None:
            state = self.seen.get(key)
            if not state:
                return
            state["gen"] += 1
            w = state["window"]
            if not shown:
                state["timer"].start()
                return
            state["timer"].stop()
            if state["released"]:
                w.setPersistentGraphics(True)
                w.setPersistentSceneGraph(True)
                # Kept again from here, whether or not a frame comes before
                # the next hide: that hide gives them back again.
                state["released"] = False
                state["given_back"] = True
            # The first frame's time is only measured with a log to write it
            # to, and only that frame: frameSwapped comes on every frame.
            if log_path:
                state["shown_at"] = time.perf_counter()
                if not state["timing"]:
                    state["timing"] = True
                    w.frameSwapped.connect(self.first_frame)

        @Slot()
        def first_frame(self) -> None:
            # Connected to a slot of this object, so it comes on this thread
            # (frameSwapped is the render thread's).
            w = self.sender()
            if w is None or not shiboken6.isValid(w):
                return
            w.frameSwapped.disconnect(self.first_frame)
            state = self.seen.get(shiboken6.getCppPointer(w)[0])
            if not state:
                return
            state["timing"] = False
            if state["shown_at"]:
                ms = (time.perf_counter() - state["shown_at"]) * 1000
                log(f"{name(w)}: first frame {ms:.0f} ms"
                    f" ({'graphics given back before' if state['given_back'] else 'graphics kept'})")
            state["shown_at"] = 0.0
            state["given_back"] = False

        def release(self, key: int) -> None:
            state = self.seen.get(key)
            if not state:
                return
            w = state["window"]
            if not shiboken6.isValid(w) or w.isVisible() or state["released"]:
                return
            w.setPersistentGraphics(False)
            w.setPersistentSceneGraph(False)
            w.releaseResources()
            # On the Mac the IOSurfaces are the native window's (its NSView's Metal
            # layer), not Qt's renderer's: only the platform window going
            # lets them go (measured: releaseResources alone kept 64 MB).
            # Shown again, Qt makes it anew; the shims dress it again on
            # every show (configureOverlay, paintTitleBar).
            gen = state["gen"]
            QTimer.singleShot(0, self, lambda: self.unmake(key, gen))
            state["released"] = True
            log(f"{name(w)}: graphics given back after {after // 1000} s hidden")

        def unmake(self, key: int, gen: int) -> None:
            """The platform window goes, unless the window was shown (or
            shown and hidden again) since this was asked, or is gone."""
            state = self.seen.get(key)
            if not state or state["gen"] != gen:
                return
            w = state["window"]
            if shiboken6.isValid(w) and not w.isVisible():
                w.destroy()

    return Watch()
