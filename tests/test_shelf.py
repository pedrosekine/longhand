"""A task's shelf (agent/shelf.py; docs/explorations/task-card): the
documents the agent makes inside a task's card, their versions, the series
a task is one of, and the runner's side of it — a document an answer makes
in a card is written to the shelf and nowhere else, the card is told of it
(`thread`), and a version is read and gone back to (`shelf`). Against a
stub model, a throwaway vault and state.

Run: python3 tests/test_shelf.py
"""
import datetime as dt
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
AGENT = ROOT / "agent" / "longhand-agent"
sys.path.insert(0, str(ROOT / "agent"))
import blocks  # noqa: E402
import shelf  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


# The model: a document when asked to MAKE one, changed when asked to
# CHANGE it, for the series when asked for the SERIES; four at once on MANY.
STUB = """#!/usr/bin/env python3
import json, os, sys
d = os.environ["STUB_DIR"]
args = sys.argv[1:]
if args[:1] != ["run"]:
    sys.exit(0)
n = len([f for f in os.listdir(d) if f.startswith("call-")])
stdin = sys.stdin.read()
json.dump({"argv": args, "stdin": stdin}, open(os.path.join(d, f"call-{n}.json"), "w"))
said = (args[-1] + stdin).split("# The student says")[-1]
reply = {"reply": f"answer {n}", "knowledge": [], "read": []}
if "MAKE" in said:
    reply["documents"] = [{"title": "Diary template", "scope": "series" if "SERIES" in said else "task",
                           "text": "# Diary\\n\\n## What happened\\n\\n## What I learnt\\n"}]
if "CHANGE" in said:
    reply["documents"] = [{"title": "Diary template", "scope": "series" if "SERIES" in said else "task",
                           "text": "# Diary\\n\\n## What happened\\n\\n## Methods\\n\\n## What I learnt\\n"}]
if "MANY" in said:
    reply["documents"] = [{"title": f"Doc {i}", "text": f"words {i}"} for i in range(4)]
if "READDOC" in said and "# What you asked for" not in stdin:
    reply = {"reply": "", "read": [{"file": "agents/longhand/tasks/s-studio-reflective-research-diary/Diary template.md"}], "knowledge": []}
if "LINKS" in said:
    reply["links"] = [{"to": "projects/studio/docs/Jones 2021 Teams.pdf"}, {"to": "Teams note"},
                      {"to": "https://www.example.org/teams?x=1"}, {"to": "projects/studio/docs/missing.pdf"},
                      {"to": "Private/diary.md"}, {"to": "../../outside.pdf"}]
if "OUTSIDE" in said:
    reply["links"] = [{"to": "../../outside.pdf"}, {"to": "[[../Daily/x.md]]"}]
if "FILELINK_REL" in said:
    reply["file"] = [{"document": "Uzzi 2013", "project": "studio"}]
    reply["links"] = [{"to": "projects/studio/docs/Uzzi 2013.pdf"}]
elif "FILELINK" in said:
    reply["file"] = [{"document": "Wuchty 2007", "project": "studio"}]
    reply["links"] = [{"to": "Wuchty 2007"}]
if "SERIESLINK" in said:
    reply["links"] = [{"to": "https://example.org/diary-guide", "scope": "series"}]
if "ESCAPE" in said:
    reply["documents"] = [{"title": "../../../Daily/owned", "text": "outside"}]
print(json.dumps({"type": "text", "sessionID": "ses_shelf", "part": {"type": "text", "text": "```json\\n" + json.dumps(reply) + "\\n```"}}))
"""


def units(tmp: pathlib.Path) -> None:
    # Which tasks are a series: the same words but for one number alone.
    stems = {"Reflective Research Diary 3": "reflective research diary", "Assignment #2": "assignment",
             "Week 3: reading": "week reading", "Diary 3.": "diary",
             "read ch. 4-5 and take notes": "", "Print the A0 poster": "", "Essay 2 draft 1": "",
             "send it by 2026-12-04": "", "v1.2 release": "", "AI literacy module": "", "do 5": "",
             "Write 500 words for thesis": "", "Read 2 papers": "", "Submit 2026 form": "",
             "Annotated bibliography, 10 entries": ""}
    got = {t: shelf.series_stem(t) for t in stems}
    check(got == stems, f"a series is the words without their one number, and nothing else is ({ {k: v for k, v in got.items() if v != stems[k]} })")
    check(shelf.series_key("studio", "Reflective Research Diary 3") == shelf.series_key("studio", "reflective research diary 12")
          != shelf.series_key("thesis", "Reflective Research Diary 3") and shelf.series_key("studio", "Book the plotter") == "",
          "the tasks of one series share its key, in their project only")
    check(shelf.clean_title("  ../a/b: Diary *template*.md ") == "a-b Diary template"
          and shelf.clean_title("template (winter 2026/27)") == "template (winter 2026-27)"
          and shelf.clean_title("x" * 200) == "x" * shelf.TITLE_MAX and shelf.clean_title("/..") == "",
          f"a document's name is a file's, never a path ({shelf.clean_title('  ../a/b: Diary *template*.md ')!r})")

    f = tmp / "agent" / "tasks" / "t-abc123"
    a = shelf.write(f, "Plan", "one\ntwo\n", "agent", "make a  plan\nfor it", "2026-12-01T10:00:00")
    check(a == {"title": "Plan", "n": 1, "added": 3, "removed": 0, "new": True, "same": False}
          and (f / "Plan.md").read_text() == "one\ntwo\n", f"a document made is a plain file, its first version kept ({a})")
    b = shelf.write(f, "Plan", "one\ntwo\n", "agent", "again", "2026-12-01T10:01:00")
    check(b["same"] and b["n"] == 1 and len(shelf.versions(f, "Plan")) == 1, "the same words again make no version")
    c = shelf.write(f, "Plan", "one\n2\nthree", "agent", "change it", "2026-12-01T10:02:00")
    vs = shelf.versions(f, "Plan")
    check(c["n"] == 2 and (c["added"], c["removed"]) == (2, 1) and [v["n"] for v in vs] == [1, 2]
          and vs[0]["why"] == "make a plan for it" and vs[1]["who"] == "agent",
          f"a change is a new version, saying why and how many lines it added and took out ({c}, {vs})")
    check(shelf.read(f, "Plan", 1) == "one\ntwo\n" and shelf.read(f, "Plan") == "one\n2\nthree\n", "every version is kept whole")
    r = shelf.restore(f, "Plan", 1, "2026-12-01T10:03:00")
    vs = shelf.versions(f, "Plan")
    check(r == {"title": "Plan", "n": 3, "same": False} and (f / "Plan.md").read_text() == "one\ntwo\n"
          and vs[-1]["from"] == 1 and vs[-1]["who"] == "you" and shelf.read(f, "Plan", 2) == "one\n2\nthree\n",
          f"going back is a new version: what came after is still there ({r}, {vs[-1]})")
    check(shelf.restore(f, "Plan", 1)["same"] and len(shelf.versions(f, "Plan")) == 3, "going back to what it is makes none")
    # Changed by hand (Obsidian): kept as a version of the student's before it is written over.
    (f / "Plan.md").write_text("one\ntwo\nmine\n")
    listed = shelf.docs(f, tmp, "task")
    check(listed[0]["hand"] and listed[0]["who"] == "you" and listed[0]["n"] == 3, f"a change by hand is said on the shelf ({listed[0]})")
    d = shelf.write(f, "Plan", "rewritten\n", "agent", "rewrite", "2026-12-01T10:05:00")
    vs = shelf.versions(f, "Plan")
    check(d["n"] == 5 and vs[3]["who"] == "you" and vs[3]["why"] == "changed by hand" and shelf.read(f, "Plan", 4) == "one\ntwo\nmine\n",
          f"…and kept as a version before the agent writes over it ({[(v['n'], v['who']) for v in vs]})")
    # The log lost: the versions are still read from their files.
    (f / ".history" / "Plan" / "log.jsonl").unlink()
    check([v["n"] for v in shelf.versions(f, "Plan")] == [1, 2, 3, 4, 5] and shelf.read(f, "Plan", 2) == "one\n2\nthree\n",
          "without its log a document still has every version")
    # Off the shelf: the file goes, the versions stay, restore(0) brings it
    # back (Ctrl+Z), and a new one carries on.
    check(shelf.remove(f, "Plan") and not (f / "Plan.md").exists() and shelf.docs(f, tmp, "task") == []
          and shelf.read(f, "Plan", 5) == "rewritten\n", "a document taken off the shelf keeps its history")
    back0 = shelf.restore(f, "Plan", 0, "2026-12-01T10:05:30")
    check(not back0["same"] and (f / "Plan.md").read_text() == "rewritten\n" and shelf.remove(f, "Plan"),
          f"restore(0) brings a removed document back with its latest words ({back0})")
    e = shelf.write(f, "Plan", "back\n", "agent", "", "2026-12-01T10:06:00")
    check(e["n"] == 7 and not e["new"], f"…and one made again under its name carries on from it ({e})")
    for bad, why in ((("", "x"), "no name"), (("Plan", "  \n"), "no words"), (("Plan", "x" * (shelf.TEXT_MAX + 1)), "too long")):
        try:
            shelf.write(f, *bad)
            check(False, f"a document with {why} is refused")
        except shelf.Refused:
            check(True, f"a document with {why} is refused")
    # Names alike but for their case are one document (a Mac's disk holds
    # them as one file); a name Windows keeps for itself is not used.
    g = shelf.write(f, "plan", "lower\n", "agent", "", "2026-12-01T10:07:00")
    check(g["title"] == "Plan" and g["n"] == 8 and sorted(p.name for p in f.glob("*.md")) == ["Plan.md"],
          f"a name alike but for its case is the same document ({g}, {sorted(p.name for p in f.glob('*.md'))})")
    check(shelf.clean_title("NUL") == "NUL (document)" and shelf.clean_title("con.md") == "con (document)" and shelf.clean_title("Console") == "Console",
          "a name Windows keeps for itself is not a document's")
    # Line ends are not a change by hand; a file Syncthing set aside is not a document.
    (f / "Plan.md").write_bytes(b"lower\r\n")
    h = shelf.write(f, "Plan", "lower", "agent", "", "2026-12-01T10:08:00")
    check(h["same"] and not shelf.docs(f, tmp, "task")[0]["hand"], f"other line ends are the same words: no version ({h})")
    (f / "Plan.sync-conflict-20261201-101010-ABCDEFG.md").write_text("other machine\n")
    check([d["title"] for d in shelf.docs(f, tmp, "task")] == ["Plan"], "a file the sync set aside is not listed as a document")
    # A damaged log is versions without their facts, never an error.
    (f / ".history" / "Plan" / "log.jsonl").write_text('{"n": 1, "added": "x"}\n[1]\nnot json\n{"n": "8", "why": "kept"}\n')
    vs = shelf.versions(f, "Plan")
    check([v["n"] for v in vs] == [1, 2, 3, 4, 5, 6, 7, 8] and vs[0]["added"] == 0 and vs[-1]["why"] == "kept",
          f"a damaged log gives the versions it can, and no error ({[(v['n'], v['added']) for v in vs][:2]})")
    # A file put on the shelf by hand is read by its own name, whatever it is.
    (f / "Week #3 plan.md").write_text("by hand\n")
    check(shelf.read(*shelf.locate(tmp / "agent", tmp, "agent/tasks/t-abc123/Week #3 plan.md")) == "by hand\n",
          "a file placed on a shelf by hand is read by the name it has")
    # Only a file straight inside a shelf is reached by its path.
    agent = tmp / "agent"
    ok = shelf.locate(agent, tmp, "agent/tasks/t-abc123/Plan.md")
    refused = 0
    for rel in ("agent/tasks/t-abc123/../../../note.md", "Daily/2026-12-01.md", "agent/tasks/Plan.md",
                "agent/tasks/t-abc123/.history/Plan/0001.md", "agent/tasks/t-abc123/Plan.txt", "agent/other/t-abc123/Plan.md"):
        try:
            shelf.locate(agent, tmp, rel)
        except shelf.Refused:
            refused += 1
    check(ok == (f.resolve(), "Plan") and refused == 6, f"a document is named by its path, and only a shelf's is one ({refused} of 6 refused)")


def runner(tmp: pathlib.Path) -> None:
    vault = tmp / "vault"
    (vault / "Daily").mkdir(parents=True)
    today = dt.date.today()
    day, yday = today.isoformat(), (today - dt.timedelta(days=1)).isoformat()
    # Diary 2, yesterday, done, with the template linked under it; diary 3
    # today, with its id; a task of another kind beside it.
    (vault / "Daily" / f"{yday}.md").write_text(
        "# Studio #studio\n\n- [x] Reflective Research Diary 2 ✅ " + yday + "\n  - from [[Diary template 2025]]\n  - a plain line\n")
    # The agent ran yesterday too, so yesterday is not before its horizon
    # (a day it may not see gives nothing to a series: `visible_only`).
    (vault / "agents" / "longhand" / "daily").mkdir(parents=True)
    (vault / "agents" / "longhand" / "daily" / f"{yday}.json").write_text(json.dumps({"blocks": {}}))
    diary = "- [ ] Reflective Research Diary 3 ^tk3f9q2"
    plain = "- [ ] Book the plotter ^tplot01"
    (vault / "Daily" / f"{day}.md").write_text(f"# Studio #studio\n\n{diary}\n\n{plain}\n\n- [ ] no id on this one\n")
    cfgdir = tmp / "config"
    (cfgdir / "longhand").mkdir(parents=True)
    cfg = cfgdir / "longhand" / "config.json"
    downloads = tmp / "Downloads"
    downloads.mkdir()
    cfg.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily", "format": "YYYY-MM-DD"},
                               "agentDir": "agents/longhand", "model": "stub/m", "inbox": str(downloads)}))
    bindir = tmp / "bin"
    bindir.mkdir()
    (bindir / "opencode").write_text(STUB)
    (bindir / "opencode").chmod(0o755)
    stub = tmp / "stub"
    stub.mkdir()
    env = dict(os.environ, LONGHAND_CONFIG=str(cfg), XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(cfgdir),
               STUB_DIR=str(stub), PATH=f"{bindir}{os.pathsep}{os.environ['PATH']}")

    def agent(*args, ok=True):
        r = subprocess.run([sys.executable, str(AGENT), *args], capture_output=True, text=True, env=env, stdin=subprocess.DEVNULL)
        if ok:
            assert r.returncode == 0, r.stderr + r.stdout
        return r

    def calls():
        # By number: "call-10" sorts before "call-2" as words.
        return [json.loads(f.read_text()) for f in sorted(stub.glob("call-*.json"), key=lambda f: int(f.stem.split("-")[1]))]

    def thread(key):
        return json.loads(agent("thread", "--key", key).stdout)

    agent("install")
    h = blocks.split(diary)[0]["hash"]
    hp = blocks.split(plain)[0]["hash"]
    tasks = vault / "agents" / "longhand" / "tasks"
    series = tasks / "s-studio-reflective-research-diary"

    # Outside a card, nothing is made, and the agent is not told it could.
    agent("chat", "--hash", h, "--message", "MAKE the template", "--date", day)
    check(not tasks.exists() and "its documents" not in calls()[-1]["stdin"],
          "a document asked for outside a card is not made, and the agent is not told of a shelf")
    t = thread("^tk3f9q2")
    check(any("only made in a task's card" in x for x in t["turns"][-1].get("unoffered", [])),
          f"…and the turn says it was not ({t['turns'][-1].get('unoffered')})")

    # In the card: told how, and what it makes is on the shelf at once.
    agent("chat", "--hash", h, "--message", "MAKE the template for the SERIES", "--date", day, "--card", "k3f9q2")
    told = calls()[-1]
    told = told["stdin"] + told["argv"][-1]
    check("# This task's card: its documents" in told and "“Reflective Research Diary”" in told and "No document yet." in told,
          "in a card the agent is told it may make documents, the series named, the shelf as it is")
    check((series / "Diary template.md").read_text().startswith("# Diary\n") and not (tasks / "t-k3f9q2").exists(),
          f"a document for the series is written on the series' shelf ({sorted(p.name for p in tasks.iterdir())})")
    t = thread("^tk3f9q2")
    made = t["turns"][-1].get("made") or []
    check(len(made) == 1 and made[0]["title"] == "Diary template" and made[0]["scope"] == "series" and made[0]["n"] == 1 and made[0]["new"]
          and made[0]["rel"] == "agents/longhand/tasks/s-studio-reflective-research-diary/Diary template.md",
          f"the answer says what it made ({made})")
    check([d["title"] for d in t["shelf"]["series"]] == ["Diary template"] and t["shelf"]["task"] == [] and t["shelf"]["name"] == "Reflective Research Diary",
          f"the card is told of its shelf ({t['shelf']})")
    check(t["series"] and t["series"]["name"] == "Reflective Research Diary"
          and [(o["title"], o["done"], o["links"]) for o in t["series"]["others"]] == [("Reflective Research Diary 2", True, ["- from [[Diary template 2025]]"])],
          f"…and of its series: the earlier one, done, and the line under it that holds a link ({t['series']})")

    # Changed: a new version, the shelf's words sent so it could be.
    agent("chat", "--hash", h, "--message", "CHANGE it for the SERIES: add methods", "--date", day, "--card", "k3f9q2")
    told = calls()[-1]
    told = told["stdin"] + told["argv"][-1]
    check("“Diary template” (the series, version 1" in told and "## What I learnt" in told,
          "the next message carries the document as it is, to be changed")
    t = thread("^tk3f9q2")
    d = t["shelf"]["series"][0]
    check(d["n"] == 2 and (d["added"], d["removed"]) == (2, 0) and d["why"] == "CHANGE it for the SERIES: add methods"
          and [v["n"] for v in d["versions"]] == [1, 2] and t["turns"][-1]["made"][0]["n"] == 2 and not t["turns"][-1]["made"][0]["new"],
          f"a change is version 2, with why and what it added ({d})")

    # The card's own commands: a version's words, back to it.
    rel = d["rel"]
    got = json.loads(agent("shelf", "read", "--rel", rel, "--version", "1").stdout)
    check(got["n"] == 1 and "## Methods" not in got["text"] and len(got["versions"]) == 2, "a version is read whole")
    now = json.loads(agent("shelf", "read", "--rel", rel).stdout)
    check(now["n"] == 2 and "## Methods" in now["text"], "…and the document as it is")
    back = json.loads(agent("shelf", "restore", "--rel", rel, "--version", "1").stdout)
    check(back["n"] == 3 and "## Methods" not in (series / "Diary template.md").read_text()
          and "## Methods" in json.loads(agent("shelf", "read", "--rel", rel, "--version", "2").stdout)["text"],
          f"going back makes version 3, and version 2 is still there ({back})")
    r = agent("shelf", "read", "--rel", f"Daily/{day}.md", ok=False)
    check(r.returncode != 0 and "not a document on a task's shelf" in r.stderr, f"a note is not read as a document ({r.stderr.strip()!r})")

    # The series' shelf is every one of its tasks'; a task in no series has its own.
    agent("chat", "--hash", hp, "--message", "MAKE one for the SERIES", "--date", day, "--card")       # no id said: the block's first box
    check((tasks / "t-plot01" / "Diary template.md").exists(),
          "a task in no series keeps what is made on its own shelf, whatever the answer said")
    tp = thread("^tplot01")
    check([x["title"] for x in tp["shelf"]["task"]] == ["Diary template"] and tp["shelf"]["series"] == [] and tp["series"] is None,
          f"…and its card is told so ({tp['shelf']}, {tp['series']})")

    # A card's box under a line that is no box (a bullet it hangs from): the
    # card names it, and what is made is on its shelf, not refused.
    nested = "- Thesis admin\n  - [ ] Write the abstract ^tnest01\n  - [ ] Another one ^tnest02"
    with (vault / "Daily" / f"{day}.md").open("a") as fh:
        fh.write("\n" + nested + "\n")
    hn = blocks.split(nested)[0]["hash"]
    agent("chat", "--hash", hn, "--message", "MAKE one", "--date", day, "--card", "nest02")
    check((tasks / "t-nest02" / "Diary template.md").exists() and not (tasks / "t-nest01").exists(),
          f"a card's box inside a block is the one the card names ({sorted(p.name for p in tasks.iterdir())})")
    # Its own documents are read by their path, whatever folders are switched on.
    before = len(calls())
    agent("chat", "--hash", h, "--message", "READDOC and tell me what it says", "--date", day, "--card", "k3f9q2")
    seen = "".join(c["stdin"] + c["argv"][-1] for c in calls()[before:])
    check("# What you asked for" in seen and "## What happened" in seen.split("# What you asked for")[-1] and "not read" not in seen.split("# What you asked for")[-1],
          "a document of a shelf asked for in `read` is read, though its folder is not one switched on")
    # A task ticked keeps its card: its thread, what is under it, its shelf.
    note_now = (vault / "Daily" / f"{day}.md").read_text()
    (vault / "Daily" / f"{day}.md").write_text(note_now.replace("- [ ] Book the plotter ^tplot01", f"- [x] Book the plotter ✅ {day} ^tplot01"))
    done = thread("^tplot01")
    check([x["title"] for x in done["shelf"]["task"]] == ["Diary template"] and done["chat"] and done["title"] == "Book the plotter",
          f"a task ticked keeps its card: its shelf and its chat ({done['title']!r}, {done['chat']}, {done['shelf']['task'] and done['shelf']['task'][0]['title']})")
    (vault / "Daily" / f"{day}.md").write_text(note_now)

    # No more than three an answer, and never outside the shelf.
    agent("chat", "--hash", hp, "--message", "MANY", "--date", day, "--card")
    tp = thread("^tplot01")
    check(sorted(x["title"] for x in tp["shelf"]["task"]) == ["Diary template", "Doc 0", "Doc 1", "Doc 2"]
          and any("more than 3" in x for x in tp["turns"][-1].get("unoffered", [])),
          f"three documents an answer at most, the rest said ({[x['title'] for x in tp['shelf']['task']]})")
    agent("chat", "--hash", hp, "--message", "ESCAPE", "--date", day, "--card")
    check(not (vault / "Daily" / "owned.md").exists() and (tasks / "t-plot01" / "Daily-owned.md").exists()
          and sorted(p.name for p in (vault / "Daily").iterdir()) == [f"{yday}.md", f"{day}.md"],
          "a name that is a path is a name: nothing is written outside the shelf")

    # Links (2026-12-03, the student: "the agent can act inside the card
    # without my permission"): kept on the shelf, never in the note, only
    # to files the agent may see, at once.
    docs = vault / "projects" / "studio" / "docs"
    docs.mkdir(parents=True)
    (docs / "Jones 2021 Teams.pdf").write_bytes(b"%PDF-1.4 teams")
    (vault / "projects" / "studio" / "Teams note.md").write_text("# Teams note\n\nwords\n")
    (vault / "Private").mkdir()
    (vault / "Private" / "diary.md").write_text("# mine\n")
    note_before = (vault / "Daily" / f"{day}.md").read_text()
    agent("chat", "--hash", h, "--message", "LINKS please", "--date", day, "--card", "k3f9q2")
    told = calls()[-1]
    told = told["stdin"] + told["argv"][-1]
    check("# This task's card: its links" in told and "No link yet." in told,
          "in a card the agent is told it may link, and that nothing is linked yet")
    t = thread("^tk3f9q2")
    on = [x["to"] for x in t["shelf"]["links"]]
    check(on == ["projects/studio/docs/Jones 2021 Teams.pdf", "projects/studio/Teams note.md", "https://www.example.org/teams?x=1"]
          and all(x["scope"] == "task" and x["shelf"] == "agents/longhand/tasks/t-k3f9q2" for x in t["shelf"]["links"]),
          f"a paper by its path, a note by its name and a web address are on the task's shelf ({t['shelf']['links']})")
    check([x["say"] for x in t["shelf"]["links"]] == ["Jones 2021 Teams", "Teams note", "example.org"],
          f"…each named as the card shows it ({[x['say'] for x in t['shelf']['links']]})")
    left = t["turns"][-1].get("unoffered") or []
    check(sum("no file by that path or name that you may see" in x for x in left) == 2 and any("more than 5" in x for x in left),
          f"a file that is not there and one in a folder it may not see are not linked, nor a sixth, and each is said ({left})")
    check([x["say"] for x in t["turns"][-1].get("linked") or []] == ["Jones 2021 Teams", "Teams note", "example.org"],
          "the answer says what it linked")
    check((vault / "Daily" / f"{day}.md").read_text() == note_before, "nothing is written into the note")
    agent("chat", "--hash", h, "--message", "LINKS again", "--date", day, "--card", "k3f9q2")
    told = calls()[-1]
    told = told["stdin"] + told["argv"][-1]
    t = thread("^tk3f9q2")
    check(len(t["shelf"]["links"]) == 3 and [x["new"] for x in t["turns"][-1]["linked"]] == [False, False, False]
          and "- projects/studio/docs/Jones 2021 Teams.pdf" in told,
          "linked again, a link is not doubled, and the agent is told what is linked")

    (tmp / "outside.pdf").write_bytes(b"%PDF-1.4 not the vault's")
    agent("chat", "--hash", h, "--message", "OUTSIDE", "--date", day, "--card", "k3f9q2")
    t = thread("^tk3f9q2")
    check(len(t["shelf"]["links"]) == 3 and len(t["turns"][-1].get("unoffered") or []) == 2,
          f"a path out of the vault is no link ({t['turns'][-1].get('unoffered')})")

    # Filed and linked by one answer: what the student asked today.
    (downloads / "Wuchty 2007.pdf").write_bytes(b"%PDF-1.4 the increasing dominance of teams")
    knowledge = vault / "agents" / "longhand" / "knowledge" / "projects"
    knowledge.mkdir(parents=True, exist_ok=True)
    (knowledge / "studio.md").write_text("# Studio\n\nTag: `#studio`\n")
    agent("chat", "--hash", h, "--message", "FILELINK file wuchty 2007 and annex it here", "--date", day, "--card", "k3f9q2")
    t = thread("^tk3f9q2")
    filed = [x["to"] for x in t["shelf"]["links"] if "Wuchty" in x["to"]]
    check(len(filed) == 1 and filed[0].startswith("projects/studio/docs/") and (vault / filed[0]).is_file()
          and not (downloads / "Wuchty 2007.pdf").exists(),
          f"a paper filed by an answer is linked by it, where it was filed ({filed}, {t['turns'][-1].get('unoffered')})")

    # Filed and linked by its full vault path in one answer too.
    (downloads / "Uzzi 2013.pdf").write_bytes(b"%PDF-1.4 atypical combinations")
    agent("chat", "--hash", h, "--message", "FILELINK_REL file uzzi 2013 and annex it here", "--date", day, "--card", "k3f9q2")
    t = thread("^tk3f9q2")
    filed_rel = [x["to"] for x in t["shelf"]["links"] if "Uzzi" in x["to"]]
    check(len(filed_rel) == 1 and filed_rel[0].startswith("projects/studio/docs/") and (vault / filed_rel[0]).is_file(),
          f"a paper filed by an answer is also linked when named by its full path ({filed_rel}, {t['turns'][-1].get('unoffered')})")

    # For the series: on every one of its tasks' shelves.
    agent("chat", "--hash", h, "--message", "SERIESLINK", "--date", day, "--card", "k3f9q2")
    t = thread("^tk3f9q2")
    check([x["shelf"] for x in t["shelf"]["links"] if x["scope"] == "series"] == ["agents/longhand/tasks/s-studio-reflective-research-diary"],
          f"a link for the series is on the series' shelf ({t['shelf']['links']})")

    # Off the card's shelf with the card's own command; nothing else is reached.
    gone = json.loads(agent("shelf", "unlink", "--rel", "agents/longhand/tasks/t-k3f9q2", "--to", "https://www.example.org/teams?x=1").stdout)
    t = thread("^tk3f9q2")
    check(gone["removed"] and "https://www.example.org/teams?x=1" not in [x["to"] for x in t["shelf"]["links"]],
          "a link comes off its shelf")
    r = agent("shelf", "unlink", "--rel", "Daily", "--to", "x", ok=False)
    check(r.returncode != 0 and "not a task's shelf" in r.stderr, f"a folder that is no shelf is refused ({r.stderr.strip()!r})")

    # Outside a card, nothing is linked.
    agent("chat", "--hash", hp, "--message", "LINKS", "--date", day)
    tp = thread("^tplot01")
    check(not (tasks / "t-plot01" / "links.json").exists()
          and any("only added in a task's card" in x for x in tp["turns"][-1].get("unoffered", [])),
          "a link asked for outside a card is not added, and the turn says so")

    # Hand-edited document: `shelf read` returns hand=True and n=0 so version N
    # stays distinct and restorable; `thread` keeps student refs and agent payload.
    (series / "Diary template.md").write_text("# Diary\n\nhand edit\n")
    hand_now = json.loads(agent("shelf", "read", "--rel", rel).stdout)
    hand_v3 = json.loads(agent("shelf", "read", "--rel", rel, "--version", "3").stdout)
    check(hand_now["hand"] and hand_now["n"] == 0 and "hand edit" in hand_now["text"]
          and hand_v3["hand"] and hand_v3["n"] == 3 and "hand edit" not in hand_v3["text"],
          f"a hand-edited document distinguishes now (n=0) from saved version N ({hand_now['n']}, {hand_v3['n']})")
    reverted = json.loads(agent("shelf", "restore", "--rel", rel, "--version", "3").stdout)
    check(not reverted["same"] and "hand edit" not in (series / "Diary template.md").read_text(),
          f"…and restoring version 3 reverts the hand edit while keeping it in history ({reverted})")
    agent("chat", "--hash", h, "--message", "check this note", "--date", day, "--card", "k3f9q2",
          "--refs", json.dumps([{"file": "projects/studio/Teams note.md"}]))
    t_refs = thread("^tk3f9q2")
    st_turn = next(x for x in reversed(t_refs["turns"]) if x["role"] == "student")
    ag_turn = t_refs["turns"][-1]
    check(any(r.get("file") == "projects/studio/Teams note.md" for r in st_turn.get("refs") or [])
          and bool(ag_turn.get("payload")),
          f"card thread keeps student @ refs and agent payload link ({st_turn.get('refs')}, {bool(ag_turn.get('payload'))})")


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="shelf-test-"))
    units(tmp / "units")
    runner(tmp / "runner")
    print(f"{failures} FAILED" if failures else "PASS")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
