"""Reading papers (docs/plan.md, item 15): longhand-read against a throwaway
vault, with PDFs made here. The reading note's shape, page order, the two
kinds, a note under a mark, removal, the project's tag, and finding the
words again: loosely, on the pages around, across a page's foot, with
context when a phrase repeats, and never dropping one that cannot be found.

Run: python3 tests/test_read.py
"""
import hashlib
import json
import re
import shutil
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
READ = ROOT / "cli" / "longhand-read"
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def pdf(path: pathlib.Path, pages: list[list[str]], lead: int = 14) -> None:
    """A PDF with these lines on each page, from the top, `lead` pt apart."""
    path.parent.mkdir(parents=True, exist_ok=True)
    kids = " ".join(f"{4 + 2 * i} 0 R" for i in range(len(pages)))
    objs = [b"<< /Type /Catalog /Pages 2 0 R >>",
            f"<< /Type /Pages /Kids [{kids}] /Count {len(pages)} >>".encode(),
            b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    for i, lines in enumerate(pages):
        body = f"BT /F1 11 Tf {lead} TL 72 720 Td " + " ".join(f"({t}) Tj T*" for t in lines) + " ET"
        stream = body.encode()
        objs.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents {5 + 2 * i} 0 R "
                    "/Resources << /Font << /F1 3 0 R >> >> >>".encode())
        objs.append(b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream")
    out = bytearray(b"%PDF-1.4\n")
    offs = []
    for i, o in enumerate(objs, 1):
        offs.append(len(out))
        out += b"%d 0 obj\n" % i + o + b"\nendobj\n"
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    out += b"".join(b"%010d 00000 n \n" % o for o in offs)
    out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)
    path.write_bytes(bytes(out))


def pdf_spots(path: pathlib.Path, pages: list[tuple[float, float, list[tuple[float, float, str]]]]) -> None:
    """A PDF whose pages are each (width, height, [(x, y from the top, words)]):
    two columns, a landscape page among portrait ones."""
    path.parent.mkdir(parents=True, exist_ok=True)
    kids = " ".join(f"{4 + 2 * i} 0 R" for i in range(len(pages)))
    objs = [b"<< /Type /Catalog /Pages 2 0 R >>",
            f"<< /Type /Pages /Kids [{kids}] /Count {len(pages)} >>".encode(),
            b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    for i, (w, h, spots) in enumerate(pages):
        body = " ".join(f"BT /F1 11 Tf {x} {h - y - 11} Td ({t}) Tj ET" for x, y, t in spots)
        stream = body.encode("latin-1")
        objs.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {w} {h}] /Contents {5 + 2 * i} 0 R "
                    "/Resources << /Font << /F1 3 0 R >> >> >>".encode())
        objs.append(b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream")
    out = bytearray(b"%PDF-1.4\n")
    offs = []
    for i, o in enumerate(objs, 1):
        offs.append(len(out))
        out += b"%d 0 obj\n" % i + o + b"\nendobj\n"
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    out += b"".join(b"%010d 00000 n \n" % o for o in offs)
    out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)
    path.write_bytes(bytes(out))


def pass_2026_11_27(vault: pathlib.Path, run) -> None:
    """The PDF pass (2026-11-27): a mark brought back, a column told apart,
    a quote before a mark, marks found as written, a landscape page."""
    paper = "lit/Undo.pdf"
    pdf(vault / paper, [["Retrieval practice works.", "Spacing helps too.", "Retrieval practice again."]])
    s = run("mark", "--pdf", paper, "--page", "1", "--text", "Spacing helps", "--day", "2026-11-27")
    s = run("note", "--pdf", paper, "--id", "h1", "--text", "first line\nsecond line")
    gone = next(x for x in s["marks"] if x["id"] == "h1")
    note = vault / s["note"]
    line = note.read_text().split("\n")[gone["line"] - 1]
    check(line.startswith(">") and "Spacing helps" in note.read_text().split("\n")[gone["line"] - 1 + (0 if "Spacing" in line else 1)],
          f"state says the line a mark's block starts on, for its note to be opened there ({gone['line']}: {line!r})")
    run("remove", "--pdf", paper, "--id", "h1")
    s = run("mark", "--pdf", paper, "--page", "1", "--text", gone["text"], "--kind", "h", "--day", gone["day"],
            "--id", "h1", "--note", gone["note"])
    back = next((x for x in s["marks"] if x["id"] == "h1"), None)
    check(back is not None and back["note"] == "first line\nsecond line" and back["placed"] and back["day"] == "2026-11-27",
          f"a mark brought back keeps its name, day and note ({back})")
    s = run("mark", "--pdf", paper, "--page", "1", "--text", "practice works", "--id", "h1")
    check(sorted(x["id"] for x in s["marks"]) == ["h1", "h2"], "…a name already taken is not given twice")

    # Two columns, the same words at the same height: the one by the selection.
    cols = "lit/Columns.pdf"
    pdf_spots(vault / cols, [(612, 792, [(72, 100, "we tested the bikes"), (330, 100, "we tested the bikes")])])
    s = run("mark", "--pdf", cols, "--page", "1", "--text", "tested the bikes", "--y", "100", "--x", "350")
    r = s["marks"][0]["boxes"][0]["rects"][0]
    check(r[0] > 300, f"the same words in two columns: the one in the column selected ({r})")
    s = run("mark", "--pdf", cols, "--page", "1", "--text", "tested the bikes", "--y", "100", "--x", "80")
    r = next(x for x in s["marks"] if x["id"] == "h2")["boxes"][0]["rects"][0]
    check(r[0] < 200, f"…and the left one by a selection there ({r})")

    # A closing quote in the words before a mark: kept out, and an old line
    # with one in it still read.
    q = "lit/Quoted.pdf"
    pdf_spots(vault / q, [(612, 792, [(72, 100, "the result held"), (72, 130, "he said stop\272 the result held")])])
    s = run("mark", "--pdf", q, "--page", "1", "--text", "the result held", "--y", "130")
    text = (vault / s["note"]).read_text()
    check(s["marks"][0]["placed"] and "after “he said stop”" in text and "stop”” ^" not in text,
          f"the words before a mark keep no quote of their own ({text.splitlines()[-1]!r})")
    (vault / s["note"]).write_text(text.replace("after “he said stop”", "after “he said stop” ”"))
    s = run("state", "--pdf", q)
    check(len(s["marks"]) == 1 and s["marks"][0]["id"] == "h1", f"…and a line with one in it is still read ({s['marks']})")

    # Words that are mostly marks: found as written.
    code = "lit/Code.pdf"
    pdf(vault / code, [["Written in C++ and C#, not c."]])
    f = run("search", "--pdf", code, "--text", "c++")
    check(f["total"] == 1 and f["hits"][0]["match"] == "C++", f"search: C++ is found as written ({f})")
    check(run("search", "--pdf", code, "--text", "C#")["total"] == 1, "…and C#")

    # A landscape page among portrait ones: the text is fitted by the others.
    wide = "lit/Wide.pdf"
    words = " ".join(["word"] * 8)
    portrait = (612, 792, [(72, 100 + 14 * i, words) for i in range(10)])
    pdf_spots(vault / wide, [portrait, (1000, 612, [(60, 100 + 14 * i, words + " " + words + " far right edge") for i in range(10)]), portrait])
    sp = run("state", "--pdf", wide)["span"]
    check(sp and sp["w"] == 612 and sp["x1"] < 612, f"…a landscape page's text never widens the portrait ones' span ({sp})")


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-read-"))
    vault = tmp / "vault"
    (vault / "human" / "Daily").mkdir(parents=True)
    (tmp / "config.json").write_text(json.dumps({"vault": str(vault), "daily": {"dir": "human/Daily"}}))
    env = dict(os.environ, XDG_STATE_HOME=str(tmp / "state"), LONGHAND_CONFIG=str(tmp / "config.json"))

    def run(*args, ok=True):
        r = subprocess.run([str(READ), *args], capture_output=True, text=True, env=env)
        if ok:
            assert r.returncode == 0, r.stderr
            return json.loads(r.stdout)
        return r

    paper = "lit/Smith 2020.pdf"
    pdf(vault / paper, [
        ["Why testing helps", "Retrieval changes the memory it", "retrieves, each recall makes the next", "one easier. Testing is retrieval."],
        ["Spacing compounds the effect.", "Sessions a day apart beat one", "sitting. Testing is retrieval."],
        ["Sleep was not controlled. The psycho-", "logical account waits for section five,", "which closes the"],
        ["argument with a final caveat.", "End."],
    ])
    reading = vault / "human" / "Readings" / "Smith 2020.md"

    s = run("state", "--pdf", paper)
    check(s["note"] == "" and s["marks"] == [] and s["text"] and s["pages"] == 4,
          "a paper never marked has no reading note, and nothing is written for opening it")
    check(not reading.exists(), "…no file either")

    # A highlight across lines, as Qt gives a selection: line breaks as \r\n.
    s = run("mark", "--pdf", paper, "--page", "1", "--text", "memory it\r\nretrieves, each recall", "--day", "2026-11-15")
    check(s["note"] == "human/Readings/Smith 2020.md" and reading.is_file(),
          "the first mark makes the reading note, named after the PDF, in <notes>/Readings")
    text = reading.read_text()
    check(re.match(r'---\npdf: "\[\[lit/Smith 2020.pdf\]\]"\npdf-path: "lit/Smith 2020.pdf"\npdf-id: "\d+-[0-9a-f]{16}"\n---\n# Smith 2020\n', text),
          f"its top links the PDF, says its path and its file's id, and names it ({text[:160]!r})")
    check("> memory it retrieves, each recall\n> — [[lit/Smith 2020.pdf#page=1|p. 1]] · 2026-11-15 ^h1" in text,
          "a highlight is the quoted words, one line, then its page link, day and name")
    m = s["marks"][0]
    check(m["placed"] and m["found"] == 1 and len(m["boxes"]) == 1 and m["boxes"][0]["page"] == 0
          and len(m["boxes"][0]["rects"]) == 2,
          f"it is found on its page, one rectangle per line it stands on ({m['boxes']})")
    r1, r2 = m["boxes"][0]["rects"]
    check(r1[1] < r2[1] and r1[2] > 0 and r1[3] > 0, "…in points from the top left, top line first")
    check(r1[1] + r1[3] <= r2[1] + 0.01, "…the lines' boxes never crossing, so nothing is drawn twice")
    check(s["span"] is None, "too few words to tell where the text stands: no span")
    if os.name == "posix":
        check(reading.stat().st_mode & 0o777 == 0o644, f"…a plain file, others can read it ({oct(reading.stat().st_mode & 0o777)})")
        reading.chmod(0o640)

    # A question, on a later page, then a highlight on an earlier one: page order.
    s = run("mark", "--pdf", paper, "--page", "2", "--text", "Sessions a day apart", "--kind", "q", "--day", "2026-11-15")
    if os.name == "posix":
        check(reading.stat().st_mode & 0o777 == 0o640, "…written again, it keeps the permissions it was given")
    s = run("mark", "--pdf", paper, "--page", "1", "--text", "Why testing helps", "--day", "2026-11-16")
    ids = [(x["id"], x["kind"], x["page"]) for x in s["marks"]]
    check(ids == [("h3", "h", 1), ("h1", "h", 1), ("h2", "q", 2)],
          f"marks are kept in page order, and down the page within one ({ids})")
    text = reading.read_text()
    check("> [!question]\n> Sessions a day apart\n> — [[lit/Smith 2020.pdf#page=2|p. 2]] · 2026-11-15 ^h2" in text,
          "a question is the same block, opened by [!question]")

    # A phrase twice on its page: the one meant, by where the selection began,
    # and a few words from before it, so it is found again.
    s = run("state", "--pdf", paper)
    rows = {x["id"]: x for x in s["marks"]}
    s = run("mark", "--pdf", paper, "--page", "1", "--text", "retrieval", "--y", "130", "--day", "2026-11-16")
    text = reading.read_text()
    check("> retrieval\n> — [[lit/Smith 2020.pdf#page=1|p. 1]] · 2026-11-16 · after “easier. Testing is” ^h4" in text,
          "a phrase that repeats on its page keeps the words before it")
    h4 = next(x for x in s["marks"] if x["id"] == "h4")
    check(h4["placed"] and h4["boxes"][0]["rects"][0][1] > rows["h1"]["boxes"][0]["rects"][-1][1],
          "…and is drawn where it was selected, not at its first match")
    check(rows["h3"]["boxes"][0]["rects"][0][1] < rows["h1"]["boxes"][0]["rects"][0][1], "(the title stands above)")

    # Loosely: the hyphen a line was broken at, Qt's U+FFFE for it, ligatures.
    s = run("mark", "--pdf", paper, "--page", "3", "--text", "The psycho\ufffelogical account", "--day", "2026-11-16")
    h5 = next(x for x in s["marks"] if x["id"] == "h5")
    check(h5["placed"] and h5["text"] == "The psychological account" and len(h5["boxes"][0]["rects"]) == 2,
          f"a word broken over two lines is matched and written whole ({h5['text']!r})")
    s = run("mark", "--pdf", paper, "--page", "4", "--text", "a  \ufb01nal\u00a0CAVEAT", "--day", "2026-11-16")
    check(all(x["placed"] for x in s["marks"]), "ligatures, spacing and case never stop a match")

    # Across a page's foot: drawn on both pages.
    s = run("mark", "--pdf", paper, "--page", "3", "--text", "which closes the argument with a final caveat", "--day", "2026-11-16")
    h7 = next(x for x in s["marks"] if x["id"] == "h7")
    check(h7["placed"] and [b["page"] for b in h7["boxes"]] == [2, 3],
          f"a quote over a page's foot is drawn on both pages ({[b['page'] for b in h7['boxes']]})")

    # A note under a mark, changed, then gone.
    s = run("note", "--pdf", paper, "--id", "h1", "--text", "core claim for ch. 2")
    check(next(x for x in s["marks"] if x["id"] == "h1")["note"] == "core claim for ch. 2"
          and "^h1\n\ncore claim for ch. 2\n" in reading.read_text(), "a note goes under its quote")
    s = run("note", "--pdf", paper, "--id", "h1", "--text", "the core claim")
    check(next(x for x in s["marks"] if x["id"] == "h1")["note"] == "the core claim" and "core claim for ch. 2" not in reading.read_text(),
          "…a second one replaces it")
    others = {x["id"]: x["note"] for x in s["marks"] if x["id"] != "h1"}
    check(all(v == "" for v in others.values()), f"…and no other mark takes it as its own ({others})")
    s = run("note", "--pdf", paper, "--id", "h1", "--text", "")
    check(next(x for x in s["marks"] if x["id"] == "h1")["note"] == "" and "the core claim" not in reading.read_text(),
          "…and an empty one takes it away")
    # A comment of several lines, as the reader's box writes it: kept whole,
    # a line that would read as a quote or a heading written plain.
    count = len(s["marks"])
    s = run("note", "--pdf", paper, "--id", "h1", "--text", "first thought\n\n> not a quote\n# not a heading\nlast")
    got = next(x for x in s["marks"] if x["id"] == "h1")["note"]
    check(got == "first thought\n\n\\> not a quote\n\\# not a heading\nlast",
          f"a comment of several lines is kept whole, nothing in it read as a quote or a heading ({got!r})")
    check(all(x["note"] == "" for x in s["marks"] if x["id"] != "h1") and len(s["marks"]) == count,
          "…and the marks after it are still marks of their own")
    s = run("note", "--pdf", paper, "--id", "h1", "--text", "")

    # The kind, switched both ways.
    s = run("kind", "--pdf", paper, "--id", "h3", "--kind", "q")
    check(next(x for x in s["marks"] if x["id"] == "h3")["kind"] == "q" and "> [!question]\n> Why testing helps" in reading.read_text(),
          "a highlight becomes a question")
    s = run("kind", "--pdf", paper, "--id", "h3", "--kind", "h")
    check(next(x for x in s["marks"] if x["id"] == "h3")["kind"] == "h" and "[!question]\n> Why testing helps" not in reading.read_text(),
          "…and back")

    # Removed, with its note; the others untouched.
    run("note", "--pdf", paper, "--id", "h5", "--text", "check this")
    before = {x["id"] for x in run("state", "--pdf", paper)["marks"]}
    s = run("remove", "--pdf", paper, "--id", "h5")
    after = {x["id"] for x in s["marks"]}
    check(before - after == {"h5"} and "check this" not in reading.read_text() and "psychological" not in reading.read_text(),
          "a mark removed takes its note with it, and only it")
    check("\n\n\n" not in reading.read_text(), "…leaving no gap of blank lines")
    s = run("mark", "--pdf", paper, "--page", "2", "--text", "Spacing compounds", "--day", "2026-11-16")
    check("h8" in {x["id"] for x in s["marks"]}, "a new mark never takes a name used before in the note")

    # The project's tag, under the title; again is a no-op.
    s = run("tag", "--pdf", paper, "--tag", "thesis")
    s = run("tag", "--pdf", paper, "--tag", "#thesis")
    check(s["tags"] == ["thesis"] and reading.read_text().count("#thesis") == 1 and "# Smith 2020\n\n#thesis\n" in reading.read_text(),
          "a project's tag goes under the title, once")
    s = run("tag", "--pdf", paper, "--tag", "respro")
    check(s["tags"] == ["thesis", "respro"] and "\n#thesis #respro\n" in reading.read_text(), "…and a second beside it")

    # The person's own writing in the note is kept through every change.
    text = reading.read_text().replace("# Smith 2020\n", "# Smith 2020\n\nRead for the methods chapter.\n", 1)
    reading.write_text(text)
    run("mark", "--pdf", paper, "--page", "4", "--text", "End.", "--day", "2026-11-16")
    check("Read for the methods chapter." in reading.read_text(), "words written in the note by hand stay")

    # Not on its page: found on the one beside it (the PDF changed), or
    # reported as not placed — never dropped.
    text = reading.read_text().replace("#page=2|p. 2]] · 2026-11-15 ^h2", "#page=1|p. 1]] · 2026-11-15 ^h2")
    reading.write_text(text)
    s = run("state", "--pdf", paper)
    h2 = next(x for x in s["marks"] if x["id"] == "h2")
    check(h2["placed"] and h2["page"] == 1 and h2["found"] == 2, "a mark moved to the next page is found there")
    reading.write_text(reading.read_text().replace("> Spacing compounds", "> Spacing never compounds"))
    s = run("state", "--pdf", paper)
    lost = [x for x in s["marks"] if not x["placed"]]
    check(len(lost) == 1 and lost[0]["text"] == "Spacing never compounds" and s["unplaced"] == 1,
          "words found nowhere are listed as not placed, not lost")

    # A project's papers: every reading note carrying its tag.
    d = subprocess.run([str(READ), "papers", "--tag", "#THESIS"], capture_output=True, text=True, env=env)
    pp = json.loads(d.stdout)["papers"]
    check(d.returncode == 0 and [x["title"] for x in pp] == ["Smith 2020"] and pp[0]["h"] >= 1 and pp[0]["q"] == 1
          and pp[0]["waiting"] == 1, f"papers: a project's papers by tag, any case, with their marks counted ({pp})")
    check(pp[0]["saved"] == int((vault / pp[0]["note"]).stat().st_mtime),
          f"…and when its note was last saved, to order a day's reading ({pp[0]['saved']})")
    d = subprocess.run([str(READ), "papers", "--tag", "nothing"], capture_output=True, text=True, env=env)
    check(json.loads(d.stdout)["papers"] == [], "…and none for a tag no paper has")
    # With the project's folder: its PDFs too, marked or not; literature by
    # its folder's name or its marks, the rest the project's own documents;
    # an archive and dot folders left out.
    proj = vault / "projects" / "thesis_itu"
    for rel in ("literature/pdf/Moser 2026.pdf", "docs/Proposal.pdf", "archive/Old.pdf", ".trash/Gone.pdf"):
        (proj / rel).parent.mkdir(parents=True, exist_ok=True)
        (proj / rel).write_bytes(b"%PDF-1.4\n")
    pp = run("papers", "--tag", "thesis", "--dir", "projects/thesis_itu")["papers"]
    kinds = {x["title"]: x["kind"] for x in pp}
    check(kinds == {"Smith 2020": "paper", "Moser 2026": "paper", "Proposal": "document"},
          f"papers --dir: the folder's PDFs too, papers and documents told apart, the archive left out ({kinds})")
    (proj / "literature/pdf/Anders 2019.pdf").write_bytes(b"%PDF-1.4\n")
    order = [x["title"] for x in run("papers", "--tag", "thesis", "--dir", "projects/thesis_itu")["papers"]]
    check(order == ["Smith 2020", "Anders 2019", "Moser 2026", "Proposal"],
          f"…the marked first, then those not begun, A to Z ({order})")
    (proj / "literature/pdf/Anders 2019.pdf").unlink()

    # A name taken by another paper's note: the PDF's folder is added.
    other = "other/Smith 2020.pdf"
    pdf(vault / other, [["A different paper."]])
    s = run("mark", "--pdf", other, "--page", "1", "--text", "different paper", "--day", "2026-11-16")
    check(s["note"] == "human/Readings/Smith 2020 (other).md" and len(s["marks"]) == 1,
          f"two papers with one name get two notes ({s['note']})")
    check(len(run("state", "--pdf", paper)["marks"]) > 1, "…and the first is still found by its link, not its name")

    # A `readings` folder in the config.
    cfg = json.loads((tmp / "config.json").read_text())
    cfg["readings"] = "Papers"
    (tmp / "config.json").write_text(json.dumps(cfg))
    s = run("mark", "--pdf", "other/Smith 2020.pdf", "--page", "1", "--text", "A different", "--day", "2026-11-16")
    check(s["note"].startswith("Papers/"), "the config's `readings` names the folder")
    cfg.pop("readings")
    (tmp / "config.json").write_text(json.dumps(cfg))

    # A PDF with no words (scanned): said so, and nothing marked.
    scan = vault / "lit" / "scan.pdf"
    pdf(scan, [[]])
    s = run("state", "--pdf", "lit/scan.pdf")
    check(s["text"] is False, "a PDF with no text says so")
    r = run("mark", "--pdf", "lit/scan.pdf", "--page", "1", "--text", "   ", ok=False)
    check(r.returncode != 0 and not (vault / "human" / "Readings" / "scan.md").exists(), "nothing selected, nothing marked")

    # Lines set closer than their font is tall: their boxes meet halfway.
    tight = vault / "lit" / "tight.pdf"
    pdf(tight, [["word " * 12 + "end"] * 30], lead=8)
    s = run("mark", "--pdf", "lit/tight.pdf", "--page", "1", "--text", "end word word", "--y", "80", "--day", "2026-11-16")
    rs = s["marks"][0]["boxes"][0]["rects"]
    check(len(rs) == 2 and rs[0][1] + rs[0][3] <= rs[1][1] + 0.01, f"boxes of lines set tight meet, not cross ({rs})")
    sp = s["span"]
    check(sp and abs(sp["x0"] - 72) < 1 and sp["w"] == 612 and sp["x1"] > sp["x0"] + 100,
          f"where the text stands across the page, to fit it by its text ({sp})")
    check(sp and 8 < sp["h"] < 20, f"and how tall its usual word is, to keep it readable ({sp})")

    # A private folder: read, never marked (the agent is never given it).
    pdf(vault / "human" / "Personal" / "statement.pdf", [["Account balance and other private lines"] * 30])
    s = run("state", "--pdf", "human/Personal/statement.pdf")
    check(s["private"] is True and s["text"], "a PDF in the Personal folder is private, and still read")
    r = run("mark", "--pdf", "human/Personal/statement.pdf", "--page", "1", "--text", "Account balance", ok=False)
    check(r.returncode != 0 and "private" in r.stderr and not (vault / "human" / "Readings" / "statement.md").exists(),
          "…and takes no marks")
    check(run("state", "--pdf", paper)["private"] is False, "a paper elsewhere is not")
    cfg = json.loads((tmp / "config.json").read_text())
    cfg["private"] = ["lit"]
    (tmp / "config.json").write_text(json.dumps(cfg))
    check(run("state", "--pdf", paper)["private"] is True and run("state", "--pdf", "human/Personal/statement.pdf")["private"] is False,
          "the config's `private` names the folders instead")
    cfg.pop("private")
    (tmp / "config.json").write_text(json.dumps(cfg))

    f = run("find", "--pdf", paper, "--page", "2", "--text", "Sessions a day apart")
    check(f["found"] == 2 and f["boxes"] and f["boxes"][0]["page"] == 1, f"find: quoted words shown where they are ({f})")
    f = run("find", "--pdf", paper, "--page", "1", "--text", "words that are nowhere at all")
    check(f["found"] == 0 and f["boxes"] == [], "…and nothing when they are nowhere")

    # A double click selects a word, a triple click its line (2026-12-09 audit).
    w = run("word", "--pdf", paper, "--page", "1", "--x", "76", "--y", "82")["word"]
    check(w and w["t"] == "Retrieval" and w["x0"] < w["from"][0] < w["to"][0] < w["x1"],
          f"word: the one under a double click, and where to select it from and to ({w})")
    w = run("word", "--pdf", paper, "--page", "1", "--x", "76", "--y", "96")["word"]
    whole = run("word", "--pdf", paper, "--page", "1", "--x", "76", "--y", "96", "--line")["word"]
    check(w and w["t"] == "retrieves" and whole and w["x1"] < whole["x1"],
          f"…without the comma after it ({w and w['t']})")
    check(whole and whole["t"] == "retrieves, each recall makes the next" and whole["to"][0] > w["to"][0],
          f"…and with --line, its whole line ({whole and whole['t']})")
    check(run("word", "--pdf", paper, "--page", "1", "--x", "500", "--y", "600")["word"] is None
          and run("word", "--pdf", paper, "--page", "9", "--x", "76", "--y", "82")["word"] is None,
          "…and none in a margin or past the last page")

    # Ctrl+F (2026-11-17): every place, loosely, with the words round each.
    before = reading.read_text()
    f = run("search", "--pdf", paper, "--text", "testing is RETRIEVAL".lower())
    check(f["total"] == 2 and [h["page"] for h in f["hits"]] == [0, 1] and not f["cased"],
          f"search: every place the words are, page by page ({[(h['page'], h['match']) for h in f['hits']]})")
    h = f["hits"][0]
    check(h["match"] == "Testing is retrieval." and h["before"].endswith("next one easier.") and h["rects"],
          f"…each with its rectangles and the words around it ({h})")
    f = run("search", "--pdf", paper, "--text", "psychological")
    check(f["total"] == 1 and len(f["hits"][0]["rects"]) == 2 and f["hits"][0]["match"] == "psycho-logical",
          f"…a word a line broke with a hyphen is found whole ({f['hits']})")
    check(run("search", "--pdf", paper, "--text", "esting")["total"] == 3, "…inside words too, as a browser finds")
    check(run("search", "--pdf", paper, "--text", "it retrieves")["total"] == 1
          and run("search", "--pdf", paper, "--text", "itretrieves")["total"] == 0,
          "…the space between two words kept: words run together are not found")
    f = run("search", "--pdf", paper, "--text", "Testing")
    g = run("search", "--pdf", paper, "--text", "testing")
    check(f["cased"] and f["total"] == 2 and g["total"] == 3,
          f"…a capital typed makes the case count ({f['total']} with it, {g['total']} without)")
    check(run("search", "--pdf", paper, "--text", "e")["hits"] == [], "…one letter finds nothing yet")
    check(run("search", "--pdf", paper, "--text=-retrieval")["search"] == "-retrieval",
          "…words that start with a dash, as the page sends them (--text=…), are words")
    check(reading.read_text() == before, "…and nothing is written")

    # What was read on each day, from the reading notes alone.
    d = subprocess.run([str(READ), "days"], capture_output=True, text=True, env=env)
    days = json.loads(d.stdout)["days"]
    on15 = {r["title"]: r for r in days.get("2026-11-15", [])}
    on16 = {r["title"]: r for r in days.get("2026-11-16", [])}
    check(d.returncode == 0 and "Smith 2020" in on15 and on15["Smith 2020"]["pdf"] == paper and on15["Smith 2020"]["h"] >= 1,
          f"days: each day's papers, from the marks' own days ({days.get('2026-11-15')})")
    check("Smith 2020" in on16 and on16["Smith 2020"]["h"] + on16["Smith 2020"]["q"] >= 3, "…counted as highlights and questions that day")
    # A note saved in another encoding (Latin-1) never hides the others.
    latin = reading.parent / "Latin.md"
    latin.write_bytes(b'---\npdf: "[[lit/none.pdf]]"\n---\n# Caf\xe9\n\n> caf\xe9 au lait\n> \xe2\x80\x94 [[lit/none.pdf#page=1|p. 1]] \xc2\xb7 2026-11-15 ^h1\n')
    d = subprocess.run([str(READ), "days"], capture_output=True, text=True, env=env)
    on15 = {r["title"]: r for r in json.loads(d.stdout or "{}").get("days", {}).get("2026-11-15", [])}
    rd = subprocess.run([str(READ), "reading", "--days", "3650"], capture_output=True, text=True, env=env)
    st = subprocess.run([str(READ), "state", "--pdf", paper], capture_output=True, text=True, env=env)
    check(d.returncode == 0 and "Smith 2020" in on15 and "none" in on15 and rd.returncode == 0 and st.returncode == 0,
          f"a note that is not UTF-8 is read, and every other paper still listed ({d.stderr[-200:]}{rd.stderr[-200:]}{st.stderr[-200:]})")
    latin.unlink()

    # A scan (plan.md item 15, step 5): no words of its own; `ocr` reads it
    # into a copy with a text layer, kept in the state folder, and then it
    # is marked as any paper is. The original is never written.
    import shutil
    if all(shutil.which(x) for x in ("magick", "pdftoppm", "tesseract", "qpdf")):
        src = tmp / "typed.pdf"
        pdf(src, [["Reflexive thematic analysis is a method", "for finding patterns of meaning in data."]])
        subprocess.run(["pdftoppm", "-r", "150", "-png", "-singlefile", str(src), str(tmp / "scanpage")], check=True)
        scan = vault / "lit" / "scanned.pdf"
        subprocess.run(["magick", str(tmp / "scanpage.png"), "-units", "PixelsPerInch", "-density", "150", str(scan)], check=True)
        before = scan.read_bytes()
        s = run("state", "--pdf", "lit/scanned.pdf")
        check(s["scanned"] and not s["text"] and s["ocr"] == "", f"a scan has no words, and no copy yet ({s})")
        r = subprocess.run([str(READ), "ocr", "--pdf", "lit/scanned.pdf"], capture_output=True, text=True, env=env)
        lines = r.stdout.strip().split("\n")
        check(r.returncode == 0 and json.loads(lines[0]).get("ocr", {}).get("pages") == 1,
              f"ocr says how far it is, a line a page ({lines[0] if lines else r.stderr})")
        s = json.loads(lines[-1])
        check(s["scanned"] and s["text"] and s["ocr"].endswith(".pdf") and pathlib.Path(s["ocr"]).is_file()
              and str(tmp / "state") in s["ocr"], f"…then it has words, from a copy in the state folder ({s['ocr']})")
        check(scan.read_bytes() == before, "…and the scan itself is untouched")
        s = run("mark", "--pdf", "lit/scanned.pdf", "--page", "1", "--text", "thematic analysis", "--day", "2026-11-16")
        m = s["marks"][0]
        check(m["placed"] and m["boxes"] and abs(m["boxes"][0]["rects"][0][1] - 70) < 20,
              f"…and is marked as any paper is, where the words are ({m['boxes']})")
        r = subprocess.run([str(READ), "ocr", "--pdf", paper], capture_output=True, text=True, env=env)
        check(r.returncode != 0 and "words already" in r.stderr, "a PDF with words of its own is not read again")
    else:
        print("skip a scan read (magick, pdftoppm, tesseract or qpdf missing)")

    r = run("state", "--pdf", "lit/missing.pdf", ok=False)
    check(r.returncode != 0 and "no PDF" in r.stderr, "a PDF that is not there is refused")

    # A folder of papers linked into the vault is the vault's; `..` is not.
    pdf(tmp / "elsewhere" / "linked.pdf", [["A paper kept elsewhere."]])
    try:
        (vault / "shelf").symlink_to(tmp / "elsewhere", target_is_directory=True)
    except OSError:
        print("skip a linked folder (no symlinks here)")
    else:
        s = run("state", "--pdf", "shelf/linked.pdf")
        a = run("state", "--pdf", str(vault / "shelf" / "linked.pdf"))
        o = run("state", "--pdf", "../elsewhere/linked.pdf")
        check(s["pdf"] == a["pdf"] == "shelf/linked.pdf" and not s["outside"] and o["outside"],
              f"a PDF in a folder linked into the vault is in the vault; `..` out of it is not ({s['pdf']}, {o['pdf']})")
        (vault / "shelf").unlink()

    pass_2026_11_27(vault, run)
    held(tmp, env, run)
    moves()
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


HELD = """#!/usr/bin/env python3
import os, subprocess, sys
with open(os.environ["PDF_TRIES"], "a") as f:
    f.write("x")
if os.path.exists(os.environ["PDF_HELD"]):
    print("I/O Error: Couldn't open file", file=sys.stderr)
    sys.exit(1)
sys.exit(subprocess.run([os.environ["PDF_REAL"], *sys.argv[1:]]).returncode)
"""


def held(tmp: pathlib.Path, env: dict, run) -> None:
    """A PDF just written can be held a moment (on Windows, by its writer or
    a scanner), and pdftotext cannot open it. Tried again; and what that
    read gave is never kept, or the PDF stayed "a scan, no words" for good
    (2026-11-25, on GitHub's Windows machine)."""
    real = shutil.which("pdftotext")
    if not real:
        print("skip a PDF held a moment: no pdftotext")
        return
    bindir = tmp / "heldbin"
    bindir.mkdir()
    (bindir / "pdftotext").write_text(HELD)
    (bindir / "pdftotext").chmod(0o755)
    tries, lock = tmp / "tries", tmp / "held"
    lock.write_text("")
    pdf(env_vault(env) / "lit/held.pdf", [["Words a held file has."]])
    env2 = dict(env, PATH=str(bindir) + os.pathsep + env["PATH"], PDF_TRIES=str(tries), PDF_HELD=str(lock), PDF_REAL=real)
    r = subprocess.run([str(READ), "state", "--pdf", "lit/held.pdf"], capture_output=True, text=True, env=env2)
    s = json.loads(r.stdout) if r.returncode == 0 else {}
    check(not s.get("text") and 1 < len(tries.read_text()) <= 4,
          f"a PDF that cannot be opened is tried again, a few times once a run ({len(tries.read_text())} tries), and has no words yet")
    r = subprocess.run([str(READ), "acronyms", "--pdf", "lit/held.pdf"], capture_output=True, text=True, env=env2)
    kept = list((pathlib.Path(env["XDG_STATE_HOME"]) / "longhand" / "reading" / "acronyms").glob("*.json"))
    check(r.returncode == 0 and not kept, f"…its acronyms, none while it cannot be read, are not kept ({kept})")
    lock.unlink()
    s = run("state", "--pdf", "lit/held.pdf")
    check(s["text"] and s["pages"] == 1, f"…and let go, it is read: what the failed read gave was not kept ({s.get('pages')})")


def env_vault(env: dict) -> pathlib.Path:
    return pathlib.Path(json.loads(pathlib.Path(env["LONGHAND_CONFIG"]).read_text())["vault"])


def moves() -> None:
    """A paper moved or renamed (2026-11-16): by `move`, by Obsidian (the
    links rewritten, nothing else), by a file manager (nothing rewritten),
    and a note from before ids were kept. Each keeps its note, its
    conversation and its place."""
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-move-"))
    vault, state = tmp / "vault", tmp / "state"
    (vault / "human" / "Daily").mkdir(parents=True)
    (tmp / "config.json").write_text(json.dumps({"vault": str(vault), "daily": {"dir": "human/Daily"}}))
    env = dict(os.environ, XDG_STATE_HOME=str(state), LONGHAND_CONFIG=str(tmp / "config.json"))
    talks = vault / "agents" / "longhand" / "notes"
    talks.mkdir(parents=True)

    def run(*args, ok=True):
        r = subprocess.run([str(READ), *args], capture_output=True, text=True, env=env)
        if ok:
            assert r.returncode == 0, r.stderr
            return json.loads(r.stdout)
        return r

    def talk(rel):
        return talks / (hashlib.md5(rel.encode()).hexdigest()[:16] + ".json")

    def paper(rel, word):
        pdf(vault / rel, [[f"The {word} effect is large.", "Its cause is unknown."], [f"A second {word} page.", "End."]])

    def marked(rel):
        run("mark", "--pdf", rel, "--page", "1", "--text", "effect is large", "--day", "2026-11-15")
        run("mark", "--pdf", rel, "--page", "2", "--text", "second", "--kind", "q", "--day", "2026-11-15")
        talk(rel).write_text(json.dumps({"path": rel, "session": "s1", "turns": [{"role": "student", "text": "why?"}]}))
        (state / "longhand").mkdir(parents=True, exist_ok=True)
        places = state / "longhand" / "pdfs.json"
        p = json.loads(places.read_text()) if places.is_file() else {}
        p[rel] = {"page": 1, "frac": 0.5, "zoom": 1, "at": 1}
        places.write_text(json.dumps(p))

    def kept(rel, what):
        s = run("state", "--pdf", rel)
        t = json.loads(talk(rel).read_text()) if talk(rel).is_file() else {}
        places = json.loads((state / "longhand" / "pdfs.json").read_text())
        check(len(s["marks"]) == 2 and all(m["placed"] for m in s["marks"]) and t.get("path") == rel
              and rel in places, f"{what}: its marks, its conversation and its place follow it ({s['note']}, {t}, {list(places)})")
        return s

    # 1. `move`: the file, and all made about it.
    paper("human/test_alpha.pdf", "alpha")
    marked("human/test_alpha.pdf")
    s = run("move", "--pdf", "human/test_alpha.pdf", "--to", "projects/thesis/lit/alpha.pdf")
    check(not (vault / "human/test_alpha.pdf").exists() and (vault / "projects/thesis/lit/alpha.pdf").is_file()
          and s["moved"]["to"] == "projects/thesis/lit/alpha.pdf", f"move: the file moved ({s.get('moved')})")
    s = kept("projects/thesis/lit/alpha.pdf", "move")
    note = (vault / s["note"]).read_text()
    check(s["note"] == "human/Readings/alpha.md" and "# alpha\n" in note and "test_alpha" not in note
          and not talk("human/test_alpha.pdf").exists(),
          f"…a note named after the old file takes the new name; nothing points at the old path ({s['note']})")

    # Onto its own copy: the copy stays, the moved one goes. Onto another file: refused.
    paper("human/beta.pdf", "beta")
    marked("human/beta.pdf")
    (vault / "projects/thesis/lit").mkdir(parents=True, exist_ok=True)
    shutil.copy(vault / "human/beta.pdf", vault / "projects/thesis/lit/beta.pdf")
    paper("projects/thesis/lit/other.pdf", "other")
    r = run("move", "--pdf", "human/beta.pdf", "--to", "projects/thesis/lit/other.pdf", ok=False)
    check(r.returncode != 0 and "another file" in r.stderr and (vault / "human/beta.pdf").is_file(),
          "move onto a different file is refused, nothing touched")
    run("move", "--pdf", "human/beta.pdf", "--to", "projects/thesis/lit/")
    check(not (vault / "human/beta.pdf").exists(), "move onto its own copy (a folder given): the moved one goes")
    kept("projects/thesis/lit/beta.pdf", "…its note now the copy's")

    # A name the person gave the note stays.
    paper("human/gamma.pdf", "gamma")
    marked("human/gamma.pdf")
    (vault / "human/Readings/gamma.md").rename(vault / "human/Readings/My gamma notes.md")
    run("move", "--pdf", "human/gamma.pdf", "--to", "projects/thesis/lit/gamma-2019.pdf")
    check((vault / "human/Readings/My gamma notes.md").is_file(), "a note the person renamed keeps their name")

    # 2. Moved by Obsidian: the links rewritten, the plain path not.
    paper("human/delta.pdf", "delta")
    marked("human/delta.pdf")
    n = vault / "human/Readings/delta.md"
    n.write_text(n.read_text().replace("[[human/delta.pdf", "[[projects/thesis/lit/delta.pdf"))
    (vault / "human/delta.pdf").rename(vault / "projects/thesis/lit/delta.pdf")
    kept("projects/thesis/lit/delta.pdf", "moved by Obsidian")
    check('pdf-path: "projects/thesis/lit/delta.pdf"' in n.read_text(), "…and the note says its new path")

    # 3. Moved by a file manager: the note points at nothing; found by the file's id,
    #    already when its project lists its papers.
    paper("human/eps.pdf", "eps")
    marked("human/eps.pdf")
    run("tag", "--pdf", "human/eps.pdf", "--tag", "thesis")
    (vault / "human/eps.pdf").rename(vault / "projects/thesis/lit/eps-renamed.pdf")
    pp = run("papers", "--tag", "thesis", "--dir", "projects/thesis")["papers"]
    row = next((x for x in pp if x["title"] == "eps-renamed"), {})
    check(row.get("h") == 1 and row.get("q") == 1 and not any(x["pdf"] == "human/eps.pdf" for x in pp),
          f"moved by a file manager: its project's list finds its note by the file ({[x['pdf'] for x in pp]})")
    kept("projects/thesis/lit/eps-renamed.pdf", "…and opening it")

    # 4. A note from before ids were kept, its PDF moved: found by its quotes.
    paper("human/zeta.pdf", "zeta")
    marked("human/zeta.pdf")
    run("mark", "--pdf", "human/zeta.pdf", "--page", "1", "--text", "Its cause is unknown", "--day", "2026-11-15")
    n = vault / "human/Readings/zeta.md"
    n.write_text(re.sub(r'pdf-(path|id): .*\n', "", n.read_text()))
    (vault / "human/zeta.pdf").rename(vault / "projects/thesis/lit/zeta.pdf")
    s = run("state", "--pdf", "projects/thesis/lit/zeta.pdf")
    check(len(s["marks"]) == 3 and all(m["placed"] for m in s["marks"]) and talk("projects/thesis/lit/zeta.pdf").is_file(),
          "an old note, found by its quotes: its marks and conversation follow it")
    # …but never by a short phrase two papers share.
    paper("human/iota.pdf", "iota")
    marked("human/iota.pdf")
    n = vault / "human/Readings/iota.md"
    n.write_text(re.sub(r'pdf-(path|id): .*\n', "", n.read_text()))
    (vault / "human/iota.pdf").unlink()
    paper("human/kappa.pdf", "kappa")
    check(run("state", "--pdf", "human/kappa.pdf")["note"] == "", "…never by a short phrase another paper shares")

    # A paper with no marks is not taken for an orphan; a missing one is said.
    paper("human/eta.pdf", "eta")
    s = run("state", "--pdf", "human/eta.pdf")
    check(s["note"] == "", "a new paper is not given another paper's note")
    paper("human/theta.pdf", "theta")
    marked("human/theta.pdf")
    run("tag", "--pdf", "human/theta.pdf", "--tag", "thesis")
    (vault / "human/theta.pdf").unlink()
    pp = run("papers", "--tag", "thesis")["papers"]
    check(next(x for x in pp if x["title"] == "theta")["missing"], "a note whose PDF is gone is listed as missing")


if __name__ == "__main__":
    sys.exit(main())
