"""A Zotero paper's missing PDF, got and put into Zotero (agent/getpdf.py,
2026-12-06): `longhand-read zotero-get` and `zotero-wait` against a
stand-in for Zotero's local API that takes writes (Zotero 10: authorize,
an attachment, a file in three steps) and a stand-in for the web.

A lost PDF's saved address: fetched, checked, filled into the very
attachment Zotero lost (no second one), and then a PDF here. A landing
page: the PDF it names. A sign-in: the person's browser, and Downloads
watched for the file, which is moved, not copied, once Zotero has it. Another
paper's PDF never filed; a scan with no words asked about first. Zotero
asks once ("Always Allow"), and a "Deny" is said.

Run: python3 tests/test_getpdf.py
"""
import hashlib
import http.server
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent
READ = ROOT / "cli" / "longhand-read"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
import getpdf  # noqa: E402
from test_read import pdf  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def item(key, title, colls=("COLLAAAA",), **more):
    return {"key": key, "version": 1, "meta": {"parsedDate": "2021"},
            "data": {"key": key, "itemType": "journalArticle", "title": title,
                     "creators": [{"creatorType": "author", "lastName": "Jensen"}], "date": "2021",
                     "collections": list(colls), **more}}


def att(key, parent, filename, **more):
    return {"key": key, "version": 1, "data": {"key": key, "itemType": "attachment", "linkMode": "imported_url",
                                               "contentType": "application/pdf", "filename": filename,
                                               "title": "Full Text PDF", "parentItem": parent, **more}}


class World:
    """Zotero (its local API, writes included) and the web, on one port."""

    def __init__(self, data: pathlib.Path, web: dict):
        self.data, self.web = data, web
        self.version = 3
        self.deny = False
        self.authorized = 0
        self.uploads: dict[str, dict] = {}
        self.written: list[str] = []
        self.free: dict[str, str] = {}
        self.dois: dict[str, dict] = {}       # doi.org's records (tests/test_addpaper.py)
        self.patched: list[tuple[str, dict, str]] = []
        self.asked_free: list[str] = []
        self.upload_code = 0                  # the upload's answer, when not taken
        self.deleted: list[tuple[str, str]] = []
        self.tops = [item("ITEMLOST", "Modularity in adaptable machines"),
                     item("ITEMLAND", "Landing pages and their papers", url="WEB/landing"),
                     item("ITEMWALL", "Behind a sign in wall"),
                     item("ITEMWRNG", "The paper we wanted", url="WEB/wrong.pdf"),
                     item("ITEMSCAN", "A scanned old paper", url="WEB/scan.pdf"),
                     item("ITEMDOWN", "Downloaded by hand at last", DOI="10.1/down.2021"),
                     item("ITEMFREE", "Free to read somewhere else", DOI="10.1234/free.2020")]
        self.atts = [att("ATTLOSTX", "ITEMLOST", "Jensen - 2021 - Modularity.pdf", url="WEB/lost.pdf"),
                     att("ATTWALLX", "ITEMWALL", "Jensen - 2021 - Wall.pdf", url="WEB/wall")]

    def library(self, path, q):
        rows = {"/api/users/0/collections": [{"key": "COLLAAAA", "data": {"key": "COLLAAAA", "name": "Adaptable Design",
                                                                          "parentCollection": False}}],
                "/api/users/0/items/top": self.tops}.get(path)
        if path == "/api/users/0/items" and q.get("itemType") == "attachment":
            rows = self.atts
        if rows is None and path.startswith("/api/users/0/items/") and path.count("/") == 5:
            it = next((t for t in self.tops if t["key"] == path.rsplit("/", 1)[1]), None)
            if not it:
                return 404, b"Not found", {}
            return 200, json.dumps({"key": it["key"], "version": it["version"], "data": {**it["data"], "version": it["version"]}}).encode(), {}
        if rows is None:
            return 404, b"Not found", {}
        start, limit = int(q.get("start", 0)), int(q.get("limit", 25))
        return 200, json.dumps(rows[start:start + limit]).encode(), {"Total-Results": str(len(rows)),
                                                                     "Last-Modified-Version": str(self.version)}

    def write(self, path, heads, body, method="POST"):
        """A write: its key and server checked, as Zotero does."""
        # The upload's own address needs neither: its key is in it.
        if heads.get("Zotero-Server-ID") != "SRVTEST1" and not path.startswith("/api/local/uploads/"):
            return 428, b"", {}
        if path == "/api/local/authorize":
            self.authorized += 1
            if self.deny:
                return 403, b'{"denied": true}', {}
            return 200, json.dumps({"key": "K" * 32, "remember": True}).encode(), {}
        if heads.get("Zotero-API-Key") != "K" * 32 and not path.startswith("/api/local/uploads/"):
            return 401, b"", {}
        if not path.startswith("/api/local/uploads/"):
            self.written.append(path)
        if path == "/api/users/0/items" and json.loads(body)[0].get("itemType") != "attachment":
            doc = json.loads(body)[0]
            key = f"ITEMNW{len(self.tops):02d}"
            self.tops.append({"key": key, "version": self.version + 1, "meta": {"parsedDate": doc.get("date", "")},
                              "data": {**doc, "key": key}})
            self.version += 1
            return 200, json.dumps({"success": {"0": key}, "successful": {}, "failed": {}}).encode(), {}
        if path == "/api/users/0/items":
            doc = json.loads(body)[0]
            key = f"ATTNEW{len(self.atts):02d}"
            self.atts.append(att(key, doc["parentItem"], doc["filename"], url=doc.get("url", "")))
            self.version += 1
            return 200, json.dumps({"success": {"0": key}, "successful": {"0": {"key": key, "version": self.version}},
                                    "failed": {}}).encode(), {}
        if path.startswith("/api/users/0/items/") and path.endswith("/file"):
            key = path.split("/")[-2]
            form = dict(urllib.parse.parse_qsl(body.decode()))
            if "upload" in form:
                up = self.uploads.pop(form["upload"])
                a = next(x for x in self.atts if x["key"] == key)
                a["data"].update(md5=up["md5"], filename=up["filename"])
                dest = self.data / "storage" / key / up["filename"]
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(up["bytes"])
                self.version += 1
                return 204, b"", {"Last-Modified-Version": str(self.version)}
            uk = f"up{len(self.uploads)}"
            self.uploads[uk] = {**form, "key": key, "bytes": None}
            return 200, json.dumps({"url": f"{self.base}/local/uploads/{uk}", "contentType": "application/pdf",
                                    "prefix": "", "suffix": "", "uploadKey": uk}).encode(), {}
        if method == "PATCH":
            it = next((t for t in self.tops if t["key"] == path.rsplit("/", 1)[1]), None)
            if not it:
                return 404, b"", {}
            if heads.get("If-Unmodified-Since-Version") != str(it["version"]):
                return 412, b"", {}
            change = json.loads(body)
            self.patched.append((it["key"], change, heads.get("If-Unmodified-Since-Version")))
            it["data"].update(change)
            self.version += 1
            it["version"] = self.version
            return 204, b"", {"Last-Modified-Version": str(self.version)}
        if method == "DELETE":
            key = path.rsplit("/", 1)[1]
            self.deleted.append((key, heads.get("If-Unmodified-Since-Version") or ""))
            self.atts = [a for a in self.atts if a["key"] != key]
            self.version += 1
            return 204, b"", {"Last-Modified-Version": str(self.version)}
        if path.startswith("/api/local/uploads/"):
            uk = path.rsplit("/", 1)[1]
            if self.upload_code:
                return self.upload_code, b"", {}
            if hashlib.md5(body).hexdigest() != self.uploads[uk]["md5"]:
                return 400, b"", {}
            self.uploads[uk]["bytes"] = body
            return 201, b"", {}
        return 404, b"", {}


def serve(world: World) -> str:
    class H(http.server.BaseHTTPRequestHandler):
        def reply(self, code, body, heads, kind="application/json"):
            self.send_response(code)
            for k, v in heads.items():
                self.send_header(k, v)
            self.send_header("Content-Type", kind)
            self.send_header("Zotero-Server-ID", "SRVTEST1")
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            u = urllib.parse.urlparse(self.path)
            if u.path.startswith("/web/"):
                name = u.path[5:]
                got = world.web.get(name)
                if got is None:
                    return self.reply(404, b"", {}, "text/html")
                if got == 403:
                    return self.reply(403, b"<html>sign in</html>", {}, "text/html")
                if got == "short":
                    # A chunk said to be longer than what comes before the
                    # connection closes: http.client's IncompleteRead.
                    return self.reply(200, b"3e8\r\n%PDF-1.4 cut", {"Transfer-Encoding": "chunked"}, "application/pdf")
                return self.reply(200, got, {}, "application/pdf" if got[:4] == b"%PDF" else "text/html")
            if u.path.startswith("/openalex/works/doi:"):
                doi = urllib.parse.unquote(u.path.split("doi:", 1)[1])
                world.asked_free.append(doi)
                got = world.free.get(doi)
                if not got:
                    return self.reply(404, b"{}", {})
                return self.reply(200, json.dumps({"best_oa_location": {"pdf_url": got}, "oa_locations": [{"pdf_url": got}]}).encode(), {})
            if u.path == "/epmc/search":
                q = dict(urllib.parse.parse_qsl(u.query))["query"]
                hit = {"pmcid": "PMC1234567", "fullTextUrlList": {"fullTextUrl": [
                    {"documentStyle": "html", "availabilityCode": "OA", "url": "x"},
                    {"documentStyle": "pdf", "availabilityCode": "S", "url": "paid"}]}} if "10.1234/free.2020" in q else {}
                return self.reply(200, json.dumps({"resultList": {"result": [hit] if hit else []}}).encode(), {})
            if u.path.startswith("/doi/"):
                doi = urllib.parse.unquote(u.path[5:])
                got = world.dois.get(doi.lower())
                if got is None or "csl+json" not in (self.headers.get("Accept") or ""):
                    return self.reply(404, b"<html>DOI Not Found</html>", {}, "text/html")
                return self.reply(200, json.dumps(got).encode(), {}, "application/vnd.citationstyles.csl+json")
            if u.path in ("/api", "/api/"):
                return self.reply(200, b"Nothing to see here.", {}, "text/plain")
            code, body, heads = world.library(u.path, dict(urllib.parse.parse_qsl(u.query)))
            self.reply(code, body, heads)

        def do_POST(self):
            body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
            code, out, heads = world.write(urllib.parse.urlparse(self.path).path, self.headers, body)
            self.reply(code, out, heads)

        def do_PATCH(self):
            body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
            code, out, rheads = world.write(urllib.parse.urlparse(self.path).path, self.headers, body, "PATCH")
            self.reply(code, out, rheads)

        def do_DELETE(self):
            code, out, rheads = world.write(urllib.parse.urlparse(self.path).path, self.headers, b"", "DELETE")
            self.reply(code, out, rheads)

        def log_message(self, *a):
            pass

    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return f"http://127.0.0.1:{srv.server_address[1]}"


def pdf_bytes(tmp: pathlib.Path, name: str, lines: list[str]) -> bytes:
    p = tmp / "make" / name
    pdf(p, [lines] if lines else [[]])
    return p.read_bytes()


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-getpdf-"))
    vault, data, dl = tmp / "vault", tmp / "Zotero", tmp / "Downloads"
    (vault / "human" / "Daily").mkdir(parents=True)
    projs = vault / "agents" / "longhand" / "knowledge" / "projects"
    projs.mkdir(parents=True)
    (projs / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
    dl.mkdir()
    filler = ["Abstract. " + "Products that adapt to changing needs are studied here at length. " * 4] * 3
    web = {"lost.pdf": pdf_bytes(tmp, "lost.pdf", ["Modularity in adaptable", "machines", *filler]),
           "landing": b"",
           "land.pdf": pdf_bytes(tmp, "land.pdf", ["Landing pages and their papers", *filler]),
           "wall": 403,
           "wrong.pdf": pdf_bytes(tmp, "wrong.pdf", ["Something else entirely about bridges", *filler]),
           "scan.pdf": pdf_bytes(tmp, "scan.pdf", []),
           "deny.pdf": pdf_bytes(tmp, "deny.pdf", ["Denied", *filler]),
           "free.pdf": pdf_bytes(tmp, "free.pdf", ["Free to read somewhere else", *filler])}
    world = World(data, web)
    base = serve(world)
    world.base = base + "/api"
    web["landing"] = (b'<html><head><meta name="citation_title" content="Landing">'
                      b'<meta name="citation_pdf_url" content="/web/land.pdf"></head><body>Sign in for more</body></html>')
    for t in world.tops + world.atts:
        if str(t["data"].get("url", "")).startswith("WEB/"):
            t["data"]["url"] = base + "/web/" + t["data"]["url"][4:]
    (tmp / "xdg").mkdir()
    (tmp / "xdg" / "user-dirs.dirs").write_text(f'XDG_DOWNLOAD_DIR="{dl}"\n')
    cfg = {"vault": str(vault), "daily": {"dir": "human/Daily"}, "zotero": {"url": world.base, "dir": str(data)}}
    (tmp / "config.json").write_text(json.dumps(cfg))
    env = dict(os.environ, XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(tmp / "xdg"),
               LONGHAND_CONFIG=str(tmp / "config.json"), TMPDIR=str(tmp / "t"),
               no_proxy="127.0.0.1,localhost", NO_PROXY="127.0.0.1,localhost",
               LONGHAND_OPENALEX_URL=base + "/openalex", LONGHAND_EUROPEPMC_URL=base + "/epmc")
    world.free["10.1234/free.2020"] = base + "/web/free.pdf"
    (tmp / "t").mkdir()

    def run(*args):
        r = subprocess.run([sys.executable, str(READ), *args], capture_output=True, text=True, env=env, timeout=120)
        assert r.returncode == 0, r.stderr
        return json.loads(r.stdout)

    # ------------------------------------------------ is it this paper
    it = {"title": "Modularity in adaptable machines", "doi": "10.1/x.2021"}
    check(getpdf.matches("x " * 200 + "MODULARITY IN ADAPT- ABLE MACHINES", it) in ("yes", "unsure"), "a title broken at a line's end still counts")
    check(getpdf.matches("doi: 10.1/X.2021 " + "y " * 10, it) == "yes", "its DOI on the page: it")
    check(getpdf.matches("", it) == "unsure", "no words (a scan): unsure")
    check(getpdf.matches("bridges and rivers " * 40, it) == "no", "plenty of words, none of its title: another paper")

    # ------------------------------------------------ Zotero closed: said, not a traceback
    r = subprocess.run([sys.executable, str(READ), "zotero-get", "--item", "ITEMLOST"], capture_output=True, text=True,
                       env=dict(env, LONGHAND_ZOTERO_URL="http://127.0.0.1:9/api"), timeout=60)
    check(r.returncode == 0 and "Zotero is not open" in r.stdout and "Traceback" not in r.stderr,
          f"Zotero closed: zotero-get says so ({r.stdout.strip() or r.stderr[-200:]})")

    # ------------------------------------------------ a lost PDF, at its saved address
    got = run("zotero-get", "--item", "ITEMLOST")
    check(got["state"] == "here" and got["attachment"] == "ATTLOSTX", f"a lost PDF: fetched and put into Zotero ({got})")
    check(world.written == ["/api/users/0/items/ATTLOSTX/file", "/api/users/0/items/ATTLOSTX/file"],
          f"…into the attachment Zotero lost the file of, not a second one ({world.written})")
    check(got["pdf"].endswith("/storage/ATTLOSTX/Jensen - 2021 - Modularity in adaptable machines.pdf") and pathlib.Path(got["pdf"]).is_file(),
          f"…and is a PDF here, named as Zotero names one ({got['pdf']})")
    check(world.authorized == 1 and (tmp / "state" / "longhand" / "zotero-key.json").is_file(), "…Zotero asked once, its \"Always Allow\" kept")
    # Windows has no such mode bits (a file in the profile is the person's).
    check(os.name == "nt" or ((tmp / "state" / "longhand" / "zotero-key.json").stat().st_mode & 0o777) == 0o600,
          "…readable by the person alone")
    papers = run("papers", "--tag", "adaptable")["papers"]
    row = next(p for p in papers if (p.get("zotero") or {}).get("item") == "ITEMLOST")
    check(row["pdf"] == got["pdf"], f"…and the project has it on its Shelf ({row['pdf'] or row['zotero'].get('state')})")

    # ------------------------------------------------ a landing page that names its PDF
    world.written.clear()
    got = run("zotero-get", "--item", "ITEMLAND")
    check(got["state"] == "here" and world.written[0] == "/api/users/0/items" and pathlib.Path(got["pdf"]).is_file(),
          f"a landing page: the PDF it names, on a new attachment ({got}, {world.written})")
    check(world.authorized == 1, "…asked no more: the key kept")

    # ------------------------------------------------ the file refused: no empty attachment left (2026-12-09 review)
    world.upload_code = 500
    n_atts = len(world.atts)
    world.tops.append(item("ITEMUPNO", "Landing pages and their papers", url=base + "/web/landing"))
    world.version += 1
    got = run("zotero-get", "--item", "ITEMUPNO")
    made = [k for k, _ in world.deleted]
    check(got["state"] == "failed" and len(world.atts) == n_atts and made and made[0].startswith("ATTNEW")
          and world.deleted[0][1].isdigit(), f"its bytes refused: the attachment made for it taken away again ({got['state']}, {world.deleted})")
    world.upload_code = 0
    world.tops.pop()
    world.version += 1

    # ------------------------------------------------ a sign-in: the browser, then Downloads
    got = run("zotero-get", "--item", "ITEMWALL")
    check(got["state"] == "browser" and got["url"].endswith("/web/wall") and "turned Longhand away (it answered 403)" in got["say"],
          f"a sign-in: the person's browser, at the address ({got})")
    lib = {"pdfs": {"A": {"item": "I", "synced": False, "path": "", "url": "https://europepmc.org/articles/pmc5570450?pdf=render"}}}
    it = {"pdfs": ["A"], "doi": "10.1177/1740774512461859", "url": ""}
    check(getpdf.page_of(lib, it) == "https://pmc.ncbi.nlm.nih.gov/articles/PMC5570450/"
          and "https://europepmc.org/backend/ptpmcrender.fcgi?accid=PMC5570450&blobtype=pdf" in getpdf.addresses(lib, it),
          "a paper in PubMed Central: its other PDF addresses tried, its PMC page for the person")
    check(getpdf.page_of({"pdfs": {}}, {"pdfs": [], "doi": "10.1/x", "url": ""}) == "https://doi.org/10.1/x", "…else the article's page, by its DOI")
    got = run("zotero-get", "--item", "ITEMWRNG")
    check(got["state"] == "no" and not any("ITEMWRNG" in w for w in world.written), f"another paper's PDF: never filed ({got['state']})")
    got = run("zotero-get", "--item", "ITEMSCAN")
    kept = pathlib.Path(got.get("file", ""))
    check(got["state"] == "unsure" and kept.is_file(), f"a scan with no words: asked first, kept meanwhile ({got['state']})")
    check(kept.parent == tmp / "state" / "longhand" / "unsure" and (os.name == "nt" or (kept.parent.stat().st_mode & 0o077) == 0),
          f"…in Longhand's own folder only the person reads, not a name guessed in /tmp ({kept})")
    got = run("zotero-get", "--item", "ITEMSCAN", "--file", str(kept), "--sure")
    check(got["state"] == "here" and not kept.exists(), f"…said to be it: in Zotero, the kept one gone ({got['state']})")

    since = time.time() - 1
    check(run("zotero-wait", "--item", "ITEMDOWN", "--since", str(since)) == {}, "Downloads, nothing new: nothing")
    (dl / "old.pdf").write_bytes(web["wrong.pdf"])
    mine = dl / "fulltext (3).pdf"
    pdf(mine, [["Downloaded by hand at last", "doi:10.1/down.2021", *filler]])
    # Still downloading (2026-12-09 review): Firefox's empty PDF beside its
    # .part, or half a PDF just written, is not read, nor asked about.
    whole = mine.read_bytes()
    mine.write_bytes(b"")
    (dl / (mine.name + ".part")).write_bytes(whole[:len(whole) // 2])
    check(run("zotero-wait", "--item", "ITEMDOWN", "--since", str(since)) == {}, "…still downloading (a .part beside it): not yet")
    (dl / (mine.name + ".part")).unlink()
    mine.write_bytes(whole[:len(whole) // 2])
    check(run("zotero-wait", "--item", "ITEMDOWN", "--since", str(since)) == {}, "…half of it written: not yet")
    mine.write_bytes(whole)
    found = run("zotero-wait", "--item", "ITEMDOWN", "--since", str(since))
    check(found == {"file": str(mine), "match": "yes"}, f"…the paper downloaded: found by its words, not another ({found})")
    seen = json.loads((tmp / "state" / "longhand" / "zotero-wait.json").read_text())
    check(str(dl / "old.pdf") in seen.get("ITEMDOWN", {}), f"…the other paper's PDF not read again while it is unchanged ({seen})")
    got = run("zotero-get", "--item", "ITEMDOWN", "--file", found["file"], "--move")
    check(got["state"] == "here" and not mine.exists() and (dl / "old.pdf").exists(),
          f"…put into Zotero and moved out of Downloads, nothing else touched ({got['state']})")

    # ------------------------------------------------ a free copy, by its DOI
    r = subprocess.run([sys.executable, str(READ), "zotero-get", "--progress", "--item", "ITEMFREE"],
                       capture_output=True, text=True, env=env, timeout=120)
    lines = [json.loads(x) for x in r.stdout.splitlines() if x.strip()]
    got = lines[-1]
    check(got["state"] == "here" and pathlib.Path(got["pdf"]).is_file() and world.asked_free[-1] == "10.1234/free.2020",
          f"no address of its own: a free copy found by its DOI, into Zotero ({got['state']}, {world.asked_free})")
    steps = [x.get("step") for x in lines[:-1]]
    check(steps[:3] == ["find", "fetch", "check"] and lines[1]["host"] == "127.0.0.1",
          f"…said as it goes: looking for a free copy, then getting it ({steps})")
    os.environ.update(LONGHAND_OPENALEX_URL=base + "/openalex", LONGHAND_EUROPEPMC_URL=base + "/epmc",
                      no_proxy="127.0.0.1,localhost", NO_PROXY="127.0.0.1,localhost")
    free = getpdf.free_copies({}, "10.1234/free.2020")
    check(free == {"pdfs": [base + "/web/free.pdf"], "pmc": "PMC1234567", "page": ""},
          f"…OpenAlex's PDF, Europe PMC's PubMed Central id, never a paid or HTML copy ({free})")
    # A page naming a file of this computer as its PDF: never read (2026-12-09 review).
    secret = tmp / "make" / "lost.pdf"
    web["filemeta"] = f'<meta name="citation_pdf_url" content="file://{secret}">'.encode()
    try:
        getpdf.fetch(base + "/web/filemeta", tmp / "t" / "stolen.pdf")
        took = True
    except getpdf.Failed as e:
        took = False
        said = e.say
    check(not took and not (tmp / "t" / "stolen.pdf").exists() and "not on the web" in said,
          "a page naming file:///… as its PDF: refused, nothing of this computer read")
    n = len(world.asked_free)
    check(getpdf.free_copies({"zotero": {"freeCopies": False}}, "10.1234/free.2020") == {"pdfs": [], "pmc": "", "page": ""} and len(world.asked_free) == n,
          "…turned off: no DOI sent anywhere")

    # ------------------------------------------------ all of To get, one key (2026-12-08)
    # Five at once: two the web gives, one behind a sign-in, one Zotero
    # keeps on another computer (never fetched: a second copy), one already
    # here; the library read once, Zotero written one at a time.
    for k, title, name in (("ITEMBAT1", "Batch one about gearboxes", "b1.pdf"), ("ITEMBAT2", "Batch two about hinges", "b2.pdf")):
        web[name] = pdf_bytes(tmp, name, [title, *filler])
        world.tops.append(item(k, title))
        world.atts.append(att("ATT" + k[4:] + "X", k, title + ".pdf", url=base + "/web/" + name))
    world.tops.append(item("ITEMBATW", "Batch behind a wall"))
    world.atts.append(att("ATTBATWX", "ITEMBATW", "w.pdf", url=base + "/web/wall"))
    world.tops.append(item("ITEMBATE", "Batch kept elsewhere"))
    world.atts.append(att("ATTBATEX", "ITEMBATE", "e.pdf", md5="0" * 32, url=base + "/web/b1.pdf"))
    world.version += 1
    world.written.clear()
    keys = "ITEMBAT1,ITEMBAT2,ITEMBATW,ITEMBATE,ITEMLOST,ITEMGONE"
    r = subprocess.run([sys.executable, str(READ), "zotero-get-all", "--progress", "--items", keys],
                       capture_output=True, text=True, env=env, timeout=180)
    lines = [json.loads(x) for x in r.stdout.splitlines() if x.strip()]
    summary = lines[-1]
    results = {x["item"]: x for x in lines[:-1] if "state" in x}
    check(summary.get("done") and summary["here"] == 3 and summary["browser"] == 1 and summary["elsewhere"] == 1
          and summary["failed"] == 1, f"all of To get: two got, one already here, one for the browser, one left to Zotero, one gone ({summary})")
    check(results["ITEMBAT1"]["state"] == "here" and results["ITEMBAT2"]["state"] == "here"
          and (data / "storage" / "ATTBAT1X").is_dir() and (data / "storage" / "ATTBAT2X").is_dir(),
          "…each into the attachment Zotero lost the file of")
    check(results["ITEMBATW"]["state"] == "browser" and results["ITEMBATW"]["url"].endswith("/web/wall"),
          f"…the one behind a sign-in waits for the person, its address kept ({results['ITEMBATW']})")
    check(results["ITEMBATE"]["state"] == "elsewhere" and not any("ATTBATEX" in w for w in world.written),
          "…the one Zotero keeps on another computer is not fetched (no second copy)")
    check(results["ITEMLOST"]["state"] == "here" and results["ITEMGONE"]["state"] == "failed", "…already here: said; gone from Zotero: said")
    steps = [x for x in lines if "step" in x]
    check(steps and all(x.get("item") in ("ITEMBAT1", "ITEMBAT2", "ITEMBATW") for x in steps)
          and {"fetch", "check", "add"} <= {x["step"] for x in steps if x["item"] == "ITEMBAT1"},
          f"…each step said with its paper, for its row ({[(x['item'], x['step']) for x in steps][:6]})")
    check(world.authorized == 1, "…Zotero asked nothing more: the key kept")

    # ------------------------------------------------ a .bib in the project's folder (2026-12-08)
    # Pedro's pick: its papers are the project's; one with no PDF in the
    # vault and an address or DOI is To get, saved beside the .bib, in the
    # folder its others' PDFs are in, named by its key. No Zotero needed.
    adapt = vault / "projects" / "adapt"
    (adapt / "papers").mkdir(parents=True)
    pdf(adapt / "papers" / "have2019.pdf", [["Already here", *filler]])
    web["bibok.pdf"] = pdf_bytes(tmp, "bibok.pdf", ["Bib paper about axles", *filler])
    web["bibtwo.pdf"] = pdf_bytes(tmp, "bibtwo.pdf", ["Second bib paper about levers", *filler])
    (adapt / "references.bib").write_text(
        "@article{have2019,\n  title = {Already here},\n  author = {Moser, A.},\n  year = {2019}\n}\n"
        f"@article{{jensen2021bib,\n  title = {{Bib paper about axles}},\n  author = {{Jensen, B.}},\n  year = {{2021}},\n  url = {{{base}/web/bibok.pdf}}\n}}\n"
        f"@article{{jensen2022two,\n  title = {{Second bib paper about levers}},\n  author = {{Jensen, B.}},\n  year = {{2022}},\n  url = {{{base}/web/bibtwo.pdf}}\n}}\n"
        "@book{ref2020none,\n  title = {Only a reference},\n  author = {Roe, C.},\n  year = {2020}\n}\n"
        "@article{dupzot,\n  title = {Modularity in adaptable machines},\n  author = {Jensen, A.},\n  year = {2021}\n}\n")
    papers = run("papers", "--tag", "adaptable", "--dir", "projects/adapt")["papers"]
    bib = {p["zotero"]["item"]: p for p in papers if (p.get("zotero") or {}).get("source") == "bib"}
    check(sorted(bib) == ["bib:jensen2021bib", "bib:jensen2022two", "bib:ref2020none"],
          f"the .bib's papers with no PDF here are the project's; one Zotero has, and one here, not again ({sorted(bib)})")
    check(bib["bib:jensen2021bib"]["zotero"]["group"] == "get" and bib["bib:ref2020none"]["zotero"]["group"] == "refs",
          "…with an address: To get; with nothing: a reference")
    got = run("zotero-get", "--item", "bib:jensen2021bib")
    check(got["state"] == "here" and got["pdf"] == "projects/adapt/papers/jensen2021bib.pdf" and (vault / got["pdf"]).is_file(),
          f"Enter: its PDF saved beside the .bib, where its others are, named by its key ({got})")
    r = subprocess.run([sys.executable, str(READ), "zotero-get-all", "--items", "bib:jensen2022two,bib:ref2020none"],
                       capture_output=True, text=True, env=env, timeout=120)
    summary = json.loads(r.stdout.splitlines()[-1])
    check(summary["saved"] == 1 and summary["here"] == 0 and summary["browser"] == 1 and (adapt / "papers" / "jensen2022two.pdf").is_file(),
          f"…and with all of To get, Zotero or not ({summary})")
    papers = run("papers", "--tag", "adaptable", "--dir", "projects/adapt")["papers"]
    check(any(p["pdf"] == "projects/adapt/papers/jensen2021bib.pdf" for p in papers)
          and not any((p.get("zotero") or {}).get("item") == "bib:jensen2021bib" for p in papers),
          "…then it is one of the folder's PDFs, on the Shelf")

    # A key that names another folder is not followed out of the vault (2026-12-09 review).
    stray = tmp / "t" / "stray.pdf"
    stray.write_bytes(web["bibok.pdf"])
    for ck in ("../../../escaped", "a/b"):
        try:
            getpdf.into_vault(cfg, {"citekey": ck, "bib": "projects/adapt/references.bib"}, stray)
            moved = True
        except getpdf.Failed:
            moved = False
        check(not moved and stray.is_file() and not (tmp / "escaped.pdf").exists(), f"a .bib key {ck!r}: no PDF written outside its folder")
    check(getpdf.file_name({"authors": "../Evil/Author et al.", "year": "2021", "title": "A/B: c"}, stray) == "Evil Author - 2021 - A B c.pdf",
          "a PDF's name for Zotero: no folder in it, from its author or its title")

    # ------------------------------------------------ Zotero says no
    (tmp / "state" / "longhand" / "zotero-key.json").unlink()
    world.deny = True
    world.tops.append(item("ITEMDENY", "Denied", url=base + "/web/deny.pdf"))
    world.version += 1
    r = subprocess.run([sys.executable, str(READ), "zotero-get", "--progress", "--item", "ITEMDENY"],
                       capture_output=True, text=True, env=env, timeout=120)
    lines = [json.loads(x) for x in r.stdout.splitlines() if x.strip()]
    got = lines[-1]
    check(got["state"] == "refused" and "not to let Longhand" in got["say"], f"Zotero's Deny: said, nothing written ({got})")
    check([x.get("step") for x in lines[:-1]] == ["fetch", "check", "ask"] and lines[0]["host"] == "127.0.0.1",
          f"…each step said as it starts, Zotero's question among them, for the card ({lines[:-1]})")

    # A body cut short (the connection dropped): said, never a traceback.
    web["cut.pdf"] = "short"
    try:
        getpdf._get(base + "/web/cut.pdf")
        said = "no error"
    except getpdf.Failed as e:
        said = e.say
    check("cut short" in said, f"a download cut short is a failure said as such ({said})")
    check(getpdf.answer_json(b"[1, 2]") == {} and getpdf.answer_json(b"{cut") == {} and getpdf.answer_json(b'{"a": 1}') == {"a": 1},
          "Zotero's answer that is no JSON object is read as none")

    print("\nall ok" if not failures else f"\n{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
