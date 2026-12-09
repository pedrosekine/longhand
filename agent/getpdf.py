"""A paper's missing PDF, got and put where the paper lives (2026-12-06,
Pedro: "what happens after the person downloads it? We need to create the
perfect interaction all the way"; docs/zotero.md, "Getting a PDF").

One rule, Pedro's pick: the PDF goes where the paper's record lives. A
paper Zotero has gets its PDF in Zotero, attached to its own item through
Zotero's local API (Zotero 10 and later lets another app write, once the
person allows it in Zotero's own dialog): Zotero shows it at once and
syncs it to the person's other computers, and there is one copy. A PDF
Zotero lost (the attachment is there, its file never was) is filled in, not
added beside it. Longhand never writes Zotero's files or database itself.

The way to it:
1. `fetch`: the paper's saved address, else doi.org. A landing page is
   read for the PDF it names (`citation_pdf_url`, the tag Google Scholar
   reads); a login page is no PDF, and says so ("browser").
2. `matches`: the file is this paper, by its DOI or its title on its first
   pages; a wrong paper or a login page saved as .pdf is never filed.
3. `attach`: into Zotero.
4. A PDF the person downloads themself, in their browser (a library's
   login): `waiting` finds it in Downloads, by the same check, and it is
   moved from there, not copied.
"""
from __future__ import annotations

import hashlib
import html
import http.client
import json
import os
import re
import shutil
import subprocess
import tempfile
import threading
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

import zotero as zot

APP = "Longhand"
MAX = 200 * 1024 * 1024
WEB_TIMEOUT = 30
# Zotero's dialog waits for the person: long enough to read it.
ASK_TIMEOUT = 180
AGENT = "Mozilla/5.0 (X11; Linux x86_64) Longhand (a notes app getting a paper's PDF)"


def _quiet(step: str, **said) -> None:
    pass


# Each step as it starts, for the card to say (`zotero-get --progress`
# prints them a line each): "fetch" (host), "find" (free copies looked up
# by its DOI), "check", "ask" (Zotero's own
# dialog is up: the person has to answer it there), "add".
progress = _quiet


class Failed(Exception):
    """It could not be done: `say` says why, in the card's words."""
    def __init__(self, say: str, state: str = "failed", url: str = ""):
        super().__init__(say)
        self.say, self.state, self.url = say, state, url


class Unsupported(Failed):
    """This Zotero takes no writes from another app (before Zotero 10)."""


# ------------------------------------------------------------- the web

WEB_SCHEMES = ("http", "https")


def _refuse(self, req):
    raise urllib.error.URLError(f"{req.type}: addresses are not fetched")


# The web, and nothing else: an address a page names (`citation_pdf_url`)
# is the site's word, and `file:///…` there read a file of this computer
# into Zotero (2026-12-09 review). urllib's own file, ftp and data openers
# are replaced by ones that refuse, so a redirect to one is refused too.
_WEB = urllib.request.build_opener(
    urllib.request.HTTPCookieProcessor(),
    type("NoFile", (urllib.request.FileHandler,), {"file_open": _refuse}),
    type("NoFtp", (urllib.request.FTPHandler,), {"ftp_open": _refuse}),
    type("NoData", (urllib.request.DataHandler,), {"data_open": _refuse}))


def _get(url: str) -> tuple[bytes, str, str]:
    """(the first MAX bytes, its content type, the address it ended at)."""
    if urllib.parse.urlparse(url).scheme.lower() not in WEB_SCHEMES:
        raise Failed("its page names a PDF that is not on the web", "failed")
    req = urllib.request.Request(url, headers={"User-Agent": AGENT, "Accept": "application/pdf,text/html;q=0.9,*/*;q=0.5"})
    try:
        with _WEB.open(req, timeout=WEB_TIMEOUT) as r:
            body = r.read(MAX + 1)
            return body, str(r.headers.get("Content-Type") or ""), r.geturl()
    except urllib.error.HTTPError as e:
        if e.code in (401, 407):
            raise Failed(f"the site wants a sign-in (it answered {e.code})", "browser", url) from None
        # 403 is a site turning a program away as often as one wanting a
        # sign-in (2026-12-06: Europe PMC), so neither is guessed.
        if e.code in (402, 403, 451):
            raise Failed(f"{urllib.parse.urlparse(url).hostname or 'the site'} turned Longhand away (it answered {e.code})",
                         "browser", url) from None
        raise Failed(f"the site answered {e.code}", "browser" if e.code < 500 else "failed", url) from None
    except http.client.HTTPException:
        # A body cut short (IncompleteRead), a broken answer.
        raise Failed("the download was cut short: try again", "failed", url) from None
    except (urllib.error.URLError, OSError, ValueError) as e:
        raise Failed(f"the site could not be reached ({getattr(e, 'reason', e)})", "failed", url) from None


PDF_META = re.compile(r"""<meta[^>]+name=["']citation_pdf_url["'][^>]*content=["']([^"']+)["']""", re.I)
PDF_META2 = re.compile(r"""<meta[^>]+content=["']([^"']+)["'][^>]*name=["']citation_pdf_url["']""", re.I)


def fetch(url: str, into: Path) -> Path:
    """The PDF at `url`, written to `into`: the address itself, or the PDF
    its page names. Failed("browser") when only a person can get it."""
    body, kind, at = _get(url)
    if not body.lstrip()[:5].startswith(b"%PDF"):
        text = body[:400_000].decode("utf-8", "replace")
        m = PDF_META.search(text) or PDF_META2.search(text)
        if not m:
            raise Failed("its page holds no PDF Longhand can take; it may want a sign-in", "browser", url)
        pdf = urllib.parse.urljoin(at, html.unescape(m.group(1)))
        body, kind, at = _get(pdf)
        if not body.lstrip()[:5].startswith(b"%PDF"):
            raise Failed("its page names a PDF, but the site sent something else (a sign-in?)", "browser", url)
    if len(body) > MAX:
        raise Failed("the file is larger than 200 MB", "failed", url)
    into.write_bytes(body)
    return into


# ---------------------------------------------------------- is it this paper

def _flat(s: str) -> str:
    s = unicodedata.normalize("NFKD", s.replace("­", ""))
    return re.sub(r"[^a-z0-9]+", " ", "".join(c for c in s if not unicodedata.combining(c)).lower()).strip()


def first_pages(path: Path) -> str:
    try:
        r = subprocess.run(["pdftotext", "-l", "2", str(path), "-"], capture_output=True, text=True, timeout=30)
        return r.stdout if r.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        return ""


def matches(text: str, item: dict) -> str:
    """"yes": its DOI or most of its title is on its first pages; "no":
    there are words, and hardly any of the title's; "unsure": no words to
    tell by (a scan), or something between."""
    doi = str(item.get("doi") or "").lower()
    if doi and doi in text.lower().replace(" ", ""):
        return "yes"
    flat = _flat(text)
    if len(flat) < 200:
        return "unsure"
    words = [w for w in _flat(str(item.get("title") or "")).split() if len(w) > 2]
    if not words:
        return "unsure"
    have = set(flat.split())
    # Words broken at a line's end come back whole in the run of letters.
    joined = flat.replace(" ", "")
    found = sum(1 for w in words if w in have or w in joined)
    share = found / len(words)
    return "yes" if share >= 0.75 else "no" if share < 0.35 else "unsure"


# ---------------------------------------------------------- Zotero, written

def key_file() -> Path:
    return zot.cache_file().with_name("zotero-key.json")


def _call(cfg: dict, method: str, url: str, data: bytes | None = None, heads: dict | None = None,
          timeout: float = zot.TIMEOUT) -> tuple[int, bytes, dict]:
    req = urllib.request.Request(url, data=data, method=method, headers=heads or {})
    try:
        with zot._OPEN.open(req, timeout=timeout) as r:
            return r.status, r.read(), {k.lower(): v for k, v in r.headers.items()}
    except urllib.error.HTTPError as e:
        return e.code, e.read() or b"", {k.lower(): v for k, v in (e.headers or {}).items()}
    except (urllib.error.URLError, OSError, http.client.HTTPException) as e:
        raise Failed("Zotero is not open: open it and press Enter again", "failed") from None


def server_id(cfg: dict) -> str:
    _, _, heads = _call(cfg, "GET", zot.base(cfg) + "/")
    sid = heads.get("zotero-server-id", "")
    if not sid:
        raise Unsupported("this Zotero cannot be written to by another app (Zotero 10 or later can)", "failed")
    return sid


def authorize(cfg: dict, sid: str) -> str:
    """A key to write with: the one kept ("Always Allow"), else Zotero asks
    the person in its own dialog."""
    try:
        kept = json.loads(key_file().read_text())
        if kept.get("server") == sid and kept.get("key"):
            return str(kept["key"])
    except (OSError, ValueError):
        pass
    progress("ask")
    code, body, _ = _call(cfg, "POST", zot.base(cfg) + "/local/authorize", json.dumps({"appName": APP}).encode(),
                          {"Content-Type": "application/json", "Zotero-Server-ID": sid}, timeout=ASK_TIMEOUT)
    if code == 403:
        raise Failed("Zotero was told not to let Longhand add it", "refused")
    if code == 429:
        raise Failed("Zotero asked too often; try again in a minute", "failed")
    if code >= 300:
        raise Failed(f"Zotero did not let Longhand in ({code})", "failed")
    got = answer_json(body)
    if got.get("remember"):
        # Made readable by the person alone from its first byte (mkstemp's
        # 0600), not chmod-ed after it was written with the umask's.
        try:
            zot.write_json(key_file(), {"server": sid, "key": got["key"]})
        except OSError:
            pass
    return str(got.get("key") or "")


def forget_key() -> None:
    try:
        key_file().unlink()
    except OSError:
        pass


def _write(cfg: dict, sid: str, key: str, method: str, path: str, data: bytes, heads: dict) -> tuple[int, bytes, dict]:
    return _call(cfg, method, f"{zot.base(cfg)}/users/0/{path}", data,
                 {"Zotero-API-Version": "3", "Zotero-Server-ID": sid, "Zotero-API-Key": key, **heads})


def _plain(s: str) -> str:
    """Words as a file's name may have them: no folder, no character a
    system forbids, no leading dot."""
    return re.sub(r"[\\/:*?\"<>|\s\x00-\x1f]+", " ", s).strip().lstrip(".").strip()


def file_name(item: dict, path: Path) -> str:
    """"Surname - Year - Title.pdf", as Zotero names a PDF it renames."""
    title = _plain(str(item.get("title") or ""))[:80].strip()
    who = _plain(str(item.get("authors") or "").replace(" et al.", "").split(" and ")[0])[:60].strip()
    parts = [p for p in (who, _plain(str(item.get("year") or "")), title) if p]
    return (" - ".join(parts) or _plain(path.stem) or "paper") + ".pdf"


# One write to Zotero at a time (get_all gets several papers at once): its
# dialog asks once, and the others wait for the answer.
_ZOTERO = threading.Lock()


def attach(cfg: dict, item: dict, lost: str, path: Path, url: str) -> str:
    """Puts the PDF at `path` into Zotero, on the attachment Zotero lost its
    file for (`lost`), else on a new one under the item: its key."""
    with _ZOTERO:
        return _attach(cfg, item, lost, path, url)


def _attach(cfg: dict, item: dict, lost: str, path: Path, url: str) -> str:
    sid = server_id(cfg)
    key = authorize(cfg, sid)
    progress("add")
    name = file_name(item, path)
    att = lost
    if not att:
        doc = [{"itemType": "attachment", "parentItem": item["key"], "linkMode": "imported_url" if url else "imported_file",
                "title": "Full Text PDF", "url": url, "accessDate": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()) if url else "",
                "note": "", "tags": [], "relations": {}, "contentType": "application/pdf", "charset": "", "filename": name}]
        if not url:
            for k in ("url", "accessDate"):
                doc[0].pop(k)
        code, body, rheads = _write(cfg, sid, key, "POST", "items", json.dumps(doc).encode(), {"Content-Type": "application/json"})
        if code == 401:
            forget_key()
            raise Failed("Zotero no longer lets Longhand in: press Enter to be asked again", "failed")
        got = answer_json(body) if code < 300 else {}
        att = str((got.get("success") or {}).get("0") or "")
        if not att:
            raise Failed(f"Zotero did not take the attachment ({code})", "failed")
        made = (got.get("successful") or {}).get("0")
        try:
            version = int((made.get("version") if isinstance(made, dict) else 0) or rheads.get("last-modified-version") or 0)
        except (TypeError, ValueError):
            version = 0
        # Its file not taken: the attachment made for it is taken away
        # again, not left empty in the person's library (2026-12-09 review).
        try:
            _upload(cfg, sid, key, att, name, path)
        except Failed:
            try:
                _write(cfg, sid, key, "DELETE", f"items/{att}", None,
                       {"If-Unmodified-Since-Version": str(version)} if version else {})
            except Failed:
                pass
            raise
    else:
        _upload(cfg, sid, key, att, name, path)
    zot.forget()
    return att


def _upload(cfg: dict, sid: str, key: str, att: str, name: str, path: Path) -> None:
    """The file at `path` put into the attachment `att` (Zotero's three steps)."""
    data = path.read_bytes()
    md5 = hashlib.md5(data).hexdigest()
    form = urllib.parse.urlencode({"md5": md5, "filename": name, "filesize": len(data),
                                   "mtime": int(path.stat().st_mtime * 1000)}).encode()
    heads = {"Content-Type": "application/x-www-form-urlencoded", "If-None-Match": "*"}
    code, body, _ = _write(cfg, sid, key, "POST", f"items/{att}/file", form, heads)
    if code == 401:
        forget_key()
        raise Failed("Zotero no longer lets Longhand in: press Enter to be asked again", "failed")
    if code == 412:
        raise Failed("Zotero already has a file for it: look at it in Zotero", "failed")
    if code >= 300:
        raise Failed(f"Zotero did not take the file ({code})", "failed")
    up = answer_json(body)
    if not up.get("exists") and not up.get("url"):
        raise Failed("Zotero gave no place for the file's bytes", "failed")
    if not up.get("exists"):
        code, _, _ = _call(cfg, "POST", up["url"], (up.get("prefix") or "").encode() + data + (up.get("suffix") or "").encode(),
                           {"Content-Type": up.get("contentType") or "application/pdf"}, timeout=120)
        if code >= 300:
            raise Failed(f"Zotero did not take the file's bytes ({code})", "failed")
        code, _, _ = _write(cfg, sid, key, "POST", f"items/{att}/file", urllib.parse.urlencode({"upload": up["uploadKey"]}).encode(), heads)
        if code >= 300:
            raise Failed(f"Zotero did not keep the file ({code})", "failed")


# ---------------------------------------------------------- the paper

def bib_paper(cfg: dict, key: str) -> dict | None:
    """A paper of the vault's own bibliographies ("bib:<citekey>", as
    zotero.cite_index names it) as `get` takes a Zotero item: its title,
    DOI and address, no attachment."""
    ck = key[4:]
    b = zot.vault_papers(cfg).get(ck)
    if not b:
        return None
    return {"key": key, "citekey": ck, "title": b.get("title") or "", "doi": b.get("doi") or "",
            "url": str((b.get("csl") or {}).get("URL") or ""), "pdfs": [], "authors": b.get("authors") or "",
            "year": b.get("year") or "", "bib": b["bib"], "have": b.get("pdf") or ""}


def into_vault(cfg: dict, item: dict, path: Path, keep: bool = False) -> str:
    """Where a bibliography's paper's PDF goes (2026-12-08, Pedro's rule:
    the PDF goes where the paper's record lives): beside the .bib, in the
    folder its other papers' PDFs are in (most of them), else the .bib's
    own folder, named by its key as theirs are. `keep`: copied, the file
    left where it is. Its path in the vault."""
    vault = Path(cfg["vault"])
    homes: dict[str, int] = {}
    for b in zot.vault_papers(cfg).values():
        if b.get("bib") == item["bib"] and b.get("pdf"):
            d = str(Path(b["pdf"]).parent)
            homes[d] = homes.get(d, 0) + 1
    folder = max(homes, key=lambda d: (homes[d], -len(d))) if homes else str(Path(item["bib"]).parent)
    # Named by its key, which the .bib gives as it likes: one that names
    # another folder (`../x`, `a/b`) or that this system cannot have as a
    # file's name is not followed out of the vault (2026-12-09 review).
    ck = str(item["citekey"])
    bad = r'[\\/\x00-\x1f]' + (r'|[:*?"<>|]' if os.name == "nt" else "")
    if not ck.strip(". ") or ck.startswith(".") or re.search(bad, ck):
        raise Failed(f"its key ({ck}) cannot be a file's name: save its PDF by hand", "failed")
    dest = vault / folder / f"{ck}.pdf"
    try:
        dest.resolve().relative_to(vault.resolve())
    except (ValueError, OSError):
        raise Failed("its bibliography is outside the vault: save its PDF by hand", "failed") from None
    if dest.exists():
        raise Failed(f"{dest.relative_to(vault).as_posix()} is already there: open it from the project's folder", "failed")
    dest.parent.mkdir(parents=True, exist_ok=True)
    (shutil.copyfile if keep else shutil.move)(str(path), str(dest))
    zot.forget()
    return dest.relative_to(vault).as_posix()


def _item(cfg: dict, key: str) -> tuple[dict, dict]:
    """(a library holding it, the paper): Zotero's, or the vault's own
    bibliography's for a "bib:" key."""
    if key.startswith("bib:"):
        it = bib_paper(cfg, key)
        if not it:
            raise Failed("the bibliography no longer lists this paper", "failed")
        return {"items": {key: it}, "pdfs": {}}, it
    return paper(cfg, key)


def paper(cfg: dict, key: str) -> tuple[dict, dict]:
    """(the library, the item) for an item's key, read fresh."""
    zot.forget()
    lib, state = zot.library(cfg)
    if not lib or key not in lib["items"]:
        raise Failed("Zotero is not open: open it and press Enter again" if state != "on" else "Zotero no longer has this paper",
                     "failed")
    return lib, lib["items"][key]


def lost_of(lib: dict, item: dict) -> tuple[str, str]:
    """(the attachment whose file Zotero lost, where it was saved from)."""
    for k in item.get("pdfs") or []:
        p = lib["pdfs"].get(k) or {}
        if not p.get("synced") and not (p.get("path") and Path(p["path"]).is_file()):
            return k, str(p.get("url") or "")
    return "", ""


def pmc_of(urls: list[str]) -> str:
    return next((m.group(1) for u in urls for m in [re.search(r"\bpmc(\d{5,9})\b", u, re.I)] if m), "")


def page_of(lib: dict, item: dict) -> str:
    """Where a person goes to get it by hand: PubMed Central's page for a
    paper there (free, the PDF a click away once the browser passes PMC's
    check), else its DOI's page, else where it was saved from."""
    _, saved = lost_of(lib, item)
    pmc = pmc_of([saved, str(item.get("url") or "")])
    if pmc:
        return f"https://pmc.ncbi.nlm.nih.gov/articles/PMC{pmc}/"
    if item.get("doi"):
        return "https://doi.org/" + str(item["doi"])
    return saved or str(item.get("url") or "")


OPENALEX = "https://api.openalex.org"
EUROPEPMC = "https://www.ebi.ac.uk/europepmc/webservices/rest"
FIND_TIMEOUT = 15


def _json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": AGENT, "Accept": "application/json"})
    try:
        with _WEB.open(req, timeout=FIND_TIMEOUT) as r:
            got = json.loads(r.read(5_000_000).decode("utf-8"))
            return got if isinstance(got, dict) else {}
    except (urllib.error.URLError, OSError, ValueError, http.client.HTTPException):
        return {}


def answer_json(body: bytes) -> dict:
    """Zotero's answer as a dict, {} when it is not one (cut short, not
    JSON: 2026-12-09 review, a traceback)."""
    try:
        got = json.loads(body.decode("utf-8") or "{}")
    except ValueError:
        return {}
    return got if isinstance(got, dict) else {}


def free_copies(cfg: dict, doi: str) -> dict:
    """Free copies of a paper, by its DOI (Pedro, 2026-12-06: "absolutely
    yes"): {pdfs: [their PDF addresses, best first], pmc: "PMC…" when it is
    in PubMed Central}. Only the DOI is sent, to OpenAlex and Europe PMC;
    `"zotero": {"freeCopies": false}` sends nothing."""
    if not doi or zot.settings(cfg).get("freeCopies") is False:
        return {"pdfs": [], "pmc": "", "page": ""}
    q = urllib.parse.quote(doi, safe="/")
    pdfs: list[str] = []
    oa = _json(f"{os.environ.get('LONGHAND_OPENALEX_URL') or OPENALEX}/works/doi:{q}")
    best = oa.get("best_oa_location") if isinstance(oa.get("best_oa_location"), dict) else {}
    for loc in [best] + list(oa.get("oa_locations") or []):
        if isinstance(loc, dict) and loc.get("pdf_url"):
            pdfs.append(str(loc["pdf_url"]))
    ep = _json(f"{os.environ.get('LONGHAND_EUROPEPMC_URL') or EUROPEPMC}/search?"
               + urllib.parse.urlencode({"query": f'DOI:"{doi}"', "format": "json", "resultType": "core"}))
    hits = ((ep.get("resultList") or {}).get("result") or [{}])
    hit = hits[0] if hits and isinstance(hits[0], dict) else {}
    for f in ((hit.get("fullTextUrlList") or {}).get("fullTextUrl") or []):
        if f.get("documentStyle") == "pdf" and f.get("availabilityCode") in ("OA", "F", "Free") and f.get("url"):
            pdfs.append(str(f["url"]))
    seen: set[str] = set()
    # Where a person reads the free copy, for when only a browser gets it
    # (2026-12-06: MDPI and ScienceDirect turn programs away).
    return {"pdfs": [u for u in pdfs if not (u in seen or seen.add(u))], "pmc": str(hit.get("pmcid") or ""),
            "page": str(best.get("landing_page_url") or "")}


def addresses(lib: dict, item: dict) -> list[str]:
    """Where its PDF may be, best first: the address its lost PDF was saved
    from, the item's own address, its DOI."""
    lost, saved = lost_of(lib, item)
    out = [saved, str(item.get("url") or "")]
    # A paper in PubMed Central: its PDF from Europe PMC's own renderer, and
    # PMC's (2026-12-06: Europe PMC's "?pdf=render" address, as Zotero saved
    # it, answered 403 and then "Failed to retrieve PDF" in the browser).
    pmc = pmc_of(out)
    if pmc:
        out += [f"https://europepmc.org/backend/ptpmcrender.fcgi?accid=PMC{pmc}&blobtype=pdf",
                f"https://pmc.ncbi.nlm.nih.gov/articles/PMC{pmc}/pdf/"]
    if item.get("doi"):
        out.append("https://doi.org/" + str(item["doi"]))
    seen, ok = set(), []
    for u in out:
        if u and u not in seen and u.startswith(("http://", "https://")):
            seen.add(u)
            ok.append(u)
    return ok


# A PDF Longhand cannot tell is the paper, kept while the person is asked
# (2026-12-09 review): in Longhand's own state folder, which only the
# person can read, not a name anyone can guess in the shared /tmp; one
# never answered is let go after a week.
KEPT_DAYS = 7


def kept_dir() -> Path:
    return zot.cache_file().with_name("unsure")


def kept_file(item_key: str) -> Path:
    safe = re.sub(r"[^A-Za-z0-9_-]+", "-", item_key)[:60]
    return kept_dir() / f"{safe}-{hashlib.sha1(item_key.encode('utf-8')).hexdigest()[:8]}.pdf"


def is_kept(file: str, item_key: str) -> bool:
    try:
        return bool(file) and Path(file).resolve() == kept_file(item_key).resolve()
    except OSError:
        return False


def keep_unsure(item_key: str, path: Path) -> Path:
    d = kept_dir()
    d.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(d, 0o700)
        for old in d.glob("*.pdf"):
            if time.time() - old.stat().st_mtime > KEPT_DAYS * 86400:
                old.unlink()
    except OSError:
        pass
    keep = kept_file(item_key)
    shutil.move(str(path), keep)
    return keep


def done(cfg: dict, item_key: str, att: str) -> dict:
    lib, item = paper(cfg, item_key)
    p = (lib["pdfs"].get(att) or {}).get("path", "")
    return {"state": "here", "pdf": p if p and Path(p).is_file() else "", "attachment": att,
            "say": "in Zotero now, and here"}


def get(cfg: dict, item_key: str, file: str = "", sure: bool = False, move: bool = False,
        lib: dict | None = None) -> dict:
    """Gets the paper's PDF and puts it in Zotero: {state, say, pdf, url, file}.
    state: "here" (done: `pdf` is where it is), "browser" (only the person
    can get it: `url` to open, then Downloads is looked in), "unsure" (a
    file that may not be it: `file`, asked about), "no" (not this paper),
    "refused" / "failed". `lib`: the library already read (get_all), and
    then where the PDF landed is not looked up again."""
    batch = lib is not None
    if lib is None or item_key.startswith("bib:"):
        # Zotero closed, or the paper gone: said, not a traceback (2026-12-09 review).
        try:
            lib, item = _item(cfg, item_key)
        except Failed as e:
            return {"state": e.state, "say": e.say}
    elif item_key in lib["items"]:
        item = lib["items"][item_key]
    else:
        return {"state": "failed", "say": "Zotero no longer has this paper"}
    lost, _ = lost_of(lib, item)
    tmp = Path(tempfile.mkdtemp(prefix="longhand-pdf-"))
    try:
        url = ""
        if file:
            path = Path(file)
            if not path.is_file() or not path.read_bytes()[:1024].lstrip().startswith(b"%PDF"):
                return {"state": "no", "say": "that file is not a PDF", "file": file}
        else:
            tried, path, page = [], None, page_of(lib, item)
            # What that page is, for the card: "pmc", "free", "doi", "saved".
            kind = "pmc" if "pmc.ncbi" in page else "doi" if page.startswith("https://doi.org/") else "saved"
            # Its own addresses first, then free copies found by its DOI,
            # then the publisher's (doi.org: on a university's network or
            # VPN, a subscription PDF comes too).
            todo = addresses(lib, item)
            doi_url = "https://doi.org/" + str(item.get("doi") or "")
            looked = not item.get("doi")
            while todo or not looked:
                if todo and (todo[0] != doi_url or looked):
                    u = todo.pop(0)
                else:
                    looked = True
                    progress("find")
                    free = free_copies(cfg, str(item["doi"]))
                    todo = [u for u in free["pdfs"] if u not in todo] + todo
                    if free["pmc"]:
                        page, kind = f"https://pmc.ncbi.nlm.nih.gov/articles/{free['pmc']}/", "pmc"
                    elif free["page"] or free["pdfs"]:
                        page, kind = free["page"] or free["pdfs"][0], "free"
                    continue
                progress("fetch", host=urllib.parse.urlparse(u).hostname or "")
                try:
                    path = fetch(u, tmp / "paper.pdf")
                    url = u
                    break
                except Failed as e:
                    tried.append(e)
            if path is None:
                go = next((e for e in tried if e.state == "browser"), None)
                vpn = any(e.url == doi_url and e.state == "browser" for e in tried)
                said = (go.say if go else tried[0].say if tried else ("its bibliography gives no address for it" if item_key.startswith("bib:") else "Zotero has no address for it") + ", and no free copy was found")
                if vpn:
                    said += "; no free copy was found, and the publisher wants a subscription: on your university's network or VPN, Try again gets it if your library has it"
                if go or not tried or vpn:
                    return {"state": "browser", "say": said, "url": go.url if go else "", "page": page, "pageKind": kind}
                return {"state": "failed", "say": said, "url": tried[0].url, "page": page, "pageKind": kind}
        progress("check")
        said = matches(first_pages(path), item)
        if said == "no":
            return {"state": "no", "say": "the PDF there is another paper's", "file": file, "url": url, "page": page_of(lib, item)}
        if said == "unsure" and not sure:
            keep = path if file else keep_unsure(item_key, path)
            return {"state": "unsure", "say": "Longhand cannot tell from its words whether it is this paper", "file": str(keep), "url": url}
        if item_key.startswith("bib:"):
            # Not Zotero's: the vault's, beside its bibliography. A file of
            # the person's own (not Downloads, not one kept while asking)
            # is copied; any other is moved there.
            mine = bool(file) and not move and not is_kept(file, item_key)
            progress("add")
            rel = into_vault(cfg, item, path, keep=mine)
            return {"state": "here", "pdf": rel, "say": "saved beside its bibliography, as " + rel}
        att = attach(cfg, item, lost, path, url)
        # Moved, not copied (Pedro, 2026-12-06): a PDF taken from Downloads,
        # or the one kept while asking, is gone from there once Zotero has it.
        if file and (move or is_kept(file, item_key)):
            try:
                Path(file).unlink()
            except OSError:
                pass
        if batch:
            return {"state": "here", "attachment": att, "say": "in Zotero now"}
        return done(cfg, item_key, att)
    except Failed as e:
        return {"state": e.state, "say": e.say, "url": e.url}
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


# ---------------------------------------------------------- all of To get

WORKERS = 3          # papers looked for at once: the web is slow, Zotero is written one at a time
_said = threading.local()


def get_all(cfg: dict, keys: list[str], emit) -> dict:
    """Every paper of `keys` (a project's To get) got as `get` gets one,
    several at once, the library read once (docs/zotero.md, Next 1; Pedro,
    2026-12-08: "go ahead"). `emit(line)` is given each step as it starts
    and each paper's result as it ends, both with its `item`; the summary
    is returned: {done, here, saved, browser, unsure, elsewhere, failed,
    items}; `saved` counts the bibliography's papers saved in the vault.

    Nothing opens: no PDF, no browser. A paper only a person can get waits
    for them (its result says where), and one whose PDF Zotero keeps on
    another computer is left to Zotero, which downloads it when it is
    opened there: getting it from the web would put a second copy in
    Zotero. Zotero's dialog, the first time, asks once; the papers behind
    it wait."""
    global progress
    out = {"done": True, "here": 0, "saved": 0, "browser": 0, "unsure": 0, "elsewhere": 0, "failed": 0, "items": {}}
    lock = threading.Lock()

    def say(line: dict) -> None:
        with lock:
            emit(line)

    def tally(k: str, r: dict) -> None:
        st = r.get("state") or "failed"
        # Another paper's PDF at its address: only a person finds the right one.
        bucket = "browser" if st in ("browser", "no") else st if st in ("here", "unsure", "elsewhere") else "failed"
        if bucket == "here" and k.startswith("bib:"):
            bucket = "saved"                        # in the vault, not in Zotero
        with lock:
            out[bucket] += 1
            out["items"][k] = st
        say(dict(r, item=k))

    # A paper of the vault's own bibliography needs no Zotero (2026-12-08).
    todo = [k for k in dict.fromkeys(keys) if k.startswith("bib:")]
    zkeys = [k for k in dict.fromkeys(keys) if not k.startswith("bib:")]
    zot.vault_papers(cfg)                           # read once, before the threads
    lib, state = (None, "on")
    if zkeys:
        zot.forget()
        lib, state = zot.library(cfg)
    if zkeys and not lib:
        if not todo:
            out.update(done=False, say="Zotero is not open: open it and press the key again" if state != "on" else "Zotero did not answer")
            return out
        for k in zkeys:
            tally(k, {"state": "failed", "say": "Zotero is not open: open it and press Enter"})
        zkeys = []
    for k in zkeys:
        item = lib["items"].get(k)
        if not item:
            tally(k, {"state": "failed", "say": "Zotero no longer has this paper"})
        elif zot.where(lib, item)["state"] == "here":
            tally(k, {"state": "here", "say": "already here"})
        elif zot.where(lib, item)["state"] == "elsewhere":
            tally(k, {"state": "elsewhere", "say": "Zotero keeps its PDF on another computer: it downloads it when you open it there"})
        else:
            todo.append(k)
    was = progress
    progress = lambda step, **said: say({"item": getattr(_said, "item", ""), "step": step, **said})

    def one(k: str) -> None:
        _said.item = k
        try:
            r = get(cfg, k, lib=None if k.startswith("bib:") else lib)
        except Exception as e:                      # one paper's trouble is not the others'
            r = {"state": "failed", "say": f"Longhand could not do it ({type(e).__name__})"}
        tally(k, r)

    try:
        threads = []
        sem = threading.Semaphore(WORKERS)

        def run(k: str) -> None:
            with sem:
                one(k)
        for k in todo:
            t = threading.Thread(target=run, args=(k,), daemon=True)
            t.start()
            threads.append(t)
        for t in threads:
            t.join()
    finally:
        progress = was
    zot.forget()
    return out


# ---------------------------------------------------------- Downloads

def downloads() -> Path:
    """The person's downloads folder: XDG's when it names one."""
    cfg_dir = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    try:
        for line in (cfg_dir / "user-dirs.dirs").read_text().splitlines():
            m = re.match(r'\s*XDG_DOWNLOAD_DIR="(.*)"', line)
            if m:
                return Path(m.group(1).replace("$HOME", str(Path.home())))
    except OSError:
        pass
    return Path.home() / "Downloads"


PARTS = (".part", ".crdownload", ".download", ".partial")   # a browser's file while it still downloads
SETTLED = 5          # seconds unchanged after which a PDF with no end mark is taken as whole


def whole(p: Path, st: os.stat_result) -> bool:
    """Whether a PDF in Downloads is all there: not still being written
    (2026-12-09 review: half a download read as "unsure", and the person
    asked about it). Firefox keeps an empty `x.pdf` beside `x.pdf.part`
    while it downloads; a PDF ends with its `%%EOF` mark, else it is taken
    once it has not changed for a few seconds."""
    if st.st_size == 0 or any(p.with_name(p.name + s).exists() for s in PARTS):
        return False
    try:
        with open(p, "rb") as f:
            f.seek(max(0, st.st_size - 4096))
            if b"%%EOF" in f.read():
                return True
    except OSError:
        return False
    return time.time() - st.st_mtime > SETTLED


def _seen_file() -> Path:
    return zot.cache_file().with_name("zotero-wait.json")


def waiting(cfg: dict, item_key: str, since: float, folder: Path | None = None) -> dict:
    """A PDF downloaded since `since` that is this paper: {file, match}
    ("yes" / "unsure"), or {} while none is. Asked every few seconds while
    the person downloads: Zotero is asked nothing, and no PDF read, until
    a new whole PDF is there, and one found to be another paper's is not
    read again while it is unchanged."""
    folder = folder or downloads()
    try:
        new = []
        for p in folder.iterdir():
            if p.suffix.lower() != ".pdf":
                continue
            st = p.stat()
            if st.st_mtime >= since and os.path.isfile(p) and whole(p, st):
                new.append((st.st_mtime, p, f"{st.st_size}:{st.st_mtime_ns}"))
    except OSError:
        return {}
    if not new:
        return {}
    new.sort(key=lambda x: x[0], reverse=True)
    # {item: {a PDF found to be another paper's: its size and time then}}
    try:
        seen = json.loads(_seen_file().read_text())
        seen = seen if isinstance(seen, dict) else {}
    except (OSError, ValueError):
        seen = {}
    here = {str(p): sig for _, p, sig in new}
    others = {k: v for k, v in (seen.get(item_key) or {}).items() if here.get(k) == v}
    todo = [(p, sig) for _, p, sig in new[:10] if others.get(str(p)) != sig]
    if not todo:
        return {}
    _, item = _item(cfg, item_key)
    unsure = ""
    for p, sig in todo:
        said = matches(first_pages(p), item)
        if said == "yes":
            return {"file": str(p), "match": "yes"}
        if said == "unsure" and not unsure:
            unsure = str(p)
        if said == "no":
            others[str(p)] = sig
    try:
        # Only the papers asked about this past day are kept.
        day = time.time() - 86400
        keep = {k: v for k, v in seen.items() if k != item_key and isinstance(v, dict) and v.get("_at", 0) > day}
        zot.write_json(_seen_file(), {**keep, item_key: {**others, "_at": time.time()}})
    except OSError:
        pass
    return {"file": unsure, "match": "unsure"} if unsure else {}
