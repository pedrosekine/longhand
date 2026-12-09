"""Citation keys for the vault's own PDFs (2026-12-09, Pedro: "go ahead
with the two"; docs/zotero.md, "PDFs Zotero does not have").

A paper whose PDF is in the vault but in no Zotero library and no .bib had
no key, so it could not be cited. Now each is given one the way Zotero's
papers are (surname, year, the title's first word: `gero1996exploration`),
from what the paper is: its record from doi.org, by the DOI the PDF names.

Where the DOI comes from, in order:
1. The person's word: pasted into the PDF's foot ("give it its DOI"), or a
   `doi:` line in its reading note's frontmatter.
2. The PDF itself: its own details (pdfinfo's Subject, Keywords, a `doi`
   field), then its first two pages' words. A DOI found so is taken only
   when the record's title (or the DOI) is on those pages, so a reference's
   DOI is never taken for the paper's.

What was found is kept in the vault, `.longhand/papers.json`, {"version": 1,
"papers": {the PDF, vault-relative: {how, doi, csl, size, at, said}}}, so
the person's other computers cite it the same without asking again, and
the export gives citeproc its record. `how`: "given", "note", "found",
"none" (no DOI on its pages: looked again only when the file changes),
"failed" (doi.org could not be reached: looked again after an hour).

The key is pinned in the same ledger as Zotero's (`.longhand/citekeys.json`,
agent/zotero.py), to "doi:<the DOI>" so a PDF moved or renamed keeps it.
A paper Zotero or a .bib already has (the same DOI, else title and year)
is not given a second key: it is cited by that one.

Nothing is sent anywhere but the DOI, to doi.org.
"""
from __future__ import annotations

import json
import re
import subprocess
import time
from pathlib import Path

import zotero as zot

VERSION = 1
RETRY = 3600          # seconds before doi.org is asked again after it failed
DOI_IN = re.compile(r"\b(10\.\d{4,9}/[^\s\"'<>]+)", re.I)


def store_file(cfg: dict) -> Path | None:
    v = cfg.get("vault")
    return Path(str(v)).expanduser() / ".longhand" / "papers.json" if v else None


def known(cfg: dict, fresh: bool = False) -> dict[str, dict]:
    """{the PDF, vault-relative: what was found of it}. Parsed again only
    when the file changed; `fresh`: read now, for a writer holding it."""
    f = store_file(cfg)
    if not f:
        return {}
    if fresh:
        try:
            got = json.loads(f.read_text())
        except (OSError, ValueError):
            got = None
    else:
        got = zot.kept_json(f)
    papers = got.get("papers") if isinstance(got, dict) else None
    return {str(k): v for k, v in papers.items() if isinstance(v, dict)} if isinstance(papers, dict) else {}


def _keep(cfg: dict, rel: str, entry: dict) -> None:
    """One PDF's entry written, merged with what is on disk (the vault is
    shared by the person's computers)."""
    f = store_file(cfg)
    if not f:
        return
    with zot.held(f):
        papers = known(cfg, fresh=True)
        papers[rel] = entry
        try:
            zot.write_json(f, {"version": VERSION, "papers": dict(sorted(papers.items()))}, indent=1, shared=True)
        except OSError:
            pass


# ------------------------------------------------------ what it is

def _info(path: Path) -> str:
    """The PDF's own details that may name its DOI."""
    try:
        r = subprocess.run(["pdfinfo", str(path)], capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.SubprocessError):
        return ""
    keep = []
    for line in r.stdout.splitlines():
        k, _, v = line.partition(":")
        if k.strip().lower() in ("subject", "keywords", "doi", "title", "prism:doi", "dc:identifier"):
            keep.append(v.strip())
    return "\n".join(keep)


def dois_in(text: str) -> list[str]:
    """Every DOI the text names, in order, each once."""
    import addpaper
    out: list[str] = []
    for m in DOI_IN.finditer(text or ""):
        d = addpaper.clean_doi(m.group(1))
        if d.lower() not in [x.lower() for x in out]:
            out.append(d)
    return out


def _said(csl: dict) -> dict:
    import addpaper
    return addpaper._said(csl)


def find(path: Path) -> tuple[str, dict, str]:
    """(the DOI, its record, how) of the paper this PDF is, from the PDF
    alone; ("", {}, why) when it names none that fits."""
    import addpaper
    import getpdf
    text = getpdf.first_pages(path)
    from_info = dois_in(_info(path))
    tried = 0
    for doi in from_info + [d for d in dois_in(text) if d.lower() not in [x.lower() for x in from_info]]:
        if tried >= 3:
            break
        tried += 1
        try:
            csl = addpaper.record(doi)     # getpdf.Failed when doi.org cannot be reached
        except addpaper.Unknown:
            continue                        # a DOI no paper has (cut short on the page?): the next one
        said = _said(csl)
        fits = getpdf.matches(text, {"doi": "", "title": said["title"]})
        # Its own details naming a DOI are its word, unless the pages say
        # another paper (a scan has no words to tell by).
        if fits == "yes" or (doi in from_info and fits == "unsure"):
            return doi, csl, "found"
    if tried:
        return "", {}, "the DOIs on its first pages are other papers'"
    return "", {}, "no DOI on its first pages"


# ------------------------------------------------------ its key

def _ledger_for(pins: dict[str, str], doi: str, rel: str) -> str:
    want = {"doi:" + doi.lower()} if doi else set()
    want.add("pdf:" + rel)
    return next((c for c, i in sorted(pins.items()) if i in want), "")


_CITED: dict = {}


def _elsewhere(cfg: dict, csl: dict) -> str:
    """The key Zotero or a .bib already cites this paper by, "" when none.
    Zotero's papers and the .bibs' by what makes them one paper, made once
    for the library and the bibliographies as read (a project's list asked
    for every one of them, for each of its PDFs twice)."""
    said = _said(csl)
    same = zot.same({"doi": said["doi"], "title": said["title"], "year": said["year"], "key": "x"})
    lib, _ = zot.library(cfg)
    bibs = zot.vault_papers(cfg)
    if _CITED.get("lib") is not lib or _CITED.get("bibs") is not bibs:
        by: dict[str, str] = {}
        for it in (lib or {}).get("items", {}).values():
            if it.get("citekey"):
                by.setdefault(zot.same(it), it["citekey"])
        for ck, b in bibs.items():
            by.setdefault(zot.same({**b, "key": "bib:" + ck}), ck)
        _CITED.update(lib=lib, bibs=bibs, by=by)
    return _CITED["by"].get(same, "")


def give_key(cfg: dict, rel: str, csl: dict) -> str:
    """The paper's key: the one pinned to it before, else made and pinned."""
    said = _said(csl)
    doi = said["doi"]
    pins = zot.pinned(cfg)
    had = _ledger_for(pins, doi, rel)
    if had:
        return had
    lib, _ = zot.library(cfg)
    others = {str(it.get("citekey") or "").lower() for it in (lib or {}).get("items", {}).values()} \
        | {c.lower() for c in zot.vault_papers(cfg)}
    made = zot.made_key({"authors": said["authors"], "year": said["year"], "title": said["title"]})
    want = "doi:" + doi.lower() if doi else "pdf:" + rel
    for _ in range(5):
        taken = others | {c.lower() for c in pins}
        n = 0
        while True:
            cand = made + ("" if n == 0 else chr(ord("a") + n - 1) if n <= 26 else str(n))
            n += 1
            if cand.lower() not in taken:
                break
        # Another process may have pinned that key to another paper since
        # the ledger was read: the ledger as it is now says, and a key is
        # chosen again from it (2026-12-09 review).
        now = zot.pin(cfg, {cand: want})
        if now.get(cand, want) == want:
            return cand
        had = _ledger_for(now, doi, rel)
        if had:
            return had
        pins = now
    return cand


# ------------------------------------------------------ looking

def look(cfg: dict, rel: str, doi: str = "", how: str = "given", force: bool = False) -> dict:
    """Find what the vault's PDF `rel` is and give it its key. `doi`: the
    person's (pasted, `how` "given") or its reading note's (`how` "note");
    else the PDF is read for one. Returns `state(cfg, rel)`."""
    import addpaper
    import getpdf
    path = Path(str(cfg["vault"])).expanduser() / rel
    size = path.stat().st_size if path.is_file() else 0
    had = known(cfg).get(rel) or {}
    entry = {"size": size, "at": int(time.time())}
    try:
        if doi:
            w = addpaper.what(doi)
            if not w:
                return {**state(cfg, rel), "say": "that is not a DOI or a link to the article"}
            csl = addpaper.find(doi)
            doi = str(csl.get("DOI") or w.get("doi") or "")
        elif had.get("how") in ("given", "note") and had.get("csl") and not force:
            csl, how = had["csl"], had["how"]
            doi = str(had.get("doi") or "")
        else:
            doi, csl, why = find(path)
            how = "found" if doi else "none"
            if not doi:
                entry.update(how="none", said=why)
    except getpdf.Failed as e:
        # A reading note's DOI that came to nothing is kept as tried, so it
        # is not asked for again at every listing, only after an hour
        # (`due`; 2026-12-09 review).
        tried = {"tried": doi.lower(), "tried_at": int(time.time())} if doi and how == "note" else {}
        if doi and had.get("csl"):
            # A DOI given to put a key right that comes to nothing: the key
            # it had stays as it was, the person's own included (it was
            # "failed" from then on, looked for again in its pages).
            if tried:
                _keep(cfg, rel, {**had, **tried})
            return {**state(cfg, rel), "say": e.say}
        entry.update(how="failed", said=e.say, **tried)
        _keep(cfg, rel, {**had, **entry} if had.get("csl") else entry)
        return state(cfg, rel)
    if entry.get("how") != "none":
        entry.update(how=how, doi=doi.lower(), csl=csl, said="")
    _keep(cfg, rel, entry)
    return state(cfg, rel)


def due(cfg: dict, rel: str, note_doi: str = "") -> bool:
    """Whether the PDF is to be looked at: never yet, changed since, its
    reading note now names a DOI it was not given, or doi.org failed an
    hour ago."""
    e = known(cfg).get(rel)
    if not e:
        return True
    if note_doi and str(e.get("doi") or "").lower() != note_doi.lower() and e.get("how") != "given":
        if not (e.get("tried") == note_doi.lower() and time.time() - float(e.get("tried_at") or 0) <= RETRY):
            return True
    path = Path(str(cfg["vault"])).expanduser() / rel
    if e.get("how") in ("none", "found") and path.is_file() and path.stat().st_size != e.get("size"):
        return True
    return e.get("how") == "failed" and time.time() - float(e.get("at") or 0) > RETRY


def state(cfg: dict, rel: str) -> dict:
    """What the page shows of the PDF's key: {pdf, state, citekey, doi,
    say, label, title}. state: "keyed" (its own key), "elsewhere" (Zotero
    or a .bib cites it, by `citekey`), "none" (no DOI found), "failed"
    (doi.org could not be reached), "new" (not looked at yet)."""
    e = known(cfg).get(rel)
    out = {"pdf": rel, "state": "new", "citekey": "", "doi": "", "say": "", "label": "", "title": "", "authors": "", "year": ""}
    if not e:
        return out
    out["say"] = str(e.get("said") or "")
    csl = e.get("csl") if isinstance(e.get("csl"), dict) else None
    if not csl:
        out["state"] = "failed" if e.get("how") == "failed" else "none"
        return out
    said = _said(csl)
    out.update(doi=said["doi"], title=said["title"], authors=said["authors"], year=said["year"],
               label=f"{said['authors']} {said['year']}".strip() if said["authors"] else said["year"])
    other = _elsewhere(cfg, csl)
    if other:
        out.update(state="elsewhere", citekey=other)
    else:
        out.update(state="keyed", citekey=give_key(cfg, rel, csl))
    return out


def papers(cfg: dict) -> dict[str, dict]:
    """Every vault PDF given its own key, as names.Bibs.papers has a .bib's
    entries: {citekey: {citekey, label, authors, year, title, venue, doi,
    type, csl, pdf}}. Reads only what is kept: nothing is looked up, and a
    key is only read from the ledger, never made here."""
    pins = zot.pinned(cfg)
    vault = Path(str(cfg.get("vault") or "")).expanduser()
    out: dict[str, dict] = {}
    for rel, e in sorted(known(cfg).items(), key=lambda kv: not (vault / kv[0]).is_file()):
        csl = e.get("csl") if isinstance(e.get("csl"), dict) else None
        if not csl:
            continue
        said = _said(csl)
        ck = _ledger_for(pins, said["doi"], rel)
        if not ck or ck in out:
            continue
        out[ck] = {"citekey": ck, "label": f"{said['authors']} {said['year']}".strip() if said["authors"] else ck,
                   "authors": said["authors"], "year": said["year"], "title": said["title"], "venue": said["venue"],
                   "doi": said["doi"], "type": str(csl.get("type") or "document"), "csl": csl,
                   "pdf": rel if (vault / rel).is_file() else "", "file": rel}
    return out
