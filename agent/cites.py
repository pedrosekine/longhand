"""Citations on export (2026-12-06): a note's `[@key]` as the paper is
cited in a style, and a bibliography of the papers cited.

The key contract is the one agreed with cite-as-you-write (docs/zotero.md,
"Citation keys"): Pandoc's bracketed citations, `[@key]`, `[@key, p. 12]`,
`[see @a; @b]`, `[-@key]`, each key looked up through
`zotero.cite_index`, so a key pinned before still finds its paper. A bare
`@word` in prose is a citation only when it is a known key: `@` at a
word's start is Longhand's project call, and people write handles; any
other is written as text (`\\@`), never left for pandoc to print as
"(word?)".

What a paper is comes from Zotero itself, as CSL JSON (the data Zotero
formats its own citations from), kept by item in the state folder with
the library's version, so an export works while Zotero is closed. The
style is CSL too: the project's `- Style:` line, else `export.style`,
else APA 7th; looked for in Zotero's own styles folder first (every style
installed there works), then those Longhand ships (`agent/styles`). pandoc's
citeproc formats the citations and the list, for the PDF and for Word.
"""
from __future__ import annotations

import json
import os
import re
import tempfile
from pathlib import Path

import zotero

STYLES = Path(__file__).resolve().parent / "styles"
DEFAULT_STYLE = "apa"
# A key as Pandoc reads one: a letter, digit or _ first, then those and
# single punctuation between them (a trailing "." or ":" ends the
# sentence, not the key).
KEY = r"[^\W](?:\w|[:.#$%&\-+?<>~/](?=\w))*"
# A bracketed citation: [ ... @key ... ], not a link's [text](…) or [text][ref].
BRACKET = re.compile(r"\[([^\[\]\n]*?(?<![\w@\\])-?@" + KEY + r"[^\[\]\n]*)\](?![(\[])")
AT = re.compile(r"(?<![\w@\\])(-?)@(" + KEY + r")")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})")
# Left as written, like code: inline code, a link's address, a bare URL.
KEEP = re.compile(r"(`+)(?!`).*?(?<!`)\1(?!`)|(?<=\])\([^)\n]*\)|<?\b[a-z][a-z+.-]*://[^\s>)\]]+>?", re.I)
# A heading the section already has for its list ("# References").
REFS_HEADING = re.compile(r"^(#{1,6})[ \t]+(references|bibliography|works cited|literature|sources|"
                          r"literatur|literaturverzeichnis|quellen|quellenverzeichnis|bibliographie|"
                          r"références|referencias|bibliografia|bibliografía)[ \t]*$", re.I | re.M)
REFS_TITLE = {"de": "Literatur", "fr": "Références", "es": "Referencias", "it": "Bibliografia", "pt": "Referências"}


# ------------------------------------------------------------- the text

def _segments(body: str):
    """(is_code, text) pieces of the body: fenced blocks, inline code, a
    link's address and a bare URL are kept as written: nothing there is a
    citation."""
    fence = ""
    for line in body.split("\n"):
        m = FENCE.match(line)
        if fence:
            yield True, line
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) and not line[m.end():].strip():
                fence = ""
            yield None, "\n"
            continue
        if m:
            fence = m.group(1)
            yield True, line
            yield None, "\n"
            continue
        at = 0
        for c in KEEP.finditer(line):
            yield False, line[at:c.start()]
            yield True, c.group(0)
            at = c.end()
        yield False, line[at:]
        yield None, "\n"


def cite(body: str, index: dict[str, dict]) -> tuple[str, list[str], list[str]]:
    """(the body for pandoc, the keys cited in order, the bracketed keys
    not found). Every key is written as its paper's key now, so a paper
    cited by an old pinned key and by its new one is one entry of the
    list. A bare `@word` that is no key is escaped; an unknown key in
    brackets stays, for pandoc to print as "key?" and the sheet to name."""
    used: list[str] = []
    unknown: list[str] = []

    def key_of(k: str) -> str | None:
        it = index.get(k)
        return (it.get("citekey") or k) if it else None

    def note(k: str) -> None:
        if k not in used:
            used.append(k)

    def in_bracket(m: re.Match) -> str:
        def one(a: re.Match) -> str:
            k = key_of(a.group(2))
            if k is None:
                if a.group(2) not in unknown:
                    unknown.append(a.group(2))
                return a.group(0)
            note(k)
            return f"{a.group(1)}@{k}"
        return "[" + AT.sub(one, m.group(1)) + "]"

    def bare(a: re.Match) -> str:
        k = key_of(a.group(2))
        if k is None:
            return a.group(1) + "\\@" + a.group(2)
        note(k)
        return f"{a.group(1)}@{k}"

    out = []
    for code, text in _segments(body):
        if code is not False:
            out.append(text)
            continue
        parts, at = [], 0
        for m in BRACKET.finditer(text):
            parts.append(AT.sub(bare, text[at:m.start()]))
            parts.append(in_bracket(m))
            at = m.end()
        parts.append(AT.sub(bare, text[at:]))
        out.append("".join(parts))
    got = "".join(out)
    return (got[:-1] if got.endswith("\n") and not body.endswith("\n") else got), used, unknown


def place_list(body: str, lang: str = "") -> tuple[str, dict]:
    """Where the bibliography goes: under the section's own heading for it
    (References, Literatur…), else at the end under a new one, in the
    document's language. (the body, the metadata to add)."""
    m = None
    for m in REFS_HEADING.finditer(body):
        pass
    if m:
        return body[:m.end()] + "\n\n::: {#refs}\n:::\n" + body[m.end():], {}
    return body, {"reference-section-title": REFS_TITLE.get(lang.split("-")[0].lower(), "References")}


# ------------------------------------------------------------ the papers

def csl_file() -> Path:
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")
    return state / "longhand" / "zotero-csl.json"


def _load() -> dict:
    try:
        got = json.loads(csl_file().read_text())
        return got if isinstance(got, dict) and isinstance(got.get("items"), dict) else {"items": {}}
    except (OSError, ValueError):
        return {"items": {}}


def _save(kept: dict) -> None:
    f = csl_file()
    try:
        f.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=f.parent, prefix=".zotero-csl-")
        with os.fdopen(fd, "w") as out:
            json.dump(kept, out, ensure_ascii=False)
        os.replace(tmp, f)
    except OSError:
        pass


def _csl(v) -> dict | None:
    """An item's CSL as Zotero's local API gives it: an object, or (Zotero
    10, seen 2026-12-06) JSON text holding a one-item array."""
    if isinstance(v, str):
        try:
            v = json.loads(v)
        except ValueError:
            return None
    if isinstance(v, list):
        v = v[0] if v else None
    return v if isinstance(v, dict) else None


def _ask(cfg: dict, batch: list[str], out: dict[str, dict]) -> None:
    """Each item of `batch` with its CSL beside it (`include=csljson`).
    Zotero answers an itemKey with the items' child attachments too (a
    Google Books link under a book), so the rows are not cut to the keys'
    count: a limit of that count dropped the last item asked for."""
    got, _ = zotero.get(cfg, "items", {"itemKey": ",".join(batch), "format": "json", "include": "csljson",
                                       "limit": LIMIT})
    for it in got if isinstance(got, list) else []:
        k = str(it.get("key") or "") if isinstance(it, dict) else ""
        csl = _csl(it.get("csljson")) if k in batch else None
        if csl:
            out[k] = csl


LIMIT = 100       # the most rows Zotero's API gives for one request
BATCH = 25        # keys a request, leaving room for their attachments


def fetch(cfg: dict, keys: list[str]) -> dict[str, dict]:
    """{item key: CSL JSON} from Zotero's local API. Each item's CSL rides
    with its key (`include=csljson`), so nothing is matched by guesswork;
    one a batch left out is asked for on its own."""
    out: dict[str, dict] = {}
    for i in range(0, len(keys), BATCH):
        batch = keys[i:i + BATCH]
        _ask(cfg, batch, out)
        if not any(k in out for k in batch):
            # A Zotero that does not include CSL with the item: asked for as
            # CSL JSON itself, each matched by the key its id ends in
            # ("1/ITEMAAAA").
            got, _ = zotero.get(cfg, "items", {"itemKey": ",".join(batch), "format": "csljson", "limit": LIMIT})
            rows = got.get("items") if isinstance(got, dict) else got
            for csl in rows if isinstance(rows, list) else []:
                k = str(csl.get("id") or "").rsplit("/", 1)[-1] if isinstance(csl, dict) else ""
                if k in batch:
                    out[k] = csl
            continue
        for k in [k for k in batch if k not in out]:
            _ask(cfg, [k], out)
    return out


def plain(it: dict) -> dict:
    """A paper as Longhand's own copy of the library knows it, when Zotero
    has never been asked for its CSL (closed since): enough to cite it,
    not all Zotero would say."""
    csl = {"type": "article-journal" if it.get("venue") else "document", "title": it.get("title") or ""}
    names = re.split(r"\s+and\s+|\s+et al\.$", it.get("authors") or "")
    csl["author"] = [{"family": n.strip()} for n in names if n.strip()]
    if it.get("year"):
        csl["issued"] = {"date-parts": [[int(it["year"])]]}
    if it.get("venue"):
        csl["container-title"] = it["venue"]
    if it.get("doi"):
        csl["DOI"] = it["doi"]
    return csl


def papers(cfg: dict, lib: dict | None, state: str, used: list[str], index: dict[str, dict]) -> tuple[list[dict], list[str]]:
    """(the CSL JSON of the papers cited, each by its key; the keys cited
    from Longhand's copy because Zotero could not be asked)."""
    kept = _load()
    version = str((lib or {}).get("version") or "")
    items = kept["items"]
    # A paper of the vault's own bibliography carries its CSL (zotero.cite_index).
    want = [index[k]["key"] for k in used if k in index and not index[k].get("csl")]
    stale = [z for z in want if z not in items or (state == "on" and items[z].get("v") != version)]
    if stale and state == "on":
        try:
            for z, csl in fetch(cfg, stale).items():
                items[z] = {"v": version, "csl": csl}
            _save(kept)
        except (zotero.Closed, zotero.ApiOff, OSError, ValueError):
            pass
    out, thin = [], []
    for k in used:
        it = index.get(k)
        if not it:
            continue
        got = {"csl": it["csl"]} if isinstance(it.get("csl"), dict) else items.get(it["key"])
        csl = dict(got["csl"]) if got and isinstance(got.get("csl"), dict) else None
        if csl is None:
            csl = plain(it)
            thin.append(k)
        csl["id"] = k
        csl.pop("citation-key", None)
        out.append(csl)
    return out, thin


# ------------------------------------------------------------- the style

def style_title(path: Path) -> str:
    try:
        head = path.read_text(errors="replace")[:4000]
    except OSError:
        return path.stem
    m = re.search(r"<title>(.*?)</title>", head, re.S)
    return re.sub(r"\s+", " ", m.group(1)).strip() if m else path.stem


def style(cfg: dict, wanted: str) -> tuple[Path | None, str]:
    """(the CSL file, its title): `wanted` as a path to a .csl, else by its
    name in Zotero's styles folder, then Longhand's own. None: pandoc's
    built-in Chicago author-date, said so."""
    name = (wanted or DEFAULT_STYLE).strip()
    cands = []
    if name.lower().endswith(".csl") or "/" in name or "\\" in name:
        cands.append(Path(name).expanduser())
    else:
        stem = name if name.lower().endswith(".csl") else name + ".csl"
        cands += [zotero.data_dir(cfg) / "styles" / stem, STYLES / stem]
    for p in cands:
        if p.is_file():
            return p, style_title(p)
    return None, f"Chicago author-date (pandoc's own: no style \"{name}\" found)"


def args(refs: Path, csl: Path | None, lang: str) -> list[str]:
    """pandoc's options for the citations."""
    out = ["--citeproc", "--bibliography", str(refs)]
    if csl:
        out += ["--csl", str(csl)]
    if lang:
        out += ["-M", f"lang={lang}"]
    return out
