"""Adding a paper by its DOI or a link (2026-12-08; agent/addpaper.py,
docs/zotero.md, "Adding a paper"): what was copied is read as a DOI, an
arXiv id or an address; doi.org's record (or the page's own DOI, else the
page) becomes a Zotero item in the project's collection, through the local
API's writes; a paper Zotero has already is never added twice (filed into
the project when it is elsewhere); and its PDF is then got as any paper's
of To get — against the stand-in for Zotero and the web of
tests/test_getpdf.py.

Run: python3 tests/test_addpaper.py
"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
READ = ROOT / "cli" / "longhand-read"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
import addpaper  # noqa: E402
from test_getpdf import World, att, item, pdf_bytes, serve  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    # ------------------------------------------------- what was copied
    w = addpaper.what
    check(w("10.1016/j.destud.2011.07.006") == {"doi": "10.1016/j.destud.2011.07.006"}
          and w("https://doi.org/10.1016/j.destud.2011.07.006.") == {"doi": "10.1016/j.destud.2011.07.006"}
          and w("doi:10.1007/s00163-019-00321-8") == {"doi": "10.1007/s00163-019-00321-8"}
          and w("https://link.springer.com/content/pdf/10.1007/s00163-019-00321-8.pdf") == {"doi": "10.1007/s00163-019-00321-8"}
          and w("https://onlinelibrary.wiley.com/doi/full/10.1002/sys.21550") == {"doi": "10.1002/sys.21550"}
          and w("https://onlinelibrary.wiley.com/doi/10.1002/sys.21550/abstract") == {"doi": "10.1002/sys.21550"},
          "a DOI, bare or inside an address, without what comes after it")
    check(w("https://arxiv.org/abs/2101.00001v2") == {"arxiv": "2101.00001"} and w("arXiv:2101.00001") == {"arxiv": "2101.00001"}
          and w("https://arxiv.org/pdf/2101.00001.pdf") == {"arxiv": "2101.00001"} and w("2101.00001") == {"arxiv": "2101.00001"},
          "an arXiv address or id")
    check(w("https://example.org/article/42") == {"url": "https://example.org/article/42"}, "any other address")
    check(w("") == {} and w("a note I was writing") == {} and w("two\nlines") == {}, "nothing a paper can be found by")
    z = addpaper.zotero_item({"type": "article-journal", "title": "Known <i>by</i> its DOI", "DOI": "10.1/x", "volume": 32,
                              "container-title": ["Design Studies"], "page": "521-532", "issued": {"date-parts": [[2011, 9]]},
                              "author": [{"family": "Dorst", "given": "Kees"}, {"literal": "The Design Group"}],
                              "publisher": "Elsevier"}, "COLLAAAA")
    check(z["itemType"] == "journalArticle" and z["title"] == "Known by its DOI" and z["publicationTitle"] == "Design Studies"
          and z["date"] == "2011-09" and z["pages"] == "521-532" and z["volume"] == "32" and z["DOI"] == "10.1/x"
          and "publisher" not in z and z["collections"] == ["COLLAAAA"]
          and z["creators"] == [{"creatorType": "author", "firstName": "Kees", "lastName": "Dorst"},
                                {"creatorType": "author", "name": "The Design Group"}],
          f"a record as a Zotero item: its type's fields only, in the project's collection ({z})")
    b = addpaper.zotero_item({"type": "book", "title": "A book", "DOI": "10.2/b", "publisher": "MIT Press"}, "C")
    check(b["itemType"] == "book" and "DOI" not in b and b["extra"] == "DOI: 10.2/b" and b["publisher"] == "MIT Press",
          f"…a type with no DOI field keeps it in Extra, as Zotero does ({b})")
    a = addpaper.zotero_item({"type": "article", "title": "Preprinted", "DOI": "10.48550/arXiv.2101.00001"}, "C")
    check(a["itemType"] == "preprint" and a["repository"] == "arXiv" and a["archiveID"] == "arXiv:2101.00001",
          f"…an arXiv preprint, its repository and id ({a})")

    # ------------------------------------------------------ into Zotero
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-addpaper-"))
    vault, data = tmp / "vault", tmp / "Zotero"
    (vault / "human" / "Daily").mkdir(parents=True)
    projs = vault / "agents" / "longhand" / "knowledge" / "projects"
    projs.mkdir(parents=True)
    (projs / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
    (projs / "lonely.md").write_text("# Lonely\n\n- Tag: `#lonely`\n")
    filler = ["Abstract. " + "Products that adapt to changing needs are studied here at length. " * 4] * 3
    web = {"reconf.pdf": pdf_bytes(tmp, "reconf.pdf", ["Reconfigurable product platforms", *filler]),
           "article": b"", "blog": b""}
    world = World(data, web)
    base = serve(world)
    world.base = base + "/api"
    world.tops.append(item("ITEMELSE", "Already in Zotero elsewhere", colls=("COLLBBBB",), DOI="10.5555/else"))
    # In Zotero, its PDF lost (an attachment whose file never was): not "in Zotero already".
    world.tops.append(item("ITEMLSTD", "Its PDF was lost", colls=("COLLBBBB",), DOI="10.5555/lost"))
    world.atts.append(att("ATTLSTDX", "ITEMLSTD", "lost.pdf"))
    world.dois["10.9999/reconf"] = {"type": "article-journal", "title": "Reconfigurable product platforms", "DOI": "10.9999/reconf",
                                 "author": [{"family": "Koren", "given": "Yoram"}], "issued": {"date-parts": [[2024]]},
                                 "container-title": "Journal of Platforms", "URL": base + "/web/article"}
    world.dois["10.5555/else"] = {"type": "article-journal", "title": "Already in Zotero elsewhere", "DOI": "10.5555/else"}
    world.dois["10.5555/lost"] = {"type": "article-journal", "title": "Its PDF was lost", "DOI": "10.5555/lost"}
    world.dois["10.7777/page"] = {"type": "paper-conference", "title": "Found on its page", "DOI": "10.7777/page",
                               "container-title": "Proceedings of Design", "author": [{"family": "Ive"}]}
    world.free["10.9999/reconf"] = base + "/web/reconf.pdf"
    web["article"] = b'<html><head><meta name="citation_doi" content="10.7777/page"><title>x</title></head></html>'
    web["blog"] = (b'<html><head><meta property="og:title" content="Notes on adaptable things">'
                   b'<meta property="og:site_name" content="A blog"></head></html>')
    cfg = {"vault": str(vault), "daily": {"dir": "human/Daily"}, "zotero": {"url": world.base, "dir": str(data)}}
    (tmp / "config.json").write_text(json.dumps(cfg))
    (tmp / "t").mkdir()
    env = dict(os.environ, XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(tmp / "xdg"),
               LONGHAND_CONFIG=str(tmp / "config.json"), TMPDIR=str(tmp / "t"),
               no_proxy="127.0.0.1,localhost", NO_PROXY="127.0.0.1,localhost", LONGHAND_DOI_URL=base + "/doi",
               LONGHAND_OPENALEX_URL=base + "/openalex", LONGHAND_EUROPEPMC_URL=base + "/epmc")

    def run(*args):
        r = subprocess.run([sys.executable, str(READ), *args], capture_output=True, text=True, env=env, timeout=120)
        assert r.returncode == 0, r.stderr
        return [json.loads(x) for x in r.stdout.splitlines() if x.strip()]

    n = len(world.tops)
    seen = run("zotero-add", "--tag", "adaptable", "--text", "https://doi.org/10.9999/reconf", "--look")[-1]
    f = seen.get("found") or {}
    check(seen.get("state") == "new" and f.get("title") == "Reconfigurable product platforms" and f.get("authors") == "Koren"
          and f.get("year") == "2024" and f.get("venue") == "Journal of Platforms" and f.get("doi") == "10.9999/reconf"
          and seen.get("collection") == "Adaptable Design" and len(world.tops) == n and not world.patched,
          f"--look: what it found and where it would go, nothing written to Zotero ({seen})")
    else_ = run("zotero-add", "--tag", "adaptable", "--text", "10.5555/else", "--look")[-1]
    check(else_.get("state") == "elsewhere" and else_.get("item") == "ITEMELSE" and isinstance(else_.get("where"), list)
          and "Adaptable Design" not in else_["where"] and len(world.tops) == n and not world.patched,
          f"--look on one Zotero has in another collection: says where, files nothing ({else_})")
    lost = run("zotero-add", "--tag", "adaptable", "--text", "10.5555/lost", "--look")[-1]
    check(lost.get("state") == "elsewhere" and lost.get("pdf") is False,
          f"--look on one whose PDF Zotero lost: its PDF still to get (2026-12-09 review; {lost.get('pdf')})")
    out = run("zotero-add", "--tag", "adaptable", "--text", "https://doi.org/10.9999/reconf", "--progress")
    got = out[-1]
    steps = [x["step"] for x in out[:-1]]
    new = next((t for t in world.tops if t["key"] == got.get("item")), None)
    check(got["state"] == "added" and new is not None and steps == ["look", "ask", "add"],
          f"a DOI: found at doi.org, added to Zotero, each step said (Zotero's dialog the first time) ({got}, {steps})")
    d = new["data"] if new else {}
    check(d.get("itemType") == "journalArticle" and d.get("title") == "Reconfigurable product platforms"
          and d.get("collections") == ["COLLAAAA"] and d.get("DOI") == "10.9999/reconf" and d.get("date") == "2024"
          and d.get("creators") == [{"creatorType": "author", "firstName": "Yoram", "lastName": "Koren"}],
          f"…as doi.org has it, into the project's collection ({d})")
    check(got["label"] == "Koren 2024" and got["title"] == "Reconfigurable product platforms", f"…named for the card ({got})")
    papers = run("papers", "--tag", "adaptable")[-1]["papers"]
    row = next((p for p in papers if (p.get("zotero") or {}).get("item") == got["item"]), None)
    check(row is not None and row["zotero"]["state"] == "doi" and row["zotero"]["citekey"] == "koren2024reconfigurable",
          f"…and it is the project's, with its key, its PDF still to get ({row and row['zotero']})")
    check((row or {}).get("zotero", {}).get("added", {}).get("how") == "added",
          f"…and said to be just added, for the project's Just added fold ({row and row['zotero'].get('added')})")
    pdf = run("zotero-get", "--item", got["item"])[-1]
    check(pdf["state"] == "here" and (data / "storage").is_dir() and any((data / "storage").rglob("*.pdf")),
          f"…its PDF then got as any paper's of To get: a free copy by its DOI ({pdf})")

    n = len(world.tops)
    again = run("zotero-add", "--tag", "adaptable", "--text", "10.9999/RECONF")[-1]
    check(again["state"] == "there" and again["item"] == got["item"] and len(world.tops) == n,
          f"the same paper again: the project has it, nothing added ({again})")
    there = run("zotero-add", "--tag", "adaptable", "--text", "10.9999/reconf", "--look")[-1]
    check(there.get("state") == "there" and there.get("item") == got["item"], f"--look on one the project has ({there})")
    filed = run("zotero-add", "--tag", "adaptable", "--text", "10.5555/else")[-1]
    check(filed["state"] == "filed" and filed["item"] == "ITEMELSE" and len(world.tops) == n
          and world.patched and world.patched[-1][0] == "ITEMELSE"
          and sorted(world.patched[-1][1]["collections"]) == ["COLLAAAA", "COLLBBBB"],
          f"one Zotero has in another collection: filed into the project's too, its other one kept ({filed}, {world.patched})")

    rec = {"type": "article-journal", "title": "Only in the record the sheet kept", "DOI": "10.4444/kept",
           "author": [{"family": "Gu"}], "issued": {"date-parts": [[2019]]}}
    kept = run("zotero-add", "--tag", "adaptable", "--text", "10.4444/kept", "--csl", json.dumps(rec))[-1]
    kd = next((t["data"] for t in world.tops if t["key"] == kept.get("item")), {})
    check(kept.get("state") == "added" and kd.get("title") == "Only in the record the sheet kept" and kept.get("collection") == "Adaptable Design",
          f"--csl: adds the record --look found, without asking doi.org again ({kept})")
    # The look's record kept by longhand-read for the add (not passed back on
    # the command line), and kept without Crossref's reference list (2026-12-09 review).
    world.dois["10.4444/looked"] = {"type": "article-journal", "title": "Looked at first", "DOI": "10.4444/looked",
                                    "reference": [{"key": f"r{i}", "unstructured": "x" * 200} for i in range(400)],
                                    "link": [{"URL": "u"}], "indexed": {"date-parts": [[2024]]}}
    lk = run("zotero-add", "--tag", "adaptable", "--text", "10.4444/looked", "--look")[-1]
    world.dois["10.4444/looked"] = {"type": "article-journal", "title": "Changed after the look", "DOI": "10.4444/looked"}
    ad = run("zotero-add", "--tag", "adaptable", "--text", "10.4444/looked")[-1]
    ld = next((t["data"] for t in world.tops if t["key"] == ad.get("item")), {})
    check("reference" not in lk["csl"] and "link" not in lk["csl"] and len(json.dumps(lk["csl"])) < 2000,
          f"the record found, without the paper's own reference list ({len(json.dumps(lk['csl']))} bytes)")
    check(ad.get("state") == "added" and ld.get("title") == "Looked at first",
          f"…and added as the look found it, without --csl ({ad}, {ld.get('title')})")
    papers = run("papers", "--tag", "adaptable")[-1]["papers"]
    fz = next((p["zotero"] for p in papers if (p.get("zotero") or {}).get("item") == "ITEMELSE"), {})
    pz = next((p["zotero"] for p in papers if (p.get("zotero") or {}).get("item") == got["item"]), {})
    check((fz.get("added") or {}).get("how") == "filed" and (pz.get("added") or {}).get("how") == "added",
          f"filed and added both said, each its way, and the PDF got since keeps it ({fz.get('added')}, {pz.get('added')})")
    page = run("zotero-add", "--tag", "adaptable", "--text", base + "/web/article")[-1]
    pd = next((t["data"] for t in world.tops if t["key"] == page.get("item")), {})
    check(page["state"] == "added" and pd.get("itemType") == "conferencePaper" and pd.get("proceedingsTitle") == "Proceedings of Design"
          and pd.get("DOI") == "10.7777/page", f"an article's page: the DOI it names, and doi.org's record ({page}, {pd})")
    blog = run("zotero-add", "--tag", "adaptable", "--text", base + "/web/blog")[-1]
    bd = next((t["data"] for t in world.tops if t["key"] == blog.get("item")), {})
    check(blog["state"] == "added" and bd.get("itemType") == "webpage" and bd.get("title") == "Notes on adaptable things"
          and bd.get("websiteTitle") == "A blog" and bd.get("url") == base + "/web/blog" and bd.get("accessDate"),
          f"a page with no DOI: a web page, by its title ({bd})")

    nothing = run("zotero-add", "--tag", "adaptable", "--text", "just some words")[-1]
    check(nothing["state"] == "nothing" and "copy a DOI or a link" in nothing["say"], f"nothing to find it by: said ({nothing})")
    unknown = run("zotero-add", "--tag", "adaptable", "--text", "10.9999/nobody")[-1]
    check(unknown["state"] == "failed" and "doi.org does not know it" in unknown["say"], f"a DOI no one has: said ({unknown})")

    # A DOI as links and sentences carry it (2026-12-09 review).
    for given, want in (("https://doi.org/10.1000/xyz123?utm_source=x#sec2", "10.1000/xyz123"),
                        ("(see 10.1016/0010-0277(91)90035-I)", "10.1016/0010-0277(91)90035-I"),
                        ("10.1016/0010-0277(91)90035-I.", "10.1016/0010-0277(91)90035-I"),
                        ("doi:10.1000/abc).", "10.1000/abc")):
        check(addpaper.what(given).get("doi") == want, f"{given!r}: the DOI {want} ({addpaper.what(given)})")
    conf = addpaper.zotero_item({"type": "paper-conference", "title": "T", "container-title": "Proc",
                                 "event": {"name": "DESIGN 2024", "location": "Dubrovnik"}}, "")
    check(conf.get("conferenceName") == "DESIGN 2024", f"Crossref's event, a dict: its name, not its text ({conf.get('conferenceName')})")
    check(run("papers", "--tag", "adaptable")[-1].get("hasZotero") is True and run("papers", "--tag", "lonely")[-1].get("hasZotero") is False,
          "`papers` says whether the project takes papers from a Zotero collection, for Alt+N's row")
    lonely = run("zotero-add", "--tag", "lonely", "--text", "10.9999/reconf")[-1]
    check(lonely["state"] == "failed" and "- Zotero:" in lonely["say"],
          f"a project with no Zotero collection: says how to link one ({lonely})")
    world.deny = True
    world.dois["10.7777/other"] = {"type": "article-journal", "title": "Another one", "DOI": "10.7777/other"}
    (tmp / "state" / "longhand" / "zotero-key.json").unlink()
    n = len(world.tops)
    refused = run("zotero-add", "--tag", "adaptable", "--text", "10.7777/other")[-1]
    check(refused["state"] == "refused" and len(world.tops) == n, f"Zotero told not to let Longhand in: nothing added, said ({refused})")
    print(f"\n{failures} failure(s)" if failures else "\nall ok")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
