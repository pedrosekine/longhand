"""Later.qml, the page's Qt.callLater for a part that can be taken away.

Since Qt 6.10 a function queued with Qt.callLater still runs after its
object is destroyed, in a context that is no more ("attempted to evaluate a
function in an invalid context"); on Windows and macOS the host then dies
(2026-12-07: `qt_host closed IPC during dash`, exit 0xC0000005 on Windows,
-11 on macOS as closeAll took a PDF's tab). Later queues on a timer the part
owns, so a call goes with it.

Checked here, offscreen with PySide6 (skip without it):
  - a call queued by a part a Loader then takes away never runs, nor one a
    list's row queued on its own Later before the list dropped the row;
  - Qt.callLater's own rules: queued twice before it runs, a function runs
    once, with the last arguments, in the last place it was queued; one
    that throws does not stop the rest;
  - no part of the page but Page.qml itself (and PageStub.qml, which stays)
    queues with Qt.callLater: they all go through Later. Nor do the bar's
    widgets (plugin/, plugin-deadline/: the deadline popup's rows went
    unseen until 2026-12-09); the popup keeps a copy of Later.qml, the same
    to the letter.

Read from the files too, without Qt (2026-12-09, the deferred-call sweep):
  - the page never hands a loaded sheet's own function to Qt.callLater
    (`Qt.callLater(themeSheet.themeKeysRef.forceActiveFocus)`): closed before
    it runs, the sheet is gone and its function with it. A closure of the
    page's that asks whether the sheet is still there does it;
  - a part that a Repeater, a Component or an inline component makes and
    takes away (a delegate) does not queue its own closure or function on a
    Later that outlives it (the dashboard's, the editor's): it has a Later of
    its own, or queues a function of what stays.

Run: python3 tests/run_all.py later
"""
import os
import pathlib
import re
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAGE = ROOT / "plugin-page"
# The bar's widgets (the timer, the deadlines): the deadline popup's rows
# come and go with the list, as the page's parts do.
WIDGETS = [ROOT / "plugin", ROOT / "plugin-deadline"]
failures = 0

# What stays as long as the page does: Page.qml, and the omarchy-shell
# forwarder (a QtObject that cannot hold a timer, never taken away).
STAYS = {"Page.qml", "PageStub.qml", "Later.qml"}

QML = """
import QtQuick
Item {
  id: host   // not `top`: in a delegate that is the Item's own anchor line, and every say() there threw
  property string said: ""
  function say(x) { host.said += String(x) + "\n" }
  Loader {
    id: gone
    sourceComponent: Component {
      Item {
        Later { id: later }
        function hello() { host.say("gone") }
        Component.onCompleted: later.call(hello)
      }
    }
  }
  // A row of a list that the list then drops, as the dashboard's, the
  // board's, the note's and the deadline popup's rows are (2026-12-09).
  property int rows: 0
  Repeater {
    model: host.rows
    Item {
      required property int index
      Later { id: rowLater }
      function hello() { host.say("row " + index) }
      Component.onCompleted: rowLater.call(hello)
    }
  }
  Item {
    id: stays
    Later { id: later }
    function f(x) { host.say("f " + x) }
    function g() { host.say("g") }
  }
  function queue() {
    gone.active = true
    gone.active = false
    host.rows = 2
    host.rows = 1
    later.call(stays.f, 1)
    later.call(stays.g)
    later.call(stays.f, 2)
    later.call(function () { throw new Error("boom") })
    later.call(function () { host.say("after") })
  }
}
"""


def qml_files():
    return sorted(PAGE.glob("*.qml")) + [f for w in WIDGETS for f in sorted(w.glob("*.qml"))]


# A regular expression's literal, where one can stand (`.replace(/\{\{date\}\}/g`).
REGEX = re.compile(r"((?:^|[(,=:\[!&|?{};]|\breturn)\s*)/(?![/*])(?:\\.|\[(?:\\.|[^\]\\])*\]|[^/\\\n])+/[gimsuy]*")


def code_lines(text):
    """The file's lines, strings and regular expressions emptied and
    comments gone (a brace in any would be miscounted)."""
    out, block = [], False
    for line in text.splitlines():
        if block:
            if "*/" not in line:
                out.append("")
                continue
            line, block = line.split("*/", 1)[1], False
        line = REGEX.sub(r"\1/r/", line)
        line = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|`[^`]*`', '""', line)
        line = re.sub(r"/\*.*?\*/", "", line)
        if "/*" in line:
            line, block = line.split("/*", 1)[0], True
        out.append(line.split("//")[0])
    return out


def loader_items():
    """The page's names for what its Loaders hold
    (`readonly property var settingsSheet: settingsSheetLoader.item`)."""
    text = (PAGE / "Page.qml").read_text(encoding="utf-8")
    return set(re.findall(r"property var (\w+): \w+\.item\b", text))


def loaded_functions_queued():
    names = "|".join(sorted(loader_items()))
    if not names:
        return ["no `property var x: loader.item` found in Page.qml"]
    # A function of the sheet's handed over as it is: `(themeSheet.x.f)` in
    # the page, `(page.themeSheet.f, a)` in a part of it (where a bare name
    # is its own id: the dashboard's `dash`); not one called in a closure.
    queued = r"(?:Qt\.callLater|\b\w+\.call)\(\s*"
    in_page = re.compile(queued + r"(?:root\.)?(?:" + names + r")\.[\w.]+\s*[,)]")
    in_part = re.compile(queued + r"(?:\w+\.)?page\.(?:" + names + r")\.[\w.]+\s*[,)]")
    found = []
    for f in qml_files():
        pat = in_page if f == PAGE / "Page.qml" else in_part
        for n, line in enumerate(code_lines(f.read_text(encoding="utf-8")), 1):
            if pat.search(line):
                found.append(f"{f.parent.name}/{f.name}:{n}")
    return found


# What makes the objects inside it and takes them away: each is a delegate.
MAKERS = {"Repeater", "ListView", "GridView", "PathView", "TableView", "Instantiator"}
OPENS = re.compile(r"(?:\b(component)\s+\w+\s*:\s*)?(?:\b(delegate)\s*:\s*)?\b([A-Z][\w.]*)\s*\{$")


def frames(lines):
    """The file's objects, each by where it opens: its type, the ids and the
    Later ids it holds, and whether it is made and taken away (a Repeater's
    delegate, a Component, an inline component); and for each line the
    objects open there, outermost first. (None, None) when the braces do not
    add up."""
    info, stack, at = {}, [], []
    for n, line in enumerate(lines, 1):
        at.append([fr for fr in stack if fr is not None])
        for m in re.finditer(r"[{}]|\bid\s*:\s*(\w+)", line):
            if m.group(1):                  # an id, of the object open there (`Later { id: later }`)
                top = next((fr for fr in reversed(stack) if fr is not None), None)
                if top:
                    info[top]["ids"].add(m.group(1))
                    if info[top]["type"] == "Later" and info[top]["parent"]:
                        info[info[top]["parent"]]["laters"].add(m.group(1))
                continue
            if m.group() == "}":
                if not stack:
                    return None, None
                stack.pop()
                continue
            o = OPENS.search(line[: m.start() + 1])
            if not o:
                stack.append(None)          # a block of script, an object literal, a group
                continue
            parent = next((fr for fr in reversed(stack) if fr is not None), None)
            ptype = info[parent]["type"] if parent else ""
            key = (n, m.start())
            info[key] = {"type": o.group(3), "ids": set(), "laters": set(), "parent": parent,
                         "made": bool(o.group(1)) or bool(o.group(2)) or o.group(3) == "Component"
                         or (ptype in MAKERS and bool(stack) and stack[-1] == parent)}
            stack.append(key)
    if stack:
        return None, None
    return info, at


def delegate_calls_queued():
    """Calls a delegate queues, as a closure or a function of its own, on a
    Later (or Qt.callLater) of something that outlives it."""
    found = []
    for f in qml_files():
        lines = code_lines(f.read_text(encoding="utf-8"))
        info, at = frames(lines)
        name = f"{f.parent.name}/{f.name}"
        if info is None:
            found.append(f"{name}: its braces could not be followed")
            continue
        for n, line in enumerate(lines, 1):
            for m in re.finditer(r"(?:\b(Qt)\.callLater|\b(\w+)\.call)\(\s*(function\b|\w+)?", line):
                here = at[n - 1]
                if not here:
                    continue
                if m.group(1):
                    owner = 0                       # Qt.callLater: as long as the file's root
                else:
                    owner = next((d for d in range(len(here) - 1, -1, -1) if m.group(2) in info[here[d]]["laters"]), None)
                    if owner is None:
                        continue                    # not a Later's
                made = [d for d in range(owner + 1, len(here)) if info[here[d]]["made"]]
                if not made:
                    continue
                first = m.group(3) or ""
                if first == "function" or any(first in info[here[d]]["ids"] for d in range(made[0], len(here))):
                    found.append(f"{name}:{n}")
    return found


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    # Read from the files, without Qt: no part but the page's own queues
    # with Qt.callLater (a comment may still name it).
    found = []
    for f in qml_files():
        if f.parent == PAGE and f.name in STAYS:
            continue
        for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
            if re.search(r"Qt\.callLater\s*\(", line.split("//")[0]):
                found.append(f"{f.parent.name}/{f.name}:{n}")
    check(not found, f"every part of the page and the bar's widgets queues through Later, not Qt.callLater ({found})")
    for w in WIDGETS:
        copy = w / "Later.qml"
        if copy.exists():
            check(copy.read_bytes() == (PAGE / "Later.qml").read_bytes(), f"{w.name}/Later.qml is the page's, to the letter")
    unwrapped = loaded_functions_queued()
    check(not unwrapped, f"the page never queues a loaded sheet's own function, only a closure that asks for the sheet ({unwrapped})")
    outlived = delegate_calls_queued()
    check(not outlived, f"a delegate queues its own calls on a Later of its own, not on one that outlives it ({outlived})")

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
    check("row 1" not in said and "row 0" in said, f"…nor one a list's row queued on its own Later before the list dropped it ({said})")
    check(said.count("f 2") == 1 and "f 1" not in said, f"queued twice, a function runs once, with the last arguments ({said})")
    check("g" in said and "after" in said, f"one that throws does not stop the rest ({said})")
    check(said.index("g") < said.index("f 2") if "f 2" in said and "g" in said else False,
          f"…in the place it was last queued, as Qt.callLater runs a, b, a as b, a ({said})")

    print(f"\n{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
