"""Zotero, read where it is (2026-12-06, the first slice of working with
Zotero: docs/zotero.md).

Zotero keeps a person's library: the papers, who wrote them and when, the
collections they are filed in, the PDFs. Longhand reads it, and writes to
it only a paper's missing PDF, through Zotero's own API (agent/getpdf.py): the papers of a project's collections are on the project's
Shelf, a PDF in Zotero's storage takes marks as one in the vault does (the
marks go to a reading note in the vault, never into Zotero or the PDF), and
each paper has a citation key.

Read from Zotero's local API (Zotero 7 and later, on this computer only:
http://localhost:23119/api/, Settings → Advanced → "Allow other
applications on this computer to communicate with Zotero"). Nothing leaves
the computer; no account, no key. The library is kept in the state folder
by its version, so it is read again only when Zotero has changed it, and
the Shelf still has its papers while Zotero is closed.

A PDF in Zotero's own storage is `<data dir>/storage/<KEY>/<file>.pdf`,
the folder named by the attachment's key. Zotero renames the file when the
paper's details change, never the folder, so a paper is known by that key.

    cfg["zotero"] = {"enabled": false}     never asked
                    {"dir": "~/Zotero"}    the data folder, when not the usual
                    {"url": "http://…"}    the API, when not the usual (tests)
"""
from __future__ import annotations

import contextlib
import hashlib
import http.client
import json
import os
import re
import tempfile
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = "http://localhost:23119/api"
KEY = re.compile(r"^[A-Z0-9]{8}$")
LIMIT = 100
# The kept library's shape: one kept in another is read again.
SHAPE = 5
TIMEOUT = 4
# Words a citation key's title part skips (as Google Scholar's do).
STOP = {"a", "an", "the", "on", "of", "in", "for", "to", "and", "or", "with", "at", "by", "from", "as",
        "towards", "toward", "about", "into", "via",
        "der", "die", "das", "ein", "eine", "le", "la", "les", "un", "une", "el", "los", "las", "o", "os", "um", "uma"}


class Closed(Exception):
    """Zotero is not running (nothing answers on its port)."""


class ApiOff(Exception):
    """Zotero runs, but its local API is not allowed."""


class Missing(ApiOff):
    """404: Zotero has no such thing. An ApiOff still, as a listing a
    Zotero without the local API answers so; a single item asked for by
    its key is told apart, so the API turned off (403) is never taken for
    the item deleted (2026-12-09 review)."""


def settings(cfg: dict) -> dict:
    z = cfg.get("zotero")
    return z if isinstance(z, dict) else {}


def enabled(cfg: dict) -> bool:
    return settings(cfg).get("enabled") is not False


def base(cfg: dict) -> str:
    return str(os.environ.get("LONGHAND_ZOTERO_URL") or settings(cfg).get("url") or API).rstrip("/")


def data_dir(cfg: dict) -> Path:
    return Path(str(os.environ.get("LONGHAND_ZOTERO_DIR") or settings(cfg).get("dir") or Path.home() / "Zotero")).expanduser()


def cache_file() -> Path:
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")
    return state / "longhand" / "zotero.json"


# ------------------------------------------------------------ the ledgers
#
# The vault's ledgers (citekeys.json, papers.json, zotero-notes.json) are
# read, changed and written back by several processes at once: the page
# runs `papers`, `cites`, `state`, `pdf-keys` and `zotero-send` side by
# side, and get_all several papers in threads. The last to write won, and
# a key or a note written in between was lost (2026-12-09 review). Each is
# held by one at a time from its reading to its writing (a lock file in
# Longhand's own state folder, not the synced vault), and written whole or
# not at all.

@contextlib.contextmanager
def held(f: Path):
    """The file `f` to this one writer until the block ends."""
    lk = None
    try:
        d = cache_file().with_name("locks")
        d.mkdir(parents=True, exist_ok=True)
        lk = open(d / (hashlib.sha1(str(Path(f).absolute()).encode("utf-8")).hexdigest()[:16] + ".lock"), "a+")
        try:
            import fcntl
            fcntl.flock(lk.fileno(), fcntl.LOCK_EX)
        except ImportError:                       # Windows
            import msvcrt
            lk.seek(0)
            msvcrt.locking(lk.fileno(), msvcrt.LK_LOCK, 1)
    except OSError:
        pass                                      # no lock to be had: written as before
    try:
        yield
    finally:
        if lk:
            try:
                import msvcrt
                lk.seek(0)
                msvcrt.locking(lk.fileno(), msvcrt.LK_UNLCK, 1)
            except (ImportError, OSError):
                pass
            lk.close()


_JSON: dict = {}


def kept_json(f: Path):
    """The file's JSON, parsed again only when the file has changed (a
    project's list asked the ledgers once a PDF, 2026-12-09 review); None
    when there is none to read. Shared between callers: never changed."""
    try:
        st = f.stat()
    except OSError:
        return None
    sig = (st.st_mtime_ns, st.st_size)
    got = _JSON.get(str(f))
    if got and got[0] == sig:
        return got[1]
    try:
        data = json.loads(f.read_text())
    except (OSError, ValueError):
        return None
    _JSON[str(f)] = (sig, data)
    return data


def same_mode(tmp: str | Path, f: Path, shared: bool = True) -> None:
    """The file about to replace `f` given `f`'s permissions; a new one, a
    plain file's (rw-r--r--) when it is `shared` (a note or a ledger in the
    vault), else the owner's alone, as mkstemp made it. A vault file stayed
    the owner's alone after its first write (2026-12-09 review)."""
    try:
        mode = f.stat().st_mode & 0o777
    except OSError:
        mode = 0o644 if shared else None
    try:
        if mode is not None:
            os.chmod(tmp, mode)
    except OSError:
        pass


def write_json(f: Path, data, indent: int | None = None, shared: bool = False) -> None:
    """`data` written to `f` whole or not at all (another reader never sees
    half of it); OSError when it cannot be. `shared`: a file of the vault,
    readable as the person's other files are (same_mode)."""
    f.parent.mkdir(parents=True, exist_ok=True)
    _JSON.pop(str(f), None)                   # read anew, whatever the file system's clock
    fd, tmp = tempfile.mkstemp(dir=f.parent, prefix=f".{f.stem}-")
    same_mode(tmp, f, shared)
    try:
        with os.fdopen(fd, "w") as out:
            json.dump(data, out, ensure_ascii=False, indent=indent)
            if indent is not None:
                out.write("\n")
        os.replace(tmp, f)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


# Straight to the computer itself: a proxy set for the web is never asked
# for localhost.
_OPEN = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def get(cfg: dict, path: str, params: dict | None = None) -> tuple[object, dict]:
    """(the JSON, the headers) of one request to the local API."""
    url = f"{base(cfg)}/users/0/{path.lstrip('/')}"
    if params:
        url += "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers={"Zotero-API-Version": "3", "Accept": "application/json"})
    try:
        with _OPEN.open(req, timeout=TIMEOUT) as r:
            body = r.read()
            heads = {k.lower(): v for k, v in r.headers.items()}
    except urllib.error.HTTPError as e:
        if e.code in (403, 404) and path.startswith(("items", "collections")):
            raise (Missing if e.code == 404 else ApiOff)(f"Zotero's local API answered {e.code}") from None
        raise
    except (urllib.error.URLError, OSError, http.client.HTTPException) as e:
        raise Closed(str(e)) from None
    return (json.loads(body.decode("utf-8")) if body.strip() else None), heads


def get_all(cfg: dict, path: str, params: dict | None = None) -> tuple[list, dict]:
    """Every page of a listing, `LIMIT` at a time."""
    out, start, heads = [], 0, {}
    while True:
        got, heads = get(cfg, path, {**(params or {}), "format": "json", "limit": LIMIT, "start": start})
        got = got if isinstance(got, list) else []
        out += got
        total = int(heads.get("total-results") or 0)
        start += len(got)
        if len(got) < LIMIT or (total and start >= total):
            return out, heads


# ----------------------------------------------------------- the library

def creators_label(creators: list[dict]) -> str:
    """ "Moser", "Moser and Resch", "Moser et al." (agent/names.py's
    shape): the authors, else whoever comes first (the editors)."""
    kinds = [c.get("creatorType", "") for c in creators]
    kind = "author" if "author" in kinds else (kinds[0] if kinds else "")
    names = [str(c.get("lastName") or c.get("name") or "").strip() for c in creators if c.get("creatorType", "") == kind]
    names = [n for n in names if n]
    if not names:
        return ""
    return names[0] + (" et al." if len(names) > 2 else f" and {names[1]}" if len(names) == 2 else "")


def year_of(data: dict, meta: dict) -> str:
    m = re.search(r"\d{4}", str(meta.get("parsedDate") or "")) or re.search(r"\d{4}", str(data.get("date") or ""))
    return m.group(0) if m else ""


def ascii_word(s: str) -> str:
    s = unicodedata.normalize("NFKD", s)
    return "".join(c for c in s if c.isascii() and c.isalnum()).lower()


def given_key(data: dict) -> str:
    """The citation key Zotero holds (its own field, else a `Citation Key:`
    line in Extra, as Better BibTeX writes); "" when none."""
    k = str(data.get("citationKey") or "").strip()
    if k:
        return k
    m = re.search(r"^\s*Citation Key:\s*(\S+)\s*$", str(data.get("extra") or ""), re.M | re.I)
    return m.group(1) if m else ""


def made_key(item: dict) -> str:
    """surname + year + the title's first word that says something:
    `pahl2001can`… as Google Scholar and the thesis's .bib name them."""
    first = ascii_word(re.split(r"\s+(?:and|et al\.)", item.get("authors") or "")[0]) or "anon"
    words = [ascii_word(w) for w in re.split(r"[\s\-–—:/]+", item.get("title") or "")]
    word = next((w for w in words if w and w not in STOP), "")
    return f"{first}{item.get('year', '')}{word}"


def keys_given(items: dict, pins: dict | None = None) -> None:
    """Each item's `citekey`: Zotero's own (`given`), else the key pinned
    to it in the vault's ledger (`pinned`), else made, the same made twice
    told apart by a letter (in the order of the items' keys). A key once
    pinned is never made for another paper, so a paper added later, or a
    title fixed in Zotero, never moves a citation already written."""
    pins = pins or {}
    for it in items.values():
        it["given"] = it["given"] if "given" in it else it.get("citekey", "")
    given = {it["given"].lower() for it in items.values() if it["given"]}
    held: dict[str, str] = {}
    for ck, ik in sorted(pins.items()):
        if ik in items and ik not in held and ck.lower() not in given:
            held[ik] = ck
    taken = given | {ck.lower() for ck in pins}
    by: dict[str, list[str]] = {}
    for k in sorted(items):
        it = items[k]
        it["made"] = not it["given"]
        it["citekey"] = it["given"] or held.get(k, "")
        if not it["citekey"]:
            by.setdefault(made_key(it), []).append(k)
    for made, ks in by.items():
        n = 0
        for k in ks:
            while True:
                cand = made + ("" if n == 0 else chr(ord("a") + n - 1) if n <= 26 else str(n))
                n += 1
                if cand.lower() not in taken:
                    break
            taken.add(cand.lower())
            items[k]["citekey"] = cand


def doi_of(d: dict) -> str:
    """The item's DOI: its field, else one written in Extra or its URL."""
    for v in (d.get("DOI"), d.get("extra"), d.get("url")):
        m = re.search(r"\b(10\.\d{4,9}/[^\s\"<>]+)", str(v or ""))
        if m:
            return m.group(1).rstrip(".,;")
    return ""


def file_of(cfg: dict, att: dict, folder: Path) -> str:
    """Where an attachment's file is on this computer, "" when it has none."""
    d = att.get("data") or {}
    href = str(((att.get("links") or {}).get("enclosure") or {}).get("href") or "")
    if href.startswith("file://"):
        return urllib.request.url2pathname(urllib.parse.urlparse(href).path)
    mode = d.get("linkMode", "")
    if mode in ("imported_file", "imported_url") and d.get("filename"):
        return str(folder / "storage" / str(att.get("key") or d.get("key")) / d["filename"])
    if mode == "linked_file" and d.get("path") and not str(d["path"]).startswith("attachments:"):
        return str(d["path"])
    return ""


def is_pdf(att: dict) -> bool:
    d = att.get("data") or {}
    return d.get("contentType") == "application/pdf" or str(d.get("filename") or d.get("path") or "").lower().endswith(".pdf")


VENUE = ("publicationTitle", "proceedingsTitle", "bookTitle", "conferenceName", "websiteTitle",
         "university", "institution", "publisher")


def venue_of(d: dict) -> str:
    """Where it was published, as Zotero names it: a journal, proceedings,
    the book a chapter is in, a university for a thesis; else ""."""
    for f in VENUE:
        v = str(d.get(f) or "").strip()
        if v:
            return v
    return ""


def read_library(cfg: dict, version: str = "") -> dict:
    """The library, whole, from the local API: its collections, its items
    (papers, books…) with their PDFs, and where each PDF is."""
    folder = data_dir(cfg)
    colls, _ = get_all(cfg, "collections")
    tops, heads = get_all(cfg, "items/top")
    atts, _ = get_all(cfg, "items", {"itemType": "attachment"})
    items: dict[str, dict] = {}
    for it in tops:
        d, meta = it.get("data") or {}, it.get("meta") or {}
        if d.get("deleted") or d.get("itemType") in ("note", "annotation"):
            continue
        k = str(it.get("key") or d.get("key"))
        standalone = d.get("itemType") == "attachment"
        if standalone and not is_pdf(it):
            continue
        items[k] = {"key": k, "type": d.get("itemType", ""), "title": str(d.get("title") or "").strip(),
                    "authors": creators_label(d.get("creators") or []), "year": year_of(d, meta),
                    "doi": doi_of(d), "url": str(d.get("url") or ""), "venue": venue_of(d), "collections": list(d.get("collections") or []),
                    "given": given_key(d), "citekey": given_key(d), "pdfs": [], "pages": [], "links": []}
    pdfs: dict[str, dict] = {}
    for att in atts:
        d = att.get("data") or {}
        k = str(att.get("key") or d.get("key"))
        parent = str(d.get("parentItem") or k)
        if d.get("deleted") or parent not in items:
            continue
        path = file_of(cfg, att, folder)
        if not is_pdf(att) or not path:
            # Not a PDF to read here: a saved web page (its file and where
            # it was saved from), else a link.
            if path or d.get("linkMode") in ("imported_url", "imported_file"):
                items[parent]["pages"].append({"key": k, "path": Path(path).as_posix() if path else "",
                                               "url": str(d.get("url") or "")})
            elif d.get("url"):
                items[parent]["links"].append(str(d["url"]))
            continue
        # With `/` on every system, as the page names files (C:/Users/…).
        path = Path(path).as_posix()
        # `md5`: Zotero has the file's contents somewhere (synced), so it can
        # download it; none, and the file never left the computer that saved
        # it (2026-12-06: all 20 missing on xmg) — only its address is left.
        pdfs[k] = {"key": k, "item": parent, "path": path, "synced": bool(d.get("md5")), "url": str(d.get("url") or "")}
        items[parent]["pdfs"].append(k)
    keys_given(items)
    for it in items.values():
        it["label"] = f"{it['authors']} {it['year']}".strip() if it["authors"] else ""
    return {"shape": SHAPE, "version": version or str(heads.get("last-modified-version") or ""), "dir": str(folder),
            "collections": {str(c.get("key")): {"key": str(c.get("key")), "name": str((c.get("data") or {}).get("name") or ""),
                                                "parent": str((c.get("data") or {}).get("parentCollection") or "")}
                            for c in colls if c.get("key")},
            "items": items, "pdfs": pdfs}


def load_cache() -> dict | None:
    try:
        got = json.loads(cache_file().read_text())
        return got if isinstance(got, dict) and got.get("shape") == SHAPE else None
    except (OSError, ValueError):
        return None


def save_cache(lib: dict) -> None:
    try:
        write_json(cache_file(), lib)
    except OSError:
        pass


_LIB: dict = {}


def library(cfg: dict) -> tuple[dict | None, str]:
    """(the library, Zotero's state): "on" read from Zotero (again only
    when its version moved), "closed" or "api-off" from what was kept last,
    "off" when the person turned it off. Once a run."""
    k = (base(cfg), str(data_dir(cfg)))
    # Read once, not looked up twice: another thread's forget() between the
    # two left a KeyError (get_all).
    got = _LIB.get(k)
    if got is not None:
        return got
    if not enabled(cfg):
        _LIB[k] = got = (None, "off")
        return got
    kept = load_cache()
    if kept and kept.get("dir") != str(data_dir(cfg)):
        kept = None
    try:
        _, heads = get(cfg, "items/top", {"limit": 1, "format": "json"})
        version = str(heads.get("last-modified-version") or "")
        if kept and version and kept.get("version") == version:
            lib = kept
        else:
            lib = read_library(cfg, version)
            save_cache(lib)
        got = (lib, "on")
    except Closed:
        got = (kept, "closed")
    except ApiOff:
        got = (kept, "api-off")
    except (urllib.error.HTTPError, ValueError) as e:
        got = (kept, f"error: {e}")
    settle(cfg, got[0])
    _LIB[k] = got
    return got


# ------------------------------------------------------ citation keys
#
# A citation key, once given, is the paper's for good (2026-12-06, agreed
# with the export thread): `[@gero1996exploration]` written in a note must
# still name the same paper after Zotero gains another Gero 1996 paper, or
# its title is corrected. So every key Longhand gives is pinned in a ledger
# in the vault, `.longhand/citekeys.json`, {"version": 1, "keys": {citekey:
# Zotero item key}}: append-only, merged with what is on disk before each
# write (the vault is shared by the person's computers, which all read the
# same Zotero library), sorted so two computers' copies merge cleanly. A
# made key is never made again for another paper; a paper whose details
# changed keeps its pinned key; a key Zotero itself holds (its Citation Key
# field, or Better BibTeX's line in Extra) always wins, and the paper still
# answers to the keys pinned to it before.

LEDGER = 1


def ledger_file(cfg: dict) -> Path | None:
    v = cfg.get("vault")
    return Path(str(v)).expanduser() / ".longhand" / "citekeys.json" if v else None


def pinned(cfg: dict, fresh: bool = False) -> dict[str, str]:
    """The ledger: {citekey: Zotero item key}, {} when there is none.
    `fresh`: read from the disk now, for a writer holding it."""
    f = ledger_file(cfg)
    if not f:
        return {}
    if fresh:
        try:
            got = json.loads(f.read_text())
        except (OSError, ValueError):
            return {}
    else:
        got = kept_json(f)
    keys = got.get("keys") if isinstance(got, dict) else None
    return {str(c): str(i) for c, i in keys.items() if c and i} if isinstance(keys, dict) else {}


def pin(cfg: dict, new: dict[str, str]) -> dict[str, str]:
    """Add keys to the ledger. One already there keeps its paper (the first
    to be given it, on whichever computer). Returns the ledger as it is
    now, so a writer can tell whether its key went to another paper in
    the meantime ({} when there is no ledger)."""
    f = ledger_file(cfg)
    if not f or not new:
        return {}
    with held(f):
        keys = pinned(cfg, fresh=True)
        add = {c: i for c, i in new.items() if c not in keys}
        if not add:
            return keys
        keys.update(add)
        try:
            write_json(f, {"version": LEDGER, "keys": dict(sorted(keys.items()))}, indent=1, shared=True)
        except OSError:
            pass
        return keys


def settle(cfg: dict, lib: dict | None) -> None:
    """Give the library's papers their keys by the ledger, and pin those
    given for the first time."""
    if not lib or not ledger_file(cfg):
        return
    pins = pinned(cfg)
    keys_given(lib["items"], pins)
    pin(cfg, {it["citekey"]: k for k, it in lib["items"].items() if it.get("citekey") and it["citekey"] not in pins})


def cite_index(cfg: dict, lib: dict | None) -> dict[str, dict]:
    """{citekey: item}: every paper by its key, and by each key pinned to it
    before (so an old citation still finds its paper). The same paper
    entered twice in Zotero answers to both entries' keys. Keys are as
    Pandoc reads them: case counts."""
    out: dict[str, dict] = {}
    if lib:
        items = lib["items"]
        out = {c: items[i] for c, i in pinned(cfg).items() if i in items}
        for it in items.values():
            if it.get("citekey"):
                out[it["citekey"]] = it
    # The vault's own bibliographies (2026-12-06, a thesis's references.bib
    # and its PDFs named by key): each entry cited by its key, with no
    # Zotero. A key Zotero has is Zotero's paper; an entry that is a paper
    # Zotero has (its DOI, else its title and year) answers for that paper.
    if lib:
        papers = {same(it): it for it in lib["items"].values() if it.get("citekey")}
    for ck, b in vault_papers(cfg).items():
        if ck in out:
            continue
        z = papers.get(same({**b, "key": "bib:" + ck})) if lib else None
        out[ck] = z or {**b, "key": "bib:" + ck}
    # The vault's PDFs given a key of their own (agent/pdfkeys.py,
    # 2026-12-09): a paper Zotero or a .bib has is never one of them.
    import pdfkeys
    bibbed = {same({**b, "key": "bib:" + ck}) for ck, b in vault_papers(cfg).items()}
    for ck, p in pdfkeys.papers(cfg).items():
        if ck in out:
            continue
        s = same({**p, "key": "pdf:" + p["file"]})
        if lib and s in papers:
            out[ck] = papers[s]
        elif s not in bibbed:
            out[ck] = {**p, "key": "pdf:" + p["file"]}
    return out


_VAULT: dict = {}


def vault_papers(cfg: dict) -> dict[str, dict]:
    """The vault's bibliographies' entries (names.Bibs.papers), read once a
    run."""
    v = cfg.get("vault")
    if not v:
        return {}
    v = str(Path(str(v)).expanduser())
    got = _VAULT.get(v)
    if got is None:
        import names
        _VAULT[v] = got = names.Bibs(Path(v)).papers()
    return got


def forget() -> None:
    """The library read again on its next use (tests)."""
    _LIB.clear()
    _VAULT.clear()


# ------------------------------------------------------------- the PDFs

def storage_key(cfg: dict, path: Path | str) -> str:
    """The attachment's key when the file is in Zotero's own storage
    (`storage/<KEY>/…`); "" otherwise. Asks Zotero nothing."""
    p = Path(path)
    try:
        store = (data_dir(cfg) / "storage").resolve()
        rel = p.resolve().relative_to(store)
    except (ValueError, OSError):
        return ""
    return rel.parts[0] if len(rel.parts) == 2 and KEY.match(rel.parts[0]) else ""


def pdf_key(cfg: dict, path: Path | str) -> str:
    """The attachment's key of a PDF Zotero keeps: in its storage, or a
    file it links to where it is."""
    k = storage_key(cfg, path)
    if k:
        return k
    lib, _ = library(cfg)
    if not lib:
        return ""
    want = os.path.normcase(os.path.abspath(str(path)))
    return next((pk for pk, p in lib["pdfs"].items() if os.path.normcase(os.path.abspath(p["path"])) == want), "")


def pdf_path(cfg: dict, key: str) -> str:
    """Where the PDF with this attachment key is on this computer, "" when
    it is not: its storage folder's one PDF (whatever Zotero has renamed it
    to), else where the library says."""
    if not KEY.match(key or ""):
        return ""
    folder = data_dir(cfg) / "storage" / key
    found = sorted(folder.glob("*.pdf")) if folder.is_dir() else []
    if len(found) == 1:
        return found[0].as_posix()
    lib, _ = library(cfg)
    p = (lib or {}).get("pdfs", {}).get(key, {}).get("path", "")
    if p and Path(p).is_file():
        return p
    return found[0].as_posix() if found else ""


def about(cfg: dict, key: str) -> dict:
    """What Zotero says of the paper a PDF (by its attachment key) belongs
    to: {key, item, citekey, label, authors, year, title, collections}, {}
    when the library does not have it."""
    lib, _ = library(cfg)
    if not lib or key not in lib["pdfs"]:
        return {}
    it = lib["items"].get(lib["pdfs"][key]["item"]) or {}
    return {"key": key, "item": it.get("key", ""), "citekey": it.get("citekey", ""), "label": it.get("label", ""),
            "authors": it.get("authors", ""), "year": it.get("year", ""), "title": it.get("title", ""),
            "collections": it.get("collections", [])}


# ------------------------------------------------- Zotero's annotations
#
# What the person highlighted and wrote in Zotero's own reader (2026-12-08,
# Pedro's pick "Yes, any Zotero PDF"): shown beside Longhand's marks and
# given to the agent with them, never written or changed. They hang under
# the PDF's attachment and are listed only when asked for by their type
# (plain /children leaves them out). Kept as last read, so they show with
# Zotero closed.

def _notes_cache(key: str) -> Path:
    return cache_file().with_name("zotero-annotations") / f"{key}.json"


def annotations(cfg: dict, key: str) -> list[dict]:
    """Zotero's annotations on the PDF with this attachment key, in page
    order: {key, type (highlight, underline, note, text, image, ink), page
    (from 0), rects ([x1, y1, x2, y2] in the page's PDF points, from its
    bottom), text, comment, color, label (the page's printed number)}."""
    # Zotero turned off: never asked, nor its last answer shown.
    if not KEY.match(key or "") or not enabled(cfg):
        return []
    try:
        rows, _ = get_all(cfg, f"items/{key}/children", {"itemType": "annotation"})
    except (Closed, ApiOff, urllib.error.HTTPError, ValueError):
        try:
            return json.loads(_notes_cache(key).read_text())
        except (OSError, ValueError):
            return []
    out = []
    for it in rows:
        d = it.get("data") or {}
        if d.get("itemType") != "annotation" or d.get("deleted"):
            continue
        try:
            pos = json.loads(d.get("annotationPosition") or "{}")
        except ValueError:
            pos = {}
        rects = [[float(v) for v in r[:4]] for r in pos.get("rects") or [] if isinstance(r, list) and len(r) >= 4]
        # A page from 0 (a negative one read another page's height from the end).
        if not isinstance(pos.get("pageIndex"), int) or isinstance(pos["pageIndex"], bool) or pos["pageIndex"] < 0:
            continue
        out.append({"key": str(it.get("key") or d.get("key")), "type": str(d.get("annotationType") or ""),
                    "page": pos["pageIndex"], "rects": rects, "text": str(d.get("annotationText") or "").strip(),
                    "comment": str(d.get("annotationComment") or "").strip(), "color": str(d.get("annotationColor") or ""),
                    "label": str(d.get("annotationPageLabel") or ""), "sort": str(d.get("annotationSortIndex") or "")})
    out.sort(key=lambda a: (a["sort"], a["key"]))
    try:
        f = _notes_cache(key)
        f.parent.mkdir(parents=True, exist_ok=True)
        tmp = f.with_name(f"{f.stem}.{os.getpid()}.tmp")
        tmp.write_text(json.dumps(out))
        os.replace(tmp, f)
    except OSError:
        pass
    return out


# ------------------------------------------------------- the collections

def norm(s: str) -> str:
    """Letters and digits only, lowercase, accents let go: in any script.
    ASCII only (as a citation key's words are) turned a Cyrillic, Greek,
    Arabic or Japanese title into nothing, or into its few Latin letters,
    and two papers into one (2026-12-09 review)."""
    s = unicodedata.normalize("NFKD", s)
    return "".join(c for c in s if c.isalnum() and not unicodedata.combining(c)).casefold()


def coll_path(lib: dict, key: str) -> str:
    """ "Thesis / Methods": a collection named with those it is in."""
    out, seen = [], set()
    while key and key in lib["collections"] and key not in seen:
        seen.add(key)
        out.insert(0, lib["collections"][key]["name"])
        key = lib["collections"][key]["parent"]
    return " / ".join(out)


def linked(lib: dict, names: list[str], name: str, tag: str) -> list[str]:
    """The collections a project takes its papers from: those named on its
    `Zotero:` line (by name, path or key), else one named as the project
    or its tag is (letters and digits compared, nothing else)."""
    colls = lib["collections"]
    if names:
        out = []
        for want in names:
            w = want.strip().strip("`").strip()
            hit = [k for k, c in colls.items() if k == w or c["name"].casefold() == w.casefold()
                   or coll_path(lib, k).replace(" ", "").casefold() == w.replace(" ", "").casefold()]
            out += [k for k in hit if k not in out]
        return out
    want = {norm(name), norm(tag)} - {""}
    return [k for k, c in colls.items() if norm(c["name"]) in want]


def under(lib: dict, keys: list[str]) -> set[str]:
    """The collections and every collection inside them."""
    out, todo = set(), list(keys)
    while todo:
        k = todo.pop()
        if k in out:
            continue
        out.add(k)
        todo += [c for c, v in lib["collections"].items() if v["parent"] == k]
    return out


# What a paper has, in Zotero and on this computer (2026-12-06: of 113
# papers in a real collection, 8 had their PDF here). Each says so on the
# project's list, and Enter takes it where it can be read.
SAY = {"here": "", "elsewhere": "PDF in Zotero, not on this computer", "lost": "PDF lost, its address kept", "page": "a saved web page",
       "link": "a link", "doi": "DOI only", "none": "no file"}


def where(lib: dict, it: dict, is_file=None) -> dict:
    """{state, pdf (an attachment's key), path (a PDF here), open (where
    Enter goes when it is not read here), say}: a PDF here is read in
    Longhand; one Zotero has not downloaded opens in Zotero, which fetches
    it; a page opens where it was saved from; a link, itself; a DOI,
    doi.org; anything else, the item in Zotero."""
    pdfs = [lib["pdfs"][k] for k in it.get("pdfs", []) if k in lib["pdfs"]]
    is_file = is_file or (lambda p: Path(p).is_file())
    here = next((p for p in pdfs if is_file(p["path"])), None)
    select = f"zotero://select/library/items/{it['key']}"
    doi = f"https://doi.org/{it['doi']}" if it.get("doi") else ""
    if here:
        out = {"state": "here", "pdf": here["key"], "path": here["path"], "open": ""}
    elif any(p.get("synced") for p in pdfs):
        p = next(p for p in pdfs if p.get("synced"))
        out = {"state": "elsewhere", "pdf": p["key"], "path": "", "open": f"zotero://open-pdf/library/items/{p['key']}"}
    elif pdfs:
        # Zotero cannot download what it never had: where it was saved from.
        p = next((p for p in pdfs if p.get("url")), pdfs[0])
        out = {"state": "lost", "pdf": p["key"], "path": "", "open": p.get("url") or doi or select}
    elif it.get("pages"):
        pg = it["pages"][0]
        out = {"state": "page", "pdf": "", "path": "", "open": pg["url"] or doi or select}
    elif it.get("links"):
        out = {"state": "link", "pdf": "", "path": "", "open": it["links"][0]}
    elif doi:
        out = {"state": "doi", "pdf": "", "path": "", "open": doi}
    else:
        out = {"state": "none", "pdf": "", "path": "", "open": it.get("url") or select}
    out["say"] = SAY[out["state"]]
    return out


# What can be done next with a paper, the project's groups (2026-12-06,
# chosen by Pedro on the design canvas): read it (the Shelf), get its PDF,
# or cite it as it is (References).
GROUP = {"here": "shelf", "elsewhere": "get", "lost": "get", "page": "refs", "link": "refs", "doi": "refs", "none": "refs"}
RANK = ["here", "elsewhere", "lost", "page", "link", "doi", "none"]


def same(it: dict) -> str:
    """What makes two items one paper: the DOI, else the title's letters
    and the year; an item with neither is only itself."""
    if it.get("doi"):
        return "doi:" + it["doi"].lower()
    t = norm(it.get("title") or "")
    return f"t:{t}:{it.get('year', '')}" if t else "k:" + it["key"]


def papers_in(lib: dict, keys: list[str]) -> list[dict]:
    """Every paper filed in these collections (or inside them), with what
    it has (`where`) and its group. The same paper entered twice in Zotero
    is one, by its best copy (a PDF here first), saying how many there are
    (`copies`, every entry's key in `keys`)."""
    want = under(lib, keys)
    by: dict[str, list[dict]] = {}
    for it in lib["items"].values():
        if want.intersection(it["collections"]):
            by.setdefault(same(it), []).append({**it, **where(lib, it)})
    out = []
    for group in by.values():
        group.sort(key=lambda x: (RANK.index(x["state"]), x["key"]))
        out.append({**group[0], "group": GROUP[group[0]["state"]], "copies": len(group), "keys": [x["key"] for x in group]})
    return out


# What a paper's record in Zotero lacks or has twice (2026-12-08, Next 2):
# said beside the paper, never fixed here (Zotero is the person's database).
# A DOI only where a paper of that kind has one: it is what finds its PDF
# and tells two entries apart.
TIDY_DOI = {"journalArticle", "conferencePaper", "preprint"}


def tidy(z: dict) -> list[str]:
    """What to tidy in Zotero for this paper, in a few words each: "in
    Zotero twice", "no author", "no year", "no title", "no DOI"."""
    out = []
    n = int(z.get("copies") or 1)
    if n > 1:
        out.append("in Zotero twice" if n == 2 else f"in Zotero {n} times")
    for field, said in (("authors", "no author"), ("year", "no year"), ("title", "no title")):
        if not str(z.get(field) or "").strip():
            out.append(said)
    if not z.get("doi") and z.get("type") in TIDY_DOI:
        out.append("no DOI")
    return out


def status(cfg: dict, projects: list[dict] | None = None) -> dict:
    """Zotero's state for Settings and `longhand-read zotero`: whether it
    answers, how much it holds, each collection with the projects it is
    linked to."""
    lib, state = library(cfg)
    pdfs = (lib or {}).get("pdfs", {})
    # Each file looked at once (it was once for the count, and again for
    # every collection the paper is in).
    files: dict[str, bool] = {}

    def is_file(p: str) -> bool:
        if p not in files:
            files[p] = Path(p).is_file()
        return files[p]
    # A PDF Zotero knows of but has not downloaded here (synced from
    # another machine, "download files as needed"): it never opens, and
    # the Shelf leaves it out, so it is counted apart (2026-12-06: 20 of
    # 28 on xmg).
    here = {k for k, p in pdfs.items() if is_file(p["path"])}
    out = {"state": state, "dir": str(data_dir(cfg)), "url": base(cfg), "version": (lib or {}).get("version", ""),
           "items": len((lib or {}).get("items", {})), "pdfs": len(pdfs), "here": len(here), "collections": []}
    if not lib:
        return out
    links: dict[str, list[str]] = {}
    for p in projects or []:
        for k in linked(lib, p.get("zotero") or [], p.get("name", ""), p.get("tag", "")):
            links.setdefault(k, []).append(p["tag"])
    # Each collection's papers as papers_in counts them (the same paper
    # entered twice is one, here when any of its entries is), with the
    # library gone through once, not once a collection (2026-12-09 review).
    inside: dict[str, list[str]] = {}
    for c, v in lib["collections"].items():
        inside.setdefault(v["parent"], []).append(c)
    filed: dict[str, list[str]] = {}
    for ik, it in lib["items"].items():
        for c in it["collections"]:
            filed.setdefault(c, []).append(ik)
    one = {ik: same(it) for ik, it in lib["items"].items()}
    has: dict[str, bool] = {}

    def got_here(ik: str) -> bool:
        if ik not in has:
            has[ik] = where(lib, lib["items"][ik], is_file)["state"] == "here"
        return has[ik]
    for k in sorted(lib["collections"], key=lambda k: coll_path(lib, k).casefold()):
        seen, todo, items = set(), [k], set()
        while todo:
            c = todo.pop()
            if c in seen:
                continue
            seen.add(c)
            items.update(filed.get(c, []))
            todo += inside.get(c, [])
        groups: dict[str, bool] = {}
        for ik in items:
            groups[one[ik]] = groups.get(one[ik], False) or got_here(ik)
        out["collections"].append({"key": k, "name": coll_path(lib, k), "papers": len(groups),
                                   "here": sum(groups.values()), "projects": links.get(k, [])})
    return out
