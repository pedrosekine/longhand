"""Your reading written back into Zotero (2026-12-09; agent/zoteronotes.py,
docs/zotero.md, "Your reading in Zotero"): a Zotero PDF's marks become one
note on its paper, kept up to date; its projects become the paper's
automatic tags; the person's own tags are never touched; a note changed or
deleted in Zotero is left alone until asked; Zotero closed is said —
against a stand-in for Zotero's local API (tests/test_getpdf.py's, with
notes). Never the person's own Zotero.

Run: python3 tests/test_zoteronotes.py
"""
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
READ = ROOT / "cli" / "longhand-read"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
from test_getpdf import World, att, item, pdf_bytes, serve  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


class Noted(World):
    """The stand-in, with child notes: made, read and changed by key."""

    def __init__(self, data, web):
        super().__init__(data, web)
        self.notes: dict[str, dict] = {}
        self.read_code = 0          # an answer to a single item's read (403: the API off; 500)
        self.tag_code = 0           # an answer to the paper's tags written, once

    def library(self, path, q):
        key = path.rsplit("/", 1)[1] if path.startswith("/api/users/0/items/") and path.count("/") == 5 else ""
        if key and self.read_code:
            return self.read_code, b"no", {}
        if key in self.notes:
            n = self.notes[key]
            return 200, json.dumps({"key": key, "version": n["version"], "data": {**n["data"], "version": n["version"]}}).encode(), {}
        return super().library(path, q)

    def write(self, path, heads, body, method="POST"):
        if heads.get("Zotero-API-Key") == "K" * 32 and heads.get("Zotero-Server-ID") == "SRVTEST1":
            if path == "/api/users/0/items" and json.loads(body)[0].get("itemType") == "note":
                doc = json.loads(body)[0]
                key = f"NOTE{len(self.notes):04d}"
                self.version += 1
                self.notes[key] = {"version": self.version, "data": {**doc, "key": key}}
                self.written.append(path)
                return 200, json.dumps({"success": {"0": key}, "successful": {}, "failed": {}}).encode(), {}
            key = path.rsplit("/", 1)[1]
            if method == "PATCH" and key not in self.notes and self.tag_code:
                code, self.tag_code = self.tag_code, 0
                return code, b"", {}
            if method == "PATCH" and key in self.notes:
                n = self.notes[key]
                if heads.get("If-Unmodified-Since-Version") != str(n["version"]):
                    return 412, b"", {}
                self.version += 1
                n["data"].update(json.loads(body))
                n["version"] = self.version
                self.written.append(path)
                return 204, b"", {"Last-Modified-Version": str(self.version)}
        return super().write(path, heads, body, method)


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-zoteronotes-"))
    vault, data = tmp / "vault", tmp / "Zotero"
    (vault / "human" / "Daily").mkdir(parents=True)
    projs = vault / "agents" / "longhand" / "knowledge" / "projects"
    projs.mkdir(parents=True)
    (projs / "adaptable.md").write_text("# Adaptable Design\n\n- Tag: `#adaptable`\n")
    world = Noted(data, {})
    base = serve(world)
    world.base = base + "/api"
    world.tops = [item("ITEMREAD", "Can Pahl and Beitz be a model of designing?", tags=[{"tag": "to cite"}])]
    pdf = data / "storage" / "ATTREAD1" / "Jensen - 2021 - Can Pahl.pdf"
    pdf.parent.mkdir(parents=True)
    filler = ["Filler words about design processes and their models, at some length here."] * 4
    pdf.write_bytes(pdf_bytes(tmp, "read.pdf", ["Procedures are adapted to the task.", "Designers follow the model loosely.", *filler]))
    world.atts = [att("ATTREAD1", "ITEMREAD", pdf.name, md5="0" * 32)]
    cfg = {"vault": str(vault), "daily": {"dir": "human/Daily"}, "zotero": {"url": world.base, "dir": str(data)}}
    (tmp / "config.json").write_text(json.dumps(cfg))
    (tmp / "t").mkdir()
    env = dict(os.environ, XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(tmp / "xdg"),
               LONGHAND_CONFIG=str(tmp / "config.json"), TMPDIR=str(tmp / "t"),
               no_proxy="127.0.0.1,localhost", NO_PROXY="127.0.0.1,localhost")

    def run(*args):
        r = subprocess.run([sys.executable, str(READ), *args], capture_output=True, text=True, env=env, timeout=120)
        assert r.returncode == 0, r.stderr
        return [json.loads(x) for x in r.stdout.splitlines() if x.strip()]

    p = str(pdf)
    st = run("state", "--pdf", p)[-1]
    check(st["zotero"]["sent"]["state"] == "none", f"nothing marked yet: nothing to write ({st['zotero']['sent']})")
    run("mark", "--pdf", p, "--page", "1", "--text", "Procedures are adapted to the task.", "--day", "2026-12-09")
    run("tag", "--pdf", p, "--tag", "adaptable")
    st = run("state", "--pdf", p)[-1]
    check(st["zotero"]["sent"]["state"] == "new", f"marked: not yet in Zotero ({st['zotero']['sent']})")
    n_tops = len(world.tops)

    got = run("zotero-send", "--pdf", p)[-1]
    check(got["state"] == "sent" and got["note"] in world.notes, f"sent: one note made in Zotero ({got})")
    note = world.notes.get(got["note"], {}).get("data", {})
    body = note.get("note", "")
    check(note.get("parentItem") == "ITEMREAD" and note.get("tags") == [{"tag": "Longhand", "type": 1}],
          f"…under the paper, with Zotero's automatic tag Longhand ({note.get('parentItem')}, {note.get('tags')})")
    check("Procedures are adapted to the task." in body and 'href="zotero://open-pdf/library/items/ATTREAD1?page=1"' in body
          and "#adaptable" in body and "<blockquote>" in body, f"…holding the highlight, its page as a link into Zotero, its project ({body[:400]})")
    tags = world.tops[0]["data"]["tags"]
    check({"tag": "to cite"} in tags and {"tag": "#adaptable", "type": 1} in tags and len(world.tops) == n_tops,
          f"the paper gets the project as an automatic tag; its own tag kept; no other item made ({tags})")
    check(run("state", "--pdf", p)[-1]["zotero"]["sent"]["state"] == "sent", "the PDF's state says it is in Zotero")
    led = json.loads((vault / ".longhand" / "zotero-notes.json").read_text())["notes"]["ATTREAD1"]
    check(led["note"] == got["note"] and led["item"] == "ITEMREAD", f"kept in the vault, for the other computers ({led})")

    # Unchanged: nothing written again.
    n_written = len(world.written)
    run("zotero-send", "--pdf", p)
    check(len(world.written) == n_written, f"sent again with nothing new: nothing written ({world.written[n_written:]})")

    # A question and a comment: the same note brought up to date.
    run("mark", "--pdf", p, "--page", "1", "--text", "Designers follow the model loosely.", "--kind", "q", "--day", "2026-12-09")
    check(run("state", "--pdf", p)[-1]["zotero"]["sent"]["state"] == "due", "a new mark: due to be sent")
    again = run("zotero-send", "--pdf", p)[-1]
    body = world.notes[got["note"]]["data"]["note"]
    check(again["note"] == got["note"] and len(world.notes) == 1 and "<strong>Question</strong>" in body
          and "Designers follow the model loosely." in body, f"…the same note updated, the question in it ({again})")

    # Changed in Zotero: left alone, said; force writes it over.
    world.version += 1
    world.notes[got["note"]]["data"]["note"] += "<p>My own words in Zotero</p>"
    world.notes[got["note"]]["version"] = world.version
    run("mark", "--pdf", p, "--page", "1", "--text", "Filler words about design processes", "--day", "2026-12-09")
    ch = run("zotero-send", "--pdf", p)[-1]
    check(ch["state"] == "changed" and "My own words in Zotero" in world.notes[got["note"]]["data"]["note"],
          f"a note changed in Zotero is left as it is, and said so ({ch})")
    check(run("state", "--pdf", p)[-1]["zotero"]["sent"]["state"] == "changed", "…and stays so")
    fo = run("zotero-send", "--pdf", p, "--force")[-1]
    body = world.notes[got["note"]]["data"]["note"]
    check(fo["state"] == "sent" and "My own words" not in body and "Filler words" in body, f"--force writes it over ({fo})")

    # The project tag taken off the reading note: taken off the paper.
    nf = next(pathlib.Path(x) for x in (vault).rglob("*.md") if "zotero: \"ATTREAD1\"" in pathlib.Path(x).read_text())
    nf.write_text(re.sub(r"(?m)^#adaptable\s*$", "", nf.read_text()))
    run("zotero-send", "--pdf", p)
    tags = world.tops[0]["data"]["tags"]
    check({"tag": "to cite"} in tags and not any(t["tag"] == "#adaptable" for t in tags),
          f"a project tag gone from the reading note is taken off the paper, its own tag kept ({tags})")

    # Deleted in Zotero: not made again unless asked.
    world.notes.pop(got["note"])
    run("mark", "--pdf", p, "--page", "1", "--text", "at some length here.", "--day", "2026-12-09")
    de = run("zotero-send", "--pdf", p)[-1]
    check(de["state"] == "deleted" and not world.notes, f"a note deleted in Zotero is not made again ({de})")
    re_ = run("zotero-send", "--pdf", p, "--force")[-1]
    check(re_["state"] == "sent" and len(world.notes) == 1, f"…unless asked ({re_})")

    # The local API turned off, or Zotero busy: a failed try, never "deleted" (2026-12-09 review).
    led_path = vault / ".longhand" / "zotero-notes.json"
    n_notes = len(world.notes)
    run("mark", "--pdf", p, "--page", "1", "--text", "Procedures are adapted", "--day", "2026-12-09")
    for code in (403, 500):
        world.read_code = code
        off = run("zotero-send", "--pdf", p)[-1]
        check(off["state"] == "failed" and len(world.notes) == n_notes, f"Zotero answering {code} to the note: failed, not deleted ({off})")
    world.read_code = 0
    check(run("zotero-send", "--pdf", p)[-1]["state"] == "sent", "…and written once Zotero answers again")

    # The note made, the tags not: the next try neither makes a second note
    # nor takes it for one the person changed.
    led = json.loads(led_path.read_text())
    led["notes"].pop("ATTREAD1")
    led_path.write_text(json.dumps(led))
    world.notes.clear()
    world.tag_code = 500
    run("tag", "--pdf", p, "--tag", "adaptable")
    half = run("zotero-send", "--pdf", p)[-1]
    kept_note = json.loads(led_path.read_text())["notes"]["ATTREAD1"].get("note")
    check(half["state"] == "failed" and len(world.notes) == 1 and kept_note in world.notes,
          f"the tags refused after the note was made: failed, the note's key kept ({half}, {kept_note})")
    whole = run("zotero-send", "--pdf", p)[-1]
    tags = world.tops[0]["data"]["tags"]
    check(whole["state"] == "sent" and len(world.notes) == 1 and whole["note"] == kept_note
          and any(t["tag"] == "#adaptable" for t in tags), f"…then sent: the same note, the tags on ({whole}, {len(world.notes)} notes)")

    # A PDF on its own in Zotero: no paper to hang a note under, said, not tried on each open.
    alone = data / "storage" / "ATTALONE" / "alone.pdf"
    alone.parent.mkdir(parents=True)
    alone.write_bytes(pdf.read_bytes())
    world.tops.append({"key": "ATTALONE", "version": 1, "meta": {}, "data": {"key": "ATTALONE", "itemType": "attachment",
                       "linkMode": "imported_file", "contentType": "application/pdf", "filename": "alone.pdf", "md5": "0" * 32}})
    world.atts.append(att("ATTALONE", "", "alone.pdf", md5="0" * 32))
    world.atts[-1]["data"].pop("parentItem")
    world.version += 1
    run("mark", "--pdf", str(alone), "--page", "1", "--text", "Procedures are adapted to the task.", "--day", "2026-12-09")
    n_written = len(world.written)
    al = run("zotero-send", "--pdf", str(alone))[-1]
    check(al["state"] == "alone" and len(world.written) == n_written, f"a PDF on its own in Zotero: said, nothing written ({al})")
    check(run("state", "--pdf", str(alone))[-1]["zotero"]["sent"]["state"] == "alone", "…and its state stays so: not tried on every open")

    # Zotero's Deny: kept, so its dialog is not put up on every open and mark.
    (tmp / "state" / "longhand" / "zotero-key.json").unlink()
    world.deny = True
    run("mark", "--pdf", p, "--page", "1", "--text", "Filler words about design", "--day", "2026-12-09")
    asked = world.authorized
    dn = run("zotero-send", "--pdf", p)[-1]
    check(dn["state"] == "refused" and world.authorized == asked + 1, f"Zotero's Deny: said as refused ({dn})")
    check(run("state", "--pdf", p)[-1]["zotero"]["sent"]["state"] == "refused", "…and kept: the page does not ask again by itself")
    world.deny = False

    # Zotero closed.
    cfg["zotero"]["url"] = "http://127.0.0.1:9/api"
    (tmp / "config.json").write_text(json.dumps(cfg))
    run("mark", "--pdf", p, "--page", "1", "--text", "Designers follow", "--day", "2026-12-09")
    cl = run("zotero-send", "--pdf", p)[-1]
    check(cl["state"] in ("failed", "none") and cl.get("say"), f"Zotero closed: not written, said why ({cl})")

    shutil.rmtree(tmp, ignore_errors=True)
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
