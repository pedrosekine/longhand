"""Citations on export (agent/cites.py, 2026-12-06): `[@key]` in a
section is set in a style with a list of what it cites, the papers' data
from Zotero's local API as CSL JSON, kept for when Zotero is closed.

Which `@` is a citation (brackets always, a bare one only when it is a
known key, none in code); a paper cited by an old pinned key and its new
one is one entry; the list under the section's own heading for it, else
at the end; the style by the project's `Style:` line, Zotero's styles
folder first; the export's report (count, papers, style, unknown keys);
and, where pandoc is installed, the Word file with the citations set.

Run: python3 tests/test_cites.py
"""
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
AGENT = ROOT / "agent" / "longhand-agent"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
import cites  # noqa: E402
import engines  # noqa: E402
import projects  # noqa: E402
from test_zotero import Fake, serve  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


ECKERT = {"key": "ITEMAAAA", "citekey": "eckert2003can", "title": "Can Pahl", "authors": "Eckert and Clarkson",
          "year": "2003", "venue": "Design Studies", "doi": "10.1016/x"}
GERO = {"key": "ITEMDDDD", "citekey": "gero1996exploration", "title": "The Exploration of Design", "authors": "Gero",
        "year": "1996", "venue": "", "doi": ""}
INDEX = {"eckert2003can": ECKERT, "gero1996exploration": GERO, "gero1996old": GERO}


def units() -> None:
    # Overleaf's BibTeX style, the nearest to the CSL style picked.
    num = pathlib.Path(tempfile.mkdtemp(prefix="cites-csl-")) / "ieee.csl"
    num.write_text((cites.STYLES / "apa.csl").read_text().replace('citation-format="author-date"', 'citation-format="numeric"'))
    check(cites.natbib_style(num, "IEEE") == ("unsrtnat", "numbers")
          and cites.natbib_style(cites.STYLES / "apa.csl", "APA Style 7th edition") == ("apalike", "")
          and cites.natbib_style(None, "Chicago author-date") == ("plainnat", ""),
          "Overleaf: a numeric style numbers (unsrtnat), APA is apalike, the rest plainnat")
    check("natbiboptions=numbers" in cites.natbib_args(num, "IEEE", "de") and "lang=de" in cites.natbib_args(num, "IEEE", "de"),
          "…numbers asked of natbib, the language passed on")
    body, used, unknown = cites.cite("As shown [@eckert2003can, p. 4]. Gero [-@gero1996exploration; see @eckert2003can].",
                                     INDEX)
    check(used == ["eckert2003can", "gero1996exploration"] and unknown == [] and "[@eckert2003can, p. 4]" in body
          and "[-@gero1996exploration; see @eckert2003can]" in body,
          f"bracketed citations, with a locator, suppressed author and two in one ({used})")
    body, used, _ = cites.cite("Mail x@y.com, ping @alice, as @eckert2003can says.", INDEX)
    check("x@y.com" in body and "\\@alice" in body and "as @eckert2003can says" in body and used == ["eckert2003can"],
          f"a bare @word is a citation only when it is a key; an address stays ({body!r})")
    body, used, unknown = cites.cite("Missing [@nobody2020x] here.", INDEX)
    check(unknown == ["nobody2020x"] and "[@nobody2020x]" in body and used == [],
          "an unknown key in brackets stays, named as unknown")
    body, used, _ = cites.cite("Old [@gero1996old] and new [@gero1996exploration].", INDEX)
    check(body == "Old [@gero1996exploration] and new [@gero1996exploration]." and used == ["gero1996exploration"],
          f"a pinned old key is written as the paper's key now: one entry, not two ({body!r})")
    body, used, _ = cites.cite("Code `[@eckert2003can]` and\n```\n@eckert2003can\n```\nend [@eckert2003can].", INDEX)
    check(body.count("@eckert2003can") == 3 and "`[@eckert2003can]`" in body and used == ["eckert2003can"],
          "nothing in code is a citation, and nothing there is escaped")
    body, used, _ = cites.cite("A [link](https://x.org/@eckert2003can) and [text][ref].", INDEX)
    check(used == [] and body == "A [link](https://x.org/@eckert2003can) and [text][ref].", "a link is no citation")
    body, used, unknown = cites.cite("[Read @eckert2003can](https://example.com), [see @nobody2020x](x.md) "
                                     "and ![a @gero1996exploration plot](p.png).", INDEX)
    check(used == [] and unknown == [] and body == "[Read \\@eckert2003can](https://example.com), "
          "[see \\@nobody2020x](x.md) and ![a \\@gero1996exploration plot](p.png).",
          f"a link's words with an @ in them stay a link, the @ as text: pandoc would cite it and drop the link ({body!r})")
    body, used, _ = cites.cite("End of a sentence @eckert2003can.", INDEX)
    check(used == ["eckert2003can"] and body.endswith("@eckert2003can."), "a full stop after a key is not the key's")

    got, meta = cites.place_list("# Intro\n\nWords.\n\n## References\n\nOld list.\n")
    check("## References\n\n::: {#refs}\n:::\n" in got and meta == {}, "the list under the section's own References heading")
    got, meta = cites.place_list("Words.\n\n```markdown\n# References\n```\n")
    check("#refs" not in got and meta == {"reference-section-title": "References"},
          "a # References in fenced code is code, not the list's place")
    got, meta = cites.place_list("Words.\n", "de-AT")
    check(got == "Words.\n" and meta == {"reference-section-title": "Literatur"},
          "no heading for it: at the end, titled in the document's language")

    check(projects.style_of("# Thesis\n- Tag: `#thesis`\n- Style: ieee\n") == "ieee", "a project's Style: line")
    kept = projects.keep_identity("# Thesis\n- Tag: `#thesis`\n- Style: ieee\n", "# Thesis\n- Tag: `#thesis`\n\nNotes.\n", "thesis")
    check("- Style: ieee" in kept, "…the person's line, kept through the agent's rewrites")

    with tempfile.TemporaryDirectory() as t:
        data = pathlib.Path(t) / "Zotero"
        (data / "styles").mkdir(parents=True)
        (data / "styles" / "ieee.csl").write_text("<style><info><title>IEEE</title></info></style>")
        cfg = {"zotero": {"dir": str(data)}}
        path, title = cites.style(cfg, "ieee")
        check(path == data / "styles" / "ieee.csl" and title == "IEEE", "a style from Zotero's own styles folder")
        path, title = cites.style(cfg, "")
        check(path == cites.STYLES / "apa.csl" and title == "APA Style 7th edition", "no style named: APA 7th, Longhand's own")
        path, title = cites.style(cfg, "nosuch")
        check(path is None and "pandoc's own" in title and "nosuch" in title, "a style nowhere: pandoc's own, and said")
        path, title = cites.style(cfg, "IEEE")
        path2, title2 = cites.style(cfg, "APA")
        check(path is not None and path.name.lower() == "ieee.csl" and title == "IEEE"
              and path2 is not None and path2.name.lower() == "apa.csl" and title2 == "APA Style 7th edition",
              "a style named in capitals is found all the same (IEEE is ieee.csl)")
    old_apa = pathlib.Path(tempfile.mkdtemp(prefix="cites-csl-")) / "apa.csl"
    old_apa.write_text((cites.STYLES / "apa.csl").read_text().replace(
        "APA Style 7th edition", "American Psychological Association 7th edition"))
    check(cites.natbib_style(old_apa, "American Psychological Association 7th edition") == ("apalike", ""),
          "…and Zotero's older apa.csl, titled in full, is apalike on Overleaf too")


class CiteFake(Fake):
    """…and each item's CSL JSON, asked for by key (`include=csljson`)."""

    def answer(self, path, q):
        if path == "/api/users/0/items" and q.get("include") == "csljson":
            self.asked.append("csljson:" + q.get("itemKey", ""))
            rows = []
            for it in self.tops:
                if it["key"] in q.get("itemKey", "").split(","):
                    d = it["data"]
                    rows.append({"key": it["key"], "csljson": {
                        "id": "1/" + it["key"], "type": "article-journal", "title": d["title"],
                        "author": [{"family": c["lastName"], "given": c["firstName"]} for c in d["creators"]],
                        "issued": {"date-parts": [[int(d["date"])]]},
                        **({"DOI": "10.1016/x"} if it["key"] == "ITEMAAAA" else {})}})
            return 200, json.dumps(rows), {"Total-Results": str(len(rows)), "Last-Modified-Version": str(self.version)}
        return super().answer(path, q)


class CslOnlyFake(CiteFake):
    """A Zotero that answers `format=csljson` but includes no CSL with an
    item."""

    def answer(self, path, q):
        if path == "/api/users/0/items" and q.get("include") == "csljson":
            return 200, json.dumps([]), {"Total-Results": "0", "Last-Modified-Version": str(self.version)}
        if path == "/api/users/0/items" and q.get("format") == "csljson":
            code, body, heads = super().answer(path, dict(q, include="csljson", format="json"))
            return code, json.dumps({"items": [r["csljson"] for r in json.loads(body)]}), heads
        return super().answer(path, q)


class Zotero10Fake(CiteFake):
    """Zotero 10 as it answers (seen 2026-12-06): `csljson` as JSON text of
    a one-item array, a child attachment among the rows, and no more rows
    than `limit`."""

    def answer(self, path, q):
        if path == "/api/users/0/items" and q.get("include") == "csljson":
            code, body, heads = super().answer(path, q)
            rows = [{"key": "CHILD001", "data": {"itemType": "attachment"}}]
            for r in json.loads(body):
                rows.append({"key": r["key"], "csljson": json.dumps([r["csljson"]])})
            return code, json.dumps(rows[:int(q.get("limit") or 25)]), heads
        if path == "/api/users/0/items" and q.get("format") == "csljson":
            code, body, heads = super().answer(path, dict(q, include="csljson", format="json", limit="100"))
            items = [{"id": "1/CHILD001", "type": "webpage"}] + [r["csljson"] for r in json.loads(body)]
            return code, json.dumps({"items": items[:int(q.get("limit") or 25)]}), heads
        return super().answer(path, q)


def fallback() -> None:

    srv, url = serve(CslOnlyFake())
    got = cites.fetch({"zotero": {"url": url}}, ["ITEMAAAA", "ITEMDDDD"])
    srv.shutdown()
    check(sorted(got) == ["ITEMAAAA", "ITEMDDDD"] and got["ITEMAAAA"]["author"][0]["family"] == "Eckert",
          "a Zotero with no CSL beside the item: asked for as CSL JSON, matched by key")

    fake = Zotero10Fake()
    srv, url = serve(fake)
    got = cites.fetch({"zotero": {"url": url}}, ["ITEMAAAA", "ITEMDDDD"])
    srv.shutdown()
    check(sorted(got) == ["ITEMAAAA", "ITEMDDDD"] and got["ITEMAAAA"]["author"][0]["family"] == "Eckert",
          f"Zotero 10: CSL given as text, and a child attachment among the rows, every paper still whole ({sorted(got)})")
    check(len(fake.asked) == 1, f"…in one request ({fake.asked})")


def end_to_end() -> None:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="cites-test-"))
    vault, data = tmp / "vault", tmp / "Zotero"
    (vault / "Daily").mkdir(parents=True)
    data.mkdir()
    folder = vault / "agents" / "longhand" / "knowledge" / "projects"
    folder.mkdir(parents=True)
    (folder / "thesis.md").write_text("# Adaptable Design\n\n- Tag: `#thesis`\n")
    (vault / "Daily" / "2026-12-06.md").write_text(
        "# Chapter 2 #thesis\n"
        "Procedures are adapted [@eckert2003can, p. 4], as @eckert2003can shows; ping @alice.\n"
        "Gero disagrees [@gero1996exploration; @nobody2020x].\n")
    fake = CiteFake()
    srv, url = serve(fake)
    cfgdir = tmp / "config"
    (cfgdir / "longhand").mkdir(parents=True)
    cfg = cfgdir / "longhand" / "config.json"
    out = tmp / "Downloads"
    cfg.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily", "format": "YYYY-MM-DD"},
                               "agentDir": "agents/longhand", "zotero": {"url": url, "dir": str(data)},
                               "export": {"author": "P. Student", "dir": str(out)}}))
    env = dict(os.environ, LONGHAND_CONFIG=str(cfg), XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(cfgdir))

    def agent(*args, ok=True):
        r = subprocess.run([sys.executable, str(AGENT), *args], capture_output=True, text=True, env=env)
        if ok:
            assert r.returncode == 0, r.stderr + r.stdout
        return r

    got = json.loads(agent("export", "--date", "2026-12-06", "--line", "1", "--list").stdout)
    c = got["cites"]
    check(c["count"] == 2 and c["papers"] == 2 and c["unknown"] == ["nobody2020x"] and c["style"] == "APA Style 7th edition"
          and c["zotero"] == "on", f"--list: citations, papers, the style and the unknown key ({c})")
    check(json.loads((vault / ".longhand" / "citekeys.json").read_text())["keys"].get("eckert2003can") == "ITEMAAAA",
          "the keys cited are the ledger's")
    rows = {b["text"][:10]: b for b in got["blocks"]}
    check(rows.get("Procedures", {}).get("cites") == ["eckert2003can", "gero1996exploration"]
          and rows["Procedures"].get("citesUnknown") == ["nobody2020x"] and "cites" not in rows.get("# Chapter ", {})
          and c["paperOf"].get("eckert2003can") == "ITEMAAAA",
          f"…each block's own keys, and each key's paper: the sheet counts them as blocks go in and out ({rows})")

    (folder / "thesis.md").write_text("# Adaptable Design\n\n- Tag: `#thesis`\n- Style: ieee\n")
    (data / "styles").mkdir()
    (data / "styles" / "ieee.csl").write_text((cites.STYLES / "apa.csl").read_text().replace(
        "<title>APA Style 7th edition</title>", "<title>IEEE</title>", 1))
    got = json.loads(agent("export", "--date", "2026-12-06", "--line", "1", "--list").stdout)
    check(got["cites"]["style"] == "IEEE", "the project's Style: line picks the style, from Zotero's folder")

    (vault / "Daily" / "2026-12-07.md").write_text("# Plain #thesis\nNo citations, mail x@y.com.\n")
    got = json.loads(agent("export", "--date", "2026-12-07", "--line", "1", "--list").stdout)
    check(got["cites"] == {}, "a section that cites nothing says nothing of citations")

    fetch = bool(os.environ.get("LONGHAND_ENGINE_TEST"))
    if not (engines.pandoc_for_word() or fetch):
        print("skip the Word file: no pandoc (LONGHAND_ENGINE_TEST=1 fetches Longhand's own)")
        srv.shutdown()
        return
    made = json.loads(agent("export", "--date", "2026-12-06", "--line", "1", "--to", "docx").stdout)
    docx = pathlib.Path(made["pdf"])
    check(docx.suffix == ".docx" and docx.is_file() and made["to"] == "docx", "--to docx: a Word file")
    with zipfile.ZipFile(docx) as z:
        xml = z.read("word/document.xml").decode()
    import re
    text = re.sub(r"<[^>]+>", "", xml)
    check("Eckert" in text and "Clarkson" in text and "2003" in text and "Gero" in text,
          f"…the citations set and the papers listed ({text[:300]!r})")
    check(re.search(r"Eckert (?:&amp;|&|and) Clarkson \(2003\) shows", text) is not None,
          f"…one in the text as the style writes it there: names, then the year in brackets ({text[:400]!r})")
    check("@alice" in text and "(alice" not in text, "…a handle left as written")
    check("nobody2020x" in text, "…and the unknown key shown, not dropped")
    asked = [a for a in fake.asked if a.startswith("csljson:")]
    check(len(asked) == 1, f"each paper's CSL asked for once, kept since ({asked})")

    # Overleaf (2026-12-08): a .zip of main.tex with natbib's \citep and
    # \citet, references.bib from the same CSL, and the pictures LaTeX places.
    made = json.loads(agent("export", "--date", "2026-12-06", "--line", "1", "--to", "overleaf").stdout)
    zpath = pathlib.Path(made["pdf"])
    check(zpath.suffix == ".zip" and zpath.is_file() and made["to"] == "overleaf", "--to overleaf: a .zip")
    with zipfile.ZipFile(zpath) as z:
        names = z.namelist()
        tex = z.read("main.tex").decode()
        bib = z.read("references.bib").decode() if "references.bib" in names else ""
    check(names[0] == "main.tex" and "references.bib" in names, f"…main.tex first, references.bib beside it ({names})")
    check("\\citep[p.~4]{eckert2003can}" in tex and "\\citet{eckert2003can}" in tex
          and "\\citep{gero1996exploration, nobody2020x}" in tex.replace(",nobody", ", nobody"),
          "…every citation natbib's, the locator kept, the unknown key left for LaTeX to mark")
    check("\\bibliography{references}" in tex and "\\usepackage[]{natbib}" in tex.replace("[numbers]", "[]")
          and "@alice" in tex and "\\documentclass" in tex, "…the list from references.bib, a handle as written")
    check("@article{eckert2003can," in bib.replace("@misc{eckert", "@article{eckert") and "Clarkson" in bib
          and "doi = {10.1016/x}" in bib and "gero1996exploration" in bib and "nobody2020x" not in bib,
          f"…references.bib holds the papers cited, the DOI too ({bib[:200]!r})")
    check(made["cites"].get("bst") == "plainnat", f"…an author-date style is plainnat ({made['cites'].get('bst')})")

    (vault / "Daily" / "fig.png").write_bytes(b"\x89PNG\r\n\x1a\n" + b"\0" * 32)
    (vault / "Daily" / "chart.svg").write_text("<svg xmlns='http://www.w3.org/2000/svg'/>")
    (vault / "Daily" / "2026-12-08.md").write_text(
        "# Draft #thesis\nAs shown [@eckert2003can] → so.\n\n![[fig.png]]\n\n![[chart.svg|The chart]]\n\n## Literatur\n")
    made = json.loads(agent("export", "--date", "2026-12-08", "--line", "1", "--to", "overleaf").stdout)
    with zipfile.ZipFile(made["pdf"]) as z:
        names = z.namelist()
        tex = z.read("main.tex").decode()
    pics = [n for n in names if n.startswith("picture-")]
    check(pics == ["picture-1.png"] and "\\includegraphics" in tex and "picture-1.png" in tex,
          f"…a PNG goes in beside main.tex ({names})")
    check(made.get("left") == ["chart.svg"] and "chart.svg" not in tex, f"…an SVG is left out and said ({made.get('left')})")
    check("\\renewcommand\\refname{Literatur}" in tex and "\\section{Literatur}" not in tex
          and "newunicodechar{→}" in tex,
          "…the section's own Literatur heading names LaTeX's list, not an empty section; → set under pdfLaTeX")
    plain = json.loads(agent("export", "--date", "2026-12-07", "--line", "1", "--to", "overleaf").stdout)
    with zipfile.ZipFile(plain["pdf"]) as z:
        check(z.namelist() == ["main.tex"] and "natbib" not in z.read("main.tex").decode(),
              "…a section citing nothing: main.tex alone, no natbib")
    (vault / "Daily" / "2026-12-09.md").write_text("# Gaps #thesis\nSee [@nobody2020x].\n\n## References\n")
    made = json.loads(agent("export", "--date", "2026-12-09", "--line", "1", "--to", "overleaf").stdout)
    with zipfile.ZipFile(made["pdf"]) as z:
        tex = z.read("main.tex").decode()
        check("references.bib" in z.namelist() and "\\citep{nobody2020x}" in tex and "\\bibliography{references}" in tex
              and "\\renewcommand\\refname{References}" in tex,
              "…a section citing only keys not found: natbib's \\citep all the same, and its References list, "
              "for the entries to be added in Overleaf")

    if fetch or not engines.missing():
        # The PDF: pandoc's citeproc sets the citations, Typst the page.
        for look in ("minimal", "omarchy"):
            made = json.loads(agent("export", "--date", "2026-12-06", "--line", "1", "--to", "pdf",
                                    "--look", look).stdout)
            pdf = pathlib.Path(made["pdf"])
            check(pdf.suffix == ".pdf" and pdf.read_bytes()[:5] == b"%PDF-", f"--to pdf, {look}: a PDF")
            if shutil.which("pdftotext"):
                text = subprocess.run(["pdftotext", str(pdf), "-"], capture_output=True, text=True).stdout
                check("Eckert" in text and "2003" in text and "Gero" in text and "References" in text
                      and "nobody2020x" in text and "[@" not in text and "#cite" not in text,
                      f"…{look}: the citations set by citeproc and the papers listed ({text[:300]!r})")
    else:
        print("skip the PDF: Longhand's Typst and pandoc are not fetched (LONGHAND_ENGINE_TEST=1 fetches them)")

    srv.shutdown()
    made = json.loads(agent("export", "--date", "2026-12-06", "--line", "1", "--to", "docx").stdout)
    check(pathlib.Path(made["pdf"]).is_file() and made["cites"]["zotero"] != "on" and made["cites"]["thin"] == [],
          f"Zotero closed: the papers from what was kept ({made['cites']})")


# The editor reads citations with Cites.js; the export with agent/cites.py.
# The same line must give the same keys in both (2026-12-09: Cites.js took
# only ASCII keys and ran a key on through `--`).
CITES_JS = """
const fs = require('fs');
const src = fs.readFileSync(process.argv[1], 'utf8').replace('.pragma library', '');
const m = {};
new Function('module', src + '\\nmodule.inLine = inLine; module.knowKeys = knowKeys;')(m);
m.knowKeys(function () { return true });
process.stdout.write(JSON.stringify(JSON.parse(fs.readFileSync(0, 'utf8')).map(function (s) {
  const seen = [];
  m.inLine(s).forEach(function (c) { c.keys.forEach(function (k) { if (seen.indexOf(k.key) < 0) seen.push(k.key) }) });
  return seen;
})));
"""


def js_parity() -> None:
    if not shutil.which("node"):
        print("skip the editor's reading: no node")
        return

    class Every(dict):   # a library that knows every key
        def get(self, k, d=None):
            return {"citekey": k}

    lines = ["As @müller2020 argues", "[@çelik_x, p. 3]", "@key--and more", "@a.b. end", "@a-.b",
             "[see @gero1996design; -@dorst2011core]", "mail a@b.org", "müller@addr.de", "x\\@escaped",
             "[@doe:2020/x]", "[@smith04.]", "@Ωmega2001 and @Иванов2019", "[@東京2020]", "[(@paren2000)]",
             "[see,@comma2000]", "@key [] and @key [p. 3]"]
    js = json.loads(subprocess.run(["node", "-e", CITES_JS, str(ROOT / "plugin-page" / "Cites.js")],
                                   input=json.dumps(lines).encode(), capture_output=True, check=True).stdout)
    for line, got in zip(lines, js):
        want = cites.cite(line, Every())[1]
        check(got == want, f"the editor reads {line!r} as the export does ({got} vs {want})")


def engine_home() -> None:
    """LONGHAND_ENGINE_TEST fetches the real engines into one folder of the
    machine's temporary one, shared by the tests, never the home folder."""
    if os.environ.get("LONGHAND_ENGINE_TEST") and not os.environ.get("LONGHAND_ENGINES"):
        os.environ["LONGHAND_ENGINES"] = str(pathlib.Path(tempfile.gettempdir()) / "longhand-engine-test")


def main() -> int:
    engine_home()
    os.environ["XDG_CONFIG_HOME"] = tempfile.mkdtemp(prefix="cites-test-config-")
    units()
    js_parity()
    fallback()
    end_to_end()
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
