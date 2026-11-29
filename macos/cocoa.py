"""macOS AppKit / Cocoa window integration via the Objective-C runtime.

Uses ctypes against /usr/lib/libobjc.A.dylib and AppKit directly (no pyobjc
dependency). Every objc_msgSend call casts the function pointer to its exact
C prototype so calls with doubles, booleans, or integers are ABI-safe on both
Apple Silicon (arm64) and Intel (x86_64).

What this does for Longhand on macOS:
- `paint_title_bar`: sets the NSWindow's appearance (Aqua / DarkAqua), makes
  the title bar transparent, and paints the window background in the page's
  paper colour so the title bar reads as the top of the sheet (including the
  sunk paper of private notes) while keeping native traffic-light buttons,
  dragging, resizing, and green fullscreen/tiling.
- `configure_overlay`: places the quick overlay above all windows and across
  every Space (including over fullscreen apps) with no drop shadow.
- `configure_popup`: floats the timer and deadline popups at menu-bar popup
  level on the active Space with macOS's native window shadow.
- `activate_app`: activates Longhand above other applications when summoned
  by a global hotkey, menu bar item, or a second `longhand` invocation, and
  `yield_focus` hands the keys back to the app that had them when the
  overlay or a popup goes away with nothing else of Longhand's showing.
- `stay_awake`: keeps App Nap off while a timer session runs, so its
  minutes and its bell come on time with every window put away.
"""
from __future__ import annotations

import ctypes
import sys

# NSWindowCollectionBehavior flags
NSWindowCollectionBehaviorCanJoinAllSpaces = 1 << 0
NSWindowCollectionBehaviorMoveToActiveSpace = 1 << 1
NSWindowCollectionBehaviorTransient = 1 << 3
NSWindowCollectionBehaviorIgnoresCycle = 1 << 6
NSWindowCollectionBehaviorFullScreenAuxiliary = 1 << 8

NSWindowTitleHidden = 1

# NSWindowLevel constants
NSStatusWindowLevel = 25
NSPopUpMenuWindowLevel = 101

_objc = None
_appkit = None


def _load():
    global _objc, _appkit
    if _objc is not None:
        return _objc
    if sys.platform != "darwin":
        return None
    try:
        _appkit = ctypes.CDLL("/System/Library/Frameworks/AppKit.framework/AppKit")
        objc = ctypes.CDLL("/usr/lib/libobjc.A.dylib")
        objc.objc_getClass.argtypes = (ctypes.c_char_p,)
        objc.objc_getClass.restype = ctypes.c_void_p
        objc.sel_registerName.argtypes = (ctypes.c_char_p,)
        objc.sel_registerName.restype = ctypes.c_void_p
        _objc = objc
        return objc
    except OSError:
        return None


def _msg(restype, *argtypes):
    objc = _load()
    fn = ctypes.CFUNCTYPE(restype, ctypes.c_void_p, ctypes.c_void_p, *argtypes)(
        ("objc_msgSend", objc)
    )
    return fn


def _cls(name: bytes) -> int:
    objc = _load()
    return objc.objc_getClass(name) if objc else 0


def _sel(name: bytes) -> int:
    objc = _load()
    return objc.sel_registerName(name) if objc else 0


def _nsstring(text: str) -> int:
    cls = _cls(b"NSString")
    if not cls:
        return 0
    return _msg(ctypes.c_void_p, ctypes.c_char_p)(cls, _sel(b"stringWithUTF8String:"), text.encode("utf-8"))


def rgb(hex_colour: str) -> tuple[float, float, float]:
    c = str(hex_colour).strip().lstrip("#")[-6:]
    return int(c[0:2], 16) / 255.0, int(c[2:4], 16) / 255.0, int(c[4:6], 16) / 255.0


def is_dark(hex_colour: str) -> bool:
    """Whether a ground wants DarkAqua appearance and light title-bar controls."""
    r, g, b = rgb(hex_colour)

    def ch(x: float) -> float:
        return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4

    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b) < 0.18


def native_window(window) -> int:
    """Return the NSWindow* for a Qt QWindow, or 0 on offscreen/non-macOS."""
    if sys.platform != "darwin" or window is None or _load() is None:
        return 0
    try:
        from PySide6.QtGui import QGuiApplication
        if QGuiApplication.platformName() in ("offscreen", "minimal"):
            return 0
        view = int(window.winId())
        if not view:
            return 0
        ns_win = _msg(ctypes.c_void_p)(view, _sel(b"window"))
        return int(ns_win or 0)
    except Exception:  # noqa: BLE001
        return 0


def paint_title_bar(window, ground: str, text: str = "") -> bool:
    """Blend the macOS title bar into the page's paper colour."""
    ns_win = native_window(window)
    if not ns_win:
        return False
    try:
        dark = is_dark(ground)
        r, g, b = rgb(ground)
        ns_color_cls = _cls(b"NSColor")
        color = _msg(ctypes.c_void_p, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double)(
            ns_color_cls, _sel(b"colorWithSRGBRed:green:blue:alpha:"), r, g, b, 1.0
        )
        if color:
            _msg(None, ctypes.c_void_p)(ns_win, _sel(b"setBackgroundColor:"), color)
        _msg(None, ctypes.c_bool)(ns_win, _sel(b"setTitlebarAppearsTransparent:"), True)
        # The title stays the window's (Mission Control, the Window menu,
        # Cmd+`), but is not drawn over the sheet: the page heads itself,
        # and in the paper's colour the bar is the top of the page.
        _msg(None, ctypes.c_long)(ns_win, _sel(b"setTitleVisibility:"), NSWindowTitleHidden)

        ns_app_cls = _cls(b"NSAppearance")
        name = _nsstring("NSAppearanceNameDarkAqua" if dark else "NSAppearanceNameAqua")
        if ns_app_cls and name:
            appearance = _msg(ctypes.c_void_p, ctypes.c_void_p)(ns_app_cls, _sel(b"appearanceNamed:"), name)
            if appearance:
                _msg(None, ctypes.c_void_p)(ns_win, _sel(b"setAppearance:"), appearance)
        return True
    except Exception:  # noqa: BLE001
        return False


def configure_overlay(window) -> bool:
    """Make the overlay appear across all Spaces and over fullscreen apps."""
    ns_win = native_window(window)
    if not ns_win:
        return False
    try:
        behavior = (
            NSWindowCollectionBehaviorCanJoinAllSpaces
            | NSWindowCollectionBehaviorTransient
            | NSWindowCollectionBehaviorIgnoresCycle
            | NSWindowCollectionBehaviorFullScreenAuxiliary
        )
        _msg(None, ctypes.c_ulong)(ns_win, _sel(b"setCollectionBehavior:"), behavior)
        _msg(None, ctypes.c_long)(ns_win, _sel(b"setLevel:"), NSPopUpMenuWindowLevel)
        _msg(None, ctypes.c_bool)(ns_win, _sel(b"setHasShadow:"), False)
        # Qt makes a Qt.Tool window an NSPanel that AppKit hides whenever
        # Longhand stops being the app in front: Cmd+Tab away and the
        # overlay was gone while the page still held it open, so its key
        # had to be pressed twice to bring it back. It stays, as it does on
        # Windows, until it is put away.
        _msg(None, ctypes.c_bool)(ns_win, _sel(b"setHidesOnDeactivate:"), False)
        return True
    except Exception:  # noqa: BLE001
        return False


def configure_popup(window) -> bool:
    """Float a menu-bar popup on the active Space with native macOS shadow."""
    ns_win = native_window(window)
    if not ns_win:
        return False
    try:
        behavior = (
            NSWindowCollectionBehaviorMoveToActiveSpace
            | NSWindowCollectionBehaviorTransient
            | NSWindowCollectionBehaviorFullScreenAuxiliary
        )
        _msg(None, ctypes.c_ulong)(ns_win, _sel(b"setCollectionBehavior:"), behavior)
        _msg(None, ctypes.c_long)(ns_win, _sel(b"setLevel:"), NSStatusWindowLevel)
        _msg(None, ctypes.c_bool)(ns_win, _sel(b"setHasShadow:"), True)
        # The shadow is drawn from the window's shape: a card grown or
        # shrunk since (the timer's presets, a deadline opened) kept the old
        # one. Asked again on each resize (KeyboardPanel.qml).
        _msg(None)(ns_win, _sel(b"invalidateShadow"))
        return True
    except Exception:  # noqa: BLE001
        return False


_previous = [0]          # the app that had the keys before Longhand took them (retained)


def _ns_app() -> int:
    cls = _cls(b"NSApplication")
    return int(_msg(ctypes.c_void_p)(cls, _sel(b"sharedApplication")) or 0) if cls else 0


def _on_screen() -> bool:
    from PySide6.QtGui import QGuiApplication
    return QGuiApplication.platformName() not in ("offscreen", "minimal")


def activate_app(to_stay: bool = False) -> bool:
    """Bring Longhand to the foreground above other macOS applications,
    remembering which app was in front, for `yield_focus` — unless
    `to_stay`: the page's window brought forward is where the person is
    going, and nothing is given back when a card goes after it (the
    overlay kept as the window, 2026-11-29).

    Only Longhand comes forward, not all its windows: with all of them
    (NSApplicationActivateAllWindows) the overlay or a popup opened over a
    full-screen app took the person to the Space where the page's window
    was."""
    if sys.platform != "darwin" or _load() is None:
        return False
    try:
        if not _on_screen():
            return False
        ns_app = _ns_app()
        active = bool(ns_app and _msg(ctypes.c_bool)(ns_app, _sel(b"isActive")))
        if not active:
            ws = _cls(b"NSWorkspace")
            shared = _msg(ctypes.c_void_p)(ws, _sel(b"sharedWorkspace")) if ws else 0
            front = _msg(ctypes.c_void_p)(shared, _sel(b"frontmostApplication")) if shared else 0
            import os
            if front and not to_stay and _msg(ctypes.c_int)(front, _sel(b"processIdentifier")) != os.getpid():
                _forget_previous()
                _previous[0] = int(_msg(ctypes.c_void_p)(front, _sel(b"retain")) or 0)
        if to_stay:
            _forget_previous()
        ra_cls = _cls(b"NSRunningApplication")
        if ra_cls:
            cur = _msg(ctypes.c_void_p)(ra_cls, _sel(b"currentApplication"))
            if cur:
                # NSApplicationActivateIgnoringOtherApps (1<<1)
                _msg(ctypes.c_bool, ctypes.c_ulong)(cur, _sel(b"activateWithOptions:"), 1 << 1)
        if ns_app:
            _msg(None, ctypes.c_bool)(ns_app, _sel(b"activateIgnoringOtherApps:"), True)
            # macOS 14's cooperative activation: the two above are its
            # deprecated forms, still heard; this is its own.
            if _responds(ns_app, b"activate"):
                _msg(None)(ns_app, _sel(b"activate"))
        return True
    except Exception:  # noqa: BLE001
        return False


def _responds(obj: int, name: bytes) -> bool:
    return bool(obj and _msg(ctypes.c_bool, ctypes.c_void_p)(obj, _sel(b"respondsToSelector:"), _sel(name)))


def _forget_previous() -> None:
    if _previous[0]:
        _msg(None)(_previous[0], _sel(b"release"))
        _previous[0] = 0


def yield_focus() -> bool:
    """The overlay or a popup went: the app that had the keys before
    `activate_app` gets them back, as Spotlight gives them back, instead of
    Longhand (or its page's window behind) staying in front. Not when the
    person has gone to another app meanwhile (Longhand is not active any
    more): that one keeps them; nor once the page's window was brought
    forward (`activate_app(to_stay=True)`)."""
    if sys.platform != "darwin" or _load() is None:
        return False
    try:
        prev = _previous[0]
        if not prev or not _on_screen():
            return False
        ns_app = _ns_app()
        if not (ns_app and _msg(ctypes.c_bool)(ns_app, _sel(b"isActive"))):
            _forget_previous()
            return False
        took = False
        if not _msg(ctypes.c_bool)(prev, _sel(b"isTerminated")):
            if _responds(ns_app, b"yieldActivationToApplication:"):     # macOS 14: the front is handed over
                _msg(None, ctypes.c_void_p)(ns_app, _sel(b"yieldActivationToApplication:"), prev)
            took = bool(_msg(ctypes.c_bool, ctypes.c_ulong)(prev, _sel(b"activateWithOptions:"), 0))
        _forget_previous()
        return took
    except Exception:  # noqa: BLE001
        return False


_activity = [0]


def stay_awake(on: bool = True) -> bool:
    """App Nap off while `on`: while a timer session runs (Main.qml). Napping,
    an app's timers are put off, and the session's minutes in the menu bar
    would lag and its bell come late; an activity begun with NSProcessInfo
    keeps it awake (letting the Mac itself sleep when idle). With no session
    running Longhand may nap, as an idle app does (2026-11-29: it was kept
    awake from its start, and its timers ticked every second all day): a
    deadline's "25m" may then be a moment late, and a key, a click or a
    window shown wakes it at once. Returns whether it is held now."""
    if sys.platform != "darwin" or _load() is None:
        return False
    try:
        if not on:
            if _activity[0]:
                info = _msg(ctypes.c_void_p)(_cls(b"NSProcessInfo"), _sel(b"processInfo"))
                _msg(None, ctypes.c_void_p)(info, _sel(b"endActivity:"), _activity[0])
                _msg(None)(_activity[0], _sel(b"release"))
                _activity[0] = 0
            return False
        if _activity[0]:
            return True
        ctypes.CDLL("/System/Library/Frameworks/Foundation.framework/Foundation")
        info = _msg(ctypes.c_void_p)(_cls(b"NSProcessInfo"), _sel(b"processInfo"))
        if not info:
            return False
        # NSActivityUserInitiatedAllowingIdleSystemSleep
        options = 0x00FFFFFF & ~(1 << 20)
        token = _msg(ctypes.c_void_p, ctypes.c_ulonglong, ctypes.c_void_p)(
            info, _sel(b"beginActivityWithOptions:reason:"), options, _nsstring("Longhand's timer"))
        if token:
            _activity[0] = int(_msg(ctypes.c_void_p)(token, _sel(b"retain")) or 0)
        return bool(_activity[0])
    except Exception:  # noqa: BLE001
        return False


# The Dock's click, as AppKit asks the app delegate: Qt's own delegate
# answers it, and this goes in front of Qt's answer, which it still gives.
_REOPEN = ctypes.CFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_bool)
_reopen_held: list = []


def on_reopen(callback) -> bool:
    """`callback()` when the Dock's icon is clicked (or Longhand opened from
    Finder or Spotlight) while it runs — AppKit's
    applicationShouldHandleReopen:hasVisibleWindows:, and only that.

    Qt turns that click into an ApplicationActivate event, but sends the
    same event whenever Longhand comes to the front, so a filter on it also
    opened the page under the overlay or a popup a global key had just
    brought forward. Needs a QGuiApplication on the cocoa platform; False
    where there is none (offscreen, not macOS)."""
    if sys.platform != "darwin" or _load() is None:
        return False
    try:
        from PySide6.QtGui import QGuiApplication
        if QGuiApplication.platformName() != "cocoa":
            return False
        objc = _objc
        cls = _cls(b"QCocoaApplicationDelegate")
        if not cls:
            return False
        objc.class_getInstanceMethod.argtypes = (ctypes.c_void_p, ctypes.c_void_p)
        objc.class_getInstanceMethod.restype = ctypes.c_void_p
        objc.method_setImplementation.argtypes = (ctypes.c_void_p, ctypes.c_void_p)
        objc.method_setImplementation.restype = ctypes.c_void_p
        method = objc.class_getInstanceMethod(cls, _sel(b"applicationShouldHandleReopen:hasVisibleWindows:"))
        if not method:
            return False
        before: list = [None]

        def reopen(this, sel, app, visible):
            try:
                callback()
            except Exception as e:  # noqa: BLE001  (an error here must not reach AppKit)
                print("longhand: Dock click:", e, file=sys.stderr)
            if before[0]:
                return bool(before[0](this, sel, app, visible))
            return True

        imp = _REOPEN(reopen)
        old = objc.method_setImplementation(method, ctypes.cast(imp, ctypes.c_void_p))
        before[0] = _REOPEN(old) if old else None
        _reopen_held.append((imp, before))
        return True
    except Exception:  # noqa: BLE001
        return False


# A distributed notification's callback (CFNotificationCallback): centre,
# observer, name, object, userInfo.
_NOTIFIED = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
_notified_held: list = []
# What macOS posts when the keyboard's input source is switched
# (kTISNotifySelectedKeyboardInputSourceChanged, HIToolbox's TextInputSources.h).
INPUT_SOURCE_CHANGED = "com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"


def on_distributed(name: str, callback) -> bool:
    """`callback()` on the main thread whenever macOS posts the distributed
    notification `name` (to every app: the input source switched, the
    appearance changed). Heard through the main run loop, which Qt's runs:
    nothing is polled. False where it cannot be listened for."""
    if sys.platform != "darwin" or _load() is None:
        return False
    try:
        cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
        cf.CFNotificationCenterGetDistributedCenter.argtypes = ()
        cf.CFNotificationCenterGetDistributedCenter.restype = ctypes.c_void_p
        cf.CFNotificationCenterAddObserver.argtypes = (ctypes.c_void_p, ctypes.c_void_p, _NOTIFIED, ctypes.c_void_p,
                                                       ctypes.c_void_p, ctypes.c_long)
        cf.CFNotificationCenterAddObserver.restype = None
        centre = cf.CFNotificationCenterGetDistributedCenter()
        what = _nsstring(name)
        if not centre or not what:
            return False
        what = _msg(ctypes.c_void_p)(what, _sel(b"retain"))

        def heard(_centre, _observer, _name, _object, _info):
            try:
                callback()
            except Exception as e:  # noqa: BLE001  (an error here must not reach CoreFoundation)
                print(f"longhand: {name}: {e!r}", file=sys.stderr)
        fn = _NOTIFIED(heard)
        observer = ctypes.c_int(len(_notified_held) + 1)       # any address of its own: one per callback
        # CFNotificationSuspensionBehaviorDeliverImmediately
        cf.CFNotificationCenterAddObserver(centre, ctypes.addressof(observer), fn, what, None, 4)
        _notified_held.append((fn, observer, what))
        return True
    except Exception:  # noqa: BLE001
        return False


def _workspace() -> int:
    ws = _cls(b"NSWorkspace")
    return int(_msg(ctypes.c_void_p)(ws, _sel(b"sharedWorkspace")) or 0) if ws else 0


def display_options() -> dict:
    """What the person asked of every app in System Settings →
    Accessibility → Display: {"reduceMotion": bool, "increaseContrast": bool}
    (both False off a Mac)."""
    out = {"reduceMotion": False, "increaseContrast": False}
    if sys.platform != "darwin" or _load() is None:
        return out
    try:
        shared = _workspace()
        if shared:
            out["reduceMotion"] = bool(_msg(ctypes.c_bool)(shared, _sel(b"accessibilityDisplayShouldReduceMotion")))
            out["increaseContrast"] = bool(
                _msg(ctypes.c_bool)(shared, _sel(b"accessibilityDisplayShouldIncreaseContrast")))
    except Exception:  # noqa: BLE001
        pass
    return out


_observers: list = []


def on_display_options(callback) -> bool:
    """`callback()` on the main thread when one of `display_options`
    changes (NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification,
    on NSWorkspace's own notification centre): followed live, as the
    appearance is. False where it cannot be listened for."""
    if sys.platform != "darwin" or _load() is None:
        return False
    try:
        shared = _workspace()
        centre = _msg(ctypes.c_void_p)(shared, _sel(b"notificationCenter")) if shared else 0
        name = ctypes.c_void_p.in_dll(_appkit, "NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification").value
        queue = _msg(ctypes.c_void_p)(_cls(b"NSOperationQueue"), _sel(b"mainQueue"))
        if not centre or not name or not queue:
            return False
        token = _msg(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(
            centre, _sel(b"addObserverForName:object:queue:usingBlock:"), name, None, queue,
            block(lambda _note: callback(), ctypes.c_void_p))
        if token:
            _observers.append(_msg(ctypes.c_void_p)(token, _sel(b"retain")))
        return bool(token)
    except Exception:  # noqa: BLE001
        return False


def name_app(name: str) -> bool:
    """Longhand's name where macOS says the app's: the menu bar's app menu
    ("Hide Longhand", "Quit Longhand"), the Dock's label, Activity Monitor.

    Longhand runs as the venv's Python, which has no bundle of its own, so
    macOS and Qt took the program's name ("Python"). The main bundle's
    info dictionary is read for it, so the name is put there and in the
    process's own; before QGuiApplication, which builds the app menu."""
    if sys.platform != "darwin" or _load() is None:
        return False
    try:
        bundle = _msg(ctypes.c_void_p)(_cls(b"NSBundle"), _sel(b"mainBundle"))
        info = _msg(ctypes.c_void_p)(bundle, _sel(b"infoDictionary")) if bundle else 0
        mutable = info and _msg(ctypes.c_bool, ctypes.c_void_p)(info, _sel(b"isKindOfClass:"), _cls(b"NSMutableDictionary"))
        value = _nsstring(name)
        if mutable and value:
            for key in ("CFBundleName", "CFBundleDisplayName"):
                _msg(None, ctypes.c_void_p, ctypes.c_void_p)(info, _sel(b"setObject:forKey:"), value, _nsstring(key))
        process = _msg(ctypes.c_void_p)(_cls(b"NSProcessInfo"), _sel(b"processInfo"))
        if process and value:
            _msg(None, ctypes.c_void_p)(process, _sel(b"setProcessName:"), value)
        return bool(mutable)
    except Exception:  # noqa: BLE001
        return False


# ------------------------------------------------------------ blocks
# AppKit's and UserNotifications' answers come back through blocks
# (`^(BOOL granted, NSError *error)`). A block is a small struct with a
# function in it; a global one is never copied or freed, so one made here
# lives as long as Longhand does (held in _blocks_held).
class _BlockDescriptor(ctypes.Structure):
    _fields_ = [("reserved", ctypes.c_ulong), ("size", ctypes.c_ulong)]


class _Block(ctypes.Structure):
    _fields_ = [("isa", ctypes.c_void_p), ("flags", ctypes.c_int), ("reserved", ctypes.c_int),
                ("invoke", ctypes.c_void_p), ("descriptor", ctypes.POINTER(_BlockDescriptor))]


_BLOCK_IS_GLOBAL = 1 << 28
_blocks_held: list = []


def block(fn, *argtypes) -> int:
    """A block that calls `fn(*args)` (its own pointer left out), for an
    Objective-C method that takes one. The pointer, to pass as c_void_p."""
    libsys = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
    isa = ctypes.addressof(ctypes.c_void_p.in_dll(libsys, "_NSConcreteGlobalBlock"))

    def invoke(_self, *args):
        try:
            fn(*args)
        except Exception as e:  # noqa: BLE001 — an answer from macOS must not take Longhand down
            print(f"longhand: {e!r}", file=sys.stderr)
    cb = ctypes.CFUNCTYPE(None, ctypes.c_void_p, *argtypes)(invoke)
    desc = _BlockDescriptor(0, ctypes.sizeof(_Block))
    blk = _Block(isa, _BLOCK_IS_GLOBAL, 0, ctypes.cast(cb, ctypes.c_void_p), ctypes.pointer(desc))
    _blocks_held.extend((cb, desc, blk))
    return ctypes.addressof(blk)


def call_block(pointer: int, *args, argtypes=()) -> None:
    """Call a block macOS handed over (a completion handler) with `args`."""
    if not pointer:
        return
    blk = _Block.from_address(pointer)
    ctypes.CFUNCTYPE(None, ctypes.c_void_p, *argtypes)(blk.invoke)(pointer, *args)


def bundle_id() -> str:
    """The bundle identifier this process runs as ("" with none: the venv's
    Python started from a terminal)."""
    if sys.platform != "darwin" or _load() is None:
        return ""
    try:
        ctypes.CDLL("/System/Library/Frameworks/Foundation.framework/Foundation")
        bundle = _msg(ctypes.c_void_p)(_cls(b"NSBundle"), _sel(b"mainBundle"))
        ident = _msg(ctypes.c_void_p)(bundle, _sel(b"bundleIdentifier")) if bundle else None
        return text(ident)
    except Exception:  # noqa: BLE001
        return ""


def text(nsstring) -> str:
    """An NSString's words ("" for nil)."""
    if not nsstring:
        return ""
    raw = _msg(ctypes.c_char_p)(nsstring, _sel(b"UTF8String"))
    return raw.decode("utf-8", "replace") if raw else ""
