"""Zotero, read where it is (agent/zotero.py, 2026-12-06): longhand-read
against a throwaway vault and a stand-in for Zotero's local API, with a
data folder holding PDFs as Zotero stores them (`storage/<KEY>/file.pdf`).

The library read once and again only when its version moves; kept for
when Zotero is closed; citation keys Zotero's own, else made and told
apart; a project's collections (by its `Zotero:` line, else by name, with
the collections inside them) on its papers; a PDF Zotero keeps marked into
a reading note known by its key, found again after Zotero renames the
file; any other PDF outside the vault never marked, and nothing moved.

Run: python3 tests/test_zotero.py
"""
import http.server
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import threading
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent
READ = ROOT / "cli" / "longhand-read"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
import projects  # noqa: E402
import zotero  # noqa: E402
from test_read import pdf  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def item(key, kind, title, creators, date, colls, **more):
    return {"key": key, "version": 1, "meta": {"parsedDate": date},
            "data": {"key": key, "itemType": kind, "title": title, "creators": creators, "date": date,
                     "collections": colls, **more}}


def att(key, parent, filename, mode="imported_file", **more):
    d = {"key": key, "itemType": "attachment", "linkMode": mode, "contentType": "application/pdf",
         "filename": filename, "title": "Full Text PDF", **more}
    if parent:
        d["parentItem"] = parent
    return {"key": key, "version": 1, "data": d}


def au(last, kind="author"):
    return {"creatorType": kind, "firstName": "A.", "lastName": last}


class Fake:
    """Zotero's local API, as much of it as Longhand asks: collections,
    top items and attachments, paged, with the library's version."""

    def __init__(self):
        self.version = 7
        self.off = False
        self.asked: list[str] = []
        self.collections = [{"key": "COLLAAAA", "data": {"key": "COLLAAAA", "name": "Adaptable Design", "parentCollection": False}},
                            {"key": "COLLBBBB", "data": {"key": "COLLBBBB", "name": "Methods", "parentCollection": "COLLAAAA"}},
                            {"key": "COLLCCCC", "data": {"key": "COLLCCCC", "name": "Elsewhere", "parentCollection": False}}]
        self.tops = [
            item("ITEMAAAA", "journalArticle", "Can Pahl and Beitz' systematic approach be a predictive model of designing?",
                 [au("Eckert"), au("Clarkson")], "2003", ["COLLAAAA"]),
            item("ITEMBBBB", "book", "The Design of Everyday Things", [au("Norman"), au("Smith"), au("Jones")], "1988", ["COLLBBBB"]),
            item("ITEMCCCC", "journalArticle", "Design as Exploration", [au("Gero")], "1996", ["COLLCCCC"],
                 citationKey="gero1996design"),
            item("ITEMDDDD", "journalArticle", "The Exploration of Design", [au("Gero")], "1996", ["COLLAAAA"]),
            item("ITEMEEEE", "journalArticle", "On design: exploring", [au("Gero")], "1996", ["COLLAAAA"],
                 extra="Citation Key: gero96on"),
            item("ITEMFFFF", "book", "A book with no PDF", [au("Simon", "editor")], "1969", ["COLLAAAA"]),
            item("ITEMHHHH", "journalArticle", "Not downloaded here", [au("Cross")], "2001", ["COLLAAAA"]),
            item("ITEMIIII", "journalArticle", "Known by its DOI", [au("Dorst")], "2011", ["COLLAAAA"], DOI="10.1016/j.destud.2011.07.006"),
            item("ITEMJJJJ", "webpage", "A saved page", [au("Ive")], "2019", ["COLLAAAA"], url="https://example.org/page"),
            item("ITEMKKKK", "book", "A linked book", [au("Alexander")], "1964", ["COLLAAAA"]),
            item("ITEMLLLL", "journalArticle", "A lost PDF", [au("Lawson")], "2005", ["COLLAAAA"]),
        ]
        self.atts = [att("ATTAAAAA", "ITEMAAAA", "Eckert and Clarkson - 2003 - Can Pahl.pdf"),
                     att("ATTBBBBB", "ITEMBBBB", "Norman - 1988 - Everyday.pdf"),
                     att("ATTCCCCC", "ITEMCCCC", "Gero - 1996 - Exploration.pdf"),
                     att("ATTDDDDD", "ITEMDDDD", "Gero - 1996 - Exploration of.pdf"),
                     att("ATTEEEEE", "ITEMEEEE", "Gero - 1996 - On design.pdf"),
                     att("ATTGGGGG", "GONEGONE", "Trashed parent.pdf"),
                     # Synced from another machine, its file never downloaded here.
                     att("ATTHHHHH", "ITEMHHHH", "Cross - 2001 - Not here.pdf", md5="0123456789abcdef0123456789abcdef"),
                     # Never synced: Zotero has only where it was saved from.
                     att("ATTLLLLL", "ITEMLLLL", "Lawson - 2005 - Lost.pdf", url="https://repo.example/lawson.pdf"),
                     att("ATTJJJJJ", "ITEMJJJJ", "page.html", mode="imported_url", contentType="text/html", url="https://example.org/page"),
                     att("ATTKKKKK", "ITEMKKKK", "", mode="linked_url", contentType="", url="https://books.example/form")]

    def answer(self, path: str, q: dict):
        if self.off:
            return 403, "Local API is not enabled", {}
        self.asked.append(path + ("?" + "&".join(f"{k}={v}" for k, v in sorted(q.items())) if q else ""))
        if path == "/api/users/0/collections":
            rows = self.collections
        elif path == "/api/users/0/items/top":
            rows = self.tops
        elif path == "/api/users/0/items" and q.get("itemType") == "attachment":
            rows = self.atts
        else:
            return 404, "Not found", {}
        start, limit = int(q.get("start", 0)), int(q.get("limit", 25))
        return 200, json.dumps(rows[start:start + limit]), {"Total-Results": str(len(rows)),
                                                            "Last-Modified-Version": str(self.version)}


def serve(fake: Fake) -> tuple[http.server.HTTPServer, str]:
    class H(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            u = urllib.parse.urlparse(self.path)
            code, body, heads = fake.answer(u.path, dict(urllib.parse.parse_qsl(u.query)))
            self.send_response(code)
            for k, v in heads.items():
                self.send_header(k, v)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(body.encode())

        def log_message(self, *a):
            pass

    srv = http.server.HTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv, f"http://127.0.0.1:{srv.server_address[1]}/api"


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-zotero-"))
    vault, data = tmp / "vault", tmp / "Zotero"
    (vault / "human" / "Daily").mkdir(parents=True)
    projs = vault / "agents" / "longhand" / "knowledge" / "projects"
    projs.mkdir(parents=True)
    (projs / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
    (projs / "thesis.md").write_text("# Thesis\n\n- Tag: `#thesis`\n- Zotero: Methods\n")
    fake = Fake()
    srv, url = serve(fake)
    texts = {"ATTAAAAA": [["Designers follow the model only loosely.", "Procedures are adapted to the task."]],
             "ATTBBBBB": [["Affordances tell what can be done."]],
             "ATTCCCCC": [["Design is exploration."]],
             "ATTDDDDD": [["Exploring the space of designs."]],
             "ATTEEEEE": [["On design, and on exploring it."]]}
    for a in fake.atts:
        if a["key"] in texts:
            pdf(data / "storage" / a["key"] / a["data"]["filename"], texts[a["key"]])
    cfg = {"vault": str(vault), "daily": {"dir": "human/Daily"}, "zotero": {"url": url, "dir": str(data)}}
    (tmp / "config.json").write_text(json.dumps(cfg))
    env = dict(os.environ, XDG_STATE_HOME=str(tmp / "state"), LONGHAND_CONFIG=str(tmp / "config.json"))
    os.environ["XDG_STATE_HOME"] = str(tmp / "state")

    def run(*args, ok=True):
        r = subprocess.run([sys.executable, str(READ), *args], capture_output=True, text=True, env=env)
        if ok:
            assert r.returncode == 0, r.stderr
            return json.loads(r.stdout)
        return r

    # ---------------------------------------------------- the library
    zotero.forget()
    lib, state = zotero.library(cfg)
    check(state == "on" and lib["version"] == "7", f"the library is read from the local API, with its version ({state})")
    items = lib["items"]
    check(set(items) == {"ITEMAAAA", "ITEMBBBB", "ITEMCCCC", "ITEMDDDD", "ITEMEEEE", "ITEMFFFF", "ITEMHHHH", "ITEMIIII", "ITEMJJJJ", "ITEMKKKK", "ITEMLLLL"},
          "every item is there, the trashed one's PDF left out")
    check("ATTGGGGG" not in lib["pdfs"], "…a PDF whose paper is not in the library is not one of its PDFs")
    check(items["ITEMAAAA"]["label"] == "Eckert and Clarkson 2003" and items["ITEMBBBB"]["label"] == "Norman et al. 1988",
          f"labels as the vault's .bib names give them ({items['ITEMAAAA']['label']}, {items['ITEMBBBB']['label']})")
    check(items["ITEMFFFF"]["label"] == "Simon 1969", "…an edited book's by its editor")
    check(items["ITEMAAAA"]["citekey"] == "eckert2003can" and items["ITEMBBBB"]["citekey"] == "norman1988design",
          f"citation keys made as surname, year, the title's first word that says something ({items['ITEMAAAA']['citekey']}, {items['ITEMBBBB']['citekey']})")
    check(items["ITEMCCCC"]["citekey"] == "gero1996design" and items["ITEMEEEE"]["citekey"] == "gero96on",
          "…Zotero's own key kept, and one in Extra (Better BibTeX's)")
    check(items["ITEMDDDD"]["citekey"] == "gero1996exploration", f"…a made key never one Zotero has ({items['ITEMDDDD']['citekey']})")
    same = {**items["ITEMDDDD"], "citekey": ""}
    two = {"X1": dict(same), "X2": dict(same)}
    zotero.keys_given(two)
    check([two["X1"]["citekey"], two["X2"]["citekey"]] == ["gero1996exploration", "gero1996explorationa"],
          f"…the same key made twice told apart by a letter ({two['X1']['citekey']}, {two['X2']['citekey']})")
    p = lib["pdfs"]["ATTAAAAA"]["path"]
    # With `/` on every system, as the page names files.
    check(p == (data / "storage" / "ATTAAAAA" / "Eckert and Clarkson - 2003 - Can Pahl.pdf").as_posix(),
          f"a stored PDF is where Zotero stores it ({p})")

    asked = len(fake.asked)
    zotero.forget()
    zotero.library(cfg)
    check(len(fake.asked) == asked + 1, f"read again with the version unchanged: one small question, the rest kept ({fake.asked[asked:]})")
    fake.version = 8
    fake.tops[0]["data"]["title"] = "Can Pahl and Beitz' systematic approach be a predictive model of designing? (2nd)"
    zotero.forget()
    lib, _ = zotero.library(cfg)
    check(lib["version"] == "8" and lib["items"]["ITEMAAAA"]["title"].endswith("(2nd)"), "…the version moved: read whole again")

    fake.off = True
    zotero.forget()
    lib, state = zotero.library(cfg)
    check(state == "api-off" and lib and lib["version"] == "8", f"the local API not allowed: said so, the library kept is used ({state})")
    fake.off = False
    zotero.forget()
    lib, state = zotero.library({**cfg, "zotero": {"url": "http://127.0.0.1:9/api", "dir": str(data)}})
    check(state == "closed" and lib and lib["version"] == "8", f"Zotero closed: said so, the library kept is used ({state})")
    zotero.forget()
    check(zotero.library({**cfg, "zotero": {"enabled": False}}) == (None, "off"), "turned off: never asked")
    zotero.forget()

    # ------------------------------------------------------ projects
    old = "# Thesis\n\n- Tag: `#thesis`\n- Zotero: Methods; Adaptable Design\n- Docs: projects/thesis/docs\n"
    kept = projects.keep_identity(old, "# Thesis!\n\n- Tag: `#thesis`\n- Read Norman.\n", "thesis")
    check("- Zotero: Methods; Adaptable Design" in kept and "- Docs: projects/thesis/docs" in kept,
          f"the agent's rewrite of a project keeps its Zotero line ({kept!r})")
    check(projects.zotero_of(old) == ["Methods", "Adaptable Design"], "…which names its collections, ; between")

    st = run("zotero")
    by = {c["name"]: c for c in st["collections"]}
    check(st["state"] == "on" and st["items"] == 11 and st["pdfs"] == 7, f"`zotero`: its state and size ({st['state']}, {st['items']}, {st['pdfs']})")
    check(by["Adaptable Design"]["projects"] == ["adaptable"] and by["Adaptable Design / Methods"]["projects"] == ["thesis"]
          and by["Elsewhere"]["projects"] == [], f"…each collection with the project it feeds: by name, or by the `Zotero:` line ({by})")
    check(st["here"] == 5 and by["Adaptable Design"]["here"] == 4, f"…and how many of its PDFs are on this computer ({st['here']})")
    check(by["Adaptable Design"]["papers"] == 10, f"…a collection's papers: every item in it and inside it, whatever it has ({by['Adaptable Design']['papers']})")

    got = run("papers", "--tag", "adaptable")["papers"]
    names = sorted(r["name"] for r in got if r["pdf"])
    check(names == ["Eckert and Clarkson 2003", "Gero 1996", "Gero 1996", "Norman et al. 1988"],
          f"a project named as a collection has its papers, those inside it too, none whose PDF is not on this computer ({names})")
    row = next(r for r in got if r["name"] == "Eckert and Clarkson 2003")
    check(row["kind"] == "paper" and row["cite"]["title"].startswith("Can Pahl") and row["zotero"]["citekey"] == "eckert2003can"
          and not row["missing"] and row["note"] == "", f"…each a paper, cited as Zotero has it, not begun ({row})")
    away = {r["zotero"]["item"]: r for r in got if not r["pdf"]}
    check(set(away) == {"ITEMFFFF", "ITEMHHHH", "ITEMIIII", "ITEMJJJJ", "ITEMKKKK", "ITEMLLLL"},
          f"…and every other paper of it, the PDF not here to read ({sorted(away)})")
    st_of = {k: (r["zotero"]["state"], r["zotero"]["open"]) for k, r in away.items()}
    check(st_of["ITEMHHHH"] == ("elsewhere", "zotero://open-pdf/library/items/ATTHHHHH"),
          f"…a PDF Zotero has not downloaded here: opened in Zotero, which fetches it ({st_of['ITEMHHHH']})")
    check(st_of["ITEMLLLL"] == ("lost", "https://repo.example/lawson.pdf"),
          f"…a PDF Zotero never had the file of (no md5): where it was saved from, not Zotero ({st_of['ITEMLLLL']})")
    check(st_of["ITEMIIII"] == ("doi", "https://doi.org/10.1016/j.destud.2011.07.006"), f"…a DOI only: doi.org ({st_of['ITEMIIII']})")
    check(st_of["ITEMJJJJ"] == ("page", "https://example.org/page"), f"…a saved web page: where it was saved from ({st_of['ITEMJJJJ']})")
    check(st_of["ITEMKKKK"] == ("link", "https://books.example/form"), f"…a link: itself ({st_of['ITEMKKKK']})")
    check(st_of["ITEMFFFF"] == ("none", "zotero://select/library/items/ITEMFFFF"), f"…nothing: the item in Zotero ({st_of['ITEMFFFF']})")
    r = away["ITEMIIII"]
    check(r["name"] == "Dorst 2011" and r["zotero"]["say"] == "DOI only" and r["cite"]["title"] == "Known by its DOI" and r["zotero"]["citekey"] == "dorst2011known",
          f"…each named and cited as Zotero has it, saying what it has ({r['name']}, {r['zotero']['say']})")
    groups = {k: r["zotero"]["group"] for k, r in away.items()}
    check(groups == {"ITEMHHHH": "get", "ITEMLLLL": "get", "ITEMIIII": "refs", "ITEMJJJJ": "refs", "ITEMKKKK": "refs", "ITEMFFFF": "refs"},
          f"…grouped by what can be done next: a PDF to get, else a reference ({groups})")
    check(away["ITEMHHHH"]["zotero"]["select"] == "zotero://select/library/items/ITEMHHHH" and away["ITEMHHHH"]["zotero"]["copies"] == 1,
          "…each with its place in Zotero for its card")
    # One paper Zotero has twice (by its DOI, else its title and year) is
    # one row: the entry with the most to read, the others counted.
    lib2 = {"collections": {"C": {"key": "C", "name": "C", "parent": ""}}, "pdfs": {
                "P1": {"key": "P1", "item": "D2", "path": "/nowhere/x.pdf", "synced": True, "url": ""}},
            "items": {k: {"key": k, "title": t, "year": "2009", "doi": d, "url": "", "collections": ["C"], "pdfs": pdfs,
                          "pages": [], "links": [], "authors": "Gu", "label": "Gu 2009", "citekey": "gu2009", "type": "journalArticle"}
                      for k, t, d, pdfs in [("D1", "Same paper", "10.1/SAME", []), ("D2", "Same Paper!", "10.1/same", ["P1"]),
                                            ("D3", "Same paper", "", []), ("D4", "Other", "", [])]}}
    ps = zotero.papers_in(lib2, ["C"])
    one = next(p for p in ps if "D1" in p["keys"])
    check(len(ps) == 3 and one["copies"] == 2 and one["key"] == "D2" and one["state"] == "elsewhere" and one["group"] == "get",
          f"a paper twice in Zotero: one, as its entry with a PDF, counted twice ({[(p['key'], p['copies']) for p in ps]})")
    # What to tidy in Zotero (2026-12-08, Next 2): said, never fixed.
    d3 = next(p for p in ps if p["key"] == "D3")
    check(zotero.tidy(one) == ["in Zotero twice"] and zotero.tidy(d3) == ["no DOI"]
          and zotero.tidy({"copies": 3, "authors": "", "year": "", "title": "", "type": "book"}) == ["in Zotero 3 times", "no author", "no year", "no title"]
          and zotero.tidy({"copies": 1, "authors": "Gu", "year": "2009", "title": "T", "type": "book"}) == [],
          f"what a paper's record lacks: twice, no author, year or title, no DOI for an article ({zotero.tidy(one)}, {zotero.tidy(d3)})")
    tidy = {k: r["zotero"]["tidy"] for k, r in away.items()}
    check(all(isinstance(t, list) for t in tidy.values()) and "no DOI" not in tidy["ITEMIIII"],
          f"…each paper of a project says it, for its card and the To tidy fold ({tidy})")
    got = run("papers", "--tag", "thesis")["papers"]
    check([r["name"] for r in got] == ["Norman et al. 1988"], f"a project's `Zotero:` line names its collections ({[r['name'] for r in got]})")

    # --------------------------------------------------------- marks
    paper = str(data / "storage" / "ATTAAAAA" / "Eckert and Clarkson - 2003 - Can Pahl.pdf")
    s = run("state", "--pdf", paper)
    check(s["outside"] and s["zotero"]["citekey"] == "eckert2003can" and s["zotero"]["projects"] == ["adaptable"]
          and s["name"] == "Eckert and Clarkson 2003", f"a PDF Zotero keeps: its state says so, and its project ({s['zotero']})")
    s = run("mark", "--pdf", paper, "--page", "1", "--text", "adapted to the task", "--day", "2026-12-06", "--tag", "adaptable")
    note = vault / s["note"]
    text = note.read_text()
    check(s["marks"] and s["marks"][0]["placed"], "…takes a mark, found on its page")
    check('zotero: "ATTAAAAA"' in text and 'citekey: "eckert2003can"' in text and 'zotero-item: "ITEMAAAA"' in text
          and "# Can Pahl" in text and "#adaptable" in text, f"…its reading note known by the key, with the citation key and title ({text!r})")
    check("> — [p. 1](zotero://open-pdf/library/items/ATTAAAAA?page=1) · 2026-12-06 ^h1" in text,
          "…the mark linked so Zotero opens its page")
    check(not any(ln.startswith("pdf-path") for ln in text.split("\n")) and str(data) not in text,
          "…and no path of this computer's is written in the vault")
    s = run("mark", "--pdf", paper, "--page", "1", "--text", "Designers follow", "--kind", "q", "--day", "2026-12-06")
    check([m["id"] for m in s["marks"]] == ["h2", "h1"], f"…a second, in page order ({[m['id'] for m in s['marks']]})")
    s = run("note", "--pdf", paper, "--id", "h1", "--text", "how loosely?")
    check(next(m for m in s["marks"] if m["id"] == "h1")["note"] == "how loosely?", "…a comment under a mark")

    # Zotero renames the file when the paper's details change.
    renamed = data / "storage" / "ATTAAAAA" / "Eckert - 2003 - Renamed.pdf"
    os.rename(paper, renamed)
    s = run("state", "--pdf", str(renamed))
    check(s["note"] == note.relative_to(vault).as_posix() and len(s["marks"]) == 2 and all(m["placed"] for m in s["marks"]),
          "renamed by Zotero: the same note, every mark placed")
    days = run("days")["days"]["2026-12-06"]
    check(days[0]["pdf"] == renamed.as_posix() and days[0]["name"] == "Eckert and Clarkson 2003" and days[0]["h"] == 1 and days[0]["q"] == 1,
          f"the day's reading has it, where the file is now ({days})")
    got = run("papers", "--tag", "adaptable")["papers"]
    row = [r for r in got if r["name"] == "Eckert and Clarkson 2003"]
    check(len(row) == 1 and row[0]["pdf"] == renamed.as_posix() and row[0]["h"] == 1 and row[0]["last"] == "2026-12-06",
          f"…the project's papers have it once, marked ({row})")
    r = run("move", "--pdf", str(renamed), "--to", "lit/", ok=False)
    check(r.returncode != 0 and "Zotero" in r.stderr and renamed.is_file(), f"a PDF Zotero keeps is never moved ({r.stderr.strip()})")

    # Read on the other computer: its storage folder not here, Zotero
    # closed. Its marks still count, under `zotero:<key>` (2026-12-09).
    gone = tmp / "elsewhere"
    os.rename(renamed.parent, gone)
    closed = tmp / "closed.json"
    closed.write_text(json.dumps({**cfg, "zotero": {"url": "http://127.0.0.1:9/api", "dir": str(data)}}))
    env_open = env.copy()
    env["LONGHAND_CONFIG"] = str(closed)
    days = run("days")["days"].get("2026-12-06") or []
    check([(d["pdf"], d["name"], d["h"], d["q"]) for d in days] == [("zotero:ATTAAAAA", "Eckert and Clarkson 2003", 1, 1)],
          f"not on this computer: the day's reading still has it, as the agent knows it ({days})")
    rd = run("reading", "--days", "3650")["papers"]
    check(any(p["pdf"] == "zotero:ATTAAAAA" and p["waiting"] for p in rd), f"…so does what is being read ({rd})")
    got = run("papers", "--tag", "adaptable")["papers"]
    row = [r for r in got if (r.get("zotero") or {}).get("item") == "ITEMAAAA"]
    check(len(row) == 1 and row[0]["pdf"] == "" and row[0]["h"] == 1 and row[0]["q"] == 1
          and row[0]["zotero"]["group"] == "get" and row[0]["name"] == "Eckert and Clarkson 2003",
          f"…and its project lists it once, marked, a PDF in Zotero to get ({row})")
    env.update(env_open)
    os.rename(gone, renamed.parent)

    # Any other PDF outside the vault: read, never marked.
    stray = tmp / "Downloads" / "Stray.pdf"
    pdf(stray, [["Nothing to keep here."]])
    s = run("state", "--pdf", str(stray))
    check(s["outside"] and s["zotero"] is None and s["note"] == "", "a PDF outside the vault Zotero does not keep: read")
    r = run("mark", "--pdf", str(stray), "--page", "1", "--text", "Nothing to keep", ok=False)
    check(r.returncode != 0 and "Zotero" in r.stderr, f"…never marked ({r.stderr.strip()})")
    r = run("tag", "--pdf", str(stray), "--tag", "adaptable", ok=False)
    check(r.returncode != 0, "…nor tagged")
    check(len(list((vault / "human" / "Readings").glob("*.md"))) == 1, "…no note written for it")

    # A vault PDF is as it was.
    pdf(vault / "lit" / "Own.pdf", [["A paper of the vault."]])
    s = run("mark", "--pdf", "lit/Own.pdf", "--page", "1", "--text", "paper of the vault")
    t = (vault / s["note"]).read_text()
    check("[[lit/Own.pdf#page=1|p. 1]]" in t and 'pdf-path: "lit/Own.pdf"' in t and not s["outside"] and s["zotero"] is None,
          "a PDF in the vault is marked as before")

    # ------------------------------------------------- citation keys
    ledger = vault / ".longhand" / "citekeys.json"
    pins = json.loads(ledger.read_text())["keys"] if ledger.is_file() else {}
    check(pins.get("gero1996exploration") == "ITEMDDDD" and pins.get("eckert2003can") == "ITEMAAAA" and pins.get("gero96on") == "ITEMEEEE",
          f"every key given is pinned in the vault's ledger, Zotero's own too ({sorted(pins)})")
    # Another Gero 1996 exploration paper arrives with a key that sorts
    # first, and the first's title is corrected: the keys already written
    # stay with their papers.
    fake.tops.append(item("ITEMA000", "journalArticle", "Exploration in design", [au("Gero")], "1996", ["COLLAAAA"]))
    fake.tops[3]["data"]["title"] = "Design Space Exploration"
    fake.version = 9
    zotero.forget()
    lib, _ = zotero.library(cfg)
    ks = {k: lib["items"][k]["citekey"] for k in ("ITEMDDDD", "ITEMA000")}
    check(ks == {"ITEMDDDD": "gero1996exploration", "ITEMA000": "gero1996explorationa"},
          f"a key once given never moves: not to a paper added later, nor when a title is corrected ({ks})")
    check(json.loads(ledger.read_text())["keys"].get("gero1996explorationa") == "ITEMA000", "…the new paper's key pinned too")
    # Zotero itself given a key for it later: that key wins, the old one
    # still finds the paper.
    fake.tops[3]["data"]["citationKey"] = "gero1996space"
    fake.version = 10
    zotero.forget()
    lib, _ = zotero.library(cfg)
    idx = zotero.cite_index(cfg, lib)
    check(lib["items"]["ITEMDDDD"]["citekey"] == "gero1996space" and idx["gero1996exploration"]["key"] == "ITEMDDDD"
          and idx["gero1996space"]["key"] == "ITEMDDDD", "Zotero's own key, given later, wins; the old key still finds the paper")
    # Another computer pinned a key first: its paper keeps it.
    other = json.loads(ledger.read_text())
    other["keys"]["norman1988design"] = "ITEMBBBB"
    other["keys"]["simon1969book"] = "ITEMFFFF"
    ledger.write_text(json.dumps(other))
    zotero.forget()
    lib, _ = zotero.library(cfg)
    check(lib["items"]["ITEMFFFF"]["citekey"] == "simon1969book", "a key pinned on another computer is the paper's here too")
    two = {"Y1": {**dict(items["ITEMDDDD"]), "given": "", "citekey": ""}, "Y2": {**dict(items["ITEMDDDD"]), "given": "", "citekey": ""}}
    zotero.keys_given(two, {"gero1996exploration": "Y2"})
    check([two["Y1"]["citekey"], two["Y2"]["citekey"]] == ["gero1996explorationa", "gero1996exploration"],
          f"…a pinned key is never made for another paper ({two['Y1']['citekey']}, {two['Y2']['citekey']})")

    c = run("cites")
    rows = {r["key"]: r for r in c["papers"]}
    check(c["state"] == "on" and "gero1996space" in rows and "gero1996exploration" in rows["gero1996space"]["aliases"],
          f"`cites`: one row a paper by its key, answering to its old keys ({sorted(rows)})")
    r = rows["norman1988design"]
    check(r["label"] == "Norman et al. 1988" and r["state"] == "here" and r["path"].endswith(".pdf") and rows["eckert2003can"]["projects"] == ["adaptable"],
          f"…how it is cited, its PDF here, the projects it is in ({r})")
    check(rows["norman1988design"]["projects"] == ["adaptable", "thesis"] and rows["gero1996design"]["projects"] == [],
          "…a paper in a collection inside another is in both projects; one in no project's collection is in none")
    check(rows["dorst2011known"]["state"] == "doi" and rows["dorst2011known"]["open"].startswith("https://doi.org/"),
          "…a paper with no PDF can be cited, and says where it opens")
    check([r["label"] for r in c["papers"]] == sorted((r["label"] for r in c["papers"]), key=str.casefold), "…in the order of how they are cited")

    # Several writers at once (the page's processes, get_all's threads):
    # every key pinned, none lost to the last writer (2026-12-09 review).
    side = {"vault": str(tmp / "side-vault")}
    threads = [threading.Thread(target=zotero.pin, args=(side, {f"key{n:02d}": f"ITEM{n:04d}"})) for n in range(16)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    check(len(zotero.pinned(side)) == 16, f"sixteen writers pinning at once: every key kept ({len(zotero.pinned(side))})")

    # A title in another script is a title, not nothing: two told apart (2026-12-09 review).
    a = zotero.same({"key": "A", "title": "Анализ X", "year": "2020"})
    b = zotero.same({"key": "B", "title": "Обзор X", "year": "2020"})
    check(a != b and zotero.same({"key": "C", "title": "設計の研究", "year": "2020"}) != zotero.same({"key": "D", "title": "設計の方法", "year": "2020"}),
          f"Cyrillic and Japanese titles: two papers, not one ({a}, {b})")
    check(zotero.same({"key": "E", "title": "Café design", "year": "2020"}) == "t:cafedesign:2020", "…a Latin title as before, its accents let go")
    check(zotero.annotations({"zotero": {"enabled": False}}, "ATTAAAAA") == [], "Zotero turned off: its annotations not asked for")

    srv.shutdown()
    print(f"\n{failures} failure(s)" if failures else "\nall ok")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
