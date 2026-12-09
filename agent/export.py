"""A note's blocks as a PDF to hand in (2026-11-04, the first diary).

The person picks the blocks; nothing here writes words of its own. A
section is chosen by a line in it — from its upmost heading down to the
next heading as high — and each block starts in or out: Longhand's agent
link, checkboxes and private blocks out, everything else in. What is kept
loses the layer's marks (tags, task dates, block ids, wikilink brackets)
and keeps its words. Two looks: minimal (a white page, black headings)
and omarchy (the current theme's colours, read when it is made: where
there is no Omarchy theme file, on macOS, Windows and other Linux desktops,
the theme picked in Settings, light or dark as the system is; its "System"
is the system's own colours and accent, as it was before themes).
pandoc and Typst make the PDF (2026-12-06, xelatex before), both fetched
pinned the first time (engines.py), only when asked; nothing stays
resident. Or a Word file (2026-12-06), pandoc alone. A section that cites papers
(`[@key]`, cites.py) has its citations set in a style and a list of
what it cites, in both. Or (2026-12-08) a .zip for Overleaf: main.tex,
every citation natbib's `\\citep`/`\\citet`, references.bib and the
pictures, which Overleaf's "Upload Project" takes on every plan and
compiles; pandoc alone again.
"""
from __future__ import annotations

import datetime as dt
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

import blocks as blocklib
import engines

LOOKS = ("minimal", "omarchy")
# The page's own faces, in its order (Page.qml's proseChoices): the PDF
# reads as the note does. Adwaita Sans first, from the page's own static
# cuts (plugin-page/fonts), so it is there on every machine: xelatex took
# no variable font's named instance, and GNOME installs Adwaita Sans as
# one. Then the faces a machine may have, the static Segoe UI on Windows.
OWN_FACE = "Adwaita Sans"
OWN_CUTS = Path(__file__).resolve().parent.parent / "plugin-page" / "fonts"
FONTS = ("Inter", "Noto Sans", "iA Writer Quattro S", "iA Writer Duo S") + (
    ("Segoe UI",) if os.name == "nt" else ("SF Pro Text", "Helvetica Neue") if sys.platform == "darwin" else ()
)
# Code's faces, in order: GNOME's own beside Adwaita Sans first, then the
# monospaced faces a machine may have. None of them: Typst's own.
MONOS = ("Adwaita Mono", "JetBrains Mono", "Cascadia Mono", "SF Mono", "Menlo", "Consolas", "Noto Sans Mono",
         "DejaVu Sans Mono")
COLORS = Path.home() / ".local" / "state" / "omarchy" / "current" / "theme" / "colors.toml"

LINK_LINE = re.compile(r"^\[\[[^\]\n]*\|agent\]\]$")
BOX = re.compile(r"^\s*[-*+] \[.\]")
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*$")
TAG = re.compile(r"(?<![\w&/#])#[A-Za-z][\w/-]*")
TASK_DATE = re.compile(r"\s*[📅⏳✅➕🛫❌]️?\s*\d{4}-\d{2}-\d{2}(?:[ T]\d{1,2}:\d{2})?")
PRIORITY = re.compile(r"\s*[⏫🔼🔽⏬🔺]️?")
BLOCK_ID = re.compile(r"\s+\^[A-Za-z0-9-]+\s*$")
EMBED = re.compile(r"!\[\[([^\]|#\n]+)(?:#[^\]|\n]*)?(?:\|([^\]\n]*))?\]\]")
WIKILINK = re.compile(r"\[\[([^\]|#\n]*)(?:#([^\]|\n]*))?(?:\|([^\]\n]*))?\]\]")
CALLOUT = re.compile(r"^(>\s*)\[!([\w-]+)\][+-]?\s*(.*)$")
WORD = re.compile(r"[^\W_][\w’'.-]*")
IMAGE_EXT = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg", ".pdf")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})")
CODE_SPAN = re.compile(r"(`+)(?!`).*?(?<!`)\1(?!`)")
# The arrows the note draws (Emph.js arrowsIn: longest first, none in code
# or a link), written as drawn: xelatex would set "-\textgreater{}".
ARROW = re.compile(r"<->|->|<-")
ARROW_GLYPH = {"<->": "↔", "->": "→", "<-": "←"}
LINK = re.compile(r"!?\[([^\]\n]*)\]\([^)\n]*\)")
# Markdown's own picture, ![words](path) or ![words](<a path>), a title
# after it or not. A path with a scheme (https://, data:) is not a file.
IMAGE = re.compile(r"!\[([^\]\n]*)\]\((?:<([^>\n]+)>|([^)\s]+))(?:\s+(?:\"[^\"\n]*\"|'[^'\n]*'))?\s*\)")
SCHEME = re.compile(r"^[a-z][a-z0-9+.-]+:", re.I)          # C:\ is a drive, not a scheme
EMPHASIS = re.compile(r"(\*\*|__|==|~~|(?<![\w*])\*(?=\S)|(?<=\S)\*(?![\w*]))")


def split(text: str) -> list[dict]:
    """The note's blocks (blocks.py, the page's twin), with a fenced code
    block kept whole as one "code" block: a `# comment` in it is no
    heading, a `- x` no item, and nothing in it is cleaned. The blocks
    around a fence are blocks.py's own, with its hashes."""
    lines = text.split("\n")
    out: list[dict] = []
    start, i, n = 0, 0, len(lines)

    def plain(a: int, b: int) -> None:
        if b <= a:
            return
        for blk in blocklib.split("\n".join(lines[a:b])):
            out.append(dict(blk, start=blk["start"] + a, end=blk["end"] + a))

    head = blocklib.split(text)
    if head and head[0]["kind"] == "frontmatter":
        out.append(head[0])
        start = i = head[0]["end"]
    while i < n:
        m = FENCE.match(lines[i])
        if not m:
            i += 1
            continue
        mark = m.group(1)
        j = i + 1
        while j < n and not re.match(r"^ {0,3}" + re.escape(mark[0]) + "{%d,}\\s*$" % len(mark), lines[j]):
            j += 1
        end = min(j + 1, n)                            # a fence never closed runs to the note's end
        plain(start, i)
        body = "\n".join(lines[i:end])
        out.append({"kind": "code", "start": i, "end": end, "text": body, "hash": blocklib.fnv1a(body), "private": False})
        start = i = end
    plain(start, n)
    return out


def level(block: dict) -> int:
    m = HEADING.match(block["text"]) if block["kind"] == "heading" else None
    return len(m.group(1)) if m else 0


def section(bl: list[dict], line: int | None) -> tuple[int, int, int | None]:
    """(first, end, title) as indices into `bl`, end exclusive: the section
    `line` is in, from its upmost heading to the next heading as high.
    `title` is that heading's index, or None. No line, or no heading above
    it: the whole note, titled by its first heading."""
    heads = [i for i, b in enumerate(bl) if level(b)]
    if line is None or not heads:
        return 0, len(bl), heads[0] if heads else None
    above = [i for i in heads if bl[i]["start"] <= line]
    if not above:
        return 0, len(bl), heads[0]
    top = min(level(bl[i]) for i in above)
    first = max(i for i in above if level(bl[i]) == top)
    end = next((i for i in heads if i > first and level(bl[i]) <= top), len(bl))
    return first, end, first


def starts_in(block: dict) -> tuple[bool, str]:
    """Whether a block is ticked when the sheet opens, and why not."""
    if block["kind"] == "frontmatter":
        return False, "the note's properties"
    if LINK_LINE.match(block["text"].strip()):
        return False, "Longhand's link to the agent"
    if block["private"]:
        return False, "private"
    if block["kind"] == "item" and BOX.match(block["text"]):
        return False, "a checkbox"
    return True, ""


def arrowed(text: str) -> str:
    """`->`, `<-`, `<->` as the note draws them, outside a link."""
    out, at = [], 0
    for m in LINK.finditer(text):
        out.append(ARROW.sub(lambda a: ARROW_GLYPH[a.group(0)], text[at:m.start()]))
        out.append(m.group(0))
        at = m.end()
    out.append(ARROW.sub(lambda a: ARROW_GLYPH[a.group(0)], text[at:]))
    return "".join(out)


def clean_line(line: str, arrows: bool = False, image=None) -> str:
    """One line without the layer's marks: tags, task dates and
    priorities, block ids, wikilink brackets (the words stay). Inline code
    is left as written: `#include`, `a[[0]]` and `![[x.png]]` are code,
    not a tag, a link or a picture. `arrows`: `->` written as the note
    draws it, →. `image`: each picture by its path (`embed`, `pictured`),
    held aside while the marks go, so a #word in a folder's name stays."""
    parts, at = [], 0
    for m in CODE_SPAN.finditer(line):
        parts.append((False, line[at:m.start()]))
        parts.append((True, m.group(0)))
        at = m.end()
    parts.append((False, line[at:]))
    out = []
    for code, text in parts:
        if not code:
            held: list[str] = []
            if image is not None:
                def hold(s: str) -> str:
                    held.append(s)
                    return f"\x00{len(held) - 1}\x00"
                text = EMBED.sub(lambda m: hold(embed(m, image)), text)
                text = IMAGE.sub(lambda m: hold(pictured(m, image)), text)
            text = TASK_DATE.sub("", text)
            text = PRIORITY.sub("", text)
            text = BLOCK_ID.sub("", text)
            text = WIKILINK.sub(lambda m: m.group(3) or (Path(m.group(1)).stem if m.group(1) else m.group(2) or ""), text)
            text = TAG.sub("", text)
            if arrows:
                text = arrowed(text)
            text = re.sub("\x00(\\d+)\x00", lambda m: held[int(m.group(1))], text)
        out.append(text)
    line = "".join(out)
    return re.sub(r"[ \t]+$", "", re.sub(r"(?<=\S)[ \t]{2,}", " ", line))


def title_of(text: str) -> str:
    m = HEADING.match(text.splitlines()[0]) if text else None
    words = clean_line(m.group(2) if m else text.splitlines()[0] if text else "")
    return re.sub(r"\s+", " ", words).strip()


def clean(block: dict, shift: int, image, arrows: bool = False) -> str:
    """A kept block as pandoc reads it: marks gone, a heading moved up by
    `shift` levels (a section titled by a ## heading keeps its ### as ##),
    a callout's title in bold (its kind when it has none: "Warning"), an
    embedded picture by its path (`image(name)`, or dropped when it is not
    found). Fenced code goes as written."""
    if block["kind"] == "code":
        return block["text"].strip("\n")
    out = []
    for line in block["text"].split("\n"):
        m = HEADING.match(line) if block["kind"] == "heading" else None
        if m:
            n = max(1, len(m.group(1)) - shift)
            line = "#" * n + " " + clean_line(m.group(2), arrows, image)
        else:
            c = CALLOUT.match(line) if block["kind"] == "callout" else None
            if c:
                said = clean_line(c.group(3), arrows, image).strip() or c.group(2).replace("-", " ").capitalize()
                line = c.group(1) + "**" + said + "**"
            else:
                line = clean_line(line, arrows, image)
        out.append(line)
    return "\n".join(out).strip("\n")


def shown(block: dict, shift: int = 0) -> str:
    """A block as the sheet lists it: the words that go, without the
    layer's marks or markdown's ("**chapter**" is "chapter", a link its
    label, a quote without its >). A checkbox keeps its box."""
    if block["kind"] == "code":
        return block["text"]
    out = []
    for line in clean(block, shift, lambda name: None, True).split("\n"):
        if block["kind"] == "heading":
            line = HEADING.sub(lambda m: m.group(2), line)
        line = re.sub(r"^>\s?", "", line)
        line = LINK.sub(lambda m: m.group(1), line)
        line = EMPHASIS.sub("", line)
        out.append(line)
    return "\n".join(out).strip()


def lost(block: dict, image) -> list[str]:
    """What a block embeds that the PDF will not have: a picture not
    found, a note (embedded notes are not drawn). Not in inline code."""
    if block["kind"] == "code":
        return []
    out = []
    text = CODE_SPAN.sub("", block["text"])
    for m in EMBED.finditer(text):
        name = m.group(1).strip()
        if not name.lower().endswith(IMAGE_EXT) or not image(name):
            out.append(name)
    for m in IMAGE.finditer(text):
        name = local(m)
        if name and not image(name):
            out.append(name)
    return out


def pictures_in(block: dict, image) -> list[str]:
    """The pictures a block draws that are found, by the names written:
    the sheet says which of them Overleaf's LaTeX cannot place (.svg…)."""
    if block["kind"] == "code":
        return []
    text = CODE_SPAN.sub("", block["text"])
    names = [m.group(1).strip() for m in EMBED.finditer(text) if m.group(1).strip().lower().endswith(IMAGE_EXT)]
    names += [n for n in (local(m) for m in IMAGE.finditer(text)) if n]
    return [n for n in names if image(n)]


def embed(m: re.Match, image) -> str:
    name = m.group(1).strip()
    if not name.lower().endswith(IMAGE_EXT):
        return ""                                     # an embedded note: not drawn in slice 1
    path = image(name)
    return f"![](<{path}>)" if path else ""


def local(m: re.Match) -> str:
    """A Markdown picture's file, as written (%20 a space); "" for an
    address (https://…, data:…)."""
    from urllib.parse import unquote
    src = (m.group(2) or m.group(3) or "").strip()
    return "" if not src or SCHEME.match(src) else unquote(src)


def pictured(m: re.Match, image) -> str:
    """A Markdown picture, `![words](a.png)`, by its path as an embed is
    (`image`: beside the note first, Obsidian's rule), so the PDF and the
    Overleaf .zip have it too; one not found keeps its words. An address
    stays as written."""
    name = local(m)
    if not name:
        return m.group(0)
    path = image(name)
    if path:
        return f"![{m.group(1)}](<{path}>)"
    return f"*{m.group(1).strip()}*" if m.group(1).strip() else ""


def assemble(kept: list[dict], shift: int, image, arrows: bool = False) -> str:
    """The body: kept blocks in the note's order. List items that were
    next to each other stay one list; anything else is a paragraph apart."""
    out, prev = [], None
    for b in kept:
        text = clean(b, shift, image, arrows)
        if not text.strip():
            prev = None
            continue
        tight = prev is not None and prev["kind"] == "item" and b["kind"] == "item" and prev["end"] == b["start"]
        out.append(("\n" if tight else "\n\n") if out else "")
        out.append(text)
        prev = b
    return "".join(out) + "\n"


def words(body: str) -> int:
    """The words of the prose, headings and fenced code left out (a
    300-word entry counts what is written under them): a link counts its
    label, not its address, and a list's mark and box are no word."""
    n, fence = 0, ""
    for l in body.splitlines():
        m = FENCE.match(l)
        if fence:
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) and not l[m.end():].strip():
                fence = ""
            continue
        if m:
            fence = m.group(1)
            continue
        if HEADING.match(l):
            continue
        l = LINK.sub(lambda x: x.group(1), l)
        l = re.sub(r"^\s*(?:[-*+]|\d+[.)])\s+(?:\[.\]\s+)?", "", l)
        n += len(WORD.findall(l))
    return n


def course_of(bl: list[dict], first: int, end: int, title: int | None, projects: list[dict]) -> str:
    """The project's name for the section: the title's tag, else the tag
    its blocks use most."""
    names = {p["tag"]: p["name"] for p in projects if p.get("tag")}
    if title is not None:
        for t in TAG.findall(bl[title]["text"]):
            if t[1:] in names:
                return names[t[1:]]
    counts: dict[str, int] = {}
    for b in bl[first:end]:
        for t in TAG.findall(b["text"]):
            if t[1:] in names:
                counts[t[1:]] = counts.get(t[1:], 0) + 1
    return names[max(counts, key=counts.get)] if counts else ""


def finder(note: Path, vault: Path, notes: Path):
    """Obsidian's rule for `![[name]]`, as the page draws pictures: beside
    the note, then the vault's attachment folder, then anywhere under the
    notes (shortest path first)."""
    cache: dict[str, Path | None] = {}
    try:
        attach = json.loads((vault / ".obsidian" / "app.json").read_text()).get("attachmentFolderPath", "")
    except (OSError, ValueError):
        attach = ""

    def find(name: str) -> Path | None:
        if name in cache:
            return cache[name]
        hit = None
        for p in (note.parent / name, vault / attach / name if attach else None, vault / name):
            if p and p.is_file():
                hit = p
                break
        if hit is None and notes.is_dir():
            base = Path(name).name.lower()
            hits = sorted((p for p in notes.rglob("*") if p.name.lower() == base and p.is_file()),
                          key=lambda p: len(str(p)))
            hit = hits[0] if hits else None
        cache[name] = hit
        return hit
    return find


def theme_colors(path: Path = COLORS) -> dict:
    try:
        raw = tomllib.loads(path.read_text())
    except (OSError, ValueError):
        return picked_colors() if path == COLORS else {}
    return {k: v.lstrip("#") for k, v in raw.items() if isinstance(v, str) and re.fullmatch(r"#?[0-9A-Fa-f]{6}", v)}


def picked_colors() -> dict:
    """The theme Settings picked, as the page is drawn in it off Omarchy
    (windows/themes.py, 2026-11-29): its light or its dark as the system is
    now. Until then macOS's and Windows' own colours stood here, and a
    Linux desktop had none (a white page)."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "longhand_themes", Path(__file__).resolve().parent.parent / "windows" / "themes.py")
    try:
        themes = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(themes)
        got = themes.colours(themes.chosen(), themes.os_dark())
    except (OSError, ImportError, AttributeError, ValueError):
        return {}
    return {k: v.lstrip("#") for k, v in got.items() if isinstance(v, str) and re.fullmatch(r"#?[0-9A-Fa-f]{6}", v)}


def look_vars(look: str, colors: dict) -> list[str]:
    """pandoc's -V for each look (export.typst draws them): minimal is a
    white page; the theme's look its ground, text, accent for headings,
    a dimmed text for quotes and its blue for links. A theme with no
    ground or text to read is the white page."""
    if look != "omarchy" or not (colors.get("background") and colors.get("foreground")):
        return []
    bg, fg = colors["background"], colors["foreground"]
    got = {"lh-bg": bg, "lh-fg": fg, "lh-accent": colors.get("accent", fg),
           "lh-dim": colors.get("light_foreground", colors.get("muted", fg)), "lh-link": colors.get("blue", colors.get("accent", fg))}
    return [a for k, v in got.items() for a in ("-V", f"{k}=#{v.lstrip('#')}")]


def _win_fonts() -> set[str]:
    """Installed font family names from the Windows Fonts registry keys."""
    if os.name != "nt":
        return set()
    import winreg
    out: set[str] = set()
    style = re.compile(r"\s+(?:Regular|Bold|Italic|Oblique|Light|Semilight|Semibold|Medium|Black|Thin|Heavy|ExtraLight|ExtraBold)$", re.I)
    for hive in (winreg.HKEY_LOCAL_MACHINE, winreg.HKEY_CURRENT_USER):
        try:
            with winreg.OpenKey(hive, r"SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts") as key:
                i = 0
                while True:
                    try:
                        name, _, _ = winreg.EnumValue(key, i)
                    except OSError:
                        break
                    i += 1
                    clean = re.sub(r"\s*\([^)]*\)\s*$", "", str(name)).strip()
                    for part in clean.split("&"):
                        base = part.strip()
                        if not base:
                            continue
                        out.add(base)
                        cur = base
                        while True:
                            nxt = style.sub("", cur).strip()
                            if nxt == cur or not nxt:
                                break
                            cur = nxt
                            out.add(cur)
        except OSError:
            pass
    return out


def _macos_fonts() -> set[str]:
    """Installed font family names on macOS via CoreText (no fc-list required)."""
    if sys.platform != "darwin":
        return set()
    import ctypes
    try:
        ct = ctypes.CDLL("/System/Library/Frameworks/CoreText.framework/CoreText")
        cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
        ct.CTFontManagerCopyAvailableFontFamilyNames.argtypes = ()
        ct.CTFontManagerCopyAvailableFontFamilyNames.restype = ctypes.c_void_p
        cf.CFArrayGetCount.argtypes = (ctypes.c_void_p,)
        cf.CFArrayGetCount.restype = ctypes.c_long
        cf.CFArrayGetValueAtIndex.argtypes = (ctypes.c_void_p, ctypes.c_long)
        cf.CFArrayGetValueAtIndex.restype = ctypes.c_void_p
        cf.CFStringGetCString.argtypes = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32)
        cf.CFStringGetCString.restype = ctypes.c_bool
        cf.CFRelease.argtypes = (ctypes.c_void_p,)
        cf.CFRelease.restype = None
        arr = ct.CTFontManagerCopyAvailableFontFamilyNames()
        if not arr:
            return set()
        out: set[str] = set()
        try:
            buf = ctypes.create_string_buffer(512)
            for i in range(cf.CFArrayGetCount(arr)):
                s = cf.CFArrayGetValueAtIndex(arr, i)
                if s and cf.CFStringGetCString(s, buf, len(buf), 0x08000100):
                    out.add(buf.value.decode("utf-8", "replace"))
        finally:
            cf.CFRelease(arr)
        return out
    except OSError:
        return set()


def installed_fonts() -> set[str]:
    """Font families installed on this machine: fc-list where available,
    falling back to CoreText on macOS or the Fonts registry on Windows."""
    try:
        have = {f.strip() for f in subprocess.run(["fc-list", ":", "family"], capture_output=True, text=True,
                                                  timeout=10).stdout.replace(",", "\n").splitlines() if f.strip()}
    except (OSError, subprocess.SubprocessError):
        have = set()
    return have or _macos_fonts() or _win_fonts()


def own_cuts() -> bool:
    return all((OWN_CUTS / f"AdwaitaSans-{c}.ttf").is_file() for c in ("Regular", "Bold", "Italic", "BoldItalic"))


def font(*wanted: str) -> str:
    """The face to set it in: the first asked for that is installed (the
    export's `font`, then the page's), else the page's own Adwaita Sans
    (from its cuts), else the page's others; "" leaves pandoc's own."""
    have = None
    for f in (w for w in wanted if w):
        have = installed_fonts() if have is None else have
        if f in have and f != OWN_FACE:
            return f
        if f == OWN_FACE and own_cuts():
            return f
    if own_cuts():
        return OWN_FACE
    have = installed_fonts() if have is None else have
    for f in FONTS:
        if f in have:
            return f
    return ""


def face_options(face: str) -> list[str]:
    """pandoc's -V for the face. The page's own Adwaita Sans is found by
    Typst in its cuts (`fonts_dir`), so its bold and italic are its own."""
    return ["-V", f"mainfont={face}"] if face else []


def code_font(*wanted: str) -> str:
    """The face code is set in: the first asked for that is installed (the
    export's `codeFont`, then the config's), else the first of MONOS
    installed; "" leaves Typst's own."""
    have = installed_fonts()
    for f in [w for w in wanted if w] + list(MONOS):
        if f in have:
            return f
    return ""


def fonts_dir(face: str) -> Path | None:
    """The folder Typst is to look in for the face, beside the system's."""
    return OWN_CUTS if face == OWN_FACE and own_cuts() else None


def file_name(title: str, ext: str = "pdf") -> str:
    name = re.sub(r"[/\\:*?\"<>|\x00-\x1f]+", " ", title).strip(" .")
    return (re.sub(r"\s+", " ", name)[:120] or "Export") + "." + ext


def place(folder: Path, title: str, ours: set[str], ext: str = "pdf") -> Path:
    """Where the file goes: its title's name, replaced when an earlier export
    made it, never over a file it did not make ("… (2)" instead)."""
    base = folder / file_name(title, ext)
    p, n = base, 1
    while p.exists() and str(p) not in ours:
        n += 1
        p = base.with_name(f"{base.stem} ({n}).{ext}")
    return p


READER = "markdown+mark-tex_math_dollars-raw_tex-raw_attribute-yaml_metadata_block-implicit_figures"
FORMATS = ("pdf", "docx", "overleaf")
EXT = {"pdf": "pdf", "docx": "docx", "overleaf": "zip"}
# What LaTeX places as a picture (pdfLaTeX, Overleaf's default compiler):
# any other is left out of main.tex, its words kept, and said.
TEX_PICTURES = (".png", ".jpg", ".jpeg", ".pdf")
# main.tex's preamble beside pandoc's: the arrows the export draws (→),
# and a few more a note holds, set as LaTeX's own signs: pdfLaTeX
# (Overleaf's default compiler) knows no such character, and Latin Modern,
# XeLaTeX's default face, has no ≈.
TEX_HEADER = r"""\usepackage{newunicodechar}
\newunicodechar{→}{\ensuremath{\rightarrow}}
\newunicodechar{←}{\ensuremath{\leftarrow}}
\newunicodechar{↔}{\ensuremath{\leftrightarrow}}
\newunicodechar{≈}{\ensuremath{\approx}}
\newunicodechar{≠}{\ensuremath{\neq}}
\newunicodechar{≤}{\ensuremath{\leq}}
\newunicodechar{≥}{\ensuremath{\geq}}
\newunicodechar{×}{\ensuremath{\times}}
\newunicodechar{·}{\textperiodcentered}
\newunicodechar{…}{\ldots}
"""
TEMPLATE = Path(__file__).resolve().parent / "export.typst"


def reader(pandoc: str) -> str:
    """READER for this pandoc: one before 3.1.12 knows no `mark` (==x==),
    and is asked without it rather than failing."""
    v = engines.pandoc_version(pandoc)
    return READER if not v or v >= engines.MARK else READER.replace("+mark", "")


def needs(fmt: str = "pdf") -> list[dict]:
    """What the first export of `fmt` will fetch (engines.missing): Word
    needs only a pandoc, which PATH's serves when it is new enough."""
    if fmt in ("docx", "overleaf") and engines.pandoc_for_word():
        return []
    got = engines.missing()
    return [m for m in got if fmt == "pdf" or m["name"] == "pandoc"]


def pictures(body: str, into: Path, only: tuple[str, ...] = (), left: list | None = None) -> str:
    """Each picture the body embeds copied beside the page Typst sets, and
    named there: Typst reads no file outside its folder, and a vault may be
    on another drive than the temporary one. `only`: the kinds that may go
    (LaTeX's); another is left out, its caption kept as text, and its name
    added to `left`. One neither can read (an address, a file gone) keeps
    its caption, and is named in `left` too. Code is left as written."""
    n = 0

    def one(m: re.Match) -> str:
        nonlocal n
        raw = m.group(2) or m.group(3)
        src = Path(raw)
        words = f"*{m.group(1).strip()}*" if m.group(1).strip() else ""
        if SCHEME.match(raw) or not src.is_file():
            if left is not None:
                left.append(raw)
            return words
        if only and src.suffix.lower() not in only:
            if left is not None:
                left.append(src.name)
            return words
        n += 1
        name = f"picture-{n}{src.suffix.lower()}"
        shutil.copyfile(src, into / name)
        return f"![{m.group(1)}](<{name}>)"
    out, fence = [], ""
    for line in body.split("\n"):
        f = FENCE.match(line)
        if fence:
            if f and f.group(1)[0] == fence[0] and len(f.group(1)) >= len(fence) and not line[f.end():].strip():
                fence = ""
        elif f:
            fence = f.group(1)
        else:
            parts, at = [], 0
            for c in CODE_SPAN.finditer(line):
                parts.append(IMAGE.sub(one, line[at:c.start()]) + c.group(0))
                at = c.end()
            line = "".join(parts) + IMAGE.sub(one, line[at:])
        out.append(line)
    return "\n".join(out)


def _run(cmd: list[str], cwd: str, what: str) -> subprocess.CompletedProcess:
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", cwd=cwd, timeout=180)
    if r.returncode != 0:
        lines = [l.strip() for l in (r.stderr or "").splitlines() if l.strip()]
        err = [l for l in lines if l.lower().startswith("error") or "Error" in l] or lines[-3:]
        raise RuntimeError(f"{what} failed: " + "; ".join(err[:3])[:400])
    return r


def render(body: str, meta: dict, look: str, colors: dict, face: str, out: Path, beside: Path,
           refs: list | None = None, cite_args=None, fmt: str = "pdf", progress=None, code: str = "") -> dict:
    """The file, in a throwaway folder, moved into place whole so the
    Downloads scan never sees half of one. A PDF: pandoc (Longhand's own,
    pinned) writes the note as Typst into export.typst, and Typst sets it;
    both are fetched the first time (engines.py, `progress(name, done,
    total)` as they come). Word: pandoc alone. `refs`: the papers cited,
    as CSL JSON, and `cite_args(refs_path)` pandoc's options for them
    (cites.args). Overleaf: a .zip of main.tex, references.bib (the same
    papers, as BibTeX) and the pictures. What could not go is returned:
    {"left": [picture names]}."""
    said: dict = {}
    if fmt == "pdf":
        try:
            pandoc = str(engines.fetch("pandoc", progress and (lambda d, t: progress("pandoc", d, t))))
            typst = str(engines.fetch("typst", progress and (lambda d, t: progress("typst", d, t))))
        except engines.Unavailable as e:
            raise RuntimeError(str(e)) from None
    else:
        pandoc = engines.pandoc_for_word()
        if not pandoc:
            try:
                pandoc = str(engines.fetch("pandoc", progress and (lambda d, t: progress("pandoc", d, t))))
            except engines.Unavailable as e:
                # No newer pandoc to be had: PATH's older one, asked without
                # what it does not know, rather than nothing.
                pandoc = engines.pandoc_on_path()
                if not pandoc:
                    raise RuntimeError(str(e)) from None
    with tempfile.TemporaryDirectory(prefix="longhand-export-") as tmp:
        t = Path(tmp)
        made = t / ("out." + EXT[fmt])
        cmd = [pandoc, "-f", reader(pandoc)]
        if refs is not None and cite_args and fmt != "overleaf":
            (t / "refs.json").write_text(json.dumps(refs, ensure_ascii=False), encoding="utf-8")
            cmd += cite_args(t / "refs.json")
        for k, v in meta.items():
            if v:
                cmd += ["-M", f"{k}={v}"]
        if fmt == "overleaf":
            _overleaf(pandoc, body, meta, t, made, refs, cite_args, said)
        elif fmt == "pdf":
            body = pictures(body, t)
            # typst-citations: the citations as citeproc set them, not
            # Typst's own #cite (its writer's default).
            cmd += ["-t", "typst-citations", "-s", "--template", str(TEMPLATE), "-o", str(t / "out.typ")]
            cmd += look_vars(look, colors) + face_options(face) + (["-V", f"monofont={code}"] if code else [])
            if look_vars(look, colors):
                # pandoc's colours for code are dark ink for a white page: on
                # the theme's ground, code is drawn in the theme's text.
                cmd += ["--syntax-highlighting=none"]
            (t / "in.md").write_text(body, encoding="utf-8")
            _run(cmd + [str(t / "in.md")], tmp, "pandoc")
            typ = [typst, "compile", "--root", str(t)]
            cuts = fonts_dir(face)
            if cuts:
                typ += ["--font-path", str(cuts)]
            _run(typ + [str(t / "out.typ"), str(made)], tmp, "Typst")
        else:
            cmd += ["-o", str(made), "--resource-path", str(beside)]   # a ![](picture.png) beside the note
            (t / "in.md").write_text(body, encoding="utf-8")
            _run(cmd + [str(t / "in.md")], tmp, "pandoc")
        if not made.is_file():
            raise RuntimeError("nothing was written")
        out.parent.mkdir(parents=True, exist_ok=True)
        part = out.with_name("." + out.name + ".part")
        shutil.copyfile(made, part)
        part.replace(out)
    return said


def _overleaf(pandoc: str, body: str, meta: dict, t: Path, made: Path, refs: list | None, cite_args,
              said: dict) -> None:
    """The .zip Overleaf's New Project → Upload Project takes: main.tex at
    its top (Overleaf compiles the file holding \\documentclass), every
    citation natbib's, references.bib from the papers' CSL, the pictures
    beside it by the names main.tex gives them. A section citing nothing
    is plain LaTeX with no .bib."""
    import zipfile
    work = t / "overleaf"
    work.mkdir()
    left: list[str] = []
    body = pictures(body, work, TEX_PICTURES, left)
    cmd = [pandoc, "-f", reader(pandoc), "-t", "latex", "-s", "-o", str(work / "main.tex"),
           "-V", "papersize=a4", "-V", "geometry=margin=2.5cm", "-V", "colorlinks=true",
           "-H", str(t / "header.tex")]
    (t / "header.tex").write_text(TEX_HEADER, encoding="utf-8")
    if refs is not None and cite_args:
        # Keys not found are cited all the same, natbib's \citep (LaTeX's
        # "?" until their entry is in references.bib), and the section's
        # heading for the list stays LaTeX's.
        from cites import bibtex                      # the papers as BibTeX, by the same pandoc
        (work / "references.bib").write_text(bibtex(pandoc, refs), encoding="utf-8")
        cmd += cite_args(work / "references.bib")
    for k, v in meta.items():
        if v:
            cmd += ["-M", f"{k}={v}"]
    (t / "in.md").write_text(body, encoding="utf-8")
    _run(cmd + [str(t / "in.md")], str(t), "pandoc")
    with zipfile.ZipFile(made, "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(work.iterdir(), key=lambda f: (f.name != "main.tex", f.name)):
            z.write(f, f.name)
    if left:
        said["left"] = left


NAME_WORD = re.compile(r"[^\W\d_]{3,}")


def name_words(text: str) -> set[str]:
    """What a name is about: its words of three letters or more, without
    tags, numbers or dates ("Reflective Research Diary 2" and "Reflective
    Research Diary - 2026.11.02 #studio" share three)."""
    return {w.lower() for w in NAME_WORD.findall(TAG.sub(" ", text))}


def candidates(sections: list[dict], title: str, due: dt.date | None, fmt: str) -> list[dict]:
    """The sections a deadline's work may be in, likeliest first: its
    course's headed sections written by its day, those whose heading
    shares the most words with its name first, then the newest; then
    those written after it (late, or given more time), the nearest its
    day first, each marked `late`. Every one stays a step away (← →): a
    heading sharing no word is never dropped, only put after."""
    want = name_words(title)
    out = []
    for sec in sections:
        if not sec.get("level"):
            continue                                   # a day's stray boxes, no heading
        try:
            day = dt.datetime.strptime(sec["date"], fmt).date()
        except ValueError:
            continue
        late = bool(due and day > due)
        out.append(dict(sec, day=day, late=late, score=len(want & name_words(sec.get("heading", "")))))
    out.sort(key=lambda c: (c["late"], -c["score"], c["day"].toordinal() if c["late"] else -c["day"].toordinal(), c["line"]))
    return out


def day_words(date: dt.date) -> str:
    return f"{date.day} {date:%B %Y}"
