"""Longhand's themes where Omarchy's are not: macOS, Windows, other Linux
desktops (2026-11-29; themes/README.md).

On Omarchy the page is drawn in Omarchy's theme, read from its
colors.toml. Elsewhere the host stands in for that file (qs_io.FileView)
and, until today, said the system's colours there: Apple's or Windows' own,
on the system's white or near-black paper, with no other choice. Now the
person picks a theme in Settings → Theme, and the host says that theme's
colors.toml instead, in the light or the dark as the system is:

  longhand    the house theme, warm paper and ink (themes/longhand/), the
              default for a config that names none
  system      the system's colours and accent, as before (palette.py)
  <a folder>  each of themes/, a light.toml and a dark.toml in Omarchy's
              own colors.toml words, or one of them for a dark- or a
              light-only theme; and the same in ~/.config/longhand/themes/,
              where a folder with an Omarchy theme's colors.toml in it is
              taken as it is (light or dark by its paper), and one named as
              a shipped theme is used in its place

The pick is `theme` in settings.json (the Settings sheet's file), else in
config.json, else Longhand's. A real colors.toml at Omarchy's path still
wins over all of it, as it did over the system's colours. Nothing here
needs Qt: the PDF export reads it too.
"""
from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
SHIPPED = REPO / "themes"
DEFAULT = "longhand"
SUFFIX = "/.local/state/omarchy/current/theme/colors.toml"
# The list's order: the house theme, the system's, then the palettes by
# how often a writing app offers them, not by name.
ORDER = ["longhand", "system", "catppuccin", "rose-pine", "gruvbox", "tokyo-night", "everforest", "kanagawa", "nord"]
KEY = re.compile(r'^\s*([A-Za-z0-9_-]+)\s*=\s*["\']?(#[0-9A-Fa-f]{6})', re.M)
NAME = re.compile(r'^\s*name\s*=\s*"((?:[^"\\\n]|\\.)+)"', re.M)
# The paper's luminance where black and white ink read the same (WCAG;
# plugin-page/page_themes.py, CROSSOVER): above it the paper is light.
CROSSOVER = 0.1791

# What the host shows now, preview included (Settings walks the list and
# each row is shown at once), and in which mode: set by the shell's Color
# (Host.showTheme), read by the FileView that answers for colors.toml.
# None: the pick on disk, the system's mode.
CURRENT: dict = {"id": None, "dark": None}


def config_dir(env: dict | None = None) -> Path:
    env = os.environ if env is None else env
    base = env.get("XDG_CONFIG_HOME") or str(Path(env.get("HOME") or Path.home()) / ".config")
    return Path(base) / "longhand"


def user_dir(env: dict | None = None) -> Path:
    return config_dir(env) / "themes"


def omarchy_file(env: dict | None = None) -> Path | None:
    """Omarchy's colors.toml, where one is (a copy on a Mac, an Omarchy
    machine running this host): it wins."""
    env = os.environ if env is None else env
    home = env.get("HOME") or env.get("USERPROFILE") or str(Path.home())
    p = Path(home + SUFFIX)
    return p if p.is_file() else None


def keys(text: str) -> dict:
    """A colors.toml's colours, as the page reads them (ThemeColors.parse)."""
    return {k: v.lower() for k, v in KEY.findall(text or "")}


def _lum(hexed: str) -> float:
    def ch(x: float) -> float:
        return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4
    r, g, b = (int(hexed.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def _read(p: Path) -> str:
    try:
        return p.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def _variants(folder: Path) -> dict:
    """{"light": Path, "dark": Path} as the folder has them: light.toml and
    dark.toml, or an Omarchy theme's one colors.toml, light or dark by its
    paper."""
    out = {m: folder / f"{m}.toml" for m in ("light", "dark") if (folder / f"{m}.toml").is_file()}
    if not out and (folder / "colors.toml").is_file():
        out[_mode(keys(_read(folder / "colors.toml")))] = folder / "colors.toml"
    return out


def _mode(colours: dict) -> str:
    """"light" or "dark" by the paper; with no paper (taken out by hand, or
    once by Settings' editor) by the ink, else dark: a theme is never
    dropped from the list for want of one."""
    bg, fg = colours.get("background"), colours.get("foreground")
    if bg:
        return "dark" if _lum(bg) < CROSSOVER else "light"
    if fg:
        return "light" if _lum(fg) < CROSSOVER else "dark"
    return "dark"


def _name(text: str) -> str:
    m = NAME.search(text or "")
    if not m:
        return ""
    try:
        return json.loads(f'"{m.group(1)}"')
    except ValueError:
        return m.group(1)


def _entry(tid: str, folder: Path, own: bool) -> dict | None:
    v = _variants(folder)
    if not v:
        return None
    name = _name(_read(next(iter(v.values())))) or tid.replace("-", " ").replace("_", " ").title()
    return {"id": tid, "name": name, "light": "light" in v, "dark": "dark" in v, "own": own,
            "files": {k: str(p) for k, p in v.items()}}


# The list as last read, and what its folders were then (_seen): asked again
# for every row of Settings' list, the shell's colours and the colors.toml
# the page reads, each time the colour editor writes (2026-12-09), it was
# read from the disk whole each time, N+2 times a quarter of a second.
_CACHE: dict = {}


def _seen(folder: Path) -> tuple:
    """What tells a change in a themes folder: its own time, and each
    theme folder's and its files' (an edit in place changes only the file's)."""
    out = []
    try:
        top = folder.stat()
        out.append((top.st_mtime_ns,))
        with os.scandir(folder) as dirs:
            for d in dirs:
                if not d.is_dir():
                    continue
                with os.scandir(d.path) as files:
                    marks = sorted((f.name, f.stat().st_mtime_ns, f.stat().st_size) for f in files
                                   if f.name.endswith(".toml"))
                out.append((d.name, d.stat().st_mtime_ns, tuple(marks)))
    except OSError:
        pass
    return tuple(out)


def catalogue(env: dict | None = None) -> list[dict]:
    """Every theme the list offers, in its order: Longhand's and the
    system's, the shipped palettes, then the person's own (a folder of
    theirs named as a shipped one stands in its place). Read again only
    when a themes folder or a file in it has changed."""
    own = user_dir(env)
    key = (str(SHIPPED), str(own))
    seen = (_seen(SHIPPED), _seen(own))
    hit = _CACHE.get(key)
    if hit and hit[0] == seen:
        return [dict(e) for e in hit[1]]
    out = _catalogue(env)
    _CACHE.clear()
    _CACHE[key] = (seen, out)
    return [dict(e) for e in out]


def _catalogue(env: dict | None = None) -> list[dict]:
    found: dict = {}
    if SHIPPED.is_dir():
        for d in sorted(SHIPPED.iterdir()):
            if d.is_dir() and (e := _entry(d.name, d, False)):
                found[d.name] = e
    own = user_dir(env)
    if own.is_dir():
        for d in sorted(own.iterdir(), key=lambda p: p.name.lower()):
            if d.is_dir() and d.name != "system" and (e := _entry(d.name, d, True)):
                found[d.name] = e
    found["system"] = {"id": "system", "name": "System", "light": True, "dark": True, "own": False, "files": {}}
    return [found[t] for t in ORDER if t in found] + [found[t] for t in sorted(found, key=str.lower) if t not in ORDER]


def find(tid: str, env: dict | None = None) -> dict | None:
    return next((e for e in catalogue(env) if e["id"] == tid), None)


def chosen(env: dict | None = None) -> str:
    """The theme picked: settings.json's `theme`, else config.json's, else
    Longhand's. One that is no longer there is Longhand's too."""
    for name in ("settings.json", "config.json"):
        try:
            got = json.loads(_read(config_dir(env) / name) or "{}").get("theme")
        except (ValueError, AttributeError):
            got = None
        if isinstance(got, str) and got:
            return got if find(got, env) else DEFAULT
    return DEFAULT


def current(env: dict | None = None) -> str:
    return CURRENT["id"] or chosen(env)


def current_dark() -> bool:
    return CURRENT["dark"] if CURRENT["dark"] is not None else os_dark()


def system_palette():
    """The system's own colours (palette.py): macOS's on a Mac, Windows'
    (Fluent's) on Windows and on other Linux desktops, as the shell's
    Color draws those."""
    import importlib.util
    if sys.platform == "darwin":
        key, path = "longhand_macos_palette", REPO / "macos" / "palette.py"
    else:
        key, path = "longhand_palette", HERE / "palette.py"
    if key not in sys.modules:
        spec = importlib.util.spec_from_file_location(key, path)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[key] = mod
        spec.loader.exec_module(mod)
    return sys.modules[key]


def os_dark() -> bool:
    """Whether the system is in its dark appearance: Qt's answer where there
    is an application, else the system's settings (the export, which runs
    without one; on a Linux desktop it says light)."""
    p = system_palette()
    try:
        from PySide6.QtGui import QGuiApplication
        app = QGuiApplication.instance() is not None
    except ImportError:
        app = False
    if app:
        return p.dark()
    if sys.platform == "darwin":
        return p.defaults_dark()
    return p.registry_dark() if os.name == "nt" else False


def _file(entry: dict, dark: bool) -> Path:
    files = entry["files"]
    return Path(files.get("dark" if dark else "light") or files.get("light") or files.get("dark"))


def text(tid: str, dark: bool, env: dict | None = None) -> str:
    """The colors.toml the host says for `tid` in that appearance: a
    dark-only theme is dark under a light system too."""
    e = find(tid, env) or find(DEFAULT, env)
    if e is None or e["id"] == "system":
        return system_palette().colors_toml(dark)
    return _read(_file(e, dark))


def colours(tid: str, dark: bool, env: dict | None = None) -> dict:
    """`tid`'s colours in that appearance, ground, text and accent too,
    for what draws outside the page (the shell's Color, the export)."""
    e = find(tid, env) or find(DEFAULT, env)
    if e is None or e["id"] == "system":
        return dict(system_palette().theme(dark))
    return keys(_read(_file(e, dark)))


def shown_dark(tid: str, dark: bool, env: dict | None = None) -> bool:
    """Whether `tid` is drawn dark when the system is `dark`."""
    e = find(tid, env)
    if e is None or e["id"] == "system":
        return dark
    return dark if (e["light"] and e["dark"]) else e["dark"]
