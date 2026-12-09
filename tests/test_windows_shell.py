"""What the shell and Hyprland do for Longhand, as the Windows host does it:

- the keys sheet's six keys from anywhere (windows/winkeys.py, in
  hyprkeys.py's words), and the agent's manual reading them;
- `hyprctl eval` answered inside the host (windows/compositor.py): the
  window raised, the pointer put, the keys let go while the sheet listens;
- Windows' palette under the theme's colors.toml (windows/palette.py);
- the bell at the shell's volume, Windows' Do Not Disturb asked, and a
  notification through the running Longhand (play_sound.py, notify.py);
- a window's place kept across restarts, the tray's seal in the theme's
  colours (host_api.py);
- the page's title bar in the page's paper, a popup's Windows 11 corners
  (windows/dwm.py), and a key Windows would not give Longhand said in the
  keys sheet and the tray;
- the tray saying what the bar's page glyph says: replies waiting, and what
  the agent proposes (windows/Main.qml).

Elsewhere the shell and Hyprland do these, and there is nothing here to test.

Run: python tests\\run_all.py windows_shell
"""
import json
import os
import pathlib
import re
import sys
import tempfile
import time
import wave
from array import array

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    if os.name != "nt":
        print("skip: the Windows host's stand-ins for the shell and Hyprland")
        return 0
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="windows-shell-test-"))
    os.environ["XDG_CONFIG_HOME"] = str(tmp / "config")
    os.environ["XDG_STATE_HOME"] = str(tmp / "state")
    os.environ["LONGHAND_SILENT"] = "1"
    os.environ["QT_QPA_PLATFORM"] = "offscreen"
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    sys.path.insert(0, str(ROOT / "windows"))
    sys.path.insert(0, str(ROOT / "agent"))

    keys(tmp)
    sounds(tmp)
    session_end_heard(tmp)
    frames_taken(tmp)

    from PySide6.QtGui import QGuiApplication
    app = QGuiApplication(sys.argv[:1])
    inside(app)
    palette_file(tmp)
    places_and_icon(tmp)
    placed_again(app)
    frames(app)
    quiet_text(app)
    notify_through_longhand(app)
    tray(app, tmp)
    print(f"\n{failures} failure(s)")
    return 1 if failures else 0


# ------------------------------------------------------------ the six keys

def keys(tmp):
    import winkeys
    import qs_io

    st = winkeys.state()
    page = st["actions"][0]
    check(st["owned"] and [a["id"] for a in st["actions"]] == ["page", "alongside", "deadlines", "pomoPopup", "pomoToggle", "pomoSkip"],
          "the sheet is told Longhand keeps the six already, in hyprkeys.py's order")
    check(page["keys"] == ["Alt+Super+="] and page["own"] == ["Alt+Super+="], f"…each on its own key, as the sheet writes one ({page})")

    for written, sheet in (("Win+Alt+=", "Alt+Super+="), ("Alt+Win+\\", "Alt+Super+\\"), ("Win+Shift+P", "Shift+Super+P"),
                           ("Win+Ctrl+F12", "Ctrl+Super+F12"), ("Win+Alt+Space", "Alt+Super+Space"), ("Win+Shift+5", "Super+5")):
        back, why = winkeys.from_sheet(winkeys.to_sheet(written))
        check(winkeys.to_sheet(written) == sheet and winkeys.parse(back) == winkeys.parse(written.replace("Shift+5", "5")),
              f"{written} is {sheet} to the sheet, and the same key back ({back or why})")
    check(winkeys.from_sheet("Ctrl+Alt+K")[0] == "" and "Win" in winkeys.from_sheet("Ctrl+Alt+K")[1],
          "a key without Win is refused, and why is said")
    real = winkeys.parse("Win+Alt+=", winkeys.layout())
    scan = winkeys.vk_key_scan("=", winkeys.layout())
    check(real and scan not in (-1,) and real[1] == scan & 0xFF,
          f"= is asked of this machine's own layout, through Windows ({real}, {scan:#x})")

    # Moving: the file says only what differs, and a key another of the six
    # had moves from it.
    free = winkeys.free
    winkeys.free = lambda key: True          # no asking Windows here: another Longhand may hold these keys
    try:
        st = winkeys.set_keys("alongside", ["Alt+Super+F9"])
        on_file = json.loads(winkeys.keys_file().read_text(encoding="utf-8"))
        check(not st.get("error") and on_file == {"alongside": "Win+Alt+F9"}, f"a moved key is written, and only it ({on_file})")
        st = winkeys.set_keys("page", ["Alt+Super+F9"])
        by = {a["id"]: a["keys"] for a in st["actions"]}
        check(by["page"] == ["Alt+Super+F9"] and by["alongside"] == [] and "Page alongside" in st["note"],
              f"a key another action had moves here, and the sheet is told from where ({st['note']})")
        st = winkeys.set_keys("page", ["Alt+Super+="], add=True)
        check({a["id"]: a["keys"] for a in st["actions"]}["page"] == ["Alt+Super+F9", "Alt+Super+="], "--add keeps the key it had")
        st = winkeys.set_keys("pomoSkip", [])
        check({a["id"]: a["keys"] for a in st["actions"]}["pomoSkip"] == [] and
              json.loads(winkeys.keys_file().read_text(encoding="utf-8"))["pomoSkip"] == "", "no key at all is written as \"\"")
        for aid in winkeys.ORDER:
            winkeys.set_keys(aid, [winkeys.to_sheet(winkeys.DEFAULTS[aid])])
        check(json.loads(winkeys.keys_file().read_text(encoding="utf-8")) == {}, "each back on its own key, the file says nothing")
        st = winkeys.set_keys("page", ["Ctrl+Alt+K"])
        check(st.get("error") and st["actions"][0]["keys"] == ["Alt+Super+="], "a refused key changes nothing")
        winkeys.keys_file().write_text(json.dumps({"page": ["Win+F9", "Win+Alt+="]}), encoding="utf-8")
        check(winkeys.state()["actions"][0]["keys"] == ["Super+F9", "Alt+Super+="], "a list written by hand is read")
    finally:
        winkeys.free = free
        winkeys.keys_file().unlink(missing_ok=True)

    for path in ("/C:/Users/someone/longhand/plugin-page/hyprkeys.py", "C:/Users/someone/longhand/plugin-page/hyprkeys.py"):
        program, args = qs_io.resolve(["python3", path, "set", "page", "Alt+Super+F9"])
        check(pathlib.Path(args[0]).name == "winkeys.py" and args[1:] == ["set", "page", "Alt+Super+F9"],
              f"the sheet's hyprkeys.py ({path[:4]}…) is answered by winkeys.py")

    refused(winkeys)

    import manual
    k = manual.keys(tmp / "config")
    check(k.get("sys:page") == ["Win+Alt+="] and k.get("sys:pomoToggle") == ["Win+Alt+P"],
          f"the agent's manual says Windows' keys, Win first ({k.get('sys:page')})")
    layouts()


def refused(winkeys):
    """A key Windows would not give the running Longhand (another program
    holds it) is said where a person sees it: the host writes it down each
    time it takes the keys, and the keys sheet, opened, says it. Before,
    it went to stderr, which a Longhand started from the Start menu prints
    to nowhere: the key simply did nothing."""
    import contextlib
    import io

    def opened():
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = winkeys.main(["state"])
        return code, json.loads(out.getvalue())

    code, st = opened()
    check(code == 0 and "error" not in st, f"with every key had, opening the sheet says nothing of it ({st.get('error')})")
    winkeys.keep_problems({"page": "Win+Alt+= is taken by Windows or another program"})
    code, st = opened()
    check(code == 0 and st.get("error", "").startswith("Win+Alt+= is taken by Windows or another program, so “Page (today's note)” has no key"),
          f"one key refused: the sheet says which, and what is left without it ({st.get('error')!r})")
    check([a["keys"] for a in st["actions"]][0] == ["Alt+Super+="], "…and still lists the key the person chose")
    winkeys.keep_problems({"pomoSkip": "Win+Alt+N is taken by Windows or another program",
                           "alongside": "Win+Alt+\\ is taken by Windows or another program"})
    code, st = opened()
    check(st.get("error", "").startswith("2 of these keys do nothing") and st["error"].index("Page alongside") < st["error"].index("Pomo skip"),
          f"several: counted and named, in the sheet's order ({st.get('error')!r})")
    winkeys.keep_problems({})
    check(not winkeys.problems_file().exists() and "error" not in opened()[1], "none refused: the file goes, and the sheet says nothing")


# What VkKeyScanExW answers on each layout (the shift state in the high
# byte: 1 Shift, 6 AltGr), written down here: loading another layout into
# Windows would touch the person's own list of them. Each is the real
# layout's, for the keys asked.
US, INTL, DE, FR, UK = 0x04090409, 0xF0010409, 0x04070407, 0x040C040C, 0x08090809
SCANS = {
    US: {"=": 0x0BB, "+": 0x1BB, "\\": 0x0DC, "?": 0x1BF, "/": 0x0BF},
    INTL: {"=": 0x0BB, "+": 0x1BB, "\\": 0x0DC},          # US-International
    DE: {"=": 0x130, "+": 0x0BB, "\\": 0x6DB, "ß": 0x0DB, "?": 0x1DB, "/": 0x137, "ü": 0x0BA, "#": 0x0BF,
         "¥": 0x841},                      # (not German: a key behind a Kana shift)
    FR: {"=": 0x0BB, "\\": 0x638, "é": 0x032, ";": 0x0BE},
    UK: {"=": 0x0BB, "\\": 0x0E2, "#": 0x0DE},
}
ALT, CTRL, SHIFT, WIN = 0x1, 0x2, 0x4, 0x8


def layouts():
    """A symbol is the key that types it on the layout in use, not a US
    keyboard's; the sheet's words for a key stay its characters."""
    import winkeys
    import hotkeys

    now = [US]
    saved = winkeys.vk_key_scan, winkeys.layout, hotkeys.layout, winkeys.free
    winkeys.vk_key_scan = lambda ch, hkl: SCANS.get(hkl, {}).get(ch, -1)
    winkeys.layout = hotkeys.layout = lambda: now[0]
    winkeys.free = lambda key: True
    try:
        p = winkeys.parse
        check(p("Win+Alt+=", US) == (ALT | WIN, 0xBB) and p("Win+Alt+\\", US) == (ALT | WIN, 0xDC),
              "on a US keyboard the keys are the ones they always were")
        check(p("Win+Alt+=", DE) == (ALT | SHIFT | WIN, 0x30),
              f"on a German one Win+Alt+= is Win+Alt+Shift+0, where = is typed ({p('Win+Alt+=', DE)})")
        check(p("Win+Alt+\\", DE) == (CTRL | ALT | WIN, 0xDB),
              "…and Win+Alt+\\ is AltGr+ß with Win, AltGr being Ctrl+Alt to Windows")
        check(p("Win+Alt+\\", FR) == (CTRL | ALT | WIN, 0x38) and p("Win+Alt+\\", UK) == (ALT | WIN, 0xE2),
              "…AltGr+8 on a French one, and the key by the left Shift on a British one")
        check(p("Win+Alt+Shift+=", DE) == p("Win+Alt+=", DE) and p("Win+Alt+Plus", DE) == (ALT | WIN, 0xBB)
              and p("Win+Alt+Plus", US) == (ALT | SHIFT | WIN, 0xBB),
              "a symbol carries no Shift of its own: the layout says whether it needs one")
        check(p("Win+Alt+?", US) == (ALT | SHIFT | WIN, 0xBF) and p("Win+Alt+?", DE) == (ALT | SHIFT | WIN, 0xDB),
              "? is kept with the Shift that types it, as the sheet heard it pressed")
        check(p("Win+Alt+P", DE) == (ALT | WIN, 0x50) and p("Win+Alt+5", FR) == (ALT | WIN, 0x35)
              and p("Win+F9", DE) == (WIN, 0x78),
              "letters, digits and F-keys are the same keys on every layout (VK_A…, VK_0…)")
        check(p("Win+Alt+ß", DE) == (ALT | WIN, 0xDB) and p("Win+Alt+é", FR) == (ALT | WIN, 0x32)
              and p("Win+Alt+ü", DE) == (ALT | WIN, 0xBA),
              "a letter a US keyboard has not got is the key that types it here")
        check(p("Win+Alt+`", DE) == (ALT | WIN, 0xC0),
              "a symbol this layout has not got is the US keyboard's, rather than no key at all")
        check(p("Win+Alt+Ω", DE) is None and p("Win+Alt+¥", DE) is None,
              "a character no keyboard here types, or one behind a shift no hot key holds, is no key")
        check(p("Win+Alt+=") == (ALT | WIN, 0xBB), "without a layout named, the one typed in now")

        now[0] = DE
        check(winkeys.to_sheet("Win+Alt+ß") == "Alt+Super+ß" and winkeys.from_sheet("Alt+Super+ß") == ("Win+Alt+ß", ""),
              f"ß goes to the sheet and back as ß, not SS ({winkeys.to_sheet('Win+Alt+ß')})")
        check(winkeys.to_sheet("Win+Alt+=") == "Alt+Super+=" and winkeys.shown("Win+Alt+=") == "Win+Alt+="
              and winkeys.shown("Win+Alt+ß") == "Win+Alt+ß",
              f"the sheet and the menu say the symbol, not the keys typing it takes ({winkeys.shown('Win+Alt+=')})")
        back, why = winkeys.from_sheet("Alt+Super+Ω")
        check(back == "" and "no key of this keyboard" in why, f"a key Windows cannot keep is refused, and why is said ({why})")
        st = winkeys.set_keys("pomoSkip", ["Ctrl+Alt+Super+\\"])
        by = {a["id"]: a["keys"] for a in st["actions"]}
        check(by["pomoSkip"] == ["Ctrl+Alt+Super+\\"] and by["alongside"] == [] and "Page alongside" in st["note"],
              f"Win+Ctrl+Alt+\\ is Win+Alt+\\ on a German keyboard, so it moves from the action that had it ({st['note']})")
        winkeys.keys_file().unlink(missing_ok=True)

        # The keys taken again when the layout makes them other keys.
        class User32:
            def __init__(self):
                self.held = {}

            def RegisterHotKey(self, _w, n, mods, vk):
                self.held[n] = (mods & ~winkeys.NOREPEAT, vk)
                return 1

            def UnregisterHotKey(self, _w, n):
                self.held.pop(n, None)
                return 1

        now[0] = US
        keys = hotkeys.Keys(lambda action: None)
        keys.user32 = User32()
        told = []
        keys.on_register = lambda: told.append(1)
        keys.register()
        check((ALT | WIN, 0xBB) in keys.user32.held.values() and not keys.problems, "the six are taken on a US layout")
        check(not keys.follow_layout() and len(told) == 1, "…and not again while it stays")
        now[0] = INTL
        check(not keys.follow_layout() and len(told) == 1, "a layout that makes them the same keys changes nothing")
        now[0] = DE
        check(keys.follow_layout() and len(told) == 2 and (ALT | SHIFT | WIN, 0x30) in keys.user32.held.values()
              and (ALT | WIN, 0xBB) not in keys.user32.held.values(),
              "switched to German, they are taken again where = and \\ are typed there")
        keys.release()
        now[0] = US
        check(not keys.follow_layout() and not keys.user32.held and len(told) == 2,
              "while they are let go (the sheet listening), a new layout takes nothing back")
    finally:
        winkeys.vk_key_scan, winkeys.layout, hotkeys.layout, winkeys.free = saved
        winkeys.keys_file().unlink(missing_ok=True)


# ------------------------------------------------------------ hyprctl

class FakeKeys:
    def __init__(self):
        self.said = []

    def register(self):
        self.said.append("register")

    def release(self):
        self.said.append("release")


def inside(app):
    import compositor
    import qs_io
    from PySide6.QtCore import QEventLoop, QPoint, QTimer
    from PySide6.QtGui import QCursor, QWindow

    page = (ROOT / "plugin-page" / "Page.qml").read_text(encoding="utf-8")
    for bit in ('hl.dsp.focus({ window = "title:^', 'hl.get_monitor("', "x = m.position.x + ", "x = w.at.x + ",
                'hl.define_submap("longhand-keys"', 'get_current_submap() == "longhand-keys"'):
        check(bit in page, f"the page still asks Hyprland in the words read here: {bit}")

    keys = FakeKeys()
    compositor.KEYS = keys
    code, _out, _err = compositor.hyprctl(["eval", 'hl.define_submap("longhand-keys", function() end); hl.dispatch(hl.dsp.submap("longhand-keys"))'])
    check(code == 0 and keys.said == ["release"] and compositor.listening(), "while the sheet listens, the host lets go of its keys")
    compositor.hyprctl(["eval", 'if hl.get_current_submap() == "longhand-keys" then hl.dispatch(hl.dsp.submap("reset")) end'])
    check(keys.said == ["release", "register"] and not compositor.listening(), "…and takes them back when it stops")
    compositor.KEYS = None

    w = QWindow()
    w.setTitle("Page — today's note")
    w.setGeometry(100, 120, 400, 300)
    w.show()
    other = QWindow()
    other.setTitle("something else")
    other.setGeometry(300, 300, 200, 200)
    other.show()
    other.requestActivate()
    app.processEvents()
    compositor.hyprctl(["eval", 'hl.dispatch(hl.dsp.focus({ window = "title:^Page — today\'s note$" }))'])
    loop_until(app, lambda: QGuiApplication_focus() is w, 2.0)
    check(QGuiApplication_focus() is w, "the page's window, behind another, is brought forward and given the keys")
    # Put in the taskbar, it comes back as it was put there (a second
    # `longhand`, Win+Alt+\, the Start menu: all come_forward). Maximized
    # first, Windows keeps both states while it is down; showNormal brought
    # it back at its old size.
    from PySide6.QtCore import Qt
    WS = Qt.WindowState
    for before, label in ((WS.WindowNoState, "at its size"), (WS.WindowMaximized, "maximized")):
        w.setWindowStates(before)
        app.processEvents()
        w.setWindowStates(before | WS.WindowMinimized)
        other.requestActivate()
        loop_until(app, lambda: QGuiApplication_focus() is other, 1.0)
        compositor.hyprctl(["eval", 'hl.dispatch(hl.dsp.focus({ window = "title:^Page — today\'s note$" }))'])
        loop_until(app, lambda: QGuiApplication_focus() is w, 2.0)
        check(w.windowStates() == before and QGuiApplication_focus() is w,
              f"the page's window, in the taskbar, comes back {label}, with the keys ({w.windowStates()})")
    # F11 in the window (Page.qml fillScreen, 2026-11-27): Windows' full
    # screen, and back to what it was — maximized under it, maximized again.
    fill = 'hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle", window = "title:^Page — today\'s note$" }))'
    for before, label in ((WS.WindowNoState, "at its size"), (WS.WindowMaximized, "maximized")):
        w.setWindowStates(before)
        app.processEvents()
        code, _out, _err = compositor.hyprctl(["eval", fill])
        loop_until(app, lambda: bool(w.windowStates() & WS.WindowFullScreen), 1.0)
        full = bool(w.windowStates() & WS.WindowFullScreen)
        compositor.hyprctl(["eval", fill])
        loop_until(app, lambda: w.windowStates() == before, 1.0)
        check(code == 0 and full and w.windowStates() == before,
              f"F11 in the page's window: full screen, and back {label} ({w.windowStates()})")
    check(not compositor.fill_screen(None), "no such window: nothing to fill the screen with")
    w.setWindowStates(WS.WindowNoState)
    app.processEvents()
    check(not compositor.come_forward(None), "no such window: nothing to bring forward")
    compositor.hyprctl(["eval", 'local w = hl.get_window("title:^Page — today\'s note$"); '
                                'if w and w.active then hl.dispatch(hl.dsp.cursor.move({ x = w.at.x + 30, y = w.at.y + 40 })) end'])
    at = QCursor.pos()
    want = w.mapToGlobal(QPoint(30, 40))
    check(at == want or QGuiApplication_platform() == "offscreen" and at in (want, QPoint(0, 0)),
          f"the pointer is put where the page asks, from the window's corner ({at.x()},{at.y()} for {want.x()},{want.y()})")
    # The overlay's pointer, on every screen, named as the page names it
    # (only [A-Za-z0-9_.-]: a laptop's "\\.\DISPLAY1" comes as ".DISPLAY1",
    # matched no screen, and the pointer stayed put there).
    check(compositor.plain("\\\\.\\DISPLAY1") == ".DISPLAY1", "a screen's name, as the page writes it")
    from PySide6.QtGui import QGuiApplication
    for s in QGuiApplication.screens():
        compositor.hyprctl(["eval", f'local m = hl.get_monitor("{compositor.plain(s.name())}"); '
                                    'if m then hl.dispatch(hl.dsp.cursor.move({ x = m.position.x + 40, y = m.position.y + 50 })) end'])
        at, want = QCursor.pos(), s.geometry().topLeft() + QPoint(40, 50)
        check(at == want or QGuiApplication_platform() == "offscreen",
              f"the overlay's pointer goes to its own screen, {s.name()!r} ({at.x()},{at.y()} for {want.x()},{want.y()})")
    code, _out, err = compositor.hyprctl(["eval", "hl.exec_cmd('rm -rf /')"])
    check(code == 1 and "not Hyprland" in err, "anything else asked of Hyprland is refused, as without Hyprland")

    # Through a Process, as the page asks it: no program started.
    qs_io.INSIDE["hyprctl"] = compositor.hyprctl
    p = qs_io.Process()
    err_col = qs_io.StdioCollector()
    p._set_stderr(err_col)
    ended = []
    p.exited.connect(lambda code, status: ended.append(code))
    p._set_command(["hyprctl", "eval", "nothing the page says"])
    p._set_running(True)
    loop_until(app, lambda: ended, 2.0)
    check(ended == [1] and "not Hyprland" in err_col.property("text") and not p._get_running(),
          f"a Process of hyprctl ends as a program would, its words on stderr ({ended})")
    w.close()
    other.close()
    restart_when_finished(app)


KEEP = []     # the Processes made here, alive until the end


def restart_when_finished(app):
    """As Quickshell (asked on Omarchy, 2026-11-24): when the output's
    `streamFinished` is heard, `running` already reads false, and setting it
    true there starts the process again. The page asks for its next check
    that way (`checkDone`); the host once dropped it, and the page waited
    eight seconds for a check that never ran (tests/page/run.py, section 5)."""
    import qs_io
    p = qs_io.Process()
    out = qs_io.StdioCollector()
    p._set_stdout(out)
    seen = []

    def finished():
        seen.append((out.property("text").strip(), p._get_running()))
        if len(seen) < 3:
            p._set_running(True)
    out.streamFinished.connect(lambda: finished())
    p._set_command([sys.executable, "-c", "print('hi')"])
    p._set_running(True)
    loop_until(app, lambda: len(seen) >= 3 and not p._get_running(), 20.0)
    check(seen == [("hi", False)] * 3,
          f"a Process started again from its own streamFinished runs again, not running when it is heard ({seen})")

    KEEP.append((p, out))
    restart_while_ending(app)
    batch_files(app)


def batch_files(app):
    """A batch file (.bat, .cmd: what a config's `runner`, `check` or `read`
    may name, as npm installs its programs) in a folder with a space in it,
    its arguments each arriving whole, whatever cmd.exe makes of `&`, `%`,
    `^`, `!` and quotes elsewhere. Started as `cmd.exe /c path args`, the
    space cut the path in two and `&` began a second command. A line break
    cannot reach a batch file: it is not started, rather than given half."""
    import json as _json
    import qs_io
    folder = pathlib.Path(tempfile.mkdtemp(prefix="batch files ")) / "with space"
    folder.mkdir()
    bat = folder / "argv.cmd"
    bat.write_text(f'@"{sys.executable}" -c "import sys, json; print(json.dumps(sys.argv[1:]))" %*\r\n', encoding="utf-8")
    words = ["one", "two words", "a&b", "100%", "%PATH%", 'say "hi"', "x^y", "(paren)", "!bang!", "trail\\",
             "c:\\dir with\\", "", "a;b,c=d", "<in>|out", "50% & more"]

    def run(argv):
        p = qs_io.Process()
        out = qs_io.StdioCollector()
        p._set_stdout(out)
        ended = []
        p.exited.connect(lambda code, status: ended.append(code))
        p._set_command(argv)
        p._set_running(True)
        loop_until(app, lambda: ended and not p._get_running(), 20.0)
        KEEP.append((p, out))
        return (ended or [None])[0], out.property("text").strip()

    code, said = run([str(bat), *words])
    try:
        got = _json.loads(said)
    except ValueError:
        got = said
    check(code == 0 and got == words, f"a batch file in a folder with a space gets each argument whole ({code}, {got})")
    code, said = run([str(bat), "first line\nsecond line"])
    check(code == 127 and said == "", f"…and is not started with a line break in one ({code}, {said!r})")
    check(any("line break" in line for line in qs_io.LOG), "…saying why")


def restart_while_ending(app):
    """`running = false`, a new command, `running = true` while the old
    process is still ending: the new one runs once it has ended (as
    Quickshell, asked on Omarchy; the page leaves Hyprland's submap so,
    `hyprListen`, and the host once dropped it)."""
    import qs_io
    p = qs_io.Process()
    out = qs_io.StdioCollector()
    p._set_stdout(out)
    said = []
    out.streamFinished.connect(lambda: said.append(out.property("text").strip()))
    p._set_command([sys.executable, "-c", "import time; time.sleep(30); print('first')"])
    p._set_running(True)
    loop_until(app, lambda: p._proc is not None and int(p._proc.processId()) > 0, 10.0)
    p._set_running(False)
    p._set_command([sys.executable, "-c", "print('second')"])
    p._set_running(True)
    loop_until(app, lambda: "second" in said and not p._get_running(), 20.0)
    check(said[-1:] == ["second"] and "first" not in said,
          f"stopped and started again before it ended: the new command runs once the old one has ({said})")
    KEEP.append((p, out))


def QGuiApplication_focus():
    from PySide6.QtGui import QGuiApplication
    return QGuiApplication.focusWindow()


def QGuiApplication_platform():
    from PySide6.QtGui import QGuiApplication
    return QGuiApplication.platformName()


def loop_until(app, cond, seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end and not cond():
        app.processEvents()
        time.sleep(0.01)


# ------------------------------------------------------------ palette

def palette_file(tmp):
    import palette
    import qs_io
    import themes
    f = qs_io.FileView()
    f._set_path((tmp / "home" / ".local" / "state" / "omarchy" / "current" / "theme" / "colors.toml").as_posix())
    # No theme picked (2026-11-29, themes.py): Longhand's own, in Windows' mode.
    themes.CURRENT.update(id=None, dark=None)
    got = themes.keys(f._read()[0])
    check(got.get("background") in ("#f2efe8", "#26262b"), f"where no theme is and none is picked, Longhand's is said ({got.get('background')})")
    themes.CURRENT["id"] = "system"
    text, _err = f._read()
    themes.CURRENT["id"] = None
    keys = dict(re.findall(r'^(\w+) = "(#[0-9a-f]{6})"$', text or "", re.M))
    check(set(keys) >= {"red", "yellow", "orange", "green", "cyan", "blue", "magenta"} and len(set(keys.values())) == len(keys),
          f"under System, its colors.toml is Windows' palette, a colour for each role ({sorted(keys)})")
    check("accent" not in keys and "background" not in keys, "…the accent and the ground left to the shell's palette, which follows Windows live")
    check('green = "#0f7b0f"' in palette.colors_toml(False) and 'green = "#6ccb5f"' in palette.colors_toml(True),
          "light and dark have each their own")
    real = tmp / "theme" / ".local" / "state" / "omarchy" / "current" / "theme" / "colors.toml"
    real.parent.mkdir(parents=True)
    real.write_bytes(b'accent = "#123456"\n')
    f._set_path(real.as_posix())
    check(f._read()[0] == 'accent = "#123456"\n', "a theme's own colors.toml, where there is one, is read as it is")


# ------------------------------------------------------------ sound, notifications

def sounds(tmp):
    import notify
    import play_sound
    loud = tmp / "loud.wav"
    with wave.open(str(loud), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(8000)
        w.writeframes(array("h", [10000, -20000, 30000, 0]).tobytes())
    import io
    data = play_sound.quieter(str(loud), 0.6, lead=0)
    with wave.open(io.BytesIO(data), "rb") as w:
        got = list(array("h", w.readframes(w.getnframes())))
    check(got == [6000, -12000, 18000, 0], f"the bell is played at six tenths, as pw-play --volume=0.6 ({got})")
    # A sleeping sound chip loses what plays while it wakes: the whole tick,
    # until it was given silence to wake in.
    with wave.open(io.BytesIO(play_sound.quieter(str(loud), 0.6)), "rb") as w:
        got = list(array("h", w.readframes(w.getnframes())))
    lead = int(8000 * play_sound.LEAD)
    check(play_sound.LEAD >= 0.25 and got[:lead] == [0] * lead and got[lead:] == [6000, -12000, 18000, 0],
          f"the sound comes after {play_sound.LEAD}s of silence, for the sound chip to wake")
    check(isinstance(play_sound.silenced(), bool), "Windows is asked whether notifications are silenced")
    check(play_sound.main([str(tmp / "none.wav")]) in (0, 1) and play_sound.main([]) == 2, "a missing file is not a fault")

    s = notify.script("Pomodoro", "Focus done'; Remove-Item C:\\ -Recurse #", notify.POWERSHELL_ID)
    check("Remove-Item" not in s and "Focus done" not in s, "a toast's words reach PowerShell as base64, never as code")


def notify_through_longhand(app):
    import notify
    from PySide6.QtNetwork import QLocalServer
    check(notify.to_longhand("Pomodoro", "x") is False, "with no Longhand running, pomo's notification is not sent to one")
    server = QLocalServer()
    QLocalServer.removeServer(notify.instance_name())
    check(server.listen(notify.instance_name()), "(a Longhand stands in, listening under its name)")
    heard = []

    def on_new():
        sock = server.nextPendingConnection()
        sock.readyRead.connect(lambda: heard.append(bytes(sock.readAll()).decode("utf-8")))
        heard.append(bytes(sock.readAll()).decode("utf-8"))
    server.newConnection.connect(on_new)
    # From a thread, as pomo is another process: a pipe's write waits for
    # its reader, which is this loop.
    import threading
    result = []
    t = threading.Thread(target=lambda: result.append(notify.to_longhand("Pomodoro", "Focus done — break time")), daemon=True)
    t.start()
    loop_until(app, lambda: "".join(heard).endswith("\n") and result, 5.0)
    sent = bool(result and result[0])
    said = json.loads("".join(heard) or "{}")
    check(sent and said == {"do": "notify", "title": "Pomodoro", "body": "Focus done — break time"},
          f"with Longhand running, pomo's notification is handed to it, for the tray to say ({said})")
    server.close()


# ------------------------------------------------------------ windows, icon

def places_and_icon(tmp):
    import host_api
    host = host_api.Host()
    host.keepPlace("Page — today's note", {"x": 10, "y": 20, "width": 700, "height": 800})
    kept = host.savedPlace("Page — today's note") or {}
    check({k: kept.get(k) for k in ("x", "y", "width", "height")} == {"x": 10, "y": 20, "width": 700, "height": 800},
          "where the page's window was left is kept in the state folder, and given back")
    from PySide6.QtGui import QGuiApplication
    check(kept.get("screen") in [s.name() for s in QGuiApplication.screens()],
          f"…with the screen it is on, for the window to be put there first ({kept.get('screen')!r})")
    check(host.workArea().get("screen") == host.screenHere(), "the room by the clock names its screen")
    check(kept.get("maximized") is False, "…not maximized, as it was left")
    host.keepPlace("maxed", {"x": 10, "y": 20, "width": 700, "height": 800, "maximized": True})
    maxed = host.savedPlace("maxed") or {}
    check(maxed.get("maximized") is True and maxed.get("width") == 700,
          f"left maximized: it opens maximized again, its own size kept to come back to ({maxed})")
    host.keepPlace("gone", {"x": 90000, "y": 90000, "width": 700, "height": 800})
    check(host.savedPlace("gone") is None, "a place no screen has any more is not given back")
    check(host.savedPlace("never") is None, "a window never placed has no place")
    check((tmp / "state" / "longhand" / "windows.json").is_file(), "…kept beside Longhand's other state, not in the vault")
    check(isinstance(host.screenHere(), str) and host.workArea()["width"] >= 0, "the screen the pointer is on is named")

    a = host.themedIcon("#ff202020", "#f3f3f3", "#4cc2ff")
    b = host.themedIcon("#f9f9f9", "#1b1b1b", "#005fb8")
    from PySide6.QtCore import QUrl
    pa, pb = pathlib.Path(QUrl(a).toLocalFile()), pathlib.Path(QUrl(b).toLocalFile())
    svg = pb.read_text(encoding="utf-8") if pb.is_file() else ""
    check(a != b and pb.is_file() and not pa.exists(), "the tray's seal is drawn anew for new colours, the old one let go")
    check('fill="#f9f9f9"' in svg and 'data-longhand-status="theme-derived"' in svg and 'data-longhand-logo="a2-open-cuts"' in svg,
          "…the tile in the mode's ground, the canonical seal's shape kept")
    check(host.themedIcon("#f9f9f9", "#1b1b1b", "#005fb8") == b, "the same colours, the same picture")

    # The timer's and the deadlines' own tray icons: a word on the tile.
    colours = ("#ff202020", "#f3f3f3", "#3a0a08", "#9a9a9a", "#ff99a4")   # an accent too dark to read there
    t = host.trayGlyph("timer", "25", "accent", *colours)
    late = host.trayGlyph("deadlines", "!", "urgent", *colours)
    odd = host.trayGlyph("deadlines", "<&>", "text", *colours)
    files = [pathlib.Path(QUrl(u).toLocalFile()) for u in (t, late, odd)]
    texts = [f.read_text(encoding="utf-8") if f.is_file() else "" for f in files]
    check(all(f.is_file() and f.name.startswith("glyph-") for f in files) and pb.is_file(),
          "the timer's and the deadlines' icons are drawn beside the seal's, which stays")
    check(">25</text>" in texts[0] and 'fill="#202020"' in texts[0] and 'fill="#3a0a08"' not in texts[0],
          "…the minutes on the mode's ground, the accent moved to read on it, as the seal's")
    check('fill="#ff99a4"' in texts[1] and "&lt;&amp;&gt;" in texts[2], "…late in the urgent colour; the word escaped")
    check(host.trayGlyph("timer", "25", "accent", *colours) == t, "the same word and colours, the same picture")

    # A new picture Windows will not let be put in place (its temporary file
    # held past the host's brief tries): each icon keeps the picture it has,
    # no exception reaches the window's thread, nothing is left behind.
    def refused(src, dst, waits=None):
        raise PermissionError(5, "Access is denied", str(dst))
    kept = host_api.replace
    host_api.replace = refused
    try:
        timer_now = host.trayGlyph("timer", "24", "accent", *colours)
        seal_now = host.themedIcon("#ff000000", "#ffffff", "#ff0000")
    finally:
        host_api.replace = kept
    tray_dir = pb.parent
    check(timer_now == t and seal_now == b and pb.is_file(),
          "a tray picture that cannot be put in place: the timer and the seal keep the ones they show")
    check(not list(tray_dir.glob("*.tmp")), "…and no temporary file is left in the tray's folder")
    check(host.trayGlyph("timer", "24", "accent", *colours) not in ("", t), "…and the next minute draws again")


def placed_again(app):
    """The page's window and a popup by the clock, put on their screen and
    placed again a moment after they are shown: moved onto a screen scaled
    otherwise, Windows shifts a window as the scale changes under it
    (2026-11-24, the overlay 282 px off on a monitor at 150% beside a
    laptop at 125%). Here the shift is made by hand, just after showing."""
    import host_api
    from PySide6.QtCore import QUrl
    from PySide6.QtQml import QQmlComponent, QQmlEngine

    host = host_api.Host()
    host.keepPlace("placed again", {"x": 30, "y": 40, "width": 420, "height": 320})
    engine = QQmlEngine()
    engine.addImportPath(str(ROOT / "windows" / "shim"))
    component = QQmlComponent(engine)
    component.setData(b"""
import QtQuick
import Quickshell
import qs.Ui
import qs.Commons as Commons
Item {
  property string words: String(Commons.Color.foreground)
  property var page: FloatingWindow { title: "placed again"; implicitWidth: 420; implicitHeight: 320 }
  property var popup: KeyboardPanel { contentWidth: 220; contentHeight: 160 }
}
""", QUrl.fromLocalFile(str(ROOT / "tests" / "placed_again.qml")))
    holder = component.create()
    check(holder is not None, f"the page's window and a popup load ({[e.toString() for e in component.errors()][:2]})")
    if holder is None:
        return
    win, popup = holder.property("page"), holder.property("popup")

    win.setVisible(True)
    kept = host.savedPlace("placed again")
    check(win.screen().name() == kept["screen"], f"the page's window is put on the screen it was left on ({win.screen().name()!r})")
    win.setX(win.x() + 282)                        # as Windows shifts it
    loop_until(app, lambda: win.x() == 30, 1.0)
    got = [win.x(), win.y(), win.width(), win.height()]
    check(got == [30, 40, 420, 320], f"…and placed again where it was left, after the shift ({got})")

    popup.setProperty("open", True)
    area = host.workArea()
    check(popup.screen().name() == area["screen"], f"the popup is put on the pointer's screen ({popup.screen().name()!r})")
    popup.setX(popup.x() - 282)
    margin = popup.property("margin")
    corner = lambda: [popup.x() + popup.width(), popup.y() + popup.height()]  # noqa: E731
    want = [area["x"] + area["width"] - margin, area["y"] + area["height"] - margin]
    loop_until(app, lambda: corner() == want, 1.0)
    check(corner() == want, f"…and placed again in the corner by the clock, after the shift ({corner()} for {want})")
    popup.setProperty("open", False)
    win.setVisible(False)
    del holder, win, popup
    engine.deleteLater()


# ------------------------------------------------------------ frames

def frames(app):
    """The page's window keeps Windows' title bar, painted the page's paper
    and words as the paper changes (the private paper sinks it too), and a
    popup by the clock asks for Windows 11's corners as it opens
    (windows/dwm.py). Offscreen there is no frame to paint: what was asked
    is what is checked here; frames_taken has Windows take it."""
    import dwm
    import host_api
    from PySide6.QtCore import QUrl
    from PySide6.QtQml import QQmlComponent, QQmlEngine

    check(dwm.colorref("#f38064") == 0x6480F3 and dwm.colorref("#ff202020") == 0x202020,
          "a colour is Windows' COLORREF, blue first, QML's alpha dropped")
    check(dwm.is_dark("#202020") and not dwm.is_dark("#f9f9f9") and not dwm.is_dark("#e6e0d0") and dwm.is_dark("#1a1b26"),
          "dark and light paper are told apart, for the caption buttons")
    check(dwm.native(None) == 0 and not dwm.paint_title_bar(0, "#202020", "#f3f3f3") and not dwm.round_corners(0),
          "with no window Windows knows, nothing is asked of it")

    host_api.FRAMES.clear()
    engine = QQmlEngine()
    engine.addImportPath(str(ROOT / "windows" / "shim"))
    component = QQmlComponent(engine)
    component.setData(b"""
import QtQuick
import Quickshell
import qs.Ui
import qs.Commons as Commons
Item {
  property string words: String(Commons.Color.foreground)
  property var page: FloatingWindow { title: "framed"; color: "#202020"; implicitWidth: 400; implicitHeight: 300 }
  property var popup: KeyboardPanel { contentWidth: 220; contentHeight: 160 }
}
""", QUrl.fromLocalFile(str(ROOT / "tests" / "frames.qml")))
    holder = component.create()
    check(holder is not None, f"the page's window and a popup load ({[e.toString() for e in component.errors()][:2]})")
    if holder is None:
        return
    win, popup = holder.property("page"), holder.property("popup")
    check("framed" not in host_api.FRAMES, "a window not shown asks nothing of its frame (asking would make it)")
    win.setVisible(True)
    app.processEvents()
    got = host_api.FRAMES.get("framed", {})
    # The words are the shell's own, whichever theme is kept (2026-11-29:
    # Longhand's by default now, not Windows' #f3f3f3 or #1b1b1b).
    words = host_api.hexed(holder.property("words"))
    check(got.get("ground") == "#202020" and got.get("text") == words and got.get("took") is False,
          f"shown, the title bar is asked for in the page's paper and words (offscreen, not taken: {got})")
    win.setProperty("color", "#191919")
    app.processEvents()
    check(host_api.FRAMES["framed"]["ground"] == "#191919", f"…and again as the paper sinks ({host_api.FRAMES['framed']})")
    popup.setProperty("open", True)
    app.processEvents()
    check(host_api.FRAMES.get("longhand.popup", {}).get("rounded") is True, f"a popup opened asks for Windows' corners ({host_api.FRAMES})")
    popup.setProperty("open", False)
    win.setVisible(False)
    del holder, win, popup
    engine.deleteLater()


FRAMES_TAKEN = '''
import json, sys
sys.path.insert(0, sys.argv[1])
import dwm
from PySide6.QtGui import QGuiApplication, QWindow
app = QGuiApplication(sys.argv[:1])
w = QWindow()
w.create()                                   # a window Windows knows, never shown
hwnd = int(w.winId())
print(json.dumps({"native": dwm.native(w), "painted": dwm.paint_title_bar(hwnd, "#202020", "#f3f3f3"),
                  "light": dwm.paint_title_bar(hwnd, "#f9f9f9", "#1b1b1b"), "rounded": dwm.round_corners(hwnd)}))
'''


def frames_taken(tmp):
    """The same asked of Windows itself, on its own platform, in a process
    of its own (the offscreen platform has no native windows); nothing is
    shown. Title-bar colours and corners are Windows 11's (build 22000):
    older Windows refuses them and the window keeps its look."""
    import subprocess
    script = tmp / "frames_taken.py"
    script.write_text(FRAMES_TAKEN, encoding="utf-8")
    r = subprocess.run([sys.executable, str(script), str(ROOT / "windows")], capture_output=True, text=True,
                       env=dict(os.environ, QT_QPA_PLATFORM="windows"), timeout=60)
    try:
        said = json.loads(r.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        said = {}
    check(said.get("native") == 0, f"a window not shown gives no handle to paint ({said}{r.stderr.strip()[-300:]})")
    if sys.getwindowsversion().build < 22000:
        print(f"skip: Windows build {sys.getwindowsversion().build} has no title-bar colours or corners")
        return
    check(said.get("painted") is True and said.get("light") is True,
          f"Windows takes the title bar's paper, words and buttons, dark and light ({said})")
    check(said.get("rounded") is True, f"…and a popup's corners ({said})")


# ------------------------------------------------------------ quiet text

def quiet_text(app):
    """A field's hint and a popup's section header are quieter than the words
    around them, in Windows' light mode as in its dark one. Qt.darker quiets
    only on a dark ground: on a light one (#1b1b1b on #f9f9f9) it came out
    darker than the text it should sit under. And the popups loaded as they
    are (plugin/, plugin-deadline/) and the page's chat field quiet theirs
    the same way, never with Qt.darker."""
    from PySide6.QtCore import QUrl
    from PySide6.QtGui import QColor
    from PySide6.QtQml import QQmlComponent, QQmlEngine

    def lum(c):
        def ch(x):
            return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4
        c = QColor(c)
        return 0.2126 * ch(c.redF()) + 0.7152 * ch(c.greenF()) + 0.0722 * ch(c.blueF())

    engine = QQmlEngine()
    engine.addImportPath(str(ROOT / "windows" / "shim"))
    for mode, fg, bg in (("light", "#1b1b1b", "#f9f9f9"), ("dark", "#f3f3f3", "#202020")):
        component = QQmlComponent(engine)
        component.setData(f"""
import QtQuick
import qs.Commons as Commons
import qs.Ui
Item {{
  Component.onCompleted: {{ Commons.Color.foreground = "{fg}"; Commons.Color.background = "{bg}" }}
  property var field: TextField {{ placeholderText: "a hint" }}
  property var header: PanelSectionHeader {{ text: "DEADLINES" }}
}}
""".encode(), QUrl.fromLocalFile(str(ROOT / "tests" / f"quiet_text_{mode}.qml")))
        holder = component.create()
        check(holder is not None, f"a field and a section header load ({[e.toString() for e in component.errors()][:2]})")
        if holder is None:
            return
        app.processEvents()
        field, header = holder.property("field"), holder.property("header")
        lo, hi = sorted((lum(fg), lum(bg)))
        for what, got in (("a field's hint", field.property("placeholderTextColor")), ("a section header", header.property("color"))):
            text_gap = abs(lum(got) - lum(fg))
            check(lo < lum(got) < hi and text_gap > 0.02,
                  f"{mode} mode: {what} sits between the text and the ground ({QColor(got).name()} for {fg} on {bg})")
        del holder, field, header
    engine.deleteLater()

    for rel in ("plugin/Panel.qml", "plugin-deadline/Panel.qml", "plugin-page/ChatField.qml",
                "windows/shim/qs/Ui/TextField.qml", "windows/shim/qs/Ui/PanelSectionHeader.qml"):
        src = (ROOT / rel).read_text(encoding="utf-8")
        darkened = re.findall(r"Qt\.darker\([^,)]*foreground", src)
        check(not darkened, f"{rel} quiets no text with Qt.darker ({darkened})")


# ------------------------------------------------------------ the tray

def tray(app, tmp):
    """Main.qml, loaded as the host loads it: the tray's line for the agent."""
    import longhand_host
    import host_api  # noqa: F401
    import qs_io  # noqa: F401
    import qs_wayland  # noqa: F401
    from PySide6.QtCore import QObject, QUrl
    from PySide6.QtQml import QQmlAbstractUrlInterceptor, QQmlApplicationEngine

    box = longhand_host.sandbox(tmp / "box")
    state = pathlib.Path(os.environ["XDG_STATE_HOME"]) / "longhand"
    state.mkdir(parents=True, exist_ok=True)
    (state / "proposals.json").write_text(json.dumps({"items": [{"status": "open"}, {"status": "open"}, {"status": "done"}]}),
                                          encoding="utf-8")
    day = box["vault"] / "agents" / "longhand" / "daily"
    day.mkdir(parents=True, exist_ok=True)
    (day / f"{time.strftime('%Y-%m-%d')}.json").write_text(json.dumps({"blocks": {
        "a": {"state": "reply", "read": False}, "b": {"state": "reply", "read": True}}}), encoding="utf-8")

    class Shared(QQmlAbstractUrlInterceptor):
        def intercept(self, url, kind):
            if url.isLocalFile() and url.fileName() == "Store.js" and "/plugin-deadline/" in url.path():
                return QUrl.fromLocalFile(str(ROOT / "plugin-page" / "Store.js"))
            return url

    warnings = []
    engine = QQmlApplicationEngine()
    shared = Shared()
    engine.addUrlInterceptor(shared)
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.addImportPath(str(ROOT / "windows" / "shim"))
    ctx = engine.rootContext()
    ctx.setContextProperty("hostBridge", host_api.BRIDGE)
    ctx.setContextProperty("hostResident", False)
    ctx.setContextProperty("hostKeepAlive", True)
    engine.load(QUrl.fromLocalFile(str(ROOT / "windows" / "Main.qml")))
    roots = engine.rootObjects()
    check(bool(roots), f"Main.qml loads ({warnings[:3]})")
    if not roots:
        return
    host = roots[0]
    loop_until(app, lambda: host.property("agentLine") == "1 reply waiting · 2 from the agent, in the dashboard", 8.0)
    check(host.property("agentLine") == "1 reply waiting · 2 from the agent, in the dashboard",
          f"the tray says a reply is waiting and what the agent proposes, as the bar's glyph does ({host.property('agentLine')!r})")
    (state / "proposals.json").write_text(json.dumps({"items": []}), encoding="utf-8")
    loop_until(app, lambda: host.property("agentLine") == "1 reply waiting", 5.0)
    check(host.property("agentLine") == "1 reply waiting", "…and follows the file as it changes")
    host_api.BRIDGE.problems = {"page": "Win+Alt+= is taken by Windows or another program"}
    host_api.BRIDGE.keysChanged.emit()
    app.processEvents()
    check(host.property("keyTrouble") == "Win+Alt+= is taken by Windows or another program — Ctrl+/ in the page moves it",
          f"the tray's menu says a key Windows would not give Longhand ({host.property('keyTrouble')!r})")
    host_api.BRIDGE.problems = {}
    host_api.BRIDGE.keysChanged.emit()
    app.processEvents()
    check(host.property("keyTrouble") == "", "…and nothing once every key is had")
    session_end(app, host)
    # The menu's line for a key not given opens the keys sheet, where the
    # key is moved (it opened today's note, 2026-12-09); twice, still open.
    page = host.findChild(QObject, "longhandPage")
    host.keysSheet()
    loop_until(app, lambda: page.property("keysOpen") is True, 10.0)
    check(page.property("keysOpen") is True and page.property("windowOpen") is True,
          "the tray's line for a key not given opens the window on the keys sheet")
    host.keysSheet()
    loop_until(app, lambda: False, 1.0)
    check(page.property("keysOpen") is True, "…and a second time leaves it open")
    check(not [w for w in warnings if "Main.qml" in w], f"no warning from Main.qml ({[w for w in warnings if 'Main.qml' in w][:2]})")
    del roots
    engine.deleteLater()


def session_end(app, host):
    """Windows ending the session while words wait in the page's save timer:
    what is done when it asks (longhand_host.save_at_session_end) puts them
    on the disk before it returns. That Windows' asking reaches it is
    session_end_heard's."""
    import longhand_host
    from PySide6.QtCore import QObject
    from PySide6.QtQml import QQmlExpression, qmlContext

    page = host.findChild(QObject, "longhandPage")

    def ev(expr):
        got = QQmlExpression(qmlContext(page), page, expr).evaluate()
        return got[0] if isinstance(got, tuple) else got

    host.summon('{"shape":"alongside"}')
    loop_until(app, lambda: ev("noteService.ready") is True and bool(ev("noteService.notePath")), 10.0)
    check(ev("noteService.ready") is True, f"today's note is open in the page ({ev('noteService.notePath')!r})")
    if ev("noteService.ready") is not True:
        return
    loop_until(app, lambda: not host.property("noteSaving"), 3.0)
    _window, save = longhand_host.save_at_session_end(app, host)
    note = pathlib.Path(ev("noteService.notePath"))
    words = "typed a moment before the sign-out"
    ev(f"editorItem.text = editorItem.text + '\\n{words}'")
    # Nothing from here to the end of `save` lets the save timer run: what
    # lands is the session's end saving it.
    on_disk = note.read_text(encoding="utf-8") if note.exists() else ""
    check(words not in on_disk, "the words are typed and not yet saved")
    save()
    on_disk = note.read_text(encoding="utf-8") if note.exists() else ""
    check(words in on_disk, "at the session's end the page saves what was typed, before Windows is answered")
    check(host.property("noteSaving") is False, "…the save landed, not still on its way")
    check(ev("windowOpen") is True, "…and nothing is put away: the sign-out may yet be cancelled")
    ev("windowOpen = false")
    ev("close()")


SESSION_END = r'''
import ctypes, json, os, sys
from ctypes import wintypes
sys.path.insert(0, sys.argv[1])
from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot
from PySide6.QtGui import QGuiApplication
import longhand_host

app = QGuiApplication(sys.argv[:1])
app.setQuitOnLastWindowClosed(False)


class Root(QObject):
    """Main.qml as the end of the session sees it: a save that takes a while."""
    changed = Signal()

    def __init__(self):
        super().__init__()
        self.saving, self.asked = False, 0

    @Slot()
    def saveNow(self):
        self.asked += 1
        self.saving = True
        QTimer.singleShot(200, self.landed)

    @Slot()
    def landed(self):
        self.saving = False

    noteSaving = Property(bool, lambda self: self.saving, notify=changed)


root = Root()
held = longhand_host.save_at_session_end(app, root)
said = {}
user32 = ctypes.windll.user32
user32.SendMessageW.argtypes = (wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM)
user32.SendMessageW.restype = ctypes.c_ssize_t


def ask():
    mine, pid = [], os.getpid()
    each = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

    def found(hwnd, _):
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(owner))
        if owner.value == pid:
            mine.append(hwnd)
        return True
    user32.EnumWindows(each(found), 0)
    said["visible"] = [h for h in mine if user32.IsWindowVisible(h)]
    answers = [user32.SendMessageW(h, 0x0011, 0, 0x80000000) for h in mine]   # WM_QUERYENDSESSION, ENDSESSION_LOGOFF
    said["queried"] = {"asked": root.asked, "saving": root.saving, "letGo": all(answers)}
    for h in mine:
        user32.SendMessageW(h, 0x0016, 1, 0x80000000)                          # WM_ENDSESSION: it ends
    said["ended"] = {"asked": root.asked, "saving": root.saving}


QTimer.singleShot(100, ask)
QTimer.singleShot(8000, app.quit)
app.exec()
print(json.dumps(said))
'''


def session_end_heard(tmp):
    """WM_QUERYENDSESSION and WM_ENDSESSION, sent as Windows sends them to
    every top-level window of a Longhand that sits in the tray with no window
    of its own: the save is asked for and waited on, both times. Qt hears
    them only through a native window of its own, which the offscreen
    platform has none of, so this runs on Windows' own platform, in a process
    of its own; nothing is shown."""
    import subprocess
    script = tmp / "session_end.py"
    script.write_text(SESSION_END, encoding="utf-8")
    env = dict(os.environ, QT_QPA_PLATFORM="windows")
    r = subprocess.run([sys.executable, str(script), str(ROOT / "windows")], capture_output=True, text=True,
                       env=env, timeout=60)
    try:
        said = json.loads(r.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        said = {}
    check(said.get("queried") == {"asked": 1, "saving": False, "letGo": True},
          f"asked whether the session may end, the page is told to save and the answer waits for it ({said.get('queried')}{r.stderr.strip()[-300:]})")
    check(said.get("ended") == {"asked": 2, "saving": False},
          f"…and told it ends, the same once more before Qt lets go ({said.get('ended')})")
    check(said.get("visible") == [], f"the window Windows asks is never shown ({said.get('visible')})")


if __name__ == "__main__":
    sys.exit(main())
