"""Another notes folder chosen in Settings is taken at once
(plugin-page/Service.qml, `notesMoved`; Page.qml, notesMoved).

Until 2026-12-09 the config read again named the new folder, but the page
was set up already: `configured` stayed true, nothing said the folder had
changed, and what was typed went on into the old folder's note until a
restart. Checked here, on the service alone under quickshell, offscreen:

- a config read again with only the model changed says nothing;
- one naming another folder says `notesMoved`, once;
- what was typed before is written to the note it was typed in, the old
  folder's, and today's note then opens in the new folder.

Run: python3 tests/test_notes_moved.py
"""
import datetime
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


# Each step waits on a condition, polled every 100 ms, and gives up after
# 4 s, saying what it saw. The page's part (flush, then today's note) is
# played by the shell here, as Page.notesMoved does it.
QML = """import QtQuick
import Quickshell
import Quickshell.Io
import "page"
ShellRoot {
  Service {
    id: svc
    onNotesMoved: {
      moves++
      save("old words\\nmore old words\\n")
      console.log("MOVED path=" + notePath)
    }
  }
  property int moves: 0
  property int step: 0
  property int ticks: 0
  function next() { step++; ticks = 0 }
  // The config as Settings writes it (`setup set`, `setup vault`): put
  // in place whole, then read again by hand.
  Process { id: cp; onExited: svc.reloadConfig() }
  function write(from) { cp.command = ["cp", from, svc.configPath]; cp.running = true }
  Timer {
    interval: 100; repeat: true; running: true
    onTriggered: {
      ticks++
      var late = ticks > 40
      if (step === 0) { if (svc.configured) { svc.openToday(); next() } else if (late) { console.log("NOCONFIG " + svc.configError); Qt.quit() } }
      else if (step === 1) { if ((svc.ready && !svc.saving) || late) { svc.save("old words\\n"); next() } }
      else if (step === 2) { if (!svc.saving || late) { write(Quickshell.env("CFG_MODEL")); next() } }
      else if (step === 3) { if (ticks > 5) { console.log("MODEL moves=" + moves + " model=" + svc.config.model); write(Quickshell.env("CFG_B")); next() } }
      else if (step === 4) { if ((moves > 0 && !svc.saving) || late) { svc.openToday(); next() } }
      else if (step === 5) { if (svc.ready || late) { console.log("OPENED moves=" + moves + " path=" + svc.notePath); Qt.quit() } }
    }
  }
}
"""


def line(out: str, tag: str) -> str:
    return next((l for l in out.splitlines() if f" {tag} " in l or l.endswith(f" {tag}")), "")


def main() -> int:
    if not shutil.which("quickshell"):
        print("skip: no quickshell")
        return 0
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="notes-moved-test-"))
    a, b, cfg, state = tmp / "a", tmp / "b", tmp / "config", tmp / "state"
    for v in (a, b):
        (v / "Daily").mkdir(parents=True)
    (cfg / "longhand").mkdir(parents=True)
    cfg_a = {"vault": str(a), "daily": {"dir": "Daily", "format": "YYYY-MM-DD", "template": ""}, "model": "x/y"}
    cfg_b = {"vault": str(b), "daily": {"dir": "Daily", "format": "YYYY-MM-DD", "template": ""}, "model": "x/y"}
    (cfg / "longhand" / "config.json").write_text(json.dumps(cfg_a))
    (tmp / "model.json").write_text(json.dumps(dict(cfg_a, model="none")))
    (tmp / "b.json").write_text(json.dumps(cfg_b))
    shell = tmp / "shell"
    shell.mkdir()
    (shell / "page").symlink_to(ROOT / "plugin-page")
    (shell / "shell.qml").write_text(QML)
    env = dict(os.environ, XDG_CONFIG_HOME=str(cfg), XDG_STATE_HOME=str(state), QT_QPA_PLATFORM="offscreen",
               CFG_MODEL=str(tmp / "model.json"), CFG_B=str(tmp / "b.json"))
    r = subprocess.run(["timeout", "40", "quickshell", "-p", str(shell / "shell.qml")], env=env,
                       stdin=subprocess.DEVNULL, capture_output=True, text=True)
    out = r.stdout + r.stderr
    today = datetime.date.today().isoformat()

    check("moves=0 model=none" in line(out, "MODEL"), f"the model changed alone says nothing ({line(out, 'MODEL')!r})")
    moved = line(out, "MOVED")
    check(str(a / "Daily" / f"{today}.md") in moved, f"another folder says so, the old note still open then ({moved!r})")
    old = (a / "Daily" / f"{today}.md")
    check(old.is_file() and old.read_text() == "old words\nmore old words\n",
          "what was typed is written to the note it was typed in, in the old folder")
    opened = line(out, "OPENED")
    check("moves=1" in opened and str(b / "Daily" / f"{today}.md") in opened,
          f"…once, and today's note then opens in the new folder ({opened!r})")
    check(not (b / "Daily" / f"{today}.md").exists(), "…where nothing of the old note's was written")
    check(not any(w in out for w in ("ReferenceError", "TypeError", "Unable to assign", "is not a type", "non-existent property")),
          "…with no QML errors")
    if failures:
        print(out[-3000:])
    shutil.rmtree(tmp, ignore_errors=True)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
