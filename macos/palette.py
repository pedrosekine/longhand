"""macOS's palette, as an Omarchy theme's colors.toml says one.

The page draws with a theme's named colours — red, yellow, orange, green,
cyan, blue, magenta (plugin-page/ThemeColors.qml) — read from
`~/.local/state/omarchy/current/theme/colors.toml`. macOS has no such file,
so where it is not there, the host answers its path with Apple HIG's system
colours for light or dark mode, tuned to read cleanly as text on macOS paper.

The accent, ground and text for the live page come from the shell's palette
(shim/qs/Commons/Color.qml), following macOS light/dark and Accent colour
live. For non-Qt callers (the PDF export), `theme()` reads macOS user
defaults via CoreFoundation. A real colors.toml, if present, still wins.
"""
from __future__ import annotations

import ctypes
import sys

# Apple HIG system colours for light and dark mode, text-accessible variants.
LIGHT = {
    "red": "#d70015",
    "yellow": "#a05a00",
    "orange": "#c93400",
    "green": "#248a3d",
    "cyan": "#0071a4",
    "blue": "#0059d1",
    "magenta": "#8944ab",
    "muted": "#6e6e73",
}
DARK = {
    "red": "#ff6961",
    "yellow": "#ffd426",
    "orange": "#ffb340",
    "green": "#30db5b",
    "cyan": "#70d7ff",
    "blue": "#409cff",
    "magenta": "#da8fff",
    "muted": "#98989d",
}
SUFFIX = "/.local/state/omarchy/current/theme/colors.toml"

# macOS paper grounds and primary text, matching shim/qs/Commons/Color.qml.
GROUND = {False: ("#ffffff", "#1d1d1f"), True: ("#1e1e1e", "#f5f5f7")}

# AppleAccentColor integer values in NSGlobalDomain:
# -1 Graphite, 0 Red, 1 Orange, 2 Yellow, 3 Green, 4 Blue, 5 Purple, 6 Pink.
ACCENT_LIGHT = {
    -1: "#6e6e73",
    0: "#d70015",
    1: "#c93400",
    2: "#a05a00",
    3: "#248a3d",
    4: "#0059d1",
    5: "#8944ab",
    6: "#d30f45",
}
ACCENT_DARK = {
    -1: "#98989d",
    0: "#ff6961",
    1: "#ffb340",
    2: "#ffd426",
    3: "#30db5b",
    4: "#409cff",
    5: "#da8fff",
    6: "#ff6482",
}


def _cf():
    cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
    cf.CFStringCreateWithCString.argtypes = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_uint32)
    cf.CFStringCreateWithCString.restype = ctypes.c_void_p
    cf.CFPreferencesCopyAppValue.argtypes = (ctypes.c_void_p, ctypes.c_void_p)
    cf.CFPreferencesCopyAppValue.restype = ctypes.c_void_p
    cf.CFGetTypeID.argtypes = (ctypes.c_void_p,)
    cf.CFGetTypeID.restype = ctypes.c_ulong
    cf.CFStringGetTypeID.argtypes = ()
    cf.CFStringGetTypeID.restype = ctypes.c_ulong
    cf.CFNumberGetTypeID.argtypes = ()
    cf.CFNumberGetTypeID.restype = ctypes.c_ulong
    cf.CFStringGetCString.argtypes = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32)
    cf.CFStringGetCString.restype = ctypes.c_bool
    cf.CFNumberGetValue.argtypes = (ctypes.c_void_p, ctypes.c_long, ctypes.c_void_p)
    cf.CFNumberGetValue.restype = ctypes.c_bool
    cf.CFRelease.argtypes = (ctypes.c_void_p,)
    cf.CFRelease.restype = None
    return cf


def _pref(key: str):
    """Read a key from macOS NSGlobalDomain via CoreFoundation, or None."""
    if sys.platform != "darwin":
        return None
    try:
        cf = _cf()
        kCFStringEncodingUTF8 = 0x08000100
        kCFNumberSInt32Type = 3
        cf_key = cf.CFStringCreateWithCString(None, key.encode("utf-8"), kCFStringEncodingUTF8)
        cf_dom = cf.CFStringCreateWithCString(None, b"kCFPreferencesAnyApplication", kCFStringEncodingUTF8)
        if not cf_key or not cf_dom:
            return None
        val = cf.CFPreferencesCopyAppValue(cf_key, cf_dom)
        cf.CFRelease(cf_key)
        cf.CFRelease(cf_dom)
        if not val:
            return None
        try:
            tid = cf.CFGetTypeID(val)
            if tid == cf.CFStringGetTypeID():
                buf = ctypes.create_string_buffer(256)
                if cf.CFStringGetCString(val, buf, len(buf), kCFStringEncodingUTF8):
                    return buf.value.decode("utf-8", "replace")
            elif tid == cf.CFNumberGetTypeID():
                out = ctypes.c_int32(0)
                if cf.CFNumberGetValue(val, kCFNumberSInt32Type, ctypes.byref(out)):
                    return int(out.value)
        finally:
            cf.CFRelease(val)
    except OSError:
        return None
    return None


def defaults_dark() -> bool:
    """Whether macOS is in dark appearance, from user defaults (no Qt needed)."""
    val = _pref("AppleInterfaceStyle")
    return isinstance(val, str) and val.lower() == "dark"


def dark() -> bool:
    try:
        from PySide6.QtCore import Qt
        from PySide6.QtGui import QGuiApplication
        hints = QGuiApplication.styleHints()
        if hints is not None:
            scheme = hints.colorScheme()
            if scheme == Qt.ColorScheme.Dark:
                return True
            if scheme == Qt.ColorScheme.Light:
                return False
    except Exception:  # noqa: BLE001 — fall back to macOS defaults
        pass
    return defaults_dark()


def accent_text(is_dark: bool) -> str | None:
    """Accessible text accent for macOS's chosen AppleAccentColor, or None."""
    code = _pref("AppleAccentColor")
    if isinstance(code, int):
        return (ACCENT_DARK if is_dark else ACCENT_LIGHT).get(code)
    return None


def theme(is_dark: bool | None = None) -> dict:
    """macOS's colours under a theme's names, for callers outside the page
    (such as PDF export's themed look)."""
    is_dark = defaults_dark() if is_dark is None else is_dark
    ground, text = GROUND[is_dark]
    out = dict(DARK if is_dark else LIGHT, background=ground, foreground=text)
    out["accent"] = accent_text(is_dark) or out["blue"]
    return out


def colors_toml(is_dark: bool | None = None) -> str:
    keys = DARK if (dark() if is_dark is None else is_dark) else LIGHT
    lines = ["# macOS's palette, said by Longhand's host (macos/palette.py)"]
    lines += [f'{k} = "{v}"' for k, v in keys.items()]
    return "\n".join(lines) + "\n"
