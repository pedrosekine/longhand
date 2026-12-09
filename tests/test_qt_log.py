"""Qt's messages into host.log (windows/qt_log.py): a warning is written with
its kind, a message said over and over is written a few times and then once
that it keeps being said, and nothing more; messages each new are all
written while the count stays bounded; six threads speaking at once are
counted and written as one would be.

With PySide6 (Mac, Windows and Linux desktop runners); without it, skip.

Run: python3 tests/run_all.py qt_log
"""
import io
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def counts(handler) -> dict:
    """The handler's own count of what it was told."""
    return next(c.cell_contents for c in handler.__closure__ if isinstance(c.cell_contents, dict))


def main() -> int:
    try:
        from PySide6.QtCore import qInstallMessageHandler, qWarning
    except ImportError:
        print("skip: no PySide6 here")
        return 0
    sys.path.insert(0, str(ROOT / "windows"))
    import qt_log

    out = io.StringIO()
    qt_log.install(out)
    try:
        qWarning("qrc:/Page.qml:7114: TypeError: Cannot read property 'skipped' of null")
        lines = out.getvalue().splitlines()
        check(lines == ["qt warning: qrc:/Page.qml:7114: TypeError: Cannot read property 'skipped' of null"],
              f"a warning is written, with its kind ({lines})")
        for _ in range(20):
            qWarning("on every redraw")
        lines = [l for l in out.getvalue().splitlines() if "on every redraw" in l]
        check(len(lines) == qt_log.REPEATS + 1, f"said 20 times, written {qt_log.REPEATS} times and once more ({len(lines)})")
        check("not written any more" in lines[-1], "…the last saying it keeps being said")

        many = io.StringIO()
        seen = counts(qt_log.install(many))
        for i in range(qt_log.SEEN + 50):
            qWarning(f"each new {i}")
        check(len(many.getvalue().splitlines()) == qt_log.SEEN + 50 and len(seen) <= qt_log.SEEN,
              f"messages each new: all written, and at most {qt_log.SEEN} kept count of ({len(seen)})")

        import threading
        threaded = io.StringIO()
        seen = counts(qt_log.install(threaded))

        def speak():
            for i in range(300):
                qWarning(f"from a thread {i % 7}")
        threads = [threading.Thread(target=speak) for _ in range(6)]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        got = threaded.getvalue().splitlines()
        check(len(got) == 7 * (qt_log.REPEATS + 1) and sum(seen.values()) == 6 * 300,
              f"said from six threads at once: counted and written as from one ({len(got)} lines)")
    finally:
        qInstallMessageHandler(None)

    print(f"\n{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
