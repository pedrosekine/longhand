#!/usr/bin/env python3
"""Screenshots of the page, for design reviews: the real page, drawn as it
draws, on a throwaway vault (the same one run.py builds).

It draws in a Hyprland of its own: a second, private Hyprland started inside
yours, with its one window turned off and a headless output to draw on. A
headless output is drawn on its own clock, so the shots come whatever your
session is doing — the Air at home with its lid shut, its panel off and the
session locked (a lock covers every output of the session it locks, a new
one too, and Qt's own grab waits for frames that never come). Nothing shows
in your session, your windows and rules are not touched, and the private
Hyprland is stopped when it is done.

Run: python3 tests/page/shots.py OUT                         every scene
     python3 tests/page/shots.py OUT --scene dashboard        one of: dashboard, note, prose, day, keys, settings, chat, project, acronyms, reach
     python3 tests/page/shots.py OUT --order date             the dashboard's order (ask, course, date)
     python3 tests/page/shots.py OUT --root DIR               draw another checkout (a variant study)
     python3 tests/page/shots.py OUT --env NAME=VALUE         an environment variable for the page
     python3 tests/page/shots.py OUT --size 800x700           the window's size (default 1100x850)
Writes OUT/<scene>-<n>.png, at scale 2. Needs a running Hyprland to start
the private one in (over SSH too: tests/desktop.py finds it).
"""
import argparse
import datetime as dt
import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
TITLE = "Page shots"
SIZE = (1100, 850)       # the window, in logical pixels
MODE = "2400x1800"       # the output: 1200x900 logical at scale 2, room for the window


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True, timeout=10).stdout


def window():
    return next((c for c in json.loads(hypr("clients", "-j") or "[]") if c["title"] == TITLE), None)


def load_run(root: pathlib.Path):
    sys.argv = ["run.py"]
    spec = importlib.util.spec_from_file_location("pagerun", root / "tests" / "page" / "run.py")
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def page(m, order):
    """run.py's Page, retitled for the shots window, the dashboard in `order`
    and the pointer left where it is (it would follow the selection, and a
    hint would open under it)."""
    real = m.subprocess.Popen

    class Popen(real):
        def __init__(self, args, **kw):
            if args and args[0] == "quickshell" and "ipc" not in args:
                shell = pathlib.Path(args[2])
                qml = shell / "shell.qml"
                qml.write_text(qml.read_text().replace('windowTitle: "Page scratch"', f'windowTitle: "{TITLE}"'))
                tmp = shell.parent
                (tmp / "state" / "longhand" / "page.json").write_text(json.dumps({"dashOrder": order}))
                (tmp / "config" / "longhand" / "settings.json").write_text(json.dumps({"pointer": "off"}))
            super().__init__(args, **kw)

    m.subprocess.Popen = Popen
    try:
        return m.Page()
    finally:
        m.subprocess.Popen = real


def fixture(m, p):
    """Three boxes — one the agent answered (unread), one talked about and
    read, one never — and a question the agent asks about the first."""
    d0 = dt.date.today()
    d1 = d0 + dt.timedelta(days=1)
    lines = [f"- [ ] Revise Themenvorschlag based on Bernd's feedback and send the updated version #thesis ⏳ {d0} 📅 {d0}",
             f"- [ ] Reflective research diary 2 #studio 📅 {d0}",
             f"- [ ] read ch. 4-5 and take notes on the reforms #history 📅 {d1}"]
    h0 = m.blocks.split(lines[0])[0]["hash"]
    h1 = m.blocks.split(lines[1])[0]["hash"]
    (p.vault / "agents" / "longhand" / "daily").mkdir(parents=True, exist_ok=True)
    (p.vault / "agents" / "longhand" / "daily" / f"{m.TODAY}.json").write_text(json.dumps({"blocks": {
        h0: {"state": "reply", "reply": "It first appears in your 10 November note; 13 November is its due date.",
             "read": False, "head": lines[0],
             "chat": [{"role": "student", "text": "when did I write this?"},
                      {"role": "agent", "text": "It first appears in your 10 November note; 13 November is its due date."}]},
        h1: {"state": "reply", "reply": "The template is in the course folder.", "read": True, "head": lines[1],
             "chat": [{"role": "agent", "text": "The template is in the course folder."},
                      {"role": "student", "text": "which questions does this one ask?"}]}}}))
    # The agent's key for a box: its project, a tab, its words (agent/lifespan.py).
    key = "thesis\t- Revise Themenvorschlag based on Bernd's feedback and send the updated version #thesis"
    (p.state / "longhand" / "proposals.json").write_text(json.dumps({"items": [
        {"kind": "question", "id": 1, "key": key, "status": "open", "at": f"{d0}T09:00:00",
         "question": "Does the draft clinic require a half-page submission or a longer one?",
         "recommended": "A half-page building block using the current thesis draft, not a new text."}]}))
    (p.daily / f"{m.TODAY}.md").write_text(m.header(m.TODAY) + "Plans for the day.\n\n" + "\n\n".join(lines) + "\n")
    # Written yesterday for today: the band above today's note counts it.
    (p.daily / f"{m.YDAY}.md").write_text(m.header(m.YDAY) + f"- [ ] Print the A0 poster #studio 📅 {d0} 16:00\n"
                                          f"- [x] Book the plotter #studio ⏳ {d0} ✅ {d0}\n")


def card_fixture(m, p):
    """The usual three boxes, and one written yesterday with lines under
    it: notes, a step done and one open (a task's card shows them)."""
    fixture(m, p)
    d0 = dt.date.today()
    d1 = d0 + dt.timedelta(days=1)
    with (p.daily / f"{m.YDAY}.md").open("a") as f:
        f.write("\n# Thesis #thesis\n## Themenvorschlag\n"
                f"- [ ] Finish the Themenvorschlag and send it to Bernd [est:: 2h] ⏫ ⏳ {d0} 📅 {d1}\n"
                "  - Section 2 waits on the cohort size from Bernd\n"
                "  - send as PDF, cc Martin\n"
                "  - [x] Sections 1 and 3\n"
                "  - [ ] Section 2, once the cohort size is in\n")
        f.write("\n# Design Studio #studio\n- [x] Reflective Research Diary 2\n- [x] Reflective Research Diary 3\n"
                f"- [ ] Reflective Research Diary 4 📅 {d0 - dt.timedelta(days=1)}\n")


def calm_fixture(m, p):
    """The dashboard as it was on 2026-11-18 (the UX evaluation, F4 and F5),
    for the before and after of making it calmer: a deadline due today with
    its do-date the same day; one closed today that was due three days ago;
    three ticked under one box that share its chat, whose last word names a
    deadline by its number; one next week with a do-date tomorrow."""
    d0 = dt.date.today()
    day = lambda n: (d0 + dt.timedelta(days=n)).isoformat()
    admin = ("- [ ] Thesis admin #thesis\n"
             f"  - [x] Setup Overleaf integrated with my thesis work 📅 {day(-1)} ✅ {d0} ^d64\n"
             f"  - [x] Elisabeth Gsottbauer: ask whether REC is needed 📅 {day(-1)} ✅ {d0} ^d65\n"
             f"  - [x] Get in touch with Peter Balazs to ask the audio questions 📅 {day(-1)} ✅ {d0} ^d66")
    finish = f"- [ ] Finish the Themenvorschlag #thesis ⏳ {d0} 📅 {d0} ^d61"
    lines = [finish, f"- [x] Plan kitchen 📅 {day(-3)} ✅ {d0} ^d62", admin,
             f"- [ ] AI literacy #respro ⏳ {day(1)} 📅 {day(9)} ^d32",
             f"- [ ] Reflective Research Diary 3 #studio 📅 {day(2)} ^d57"]
    text = m.header(m.TODAY) + "Plans for the day.\n\n" + "\n\n".join(lines) + "\n"
    (p.daily / f"{m.TODAY}.md").write_text(text)
    hashes = {b["text"].split("\n")[0]: b["hash"] for b in m.blocks.split(text)}
    h_admin = next(h for k, h in hashes.items() if k.startswith("- [ ] Thesis admin"))
    h_finish = next(h for k, h in hashes.items() if k.startswith("- [ ] Finish the Themenvorschlag"))
    said = ("The card adds a REC follow-up for Monday, 23 November. I can't mark #66 done with the actions "
            "available here; it still shows open in the deadline list.")
    (p.vault / "agents" / "longhand" / "daily").mkdir(parents=True, exist_ok=True)
    (p.vault / "agents" / "longhand" / "daily" / f"{m.TODAY}.json").write_text(json.dumps({"blocks": {
        h_admin: {"state": "reply", "reply": "", "read": True, "head": admin.split("\n")[0],
                  "chat": [{"role": "student", "text": "done with these three", "at": f"{d0}T09:00:00"},
                           {"role": "agent", "text": said, "at": f"{d0}T09:00:05"}]},
        h_finish: {"state": "reply", "reply": "", "read": True, "head": finish,
                   "chat": [{"role": "student", "text": "change for today", "at": f"{d0}T09:10:00"},
                            {"role": "agent", "text": "Proposing to move #61's deadline to today.", "at": f"{d0}T09:10:05"}]}}}))
    p.store.parent.mkdir(parents=True, exist_ok=True)
    p.store.touch()
    r = p.check()                            # the deadlines, from their ^dN, as the popup's check makes them
    assert r.returncode == 0, r.stderr


def project_fixture(m, p):
    """A thesis as Longhand sees one: its knowledge file, its folder with a
    bibliography and papers (one read over two days, with questions; the
    rest not begun), its proposal, and three days of sections."""
    import importlib.util as iu
    spec = iu.spec_from_file_location("tread", HERE.parent / "test_read.py")
    tr = iu.module_from_spec(spec)
    spec.loader.exec_module(tr)
    know = p.vault / "agents" / "longhand" / "knowledge" / "projects"
    know.mkdir(parents=True, exist_ok=True)
    (know / "thesis.md").write_text("# Master Thesis\n\n- Tag: `#thesis`\n")
    lit = p.vault / "projects" / "thesis_itu" / "literature" / "pdf"
    lit.mkdir(parents=True)
    papers = {
        "moser2026identifying": ("Moser, Martin and Graf, David and Resch, Bernd", "2026",
                                 "Identifying environmental stress factors in urban cycling using multimodal human sensing"),
        "zeile2016urban": ("Zeile, Peter and Resch, Bernd and Loidl, Martin", "2016", "Urban Emotions and Cycling Experience"),
        "kyriakou2019spatial": ("Kyriakou, Kalliopi and Resch, Bernd", "2019", "Spatial Analysis of Moments of Stress Derived from Wearable Sensor Data"),
        "fox2011procedures": ("Fox, Mark and Ericsson, Anders and Best, Ryan", "2011", "Do procedures for verbal reporting of thinking have to be reactive?"),
        "haug2023identifying": ("Haug, Nina and Schmidt, Tom and Resch, Bernd", "2023", "Identifying urban stress and bicycle infrastructure relationships"),
        "resch2020interdisciplinary": ("Resch, Bernd and Puetz, Inga and Bluemke, Matthias", "2020", "An Interdisciplinary Mixed-Methods Approach to Analyzing Urban Spaces"),
    }
    bib = []
    for key, (authors, year, title) in papers.items():
        tr.pdf(lit / f"{key}.pdf", [["Negative exposures within multifaceted urban settings", "can discourage active mobility usage.",
                                     "We apply Getis-Ord Gi* hot spot analysis", "to the stress moments of each rider."],
                                    ["Subjective experience gives an objective assessment", "when many riders agree on a place.", "End."]])
        bib.append(f"@article{{{key},\n  author = {{{authors}}},\n  title = {{{title}}},\n  year = {{{year}}},\n}}\n")
    (p.vault / "projects" / "thesis_itu" / "proposal").mkdir()
    (p.vault / "projects" / "thesis_itu" / "proposal" / "references.bib").write_text("\n".join(bib))
    tr.pdf(p.vault / "projects" / "thesis_itu" / "proposal" / "proposal.pdf", [["Proposal"]])
    d0 = dt.date.today()
    day = lambda n: (d0 - dt.timedelta(days=n)).isoformat()
    paper = "projects/thesis_itu/literature/pdf/moser2026identifying.pdf"
    read = [str(m.ROOT / "cli" / "longhand-read")]
    for page_, text, kind, n in [(1, "Negative exposures within multifaceted urban settings", "h", 1),
                                 (1, "Getis-Ord Gi* hot spot analysis", "q", 1),
                                 (2, "Subjective experience gives an objective assessment", "q", 1),
                                 (1, "can discourage active mobility usage", "h", 0)]:
        subprocess.run(read + ["mark", "--pdf", paper, "--page", str(page_), "--text", text, "--kind", kind, "--day", day(n),
                               "--tag", "thesis"], env=p.env, check=True, capture_output=True)
    stem = lambda n: (d0 - dt.timedelta(days=n)).strftime("%Y.%m.%d")
    (p.daily / f"{stem(2)}.md").write_text(m.header(stem(2)) + f"- [ ] Finish the Themenvorschlag #thesis 📅 {d0}\n")
    (p.daily / f"{stem(6)}.md").write_text(m.header(stem(6)) + "- [x] Revise Themenvorschlag based on Bernd's feedback #thesis\n")
    (p.daily / f"{stem(11)}.md").write_text(m.header(stem(11)) + "# Bernd Meeting #thesis\n\nTalk out loud can go more natural.\n\n- 30 as a cohort of riders\n")


def grab(path):
    # The private Hyprland's own notice (it was started without
    # start-hyprland, as a throwaway one is) sits on top of the window.
    hypr("dismissnotify")
    time.sleep(0.2)
    w = window()
    (x, y), (wd, ht) = w["at"], w["size"]
    subprocess.run(["grim", "-g", f"{x},{y} {wd}x{ht}", str(path)], timeout=15, check=True)


PROSE = """# Research methods, week 7 #respro

Observational studies trade control for realism. Today's session compared field observation with lab tasks, and the point that stuck was that neither is more valid on its own: validity depends on the claim you want to make, and a lab result about reaction time says little about how people cross a real junction at rush hour.

The example was the cycling stress paper: wristbands measured skin conductance along an 8.1 km route, and every moment of stress was placed on the map by its GPS time. The data are rich, but the route was fixed, so the riders never chose where to go.

## What to check in any study

- Who chose the setting, and could the result depend on it?
- What was measured directly, and what was inferred from it?
- How many people took part, and were they alike in ways that matter here?

> A measure is only as good as the decision it supports.

## To do

- [ ] Reread section 3.2 of Moser et al. and note how the 20 m buffer was chosen #thesis
- [ ] Draft two paragraphs on validity for the methods chapter, one about the route and one about the sensors
- [x] Send Bernd the reading list
"""


def scenes(m, p, out, which):
    shots = []

    def shot(name):
        time.sleep(0.6)
        path = out / f"{name}.png"
        grab(path)
        shots.append(path)
        # Anything drawn under a scroll bar's line, said beside the shot
        # (2026-12-02): a checkout older than the check has none to say.
        try:
            over = json.loads(p.call("barOverlaps")).get("over", [])
        except (ValueError, RuntimeError, AttributeError):
            over = []
        for o in over:
            print(f"     {name}: under a scroll bar: {o}", flush=True)

    if which in ("all", "dashboard"):
        p.call("dash")
        p.wait(lambda: sum(r.get("kind") == "task" for r in json.loads(p.call("dashRows"))) >= 3, 8)
        time.sleep(1)
        rows = json.loads(p.call("dashRows"))
        acts = [i for i, r in enumerate(rows) if r.get("kind") in ("task", "deadline", "question", "proposal")]
        for n, i in enumerate(acts):
            p.call("dashFocus", i)
            shot(f"dashboard-{n}")
        p.call("dash")
    if which in ("all", "chat"):
        p.call("dash")
        p.wait(lambda: any(r.get("kind") == "task" for r in json.loads(p.call("dashRows"))), 8)
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next(i for i, r in enumerate(rows) if r.get("kind") == "task"))
        p.call("dashKey", 0x43, 0)          # C: its chat, beside
        shot("chat-0")
        p.call("closePanes")
        p.call("dash")
    if which == "card":
        # A task's card (docs/explorations/task-card): on the week and on
        # the board, its fields walked, a day being typed, its chat.
        p.call("dash")
        p.wait(lambda: sum(r.get("kind") in ("task", "deadline") for r in json.loads(p.call("dashRows"))) >= 3, 8)
        time.sleep(1)
        def row(words):
            return next(i for i, r in enumerate(json.loads(p.call("dashRows"))) if words in (r.get("text") or ""))
        p.call("dashFocus", row("Finish the Themenvorschlag"))
        p.call("dashKey", 0x01000004, 0)        # Enter: its card, the keys on its fields
        p.wait(lambda: json.loads(p.call("card"))["open"], 5)
        time.sleep(1)
        shot("card-0")
        p.call("cardKey", 0x54, 0)              # T: the day's field
        time.sleep(0.4)
        p.call("cardFieldText", "friday")
        shot("card-1")
        p.call("cardFieldText", "")
        p.call("cardType", "")
        p.call("cardKey", 0x4e, 0)              # N: a line under it
        time.sleep(0.4)
        p.call("cardFieldText", "asked Bernd again after the seminar")
        shot("card-3")
        p.call("cardFieldText", "")
        p.call("cardType", "")
        # Its shelf: a link under it, a document of two versions, read in the card.
        import re
        sys.path.insert(0, str(HERE.parent.parent / "agent"))
        import shelf as shelflib
        ynote = p.daily / f"{m.YDAY}.md"
        p.wait(lambda: re.search(r"Bernd .*\^t([a-z0-9]{6})", ynote.read_text()), 5)
        tid = re.search(r"Bernd .*\^t([a-z0-9]{6})", ynote.read_text()).group(1)
        folder = p.vault / "agents" / "longhand" / "tasks" / f"t-{tid}"
        shelflib.write(folder, "Outline for Bernd", "# Themenvorschlag\n\n## 1 Motivation\n\nWhy this topic, in three sentences.\n\n## 2 Cohort\n\nWaits on the cohort size.\n",
                       "agent", "draft an outline from my notes", dt.datetime.now().isoformat(timespec="seconds"))
        shelflib.write(folder, "Outline for Bernd", "# Themenvorschlag\n\n## 1 Motivation\n\nWhy this topic, in three sentences.\n\n## 2 Cohort\n\nWaits on the cohort size.\n\n## 3 Methods\n\n- interviews\n- a survey\n",
                       "agent", "add a methods section", dt.datetime.now().isoformat(timespec="seconds"))
        p.call("cardKey", 0x4c, 0)              # L: a link
        p.call("cardType", "https://www.example.org/themenvorschlag-guide")
        p.wait(lambda: any(r.startswith("doc: ") for r in json.loads(p.call("cardShelf"))["rows"]), 8)
        held = json.loads(p.call("cardShelf"))
        at = held["fields"] + [r for r in held["rows"] if not r.startswith("# ")].index("doc: Outline for Bernd")
        for _ in range(at - json.loads(p.call("card"))["field"]):
            p.call("cardKey", 0x01000015, 0)
        shot("card-4")
        print("enter:", p.call("cardKey", 0x01000004, 0), json.loads(p.call("card"))["field"], at, p.call("checkState"))
        p.wait(lambda: json.loads(p.call("cardShelf"))["doc"], 6)
        print("doc:", str(json.loads(p.call("cardShelf"))["doc"])[:120], p.call("checkState"))
        shot("card-5")
        p.call("cardKey", 0x01000012, 0)        # ←: the version before
        time.sleep(0.8)
        shot("card-6")
        p.call("cardKey", 0x01000000, 0)
        p.call("talkKey", 0x01000000, 0)
        # A series' template (the student's own, 2026-12-02): on every
        # diary's card, read as a file, words selected in it.
        TEMPLATE = ("Name: Ada Example  \nDate: \n\nAim for 300 words. Replace the prompts with your own reflections.\n\n"
                    "## What has happened\n\nSince the last entry, what did I spend time on? What data, literature, or concepts did I work with, and what came out of it?\n\n"
                    "## What I have learned\n\nWhat did I learn from the work, reading, or conversations with peers? What changed in how I think about the project or what I can do?\n\n"
                    "## What I need to focus on until the next supervision\n\n1. [Small, concrete goal]\n2. [Small, concrete goal]\n3. [Optional third goal]\n\n"
                    "Adapted from `human/Studies/Project Humans in Context/Research Diary - Template.md` lines 4–15.\n")
        shelflib.write(shelflib.series_folder(p.vault / "agents" / "longhand", "studio", "Reflective Research Diary 4"), "Reflective Research Diary Template",
                       TEMPLATE, "agent", "can you attach a template to the task card so I don't have to keep on asking you every time?",
                       dt.datetime.now().isoformat(timespec="seconds"))
        p.call("dashFocus", row("Reflective Research Diary 4"))
        p.call("dashKey", 0x01000004, 0)
        p.wait(lambda: json.loads(p.call("card"))["open"] and any(r.startswith("doc: ") for r in json.loads(p.call("cardShelf"))["rows"]), 8)
        time.sleep(0.6)
        held = json.loads(p.call("cardShelf"))
        at = held["fields"] + [r for r in held["rows"] if not r.startswith("# ")].index("doc: Reflective Research Diary Template")
        for _ in range(at - json.loads(p.call("card"))["field"]):
            p.call("cardKey", 0x01000015, 0)
        shot("card-7")
        p.call("cardKey", 0x01000004, 0)
        p.wait(lambda: json.loads(p.call("cardShelf"))["doc"], 6)
        time.sleep(0.6)
        shot("card-8")
        p.call("cardDocSelect", TEMPLATE.index("## What has happened"), TEMPLATE.index("## What I have learned") - 2)
        time.sleep(0.5)
        shot("card-9")
        p.call("cardKey", 0x01000000, 0)
        p.call("talkKey", 0x01000000, 0)
        p.call("setOrder", "board")
        time.sleep(0.6)
        p.call("dashFocus", row("Revise Themenvorschlag"))
        p.call("dashKey", 0x43, 0)              # C: its card, the keys in its chat
        p.wait(lambda: json.loads(p.call("card"))["open"], 5)
        time.sleep(1.2)
        shot("card-2")
        p.call("talkKey", 0x01000000, 0)
        p.call("setOrder", "week")
        p.call("dash")
    if which == "bulk":
        # 2026-12-02: boxes with no day, asked for today from the day's chat;
        # on the board beside it, what each card would do before it does.
        party = ["Cantine - Pedro", "When is the staff party happening?", "Invite Jägermeister Lady again - Greta",
                 "Voluntary secret santa (10 euros max) - Ninar", "Alcoholic and non-alcoholic punch - Artan",
                 "Beer - Artan", "Karaoke (preferably Christmas Songs) - Yuliia", "Beerpong table - Yoshua"]
        (p.daily / f"{m.TODAY}.md").write_text(m.header(m.TODAY) + "# Christmas Party #oeh\n"
                                                + "".join(f"- [ ] {t}\n" for t in party))
        p.open_fresh()
        p.wait(lambda: party[-1] in p.call("text"), 8)
        if p.call("dayShown") != "true":
            p.call("agentDoor")
        p.wait(lambda: p.call("dayShown") == "true", 8)
        (p.stub / "day-reply.json").write_text(json.dumps([
            {"kind": "do-date", "key_of": t, "date": m.TODAY_ISO, "why": "ÖH afternoon, as you asked"} for t in party]))
        p.call("dayType", "PROPOSE the ÖH tasks for today")
        p.call("dayKey", 0x01000004, 0)
        p.wait(lambda: len(json.loads(p.call("dayOpenCardKinds"))) == len(party), 15)
        (p.stub / "day-reply.json").unlink()
        p.call("dash")
        p.call("setOrder", "board")
        p.call("dayFieldFocus")
        for _ in range(len(party) - 5):
            p.call("dayKey", 0x01000013, 0)     # ↑ onto the cards, up to Beer
        time.sleep(1)
        shot("bulk-0")
        p.call("dayKey", 0x55, 0)               # U: what has no day, beside
        shot("bulk-1")
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next(i for i, r in enumerate(rows) if r.get("text") == party[1]))
        p.call("dashKey", 0x01000015, 0)        # ↓ onto its line
        shot("bulk-3")
        p.call("dayFieldFocus")
        p.call("dayKey", 0x01000004, 0)         # Enter: accept
        shot("bulk-2")
        p.call("dayKey", 0x55, 0)
        p.call("setOrder", "week")
        p.call("dash")
    if which == "folds":
        # The panes' doors and Unplanned's fold (2026-12-02, the folds
        # study, C′): the note with no pane, the chat, both; the board with
        # Unplanned open, folded, and beside the chat; the week.
        d = lambda n: (dt.date.today() + dt.timedelta(days=n)).isoformat()
        (p.daily / f"{m.TODAY}.md").write_text(m.header(m.TODAY) + "# Thesis #thesis\n\nBernd wants the cohort size before Friday.\n"
            "The interviews read as one lab, which is a limit worth naming.\n\n" + "".join(f"- [ ] {t}\n" for t in [
                f"Initial paper #intsem 📅 {d(-1)}", f"Cost plan #oeh ⏳ {d(0)}", f"Cantine for the party #oeh ⏳ {d(0)}",
                f"Critical Review #respro 📅 {d(2)}", f"individual reviews #intsem 📅 {d(5)}",
                "Book the plotter #studio", "Draft the intro #thesis", "Ask Bernd about the cohort #thesis",
                f"Experiment Design - Group Task 1 #hfpi 📅 {d(7)}", f"Reflective Research Diary 6 #studio 📅 {d(9)}"]))
        p.open_fresh()
        p.wait(lambda: "Reflective Research Diary 6" in p.call("text"), 8)
        p.call("cursorLine", 2)
        p.wait(lambda: p.call("status") == "", 12)
        shot("folds-0")
        p.call("agentDoor")
        p.wait(lambda: p.call("dayShown") == "true", 8)
        shot("folds-1")
        p.call("sidebar")
        time.sleep(0.6)
        shot("folds-2")
        p.call("closePanes")
        p.call("dash")
        p.call("setOrder", "board")
        p.wait(lambda: sum(r.get("kind") == "task" for r in json.loads(p.call("dashRows"))) >= 8, 8)
        time.sleep(1)
        today = lambda: p.call("dashFocus", next(i for i, r in enumerate(json.loads(p.call("dashRows"))) if r.get("text") == "Cost plan"))  # noqa: E731
        print("board opened on:", p.call("focusedDashRow"), "first day shown:", json.loads(p.call("weekCols"))["first"], flush=True)
        shot("folds-3")
        p.call("toggleRail")
        shot("folds-4")
        p.call("toggleRail")
        p.call("agentDoor")
        p.wait(lambda: p.call("dayShown") == "true", 8)
        today()
        time.sleep(0.6)
        shot("folds-5")
        p.call("closePanes")
        p.call("dash")
        p.call("setOrder", "week")
        time.sleep(0.8)
        shot("folds-6")
        p.call("dash")
    if which == "split":
        # The split's mode and word beside the agent's door (2026-12-02),
        # and the other split's edge previewed while it is pointed at; at
        # rest and pointed at, in both splits. Run it at several --size.
        (p.daily / f"{m.TODAY}.md").write_text(m.header(m.TODAY) + "# Thesis #thesis\n\nBernd wants the cohort size before Friday.\n"
            "The interviews read as one lab, which is a limit worth naming.\n\n- [ ] Draft the intro #thesis\n- [ ] Ask Bernd about the cohort #thesis\n")
        p.open_fresh()
        p.wait(lambda: "Ask Bernd about the cohort" in p.call("text"), 8)
        p.call("cursorLine", 2)
        p.wait(lambda: p.call("status") == "", 12)
        p.call("agentDoor")
        p.wait(lambda: p.call("dayShown") == "true", 8)
        p.call("dayType", "Is twelve people enough to say anything about the cohort?")
        time.sleep(0.8)
        print(p.call("paneSize"), flush=True)
        shot("split-0")
        p.call("splitPeek", "true")
        shot("split-1")
        p.call("splitPeek", "false")
        p.call("paneFlip")
        time.sleep(1)
        print(p.call("paneSize"), flush=True)
        shot("split-2")
        p.call("splitPeek", "true")
        shot("split-3")
        p.call("splitPeek", "false")
        p.call("paneFlip")
        p.call("closePanes")
    if which in ("all", "note"):
        p.open_fresh()
        p.call("cursorLine", 2)
        shot("note-0")
    if which in ("all", "prose"):
        # A class note with prose in it, for judging the note's own type:
        # paragraphs long enough to wrap, a list, a quote, tasks.
        (p.daily / f"{m.TODAY}.md").write_text(m.header(m.TODAY) + PROSE)
        p.open_fresh()
        p.call("cursorLine", 1)
        shot("prose-0")
    if which in ("all", "day"):
        p.open_fresh()
        p.wait(lambda: len(json.loads(p.call("dayTasks"))["titles"]) >= 4, 8)
        shot("day-0")
        p.call("keyPage", 0x54, 0x04000000 | 0x02000000)   # Ctrl+Shift+T: the list
        shot("day-1")
        p.call("keyPage", 0x54, 0x04000000 | 0x02000000)
    if which in ("all", "project"):
        project_fixture(m, p)
        p.open_fresh()
        p.call("sidebar")
        p.wait(lambda: any(x.startswith("thesis|") for x in json.loads(p.call("projects"))), 10)
        i = next(n for n, x in enumerate(json.loads(p.call("projects"))) if x.startswith("thesis|"))
        p.call("openProject", i)
        p.wait(lambda: any(r.startswith("read|") for r in json.loads(p.call("projectRows"))["rows"]), 10)
        time.sleep(0.8)
        shot("project-0")
        p.call("projectPick", "page:week")
        shot("project-0b")
        rows = json.loads(p.call("projectRows"))["rows"]
        p.call("projectPick", next(r.split("|", 1)[1] for r in rows if r.startswith("question|")))
        shot("project-1")
        p.call("projectPick", "fold:earlier")
        p.call("projectOpenRow")
        shot("project-2")
        p.call("projectPick", "fold:earlier")
        p.call("projectOpenRow")
        p.call("projectPick", "fold:shelf")
        p.call("projectOpenRow")
        p.call("projectPick", "fold:files")
        p.call("projectOpenRow")
        shot("project-2b")
        rows = json.loads(p.call("projectRows"))["rows"]
        p.call("projectPick", next(r.split("|", 1)[1] for r in rows if r.startswith("question|")))
        p.call("projectOpenRow")
        time.sleep(2.5)
        shot("project-3")
    if which in ("all", "acronyms"):
        # Acronyms in a paper (plan.md item 18): one hovered, then the list.
        sys.path.insert(0, str(HERE.parent))
        from test_read import pdf as lined_pdf
        lined_pdf(p.vault / "Papers" / "Stress on bikes.pdf", [[
            "Cyclists wore a wristband that read their heart rate",
            "variability (HRV) and electrodermal activity (EDA) while",
            "riding through the city, and a GPS logger kept the route.",
            "Moments of stress (MOS) were found where the EDA rose and",
            "the HRV fell together. A large language model (LLM) wrote",
            "nothing here. Each MOS was placed on the route by its GPS",
            "time, and the HRV around it was compared with the HRV of",
            "the same rider on a quiet street."]])
        p.call("openFile", "Papers/Stress on bikes.pdf", "false")
        ac = lambda: json.loads(p.call("pdfAcronyms"))
        p.wait(lambda: len(ac()["list"]) >= 4, 10)
        spot = [x for x in ac()["spots"][0] if x["a"] == "MOS"][-1]["r"]
        p.call("pdfHover", "0", str(spot[0] + spot[2] / 2), str(spot[1] + spot[3] / 2))
        p.wait(lambda: ac()["tip"], 5)
        shot("acronyms-0")
        spot = [x for x in ac()["spots"][0] if x["a"] == "GPS"][-1]["r"]
        p.call("pdfHover", "0", "400", "500")
        p.wait(lambda: not ac()["tip"], 5)
        p.call("pdfHover", "0", str(spot[0] + spot[2] / 2), str(spot[1] + spot[3] / 2))
        p.wait(lambda: ac()["tip"], 5)
        shot("acronyms-1")
        p.call("pdfHover", "0", "400", "500")
        p.call("pdfKey", 0x41, 0)           # a: the list
        p.wait(lambda: ac()["listing"], 5)
        shot("acronyms-2")
        p.call("pdfKey", 0x01000000, 0)
    if which in ("all", "answers"):
        # A question hovered shows its answer; Enter opens the chat at it.
        import hashlib
        if which == "answers":
            scenes(m, p, out, "acronyms")
        rel = "Papers/Stress on bikes.pdf"
        mk = lambda: json.loads(p.call("pdfMarks"))
        p.call("openFile", rel, "false")
        p.wait(lambda: json.loads(p.call("pdf"))["settled"], 10)
        p.call("pdfMarkText", "0", "Moments of stress (MOS) were found where the EDA rose", "q")
        if not p.wait(lambda: len(mk()["read"]["marks"]) >= 1, 10):
            raise SystemExit(f"no mark made: {mk()['error']!r}")
        qid = mk()["read"]["marks"][0]["id"]
        talk = p.vault / "agents" / "longhand" / "notes" / (hashlib.md5(rel.encode()).hexdigest()[:16] + ".json")
        talk.parent.mkdir(parents=True, exist_ok=True)
        talk.write_text(json.dumps({"path": rel, "session": "", "seen": "", "turns": [
            {"role": "student", "text": "how do they decide a moment of stress?", "marks": [qid], "at": "2026-11-16T10:00:00"},
            {"role": "agent", "at": "2026-11-16T10:00:09", "text":
             "A moment of stress is a stretch where skin conductance rises while heart rate variability falls, both "
             "within a few seconds. The paper says “Moments of stress (MOS) were found where the EDA rose” (p. 1): "
             "the rule needs both signals, so a rise in EDA alone, from heat or effort, does not count. Each one is "
             "then placed on the route by its GPS time."},
            {"role": "student", "text": "and how long is a moment?", "at": "2026-11-16T10:02:00"},
            {"role": "agent", "text": "A few seconds; the paper does not fix a length.", "at": "2026-11-16T10:02:07"}]}))
        p.call("pdfKey", 0x01000000, 0)
        p.wait(lambda: not json.loads(p.call("pdf"))["shown"], 5)
        p.call("openFile", rel, "false")
        p.wait(lambda: mk()["read"]["marks"] and mk()["read"]["marks"][0]["boxes"], 10)
        time.sleep(1)
        r = mk()["read"]["marks"][0]["boxes"][0]["rects"][0]
        p.call("pdfHover", "0", "400", "500")
        time.sleep(0.4)
        p.call("pdfHover", "0", str(r[0] + 40), str(r[1] + r[3] / 2))
        p.wait(lambda: json.loads(p.call("pdfAcronyms"))["tip"], 5)
        shot("answers-0")
        p.call("pdfKey", 0x01000004, 0)     # Enter: the chat at it
        time.sleep(0.8)
        shot("answers-1")
    if which == "width":
        # The agent's pane sized by hand (docs/explorations/chat-width):
        # discussing (Alt+Z), a nudge, a drag past the paper's least.
        scenes(m, p, out, "answers")
        p.call("paneUnfold")
        print(p.call("paneSize"))
        p.call("paneFlip")
        time.sleep(1.2)
        print(p.call("paneSize"))
        shot("width-0")
        p.call("paneNudge", "-100")
        time.sleep(1)
        shot("width-1")
        p.call("paneDrag", "200")
        p.call("dayType", "is not necessarily what I want. It is about making valid claims. There is potentially a big "
               "difference on urban stress for both groups. But we were just reading a paper that suggested the opposite, "
               "isn't that right? Experienced cyclists rode faster and got more stressed than casual ones")
        time.sleep(1.2)
        print(p.call("paneSize"))
        shot("width-2")
        p.call("paneFlip")
        time.sleep(1)
        print(p.call("paneSize"))
        shot("width-3")
    if which in ("all", "reach"):
        # Reaching a project (plan.md item 19): `#th` typed in the sidebar,
        # Hold Ctrl's Alt+digit on each project, the switcher.
        know = p.vault / "agents" / "longhand" / "knowledge" / "projects"
        know.mkdir(parents=True, exist_ok=True)
        for tag, name in [("respro", "Research Proficiency"), ("hfpi", "Human Factors & Psychology"), ("studio", "Design Studio"),
                          ("dtm", "Design Theory & Methods"), ("coach", "Coaching"), ("thesis", "Master Thesis"),
                          ("intsem", "Interdisciplinary Seminar"), ("stats", "Applied Statistics"), ("ethics", "Design Ethics"),
                          ("lab", "Prototyping Lab"), ("writing", "Academic Writing"), ("ux", "UX Research Methods")]:
            if not (know / f"{tag}.md").exists():
                (know / f"{tag}.md").write_text(f"# {name}\n\n- Tag: `#{tag}`\n")
        p.call("closePanes")
        p.call("keysToSidebar")
        p.wait(lambda: len(json.loads(p.call("projects"))) >= 6, 10)
        p.call("sideType", "#th")
        shot("reach-0")
        p.call("sideKey", 0x01000000, 0)
        p.call("ctrlHold", "true")
        shot("reach-1")
        p.call("ctrlHold", "false")
        # More projects than the sidebar's height: the list scrolls under
        # the pinned hint, never under the foot, and End follows the keys.
        p.call("sideKey", 0x01000011, 0)     # End
        shot("reach-3")
        p.call("closePanes")
        p.call("pageKey", 0x4f, 0x04000000)  # Ctrl+O
        p.call("switcherType", "de")
        shot("reach-2")
        p.call("switcherKey", 0x01000000, 0)
    if which == "checkin":
        # How Longhand feels, once a week (2026-11-18): two weeks already
        # answered, this one due — the dashboard's quiet line, then the
        # check-in half answered.
        logs = p.vault / "agents" / "longhand" / "checkins"
        logs.mkdir(parents=True, exist_ok=True)
        d0 = dt.date.today()
        wk = lambda n: "%d-W%02d" % (d0 - dt.timedelta(weeks=n)).isocalendar()[:2]  # noqa: E731
        (logs / "air.jsonl").write_text(
            json.dumps({"week": wk(2), "at": "", "host": "air", "skipped": False, "answers": [5, 4, 4, 5, 4, 5, 6, 5]}) + "\n"
            + json.dumps({"week": wk(1), "at": "", "host": "air", "skipped": False, "answers": [5, 5, 4, 4, 5, 5, 6, 6]}) + "\n")
        p.call("dash")
        p.wait(lambda: json.loads(p.call("checkin"))["due"], 8)
        time.sleep(1)
        shot("checkin-0")
        p.call("dashKey", 0x46, 0)          # F
        time.sleep(0.8)
        for k in "665":
            p.call("checkinKey", ord(k))
        time.sleep(0.5)
        shot("checkin-1")
        p.call("checkinKey", 0x01000000)    # Esc
        p.call("dash")
    if which == "stop":
        # Stopping the agent mid-answer (2026-11-18): a task's chat, beside
        # the dashboard, while it thinks; then Esc, the words back in the box.
        p.call("dash")
        p.wait(lambda: any(r.get("kind") == "task" for r in json.loads(p.call("dashRows"))), 8)
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next(i for i, r in enumerate(rows) if r.get("kind") == "task"))
        p.call("dashKey", 0x43, 0)          # C: its chat, beside
        time.sleep(0.8)
        p.call("talkSend", "can you give me the long version, with every step?")
        time.sleep(0.5)
        shot("stop-0")
        p.call("chatBoxKey", 0x01000000)    # Esc while it thinks
        time.sleep(0.3)
        shot("stop-1")
        p.call("closePanes")
        p.call("dash")
    if which == "one":
        # One conversation, slice 2 (2026-11-18): the chips above the box,
        # the pane's "everything" — the days before above today's, the
        # other chats folded to a line each — and a task's chat with what
        # was said about it elsewhere.
        sys.path.insert(0, str(m.ROOT / "agent"))
        import convo
        y = (dt.date.today() - dt.timedelta(days=1)).isoformat()
        paper, task = "paper:papers/moser2026.pdf", "task:thesis\t- Draft the methods section"
        names = {paper: "moser2026", task: "Draft the methods section", f"day:{y}": y}
        convo.Log(p.vault / "agents" / "longhand" / "conversation", "other").append([
            convo.turn("paper", paper, "student", "what is the sample?", f"{y}T10:00:00", [paper], names),
            convo.turn("paper", paper, "agent", "Twelve interviews, all in one lab.", f"{y}T10:00:09", [paper], names),
            convo.turn("margin", f"margin:{y}:aaaa1111", "student", "is one lab enough?", f"{y}T11:00:00", [task], names),
            convo.turn("margin", f"margin:{y}:aaaa1111", "agent", "Say it as a limit, and why it still answers your question.", f"{y}T11:00:07", [task], names),
            convo.turn("day", f"day:{y}", "student", "what is left this week?", f"{y}T18:00:00", [f"day:{y}"], names),
            convo.turn("day", f"day:{y}", "agent", "The methods section and the poster.", f"{y}T18:00:05", [f"day:{y}"], names)])
        CTRL = 0x04000000
        p.call("dash")
        p.wait(lambda: any(r.get("kind") == "task" for r in json.loads(p.call("dashRows"))), 8)
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next(i for i, r in enumerate(rows) if r.get("kind") == "task"))
        p.call("keyPage", 0x7c, CTRL)       # Ctrl+|: the pane, the selected task attached by itself
        p.wait(lambda: len(json.loads(p.call("dayChips"))) == 1, 6)
        # A new day starts blank (2026-11-21): today's rule at the top,
        # yesterday above it, out of sight.
        p.wait(lambda: json.loads(p.call("dayView")).get("top", -1) > 0, 8)
        time.sleep(0.8)
        shot("one-blank")
        p.call("dayType", "can this wait until Friday?")
        shot("one-0")
        p.call("daySend", "can this wait until Friday?")
        p.call("dayType", "")
        p.wait(lambda: len(json.loads(p.call("dayTurns"))) >= 2 and json.loads(p.call("dayTurns"))[-1].startswith("agent"), 12)
        p.call("dashKey", 0x43, 0)          # C: the task's own chat — "about this"
        time.sleep(0.8)
        p.call("talkSend", "and split it into steps?")
        p.wait(lambda: len(json.loads(p.call("elsewhere"))["turns"]) > 0, 12)
        time.sleep(1.5)
        shot("one-1")
        p.call("keyPage", 0x33, CTRL)       # Ctrl+3, in the pane: everything
        p.wait(lambda: p.call("dayShown") == "true" and len(json.loads(p.call("convoRows"))) >= 2, 10)
        time.sleep(0.8)
        shot("one-2")
        # The days before, one chat (2026-11-21): yesterday's own chat drawn
        # above today's under its rule, its paper chat a line.
        p.call("dayKey", 0x01000013, 0)     # ↑: the last folded line (today's task chat)
        time.sleep(0.5)
        shot("one-3")
        p.call("closePanes")
        p.call("dash")
    if which == "answer":
        # Replying to passages of the agent's (2026-11-18, design A): the box
        # a reply, the passage lit; one attached as a pill, a second open;
        # the message sent with its replies as pills.
        CTRL = 0x04000000
        p.call("keyPage", 0x7c, CTRL)       # Ctrl+|: the day's chat
        p.wait(lambda: p.call("dayShown") == "true", 6)
        p.call("daySend", "Should I start the methods section or the poster first?")
        p.wait(lambda: len(json.loads(p.call("dayTurns"))) >= 2 and json.loads(p.call("dayTurns"))[-1].startswith("agent"), 12)
        at = p.call("lastAgentAt")
        p.call("selectInAnswer", "start the methods section")
        time.sleep(0.8)
        shot("answer-select")
        p.call("dayType", "so which?")
        p.call("answerPassage", "day", "start the methods section", at)
        p.call("dayType", "the interviews aren't transcribed yet")
        time.sleep(0.8)
        shot("answer-0")
        p.call("dayKey", 0x01000004, 0)     # Enter: attached
        p.call("answerPassage", "day", "or the poster first", at)
        p.call("dayType", "the poster is due Friday")
        time.sleep(0.8)
        shot("answer-1")
        p.call("dayKey", 0x01000004, 0)     # Enter: attached
        time.sleep(0.6)
        shot("answer-2")
        p.call("dayKey", 0x01000004, 0)     # Enter: sent
        p.wait(lambda: len(json.loads(p.call("dayTurns"))) >= 4, 12)
        time.sleep(1)
        shot("answer-3")
        p.call("hoverOn", "start the methods section")
        time.sleep(0.6)
        shot("answer-4")
        p.call("hoverOn", "")
        p.call("closePanes")
    if which == "mention":
        # A paper picked by @ keeps its name in the sentence, a link's
        # colour, its chip above (2026-11-19).
        sys.path.insert(0, str(HERE.parent))
        from test_documents import pdf as make_pdf
        course = p.vault / "Studies" / "Course A"
        course.mkdir(parents=True, exist_ok=True)
        for n in ("Merk et al. 2021", "Moser 2024", "Moser 2026", "Moser et al. 2025"):
            make_pdf(course / f"{n}.pdf", "Stress on the commute.")
        sj = p.tmp / "config" / "longhand" / "settings.json"
        sset = json.loads(sj.read_text()) if sj.exists() else {}
        sset.setdefault("searchFolders", {})["Studies"] = True
        sj.parent.mkdir(parents=True, exist_ok=True)
        sj.write_text(json.dumps(sset))
        p.open_fresh()
        p.call("keyPage", 0x7c, 0x04000000)   # Ctrl+|: the day's chat
        p.wait(lambda: p.call("dayShown") == "true", 6)
        p.call("dayType", "but then, just like in @mer")
        p.wait(lambda: len(json.loads(p.call("dayMention"))) > 0, 10)
        shot("mention-0")
        p.call("dayKey", 0x01000004, 0)
        shot("mention-1")
        p.call("dayInsert", "the drift is the same as in @mos")
        p.wait(lambda: len(json.loads(p.call("dayMention"))) > 2, 10)
        p.call("dayKey", 0x01000004, 0)
        p.call("dayInsert", "so why does it fade after a week, when the commute is the same each day and the stress measured is the same?")
        shot("mention-2")
        t, names = p.call("dayFieldText"), json.loads(p.call("dayNames"))
        p.call("dayCursorAt", t.index(names[-1]) + len(names[-1]) + 1)
        p.call("dayBackspace")
        p.wait(lambda: len(json.loads(p.call("dayMention"))) > 2, 10)
        p.call("dayKey", 0x01000000 + 0x15, 0)   # Down: the next Moser
        shot("mention-3")
        p.call("dayKey", 0x01000004, 0)
        shot("mention-4")
    if which == "calm":
        p.call("dash")
        p.wait(lambda: sum(r.get("kind") == "deadline" for r in json.loads(p.call("dashRows"))) >= 3, 10)
        time.sleep(1.5)
        rows = json.loads(p.call("dashRows"))
        p.call("dashFocus", next(i for i, r in enumerate(rows) if r.get("kind") in ("deadline", "task")))
        shot("calm-0")
        done = next((i for i, r in enumerate(rows) if r.get("kind") == "band" and r.get("id") == "done"), None)
        if done is not None:
            p.call("dashFocus", done)
            p.call("dashKey", 0x01000014, 0)     # →: the band opens
            time.sleep(0.6)
            shot("calm-1")
        p.call("dash")
    if which in ("all", "keys"):
        p.call("keys")
        shot("keys-0")
        p.call("keys")
    if which in ("all", "settings"):
        # Settings as a page (2026-11-30): a section, another, the find box,
        # a face being chosen, and a sheet of its own beside the rail.
        p.call("sidebar")
        p.call("settings")
        p.wait(lambda: p.call("settingsOpen") == "true", 5)
        p.call("settingsGo", "general")
        p.call("settingsPick", "pointer")
        shot("settings-0")
        p.call("settingsGo", "notes")
        shot("settings-1")
        p.call("settingsGo", "agent")
        time.sleep(1.5)
        shot("settings-2")
        p.call("settingsGo", "calendars")
        shot("settings-3")
        p.call("settingsFind", "font")
        shot("settings-4")
        p.call("settingsFind", "")
        p.call("settingsPick", "font")
        p.call("settingsKey", 0x01000004, 0)      # Enter: the faces
        shot("settings-5")
        p.call("settingsKey", 0x01000000, 0)
        p.call("settingsPick", "autonomy")
        p.call("settingsKey", 0x01000004, 0)      # Enter: what it may do, beside the rail
        time.sleep(1)
        shot("settings-6")
        p.call("settings")
        p.call("settings")
        p.call("sidebar")
    return shots


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("out", type=pathlib.Path)
    ap.add_argument("--scene", default="all", choices=["all", "dashboard", "note", "prose", "day", "keys", "settings", "chat", "project", "acronyms", "answers", "reach", "calm", "stop", "checkin", "one", "answer", "mention", "width", "card", "bulk", "folds", "split"])
    ap.add_argument("--order", default="ask", choices=["ask", "course", "date"])
    ap.add_argument("--root", type=pathlib.Path, default=HERE.parent.parent)
    ap.add_argument("--env", action="append", default=[])
    ap.add_argument("--size", default="", help="the window, WxH in logical pixels (default 1100x850)")
    a = ap.parse_args()
    global SIZE, MODE
    if a.size:
        w, h = (int(v) for v in a.size.lower().split("x"))
        SIZE = (w, h)
        MODE = f"{2 * (w + 100)}x{2 * (h + 50)}"
    sys.path.insert(0, str(HERE.parent))
    import desktop
    desktop.reach("the page", wake_screen=False)
    for kv in a.env:
        k, _, v = kv.partition("=")
        os.environ[k] = v
    a.out.mkdir(parents=True, exist_ok=True)
    m = load_run(a.root.resolve())
    with desktop.Private(MODE, 2, [f'hl.window_rule({{ match = {{ title = "^{TITLE}$" }}, float = true, '
                                   f'size = {{ {SIZE[0]}, {SIZE[1]} }} }})']):
        p = page(m, a.order)
        try:
            (calm_fixture if a.scene == "calm" else card_fixture if a.scene == "card" else fixture)(m, p)
            p.open_fresh()
            for path in scenes(m, p, a.out, a.scene):
                print(path)
        finally:
            p.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
