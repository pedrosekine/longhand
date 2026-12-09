"""Citation keys for the vault's own PDFs (2026-12-09; agent/pdfkeys.py,
docs/zotero.md, "PDFs Zotero does not have"): a PDF in no Zotero library and
no .bib is given a key by the DOI it names, its record from doi.org; a DOI
on its first pages that is another paper's is not taken; one the person
pastes is; a paper Zotero has keeps Zotero's key; the key is kept for good,
across a move; `cites` lists it and the export gets its record — against
the stand-in for Zotero and doi.org of tests/test_getpdf.py.

Run: python3 tests/test_pdfkeys.py
"""
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
READ = ROOT / "cli" / "longhand-read"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
from test_getpdf import World, pdf_bytes, serve  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-pdfkeys-"))
    vault, data = tmp / "vault", tmp / "Zotero"
    (vault / "human" / "Daily").mkdir(parents=True)
    projs = vault / "agents" / "longhand" / "knowledge" / "projects"
    projs.mkdir(parents=True)
    (projs / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n- Docs: projects/adaptable\n")
    docs = vault / "projects" / "adaptable" / "literature"
    docs.mkdir(parents=True)
    filler = ["Abstract. " + "Products that adapt to changing needs are studied here at length. " * 4] * 3
    # Its DOI on its first page, as a journal prints it.
    (docs / "gero.pdf").write_bytes(pdf_bytes(tmp, "gero.pdf", [
        "Design prototypes: a knowledge representation", "schema for design", "John S. Gero",
        "doi:10.1609/aimag.v11i4.854", *filler]))
    # A DOI on its first page that is a reference's, not its own.
    (docs / "other.pdf").write_bytes(pdf_bytes(tmp, "other.pdf", [
        "Adaptable products in use", "see 10.1609/aimag.v11i4.854 for the schema", *filler]))
    # No DOI at all: the person gives it.
    (docs / "nodoi.pdf").write_bytes(pdf_bytes(tmp, "nodoi.pdf", ["The core of design thinking", *filler]))
    # A DOI doi.org does not know before its own (cut short at a line's end).
    (docs / "twodois.pdf").write_bytes(pdf_bytes(tmp, "twodois.pdf", [
        "Modular kits for adaptable furniture", "see 10.9999/cutoff",
        "doi:10.4444/kits.2019", *filler]))
    # One Zotero already has (the stand-in's "Free to read somewhere else").
    (docs / "free.pdf").write_bytes(pdf_bytes(tmp, "free.pdf", ["Free to read somewhere else", "DOI 10.1234/free.2020", *filler]))
    world = World(data, {})
    base = serve(world)
    world.base = base + "/api"
    world.dois["10.1609/aimag.v11i4.854"] = {"type": "article-journal", "DOI": "10.1609/aimag.v11i4.854",
                                            "title": "Design prototypes: a knowledge representation schema for design",
                                            "author": [{"family": "Gero", "given": "John S."}], "issued": {"date-parts": [[1990]]},
                                            "container-title": "AI Magazine"}
    world.dois["10.1016/j.destud.2011.07.006"] = {"type": "article-journal", "DOI": "10.1016/j.destud.2011.07.006",
                                                 "title": "The core of 'design thinking' and its application",
                                                 "author": [{"family": "Dorst", "given": "Kees"}], "issued": {"date-parts": [[2011]]},
                                                 "container-title": "Design Studies"}
    world.dois["10.4444/kits.2019"] = {"type": "article-journal", "DOI": "10.4444/kits.2019",
                                       "title": "Modular kits for adaptable furniture", "author": [{"family": "Lee"}],
                                       "issued": {"date-parts": [[2019]]}}
    world.dois["10.1234/free.2020"] = {"type": "article-journal", "DOI": "10.1234/free.2020", "title": "Free to read somewhere else"}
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

    lit = "projects/adaptable/literature/"
    before = run("papers", "--tag", "adaptable", "--dir", "projects/adaptable")[-1]["papers"]
    row = next(p for p in before if p["pdf"] == lit + "gero.pdf")
    check(row["key"]["state"] == "new" and row["name"] == "gero", f"a PDF not looked at yet: said so, named by its file ({row['key']})")

    out = run("pdf-keys", "--pdfs", "\n".join(lit + n for n in ("gero.pdf", "other.pdf", "nodoi.pdf", "free.pdf")))
    got = {pathlib.Path(x["pdf"]).name: x for x in out[-1]["papers"]}
    check([x.get("step") for x in out[:-1]] == ["key"] * 4, f"a line a PDF as it is done ({len(out) - 1})")
    g = got["gero.pdf"]
    check(g["state"] == "keyed" and g["citekey"] == "gero1990design" and g["label"] == "Gero 1990"
          and g["doi"] == "10.1609/aimag.v11i4.854", f"the DOI on its first page: its record, its key ({g})")
    o = got["other.pdf"]
    check(o["state"] == "none" and "other papers" in o["say"], f"a reference's DOI is not taken for the paper's ({o})")
    check(got["nodoi.pdf"]["state"] == "none" and "no DOI" in got["nodoi.pdf"]["say"], f"no DOI: said so ({got['nodoi.pdf']})")
    f = got["free.pdf"]
    check(f["state"] == "elsewhere" and f["citekey"] and f["citekey"] != "anon", f"a paper Zotero has: cited by Zotero's key ({f})")

    ledger = json.loads((vault / ".longhand" / "citekeys.json").read_text())["keys"]
    kept = json.loads((vault / ".longhand" / "papers.json").read_text())["papers"]
    check(ledger.get("gero1990design") == "doi:10.1609/aimag.v11i4.854", f"the key pinned to its DOI ({ledger})")
    modes = {n: (vault / ".longhand" / n).stat().st_mode & 0o777 for n in ("citekeys.json", "papers.json")}
    check(os.name == "nt" or set(modes.values()) == {0o644}, f"…the vault's ledgers plain files, as the vault's others ({modes})")
    check(kept[lit + "gero.pdf"]["how"] == "found" and kept[lit + "gero.pdf"]["csl"]["title"].startswith("Design prototypes")
          and kept[lit + "nodoi.pdf"]["how"] == "none", "what was found kept in the vault, for the other computers")

    # Pasted by the person.
    given = run("pdf-keys", "--pdfs", lit + "nodoi.pdf", "--doi", "https://doi.org/10.1016/j.destud.2011.07.006")[-1]["papers"][0]
    check(given["state"] == "keyed" and given["citekey"] == "dorst2011core", f"a DOI pasted for it: its key ({given})")
    bad = run("pdf-keys", "--pdfs", lit + "other.pdf", "--doi", "10.9999/nobody")[-1]["papers"][0]
    check(bad["citekey"] == "" and "no paper has that DOI" in bad["say"], f"a DOI doi.org does not know: no key, said why ({bad})")
    two = run("pdf-keys", "--pdfs", lit + "twodois.pdf")[-1]["papers"][0]
    check(two["state"] == "keyed" and two["doi"] == "10.4444/kits.2019",
          f"a DOI doi.org does not know on its page: the next one tried, not the PDF given up on (2026-12-09 review; {two})")
    fix = run("pdf-keys", "--pdfs", lit + "nodoi.pdf", "--doi", "10.9999/nobody")[-1]["papers"][0]
    kept_given = json.loads((vault / ".longhand" / "papers.json").read_text())["papers"][lit + "nodoi.pdf"]
    check(fix["citekey"] == "dorst2011core" and "no paper has that DOI" in fix["say"] and kept_given["how"] == "given",
          f"a wrong DOI given over a right one: said, the key it had kept, still the person's ({fix}, {kept_given['how']})")
    worse = run("pdf-keys", "--pdfs", lit + "other.pdf", "--doi", "my thesis")[-1]["papers"][0]
    check(worse["citekey"] == "" and "not a DOI" in worse["say"], f"words that are no DOI: said so ({worse})")

    # Looked at once: not again (doi.org down now, nothing changes).
    world.dois.clear()
    again = run("pdf-keys", "--pdfs", lit + "gero.pdf")[-1]["papers"][0]
    check(again["citekey"] == "gero1990design", f"looked at once, kept: not asked again ({again})")

    # The pane's state and the project's list say it.
    st = run("state", "--pdf", lit + "gero.pdf")[-1]
    check(st["key"]["citekey"] == "gero1990design" and st["name"] == "Gero 1990", f"the PDF's state carries its key and name ({st['key']}, {st['name']})")
    rows = run("papers", "--tag", "adaptable", "--dir", "projects/adaptable")[-1]["papers"]
    r = next(p for p in rows if p["pdf"] == lit + "gero.pdf")
    check(r["cite"]["authors"] == "Gero" and r["cite"]["year"] == "1990" and r["kind"] == "paper",
          f"…and its row in the project: cited as its record has it ({r['cite']})")

    # Cited: `cites` lists it, with its PDF.
    cites = run("cites")[-1]["papers"]
    c = next((p for p in cites if p["key"] == "gero1990design"), None)
    check(c is not None and c["path"] == lit + "gero.pdf" and c["state"] == "here" and c["item"].startswith("pdf:")
          and c["label"] == "Gero 1990", f"`cites` lists it, its PDF here ({c})")
    check(not any(p["key"] == f["citekey"] and p["item"].startswith("pdf:") for p in cites),
          "…and not the one Zotero has, twice")

    # Moved: the same key, by its DOI.
    (vault / "projects" / "adaptable" / "moved").mkdir()
    shutil.move(str(docs / "gero.pdf"), str(vault / "projects" / "adaptable" / "moved" / "gero-1990.pdf"))
    world.dois["10.1609/aimag.v11i4.854"] = json.loads((vault / ".longhand" / "papers.json").read_text())["papers"][lit + "gero.pdf"]["csl"]
    moved = run("pdf-keys", "--pdfs", "projects/adaptable/moved/gero-1990.pdf")[-1]["papers"][0]
    check(moved["citekey"] == "gero1990design", f"moved and renamed: the same key ({moved})")
    cites = run("cites")[-1]["papers"]
    c = next((p for p in cites if p["key"] == "gero1990design"), None)
    check(c and c["path"] == "projects/adaptable/moved/gero-1990.pdf", f"…its PDF where it is now ({c and c['path']})")

    # The export: citeproc gets its record.
    sys.path.insert(0, str(ROOT / "agent"))
    os.environ.update(XDG_STATE_HOME=str(tmp / "state2"))
    import zotero as zot
    import cites as citelib
    idx = zot.cite_index({**cfg, "zotero": {"enabled": False}}, None)
    body, used, unknown = citelib.cite("As @gero1990design [p. 3] and [@dorst2011core] show.", idx)
    refs, _ = citelib.papers({**cfg, "zotero": {"enabled": False}}, None, "off", used, idx)
    check(sorted(used) == ["dorst2011core", "gero1990design"] and not unknown
          and {r["id"]: r.get("container-title") for r in refs} == {"gero1990design": "AI Magazine", "dorst2011core": "Design Studies"},
          f"the export cites them, each with its record ({used}, {unknown}, {[r['id'] for r in refs]})")

    # A reading note's DOI doi.org does not know: tried, then not asked
    # again at every listing, only after an hour (2026-12-09 review).
    import pdfkeys
    os.environ["LONGHAND_DOI_URL"] = base + "/doi"
    off = {**cfg, "zotero": {"enabled": False}}
    rel = lit + "twodois.pdf"
    was = pdfkeys.due(off, rel, "10.9999/nobody")
    pdfkeys.look(off, rel, doi="10.9999/nobody", how="note")
    check(was and not pdfkeys.due(off, rel, "10.9999/nobody") and pdfkeys.state(off, rel)["citekey"] == "lee2019modular",
          "a note's DOI that comes to nothing is tried once an hour, the key it had kept")

    # Two processes giving a key at once: the one that finds its key pinned
    # to another paper meanwhile takes the next (2026-12-09 review).
    real = pdfkeys.zot.pinned
    zot.pin(off, {"smith2020race": "doi:10.1/first"})
    pdfkeys.zot.pinned = lambda c, fresh=False: real(c, fresh) if fresh else {}
    try:
        k = pdfkeys.give_key(off, lit + "race.pdf", {"DOI": "10.1/second", "title": "Race conditions", "type": "article-journal",
                                                   "author": [{"family": "Smith"}], "issued": {"date-parts": [[2020]]}})
    finally:
        pdfkeys.zot.pinned = real
    ledger = zot.pinned(off, fresh=True)
    check(k == "smith2020racea" and ledger.get("smith2020race") == "doi:10.1/first" and ledger.get(k) == "doi:10.1/second",
          f"a key pinned to another paper in between is not taken twice ({k})")

    shutil.rmtree(tmp, ignore_errors=True)
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
