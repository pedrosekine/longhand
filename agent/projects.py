"""A project's file: how one is made, and what in it stays the person's
(2026-10-22).

A project is one file in the agent's knowledge/projects/ — the tag from a
`Tag: #x` line (else the file name), the name from its H1. Until now only
the agent or the person's own editor made one; now the page does, when the
person asks (a new `#tag` in the note, or the sidebar's "new project"), and
the agent may only propose one. Once a project exists the agent may add to
its file, but never rename it or change its tag: the name and the tag are
what the sidebar, `@` and every heading in the notes go by.
"""
from __future__ import annotations

import re
from pathlib import Path

TAG = re.compile(r"[\w/-]{1,40}")
TAG_LINE = re.compile(r"Tag:\s*`?#([\w/-]+)")
# `[ \t]`, never `\s`: that matched the blank line before it too, and each
# rewrite put the line back with one more (2026-12-09 review).
DOCS_LINE = re.compile(r"^[ \t]*-?[ \t]*Docs:.*$", re.M)     # its documents' folder (documents.py), the person's
# Put away (2026-12-06, docs/explorations/archive): `- Archived: 2026-12-06`.
# The person's line, as Tag: and Docs: are: the page writes it when they
# archive a project and takes it out when they bring it back; the agent
# can neither add it nor take it out (keep_identity).
# Only a line that says nothing else: "- Archived: the old chapter 2" in a
# project's notes is a note, not the project archived.
ARCHIVED_LINE = re.compile(r"^[ \t]*-?[ \t]*Archived:[ \t]*(\d{4}-\d{2}-\d{2})?[ \t]*$", re.M)
# The Zotero collections its papers come from (agent/zotero.py), the
# person's too: `- Zotero: Adaptable Design; Thesis / Methods`.
ZOTERO_LINE = re.compile(r"^[ \t]*-?[ \t]*Zotero:[ \t]*(.*?)[ \t]*$", re.M)
# The citation style its papers are written in (agent/cites.py), the
# person's line too: `- Style: apa` (a style's name, as Zotero's styles
# folder has it, or a path to a .csl file).
STYLE_LINE = re.compile(r"^[ \t]*-?[ \t]*Style:[ \t]*(\S.*?)[ \t]*$", re.M)
NAME_MAX = 80


def clean_tag(tag: str) -> str:
    """The tag as written, without its `#`; "" when it cannot be one."""
    t = str(tag or "").strip().lstrip("#")
    return t if TAG.fullmatch(t) else ""


def clean_name(name: str) -> str:
    return re.sub(r"\s+", " ", str(name or "")).strip()[:NAME_MAX]


def file_name(tag: str) -> str:
    """The file a new project is written to: its tag, in the characters a
    knowledge file may have (a `/` or a letter outside ASCII becomes `-`)."""
    return re.sub(r"[^A-Za-z0-9._-]", "-", tag)[:64] + ".md"


def stub(name: str, tag: str) -> str:
    return f"# {name}\n\n- Tag: `#{tag}`\n"


def files(folder: Path) -> list[Path]:
    """The project files of a folder. A copy the sync set aside
    (`name.sync-conflict-….md`) is not one: it stood as a second project
    of the same name, on the dashboard and in what the agent reads
    (2026-12-02)."""
    return [f for f in sorted(folder.glob("*.md")) if ".sync-conflict-" not in f.name] if folder.is_dir() else []


def read(folder: Path) -> list[dict]:
    """Every project file: its file, name, tag, and the day it was
    archived ("" while it is current)."""
    out = []
    for f in files(folder):
        try:
            text = f.read_text()
        except OSError:
            continue
        out.append({"file": f.name, "name": name_of(text, f.stem), "tag": tag_of(text, f.stem),
                    "archived": archived_of(text), "zotero": zotero_of(text), "style": style_of(text)})
    return out


def archived_of(text: str) -> str:
    """The day an archived project was put away (YYYY-MM-DD as written);
    "yes" for an `Archived:` line with no day on it (written by hand); ""
    for a current project."""
    m = ARCHIVED_LINE.search(text)
    return "" if not m else (m.group(1) or "yes")


def set_archived(text: str, day: str) -> str:
    """The file's text archived on `day` (YYYY-MM-DD), or brought back
    when `day` is "". Only the one line changes: put after the Tag:, Docs:
    and other `- Key:` lines under the name, so it reads with them."""
    lines = [l for l in text.split("\n") if not ARCHIVED_LINE.fullmatch(l)]
    if not day:
        return "\n".join(lines)
    at = next((i for i, l in enumerate(lines) if TAG_LINE.search(l)), -1)
    if at < 0:
        at = next((i for i, l in enumerate(lines) if l.startswith("# ")), -1)
        if at < 0:
            lines[0:0] = [f"- Archived: {day}", ""]
            return "\n".join(lines)
        lines[at + 1:at + 1] = ["", f"- Archived: {day}"]
        return "\n".join(lines)
    # Past the run of `- Key: value` lines the tag's line starts.
    end = at + 1
    while end < len(lines) and re.match(r"^\s*-\s*[A-Z][\w ]{0,30}:", lines[end]):
        end += 1
    lines[end:end] = [f"- Archived: {day}"]
    return "\n".join(lines)


def zotero_of(text: str) -> list[str]:
    """The collections named on its `Zotero:` line, [] when it has none."""
    m = ZOTERO_LINE.search(text or "")
    return [c.strip().strip("`").strip() for c in m.group(1).split(";") if c.strip().strip("`").strip()] if m else []


def style_of(text: str) -> str:
    """The citation style named on its `Style:` line, "" when it has none."""
    m = STYLE_LINE.search(text or "")
    return m.group(1).strip().strip("`").strip() if m else ""


def name_of(text: str, stem: str) -> str:
    return next((l[2:].strip() for l in text.splitlines() if l.startswith("# ")), stem)


def tag_of(text: str, stem: str) -> str:
    m = TAG_LINE.search(text)
    return m.group(1) if m else stem


def taken(folder: Path, tag: str) -> bool:
    """Whether a project already goes by this tag, or its file exists."""
    low = tag.lower()
    return (folder / file_name(tag)).exists() or any(p["tag"].lower() == low for p in read(folder))


def keep_identity(old: str, new: str, stem: str) -> str:
    """The agent's rewrite of a project file, with the file's name (its H1)
    and its tag as they were: whatever else it changes, the project is not
    renamed or re-tagged behind the person."""
    name, tag = name_of(old, stem), tag_of(old, stem)
    lines = new.split("\n")
    h1 = next((i for i, l in enumerate(lines) if l.startswith("# ")), -1)
    if h1 >= 0:
        lines[h1] = "# " + name
    else:
        lines = ["# " + name, ""] + lines
        h1 = 0
    had_line = TAG_LINE.search(old) is not None
    at = next((i for i, l in enumerate(lines) if TAG_LINE.search(l)), -1)
    if at >= 0:
        # The line may say more than the tag (a course code, the term); only
        # the tag itself is put back.
        lines[at] = TAG_LINE.sub(lambda m: m.group(0)[:m.start(1) - m.start(0)] + tag, lines[at], count=1)
    elif had_line:
        lines[h1 + 1:h1 + 1] = ["", f"- Tag: `#{tag}`"]
    # Where its documents are filed is the person's line too, and so are
    # the Zotero collections its papers come from and their citation style:
    # as they were, and none the file did not have (2026-12-09: a rewrite
    # could add a Docs: line, and the documents were filed there).
    for kept in (ZOTERO_LINE, STYLE_LINE, DOCS_LINE):
        m = kept.search(old)
        lines = [l for l in lines if not kept.fullmatch(l)]
        if m:
            at = next((i for i, l in enumerate(lines) if TAG_LINE.search(l)), h1)
            lines[at + 1:at + 1] = [m.group(0)]
    # And whether it is archived: as it was, whatever the rewrite says,
    # under the person's other lines.
    lines = [l for l in lines if not ARCHIVED_LINE.fullmatch(l)]
    was = ARCHIVED_LINE.search(old)
    if was:
        keys = [i for i, l in enumerate(lines) if DOCS_LINE.fullmatch(l) or ZOTERO_LINE.fullmatch(l) or STYLE_LINE.fullmatch(l)]
        at = keys[-1] if keys else next((i for i, l in enumerate(lines) if TAG_LINE.search(l)), h1)
        lines[at + 1:at + 1] = [was.group(0)]
    return "\n".join(lines)
