"""The timer and the deadlines in a Mac's menu bar as macOS's own items:
words in the menu bar's font, not a picture of them.

Qt's tray icon is a picture in a square (QSystemTrayIcon): the bar's
"● 24:59" squeezed to "25" in a 32-pixel box, drawn as an SVG whose font
CoreText could not always find (2026-11-29). An NSStatusItem of its own
length says it as Omarchy's bar does, in the system font with digits of
one width (the minutes do not jostle what is beside them), with macOS's
symbols beside them (SF Symbols), dimmed when paused, red when a deadline
is late. Each keeps its place in the menu bar across starts (autosaveName),
and can be Cmd-dragged out of a crowded one (a MacBook's notch): Longhand
says so in the seal's menu, where it is put back.

A click is Longhand's (`clicked(which, right)`): the left button its card,
the right button or Control-click its menu. ctypes only, as cocoa.py.
"""
from __future__ import annotations

import ctypes
import platform
import sys

import cocoa

NSVariableStatusItemLength = -1.0
NSStatusItemBehaviorRemovalAllowed = 1 << 1
NSImageLeft = 2
NSEventTypeRightMouseDown, NSEventTypeRightMouseUp = 3, 4
NSEventModifierFlagControl = 1 << 18
# Down, as a menu bar item answers: the left button and the right.
SEND_ON = (1 << 1) | (1 << 3)


class NSRect(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double), ("w", ctypes.c_double), ("h", ctypes.c_double)]


_ACTION = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
_held: list = []            # the target's method and the items: AppKit holds them weakly or not at all


def _rect(obj: int, name: bytes) -> NSRect:
    """A method that answers an NSRect: on Intel it is returned through
    memory (objc_msgSend_stret), on Apple silicon in registers."""
    objc = cocoa._load()
    if platform.machine() == "x86_64":
        out = NSRect()
        fn = ctypes.CFUNCTYPE(None, ctypes.POINTER(NSRect), ctypes.c_void_p, ctypes.c_void_p)(("objc_msgSend_stret", objc))
        fn(ctypes.byref(out), obj, cocoa._sel(name))
        return out
    return ctypes.CFUNCTYPE(NSRect, ctypes.c_void_p, ctypes.c_void_p)(("objc_msgSend", objc))(obj, cocoa._sel(name))


class Items:
    """Longhand's own menu bar items, by name ("timer", "deadlines")."""

    def __init__(self, clicked):
        self.clicked = clicked          # clicked(which: str, right: bool)
        self.items: dict[str, int] = {}
        self.buttons: dict[str, int] = {}
        self.by_button: dict[int, str] = {}
        self.shown: dict[str, tuple] = {}
        self.target = 0
        self.font = 0

    # ------------------------------------------------------------ made
    def ready(self) -> bool:
        if sys.platform != "darwin" or cocoa._load() is None:
            return False
        try:
            from PySide6.QtGui import QGuiApplication
            if QGuiApplication.platformName() != "cocoa":
                return False
        except Exception:  # noqa: BLE001
            return False
        if not self.target:
            self.target = self._make_target()
        return bool(self.target)

    def _make_target(self) -> int:
        objc = cocoa._load()
        objc.objc_allocateClassPair.argtypes = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t)
        objc.objc_allocateClassPair.restype = ctypes.c_void_p
        objc.objc_registerClassPair.argtypes = (ctypes.c_void_p,)
        objc.class_addMethod.argtypes = (ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_char_p)
        objc.class_addMethod.restype = ctypes.c_bool
        cls = cocoa._cls(b"LonghandStatusTarget")
        if not cls:
            cls = objc.objc_allocateClassPair(cocoa._cls(b"NSObject"), b"LonghandStatusTarget", 0)
            imp = _ACTION(_clicked)
            _held.append(imp)
            objc.class_addMethod(cls, cocoa._sel(b"clicked:"), ctypes.cast(imp, ctypes.c_void_p), b"v@:@")
            objc.objc_registerClassPair(cls)
        target = cocoa._msg(ctypes.c_void_p)(cocoa._msg(ctypes.c_void_p)(cls, cocoa._sel(b"alloc")), cocoa._sel(b"init"))
        _TARGETS[int(target or 0)] = self
        return int(target or 0)

    def _item(self, which: str) -> int:
        if which in self.items:
            return self.items[which]
        m, sel = cocoa._msg, cocoa._sel
        bar = m(ctypes.c_void_p)(cocoa._cls(b"NSStatusBar"), sel(b"systemStatusBar"))
        item = m(ctypes.c_void_p, ctypes.c_double)(bar, sel(b"statusItemWithLength:"), NSVariableStatusItemLength)
        if not item:
            return 0
        item = m(ctypes.c_void_p)(item, sel(b"retain"))
        # Its place kept across starts, and Cmd-drag takes it out of the bar.
        m(None, ctypes.c_void_p)(item, sel(b"setAutosaveName:"), cocoa._nsstring("longhand." + which))
        m(None, ctypes.c_ulong)(item, sel(b"setBehavior:"), NSStatusItemBehaviorRemovalAllowed)
        button = m(ctypes.c_void_p)(item, sel(b"button"))
        m(None, ctypes.c_void_p)(button, sel(b"setTarget:"), self.target)
        m(None, ctypes.c_void_p)(button, sel(b"setAction:"), sel(b"clicked:"))
        m(ctypes.c_long, ctypes.c_ulonglong)(button, sel(b"sendActionOn:"), SEND_ON)
        m(None, ctypes.c_ulong)(button, sel(b"setImagePosition:"), NSImageLeft)
        if self._font():
            m(None, ctypes.c_void_p)(button, sel(b"setFont:"), self.font)
        self.items[which], self.buttons[which] = int(item), int(button)
        self.by_button[int(button)] = which
        return int(item)

    def _font(self) -> int:
        """The menu bar's own font, its digits of one width."""
        if not self.font:
            m, sel = cocoa._msg, cocoa._sel
            bar_font = m(ctypes.c_void_p, ctypes.c_double)(cocoa._cls(b"NSFont"), sel(b"menuBarFontOfSize:"), 0.0)
            size = m(ctypes.c_double)(bar_font, sel(b"pointSize")) if bar_font else 13.0
            font = m(ctypes.c_void_p, ctypes.c_double, ctypes.c_double)(
                cocoa._cls(b"NSFont"), sel(b"monospacedDigitSystemFontOfSize:weight:"), size, 0.0)
            self.font = int(m(ctypes.c_void_p)(font, sel(b"retain")) or 0) if font else 0
        return self.font

    # ------------------------------------------------------------ said
    def show(self, which: str, title: str, symbol: str = "", faded: bool = False, urgent: bool = False,
             tip: str = "") -> bool:
        """The item says `title` beside the SF Symbol `symbol` (either may be
        empty), dimmed when `faded`, red when `urgent`; `tip` under the pointer.
        Set again only what changed."""
        if not self.ready():
            return False
        try:
            if not self._item(which):
                return False
            now = (title, symbol, bool(faded), bool(urgent), tip)
            if self.shown.get(which) == now:
                return True
            before = self.shown.get(which) or (None,) * 5
            m, sel = cocoa._msg, cocoa._sel
            button = self.buttons[which]
            if symbol != before[1]:
                image = 0
                if symbol:
                    image = m(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(
                        cocoa._cls(b"NSImage"), sel(b"imageWithSystemSymbolName:accessibilityDescription:"),
                        cocoa._nsstring(symbol), cocoa._nsstring(NAMES.get(which, which)))
                    if image:
                        m(None, ctypes.c_bool)(image, sel(b"setTemplate:"), True)
                m(None, ctypes.c_void_p)(button, sel(b"setImage:"), image or None)
            if (title, urgent) != (before[0], before[3]):
                m(None, ctypes.c_void_p)(button, sel(b"setAttributedTitle:"), self._title(title, urgent))
            if faded != before[2]:
                m(None, ctypes.c_bool)(button, sel(b"setAppearsDisabled:"), bool(faded))
            if tip != before[4]:
                m(None, ctypes.c_void_p)(button, sel(b"setToolTip:"), cocoa._nsstring(tip) if tip else None)
                # What VoiceOver says of it: what it says now, as the tip
                # does ("Longhand timer · Focus 24:59"), not the symbol's name.
                m(None, ctypes.c_void_p)(button, sel(b"setAccessibilityLabel:"),
                                         cocoa._nsstring(tip or NAMES.get(which, which)))
            self.shown[which] = now
            return True
        except Exception as e:  # noqa: BLE001 — the menu bar must not take Longhand down
            print(f"longhand: the menu bar's {which}: {e!r}", file=sys.stderr)
            return False

    def _title(self, title: str, urgent: bool) -> int:
        """The words, in the menu bar's font; in the system's red when urgent
        (otherwise in the menu bar's own ink, light or dark over any wallpaper)."""
        m, sel = cocoa._msg, cocoa._sel
        appkit = cocoa._appkit
        keys, values = [], []
        if self._font():
            keys.append(ctypes.c_void_p.in_dll(appkit, "NSFontAttributeName").value)
            values.append(self.font)
        if urgent:
            keys.append(ctypes.c_void_p.in_dll(appkit, "NSForegroundColorAttributeName").value)
            values.append(m(ctypes.c_void_p)(cocoa._cls(b"NSColor"), sel(b"systemRedColor")))
        n = len(keys)
        karr, varr = (ctypes.c_void_p * max(n, 1))(*keys), (ctypes.c_void_p * max(n, 1))(*values)
        attrs = m(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_ulong)(
            cocoa._cls(b"NSDictionary"), sel(b"dictionaryWithObjects:forKeys:count:"), varr, karr, n)
        made = m(ctypes.c_void_p)(cocoa._cls(b"NSAttributedString"), sel(b"alloc"))
        text = m(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(made, sel(b"initWithString:attributes:"),
                                                                   cocoa._nsstring(title), attrs)
        return m(ctypes.c_void_p)(text, sel(b"autorelease"))

    # ------------------------------------------------------------ where
    def highlight(self, which: str, on: bool) -> None:
        """Drawn pressed while its card is open, as a menu bar item is while
        its own menu or popover is."""
        button = self.buttons.get(which)
        if button:
            cocoa._msg(None, ctypes.c_bool)(button, cocoa._sel(b"highlight:"), bool(on))

    def visible(self, which: str) -> bool:
        """False once the person has Cmd-dragged it out of the menu bar."""
        item = self.items.get(which)
        return bool(item and cocoa._msg(ctypes.c_bool)(item, cocoa._sel(b"isVisible")))

    def set_visible(self, which: str, on: bool) -> None:
        item = self.items.get(which)
        if item:
            cocoa._msg(None, ctypes.c_bool)(item, cocoa._sel(b"setVisible:"), bool(on))

    def geometry(self, which: str) -> tuple[float, float, float, float]:
        """Where the item is, in Qt's points (top-left of the main screen
        at 0, 0, y down); zeros when it is not in the menu bar."""
        button = self.buttons.get(which)
        if not button or not self.visible(which):
            return (0.0, 0.0, 0.0, 0.0)
        window = cocoa._msg(ctypes.c_void_p)(button, cocoa._sel(b"window"))
        if not window:
            return (0.0, 0.0, 0.0, 0.0)
        f = _rect(window, b"frame")
        if f.w <= 0 or f.h <= 0:
            # Not placed (the menu bar hidden, the screen asleep): the caller
            # puts the card under the click instead.
            return (0.0, 0.0, 0.0, 0.0)
        screens = cocoa._msg(ctypes.c_void_p)(cocoa._cls(b"NSScreen"), cocoa._sel(b"screens"))
        main = cocoa._msg(ctypes.c_void_p, ctypes.c_ulong)(screens, cocoa._sel(b"objectAtIndex:"), 0) if screens else 0
        top = _rect(main, b"frame").h if main else f.y + f.h
        return (f.x, top - (f.y + f.h), f.w, f.h)

    def close(self) -> None:
        m, sel = cocoa._msg, cocoa._sel
        bar = m(ctypes.c_void_p)(cocoa._cls(b"NSStatusBar"), sel(b"systemStatusBar"))
        for which, item in list(self.items.items()):
            m(None, ctypes.c_void_p)(bar, sel(b"removeStatusItem:"), item)
            m(None)(item, sel(b"release"))
        self.items.clear()
        self.buttons.clear()
        self.by_button.clear()
        self.shown.clear()


_TARGETS: dict[int, Items] = {}
NAMES = {"timer": "Longhand timer", "deadlines": "Longhand deadlines"}
SEAL = "longhand.seal"


def name_seal() -> bool:
    """The seal is Qt's tray icon, whose NSStatusItem macOS names itself
    ("Item-2": by the order the items were made), and keeps its place in
    the menu bar under that name: a Longhand that made them in another
    order put it elsewhere. Named here, as the two items above are. True
    once named (or already); False where there is none yet."""
    if sys.platform != "darwin" or cocoa._load() is None:
        return False
    m, sel = cocoa._msg, cocoa._sel
    try:
        wins = m(ctypes.c_void_p)(cocoa._ns_app(), sel(b"windows"))
        for i in range(m(ctypes.c_ulong)(wins, sel(b"count")) if wins else 0):
            w = m(ctypes.c_void_p, ctypes.c_ulong)(wins, sel(b"objectAtIndex:"), i)
            if not cocoa._responds(w, b"statusItem"):
                continue
            item = m(ctypes.c_void_p)(w, sel(b"statusItem"))
            name = cocoa.text(m(ctypes.c_void_p)(item, sel(b"autosaveName"))) if item else ""
            if item and name == SEAL:
                return True
            if item and not name.startswith("longhand."):
                m(None, ctypes.c_void_p)(item, sel(b"setAutosaveName:"), cocoa._nsstring(SEAL))
                return True
    except Exception as e:  # noqa: BLE001
        print(f"longhand: the seal's name in the menu bar: {e!r}", file=sys.stderr)
    return False


def _clicked(target, _cmd, sender):
    try:
        items = _TARGETS.get(int(target or 0))
        if items is None:
            return
        which = items.by_button.get(int(sender or 0))
        if not which:
            return
        m, sel = cocoa._msg, cocoa._sel
        ns_app = cocoa._ns_app()
        event = m(ctypes.c_void_p)(ns_app, sel(b"currentEvent")) if ns_app else 0
        right = False
        if event:
            kind = m(ctypes.c_ulong)(event, sel(b"type"))
            flags = m(ctypes.c_ulong)(event, sel(b"modifierFlags"))
            right = kind in (NSEventTypeRightMouseDown, NSEventTypeRightMouseUp) or bool(flags & NSEventModifierFlagControl)
        items.clicked(which, right)
    except Exception as e:  # noqa: BLE001 — an answer to AppKit must not raise
        print(f"longhand: a menu bar click: {e!r}", file=sys.stderr)
