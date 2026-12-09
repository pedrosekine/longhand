#!/usr/bin/env python3
"""The themes the page can be drawn in on Omarchy (2026-12-05; themes/README.md).

Off Omarchy the host keeps the list (windows/themes.py). On Omarchy the
page was always the shell's theme and had no list; now Settings →
Appearance → Theme offers, in this order:

  omarchy      follow Omarchy: whatever `omarchy theme set` last set, as
               before (the default, and what an unknown pick falls back to)
  longhand     Longhand's own theme (themes/longhand/, copied beside the
               page by tools/install-plugins), light or dark as Omarchy's
               current theme is
  <a theme>    each of Omarchy's: its stock ones (/usr/share/omarchy/themes,
               ~/.local/share/omarchy/themes on older installs) and the
               person's (~/.config/omarchy/themes), each one colors.toml,
               light or dark by its paper
  <your own>   each folder in ~/.config/longhand/themes/, as off Omarchy: a
               light.toml and a dark.toml, or one colors.toml; named as one
               of the above, it is used in that one's place

A theme picked here is Longhand's alone: the desktop, the bar and the
launcher's icon go on following Omarchy.

Run: page_themes.py list    the list as JSON, each entry with its files and
                            the colours in each, and which is Omarchy's now
                            (its name and colours)
     page_themes.py make BASE NAME KEYS
                            your own theme, made from another's colours
                            (KEYS: {"light": {...}, "dark": {...}}, either
                            or both) in a new folder of ~/.config/longhand/
                            themes, each key said what the page does with
                            it; prints {"id", "files"} as JSON (2026-12-05:
                            Ctrl+E in Settings' theme list, on and off Omarchy)
     page_themes.py set ID MODE KEYS
                            one of your own themes' colours changed in its
                            file (KEYS: {"accent": "#aabbcc", "cyan": null},
                            null taking the key out), the rest of the file
                            as it was, comments and all; prints {"file"}
                            (2026-12-09: Settings' own colour editor)
     page_themes.py rename ID NAME
                            one of your own themes named anew: the `name`
                            line of each of its files; its folder, and so
                            what Settings keeps, stays; prints {"id", "name"}
     page_themes.py delete ID
                            one of your own themes out of the list: its
                            folder moved to ~/.config/longhand/themes-
                            deleted, never removed; prints {"moved"}
                            (both 2026-12-09, the review: F2 and Del on it)
Nothing here needs Qt; `make` writes only a new folder, `set`, `rename`
and `delete` only in a folder of your own themes.
"""
from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KEY = re.compile(r'^\s*([A-Za-z0-9_-]+)\s*=\s*["\']?(#[0-9A-Fa-f]{6})', re.M)
NAME = re.compile(r'^\s*name\s*=\s*"((?:[^"\\\n]|\\.)+)"', re.M)
FOLLOW = "omarchy"
HOUSE = "longhand"
# The paper's luminance where black and white ink read the same (WCAG:
# (L + 0.05)² = 1.05 × 0.05): above it dark ink reads better, and the paper
# is light. Until 2026-12-09 it was 0.5, and a mid-light paper (#b5ad9e,
# 0.42) was taken for a dark one (ThemeColors.toward gave it white words,
# 2.2:1).
CROSSOVER = 0.1791


def _home(env: dict) -> Path:
    return Path(env.get("HOME") or Path.home())


def _config(env: dict) -> Path:
    return Path(env.get("XDG_CONFIG_HOME") or _home(env) / ".config")


def _data(env: dict) -> Path:
    return Path(env.get("XDG_DATA_HOME") or _home(env) / ".local" / "share")


def shipped_dir() -> Path:
    """Longhand's own themes: beside the page in an install, the repo's
    themes/ when the page runs from a checkout."""
    for d in (HERE / "themes", HERE.parent / "themes"):
        if (d / HOUSE).is_dir():
            return d
    return HERE / "themes"


def omarchy_dirs(env: dict) -> list[tuple[Path, bool]]:
    """Where Omarchy keeps themes, stock first, the person's last: (folder, theirs)."""
    stock = [Path(env.get("LONGHAND_OMARCHY_THEMES") or "/usr/share/omarchy/themes"),
             _data(env) / "omarchy" / "themes"]
    return [(d, False) for d in stock] + [(_config(env) / "omarchy" / "themes", True)]


def current_file(env: dict) -> Path:
    return _home(env) / ".local" / "state" / "omarchy" / "current" / "theme" / "colors.toml"


def keys(text: str) -> dict:
    """A colors.toml's colours, as the page reads them (ThemeColors.parse)."""
    return {k: v.lower() for k, v in KEY.findall(text or "")}


def _read(p: Path) -> str:
    try:
        return p.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def _lum(hexed: str) -> float:
    def ch(x: float) -> float:
        return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4
    r, g, b = (int(hexed.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def _title(tid: str) -> str:
    return tid.replace("-", " ").replace("_", " ").title()


def _name(text: str) -> str:
    """The theme's `name = "…"`, its escapes read; "" when it has none."""
    m = NAME.search(text or "")
    if not m:
        return ""
    try:
        return json.loads(f'"{m.group(1)}"')
    except ValueError:
        return m.group(1)


def mode_of(colours: dict) -> str:
    """"light" or "dark", by the paper; a file with no paper (taken out by
    hand, or once by Settings' editor) by its ink, else dark, as most of
    Omarchy's are: a theme is never dropped from the list for want of one."""
    bg, fg = colours.get("background"), colours.get("foreground")
    if bg:
        return "dark" if _lum(bg) < CROSSOVER else "light"
    if fg:
        return "light" if _lum(fg) < CROSSOVER else "dark"
    return "dark"


def entry(tid: str, folder: Path, source: str, own: bool) -> dict | None:
    """A folder as the list shows it: light.toml and dark.toml, or one
    colors.toml light or dark by its paper. None when it has neither (an
    Omarchy theme from before colors.toml)."""
    files = {m: folder / f"{m}.toml" for m in ("light", "dark") if (folder / f"{m}.toml").is_file()}
    if not files and (folder / "colors.toml").is_file():
        files[mode_of(keys(_read(folder / "colors.toml")))] = folder / "colors.toml"
    if not files:
        return None
    texts = {m: _read(p) for m, p in files.items()}
    named = _name(next(iter(texts.values())))
    return {"id": tid, "name": named or _title(tid), "source": source, "own": own,
            "light": "light" in files, "dark": "dark" in files,
            "files": {k: str(p) for k, p in files.items()},
            "keys": {k: keys(t) for k, t in texts.items()}}


def catalogue(env: dict | None = None) -> list[dict]:
    env = dict(os.environ) if env is None else env
    found: dict = {}
    house = entry(HOUSE, shipped_dir() / HOUSE, "longhand", False)
    if house:
        found[HOUSE] = house
    omarchy: dict = {}
    for d, theirs in omarchy_dirs(env):
        if d.is_dir():
            for f in sorted(d.iterdir()):
                if f.is_dir() and f.name not in (FOLLOW, HOUSE) and (e := entry(f.name, f, "omarchy", theirs)):
                    omarchy[f.name] = e        # the person's in place of a stock one of that name
    own = _config(env) / "longhand" / "themes"
    mine: dict = {}
    if own.is_dir():
        for f in sorted(own.iterdir(), key=lambda p: p.name.lower()):
            if f.is_dir() and f.name != FOLLOW and (e := entry(f.name, f, "longhand", True)):
                mine[f.name] = e
    for tid, e in mine.items():          # yours win, over Omarchy's and Longhand's
        if tid == HOUSE:
            found[HOUSE] = e
        else:
            omarchy.pop(tid, None)
    order = sorted(omarchy, key=lambda t: (not omarchy[t]["own"], omarchy[t]["name"].lower()))
    rest = [mine[t] for t in mine if t != HOUSE]
    return ([found[HOUSE]] if HOUSE in found else []) + [omarchy[t] for t in order] + rest


def now_name(cat: list[dict], env: dict) -> str:
    """Which of the list Omarchy's current theme is, by its colours (the
    current folder is a copy, and says no name); "" when none matches."""
    cur = keys(_read(current_file(env)))
    if not cur:
        return ""
    for e in cat:
        if e["source"] == "omarchy" and any(k == cur for k in e["keys"].values()):
            return e["name"]
    return ""


def listing(env: dict | None = None) -> dict:
    env = dict(os.environ) if env is None else env
    cat = catalogue(env)
    return {"themes": cat, "now": now_name(cat, env), "nowKeys": keys(_read(current_file(env))),
            "own": str(_config(env) / "longhand" / "themes")}


# What the page does with each key (themes/README.md), in the order a
# person would change them: the paper and ink first.
ROLES = [
    ("background", "the paper"),
    ("foreground", "the ink"),
    ("accent", "H1 (H2 is it halfway to the ink), bullets, what the pointer is over"),
    ("dark_background", "the sunk paper: private notes, tips, code; a shade darker than the paper"),
    ("dark_foreground", "faint words (hints, what is at rest), when it reads at 4.5:1"),
    ("muted", "faint words too, if dark_foreground does not read"),
    ("light_foreground", "secondary words (dates, done items), a step above faint"),
    ("selection", "behind selected words"),
    ("red", "what is late"),
    ("yellow", "a search match"),
    ("orange", "the current search match"),
    ("green", "a tick"),
    ("blue", "links"),
    ("magenta", "the lock on private things"),
    ("cyan", "a heading's colour where the accent has none to lend"),
]


def _line(text: str) -> str:
    """Words kept to one line: nothing in them that ends a comment."""
    return re.sub(r"[\x00-\x1f\x7f]+", " ", str(text or "")).strip()


def toml_of(name: str, base: str, mode: str, colours: dict) -> str:
    # The name a TOML string, its quotes and backslashes escaped (JSON's
    # escapes are TOML's too); in the comment, on one line.
    name, base = _line(name), _line(base)
    out = [f"# {name}: your own theme for Longhand, {mode}, made from {base}.",
           "# Change its colours in Settings → Appearance → Theme (Ctrl+E on it), or",
           "# here and save: the page shows it at once on Omarchy (off Omarchy, when",
           "# the theme is picked again). Keys as Omarchy's colors.toml; one left out",
           "# falls back to the page's own choice. themes/README.md says more.",
           "", f"name = {json.dumps(name, ensure_ascii=False)}", ""]
    seen = set()
    for k, what in ROLES:
        if k in colours:
            out.append(f'{k} = "{colours[k]}"'.ljust(30) + f"# {what}")
            seen.add(k)
    rest = [k for k in sorted(colours) if k not in seen and k != "name"]
    if rest:
        out += ["", "# The rest of the theme's colours, which the page does not draw with"]
        out += [f'{k} = "{colours[k]}"' for k in rest]
    return "\n".join(out) + "\n"


def make(base: str, base_name: str, modes: dict, env: dict | None = None) -> dict:
    """A new folder in ~/.config/longhand/themes, never over one there:
    BASE-mine, else BASE-mine-2, …; light.toml and dark.toml for a theme
    with both, else the one colors.toml light or dark by its paper."""
    env = dict(os.environ) if env is None else env
    own = _config(env) / "longhand" / "themes"
    stem = re.sub(r"[^a-z0-9-]+", "-", (base or "theme").lower()).strip("-") or "theme"
    stem = stem[:-5] if stem.endswith("-mine") else stem
    stem = re.sub(r"-mine-\d+$", "", stem)
    tid, n = f"{stem}-mine", 1
    while (own / tid).exists() or tid in (FOLLOW, HOUSE):
        n += 1
        tid = f"{stem}-mine-{n}"
    plain = re.sub(r"\s*\(mine\)(\s+\d+)?$", "", _line(base_name)) or _title(stem)
    name = f"{plain} (mine)" + (f" {n}" if n > 1 else "")
    modes = {m: {k: v.lower() for k, v in (c or {}).items()
                 if re.fullmatch(r"[A-Za-z0-9_-]+", str(k)) and re.fullmatch(r"#[0-9A-Fa-f]{6}", str(v))}
             for m, c in (modes or {}).items() if m in ("light", "dark")}
    modes = {m: c for m, c in modes.items() if c}
    if not modes:
        raise ValueError("no colours to start from")
    folder = own / tid
    folder.mkdir(parents=True)
    files = {}
    if len(modes) == 2:
        for m, c in modes.items():
            files[m] = folder / f"{m}.toml"
            files[m].write_text(toml_of(name, base_name or stem, m, c), encoding="utf-8")
    else:
        m, c = next(iter(modes.items()))
        files[m] = folder / "colors.toml"
        files[m].write_text(toml_of(name, base_name or stem, m, c), encoding="utf-8")
    return {"id": tid, "name": name, "files": {k: str(p) for k, p in files.items()}}


HEX = re.compile(r"#[0-9a-f]{6}")
# A key's line and its whole value: a quoted string (escapes and all), else
# a bare word up to a space or a comment.
VALUE = re.compile(r"""^(\s*[A-Za-z0-9_-]+\s*=\s*)("(?:[^"\\]|\\.)*"|'[^']*'|[^\s#]*)""")


def own_file(tid: str, mode: str, env: dict | None = None) -> Path:
    """The file of one of your own themes that holds `mode`: light.toml or
    dark.toml, else its one colors.toml. Only a folder in your themes
    folder, never Omarchy's or Longhand's shipped ones."""
    env = dict(os.environ) if env is None else env
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", tid or "") or mode not in ("light", "dark"):
        raise ValueError(f"not one of your themes: {tid!r} {mode!r}")
    folder = _config(env) / "longhand" / "themes" / tid
    for f in (folder / f"{mode}.toml", folder / "colors.toml"):
        if f.is_file():
            return f
    raise ValueError(f"{tid} has no {mode} colours")


def set_keys(text: str, colours: dict) -> str:
    """`text` with each key of `colours` given its new colour where its line
    is (what follows on the line, a comment, kept), added after the last
    key the page draws with where the file has none, or its line taken out
    for None."""
    lines = text.split("\n")
    for k, v in colours.items():
        if not re.fullmatch(r"[A-Za-z0-9_-]+", k) or k == "name":
            continue
        at = [i for i, line in enumerate(lines) if re.match(rf"^\s*{re.escape(k)}\s*=", line)]
        if v is None:
            lines = [line for i, line in enumerate(lines) if i not in at]
            continue
        v = str(v).lower()
        if not HEX.fullmatch(v):
            raise ValueError(f"not a colour: {k} = {v!r}")
        if at:
            # The whole value replaced, whatever it was (a colour, or a word
            # typed by hand: `accent = "blue"`), what follows it kept.
            for i in at:
                lines[i] = VALUE.sub(lambda m: f'{m.group(1)}"{v}"', lines[i], count=1)
            continue
        what = dict(ROLES).get(k)
        new = f'{k} = "{v}"'.ljust(30) + f"# {what}" if what else f'{k} = "{v}"'
        keyed = [i for i, line in enumerate(lines) if KEY.match(line)]
        if keyed:
            lines.insert(keyed[-1] + 1, new)
        else:
            while lines and lines[-1] == "":
                lines.pop()
            lines += [new, ""]
    return "\n".join(lines)


def set_colours(tid: str, mode: str, colours: dict, env: dict | None = None) -> dict:
    f = own_file(tid, mode, env)
    old = f.read_text(encoding="utf-8", errors="replace")
    new = set_keys(old, colours or {})
    if new != old:
        # In place, in one write: the page watches this file (on Omarchy)
        # and a rename would leave its watch on the old one.
        with open(f, "w", encoding="utf-8") as out:
            out.write(new)
    return {"file": str(f)}


def own_folder(tid: str, env: dict | None = None) -> Path:
    """One of your own themes' folder, as own_file checks it."""
    env = dict(os.environ) if env is None else env
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", tid or "") or tid == FOLLOW:
        raise ValueError(f"not one of your themes: {tid!r}")
    folder = _config(env) / "longhand" / "themes" / tid
    if not folder.is_dir():
        raise ValueError(f"not one of your themes: {tid!r}")
    return folder


def rename(tid: str, name: str, env: dict | None = None) -> dict:
    """The theme's `name = "…"` in each of its files, put after the
    comments at the top where a file has none; the rest as it was."""
    folder = own_folder(tid, env)
    name = _line(name)
    if not name:
        raise ValueError("a theme needs a name")
    line = f"name = {json.dumps(name, ensure_ascii=False)}"
    files = [folder / f for f in ("light.toml", "dark.toml", "colors.toml") if (folder / f).is_file()]
    if not files:
        raise ValueError(f"{tid} has no colours")
    for f in files:
        text = f.read_text(encoding="utf-8", errors="replace")
        if NAME.search(text):
            new = NAME.sub(lambda m: line, text, count=1)
        else:
            lines = text.split("\n")
            at = 0
            while at < len(lines) and lines[at].lstrip().startswith("#"):
                at += 1
            lines[at:at] = ["", line] if at > 0 else [line, ""]
            new = "\n".join(lines)
        if new != text:
            with open(f, "w", encoding="utf-8") as out:   # in place: the page watches it
                out.write(new)
    return {"id": tid, "name": name}


def delete(tid: str, env: dict | None = None) -> dict:
    """The folder moved beside your themes, to themes-deleted/ (ID, ID-2,
    …), out of the list and back by moving it again."""
    env = dict(os.environ) if env is None else env
    folder = own_folder(tid, env)
    away = _config(env) / "longhand" / "themes-deleted"
    away.mkdir(parents=True, exist_ok=True)
    to, n = away / tid, 1
    while to.exists():
        n += 1
        to = away / f"{tid}-{n}"
    folder.rename(to)
    return {"moved": str(to)}


def main(argv: list[str]) -> int:
    if argv[:1] == ["list"]:
        print(json.dumps(listing()))
        return 0
    if argv[:1] == ["make"] and len(argv) == 4:
        try:
            print(json.dumps(make(argv[1], argv[2], json.loads(argv[3]))))
        except (ValueError, OSError) as e:
            print(json.dumps({"error": str(e)}))
            return 1
        return 0
    if argv[:1] == ["rename"] and len(argv) == 3 or argv[:1] == ["delete"] and len(argv) == 2:
        try:
            print(json.dumps(rename(argv[1], argv[2]) if argv[0] == "rename" else delete(argv[1])))
        except (ValueError, OSError) as e:
            print(json.dumps({"error": str(e)}))
            return 1
        return 0
    if argv[:1] == ["set"] and len(argv) == 4:
        try:
            print(json.dumps(set_colours(argv[1], argv[2], json.loads(argv[3]))))
        except (ValueError, OSError) as e:
            print(json.dumps({"error": str(e)}))
            return 1
        return 0
    print(__doc__.strip().splitlines()[0], file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
