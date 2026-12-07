"""Later.qml, the page's Qt.callLater for a part that can be taken away.

Since Qt 6.10 a function queued with Qt.callLater still runs after its
object is destroyed, in a context that is no more ("attempted to evaluate a
function in an invalid context"); on Windows and macOS the host then dies
(2026-12-07: `qt_host closed IPC during dash`, exit 0xC0000005 on Windows,
-11 on macOS as closeAll took a PDF's tab). Later queues on a timer the part
owns, so a call goes with it.

Checked here, offscreen with PySide6 (skip without it):
  - a call queued by a part a Loader then takes away never runs;
  - Qt.callLater's own rules: queued twice before it runs, a function runs
    once, with the last arguments; one that throws does not stop the rest;
  - no part of the page but Page.qml itself (and PageStub.qml, which stays)
    queues with Qt.callLater: they all go through Later.

Run: python3 tests/run_all.py later
"""
import os
import pathlib
import re
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAGE = ROOT / "plugin-page"
failures = 0

# What stays as long as the page does: Page.qml, and the omarchy-shell
# forwarder (a QtObject that cannot hold a timer, never taken away).
STAYS = {"Page.qml", "PageStub.qml", "Later.qml"}

QML = """
import QtQuick
Item {
  id: top
  property string said: ""
  function say(x) { top.said += String(x) + "\n" }
  Loader {
    id: gone
    sourceComponent: Component {
      Item {
        Later { id: later }
        function hello() { top.say("gone") }
        Component.onCompleted: later.call(hello)
      }
    }
  }
  Item {
    id: stays
    Later { id: later }
    function f(x) { top.say("f " + x) }
    function g() { top.say("g") }
  }
  function queue() {
    gone.active = true
    gone.active = false
    later.call(stays.f, 1)
    later.call(stays.g)
    later.call(stays.f, 2)
    later.call(function () { throw new Error("boom") })
    later.call(function () { top.say("after") })
  }
}
"""


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    # Read from the files, without Qt: no part but the page's own queues
    # with Qt.callLater (a comment may still name it).
    found = []
    for f in sorted(PAGE.glob("*.qml")):
        if f.name in STAYS:
            continue
        for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
            if re.search(r"Qt\.callLater\s*\(", line.split("//")[0]):
                found.append(f"{f.name}:{n}")
    check(not found, f"every part of the page queues through Later, not Qt.callLater ({found})")

    try:
        import PySide6  # noqa: F401
    except ImportError:
        print("skip: no PySide6 here (the rest runs on a Mac, Windows or Linux desktop runner)")
        print(f"\n{failures} failure(s)")
        return 1 if failures else 0
    os.environ["QT_QPA_PLATFORM"] = "offscreen"
    from PySide6.QtCore import QUrl
    from PySide6.QtGui import QGuiApplication
    from PySide6.QtQml import QQmlComponent, QQmlEngine

    app = QGuiApplication.instance() or QGuiApplication([])
    engine = QQmlEngine()
    comp = QQmlComponent(engine)
    # Read as if it were in plugin-page, so `Later` is found beside it.
    comp.setData(QML.encode("utf-8"), QUrl.fromLocalFile(str(PAGE / "test-later.qml")))
    top = comp.create()
    if top is None:
        check(False, f"the test's QML loads ({[e.toString() for e in comp.errors()]})")
        print(f"\n{failures} failure(s)")
        return 1
    from PySide6.QtCore import QMetaObject
    # `queue` queues through the Later of a part that stays, and has a part
    # the Loader makes queue through its own, then takes it away.
    QMetaObject.invokeMethod(top, "queue")
    end = time.time() + 1.0
    while time.time() < end:
        app.processEvents()
        time.sleep(0.01)
    said = str(top.property("said")).splitlines()
    check("gone" not in said, f"a call queued by a part taken away before it runs never runs ({said})")
    check(said.count("f 2") == 1 and "f 1" not in said, f"queued twice, a function runs once, with the last arguments ({said})")
    check("g" in said and "after" in said, f"one that throws does not stop the rest ({said})")
    check(said.index("f 2") < said.index("g") if "f 2" in said and "g" in said else False,
          f"…in the order first queued ({said})")

    print(f"\n{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
