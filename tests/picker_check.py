#!/usr/bin/env python3
"""The folder picker, looked at on a real desktop: does it come up in front
of Longhand's overlay? For CI's macOS and Windows machines, which have a
desktop, in place of a person at a Mac or a Windows PC.

Run: python tests/picker_check.py --shot picker.png

A stand-in for the overlay is opened as the host opens it (the shim's
PanelWindow: frameless, kept on top, a tool window, covering the screen;
on a Mac cocoa.configure_overlay's level and activate_app). Then the real
`setup pick` is run, firstrun.pick_folder() with firstrun.pick_command(),
in a thread, so the system's own dialog appears. Once it is on screen the
windows are read front to back (Windows: EnumWindows' z-order; a Mac:
CGWindowListCopyWindowInfo, front to back, by owner pid and bounds, which
need no Screen Recording permission) and the dialog must come before the
stand-in. The whole screen is kept as a picture (--shot), then the dialog
is closed with no click (Windows: WM_CLOSE; a Mac: osascript stopped) and
pick_folder() must have said "" for it, within seconds.

On Windows it runs once per PowerShell there (Windows PowerShell 5.1, then
PowerShell 7: LONGHAND_PICK_SHELL), each with its own picture
(picker-powershell.png, picker-pwsh.png). On Linux there is no system
picker (pick_command is []: the path is typed) and it says skip.

Exits 1, saying why, if the dialog never came up, came up behind, or
pick_folder() did not end with "". Not a test_*.py: run_all.py leaves it
alone; it needs a desktop and opens windows on it.
"""
from __future__ import annotations

import argparse
import ctypes
import os
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "agent"))
import firstrun  # noqa: E402

WINDOWS = os.name == "nt"
MACOS = sys.platform == "darwin"
TITLE = "Longhand overlay stand-in"
APPEAR = 20.0          # seconds the dialog has to come up
SETTLE = 1.5           # and then to settle, before it is looked at
END = 15.0             # seconds pick_folder() has to end once it is closed


def say(*a):
    print(*a, flush=True)


# ----------------------------------------------------------------- the stand-in

def stand_in(app):
    """The overlay, as windows/shim/Quickshell/PanelWindow.qml opens it off
    Wayland: frameless, on top, a tool window, over the whole screen; on a
    Mac raised to the overlay's level (cocoa.configure_overlay) and the app
    brought forward (Host.activateApp)."""
    from PySide6.QtCore import Qt
    from PySide6.QtWidgets import QLabel, QVBoxLayout, QWidget
    w = QWidget()
    w.setWindowTitle(TITLE)
    w.setWindowFlags(Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool)
    w.setStyleSheet("background: #f7f3ea; color: #222222;")
    label = QLabel("Stand-in for Longhand's overlay\n(tests/picker_check.py)\n\n"
                   "The folder picker should be in front of this.")
    label.setAlignment(Qt.AlignCenter)
    label.setStyleSheet("font-size: 28px;")
    QVBoxLayout(w).addWidget(label)
    w.setGeometry(app.primaryScreen().geometry())
    w.show()
    if MACOS:
        sys.path.insert(0, str(ROOT / "macos"))
        import cocoa
        took = cocoa.configure_overlay(w.windowHandle())
        say(f"stand-in: cocoa.configure_overlay {'took' if took else 'did NOT take'}")
        cocoa.activate_app()
    w.raise_()
    w.activateWindow()
    return w


def pump(app, seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        app.processEvents()
        time.sleep(0.03)


# ----------------------------------------------------------------- windows, front to back

def windows_front_to_back() -> list[dict]:
    """Every visible top-level window, front first (EnumWindows' order is
    the z-order, top first)."""
    from ctypes import wintypes
    u32 = ctypes.windll.user32
    H = wintypes.HWND
    u32.IsWindowVisible.argtypes = (H,)
    u32.GetClassNameW.argtypes = (H, wintypes.LPWSTR, ctypes.c_int)
    u32.GetWindowTextW.argtypes = (H, wintypes.LPWSTR, ctypes.c_int)
    u32.GetWindowThreadProcessId.argtypes = (H, ctypes.POINTER(wintypes.DWORD))
    u32.GetWindowRect.argtypes = (H, ctypes.POINTER(wintypes.RECT))
    u32.GetWindowLongW.argtypes = (H, ctypes.c_int)
    u32.GetWindowLongW.restype = ctypes.c_long
    found = []
    proc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

    def each(h, _):
        if not u32.IsWindowVisible(h):
            return True
        cls, text = ctypes.create_unicode_buffer(256), ctypes.create_unicode_buffer(512)
        u32.GetClassNameW(h, cls, 256)
        u32.GetWindowTextW(h, text, 512)
        pid = wintypes.DWORD()
        u32.GetWindowThreadProcessId(h, ctypes.byref(pid))
        r = wintypes.RECT()
        u32.GetWindowRect(h, ctypes.byref(r))
        ex = u32.GetWindowLongW(h, -20)                  # GWL_EXSTYLE
        found.append({"hwnd": h, "class": cls.value, "title": text.value, "pid": pid.value,
                      "bounds": (r.left, r.top, r.right - r.left, r.bottom - r.top),
                      "topmost": bool(ex & 0x8)})        # WS_EX_TOPMOST
        return True

    u32.EnumWindows(proc(each), 0)
    return found


class _CGRect(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double), ("w", ctypes.c_double), ("h", ctypes.c_double)]


def mac_front_to_back() -> list[dict]:
    """Every window on screen, front first (kCGWindowListOptionOnScreenOnly
    lists them so): owner, pid, layer and bounds, which need no permission."""
    cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
    cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
    cg.CGWindowListCopyWindowInfo.restype = ctypes.c_void_p
    cg.CGWindowListCopyWindowInfo.argtypes = (ctypes.c_uint32, ctypes.c_uint32)
    cg.CGRectMakeWithDictionaryRepresentation.restype = ctypes.c_bool
    cg.CGRectMakeWithDictionaryRepresentation.argtypes = (ctypes.c_void_p, ctypes.POINTER(_CGRect))
    cf.CFArrayGetCount.restype = ctypes.c_long
    cf.CFArrayGetCount.argtypes = (ctypes.c_void_p,)
    cf.CFArrayGetValueAtIndex.restype = ctypes.c_void_p
    cf.CFArrayGetValueAtIndex.argtypes = (ctypes.c_void_p, ctypes.c_long)
    cf.CFDictionaryGetValue.restype = ctypes.c_void_p
    cf.CFDictionaryGetValue.argtypes = (ctypes.c_void_p, ctypes.c_void_p)
    cf.CFNumberGetValue.restype = ctypes.c_bool
    cf.CFNumberGetValue.argtypes = (ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p)
    cf.CFStringGetCString.restype = ctypes.c_bool
    cf.CFStringGetCString.argtypes = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32)
    cf.CFRelease.argtypes = (ctypes.c_void_p,)

    def key(name):
        return ctypes.c_void_p.in_dll(cg, name).value

    def num(d, k):
        v = cf.CFDictionaryGetValue(d, key(k))
        out = ctypes.c_int64()
        return out.value if v and cf.CFNumberGetValue(v, 4, ctypes.byref(out)) else None   # kCFNumberSInt64Type

    def text(d, k):
        v = cf.CFDictionaryGetValue(d, key(k))
        buf = ctypes.create_string_buffer(1024)
        return buf.value.decode("utf-8", "replace") if v and cf.CFStringGetCString(v, buf, 1024, 0x08000100) else ""

    arr = cg.CGWindowListCopyWindowInfo(1, 0)          # on screen only, every window
    found = []
    try:
        for i in range(cf.CFArrayGetCount(arr)):
            d = cf.CFArrayGetValueAtIndex(arr, i)
            r = _CGRect()
            b = cf.CFDictionaryGetValue(d, key("kCGWindowBounds"))
            if b:
                cg.CGRectMakeWithDictionaryRepresentation(b, ctypes.byref(r))
            found.append({"number": num(d, "kCGWindowNumber"), "owner": text(d, "kCGWindowOwnerName"),
                          "pid": num(d, "kCGWindowOwnerPID"), "layer": num(d, "kCGWindowLayer"),
                          "title": text(d, "kCGWindowName"), "bounds": (int(r.x), int(r.y), int(r.w), int(r.h))})
    finally:
        if arr:
            cf.CFRelease(arr)
    return found


def front_to_back() -> list[dict]:
    return windows_front_to_back() if WINDOWS else mac_front_to_back()


def is_stand_in(w) -> bool:
    if w["pid"] != os.getpid():
        return False
    if WINDOWS:
        return w["title"] == TITLE
    return w["bounds"][2] >= 400 and w["bounds"][3] >= 300      # the one big window of ours on screen


# Who shows `choose folder` for osascript: osascript itself on the macOS
# versions seen so far; the panel service when the panel is drawn out of
# process. Any of these, new since the picker started, counts.
MAC_DIALOG_OWNERS = {"osascript", "Open and Save Panel Service", "System Events", "Script Editor"}


def is_dialog(w, picker_pid, before) -> bool:
    if WINDOWS:
        return w["pid"] == picker_pid and w["class"] == "#32770"
    if w["bounds"][2] < 200 or w["bounds"][3] < 120:
        return False
    return w["pid"] == picker_pid or (w["owner"] in MAC_DIALOG_OWNERS and w["number"] not in before)


def show(windows, picker_pid, before, limit=25):
    for i, w in enumerate(windows[:limit]):
        mark = "  <- the dialog" if is_dialog(w, picker_pid, before) else "  <- the stand-in" if is_stand_in(w) else ""
        if WINDOWS:
            say(f"  {i:2} {w['class'][:28]:28} {w['title'][:36]!r:38} pid {w['pid']:<6} "
                f"{'topmost ' if w['topmost'] else ''}{w['bounds']}{mark}")
        else:
            say(f"  {i:2} {w['owner'][:28]:28} pid {w['pid']:<6} layer {w['layer']:<4} {w['bounds']}{mark}")


# ----------------------------------------------------------------- the picture

def shoot(app, path: Path):
    path.parent.mkdir(parents=True, exist_ok=True)
    if MACOS:
        r = subprocess.run(["screencapture", "-x", str(path)], capture_output=True, text=True, timeout=30)
        if r.returncode == 0 and path.exists() and path.stat().st_size:
            say(f"picture: {path}")
            return
        say(f"picture: screencapture said {r.returncode} {r.stderr.strip()!r}; taken with Qt instead")
    else:
        try:
            from PIL import ImageGrab
            ImageGrab.grab(all_screens=True).save(path)
            say(f"picture: {path}")
            return
        except Exception:  # noqa: BLE001 — Pillow is not Longhand's: Qt's grab instead
            pass
    ok = app.primaryScreen().grabWindow(0).save(str(path))
    say(f"picture: {path}" if ok else f"picture: Qt could not save {path}")


# ----------------------------------------------------------------- closing the dialog

def close(dialog, proc):
    """Closed with no click: Windows' dialog sent WM_CLOSE, as its own
    close button does; on a Mac osascript stopped (a cancelled `choose
    folder` fails as a stopped one does)."""
    if WINDOWS:
        from ctypes import wintypes
        post = ctypes.windll.user32.PostMessageW
        post.argtypes = (wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM)
        post(dialog["hwnd"], 0x0010, 0, 0)                                    # WM_CLOSE
        say("closed: WM_CLOSE sent to the dialog")
    else:
        proc.terminate()
        say("closed: osascript stopped")


# ----------------------------------------------------------------- one round

def round_(app, shell: str | None, shot: Path) -> list[str]:
    """One look: the stand-in up, the picker run, where it came up. What
    went wrong, said; [] when nothing did."""
    env = dict(os.environ)
    if shell:
        env["LONGHAND_PICK_SHELL"] = shell
    cmd = firstrun.pick_command(env=env)
    say(f"\n== {shell or sys.platform}: {cmd[0]} ({' '.join(cmd[1:3])} …)")
    problems = []
    overlay = stand_in(app)
    pump(app, 1.0)
    before = {w.get("number") for w in front_to_back()}

    held: dict = {}

    def run(c, **kw):
        # subprocess.run's own work, with the process held so it can be
        # found on screen and closed; a minute at most, not pick_folder's hour.
        p = subprocess.Popen(c, stdin=kw.get("stdin"), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        held["proc"] = p
        try:
            out, err = p.communicate(timeout=60)
        except subprocess.TimeoutExpired:
            p.kill()
            out, err = p.communicate()
            held["timed_out"] = True
        held["stderr"] = err.decode("utf-8", "replace").strip()
        return subprocess.CompletedProcess(c, p.returncode, out, err)

    def pick():
        held["said"] = firstrun.pick_folder(env=env, run=run)

    t = threading.Thread(target=pick, daemon=True)
    t0 = time.monotonic()
    t.start()

    dialog, windows = None, []
    while time.monotonic() - t0 < APPEAR and not dialog:
        pump(app, 0.25)
        proc = held.get("proc")
        if proc is None:
            continue
        if proc.poll() is not None:
            break
        windows = front_to_back()
        dialog = next((w for w in windows if is_dialog(w, proc.pid, before)), None)
    proc = held.get("proc")

    if not dialog:
        windows = front_to_back()
        problems.append(f"the dialog never came up in {APPEAR:.0f} s"
                        + (f" (the picker ended: {proc.returncode}, {held.get('stderr')!r})" if proc and proc.poll() is not None else ""))
        say("on screen, front first:")
        show(windows, proc.pid if proc else -1, before)
        shoot(app, shot)
    else:
        say(f"the dialog came up after {time.monotonic() - t0:.1f} s")
        pump(app, SETTLE)                      # as it is once it has settled
        windows = front_to_back()
        dialog = next((w for w in windows if is_dialog(w, proc.pid, before)), dialog)
        say("on screen, front first:")
        show(windows, proc.pid, before)
        at = next((i for i, w in enumerate(windows) if is_dialog(w, proc.pid, before)), None)
        under = next((i for i, w in enumerate(windows) if is_stand_in(w)), None)
        if WINDOWS:
            say(f"the dialog: {dialog['title']!r}, class {dialog['class']}")
        if at is None:
            problems.append("the dialog went away by itself")
        elif under is None:
            problems.append("the stand-in for the overlay is not on screen")
        elif at < under:
            say(f"IN FRONT: the dialog is {at}, the stand-in {under}, front first")
        else:
            problems.append(f"BEHIND: the dialog is {at}, the stand-in for the overlay {under}, front first")
        shoot(app, shot)
        if proc.poll() is None:
            close(dialog, proc)

    t.join(END)
    if t.is_alive() and proc and proc.poll() is None:
        problems.append(f"the picker was still running {END:.0f} s after it was closed: stopped")
        proc.kill()
        t.join(END)
    if t.is_alive():
        problems.append("pick_folder() never ended")
    elif held.get("timed_out"):
        problems.append("the picker ran for a minute")
    elif dialog and held.get("said") != "":
        problems.append(f"pick_folder() said {held.get('said')!r} for a closed dialog, not \"\"")
    elif dialog:
        say(f"pick_folder() said \"\" for the closed dialog (exit {proc.returncode})")
    overlay.close()
    overlay.deleteLater()
    pump(app, 0.5)
    return problems


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--shot", default="picker.png", help="the picture of the screen (Windows: one per PowerShell)")
    args = ap.parse_args()
    if not (WINDOWS or MACOS):
        say("skip: no system folder picker on Linux (the path is typed; pick_command is [])")
        return 0
    from PySide6.QtWidgets import QApplication
    app = QApplication(sys.argv[:1])
    if app.platformName() in ("offscreen", "minimal"):
        say(f"picker_check needs a desktop: Qt is on {app.platformName()!r}")
        return 1
    shot = Path(args.shot).resolve()
    if WINDOWS:
        shells = ["powershell.exe"] + (["pwsh"] if shutil.which("pwsh") else [])
        rounds = [(s, shot.with_name(f"{shot.stem}-{Path(s).stem}{shot.suffix}")) for s in shells]
    else:
        rounds = [(None, shot)]
    failed = []
    for shell, path in rounds:
        for p in round_(app, shell, path):
            failed.append(f"{shell or 'macOS'}: {p}")
    say("")
    for f in failed:
        say(f"FAIL {f}")
    say("ok: the folder picker came up in front of the overlay and closed with \"\"" if not failed else
        f"{len(failed)} problem(s) with the folder picker")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
