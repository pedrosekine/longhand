"""What the QML shim asks the host itself — the environment, a detached run —
and what the host tells the page's holder (Main.qml): a summon, a global key."""
import os
import sys
from pathlib import Path

from PySide6.QtCore import Property, QObject, Signal, Slot
from PySide6.QtQml import QmlElement, QmlSingleton

import dwm
import qs_io
import themes
from pyshim.longhand_replace import BRIEF, replace

REPO = Path(__file__).resolve().parent.parent
MACOS = sys.platform == "darwin"
MACOS_DIR = REPO / "macos"


def _cocoa():
    if not MACOS:
        return None
    if str(MACOS_DIR) not in sys.path:
        sys.path.insert(0, str(MACOS_DIR))
    import cocoa
    return cocoa

QML_IMPORT_NAME = "LonghandHost"
QML_IMPORT_MAJOR_VERSION = 1


class Bridge(QObject):
    """From the host to Main.qml, as signals: what a second `longhand`, a
    global key or the tray asked for. And the keys' names, for the menu."""
    summonRequested = Signal(str)       # a payload, as `omarchy-shell shell summon longhand.page` takes
    toggleRequested = Signal(str)
    pomoRequested = Signal(str)         # toggle | skip
    popupRequested = Signal(str)        # timer | deadlines: the bar's two popups
    quitRequested = Signal()
    keysChanged = Signal()
    notifyRequested = Signal(str, str)  # a title and what to say: `pomo`'s notify-send, here

    def __init__(self):
        super().__init__()
        self.keys = {}                  # action -> the key as shown
        self.problems = {}

    @Slot(str, result=str)
    def keyName(self, action):
        return self.keys.get(action, "")

    @Slot(result=str)
    def keyProblems(self):
        return "\n".join(self.problems.values())

    def act(self, action: str) -> None:
        """A global key's action, by Omarchy's name for it."""
        if action == "page":
            self.toggleRequested.emit("{}")
        elif action == "alongside":
            self.summonRequested.emit('{"shape":"alongside"}')
        elif action == "pomoToggle":
            self.pomoRequested.emit("toggle")
        elif action == "pomoSkip":
            self.pomoRequested.emit("skip")
        elif action == "pomoPopup":
            self.popupRequested.emit("timer")
        elif action == "deadlines":
            self.popupRequested.emit("deadlines")


BRIDGE = Bridge()


def state_dir() -> Path:
    return Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state") / "longhand"


def places_file() -> Path:
    return state_dir() / "windows.json"


def screen_here():
    from PySide6.QtGui import QCursor, QGuiApplication
    return QGuiApplication.screenAt(QCursor.pos()) or QGuiApplication.primaryScreen()


def write_once(path: Path, text: str) -> bool:
    """A tray picture written whole under its content-hashed name, unless it
    is there already; True if it was written now. The name is new, so no
    reader holds it; but the fresh temporary file can be held for a moment
    (a virus scanner reading what was just written), and then Windows
    refuses the move. The host's BRIEF tries, as keepPlace's: the tray is
    drawn on the window's thread. If even those fail, the temporary file
    goes and OSError is raised: the tray keeps the picture it has
    (Host.themedIcon, Host.trayGlyph), and the next change tries again."""
    if path.exists():
        return False
    tmp = path.with_suffix(".tmp")
    try:
        tmp.write_text(text, encoding="utf-8")
        replace(tmp, path, BRIEF)
    except OSError:
        try:
            tmp.unlink()
        except OSError:
            pass
        raise
    return True


def theme_icon():
    """tools/theme_icon.py, loaded once: the tray asked for it again each
    time a colour changed (the colour editor, the timer's minute) and ran
    the file again each time."""
    if "longhand_theme_icon" not in sys.modules:
        import importlib.util
        spec = importlib.util.spec_from_file_location("longhand_theme_icon", REPO / "tools" / "theme_icon.py")
        ti = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ti)
        sys.modules["longhand_theme_icon"] = ti
    return sys.modules["longhand_theme_icon"]


def themed_icon(background: str, foreground: str, accent: str) -> str:
    import hashlib
    if MACOS:
        # macOS menu bar: the canonical A2 seal silhouette without a tile
        # (docs/brand/README.md), as a template image (windows/Main.qml,
        # icon.mask): macOS draws it in the menu bar's own ink, which follows
        # the wallpaper behind the bar, not the app's light or dark. Only
        # its shape counts, so it is drawn black.
        svg = (REPO / "launcher" / "longhand-mark.svg").read_text(encoding="utf-8").replace("currentColor", "#000000")
    else:
        ti = theme_icon()
        tile, mark = ti.colours({"background": hexed(background), "foreground": hexed(foreground), "accent": hexed(accent)})
        svg = ti.render(tile, mark)
    out = state_dir() / "icon" / "tray"
    out.mkdir(parents=True, exist_ok=True)
    path = out / f"longhand-{hashlib.sha256(svg.encode()).hexdigest()[:10]}.svg"
    write_once(path, svg)
    for old in out.glob("longhand-*.svg"):
        if old != path:
            try:
                old.unlink()
            except OSError:
                pass
    return path.as_uri()


GLYPH_KEEP = 120          # glyph pictures kept: a minute each for two hours, and the deadlines'


def tray_glyph(text: str, role: str, background: str, foreground: str, accent: str, muted: str, urgent: str) -> str:
    """A tray icon that says a word or two, as the bar's labels do: the
    timer's minutes, the next deadline's distance. The tile in the ground,
    as the seal's (transparent on macOS's menu bar); the text in the role's
    colour: "accent" (the accent moved towards the text until it reads, as
    the seal's mark), "text", "muted", "urgent". An SVG, sharp at whatever
    size the system asks; a file URL whose name carries a hash of what it shows."""
    import hashlib
    import html
    bg, fg = hexed(background), hexed(foreground)
    if role == "accent":
        ink = theme_icon().colours({"background": bg, "foreground": fg, "accent": hexed(accent)})[1]
    else:
        ink = {"muted": hexed(muted), "urgent": hexed(urgent)}.get(role, fg)
    # On a Mac a template image (as the seal's, above): the menu bar's ink,
    # so only the shape and how solid it is count. A faint one is half
    # there; the rest are whole ("!" says late, the digits the time).
    opacity = ""
    if MACOS:
        ink = "#000000"
        opacity = ' fill-opacity="0.5"' if role == "muted" else ""
    size = {1: 27, 2: 23}.get(len(text), 16)
    # One family: Qt draws the SVG and reads a CSS list as one name it cannot find.
    font = ".AppleSystemUIFont" if MACOS else "Segoe UI"
    tile = "" if MACOS else f'<rect x="1" y="1" width="30" height="30" rx="7" fill="{bg}"/>'
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" width="32" height="32">'
           f'{tile}'
           f'<text x="16" y="{16 + size * 0.36:.1f}" text-anchor="middle" font-family="{font}" '
           f'font-weight="700" font-size="{size}" fill="{ink}"{opacity}>{html.escape(text)}</text></svg>')
    out = state_dir() / "icon" / "tray"
    out.mkdir(parents=True, exist_ok=True)
    path = out / f"glyph-{hashlib.sha256(svg.encode()).hexdigest()[:10]}.svg"
    if write_once(path, svg):
        old = sorted(out.glob("glyph-*.svg"), key=lambda p: p.stat().st_mtime)
        for stale in old[:-GLYPH_KEEP]:
            try:
                stale.unlink()
            except OSError:
                pass
    return path.as_uri()


def hexed(c: str) -> str:
    """"#aarrggbb" (QML's colour as a string, with alpha) → "#rrggbb"."""
    c = str(c).strip().lower()
    return "#" + c[3:] if len(c) == 9 else c


# What each tray icon shows now, by tray ("seal", "timer", "deadlines"): given
# back when a new picture cannot be made, so the icon stays as it was rather
# than turning into another (a stale minute is better than the seal where
# the timer was).
SHOWN: dict[str, str] = {}

# What each window asked of its frame, by title, and whether Windows took it
# (dwm.py): read by the tests, which on the offscreen platform have no frame
# to look at.
FRAMES: dict[str, dict] = {}


_STATUS = [None]        # macos/statusbar.Items: the timer's and the deadlines' own menu bar items


def _status():
    if not MACOS:
        return None
    if _STATUS[0] is None:
        _cocoa()
        import statusbar
        _STATUS[0] = statusbar.Items(lambda which, right: HOST_SIGNALS.statusClicked.emit(which, right))
    return _STATUS[0]


class HostSignals(QObject):
    statusClicked = Signal(str, bool)   # which ("timer" | "deadlines"), the right button (or Control)
    displayChanged = Signal()           # Reduce Motion or Increase Contrast turned on or off


HOST_SIGNALS = HostSignals()

# System Settings → Accessibility → Display, as macOS says it (cocoa.py):
# read once, then again each time macOS says it changed.
_DISPLAY: list = [None]


def display() -> dict:
    if _DISPLAY[0] is None:
        cocoa = _cocoa()
        _DISPLAY[0] = cocoa.display_options() if cocoa else {"reduceMotion": False, "increaseContrast": False}
        if cocoa:
            def changed() -> None:
                _DISPLAY[0] = cocoa.display_options()
                HOST_SIGNALS.displayChanged.emit()
            cocoa.on_display_options(changed)
    return _DISPLAY[0]


@QmlElement
@QmlSingleton
class Host(QObject):
    # A Mac's menu bar item clicked (statusShow made it): its card, or its menu.
    statusClicked = Signal(str, bool)
    displayChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        HOST_SIGNALS.statusClicked.connect(self.statusClicked)
        HOST_SIGNALS.displayChanged.connect(self.displayChanged)

    # What the shell's Style and Color read (shim/qs/Commons): the person's
    # Reduce Motion and Increase Contrast, followed live. False on Windows.
    def _reduce_motion(self):
        return bool(display()["reduceMotion"]) or os.environ.get("LONGHAND_REDUCE_MOTION") == "1"

    def _increase_contrast(self):
        return bool(display()["increaseContrast"]) or os.environ.get("LONGHAND_INCREASE_CONTRAST") == "1"

    reduceMotion = Property(bool, _reduce_motion, notify=displayChanged)
    increaseContrast = Property(bool, _increase_contrast, notify=displayChanged)

    # The theme (Settings → Theme, 2026-11-29; themes.py): what the shell's
    # Color draws with, and the list Settings offers. Asked, not watched:
    # the page says each change (Color.useTheme), a preview included.
    @Slot(result="QVariant")
    def themeList(self):
        return [{k: e[k] for k in ("id", "name", "light", "dark", "own", "files")} for e in themes.catalogue()]

    @Slot(result=str)
    def themeChosen(self):
        return themes.chosen()

    @Slot(str, bool, result="QVariant")
    def themeKeys(self, tid, dark):
        """`tid`'s colours in that appearance, for the shell's Color: {} for
        the system's (the shell keeps its own then), and Omarchy's
        colors.toml's where there is one, which wins."""
        real = themes.omarchy_file()
        if real is not None:
            return themes.keys(real.read_text(encoding="utf-8", errors="replace"))
        return {} if tid == "system" else themes.colours(tid, dark)

    @Slot(str, bool, result="QVariant")
    def themeSample(self, tid, dark):
        """`tid`'s paper, ink and colours as it is drawn in that appearance,
        the system's included: for the samples in Settings' list."""
        return themes.colours(tid, dark)

    @Slot(str, bool)
    def showTheme(self, tid, dark):
        """The theme shown from now, and in which mode: what the FileView
        says for Omarchy's colors.toml (qs_io), before the shell's colours
        change and the page reads it again."""
        themes.CURRENT["id"] = tid or None
        themes.CURRENT["dark"] = bool(dark)

    @Slot(result=str)
    def themeFile(self):
        real = themes.omarchy_file()
        return str(real) if real is not None else ""

    @Slot(str, str, str, bool, bool, str, result=bool)
    def statusShow(self, which, title, symbol, faded, urgent, tip):
        """The timer or the deadlines as macOS's own menu bar item: `title`
        in the menu bar's font beside the SF Symbol `symbol`, dimmed when
        `faded`, red when `urgent` (macos/statusbar.py). False where there is
        none (not a Mac, offscreen): the tray's picture stands in."""
        items = _status()
        return bool(items and items.show(which, title, symbol, faded, urgent, tip))

    @Slot(str, result="QVariant")
    def statusGeometry(self, which):
        """Where a menu bar item is, for its card to hang under it; else
        under the pointer that clicked it; else null (the corner)."""
        items = _status()
        if items is None:
            return None
        x, y, w, h = items.geometry(which)
        if w > 0 and h > 0:
            return {"x": x, "y": y, "width": w, "height": h}
        from PySide6.QtGui import QCursor
        p = QCursor.pos()
        return {"x": p.x() - 12, "y": 0, "width": 24, "height": 24}

    @Slot(bool)
    def stayAwake(self, on):
        """No App Nap while a timer session runs (cocoa.stay_awake)."""
        cocoa = _cocoa()
        if cocoa:
            cocoa.stay_awake(on)

    @Slot(str, bool)
    def statusHighlight(self, which, on):
        """The item drawn pressed while its card is open."""
        items = _status()
        if items is not None and items.items.get(which):
            items.highlight(which, on)

    @Slot(result=bool)
    def statusNameSeal(self):
        """The seal's place in the menu bar kept under a name of its own."""
        if not MACOS or _status() is None:
            return False
        import statusbar
        return statusbar.name_seal()

    @Slot(str, result=bool)
    def statusVisible(self, which):
        """False once the person has Cmd-dragged the item out of the menu bar."""
        items = _status()
        return bool(items is None or not items.items.get(which) or items.visible(which))

    @Slot(str, bool)
    def statusSetVisible(self, which, on):
        items = _status()
        if items is not None:
            items.set_visible(which, on)

    @Slot(str, result=bool)
    def sendKey(self, sequence):
        """`sequence` (Qt's words: "Ctrl+,", "Meta+1") pressed in the window
        that has the keys, as if typed: a Mac's menus (windows/Main.qml) say
        the page's own keys and, chosen, press them, so a menu does what its
        key does wherever the person is in the page. False with no window."""
        from PySide6.QtCore import QCoreApplication, QEvent, Qt
        from PySide6.QtGui import QGuiApplication, QKeyEvent, QKeySequence
        window = QGuiApplication.focusWindow()
        if window is None:
            # Longhand in front with none of its windows given the keys yet
            # (a menu chosen just as the page's window opens): the page's.
            # The overlay first when it is up (the window behind it then
            # only says "on the overlay"); never a card under the menu bar.
            shown = [w for w in QGuiApplication.allWindows() if w.isVisible() and not w.property("popupCard")]
            shown.sort(key=lambda w: (w.flags() & Qt.WindowType.Tool) != Qt.WindowType.Tool)
            window = shown[0] if shown else None
        seq = QKeySequence(sequence)
        if window is None or seq.isEmpty():
            return False
        combo = seq[0]
        key, mods = combo.key(), combo.keyboardModifiers()
        for kind in (QEvent.Type.KeyPress, QEvent.Type.KeyRelease):
            QCoreApplication.sendEvent(window, QKeyEvent(kind, key, mods, ""))
        return True

    @Slot(str, result="QVariant")
    def env(self, name):
        v = os.environ.get(name)
        if v:
            return v.replace("\\", "/") if name in ("HOME", "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_DATA_HOME") else v
        if name == "HOME":
            # The page builds paths as HOME + "/.config/…": forward slashes,
            # which Windows and Qt both take.
            return Path.home().as_posix()
        return ""

    @Slot(result=bool)
    def controlHeld(self):
        """Whether the Control key is down now (Qt's Meta on a Mac): a
        Control-click on a menu bar item is a Mac's right click, and macOS
        tells Qt only that the item was clicked (windows/Main.qml, trayMenu)."""
        from PySide6.QtCore import Qt
        from PySide6.QtGui import QGuiApplication
        return bool(QGuiApplication.queryKeyboardModifiers() & Qt.KeyboardModifier.MetaModifier)

    @Slot(result="QVariant")
    def workArea(self):
        """The room on the screen the pointer is on, the taskbar left out:
        where a popup by the clock may be put (shim/qs/Ui/KeyboardPanel.qml).
        Windows 11 has a clock on every screen's taskbar; the one by the
        person's hand is the one meant, as the bar's popup opens on the
        monitor that has the focus. With the screen's name, for the popup
        to be put on that screen before it is placed in it."""
        screen = screen_here()
        if screen is None:
            return {"x": 0, "y": 0, "width": 0, "height": 0, "screen": ""}
        g = screen.availableGeometry()
        return {"x": g.x(), "y": g.y(), "width": g.width(), "height": g.height(), "screen": screen.name()}

    @Slot(result=str)
    def screenHere(self):
        """The name of the screen the pointer is on, for a window to open on
        (the overlay, the page's window the first time): where Hyprland puts
        a new window, the focused monitor."""
        screen = screen_here()
        return screen.name() if screen is not None else ""

    @Slot(str, result="QVariant")
    def savedPlace(self, name):
        """Where a window was left, `{x, y, width, height, screen, maximized}`, or null:
        kept in the state folder across restarts
        (shim/Quickshell/FloatingWindow.qml), and only while the place is
        still on a screen. `screen` names the one most of its title bar is
        on, for the window to be put there before it is placed."""
        import json
        try:
            g = json.loads(places_file().read_text(encoding="utf-8")).get(name)
            x, y, w, h = (int(g[k]) for k in ("x", "y", "width", "height"))
        except (OSError, ValueError, TypeError, AttributeError, KeyError):
            return None
        from PySide6.QtCore import QRect
        from PySide6.QtGui import QGuiApplication
        title_bar = QRect(x, y, w, 40)             # the part a hand must be able to reach
        shown = {s.name(): s.availableGeometry().intersected(title_bar) for s in QGuiApplication.screens()}
        shown = {n: r.width() * r.height() for n, r in shown.items() if not r.isEmpty()}
        if w < 200 or h < 150 or not shown:
            return None
        return {"x": x, "y": y, "width": w, "height": h, "screen": max(shown, key=shown.get),
                "maximized": bool(g.get("maximized"))}

    @Slot(str, "QVariant")
    def keepPlace(self, name, g):
        import json
        path = places_file()
        try:
            d = json.loads(path.read_text(encoding="utf-8"))
            d = d if isinstance(d, dict) else {}
        except (OSError, ValueError):
            d = {}
        try:
            d[name] = {k: int(g[k]) for k in ("x", "y", "width", "height")}
        except (TypeError, KeyError, ValueError):
            return
        # Maximized when it was put away: the place is the size it comes
        # back to from there, and it opens maximized again.
        try:
            if g.get("maximized"):
                d[name]["maximized"] = True
        except AttributeError:
            pass
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name("." + path.name + ".tmp")
        tmp.write_text(json.dumps(d, indent=2) + "\n", encoding="utf-8")
        try:
            replace(tmp, path, BRIEF)       # another Longhand may be reading it as it starts
        except OSError:
            pass                            # the next move writes it again

    @Slot(str, str, str, result=str)
    def themedIcon(self, background, foreground, accent):
        """The tray's seal in Windows' colours, as tools/theme_icon.py gives
        the launcher's on Omarchy: the tile in the ground, the seal in the
        accent moved towards the text until it reads (3:1). A file URL; its
        name carries a hash of its colours, so a change is a new picture."""
        try:
            SHOWN["seal"] = themed_icon(background, foreground, accent)
        except Exception as e:  # noqa: BLE001 — the seal it has stays, else the canonical one stands in
            print(f"longhand: the tray's icon in the theme's colours: {e}", file=sys.stderr)
        return SHOWN.get("seal", "")

    @Slot(str, str, str, str, str, str, str, str, result=str)
    def trayGlyph(self, which, text, role, background, foreground, accent, muted, urgent):
        """The timer's and the deadlines' tray icons (tray_glyph); `which`
        of the two, for the picture it keeps if a new one cannot be made."""
        try:
            SHOWN[which] = tray_glyph(text, role, background, foreground, accent, muted, urgent)
        except Exception as e:  # noqa: BLE001 — the tray keeps its last picture
            print(f"longhand: a tray icon's picture: {e}", file=sys.stderr)
        return SHOWN.get(which, "")

    @Slot(QObject, str, str)
    def paintTitleBar(self, window, ground, text):
        """The page's window's title bar in the page's paper and text, asked
        each time the paper changes (shim/Quickshell/FloatingWindow.qml)."""
        ground, text = hexed(ground), hexed(text)
        if MACOS:
            took = _cocoa().paint_title_bar(window, ground, text)
        else:
            took = dwm.paint_title_bar(dwm.native(window), ground, text)
        FRAMES[window.title() or "window"] = {"ground": ground, "text": text, "took": took}

    @Slot(QObject)
    def roundCorners(self, window):
        """A popup by the clock with Windows 11's corners, shadow and edge
        (or macOS's floating popup level and shadow), asked each time it opens."""
        if MACOS:
            took = _cocoa().configure_popup(window)      # again on each resize: its shadow follows (KeyboardPanel)
        else:
            took = dwm.round_corners(dwm.native(window))
        FRAMES[window.title() or "popup"] = {"rounded": True, "took": took}

    @Slot(QObject)
    def configureOverlay(self, window):
        """Elevate the overlay across all Spaces and over fullscreen apps on macOS."""
        if MACOS:
            took = _cocoa().configure_overlay(window)
            FRAMES[window.title() or "overlay"] = {"overlay": True, "took": took}

    @Slot()
    def activateWindow(self):
        """activateApp, for the page's window: where the person goes, so no
        card going after it hands the keys back elsewhere."""
        if MACOS:
            _cocoa().activate_app(to_stay=True)

    @Slot()
    def activateApp(self):
        """Longhand made the app in front, as a window of it opens to be
        typed into (the overlay, a popup under the menu bar): on a Mac a
        click on a menu bar item, or a global key, opens it with another app
        still holding the keys, and a card that never gets them neither
        takes typing nor goes away when the person clicks elsewhere. Windows
        and Hyprland give a shown window the keys themselves."""
        if MACOS:
            _cocoa().activate_app()

    @Slot()
    def yieldFocus(self):
        """The overlay or a popup went: with no other card of Longhand's
        showing, the app that had the keys before gets them back (macOS;
        cocoa.yield_focus). Windows and Hyprland do this themselves."""
        if not MACOS:
            return
        from PySide6.QtCore import Qt
        from PySide6.QtGui import QGuiApplication
        # Another card or the overlay still up keeps them (one card opened
        # in the other's place); the page's window behind does not: it was
        # not where the person was (cocoa.yield_focus).
        cards = [w for w in QGuiApplication.allWindows() if w.isVisible() and (w.flags() & Qt.WindowType.Tool) == Qt.WindowType.Tool]
        if not cards:
            _cocoa().yield_focus()

    @Slot("QVariantList")
    def execDetached(self, command):
        argv = [str(x) for x in command or []]
        if not argv:
            return
        # `omarchy-shell shell summon longhand.page '{…}'`: the shell is this
        # host, and the page is in it.
        if argv[:2] == ["omarchy-shell", "shell"] and len(argv) >= 4 and argv[3] == "longhand.page":
            payload = argv[4] if len(argv) > 4 else "{}"
            if argv[2] == "summon":
                BRIDGE.summonRequested.emit(payload)
                return
            if argv[2] == "toggle":
                BRIDGE.toggleRequested.emit(payload)
                return
        qs_io.start_detached(argv)
