"""A hidden window's graphics given back after a while (windows/idle_graphics.py,
the Mac host's): hidden past the delay, a Qt Quick window stops keeping its
graphics and its platform window goes; shown again, it is made anew and
keeps its graphics again; shown before the delay, nothing is given back;
a delay of 0 gives nothing back.

Offscreen, with PySide6 (on the Mac, Windows and Linux desktop runners);
without PySide6 it says skip.

Run: python3 tests/run_all.py idle_graphics
"""
import importlib
import os
import pathlib
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    try:
        import PySide6  # noqa: F401
    except ImportError:
        print("skip: no PySide6 here (the Mac host's; run on a Mac, Windows or Linux desktop runner)")
        return 0
    os.environ["QT_QPA_PLATFORM"] = "offscreen"
    sys.path.insert(0, str(ROOT / "windows"))
    from PySide6.QtCore import QEvent, QObject
    from PySide6.QtGui import QGuiApplication, QPlatformSurfaceEvent
    from PySide6.QtQuick import QQuickWindow

    app = QGuiApplication.instance() or QGuiApplication([])

    class Surface(QObject):
        """Whether a window has its platform surface, from the window's own
        events (PySide6 has no QWindow.handle())."""
        def __init__(self, w):
            super().__init__()
            self.there = False
            w.installEventFilter(self)

        def eventFilter(self, obj, ev):
            if ev.type() == QEvent.Type.PlatformSurface:
                self.there = ev.surfaceEventType() == QPlatformSurfaceEvent.SurfaceEventType.SurfaceCreated
            return False

    def made(w):
        w.resize(200, 120)
        s = Surface(w)
        w.show()
        spin(0.3, lambda: s.there)
        return s

    def spin(seconds, until=None):
        end = time.time() + seconds
        while time.time() < end:
            app.processEvents()
            if until and until():
                return True
            time.sleep(0.01)
        return bool(until and until())

    os.environ["LONGHAND_IDLE_GRAPHICS_S"] = "0.2"
    import idle_graphics
    importlib.reload(idle_graphics)
    check(idle_graphics._delay_ms() == 200, "LONGHAND_IDLE_GRAPHICS_S sets the delay")

    shown = QQuickWindow()
    shown_s = made(shown)
    hidden_early = QQuickWindow()
    early_s = made(hidden_early)
    check(shown_s.there and early_s.there, "two windows shown, each with its surface")
    watch = idle_graphics.install(app)  # noqa: F841  (held)
    spin(0.1)

    print("1. hidden past the delay: the graphics and the platform window go")
    shown.hide()
    check(spin(2.0, lambda: not shown_s.there), "its platform window is given back")
    check(not shown.isPersistentGraphics() and not shown.isPersistentSceneGraph(),
          "it no longer keeps its graphics or scene graph")

    print("2. shown again: made anew, keeping its graphics again")
    shown.show()
    check(spin(1.0, lambda: shown_s.there), "a platform window again")
    check(shown.isPersistentGraphics() and shown.isPersistentSceneGraph(), "it keeps its graphics again")

    print("3. called back before the delay: nothing is given back")
    # Hidden for well under the delay, timed: a busy runner that stalls
    # past it (the delay given back on its own, as it should be) tries
    # again, up to a few times, rather than failing (a flake, 2026-12-09).
    for _ in range(5):
        spin(1.0, lambda: early_s.there and hidden_early.isPersistentGraphics())
        began = time.monotonic()
        hidden_early.hide()
        spin(0.02)
        hidden_early.show()
        if time.monotonic() - began < 0.1:
            break
    kept = not spin(0.5, lambda: not (early_s.there and hidden_early.isPersistentGraphics()))
    check(kept and early_s.there and hidden_early.isPersistentGraphics(),
          "a page put away and called back at once keeps everything")

    print("3b. shown and hidden again before a frame: given back again all the same")
    shown.hide()
    check(spin(2.0, lambda: not shown_s.there), "given back once more")
    shown.show()
    shown.hide()   # no frame in between
    check(spin(2.0, lambda: not shown.isPersistentGraphics() and not shown_s.there),
          "…and after the delay, given back again (not kept for good)")
    shown.show()
    check(spin(1.0, lambda: shown_s.there) and shown.isPersistentGraphics(), "…and made anew when shown")

    print("3c. with a log: the first frame after a show is timed, once")
    log = pathlib.Path(tempfile.mkdtemp(prefix="idle-graphics-")) / "log.txt"
    os.environ["LONGHAND_IDLE_GRAPHICS_LOG"] = str(log)
    importlib.reload(idle_graphics)
    timed = QQuickWindow()
    timed.setTitle("timed")
    timed_s = made(timed)
    timed.hide()
    logged = idle_graphics.install(app)  # noqa: F841  (held)
    spin(0.1)
    timed.show()
    spin(1.0, lambda: log.exists() and "first frame" in log.read_text())
    for _ in range(3):
        timed.update()
        spin(0.1)
    text = log.read_text() if log.exists() else ""
    check(text.count("timed: first frame") == 1, f"one line for the show ({text.strip().splitlines()})")
    del os.environ["LONGHAND_IDLE_GRAPHICS_LOG"]
    check(timed_s.there, "…the window drawn")

    print("4. a delay of 0: never given back")
    os.environ["LONGHAND_IDLE_GRAPHICS_S"] = "0"
    importlib.reload(idle_graphics)
    never = QQuickWindow()
    never_s = made(never)
    still = idle_graphics.install(app)  # noqa: F841  (held)
    never.hide()
    spin(0.6)
    check(never_s.there and never.isPersistentGraphics(), "kept as Qt keeps it")

    print(f"\n{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
