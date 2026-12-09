"""A note's words are kept when the disk does not take them
(plugin-page/Service.qml, 2026-12-09).

Checked on the service alone under quickshell, offscreen, against a
throwaway vault; the steps that change the disk outside are played from
here, between the service's own:

- today's note deleted outside, then opened again: not seeded again from
  the template, its words not taken from the page (they were: the template
  came back over them, the undo history with it); the next word typed
  writes them back;
- a write the system refuses (the file made read-only; a folder in its
  place when this runs as root, whom a mode does not stop): no error that
  hides the editor, the page waits as for a write on its way, another day
  is not opened over the words, the same note opened again does not lay the
  disk's older text over them, words typed meanwhile wait; once the file
  can be written again the newest text lands by itself;
- the note changed outside while a write of ours was on its way: read
  before the next write, not written over (the watcher's change was
  dropped while a write was live, and the next save wrote over it).

Run: python3 tests/run_all.py note_keep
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
# 6 s (a slow machine), saying what it saw. `WANT x` asks this script to
# change the disk; it answers by writing x into the marker file.
QML = """import QtQuick
import Quickshell
import Quickshell.Io
import "page"
ShellRoot {
  Service {
    id: svc; landWait: 800; retryWait: 300
    onExternalChange: function (before) { root.before = before }
    onWriteFailed: function (why) { root.told += 1 }
  }
  id: root
  property string before: "-"
  property int told: 0
  property string marker: Quickshell.env("KEEP_MARKER")
  function read(p) {
    var x = new XMLHttpRequest()
    x.open("GET", "file://" + p, false)
    try { x.send() } catch (e) { return "" }
    return x.responseText
  }
  function onDisk() { return read(svc.notePath) }
  function answered(w) { return read(root.marker).trim() === w }
  property int step: 0
  property int ticks: 0
  function next() { step++; ticks = 0 }
  function say(what) {
    console.log(what + " exists=" + svc.exists + " saving=" + svc.saving + " stalled=" + svc.stalled
                + " writeError=" + JSON.stringify(svc.writeError) + " error=" + JSON.stringify(svc.error)
                + " path=" + svc.notePath.split("/").pop() + " told=" + root.told
                + " body=" + JSON.stringify(svc.body) + " disk=" + JSON.stringify(onDisk()))
  }
  Timer {
    interval: 100; repeat: true; running: true
    onTriggered: {
      ticks++
      var late = ticks > 60
      if (late) { say("LATE step=" + step); Qt.quit(); return }
      switch (step) {
      case 0: if (svc.configured) { svc.openToday(); next() } break
      case 1: if (svc.ready && !svc.saving) { svc.save("kept words\\n"); next() } break
      case 2: if (!svc.saving) { say("WRITTEN"); console.log("WANT gone"); next() } break
      case 3: if (!svc.exists) { svc.openToday(); next() } break
      case 4: if (ticks > 3 && !svc.rereading) { say("REOPENED"); svc.save(svc.body + "typed\\n"); next() } break
      case 5: if (!svc.saving && svc.exists) { say("BACK"); console.log("WANT ro"); next() } break
      case 6: if (root.answered("ro")) { svc.save(svc.body + "refused words\\n"); next() } break
      case 7: if (svc.writeError !== "") { say("REFUSED"); svc.openDate("2000-01-01"); svc.openToday(); next() } break
      case 8: if (ticks > 3) { say("HELD"); svc.save(svc.body + "while refused\\n"); console.log("WANT rw"); next() } break
      case 9: if (root.answered("rw") && !svc.saving) { say("LANDED"); next() } break
      case 10:
        // A write of ours held on its way (as test_note_save plays one),
        // and the note changed outside meanwhile.
        if (ticks > 3) { svc.saving = true; console.log("WANT outside"); next() } break
      case 11: if (root.answered("outside") && svc.changedDuring) { svc.save(svc.body + "mine\\n"); next() } break
      case 12: if (!svc.saving) { say("OUTSIDE"); console.log("BEFORE " + JSON.stringify(root.before)); console.log("WANT ro"); next() } break
      // Refused twice, and the page kept the words elsewhere (Page.setAside):
      // the service lets go, and another day opens.
      case 13: if (root.answered("ro")) { svc.save(svc.body + "never written\n"); next() } break
      case 14: if (svc.refusals >= 2) { say("TWICE refusals=" + svc.refusals); svc.letGo(); svc.openDate("2000-01-01"); next() } break
      case 15: if (svc.ready && svc.noteDate === "2000-01-01") { say("LEFT"); Qt.quit() } break
      }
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
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="note-keep-test-"))
    vault, cfg, state = tmp / "vault", tmp / "config", tmp / "state"
    (vault / "Daily").mkdir(parents=True)
    (vault / "tpl").mkdir()
    (vault / "tpl" / "daily.md").write_text("TEMPLATE {{date}}\n")
    (cfg / "longhand").mkdir(parents=True)
    (cfg / "longhand" / "config.json").write_text(json.dumps(
        {"vault": str(vault), "daily": {"dir": "Daily", "format": "YYYY-MM-DD", "template": "tpl/daily"}}))
    shell = tmp / "shell"
    shell.mkdir()
    (shell / "page").symlink_to(ROOT / "plugin-page")
    (shell / "shell.qml").write_text(QML)
    marker = tmp / "marker"
    note = vault / "Daily" / (datetime.date.today().isoformat() + ".md")
    env = dict(os.environ, XDG_CONFIG_HOME=str(cfg), XDG_STATE_HOME=str(state), QT_QPA_PLATFORM="offscreen",
               QML_XHR_ALLOW_FILE_READ="1", KEEP_MARKER=str(marker))
    # A mode stops no one running as root: a folder where the note is does.
    as_root = hasattr(os, "geteuid") and os.geteuid() == 0
    held = ""
    p = subprocess.Popen(["timeout", "60", "quickshell", "-p", str(shell / "shell.qml")], env=env,
                         stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    out = []
    for raw in p.stdout:
        out.append(raw)
        l = raw.rstrip()
        if l.endswith("WANT gone"):
            note.unlink()
            marker.write_text("gone")
        elif l.endswith("WANT ro"):
            if as_root:
                held = note.read_text()
                note.unlink()
                note.mkdir()
            else:
                note.chmod(0o444)
            marker.write_text("ro")
        elif l.endswith("WANT rw"):
            if as_root:
                note.rmdir()
                note.write_text(held)
            else:
                note.chmod(0o644)
            marker.write_text("rw")
        elif l.endswith("WANT outside"):
            note.write_text(note.read_text() + "outside line\n")
            marker.write_text("outside")
    p.wait()
    out = "".join(out)

    written = line(out, "WRITTEN")
    check('disk="kept words\\n"' in written, f"the words are written ({written!r})")
    reopened = line(out, "REOPENED")
    check("exists=false" in reopened and 'body="kept words\\n"' in reopened and "disk=\"\"" in reopened,
          f"deleted outside and opened again: not seeded from the template, its words kept ({reopened!r})")
    check("TEMPLATE" not in reopened, "…the template nowhere")
    back = line(out, "BACK")
    check('disk="kept words\\ntyped\\n"' in back, f"…and the next word typed writes them back ({back!r})")

    refused = line(out, "REFUSED")
    check("saving=true stalled=true" in refused and 'error=""' in refused and 'writeError=""' not in refused,
          f"a refused write is a stall, not an error that hides the editor ({refused!r})")
    check("told=1" in refused, "…said once")
    held_line = line(out, "HELD")
    check(f"path={note.name}" in held_line and "refused words" in held_line,
          f"another day is not opened over the words, nor the older disk text laid over them ({held_line!r})")
    check("not opening" in out, "…and the shell's log says why")
    landed = line(out, "LANDED")
    check("saving=false stalled=false" in landed and 'writeError=""' in landed
          and 'disk="kept words\\ntyped\\nrefused words\\nwhile refused\\n"' in landed,
          f"once the file can be written, the newest text lands by itself ({landed!r})")
    check("told=1" in landed, "…the refusal said once, however often it was tried")

    outside = line(out, "OUTSIDE")
    check("outside line" in outside and "mine" not in outside.split("disk=")[-1],
          f"a change made outside while a write was on its way is read, not written over ({outside!r})")
    before = line(out, "BEFORE")
    check('"kept words\\ntyped\\nrefused words\\nwhile refused\\n"' in before,
          f"…and the page is told what the file held before it ({before!r})")
    twice = line(out, "TWICE")
    check("saving=true" in twice, f"refused again after its retry, still held ({twice!r})")
    left = line(out, "LEFT")
    check("path=2000-01-01.md" in left and "saving=false" in left and 'writeError=""' in left,
          f"let go (its words kept aside by the page): another day opens ({left!r})")
    check(note.is_dir() or "never written" not in note.read_text(), "…and the refused note is left as it was on disk")
    check("LATE step=" not in out, "every step came")
    check(not any(w in out for w in ("ReferenceError", "TypeError", "Unable to assign", "is not a type", "non-existent property")),
          "…with no QML errors")
    if failures:
        print(out[-4000:])
    if note.exists() and not note.is_dir():
        note.chmod(0o644)
    shutil.rmtree(tmp, ignore_errors=True)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
