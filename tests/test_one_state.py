#!/usr/bin/env python3
"""One thing, one state: every place in the page that draws a box or a
deadline asks the page what it is (`page.rowShut`, `page.rowDropped`,
`page.rowLate`, `page.deadlineState`, `page.boxRow`), never the task
list, the store or the tick drawn this frame (`doneNow`) on its own.

Why: the same box is on screen in more than one place at once (its row on
the dashboard or the board, its card beside them, the sidebar's deadlines,
a step in its parent's card). Each place that wrote its own rule drifted
from the others: on 2026-12-02 a box bound to a deadline, ticked on the
dashboard, stayed open on its card until the next check, minutes later,
because the card asked the task list and the row asked the store.

A new view file is held to this by default. A file that draws something
else (the note's own lines, a sample, the planner's proposals) is listed
in ALLOWED with its reason.

Run: python3 tests/test_one_state.py
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAGE = ROOT / "plugin-page"
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


ALLOWED = {
    "Page.qml": "where the one state is kept and answered",
    "Deadlines.qml": "the store itself",
    "NoteEditor.qml": "draws the note's own lines: the line is the box",
    "ThemeSheet.qml": "a sample note, not a box",
    "BarWidget.qml": "counts the planner's proposals, not deadlines",
}

RULES = [
    (re.compile(r"\bdoneNow\b"), "reads the tick drawn this frame (doneNow) itself"),
    (re.compile(r"""\.status\s*[!=]==?\s*["'](open|done|cancelled|hidden)["']"""), "reads a deadline's status itself"),
    # Not a call (`setup.done()`), not the page, not a row's own `done`
    # (Dashboard's dashRow takes it from page.rowShut).
    (re.compile(r"\b(?!page\b|dashRow\b)\w+\.(?:done|cancelled)\b(?!\s*\()"), "reads a box's done/cancelled itself"),
]
# A line that reads something else under the same name (a proposal card's
# `done`, a job's callback) says so where it stands: `// one-state: why`.
OPT_OUT = "// one-state:"


def comment_free(line: str) -> str:
    # A `//` comment may name what it no longer does; a URL has no `//` here.
    return line.split("//", 1)[0]


views = sorted(p for p in PAGE.glob("*.qml") if p.name not in ALLOWED)
check(len(views) > 20, f"the page's view files are found ({len(views)})")
for name in ALLOWED:
    check((PAGE / name).exists(), f"{name} is still a file (else drop it from ALLOWED)")

for rx, what in RULES:
    bad = []
    for f in views:
        for n, line in enumerate(f.read_text().splitlines(), 1):
            if rx.search(comment_free(line)) and OPT_OUT not in line:
                bad.append(f"{f.name}:{n}: {line.strip()[:110]}")
    check(not bad, f"no view {what}; ask the page (rowShut, rowDropped, rowLate, deadlineState)"
          + ("".join("\n       " + b for b in bad)))

# The shared rule itself: one place, and the card and the rows both use it.
page = (PAGE / "Page.qml").read_text()
for fn in ("thingKey", "rowShut", "rowDropped", "rowLate", "deadlineState", "boxRow"):
    check(re.search(r"\bfunction " + fn + r"\(", page) is not None, f"Page.qml answers {fn}()")
for f, fn in (("Dashboard.qml", "rowShut"), ("WeekBoard.qml", "rowShut"), ("Margin.qml", "rowShut"),
              ("Margin.qml", "boxRow"), ("TaskCard.qml", "rowShut"), ("TaskCard.qml", "boxRow"), ("Sidebar.qml", "deadlineState")):
    check(("page." + fn + "(") in (PAGE / f).read_text(), f"{f} asks page.{fn}()")

# A box bound to a deadline is that deadline: its tick reaches its line in
# any note at once, not at the next check.
tbl = re.search(r"function tickBoundLine\(id, done\) \{(.*?)\n  \}", page, re.S)
check(tbl is not None and "editFile.add(" in tbl.group(1), "a deadline's line in another note is ticked at once (editFile)")

sys.exit(1 if failures else 0)
