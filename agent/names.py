"""The names a paper and a note are shown by (2026-11-19, the student, at
the `@` list: "can we have the meaningful names instead of the file names
in there?", and the same name everywhere one is shown).

A paper named by its BibTeX key (`moser2023individual.pdf`, as the thesis
keeps them) is shown as its bibliography has it: "Moser et al. 2023", its
title beside it where there is room. The entry comes from the nearest .bib
that has the key, nearest by the folders the two share (a project's own
bibliography before another project's). Any other paper is its file's
name, which filing already makes "Surname Year Title". A note is its first
heading, a paper's reading notes "<the paper> — reading notes", else the
file's name; a private note always its file's name.

One rule for the `@` list and its chips (`conversation --files`), a
paper's header and its marks list (`longhand-read state`), the day's READ
list (`longhand-read days`), the project's papers (`longhand-read papers`)
and a quote of another paper in a chat. The files are never renamed.
"""
from __future__ import annotations

import os
import re
from pathlib import Path

from search import agent_off

SKIP = {"archive", "build"}


# A field's name, whole: `short-title` is not `title`, nor `access-date` `date`.
FIELD = re.compile(r"(?<![\w-])([A-Za-z][\w:.+-]*)\s*=\s*(?:([{\"])|(\d+))")
# Where an entry ends: the next one's `@type{` at a line's start, indented or not.
NEXT = re.compile(r"^[ \t]*@\w+\s*[{(]", re.M)


def bib_fields(body: str) -> dict:
    """An entry's fields, `name = {value}`, `name = "value"` or `name =
    2019`, braces nested as BibTeX nests them. A backslash takes the
    character after it as text: `\\{` and `\\}` are braces written, `\\\\`
    a backslash, so the `}` after it closes."""
    out, i = {}, 0
    while True:
        m = FIELD.search(body, i)
        if not m:
            return out
        if m.group(3):
            out[m.group(1).lower()] = m.group(3)
            i = m.end()
            continue
        quoted, depth, j = m.group(2) == '"', 0, m.end()
        while j < len(body):
            c = body[j]
            if c == "\\":
                j += 2
                continue
            if c == "{":
                depth += 1
            elif c == "}":
                if depth == 0:
                    break                           # the value's own closing brace
                depth -= 1
            elif c == '"' and quoted and depth == 0:
                break
            j += 1
        out[m.group(1).lower()] = body[m.end():min(j, len(body))]
        i = j + 1


def _spans(text: str, pattern: re.Pattern):
    """Each entry's head match and its fields' text, up to the next entry."""
    import bisect
    starts = [n.start() for n in NEXT.finditer(text)]
    for m in pattern.finditer(text):
        k = bisect.bisect_left(starts, m.end())
        yield m, text[m.end():starts[k] if k < len(starts) else len(text)]


# LaTeX's accents as BibTeX keeps them ({\"u}, \'{e}, {\ss}), as letters.
_ACCENT = {'"': "\u0308", "'": "\u0301", "`": "\u0300", "^": "\u0302", "~": "\u0303", "=": "\u0304",
           ".": "\u0307", "c": "\u0327", "v": "\u030c", "u": "\u0306", "H": "\u030b", "k": "\u0328"}
_LETTER = {"ss": "ß", "o": "ø", "O": "Ø", "ae": "æ", "AE": "Æ", "aa": "å", "AA": "Å", "l": "ł", "L": "Ł", "i": "ı"}


def _accents(v: str) -> str:
    import unicodedata
    v = re.sub(r"\\([\"'`^~=.])\s*\{?\s*([A-Za-z])\}?", lambda m: unicodedata.normalize("NFC", m.group(2) + _ACCENT[m.group(1)]), v)
    v = re.sub(r"\\([cvuHk])\s*\{\s*([A-Za-z])\s*\}|\\([cvuHk])\s+([A-Za-z])",
               lambda m: unicodedata.normalize("NFC", (m.group(2) or m.group(4)) + _ACCENT[m.group(1) or m.group(3)]), v)
    return re.sub(r"\\(ss|ae|AE|aa|AA|o|O|l|L|i)(?![A-Za-z])\s?", lambda m: _LETTER[m.group(1)], v)


def _plain(v: str) -> str:
    return re.sub(r"\s+", " ", re.sub(r"[{}]|\\(?=[_&%$#])", "", _accents(v))).strip()


def _surname(n: str) -> str:
    return (n.split(",")[0] if "," in n else n.split()[-1]).strip()


def split_names(raw: str) -> list[str]:
    """A name list's names, split at " and " outside braces ({Smith and
    Sons} is one), as written."""
    names, depth, cur, i = [], 0, "", 0
    while i < len(raw):
        c = raw[i]
        depth += c == "{"
        depth -= c == "}"
        m = re.match(r"\s+and\s+", raw[i:]) if depth == 0 else None
        if m:
            names.append(cur)
            cur = ""
            i += m.end()
            continue
        cur += c
        i += 1
    names.append(cur)
    return [n.strip() for n in names if n.strip() and n.strip() != "others"]


def _whole(n: str) -> bool:
    """Whether a name is one braced group, {World Health Organization}: a
    body's name, kept whole. `{\\"{O}}zkan, {Ali}` starts and ends with a
    brace and is a person."""
    if not (n.startswith("{") and n.endswith("}")):
        return False
    depth, i = 0, 0
    while i < len(n):
        c = n[i]
        if c == "\\":
            i += 2
            continue
        depth += c == "{"
        depth -= c == "}"
        if depth == 0 and i < len(n) - 1:
            return False                            # the first group closed before the end
        i += 1
    return True


def _family(n: str) -> str:
    """The name a citation shows: a body's whole name ({World Health
    Organization}), else the surname."""
    n = n.strip()
    return _plain(n) if _whole(n) else _surname(_plain(n))


def entries(text: str) -> dict:
    """A .bib's entries by key (lower case): {authors, year, title}, the
    authors as "Moser", "Moser and Resch" or "Moser et al."."""
    out = {}
    for m, body in _spans(text, re.compile(r"@\w+\s*\{\s*([^,\s]+)\s*,")):
        fields = bib_fields(body)
        names = split_names(fields.get("author", fields.get("editor", "")))
        first = _family(names[0]) if names else ""
        year = (re.search(r"\d{4}", fields.get("year", "") or fields.get("date", "")) or [""])[0]
        out.setdefault(m.group(1).lower(), {
            "authors": first + (" et al." if len(names) > 2 else f" and {_family(names[1])}" if len(names) == 2 else ""),
            "year": year, "title": _plain(fields.get("title", ""))})
    return out


def records(text: str) -> list[tuple[str, str, dict]]:
    """A .bib's entries whole: (key as written, type lower case, fields).
    @string, @comment and @preamble are not entries."""
    out = []
    for m, body in _spans(text, re.compile(r"@(\w+)\s*\{\s*([^,\s]+)\s*,")):
        kind = m.group(1).lower()
        if kind in ("string", "comment", "preamble"):
            continue
        out.append((m.group(2), kind, bib_fields(body)))
    return out


CSL_TYPE = {"article": "article-journal", "inproceedings": "paper-conference", "conference": "paper-conference",
            "proceedings": "book", "book": "book", "inbook": "chapter", "incollection": "chapter",
            "phdthesis": "thesis", "mastersthesis": "thesis", "thesis": "thesis", "techreport": "report",
            "report": "report", "online": "webpage", "electronic": "webpage", "misc": "document",
            "unpublished": "manuscript", "manual": "report", "dataset": "dataset", "software": "software"}


def _person(n: str) -> dict:
    n = n.strip()
    if _whole(n):
        return {"literal": _plain(n)}            # {World Health Organization}
    n = _plain(n)
    if "," in n:
        parts = [x.strip() for x in n.split(",")]
        return {"family": parts[0], "given": parts[-1]} if len(parts) > 1 and parts[-1] else {"family": parts[0]}
    w = n.split()
    return {"family": w[-1], "given": " ".join(w[:-1])} if len(w) > 1 else {"family": n}


def csl(kind: str, fields: dict) -> dict:
    """A bibliography's entry as CSL JSON, what pandoc's citeproc reads:
    enough to cite it in any style (the id is the caller's)."""
    out: dict = {"type": CSL_TYPE.get(kind, "document"), "title": _plain(fields.get("title", ""))}
    for role in ("author", "editor"):
        names = split_names(fields.get(role, ""))
        if names:
            out[role] = [_person(n) for n in names]
    date = re.findall(r"\d+", fields.get("date", "")) or re.findall(r"\d{4}", fields.get("year", ""))
    if date:
        out["issued"] = {"date-parts": [[int(x) for x in date[:3]]]}
    for f, k in (("journal", "container-title"), ("journaltitle", "container-title"), ("booktitle", "container-title"),
                 ("volume", "volume"), ("number", "issue"), ("issue", "issue"), ("publisher", "publisher"),
                 ("school", "publisher"), ("institution", "publisher"), ("address", "publisher-place"),
                 ("doi", "DOI"), ("url", "URL"), ("isbn", "ISBN"), ("edition", "edition")):
        if fields.get(f) and k not in out:
            out[k] = _plain(fields[f])
    if fields.get("pages"):
        out["page"] = _plain(fields["pages"]).replace("--", "–")
    if kind in ("phdthesis", "mastersthesis"):
        out["genre"] = "PhD thesis" if kind == "phdthesis" else "Master's thesis"
    return out


def label(c: dict) -> str:
    """ "Moser et al. 2023" for a bibliography's entry; "" without authors."""
    return f"{c['authors']} {c.get('year', '')}".strip() if c and c.get("authors") else ""


class Bibs:
    """The vault's bibliographies, read once: every .bib outside hidden,
    `_`, archive and build folders."""

    def __init__(self, vault: Path, under: str = ""):
        self.vault = Path(vault)
        self.books: list[tuple[tuple, dict]] = []    # (its folder's parts, vault-relative; its entries)
        self.whole: list[tuple[str, list]] = []      # (the .bib, vault-relative; its entries whole)
        self.pdfs: dict[str, list[str]] = {}         # a PDF's stem, lower case: where such PDFs are
        top = self.vault / under if under else self.vault
        for d, dirs, files in os.walk(top) if top.is_dir() else []:
            dirs[:] = sorted(x for x in dirs if not x.startswith((".", "_")) and x not in SKIP)
            for f in sorted(files):
                if not f.endswith(".bib"):
                    continue
                try:
                    text = (Path(d) / f).read_text(errors="replace")
                except OSError:
                    continue
                self.books.append((Path(d).relative_to(self.vault).parts, entries(text)))
                self.whole.append(((Path(d) / f).relative_to(self.vault).as_posix(), records(text)))
            for f in files:
                if f.lower().endswith(".pdf"):
                    rel = (Path(d) / f).relative_to(self.vault).as_posix()
                    self.pdfs.setdefault(Path(f).stem.lower(), []).append(rel)

    def papers(self) -> dict[str, dict]:
        """Every entry of every bibliography as a paper that can be cited
        (2026-12-06: the thesis's own references.bib, its PDFs named by
        key, cited with no Zotero): {key as written: {citekey, label,
        authors, year, title, venue, doi, type, csl, bib, pdf}}. A key in
        two bibliographies is the first one's. `pdf`: the vault's PDF named
        by the key, the one nearest the bibliography; "" when none is."""
        out: dict[str, dict] = {}
        for rel, recs in self.whole:
            at = Path(rel).parent.parts
            for key, kind, fields in recs:
                if key in out:
                    continue
                c = csl(kind, fields)
                short = entries(f"@{kind}{{{key},\n" + "".join(f"{k} = {{{v}}},\n" for k, v in fields.items()) + "}\n")
                e = next(iter(short.values()), {})
                pdf = ""
                best = -1
                for p in self.pdfs.get(key.lower(), []):
                    pp = Path(p).parent.parts
                    n = 0
                    while n < min(len(pp), len(at)) and pp[n] == at[n]:
                        n += 1
                    if n > best:
                        pdf, best = p, n
                out[key] = {"citekey": key, "label": label(e) or key, "authors": e.get("authors", ""),
                            "year": e.get("year", ""), "title": e.get("title", ""),
                            "venue": c.get("container-title", ""), "doi": str(c.get("DOI", "")).lower(),
                            "type": c["type"], "csl": c, "bib": rel, "pdf": pdf}
        return out

    def cite(self, rel: str, near: str = "") -> dict:
        """A paper's entry, by its file's stem: from the .bib nearest to
        `near` (a project's folder), else to the paper itself."""
        key = Path(rel).stem.lower()
        at = Path(near or str(Path(rel).parent)).parts
        best, score = {}, -1
        for parts, got in self.books:
            if key not in got:
                continue
            n = 0
            while n < min(len(parts), len(at)) and parts[n] == at[n]:
                n += 1
            if n > score:
                best, score = got[key], n
        return best

    def paper(self, rel: str, near: str = "") -> tuple[str, str]:
        """(its name, its title): ("Moser et al. 2023", "An Individual-…"),
        or (the file's stem, "") when no bibliography has it."""
        c = self.cite(rel, near)
        return (label(c), c.get("title", "")) if label(c) else (Path(rel).stem, "")


def heading(text: str) -> str:
    """A note's first line when it is a `# heading`, past its frontmatter:
    its words, links and emphasis taken off."""
    lines = text.split("\n")
    if lines and lines[0].strip() == "---":
        for i in range(1, len(lines)):
            if lines[i].strip() == "---":
                lines = lines[i + 1:]
                break
        else:
            return ""
    for line in lines:
        if not line.strip():
            continue
        m = re.match(r"#{1,6}\s+(.+?)\s*#*\s*$", line)
        if not m:
            return ""
        t = re.sub(r"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]", r"\1", m.group(1))
        t = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", t)
        return re.sub(r"\s+", " ", re.sub(r"[*_`]+", "", t)).strip()
    return ""


PDF_PATH = re.compile(r"^pdf-path:\s*\"?([^\"\n]+?\.pdf)\"?\s*$", re.M | re.I)


def note(text: str, rel: str, bibs: Bibs | None = None) -> str:
    """A note's name: a paper's reading notes by the paper, any other by
    its first heading, else its file's stem. A note marked private
    (`agent: false`) keeps its file's name: nothing of what it says is
    carried into the conversation's log."""
    if text.startswith("---") and agent_off(text[:600]):
        return Path(rel).stem
    m = PDF_PATH.search(text[:600]) if text.startswith("---") else None
    if m and bibs is not None:
        return bibs.paper(m.group(1).strip())[0] + " — reading notes"
    return heading(text) or Path(rel).stem
