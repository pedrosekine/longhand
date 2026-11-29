#!/usr/bin/env python3
"""mackeys — the six keys that reach Longhand from anywhere, on macOS,
kept by the page.

On Omarchy the keys sheet (Cmd+/ in the page) lists Hyprland's six keys for
the page, the timer and the deadlines, and moves them through
plugin-page/hyprkeys.py. On macOS, Carbon's RegisterEventHotKey keeps them
(hotkeys.py — no Accessibility permission required), and this answers the
sheet in hyprkeys.py's own words so the page stays the same page.

    mackeys.py state
    mackeys.py adopt            (nothing to adopt: Longhand keeps these keys already)
    mackeys.py set <id> [--add] [--take] <key>...

The keys live in `<config>/longhand/macos-keys.json`
({"page": "Ctrl+Opt+F9"}, several as a list, "" for none); only an action
moved off its default is written there. The running Longhand watches it and
re-registers at once.

Modifier mapping between macOS and Shortcuts.js (Qt swaps Control and Meta
on macOS so Cmd = Qt.ControlModifier and physical Ctrl = Qt.MetaModifier):
  macOS Ctrl (⌃, Carbon controlKey) ↔ sheet "Super"
  macOS Cmd  (⌘, Carbon cmdKey)     ↔ sheet "Ctrl"
  macOS Opt  (⌥, Carbon optionKey)  ↔ sheet "Alt"
  macOS Shift (⇧, Carbon shiftKey)  ↔ sheet "Shift"

A global key must hold Ctrl (⌃), just as Hyprland's hold Super and Windows'
hold Win, so it never collides with normal app Cmd/Opt shortcuts.

A symbol is mapped to the virtual keycode that types it on the active macOS
keyboard layout (via Carbon TIS + UCKeyTranslate), falling back to US ANSI
keycodes off macOS or when a symbol is not on the active layout.
"""
from __future__ import annotations

import ctypes
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "plugin-page"))
import hyprkeys  # noqa: E402  (the actions' ids and words, one list for both)

DEFAULTS = {
    "page": "Ctrl+Opt+=",
    "alongside": "Ctrl+Opt+\\",
    "pomoToggle": "Ctrl+Opt+P",
    "pomoSkip": "Ctrl+Opt+N",
    "pomoPopup": "Ctrl+Opt+O",
    "deadlines": "Ctrl+Opt+U",
}
DOES = {aid: does for aid, does, _cmd, _key in hyprkeys.ACTIONS}
ORDER = [a[0] for a in hyprkeys.ACTIONS]

# Carbon EventModifiers
CMD_KEY = 0x0100
SHIFT_KEY = 0x0200
OPT_KEY = 0x0800
CTRL_KEY = 0x1000

MODS = {
    "cmd": CMD_KEY, "command": CMD_KEY,
    "shift": SHIFT_KEY,
    "opt": OPT_KEY, "option": OPT_KEY, "alt": OPT_KEY,
    "ctrl": CTRL_KEY, "control": CTRL_KEY, "super": CTRL_KEY, "meta": CTRL_KEY,
}

# Hardware-independent special keys (HIToolbox Events.h kVK_*).
NAMED = {
    "space": 0x31, "enter": 0x24, "return": 0x24, "tab": 0x30,
    "home": 0x73, "end": 0x77, "pgup": 0x74, "pgdn": 0x79,
    "left": 0x7B, "right": 0x7C, "down": 0x7D, "up": 0x7E,
    "del": 0x75, "backspace": 0x33, "esc": 0x35,
}
FKEYS = {
    "f1": 0x7A, "f2": 0x78, "f3": 0x63, "f4": 0x76, "f5": 0x60, "f6": 0x61,
    "f7": 0x62, "f8": 0x64, "f9": 0x65, "f10": 0x6D, "f11": 0x67, "f12": 0x6F,
    "f13": 0x69, "f14": 0x6B, "f15": 0x71, "f16": 0x6A, "f17": 0x40, "f18": 0x4F,
    "f19": 0x50, "f20": 0x5A,
}

CHARS = {
    "equal": "=", "plus": "+", "minus": "-", "backslash": "\\",
    "comma": ",", "period": ".", "slash": "/", "semicolon": ";",
}

# Standard US ANSI layout virtual keycodes: char -> (extra_mods, kVK).
US_ALPHA = {
    "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06,
    "x": 0x07, "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E,
    "r": 0x0F, "y": 0x10, "t": 0x11, "o": 0x1F, "u": 0x20, "i": 0x22, "p": 0x23,
    "l": 0x25, "j": 0x26, "k": 0x28, "n": 0x2D, "m": 0x2E,
    "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17,
    "9": 0x19, "7": 0x1A, "8": 0x1C, "0": 0x1D,
}
US_SYMBOLS = {
    "=": (0, 0x18), "+": (SHIFT_KEY, 0x18),
    "-": (0, 0x1B), "_": (SHIFT_KEY, 0x1B),
    "]": (0, 0x1E), "}": (SHIFT_KEY, 0x1E),
    "[": (0, 0x21), "{": (SHIFT_KEY, 0x21),
    "'": (0, 0x27), '"': (SHIFT_KEY, 0x27),
    ";": (0, 0x29), ":": (SHIFT_KEY, 0x29),
    "\\": (0, 0x2A), "|": (SHIFT_KEY, 0x2A),
    ",": (0, 0x2B), "<": (SHIFT_KEY, 0x2B),
    "/": (0, 0x2C), "?": (SHIFT_KEY, 0x2C),
    ".": (0, 0x2F), ">": (SHIFT_KEY, 0x2F),
    "`": (0, 0x32), "~": (SHIFT_KEY, 0x32),
    "!": (SHIFT_KEY, 0x12), "@": (SHIFT_KEY, 0x13), "#": (SHIFT_KEY, 0x14),
    "$": (SHIFT_KEY, 0x15), "%": (SHIFT_KEY, 0x17), "^": (SHIFT_KEY, 0x16),
    "&": (SHIFT_KEY, 0x1A), "*": (SHIFT_KEY, 0x1C), "(": (SHIFT_KEY, 0x19),
    ")": (SHIFT_KEY, 0x1D),
}

SHEET_NAME = {
    "equal": "=", "plus": "Plus", "minus": "-", "backslash": "\\", "comma": ",",
    "period": ".", "slash": "/", "semicolon": ";", "space": "Space", "enter": "Enter",
    "return": "Enter", "tab": "Tab", "home": "Home", "end": "End", "pgup": "PgUp",
    "pgdn": "PgDn", "left": "Left", "up": "Up", "right": "Right", "down": "Down",
    "del": "Del", "backspace": "Backspace",
}
MAC_NAME = {
    "Plus": "plus", "Space": "space", "Enter": "enter", "Tab": "tab", "Home": "home",
    "End": "end", "PgUp": "pgup", "PgDn": "pgdn", "Left": "left", "Up": "up",
    "Right": "right", "Down": "down", "Del": "del", "Backspace": "backspace",
}


def keys_file() -> Path:
    base = os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")
    return Path(base) / "longhand" / "macos-keys.json"


def problems_file() -> Path:
    base = os.environ.get("XDG_STATE_HOME") or str(Path.home() / ".local" / "state")
    return Path(base) / "longhand" / "macos-keys-problems.json"


def keep_problems(why: dict[str, str]) -> None:
    path = problems_file()
    try:
        if not why:
            path.unlink(missing_ok=True)
            return
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
        tmp.write_text(json.dumps(why, indent=2) + "\n", encoding="utf-8")
        os.replace(tmp, path)
    except OSError:
        pass


def problems() -> dict[str, str]:
    try:
        d = json.loads(problems_file().read_text(encoding="utf-8"))
        return {a: str(w) for a, w in d.items() if a in DEFAULTS} if isinstance(d, dict) else {}
    except (OSError, ValueError, AttributeError):
        return {}


def refused(why: dict[str, str]) -> str:
    acts = sorted(why, key=ORDER.index)
    if len(acts) == 1:
        return f"{why[acts[0]]}, so “{DOES[acts[0]]}” has no key — Enter on its row picks another"
    return (f"{len(acts)} of these keys do nothing, macOS would not give them to Longhand "
            f"(“{'”, “'.join(DOES[a] for a in acts)}”) — Enter on a row picks another")


def listed(v) -> list[str]:
    if isinstance(v, list):
        return [str(x).strip() for x in v if str(x).strip()]
    return [str(v).strip()] if str(v).strip() else []


def mine() -> dict:
    try:
        d = json.loads(keys_file().read_text(encoding="utf-8"))
        return {k: v for k, v in d.items() if k in DEFAULTS} if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def wanted() -> dict[str, list[str]]:
    keys = {a: [k] for a, k in DEFAULTS.items()}
    keys.update({a: listed(v) for a, v in mine().items()})
    return keys


def words(key: str) -> list[str]:
    key = key.strip()
    if key.endswith("++"):
        return [p.strip() for p in key[:-2].split("+") if p.strip()] + ["plus"]
    return [p.strip() for p in key.split("+") if p.strip()]


# ------------------------------------------------------------ keyboard layout

_carbon = None
_cf = None


def _load_carbon():
    global _carbon, _cf
    if _carbon is not None:
        return _carbon, _cf
    if sys.platform != "darwin":
        return None, None
    try:
        carbon = ctypes.CDLL("/System/Library/Frameworks/Carbon.framework/Carbon")
        cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
        carbon.TISCopyCurrentKeyboardLayoutInputSource.argtypes = ()
        carbon.TISCopyCurrentKeyboardLayoutInputSource.restype = ctypes.c_void_p
        carbon.TISCopyCurrentASCIICapableKeyboardLayoutInputSource.argtypes = ()
        carbon.TISCopyCurrentASCIICapableKeyboardLayoutInputSource.restype = ctypes.c_void_p
        carbon.TISGetInputSourceProperty.argtypes = (ctypes.c_void_p, ctypes.c_void_p)
        carbon.TISGetInputSourceProperty.restype = ctypes.c_void_p
        carbon.LMGetKbdType.argtypes = ()
        carbon.LMGetKbdType.restype = ctypes.c_uint8
        carbon.UCKeyTranslate.argtypes = (
            ctypes.c_void_p, ctypes.c_uint16, ctypes.c_uint16, ctypes.c_uint32,
            ctypes.c_uint32, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32),
            ctypes.c_ulong, ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_uint16),
        )
        carbon.UCKeyTranslate.restype = ctypes.c_int32
        cf.CFDataGetBytePtr.argtypes = (ctypes.c_void_p,)
        cf.CFDataGetBytePtr.restype = ctypes.c_void_p
        cf.CFStringGetCString.argtypes = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32)
        cf.CFStringGetCString.restype = ctypes.c_bool
        cf.CFRelease.argtypes = (ctypes.c_void_p,)
        cf.CFRelease.restype = None
        _carbon, _cf = carbon, cf
        return carbon, cf
    except OSError:
        return None, None


def layout() -> str:
    """Identifier of the active macOS keyboard layout (e.g. com.apple.keylayout.US)."""
    carbon, cf = _load_carbon()
    if not carbon:
        return ""
    src = carbon.TISCopyCurrentKeyboardLayoutInputSource()
    if not src:
        return ""
    try:
        prop_key = ctypes.c_void_p.in_dll(carbon, "kTISPropertyInputSourceID")
        val = carbon.TISGetInputSourceProperty(src, prop_key)
        if not val:
            return ""
        buf = ctypes.create_string_buffer(256)
        if cf.CFStringGetCString(val, buf, len(buf), 0x08000100):
            return buf.value.decode("utf-8", "replace")
    except (OSError, ValueError):
        return ""
    finally:
        cf.CFRelease(src)
    return ""


# The numeric keypad's keys (kVK_ANSI_Keypad*): left out of the scan. They
# type + * / - . = and the digits with no Shift, so the bare pass found the
# keypad's + before the main row's Shift+= (2026-11-29), and a key moved to
# Ctrl+Opt++ was registered on a keypad a MacBook does not have.
KEYPAD = frozenset({0x41, 0x43, 0x45, 0x47, 0x4B, 0x4C, 0x4E, 0x51, 0x52, 0x53, 0x54, 0x55,
                    0x56, 0x57, 0x58, 0x59, 0x5B, 0x5C})


def _scan_active_layout() -> dict[str, tuple[int, int]]:
    """Map characters to (extra_carbon_mods, virtual_keycode) on the active layout."""
    carbon, cf = _load_carbon()
    if not carbon:
        return {}
    prop_key = ctypes.c_void_p.in_dll(carbon, "kTISPropertyUnicodeKeyLayoutData")
    src = carbon.TISCopyCurrentKeyboardLayoutInputSource()
    data = carbon.TISGetInputSourceProperty(src, prop_key) if src else None
    if not data:
        # An input method's (Japanese, Chinese, Korean) layout has no key
        # table of its own: the keys are those of the ASCII layout it types
        # Latin letters with, as AppKit takes a shortcut's keys from it.
        if src:
            cf.CFRelease(src)
        src = carbon.TISCopyCurrentASCIICapableKeyboardLayoutInputSource()
        data = carbon.TISGetInputSourceProperty(src, prop_key) if src else None
    if not src:
        return {}
    mapping: dict[str, tuple[int, int]] = {}
    try:
        if not data:
            return {}
        ptr = cf.CFDataGetBytePtr(data)
        if not ptr:
            return {}
        kbd_type = int(carbon.LMGetKbdType())
        kUCKeyActionDown = 0
        kUCKeyTranslateNoDeadKeysBit = 1
        # Prefer simpler modifier combinations first: bare, Shift, Option, Shift+Option.
        for extra_mods, uc_mods in (
            (0, 0),
            (SHIFT_KEY, (SHIFT_KEY >> 8) & 0xFF),
            (OPT_KEY, (OPT_KEY >> 8) & 0xFF),
            (SHIFT_KEY | OPT_KEY, ((SHIFT_KEY | OPT_KEY) >> 8) & 0xFF),
        ):
            for vk in range(128):
                if vk in KEYPAD:
                    continue
                dead = ctypes.c_uint32(0)
                chars = (ctypes.c_uint16 * 4)()
                length = ctypes.c_ulong(0)
                err = carbon.UCKeyTranslate(
                    ptr, vk, kUCKeyActionDown, uc_mods, kbd_type,
                    kUCKeyTranslateNoDeadKeysBit, ctypes.byref(dead),
                    4, ctypes.byref(length), chars,
                )
                if err == 0 and length.value == 1:
                    ch = chr(chars[0])
                    if ch >= " " and ch not in mapping:
                        mapping[ch] = (extra_mods, vk)
    except (OSError, ValueError):
        return {}
    finally:
        cf.CFRelease(src)
    return mapping


_LAYOUT_CACHE: tuple[str, dict[str, tuple[int, int]]] = ("", {})


def layout_map(lid: str | None = None) -> dict[str, tuple[int, int]]:
    """Active layout's char -> (extra_mods, vk) map; tests may replace this."""
    global _LAYOUT_CACHE
    cur = layout() if lid is None else lid
    if not cur:
        return {}
    if _LAYOUT_CACHE[0] != cur:
        _LAYOUT_CACHE = (cur, _scan_active_layout())
    return _LAYOUT_CACHE[1]


def char_key(ch: str, lmap: dict[str, tuple[int, int]] | None = None):
    """Map a character to (extra_mods, kVK) on the active layout, else US ANSI."""
    table = layout_map() if lmap is None else lmap
    if ch in table:
        return table[ch]
    low = ch.lower()
    if low in US_ALPHA:
        return 0, US_ALPHA[low]
    return US_SYMBOLS.get(ch)


def parse(key: str, lmap: dict[str, tuple[int, int]] | None = None):
    """"Ctrl+Opt+=" as (carbon_mods, virtual_keycode), or None when invalid."""
    parts = words(key)
    if not parts:
        return None
    mods, last = 0, parts[-1]
    for p in parts[:-1]:
        if p.lower() not in MODS:
            return None
        mods |= MODS[p.lower()]
    if not mods & CTRL_KEY:
        return None  # a global key must hold Ctrl (⌃)
    low = last.lower()
    if low in NAMED:
        return mods, NAMED[low]
    if low in FKEYS:
        return mods, FKEYS[low]
    ch = CHARS.get(low, last)
    if len(ch) != 1:
        return None
    if ch.isascii() and ch.isalnum():
        # Letters and digits use the layout's keycode for that character when
        # available (so AZERTY/QWERTZ match printed letters), else US ANSI.
        table = layout_map() if lmap is None else lmap
        got = table.get(ch.lower())
        if got and got[0] == 0:
            return mods, got[1]
        return mods, US_ALPHA[ch.lower()]
    if ch.upper() == ch.lower():
        mods &= ~SHIFT_KEY  # a symbol's Shift comes from the layout
    else:
        ch = ch.lower()
    got = char_key(ch, lmap)
    return (mods | got[0], got[1]) if got else None


def upper(ch: str) -> str:
    up = ch.upper()
    return up if len(up) == 1 else ch


def is_symbol(name: str) -> bool:
    return name == "Plus" or (len(name) == 1 and name.upper() == name.lower())


def shown(key: str) -> str:
    """A key as a macOS menu says it: Ctrl, Opt, Cmd, Shift, then the key."""
    if not parse(key):
        return ""
    last = words(key)[-1]
    last = "+" if last.lower() == "plus" else last
    mods = 0
    for p in words(key)[:-1]:
        mods |= MODS[p.lower()]
    if is_symbol(last):
        mods &= ~SHIFT_KEY
    order = ((CTRL_KEY, "Ctrl"), (OPT_KEY, "Opt"), (CMD_KEY, "Cmd"), (SHIFT_KEY, "Shift"))
    tail = upper(last) if len(last) == 1 else last.upper() if last.lower() in FKEYS else last.capitalize()
    return "+".join([n for bit, n in order if mods & bit] + [tail])


def to_sheet(key: str) -> str:
    """"Ctrl+Opt+=" → "Alt+Super+=", Shortcuts.js's canonical spelling."""
    got = parse(key)
    if not got:
        return ""
    last = words(key)[-1]
    low = last.lower()
    if low in SHEET_NAME:
        name = SHEET_NAME[low]
    elif len(last) == 1:
        name = upper(last)
    else:
        name = last.upper()
    mods = 0
    for p in words(key)[:-1]:
        mods |= MODS[p.lower()]
    shift = bool(mods & SHIFT_KEY) and not is_symbol(name)
    # Shortcuts.js order: Ctrl (Cmd), Alt (Opt), Shift, Super (Ctrl)
    return (
        ("Ctrl+" if mods & CMD_KEY else "")
        + ("Alt+" if mods & OPT_KEY else "")
        + ("Shift+" if shift else "")
        + "Super+"
        + name
    )


def from_sheet(key: str) -> tuple[str, str]:
    """"Alt+Super+=" → ("Ctrl+Opt+=", "") or ("", why not)."""
    parts = str(key).split("+")
    if len(parts) > 1 and parts[-1] == "":
        parts = parts[:-2] + ["Plus"]
    mods, name = parts[:-1], parts[-1]
    if not name or not set(mods) <= {"Ctrl", "Alt", "Shift", "Super"}:
        return "", "not a key"
    if "Super" not in mods:
        return "", "a key from anywhere holds Ctrl, so it never takes a key an app needs"
    # Map sheet modifiers back to macOS names: Super->Ctrl, Alt->Opt, Ctrl->Cmd
    mac_mods = ["Ctrl"]
    if "Alt" in mods:
        mac_mods.append("Opt")
    if "Ctrl" in mods:
        mac_mods.append("Cmd")
    if "Shift" in mods:
        mac_mods.append("Shift")
    out = "+".join(mac_mods + [MAC_NAME.get(name, name)])
    if not parse(out):
        return "", (f"macOS cannot keep {name} as a key from anywhere: no key of this keyboard types it "
                    "— pick a letter, a digit, an F-key or a symbol your keyboard has")
    return out, ""


# macOS's own keys that hold Control, as every key from anywhere does:
# Carbon registers them for Longhand all the same, and they never reach it
# (2026-11-29: Ctrl+Left was taken, and moved to the Space beside instead).
# By its id in System Settings → Keyboard → Keyboard Shortcuts (the
# `com.apple.symbolichotkeys` defaults, which keep only what was changed:
# a key moved, or turned off), with the key and words it has untouched.
SYMBOLIC = {
    7: ("Ctrl+F2", "moves the keys to the menu bar"),
    8: ("Ctrl+F3", "moves the keys to the Dock"),
    9: ("Ctrl+F4", "moves the keys to the next window"),
    10: ("Ctrl+F5", "moves the keys to the window's toolbar"),
    11: ("Ctrl+F6", "moves the keys to a floating window"),
    12: ("Ctrl+F1", "turns keyboard navigation on or off"),
    13: ("Ctrl+F7", "changes what Tab moves to"),
    29: ("Ctrl+Cmd+Shift+3", "copies a picture of the screen"),
    31: ("Ctrl+Cmd+Shift+4", "copies a picture of a part of the screen"),
    32: ("Ctrl+Up", "shows Mission Control"),
    33: ("Ctrl+Down", "shows the app's windows"),
    60: ("Ctrl+Space", "selects the previous input source"),
    61: ("Ctrl+Opt+Space", "selects the next input source"),
    79: ("Ctrl+Left", "moves to the Space on the left"),
    81: ("Ctrl+Right", "moves to the Space on the right"),
}
# And what no setting moves: the Apple menu's and every app's.
MACOS_OWN = {
    "Ctrl+Cmd+Q": "locks the screen",
    "Ctrl+Cmd+Space": "opens Emoji & Symbols",
    "Ctrl+Cmd+F": "puts a window in full screen",
}
# NSEvent's modifier flags, as the defaults keep them.
_NS_MODS = ((1 << 17, SHIFT_KEY), (1 << 18, CTRL_KEY), (1 << 19, OPT_KEY), (1 << 20, CMD_KEY))


def symbolic_hotkeys() -> dict:
    """`com.apple.symbolichotkeys`' AppleSymbolicHotKeys: {id: entry}, as
    `defaults` exports it ({} when it cannot be read; tests may set
    LONGHAND_SYMBOLIC_HOTKEYS to a file standing in for it)."""
    import plistlib
    import subprocess
    given = os.environ.get("LONGHAND_SYMBOLIC_HOTKEYS")
    try:
        if given:
            raw = Path(given).read_bytes()
        elif sys.platform == "darwin":
            raw = subprocess.run(["/usr/bin/defaults", "export", "com.apple.symbolichotkeys", "-"],
                                 capture_output=True, timeout=5, stdin=subprocess.DEVNULL).stdout
        else:
            return {}
        got = plistlib.loads(raw).get("AppleSymbolicHotKeys") or {}
    except (OSError, ValueError, subprocess.SubprocessError):
        return {}
    out = {}
    for k, v in got.items():
        try:
            out[int(k)] = v if isinstance(v, dict) else {}
        except ValueError:
            continue
    return out


def macos_keys(lmap: dict[str, tuple[int, int]] | None = None) -> dict[tuple[int, int], str]:
    """The keys macOS keeps for itself now, as (carbon_mods, keycode) → what
    each does: the system's shortcuts that are on (moved where they were
    moved), and MACOS_OWN."""
    out: dict[tuple[int, int], str] = {}
    for key, why in MACOS_OWN.items():
        got = parse(key, lmap)
        if got:
            out[got] = why
    told = symbolic_hotkeys()
    for hid in sorted(set(SYMBOLIC) | set(told)):
        entry = told.get(hid)
        default, why = SYMBOLIC.get(hid, ("", "is a macOS shortcut"))
        if entry is not None and not entry.get("enabled", True):
            continue
        params = ((entry or {}).get("value") or {}).get("parameters")
        if isinstance(params, list) and len(params) >= 3:
            code, flags = int(params[1]), int(params[2])
            if code == 0xFFFF:
                continue
            mods = 0
            for ns, carbon in _NS_MODS:
                if flags & ns:
                    mods |= carbon
            got = (mods, code)
        elif default:
            got = parse(default, lmap)
        else:
            continue
        if got and got[0] & CTRL_KEY:
            out.setdefault(got, why)
    return out


def macos_has(key: str, lmap: dict[str, tuple[int, int]] | None = None) -> str:
    """What macOS does with `key` ("" when it leaves it to Longhand)."""
    got = parse(key, lmap)
    return macos_keys(lmap).get(got, "") if got else ""


def free(key: str) -> bool:
    """Test whether Carbon RegisterEventHotKey accepts this key."""
    if sys.platform != "darwin":
        return True
    got = parse(key)
    if not got:
        return False
    carbon, _ = _load_carbon()
    if not carbon:
        return True

    class EventHotKeyID(ctypes.Structure):
        _fields_ = [("signature", ctypes.c_uint32), ("id", ctypes.c_uint32)]

    try:
        carbon.GetApplicationEventTarget.argtypes = ()
        carbon.GetApplicationEventTarget.restype = ctypes.c_void_p
        carbon.RegisterEventHotKey.argtypes = (
            ctypes.c_uint32, ctypes.c_uint32, EventHotKeyID,
            ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER(ctypes.c_void_p),
        )
        carbon.RegisterEventHotKey.restype = ctypes.c_int32
        carbon.UnregisterEventHotKey.argtypes = (ctypes.c_void_p,)
        carbon.UnregisterEventHotKey.restype = ctypes.c_int32
        hk_id = EventHotKeyID(0x4C485453, 0x4C3F)  # 'LHTS'
        ref = ctypes.c_void_p()
        err = carbon.RegisterEventHotKey(got[1], got[0], hk_id, carbon.GetApplicationEventTarget(), 0, ctypes.byref(ref))
        if err != 0:
            return False
        if ref.value:
            carbon.UnregisterEventHotKey(ref)
        return True
    except OSError:
        return True


def state(note: str = "", **extra) -> dict:
    keys = wanted()
    return {
        "owned": True,
        "wired": True,
        "file": str(keys_file()),
        "bindings": "",
        "lines": 0,
        "actions": [
            {
                "id": aid,
                "does": DOES[aid],
                "keys": [k for k in map(to_sheet, keys[aid]) if k],
                "own": [to_sheet(DEFAULTS[aid])],
            }
            for aid in ORDER
        ],
        "taken": {},
        "others": [],
        "note": note,
        **extra,
    }


def write(keys: dict[str, list[str]]) -> None:
    out = {}
    for aid in ORDER:
        ks = keys[aid]
        if [to_sheet(k) for k in ks] == [to_sheet(DEFAULTS[aid])]:
            continue
        out[aid] = "" if not ks else ks[0] if len(ks) == 1 else ks
    path = keys_file()
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp")
    tmp.write_text(json.dumps(out, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def set_keys(aid: str, new: list[str], add: bool = False) -> dict:
    if aid not in DEFAULTS:
        return state(error=f"no action {aid}")
    asked = []
    for k in new:
        m, why = from_sheet(k)
        if not m:
            return state(error=why, key=k)
        asked.append(m)
    keys = wanted()
    lmap = layout_map()

    def held(k):
        return parse(k, lmap) or to_sheet(k)

    ours = {held(k) for ks in keys.values() for k in ks}
    for m in asked:
        why = macos_has(m, lmap)
        if why:
            said = f"{shown(m)} {why}" if why.startswith("is ") else f"{shown(m)} is macOS's own: it {why}"
            return state(
                error=said + " — pick another, or turn it off in System Settings → Keyboard → Keyboard "
                             "Shortcuts; Esc keeps the old one",
                key=to_sheet(m),
            )
        if held(m) not in ours and not free(m):
            return state(
                error=f"{shown(m)} is taken by macOS or another program — pick another, Esc keeps the old one",
                key=to_sheet(m),
            )
    moved_from = []
    for m in asked:
        for o in ORDER:
            if o != aid and held(m) in [held(k) for k in keys[o]]:
                keys[o] = [k for k in keys[o] if held(k) != held(m)]
                moved_from.append(DOES[o])
    if add:
        keys[aid] = [k for k in keys[aid] if held(k) not in {held(m) for m in asked}] + asked
    else:
        keys[aid] = asked
    write(keys)
    note = f"moved here from “{'”, “'.join(moved_from)}”" if moved_from else ""
    return state(note)


def main(argv: list[str]) -> int:
    if not argv or argv[0] in ("state", "migrate"):
        out = state()
        why = problems()
        if why:
            print(json.dumps(dict(out, error=refused(why))))
            return 0
    elif argv[0] == "adopt":
        out = state("Longhand keeps these keys already")
    elif argv[0] == "set" and len(argv) >= 2:
        flags = {a for a in argv[2:] if a in ("--add", "--take")}
        out = set_keys(argv[1], [a for a in argv[2:] if a not in flags], "--add" in flags)
    else:
        print(__doc__, file=sys.stderr)
        return 2
    print(json.dumps(out))
    return 1 if out.get("error") else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
