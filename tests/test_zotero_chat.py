"""Chatting about a PDF Zotero keeps (2026-12-08, Pedro's pick "Yes, any
Zotero PDF"; docs/zotero.md, "The agent and Zotero's PDFs"): the paper's
chat is a vault PDF's, kept as `zotero:<attachment key>` so it is the same
on every computer; the agent is told of the project's other Zotero PDFs and
may read any of them, never one of another project's, and nothing is ever
written to Zotero or its files — against a stand-in for Zotero's local API,
a stub model and a throwaway vault.

Run: python3 tests/test_zotero_chat.py
"""
import hashlib
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
AGENT = ROOT / "agent" / "longhand-agent"
READ = ROOT / "cli" / "longhand-read"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
from test_note import STUB  # noqa: E402
from test_read import pdf  # noqa: E402
from test_zotero import Fake, serve  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


class Annotated(Fake):
    """Zotero, with what was marked in its own reader on one PDF: a
    highlight with a comment, a note on the page, and a drawing."""

    def answer(self, path: str, q: dict):
        if path == "/api/users/0/items/ATTAAAAA/children" and q.get("itemType") == "annotation" and not self.off:
            self.asked.append(path)

            def ann(key, kind, page, rects, text="", comment="", sort="00000|000100|00100"):
                return {"key": key, "data": {"key": key, "itemType": "annotation", "parentItem": "ATTAAAAA",
                                             "annotationType": kind, "annotationText": text, "annotationComment": comment,
                                             "annotationColor": "#5fb236", "annotationPageLabel": str(page + 1),
                                             "annotationSortIndex": sort,
                                             "annotationPosition": json.dumps({"pageIndex": page, "rects": rects})}}
            rows = [ann("ANNBBBBB", "note", 1, [[300, 700, 322, 722]], comment="See Gero on this", sort="00001|000100|00100"),
                    ann("ANNAAAAA", "highlight", 0, [[72, 700, 250, 712]], text="Designers follow the model only loosely.",
                        comment="the crux", sort="00000|000100|00100"),
                    ann("ANNCCCCC", "ink", 0, [], sort="00000|000900|00100")]
            return 200, json.dumps(rows), {"Total-Results": str(len(rows)), "Last-Modified-Version": str(self.version)}
        return super().answer(path, q)


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-zotero-chat-"))
    vault, data = tmp / "vault", tmp / "Zotero"
    (vault / "human" / "Daily").mkdir(parents=True)
    projs = vault / "agents" / "longhand" / "knowledge" / "projects"
    projs.mkdir(parents=True)
    (projs / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
    fake = Annotated()
    srv, url = serve(fake)
    texts = {"ATTAAAAA": [["Designers follow the model only loosely.", "Procedures are adapted to the task."] + ["filler one"] * 8,
                          ["The second page says why.", "Models describe, they do not prescribe."] + ["filler two"] * 8],
             "ATTBBBBB": [["Affordances tell what can be done."]],
             "ATTCCCCC": [["Design is exploration, in another project."]],
             "ATTDDDDD": [["Exploring the space of designs."]],
             "ATTEEEEE": [["On design, and on exploring it."]]}
    for a in fake.atts:
        if a["key"] in texts:
            pdf(data / "storage" / a["key"] / a["data"]["filename"], texts[a["key"]])
    cfgdir = tmp / "config"
    (cfgdir / "longhand").mkdir(parents=True)
    cfg = cfgdir / "longhand" / "config.json"
    cfg.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "human/Daily", "format": "YYYY-MM-DD"},
                               "agentDir": "agents/longhand", "model": "stub/m", "zotero": {"url": url, "dir": str(data)}}))
    bindir, stub = tmp / "bin", tmp / "stub"
    bindir.mkdir()
    stub.mkdir()
    (bindir / "opencode").write_text(STUB)
    (bindir / "opencode").chmod(0o755)
    env = dict(os.environ, LONGHAND_CONFIG=str(cfg), XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(cfgdir),
               STUB_DIR=str(stub), PATH=f"{bindir}{os.pathsep}{os.environ['PATH']}")

    def agent(*args, ok=True):
        r = subprocess.run([sys.executable, str(AGENT), *args], capture_output=True, text=True, env=env)
        if ok:
            assert r.returncode == 0, r.stderr + r.stdout
        return r

    def read(*args):
        r = subprocess.run([sys.executable, str(READ), *args], capture_output=True, text=True, env=env)
        assert r.returncode == 0, r.stderr
        return json.loads(r.stdout) if r.stdout.strip().startswith("{") else r.stdout

    def calls():
        return [json.loads(f.read_text()) for f in sorted(stub.glob("call-*.json"), key=lambda f: int(f.stem[5:]))]

    eckert = next((data / "storage" / "ATTAAAAA").glob("*.pdf")).as_posix()
    before = pathlib.Path(eckert).read_bytes()
    read("mark", "--pdf", eckert, "--page", "1", "--text", "Designers follow the model", "--kind", "q", "--day", "2026-12-08")
    st = read("state", "--pdf", eckert)
    qid = st["marks"][0]["id"]

    # ---------------------------------------- what was marked in Zotero
    zs = st["zotero"]["annotations"]
    check([(a["key"], a["kind"], a["page"]) for a in zs] == [("ANNAAAAA", "h", 1), ("ANNCCCCC", "", 1), ("ANNBBBBB", "c", 2)],
          f"what was marked in Zotero's own reader comes with the PDF, in page order ({[(a['key'], a['kind'], a['page']) for a in zs]})")
    h = zs[0]
    height = 792.0
    check(h["text"] == "Designers follow the model only loosely." and h["note"] == "the crux" and h["color"] == "#5fb236"
          and h["boxes"] == [{"page": 0, "rects": [[72.0, height - 712, 178.0, 12.0]]}],
          f"…its words, comment and colour, its rectangles from the page's top as Longhand's marks ({h})")
    check([m["id"] for m in st["marks"]] == [qid], "…never one of Longhand's own marks")
    fake.off = True
    check([a["key"] for a in read("state", "--pdf", eckert)["zotero"]["annotations"]] == ["ANNAAAAA", "ANNCCCCC", "ANNBBBBB"],
          "…and with Zotero closed, as last read")
    fake.off = False

    # ------------------------------------------------------ its own chat
    rel = "zotero:ATTAAAAA"
    agent("note", "--file", rel, "--message", "what is this paper about?")
    pay = calls()[-1]["stdin"]
    check("a PDF their Zotero library keeps" in pay and f"# The paper: `{rel}`" in pay and "2 pages." in pay,
          "a Zotero PDF's chat: its first message says what it is, the paper by its Zotero name")
    check("Eckert and Clarkson 2003 — Can Pahl and Beitz' systematic approach" in pay and "[@eckert2003can]" in pay
          and "Its project: #adaptable." in pay,
          "…cited as Zotero has it, with its key and its project (its collection's)")
    check(f"- `{qid}` p. 1, question, 2026-12-08: “Designers follow the model”" in pay, "…with what they marked in it")
    zsaid = pay.split("# What they marked in Zotero's own reader, in page order")[-1].split("\n# ")[0]
    check("- p. 1, highlight: “Designers follow the model only loosely.”\n  their comment: the crux" in zsaid
          and "- p. 2, comment\n  their comment: See Gero on this" in zsaid and "ink" not in zsaid,
          f"…and what they marked in Zotero's own reader, a drawing left out ({zsaid.strip()[:300]!r})")
    check(f'`read` with {{"file": "{rel}"}}' in pay and "Models describe" not in pay, "…read whole only when asked")
    check(eckert not in pay and str(data) not in pay, "…never where Zotero keeps it on this computer")
    others = pay.split("# The project's other papers in their Zotero library")[-1].split("\n# ")[0]
    check("`zotero:ATTDDDDD` Gero 1996 — The Exploration of Design" in others and "`zotero:ATTBBBBB`" in others
          and "`zotero:ATTCCCCC`" not in others and f"`{rel}`" not in others,
          f"…told of the project's other papers Zotero keeps, by their keys, none of another project's ({others.strip()[:400]!r})")
    talk = vault / "agents/longhand/notes" / (hashlib.md5(rel.encode()).hexdigest()[:16] + ".json")
    check(json.loads(talk.read_text())["path"] == rel, "kept by its Zotero key, the same on every computer")

    agent("note", "--file", rel, "--message", "explain this", "--marks", qid)
    msg = calls()[-1]["argv"][-1]
    check(f"# The student points at `{qid}` (p. 1, question)" in msg and "## Page 1 of the paper, where it stands" in msg
          and "Procedures are adapted to the task." in msg and "Models describe" not in msg,
          "a mark pointed at goes with its page's text, read from Zotero's file")
    papers = read("papers", "--tag", "adaptable")["papers"]
    row = next(p for p in papers if (p.get("zotero") or {}).get("key") == "ATTAAAAA")
    check(row["waiting"] == 0 and row["q"] == 1, f"…and its question counts as answered, as a vault paper's does ({row['waiting']})")

    # ------------------------------------------------- reading it, others
    env["STUB_READ"] = rel
    agent("note", "--file", rel, "--message", "summarise it READ-PAPER")
    follow = calls()[-1]["argv"][-1]
    check("# What you asked for" in follow and "Models describe, they do not prescribe." in follow and "(not read" not in follow,
          "asked to read it, the agent is given it whole")
    env["STUB_READ"] = "zotero:ATTDDDDD"
    agent("note", "--file", rel, "--message", "does Gero agree? READ-PAPER")
    follow = calls()[-1]["argv"][-1]
    check("Exploring the space of designs." in follow and "(not read" not in follow,
          "…and another of the project's papers in Zotero, when it asks for it")
    env["STUB_READ"] = "zotero:ATTCCCCC"
    agent("note", "--file", rel, "--message", "and the other one? READ-PAPER")
    follow = calls()[-1]["argv"][-1]
    check("not one of this project's papers in Zotero" in follow and "another project" not in follow,
          "…never one of another project's")
    env.pop("STUB_READ")

    # ------------------------------------------------------ what it is not
    n = len(calls())
    r = agent("note", "--file", "zotero:ATTHHHHH", "--message", "x", ok=False)
    check(r.returncode != 0 and "no PDF" in r.stderr and len(calls()) == n,
          f"a Zotero paper whose PDF is not on this computer: refused, no model asked ({r.stderr.strip()})")
    pdf(data / "storage" / "ATTSCANN" / "scan.pdf", [[]])
    r = agent("note", "--file", "zotero:ATTSCANN", "--message", "x", ok=False)
    check(r.returncode != 0 and "only in the vault" in r.stderr and "(r in the PDF)" not in r.stderr and len(calls()) == n,
          f"a scanned Zotero PDF: said that a scan is read only in the vault, not sent to a key that does nothing there ({r.stderr.strip()})")
    stray = tmp / "elsewhere" / "stray.pdf"
    pdf(stray, [["Not Zotero's, not the vault's."]])
    r = agent("note", "--file", stray.as_posix(), "--message", "x", ok=False)
    check(r.returncode != 0 and len(calls()) == n, "a PDF outside the vault that Zotero does not keep has no chat")
    check(pathlib.Path(eckert).read_bytes() == before, "Zotero's PDF is never written")
    check(not any("/api/users/0/items/" in a and "file" in a for a in fake.asked), "…nor anything in Zotero")

    srv.shutdown()
    print(f"\n{failures} failure(s)" if failures else "\nall ok")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
