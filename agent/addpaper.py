"""A paper added from Longhand, by its DOI or a link to it (2026-12-08,
Pedro: "go ahead with building"; docs/zotero.md, "Adding a paper").

The person copies a DOI or an article's address and presses a key inside a
project. Longhand finds what the paper is, and adds it where the project's
papers live, Pedro's rule: into the project's Zotero collection, through
Zotero's local API (the same "Always Allow" as getting a PDF), as Zotero's
own "Add Item by Identifier" would. Its PDF is then got as any paper's of
To get (getpdf.get).

Finding what it is, in order:
1. A DOI (`10.…/…`, bare or in an address): its record from doi.org, as
   CSL JSON (content negotiation, the same for Crossref, DataCite and the
   other registries).
2. An arXiv address or id: its DOI is arXiv's own (10.48550/arXiv.<id>).
3. Any other address: the page is read for the DOI it names (the tags
   Google Scholar and Zotero read: `citation_doi`, `dc.identifier`), else
   it is added as a web page, by its title.

Nothing else is sent anywhere: the DOI to doi.org, the address to its own
site. A paper Zotero already has is never added twice: one in the project
says so, one elsewhere in the library is filed into the project's
collection too (a collection is a playlist, Pedro, 2026-12-05).
"""
from __future__ import annotations

import html
import http.client
import json
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request

import getpdf
import zotero as zot

DOI_IN = re.compile(r"\b(10\.\d{4,9}/[^\s\"'<>]+)", re.I)
ARXIV = re.compile(r"(?:arxiv\.org/(?:abs|pdf)/|^arxiv:\s*|^)(\d{4}\.\d{4,5})(?:v\d+)?(?:\.pdf)?$", re.I)
FIND_TIMEOUT = 20


class Unknown(getpdf.Failed):
    """That DOI is no paper's (doi.org answered 404): not doi.org out of reach."""


def doi_url() -> str:
    return (os.environ.get("LONGHAND_DOI_URL") or "https://doi.org").rstrip("/")


def clean_doi(s: str) -> str:
    """A DOI as it is written in a record: no trailing punctuation, no
    address around it, no `.pdf` a link put after it."""
    s = urllib.parse.unquote(s.strip())
    # An address's query or fragment is not the DOI's (`…/10.1/x?via=a#s2`,
    # 2026-12-09 review); a DOI that ends in `#` (old SICI ones) keeps it.
    s = re.sub(r"[?#].+$", "", s)
    # A closing bracket is the DOI's own when it closes one of the DOI's
    # (`10.1016/0010-0277(91)90035-I`), the sentence's when it does not.
    pair = {")": "(", "]": "[", "}": "{"}
    while s and s[-1] in ".,;:)]}>":
        if s[-1] in pair and s.count(pair[s[-1]]) >= s.count(s[-1]):
            break
        s = s[:-1]
    s = re.sub(r"(/(full|abstract|pdf|epdf|html))+$", "", s, flags=re.I)
    return re.sub(r"\.pdf$", "", s, flags=re.I)


def what(text: str) -> dict:
    """What was given: {"doi": …}, {"arxiv": …}, {"url": …}, or {} for
    nothing a paper can be found by."""
    t = text.strip().strip("<>").strip()
    if not t or len(t) > 2000 or "\n" in t:
        return {}
    m = ARXIV.search(t)
    if m and (t.lower().startswith(("arxiv", "http")) or re.fullmatch(r"\d{4}\.\d{4,5}(v\d+)?", t)):
        return {"arxiv": m.group(1)}
    m = DOI_IN.search(t)
    if m:
        return {"doi": clean_doi(m.group(1))}
    if re.match(r"https?://[^\s/]+\.[^\s/]+", t):
        return {"url": t}
    return {}


def _open(url: str, accept: str) -> tuple[bytes, str, str]:
    req = urllib.request.Request(url, headers={"User-Agent": getpdf.AGENT, "Accept": accept})
    try:
        with getpdf._WEB.open(req, timeout=FIND_TIMEOUT) as r:
            return r.read(5_000_000), r.headers.get("Content-Type", ""), r.geturl()
    except urllib.error.HTTPError as e:
        if e.code == 404 and url.startswith(doi_url() + "/"):
            raise Unknown("no paper has that DOI (doi.org does not know it)") from None
        raise getpdf.Failed(f"{urllib.parse.urlparse(url).hostname} answered {e.code}") from None
    except (urllib.error.URLError, OSError, http.client.HTTPException):
        raise getpdf.Failed(f"{urllib.parse.urlparse(url).hostname} did not answer: are you online?") from None


def record(doi: str) -> dict:
    """The paper's CSL JSON record, from doi.org."""
    body, kind, _ = _open(f"{doi_url()}/{urllib.parse.quote(doi, safe='/')}",
                          "application/vnd.citationstyles.csl+json, application/citeproc+json;q=0.9")
    try:
        got = json.loads(body.decode("utf-8"))
    except ValueError:
        raise getpdf.Failed("doi.org gave no record for it") from None
    if not isinstance(got, dict) or not (got.get("title") or got.get("DOI")):
        raise getpdf.Failed("doi.org gave no record for it")
    got.setdefault("DOI", doi)
    return slim(got)


# What Crossref sends beside the record that no citation and no Zotero item
# uses: the paper's own reference list above all (often 50 to 500 KB), which
# went on the page's command line (past Windows' 32 KB) and into the vault's
# papers.json (2026-12-09 review).
BULK = {"reference", "assertion", "link", "funder", "license", "relation", "content-domain", "indexed", "deposited",
        "resource", "score", "update-to", "update-policy", "references-count", "is-referenced-by-count", "member",
        "prefix", "source", "alternative-id", "issn-type", "isbn-type", "journal-issue", "content-created",
        "content-updated", "subject", "review", "free-to-read", "clinical-trial-number"}


def slim(csl: dict) -> dict:
    """The record without what Crossref adds beside it (BULK)."""
    return {k: v for k, v in csl.items() if k not in BULK}


def _looks_file():
    return zot.cache_file().with_name("zotero-look.json")


def remember(text: str, csl: dict) -> None:
    """The record `--look` found, kept an hour for the add that follows it,
    so the page need not hand it back on the command line."""
    f = _looks_file()
    with zot.held(f):
        try:
            d = json.loads(f.read_text())
            d = d if isinstance(d, dict) else {}
        except (OSError, ValueError):
            d = {}
        now = time.time()
        d = {k: v for k, v in d.items() if isinstance(v, dict) and now - float(v.get("at") or 0) < 3600}
        d[text.strip()] = {"at": now, "csl": csl}
        try:
            zot.write_json(f, dict(sorted(d.items(), key=lambda kv: kv[1]["at"])[-20:]))
        except OSError:
            pass


def recalled(text: str) -> dict | None:
    """The record `--look` found for `text` this past hour, else None."""
    try:
        got = json.loads(_looks_file().read_text()).get(text.strip())
    except (OSError, ValueError, AttributeError):
        return None
    if isinstance(got, dict) and isinstance(got.get("csl"), dict) and time.time() - float(got.get("at") or 0) < 3600:
        return got["csl"]
    return None


def _meta(page: str, *names: str) -> str:
    for n in names:
        m = re.search(r"<meta[^>]+(?:name|property)=[\"']" + re.escape(n) + r"[\"'][^>]*content=[\"']([^\"']+)", page, re.I) \
            or re.search(r"<meta[^>]+content=[\"']([^\"']+)[\"'][^>]*(?:name|property)=[\"']" + re.escape(n) + r"[\"']", page, re.I)
        if m:
            return html.unescape(m.group(1)).strip()
    return ""


def from_page(url: str) -> dict:
    """An address that is not a DOI: the DOI its page names, else the page
    itself as a web page's record (its title, its site)."""
    body, kind, final = _open(url, "text/html,application/xhtml+xml;q=0.9,*/*;q=0.5")
    if body[:4] == b"%PDF":
        raise getpdf.Failed("that is a PDF itself: copy the article's page or its DOI instead")
    page = body.decode("utf-8", "replace")
    for n in ("citation_doi", "dc.identifier", "DC.identifier", "prism.doi", "bepress_citation_doi"):
        m = DOI_IN.search(_meta(page, n))
        if m:
            return record(clean_doi(m.group(1)))
    m = DOI_IN.search(final)
    if m:
        return record(clean_doi(m.group(1)))
    title = _meta(page, "citation_title", "og:title", "dc.title", "DC.title")
    if not title:
        t = re.search(r"<title[^>]*>(.*?)</title>", page, re.I | re.S)
        title = html.unescape(re.sub(r"\s+", " ", t.group(1))).strip() if t else ""
    if not title:
        raise getpdf.Failed("the page says nothing of what it is: copy its DOI instead")
    site = _meta(page, "og:site_name") or (urllib.parse.urlparse(final).hostname or "")
    authors = [a for a in re.findall(r"<meta[^>]+name=[\"']citation_author[\"'][^>]*content=[\"']([^\"']+)", page, re.I)]
    date = _meta(page, "citation_publication_date", "citation_date", "article:published_time", "dc.date")
    y = re.search(r"\d{4}", date)
    return {"type": "webpage", "title": title, "URL": final, "container-title": site,
            "author": [_person(a) for a in authors], **({"issued": {"date-parts": [[int(y.group(0))]]}} if y else {})}


def _person(name: str) -> dict:
    name = html.unescape(name).strip()
    if "," in name:
        last, first = [x.strip() for x in name.split(",", 1)]
    else:
        parts = name.split()
        first, last = " ".join(parts[:-1]), parts[-1] if parts else ""
    return {"family": last, "given": first}


def find(text: str) -> dict:
    """The record of the paper `text` names (a DOI, an arXiv id, a link)."""
    w = what(text)
    if w.get("doi"):
        return record(w["doi"])
    if w.get("arxiv"):
        return record(f"10.48550/arXiv.{w['arxiv']}")
    if w.get("url"):
        return from_page(w["url"])
    raise getpdf.Failed("copy a DOI or a link to the article first, then press the key again", "nothing")


# ------------------------------------------------------ into Zotero

# CSL's types in Zotero's, and the fields each Zotero type takes (Zotero
# refuses an item with a field its type does not have).
TYPES = {"article-journal": "journalArticle", "article": "preprint", "posted-content": "preprint",
         "paper-conference": "conferencePaper", "book": "book", "chapter": "bookSection", "report": "report",
         "thesis": "thesis", "dissertation": "thesis", "dataset": "dataset", "webpage": "webpage",
         "article-magazine": "magazineArticle", "article-newspaper": "newspaperArticle", "standard": "standard"}
COMMON = {"title", "abstractNote", "date", "url", "accessDate", "language", "extra", "shortTitle"}
FIELDS = {
    "journalArticle": {"publicationTitle", "volume", "issue", "pages", "DOI", "ISSN", "journalAbbreviation"},
    "preprint": {"repository", "archiveID", "DOI"},
    "conferencePaper": {"proceedingsTitle", "conferenceName", "publisher", "place", "volume", "pages", "DOI", "ISBN"},
    "book": {"publisher", "place", "edition", "volume", "numPages", "ISBN"},
    "bookSection": {"bookTitle", "publisher", "place", "pages", "ISBN"},
    "report": {"institution", "place", "reportNumber", "pages"},
    "thesis": {"university", "place", "thesisType"},
    "dataset": {"repository", "DOI"},
    "webpage": {"websiteTitle"},
    "magazineArticle": {"publicationTitle", "volume", "issue", "pages", "ISSN"},
    "newspaperArticle": {"publicationTitle", "pages", "ISSN"},
    "standard": {"organization", "number", "publisher", "DOI"},
}
# Where CSL's container title goes, by Zotero type.
CONTAINER = {"journalArticle": "publicationTitle", "conferencePaper": "proceedingsTitle", "bookSection": "bookTitle",
             "magazineArticle": "publicationTitle", "newspaperArticle": "publicationTitle", "webpage": "websiteTitle",
             "preprint": "repository", "dataset": "repository"}
PUBLISHER = {"report": "institution", "thesis": "university", "standard": "organization"}


def _first(v) -> str:
    if isinstance(v, list):
        v = v[0] if v else ""
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", html.unescape(str(v or "")))).strip()


def _date(csl: dict) -> str:
    for k in ("issued", "published-print", "published-online", "created"):
        parts = ((csl.get(k) or {}).get("date-parts") or [[]])[0] if isinstance(csl.get(k), dict) else []
        parts = [p for p in parts if p not in (None, "")]
        if parts:
            return "-".join(f"{int(p):02d}" if i else str(int(p)) for i, p in enumerate(parts[:3]))
    return ""


def zotero_item(csl: dict, collection: str) -> dict:
    """The record as a new Zotero item, filed in `collection`."""
    kind = TYPES.get(str(csl.get("type") or ""), "journalArticle" if csl.get("container-title") else "document")
    allowed = COMMON | FIELDS.get(kind, set())
    # Crossref gives the event as {name, location, start, end}; CSL 1.0.2 as
    # `event-title`: its name, never the dict's text (2026-12-09 review).
    event = csl.get("event")
    event = (event.get("name") if isinstance(event, dict) else event) or csl.get("event-title")
    f = {"title": _first(csl.get("title")), "abstractNote": _first(csl.get("abstract")), "date": _date(csl),
         "url": str(csl.get("URL") or ""), "language": str(csl.get("language") or ""),
         "volume": str(csl.get("volume") or ""), "issue": str(csl.get("issue") or ""), "pages": str(csl.get("page") or ""),
         "DOI": str(csl.get("DOI") or ""), "ISSN": _first(csl.get("ISSN")), "ISBN": _first(csl.get("ISBN")),
         "publisher": _first(csl.get("publisher")), "place": _first(csl.get("publisher-place")),
         "journalAbbreviation": _first(csl.get("container-title-short")), "conferenceName": _first(event),
         "edition": str(csl.get("edition") or ""), "number": str(csl.get("number") or ""), "reportNumber": str(csl.get("number") or "")}
    if CONTAINER.get(kind):
        f[CONTAINER[kind]] = _first(csl.get("container-title"))
    if PUBLISHER.get(kind):
        f[PUBLISHER[kind]] = _first(csl.get("publisher"))
    if kind == "preprint" and str(csl.get("DOI") or "").lower().startswith("10.48550/arxiv."):
        f["repository"], f["archiveID"] = "arXiv", "arXiv:" + re.sub(r"(?i)^10\.48550/arxiv\.", "", str(csl["DOI"]))
    if kind == "webpage":
        f["accessDate"] = time.strftime("%Y-%m-%d")
    extra = []
    if f["DOI"] and "DOI" not in allowed:                 # Zotero's own way for a type with no DOI field
        extra.append(f"DOI: {f['DOI']}")
    item = {"itemType": kind, **{k: v for k, v in f.items() if k in allowed and v}}
    if extra:
        item["extra"] = "\n".join(extra)
    creators = []
    for role, kind_ in (("author", "author"), ("editor", "editor")):
        for a in csl.get(role) or []:
            if a.get("family"):
                creators.append({"creatorType": kind_, "firstName": str(a.get("given") or ""), "lastName": str(a["family"])})
            elif a.get("literal") or a.get("name"):
                creators.append({"creatorType": kind_, "name": str(a.get("literal") or a.get("name"))})
    item.update(creators=creators, collections=[collection] if collection else [], tags=[], relations={})
    return item


def _version(cfg: dict, key: str) -> tuple[int, list]:
    try:
        got, _ = zot.get(cfg, f"items/{key}")
    except zot.Closed:
        raise getpdf.Failed("Zotero is not open: open it and press the key again") from None
    except (zot.ApiOff, urllib.error.HTTPError, ValueError):
        raise getpdf.Failed("Zotero did not say what it holds of it: try again in a moment") from None
    d = got if isinstance(got, dict) else {}
    return int(d.get("version") or (d.get("data") or {}).get("version") or 0), list((d.get("data") or {}).get("collections") or [])


# ------------------------------------------------------ just added

WEEK = 7 * 86400


def _added_file():
    return zot.cache_file().with_name("zotero-added.json")


def added(tag: str, now: float | None = None) -> dict[str, dict]:
    """The papers added to project `tag` with Alt+N this past week, by
    Zotero item: {at, how ("added": new in Zotero, "filed": Zotero had it)}."""
    now = time.time() if now is None else now
    try:
        rows = json.loads(_added_file().read_text()).get(tag.lower(), [])
    except (OSError, ValueError, AttributeError):
        return {}
    return {str(r["item"]): {"at": float(r["at"]), "how": str(r.get("how") or "added")}
            for r in rows if isinstance(r, dict) and r.get("item") and now - float(r.get("at") or 0) < WEEK}


def _note_added(tag: str, item: str, how: str) -> None:
    f = _added_file()
    with zot.held(f):
        try:
            d = json.loads(f.read_text())
            d = d if isinstance(d, dict) else {}
        except (OSError, ValueError):
            d = {}
        now = time.time()
        rows = [r for r in d.get(tag.lower(), []) if isinstance(r, dict) and r.get("item") != item and now - float(r.get("at") or 0) < WEEK]
        d[tag.lower()] = rows + [{"item": item, "at": now, "how": how}]
        try:
            zot.write_json(f, d)
        except OSError:
            pass


def _said(csl: dict) -> dict:
    """What the sheet shows of a found record."""
    kind = TYPES.get(str(csl.get("type") or ""), "journalArticle" if csl.get("container-title") else "document")
    people = [{"creatorType": "author", "lastName": str(a.get("family") or a.get("literal") or a.get("name") or "")}
              for a in csl.get("author") or []]
    return {"title": _first(csl.get("title")), "authors": zot.creators_label(people), "year": _date(csl)[:4],
            "venue": _first(csl.get("container-title")) or _first(csl.get("publisher")), "kind": kind,
            "doi": str(csl.get("DOI") or "").lower(), "url": str(csl.get("URL") or "")}


def _open_lib(cfg: dict, tag: str) -> tuple[dict, list[str], str]:
    """(Zotero's library, the project's collections, the one a new paper goes in)."""
    import projects as projlib
    zot.forget()
    lib, state = zot.library(cfg)
    if not lib:
        raise getpdf.Failed("Zotero is not open: open it and press the key again" if state != "on" else "Zotero did not answer")
    name, ptext = _project(cfg, tag)
    keys = zot.linked(lib, projlib.zotero_of(ptext), name, tag)
    if not keys:
        raise getpdf.Failed(f"#{tag} has no Zotero collection: add a line `- Zotero: <collection>` to its project file", "failed")
    return lib, keys, keys[0]


def _match(lib: dict, keys: list[str], csl: dict) -> tuple[dict | None, bool]:
    """(Zotero's item for this paper or None, whether the project has it)."""
    same = zot.same({"doi": str(csl.get("DOI") or "").lower(), "title": _first(csl.get("title")),
                     "year": _date(csl)[:4], "key": ""})
    want = zot.under(lib, keys)
    hit = None
    for it in lib["items"].values():
        if zot.same(it) == same:
            if want.intersection(it["collections"]):
                return it, True
            hit = hit or it
    return hit, False


def look(cfg: dict, text: str, tag: str) -> dict:
    """What Alt+N would do, writing nothing: {state, found, collection,
    item, where, csl}. state: "new" (a new Zotero item, in the project),
    "elsewhere" (Zotero has it: it gets filed in the project too),
    "there" (the project has it)."""
    lib, keys, coll = _open_lib(cfg, tag)
    getpdf.progress("look")
    csl = find(text)
    remember(text, csl)
    it, here = _match(lib, keys, csl)
    out = {"found": _said(csl), "collection": zot.coll_path(lib, coll), "csl": csl, "item": "", "where": [],
           "citekey": ""}
    if it:
        out.update(item=it["key"], label=it.get("label", ""), citekey=it.get("citekey", ""),
                   where=[zot.coll_path(lib, c) for c in it["collections"] if c in lib["collections"]],
                   # A PDF Zotero has (here, or on another computer, which
                   # it downloads): not one whose file it lost, which is got.
                   pdf=zot.where(lib, it)["state"] in ("here", "elsewhere"))
    out["state"] = "there" if here else "elsewhere" if it else "new"
    return out


def add(cfg: dict, text: str, tag: str, csl: dict | None = None) -> dict:
    """Adds the paper `text` names (the record `csl`, else the one `look`
    found for it this past hour, else looked up) to the project `tag`'s Zotero collection: {state, say, item, title,
    label}. state: "added", "filed" (Zotero had it elsewhere: now in the
    project too), "there" (the project has it), "nothing" (nothing to find
    it by), "failed", "refused"."""
    lib, keys, coll = _open_lib(cfg, tag)
    getpdf.progress("look")
    csl = slim(csl) if csl else recalled(text) or find(text)
    doi = str(csl.get("DOI") or "").lower()
    it, here = _match(lib, keys, csl)
    if it:
        said = {"item": it["key"], "title": it["title"], "label": it.get("label", ""), "doi": doi,
                "collection": zot.coll_path(lib, coll)}
        if here:
            return {"state": "there", "say": "the project has it already", **said}
        with getpdf._ZOTERO:
            sid = getpdf.server_id(cfg)
            key = getpdf.authorize(cfg, sid)
            getpdf.progress("add")
            version, colls = _version(cfg, it["key"])
            code, _, _ = getpdf._write(cfg, sid, key, "PATCH", f"items/{it['key']}",
                                       json.dumps({"collections": sorted(set(colls) | {coll})}).encode(),
                                       {"Content-Type": "application/json", "If-Unmodified-Since-Version": str(version)})
        if code == 401:
            getpdf.forget_key()
            raise getpdf.Failed("Zotero no longer lets Longhand in: press the key to be asked again")
        if code >= 300:
            raise getpdf.Failed(f"Zotero had it already, and did not file it in the project ({code}): Alt+O shows it there")
        zot.forget()
        _note_added(tag, it["key"], "filed")
        return {"state": "filed", "say": "Zotero had it already: now in the project too", **said}
    item = zotero_item(csl, coll)
    with getpdf._ZOTERO:
        sid = getpdf.server_id(cfg)
        key = getpdf.authorize(cfg, sid)
        getpdf.progress("add")
        code, body, _ = getpdf._write(cfg, sid, key, "POST", "items", json.dumps([item]).encode(), {"Content-Type": "application/json"})
    if code == 401:
        getpdf.forget_key()
        raise getpdf.Failed("Zotero no longer lets Longhand in: press the key to be asked again")
    got = getpdf.answer_json(body) if code < 300 else {}
    new = str((got.get("success") or {}).get("0") or "")
    if not new:
        failed = ((got.get("failed") or {}).get("0") or {}).get("message", "") if isinstance(got, dict) else ""
        raise getpdf.Failed(f"Zotero did not take it ({code}{': ' + failed if failed else ''})")
    zot.forget()
    _note_added(tag, new, "added")
    who = item["creators"][0].get("lastName") or item["creators"][0].get("name") if item["creators"] else ""
    return {"state": "added", "say": "added to Zotero, in the project", "item": new, "title": item.get("title", ""),
            "label": f"{who} {item.get('date', '')[:4]}".strip(), "doi": doi, "collection": zot.coll_path(lib, coll)}


def _project(cfg: dict, tag: str) -> tuple[str, str]:
    """(its name, its file's text)."""
    import projects as projlib
    from pathlib import Path
    folder = Path(cfg["vault"]) / str(cfg.get("agentDir") or "agents/longhand") / "knowledge" / "projects"
    for f in projlib.files(folder):
        try:
            text = f.read_text()
        except OSError:
            continue
        if projlib.tag_of(text, f.stem).lower() == tag.lower():
            return projlib.name_of(text, f.stem), text
    raise getpdf.Failed(f"no project goes by #{tag}")
