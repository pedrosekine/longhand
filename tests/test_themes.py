"""The themes off Omarchy (themes/, windows/themes.py; 2026-11-29): every
shipped theme, in each of its light and dark, read as the page reads it.

The page does not draw a theme's colours as they come: ThemeColors.qml
picks the greys that read, hardens a colour drawn as text to 4.5:1 and
builds the heading ladder from the theme's chroma. This file does the same
sums (mirrored below, and pinned to the QML's own words, so a change there
fails here until both say the same) and holds each theme to them:

- the ink on the paper and on the sunk paper at WCAG AA, 4.5:1 (Longhand's
  own at 7:1: it is made for writing), with room under it for the page's
  faint and secondary greys, each a step from the next;
- the colours the page sets words in (accent, red, green, blue, magenta:
  headings, links, ticks, the private lock, what is late) at 4.5:1 as the
  file gives them, so the page draws the theme and not its correction, and
  the PDF export and the tray, which correct nothing, read too;
- H1 in the theme's own accent, plainly not the prose (ΔE 20), and not
  the colour of what is late;
- the words over a search match (yellow at 30%), the current match (orange
  at 55%) and the selection at 4.5:1, and each wash still to be seen;
- the files themselves: Omarchy's keys, light paper in light.toml and dark
  in dark.toml, a NOTICES entry for every palette that is not Longhand's;
- windows/themes.py: the list, the pick and where it is kept, a person's
  own colors.toml, and the FileView answering for Omarchy's path with it.

Run: python3 tests/test_themes.py
"""
import json
import math
import os
import pathlib
import re
import sys
import tempfile
import tomllib

ROOT = pathlib.Path(__file__).resolve().parent.parent
THEMES = ROOT / "themes"
sys.path.insert(0, str(ROOT / "windows"))
import themes  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


# ------------------------------------------------------------ ThemeColors.qml, in Python

def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def hexed(c):
    return "#%02x%02x%02x" % tuple(round(max(0.0, min(1.0, x)) * 255) for x in c)


def lum(c):
    def ch(x):
        return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4
    return 0.2126 * ch(c[0]) + 0.7152 * ch(c[1]) + 0.0722 * ch(c[2])


def contrast(a, b):
    la, lb = lum(a), lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def lab(c):
    def lin(x):
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4

    def f(t):
        return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    r, g, b = (lin(x) for x in c)
    x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047)
    y = f(0.2126 * r + 0.7152 * g + 0.0722 * b)
    z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883)
    return (116 * y - 16, 500 * (x - y), 200 * (y - z))


def apart(a, b):
    return math.dist(lab(a), lab(b))


def chroma(c):
    return max(c) - min(c)


class Page:
    """ThemeColors' roles for one colors.toml, as the page computes them."""

    def __init__(self, keys):
        self.k = keys
        self.bg = rgb(keys["background"])
        self.fg = rgb(keys["foreground"])
        self.sunk = self._sunk()

    def _sunk(self):
        c = self.k.get("dark_background")
        if c and lum(rgb(c)) < lum(self.bg) and contrast(rgb(c), self.bg) < 1.35:
            return rgb(c)
        f = 1.07 if lum(self.bg) > 0.5 else 1.25        # Qt.darker: HSV value / f
        return tuple(x / f for x in self.bg)

    def min_contrast(self, c):
        return min(contrast(c, self.bg), contrast(c, self.sunk))

    def readable(self, names, target, most=None):
        for n in names:
            v = self.k.get(n)
            if v and self.min_contrast(rgb(v)) >= target and (most is None or contrast(rgb(v), self.bg) <= most):
                return rgb(v)
        lo, hi = 0.0, 1.0
        for _ in range(16):
            mid = (lo + hi) / 2
            if self.min_contrast(mix(self.fg, self.bg, mid)) >= target:
                lo = mid
            else:
                hi = mid
        return mix(self.fg, self.bg, lo)

    def faint(self):
        return self.readable(["dark_foreground", "muted"], 4.5)

    def dim(self):
        top = contrast(self.fg, self.bg)
        t = 4.5 if not top > 4.5 else min(max(6.0, 4.5 * 1.2), math.sqrt(4.5 * top))   # Theme.dimTarget
        return self.readable(["light_foreground"], t, t * 1.2)

    def toward(self, c, target):
        if self.min_contrast(c) >= target:
            return c
        end = (0, 0, 0) if self.min_contrast((0, 0, 0)) >= self.min_contrast((1, 1, 1)) else (1, 1, 1)
        lo, hi = 0.0, 1.0
        for _ in range(16):
            mid = (lo + hi) / 2
            if self.min_contrast(mix(c, end, mid)) >= target:
                hi = mid
            else:
                lo = mid
        return mix(c, end, hi)

    def deepen(self, c, frm, want):
        out = c
        k = 1.05
        while k <= 1.301:
            if apart(out, frm) >= want:
                break
            v = tuple(min(1, max(0, frm[i] + (c[i] - frm[i]) * k)) for i in range(3))
            if contrast(v, self.bg) < 4.5:
                break
            out = v
            k += 0.05
        return out

    def headings(self):
        prose = self.fg
        for n in ["accent", "blue", "cyan", "green", "magenta", "yellow", "orange"]:
            v = self.k.get(n)
            if not v:
                continue
            c = rgb(v)
            if chroma(c) < 0.15 or contrast(c, self.bg) < 3.0:
                continue
            h1 = self.deepen(self.toward(c, 4.5), prose, 45)
            return [h1, mix(h1, prose, 0.5), prose, self.dim()], n
        d = self.dim()
        return [prose, mix(prose, d, 0.33), mix(prose, d, 0.66), d], None


def pinned():
    """The sums above are the QML's: these are its words for them."""
    tc = (ROOT / "plugin-page" / "ThemeColors.qml").read_text()
    page = (ROOT / "plugin-page" / "Page.qml").read_text()
    for words, what in [
        ('var names = ["accent", "blue", "cyan", "green", "magenta", "yellow", "orange"]', "the heading's candidates, in order"),
        ("root.chroma(c) < 0.15 || root.contrast(c, root.background) < 3.0", "what counts as a chroma to lend"),
        ("root.deepen(root.toward(c, 4.5), prose, 45)", "H1: hardened, then deepened to ΔE 45"),
        ("String(root.mix(h1, prose, 0.5))", "H2: halfway to the prose"),
        ('readable(["dark_foreground", "muted"], root.faintTarget)', "faint: the theme's greys that read"),
        ("root.contrast(c, background) < 1.35", "the sunk paper: a shade darker, or made"),
        ("Qt.darker(background, root.luminance(background) > 0.5 ? 1.07 : 1.25)", "…made by darkening"),
        ("var end = root.minContrast(black) >= root.minContrast(white) ? black : white",
         "a colour hardened toward whichever of black and white reads better"),
    ]:
        check(words in tc, f"ThemeColors.qml still says it so: {what}")
    # A mid-light paper (#b5ad9e, luminance 0.42): past WCAG's crossover
    # (0.18) it is light, and a faint accent is taken to black, not to
    # white, which can never read on it (2.2:1 at most).
    p = Page({"background": "#b5ad9e", "foreground": "#222222"})
    hard = p.toward(rgb("#c0c0ff"), 4.5)
    check(p.min_contrast(hard) >= 4.5 and lum(hard) < lum(p.bg),
          f"a colour on a mid-light paper is hardened toward black, to 4.5:1 ({hexed(hard)}, {p.min_contrast(hard):.2f})")
    for words, what in [("markColor: Util.alpha(pal.yellow, 0.3)", "a search match: yellow at 30%"),
                        ("currentMarkColor: Util.alpha(pal.orange, 0.55)", "the current one: orange at 55%"),
                        ("selectionColor: pal.selection", "the selection: the theme's, opaque"),
                        ("checkColor: pal.greenText", "a tick: green, hardened")]:
        check(words in page, f"Page.qml still draws {what}")


# ------------------------------------------------------------ the files

NEEDED = {"background", "foreground", "accent", "selection", "muted", "red", "yellow", "orange",
          "green", "cyan", "blue", "magenta"}


def files():
    shipped = sorted(d for d in THEMES.iterdir() if d.is_dir())
    check([d.name for d in shipped] == sorted(themes.ORDER[:1] + themes.ORDER[2:]),
          f"themes/ holds the themes the list orders, no more ({[d.name for d in shipped]})")
    notices = (THEMES / "NOTICES.md").read_text()
    out = []
    for d in shipped:
        modes = [m for m in ("light", "dark") if (d / f"{m}.toml").is_file()]
        check(modes != [] and not (set(p.name for p in d.iterdir()) - {"light.toml", "dark.toml"}),
              f"{d.name}: a light.toml and a dark.toml, or one of them, nothing else ({modes})")
        if d.name != "longhand":
            check(re.search(rf"^## .*\n(?:.*\n)*?.*themes/{re.escape(d.name)}/", notices, re.M) is not None
                  and "MIT" in notices, f"{d.name}: its source and licence in themes/NOTICES.md")
        for m in modes:
            raw = (d / f"{m}.toml").read_text(encoding="utf-8")
            parsed = tomllib.loads(raw)                         # a TOML file, not only the page's lines
            keys = themes.keys(raw)
            check(NEEDED <= set(keys) and parsed.get("name"), f"{d.name}/{m}: the keys the page reads, and a name ({sorted(NEEDED - set(keys))} missing)")
            check(all(parsed[k].lower() == v for k, v in keys.items()), f"{d.name}/{m}: the page's reading and TOML's agree")
            check((lum(rgb(keys["background"])) > 0.5) == (m == "light"), f"{d.name}/{m}: {m} paper in {m}.toml")
            out.append((d.name, m, keys))
    return out


def readable(name, mode, keys):
    p = Page(keys)
    tag = f"{name}/{mode}"
    ink = 7.0 if name == "longhand" else 4.5
    check(p.min_contrast(p.fg) >= ink,
          f"{tag}: the ink on the paper and the sunk paper at {ink}:1 ({contrast(p.fg, p.bg):.2f}, {contrast(p.fg, p.sunk):.2f})")
    if "dark_background" in keys:
        check(p.sunk == rgb(keys["dark_background"]), f"{tag}: its sunk paper is taken as it is (a shade darker)")
    low = {r: round(p.min_contrast(rgb(keys[r])), 2) for r in ("accent", "red", "green", "blue", "magenta")
           if p.min_contrast(rgb(keys[r])) < 4.5}
    check(not low, f"{tag}: accent, red, green, blue, magenta read at 4.5:1 as given (under: {low})")
    # The greys are a ladder (Theme.dimTarget): faint words, then secondary
    # ones, then the ink, each a step from the next. An ink near 4.5:1
    # leaves no room for them, and they come out the ink (Everforest's
    # light and Kanagawa's Lotus did, H3 and H4 one colour).
    faint, dim = p.faint(), p.dim()
    check(p.min_contrast(faint) >= 4.5 and p.min_contrast(dim) >= p.min_contrast(faint) - 0.01,
          f"{tag}: faint words at 4.5:1, secondary a step above ({p.min_contrast(faint):.2f}, {p.min_contrast(dim):.2f})")
    check(apart(faint, p.fg) >= 10 and apart(dim, p.fg) >= 4 and apart(faint, dim) >= 5,
          f"{tag}: faint, secondary and the ink three greys (ΔE {apart(faint, p.fg):.0f} and {apart(dim, p.fg):.1f} "
          f"from the ink, {apart(faint, dim):.1f} apart)")
    hs, came = p.headings()
    h1, h2 = hs[0], hs[1]
    red = p.toward(rgb(keys["red"]), 4.5)
    # Headings stand on the paper, never the sunk one: 4.5:1 there, as
    # ThemeColors.deepen holds them.
    check(came == "accent" and contrast(h1, p.bg) >= 4.5 and contrast(h2, p.bg) >= 4.5
          and apart(h1, p.fg) >= 20 and apart(h1, red) >= 15,
          f"{tag}: H1 in the theme's {came} ({hexed(h1)}), {apart(h1, p.fg):.0f} from the prose, "
          f"{apart(h1, red):.0f} from what is late, H1 and H2 at 4.5:1 on the paper")
    mark = mix(p.bg, rgb(keys["yellow"]), 0.3)
    cur = mix(p.bg, rgb(keys["orange"]), 0.55)
    sel = rgb(keys["selection"])
    check(contrast(p.fg, mark) >= 4.5 and apart(mark, p.bg) >= 7,
          f"{tag}: words over a search match at {contrast(p.fg, mark):.2f}:1, the match seen ({apart(mark, p.bg):.0f})")
    check(contrast(p.fg, cur) >= 4.5 and apart(cur, p.bg) >= 7 and apart(cur, mark) >= 7,
          f"{tag}: over the current match at {contrast(p.fg, cur):.2f}:1, told from the paper ({apart(cur, p.bg):.0f}) "
          f"and the other matches ({apart(cur, mark):.0f})")
    check(contrast(p.fg, sel) >= 4.5 and apart(sel, p.bg) >= 7,
          f"{tag}: over the selection at {contrast(p.fg, sel):.2f}:1, the selection seen ({apart(sel, p.bg):.0f})")


# ------------------------------------------------------------ windows/themes.py

def module(tmp):
    cfg = tmp / "config"
    home = tmp / "home"
    env = {"XDG_CONFIG_HOME": str(cfg), "HOME": str(home)}
    ids = [e["id"] for e in themes.catalogue(env)]
    check(ids[:2] == ["longhand", "system"] and set(ids) == set(themes.ORDER),
          f"the list: Longhand's, the system's, then the palettes ({ids})")
    nord = themes.find("nord", env)
    check(nord["dark"] and not nord["light"], "Nord is dark only, and says so")
    check(themes.chosen(env) == "longhand", "no config, no pick: Longhand's")
    (cfg / "longhand").mkdir(parents=True)
    (cfg / "longhand" / "config.json").write_text(json.dumps({"vault": "/v", "theme": "gruvbox"}))
    check(themes.chosen(env) == "gruvbox", "a theme named in config.json is taken")
    (cfg / "longhand" / "settings.json").write_text(json.dumps({"theme": "kanagawa"}))
    check(themes.chosen(env) == "kanagawa", "…and Settings' pick (settings.json) over it")
    (cfg / "longhand" / "settings.json").write_text(json.dumps({"theme": "no-such-theme"}))
    check(themes.chosen(env) == "longhand", "a theme no longer there: Longhand's")
    dark_only = themes.text("nord", False, env)
    check(themes.keys(dark_only)["background"] == "#2e3440" and themes.shown_dark("nord", False, env),
          "a dark-only theme stays dark under a light system")
    check(themes.keys(themes.text("catppuccin", True, env))["background"] == "#1e1e2e"
          and themes.keys(themes.text("catppuccin", False, env))["background"] == "#eff1f5",
          "a pair follows the system: Mocha in the dark, Latte in the light")
    system = themes.text("system", False, env)
    check("background" not in themes.keys(system) and "red" in themes.keys(system),
          "System: the system's named colours, the ground and accent left to the shell, as before")
    check(themes.colours("system", True, env).get("background", "").startswith("#"),
          "…and the system's ground and text for what draws outside the page")

    own = cfg / "longhand" / "themes" / "my-omarchy"
    own.mkdir(parents=True)
    (own / "colors.toml").write_text('accent = "#7aa2f7"\nbackground = "#1a1b26"\nforeground = "#c0caf5"\n')
    mine = themes.find("my-omarchy", env)
    check(mine and mine["own"] and mine["dark"] and not mine["light"] and mine["name"] == "My Omarchy",
          "an Omarchy theme's folder dropped in ~/.config/longhand/themes/ is in the list, dark by its paper")
    check([e["id"] for e in themes.catalogue(env)][-1] == "my-omarchy", "…after the shipped ones")
    (cfg / "longhand" / "themes" / "gruvbox").mkdir()
    (cfg / "longhand" / "themes" / "gruvbox" / "dark.toml").write_text('name = "Gruvbox, mine"\nbackground = "#000000"\nforeground = "#ffffff"\n')
    g = themes.find("gruvbox", env)
    check(g["own"] and g["name"] == "Gruvbox, mine" and not g["light"],
          "one named as a shipped theme stands in its place")
    # Its paper given back to the page in Settings' editor (or taken out by
    # hand): still in the list, light or dark by its ink (2026-12-09: it
    # went from the list, and could not be got back from the page).
    (own / "colors.toml").write_text('accent = "#7aa2f7"\nforeground = "#c0caf5"\n')
    mine = themes.find("my-omarchy", env)
    check(mine and mine["dark"] and not mine["light"], "a colors.toml with no paper: still listed, dark by its light ink")
    (own / "colors.toml").write_text('accent = "#7aa2f7"\n')
    check(themes.find("my-omarchy", env) is not None, "…and with neither paper nor ink, still listed (dark)")
    (own / "colors.toml").write_text('background = "#b5ad9e"\nforeground = "#222222"\n')
    mine = themes.find("my-omarchy", env)
    check(mine["light"] and not mine["dark"], "a mid-light paper (#b5ad9e) is a light one (WCAG's crossover, not 0.5)")
    # Read again only when a folder or a file in it changes (the colour
    # editor asks for the list many times a second).
    reads = []
    real_read = themes._read
    themes._read = lambda p: reads.append(p) or real_read(p)
    try:
        themes.catalogue(env)
        themes.catalogue(env)
        check(reads == [], f"the list asked again, nothing changed: not read again ({len(reads)} reads)")
        (own / "colors.toml").write_text('name = "Renamed"\nbackground = "#101010"\nforeground = "#eeeeee"\n')
        mine = themes.find("my-omarchy", env)
        check(reads and mine["name"] == "Renamed" and mine["dark"], "…a file changed in place: read again")
    finally:
        themes._read = real_read

    real = home / ".local" / "state" / "omarchy" / "current" / "theme" / "colors.toml"
    check(themes.omarchy_file(env) is None, "no Omarchy colors.toml: none found")
    real.parent.mkdir(parents=True)
    real.write_text('background = "#123456"\n')
    check(themes.omarchy_file(env) == real, "…and one there is found, to win")


def served(tmp):
    """The FileView answering for Omarchy's path: the theme picked, where no
    colors.toml is."""
    try:
        import qs_io
    except ImportError as e:
        print(f"skip the FileView: {e}")
        return
    os.environ["XDG_CONFIG_HOME"] = str(tmp / "served-config")
    f = qs_io.FileView()
    f._set_path((tmp / "served-home" / ".local" / "state" / "omarchy" / "current" / "theme" / "colors.toml").as_posix())
    themes.CURRENT.update(id=None, dark=False)
    got = themes.keys(f._read()[0])
    check(got.get("background") == "#f2efe8", f"no theme and no pick: Longhand's paper is said ({got.get('background')})")
    themes.CURRENT.update(id="tokyo-night", dark=True)
    got = themes.keys(f._read()[0])
    check(got.get("background") == "#1a1b26", "a theme shown (a preview), in the mode the shell draws: its colors.toml is said")
    themes.CURRENT.update(id="system", dark=False)
    got = themes.keys(f._read()[0])
    check("background" not in got and "blue" in got, "System: the system's palette, as before")
    themes.CURRENT.update(id=None, dark=None)


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="themes-test-"))
    os.environ["XDG_CONFIG_HOME"] = str(tmp / "env-config")
    os.environ["XDG_STATE_HOME"] = str(tmp / "env-state")
    pinned()
    for name, mode, keys in files():
        readable(name, mode, keys)
    module(tmp)
    served(tmp)
    print(f"\n{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
