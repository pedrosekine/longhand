#!/usr/bin/env python3
"""Many boxes at once, asked for in the day's chat (2026-12-02).

The student wrote "can you bring all of the ÖH related tasks that have no
date for today?" and was told, twice, that none of those boxes could be
scheduled. Three limits met: the list of open boxes was the forty oldest
(his twenty-one were a week old, among eighty-one), a day could only be
given to one of twelve candidates (the nearest due), and an answer could
make five proposals. Here: a vault with more open boxes than a list holds,
a course named as he named it, and what comes of it. Offline: a stub in
opencode's place.
"""
from __future__ import annotations

import datetime as dt
import json
import os
import pathlib
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
AGENT = HERE.parent / "agent" / "longhand-agent"
sys.path.insert(0, str(HERE.parent / "agent"))
import plan  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


# The agent, played: asked in capitals to BULK, it proposes today for every
# box of the course `oeh` it was shown, and one it was never shown.
STUB = """#!/usr/bin/env python3
import json, os, re, sys
d = os.environ["STUB_DIR"]
args = sys.argv[1:]
if args[:1] != ["run"]:
    sys.exit(0)
n = len([f for f in os.listdir(d) if f.startswith("call-")])
stdin = sys.stdin.read()
json.dump({"argv": args, "stdin": stdin}, open(os.path.join(d, f"call-{n}.json"), "w"))
reply = {"reply": f"answer {n}", "knowledge": [], "read": []}
if "FETCHBOXES" in args[-1] + stdin and "# What you asked for" not in args[-1] + stdin:
    reply = {"reply": "", "knowledge": [], "read": [], "search": [], "recall": [],
             "boxes": [{"project": "oeh"}], "proposals": [], "file": [], "open": []}
elif "# What you asked for" in args[-1] + stdin and "## Open boxes in #oeh" in args[-1] + stdin:
    seen = ""
    for f in sorted(os.listdir(d)):
        if f.startswith("call-"):
            c = json.load(open(os.path.join(d, f)))
            seen += c["stdin"] + c["argv"][-1]
    data = json.loads(re.findall(r"# What you may propose.*?```json\\n(.*?)\\n```", seen, re.S)[-1])
    today = data["fortnight"][0]["date"]
    fetched = json.loads(re.search(r"## Open boxes in #oeh.*?```json\\n(.*?)\\n```", args[-1] + stdin, re.S).group(1))
    reply = {"reply": f"proposed {len(fetched)} oeh boxes", "knowledge": [], "read": [], "search": [], "recall": [],
             "boxes": [], "file": [], "open": [],
             "proposals": [{"kind": "do-date", "key": b["key"], "date": today, "why": "fetched"} for b in fetched]}
elif "EMPTY_BOXES" in args[-1] + stdin:
    reply = {"reply": "no round two", "knowledge": [], "read": [], "boxes": [{"project": "", "words": "", "late": False}]}
elif "BULK" in args[-1] + stdin:
    seen = ""
    for f in sorted(os.listdir(d)):
        if f.startswith("call-"):
            c = json.load(open(os.path.join(d, f)))
            seen += c["stdin"] + c["argv"][-1]
    data = json.loads(re.findall(r"# What you may propose.*?```json\\n(.*?)\\n```", seen, re.S)[-1])
    today = data["fortnight"][0]["date"]
    reply["proposals"] = [{"kind": "do-date", "key": b["key"], "date": today, "why": "asked for today"}
                          for b in data["open_boxes"] if b["project"] == "oeh"]
    reply["proposals"].append({"kind": "do-date", "key": "\\t- no such box", "date": today, "why": "made up"})
print(json.dumps({"type": "text", "sessionID": "ses_day", "part": {"type": "text", "text": "```json\\n" + json.dumps(reply) + "\\n```"}}))
"""


def units() -> None:
    today = dt.date(2026, 12, 2)
    tasks = [{"key": f"\t- chore {i}", "title": f"chore {i}", "age": 30 - i % 5, "date": "2026-11-02"} for i in range(45)] \
        + [{"key": f"oeh\t- stand {i}", "title": f"stand {i}", "project": "oeh", "age": 6, "date": "2026-11-26", "kind": "note"}
           for i in range(21)] \
        + [{"key": "respro\t- Critical Review", "title": "Critical Review", "project": "respro", "age": 2, "date": "2026-11-30",
            "due": "2026-12-01"},
           {"key": "\t- a thought", "title": "a thought", "kind": "note", "age": 1, "date": "2026-12-01"}]
    every = plan.open_boxes(tasks, [], today, limit=None)
    shown = plan.open_boxes(tasks, [], today)
    check(len(every) == 68 and len(shown) == plan.MAX_BOXES and not any(b["project"] == "oeh" for b in shown),
          "a list of open boxes holds the forty nearest due and oldest: a course's, written last week, are not in it")
    projects = [{"tag": "oeh", "name": "Students Union"}, {"tag": "respro", "name": "Research Proficiency"}, {"tag": "ai", "name": "AI"}]
    named = plan.named_boxes(every, projects, ["can you bring all of the ÖH related tasks that have no date for today?"])
    check(named == {f"oeh\t- stand {i}" for i in range(21)}, f"a course named as it is said (ÖH, for #oeh) names its boxes ({len(named)})")
    check(plan.named_boxes(every, projects, ["what about the students union ones"]) == named
          and plan.named_boxes(every, projects, ["the #oeh ones"]) == named
          and plan.named_boxes(every, projects, ["why not? Please suggest the change so I accept"]) == set()
          and plan.named_boxes(every, projects, ["I said so"]) == set(),
          "…by its name or its tag too, and words that name none name none (nor does a word that only holds a short tag)")
    check(plan.named_boxes(every, projects, ["move the critical review to friday"]) == {"respro\t- Critical Review"},
          "a box is named by its own words")
    # Heading path (`where`) and late/overdue mentions also bring boxes in,
    # and scheduled (`when`) boxes sort ahead of older undated quiet notes.
    headed = [{"key": f"\t- old note {i}", "title": f"old note {i}", "age": 60 - i % 5, "date": "2026-10-01",
               "away": True, "kind": "note"} for i in range(45)] \
        + [{"key": "oeh\t- Beer - Artan", "title": "Beer - Artan", "project": "oeh", "path": ["Christmas Party"],
            "when": "2026-11-30", "age": 6, "date": "2026-11-26", "kind": "task"},
           {"key": "oeh\t- Cost plan", "title": "Cost plan", "project": "oeh", "path": ["Meeting with David about Christmas Party"],
            "age": 5, "date": "2026-11-27", "kind": "note"}]
    every_h = plan.open_boxes(headed, [], today, limit=None)
    shown_h = plan.open_boxes(headed, [], today)
    check(any(b["key"] == "oeh\t- Beer - Artan" and b["late"] for b in shown_h),
          "planned/late boxes sort ahead of older undated quiet notes in open_boxes")
    check(plan.named_boxes(every_h, projects, ["bring the christmas party tasks for friday"])
          == {"oeh\t- Beer - Artan", "oeh\t- Cost plan"},
          "named_boxes matches words in a box's heading path (`where`), not only its title")
    check(plan.named_boxes(every_h, projects, ["move my late tasks to friday"]) == {"oeh\t- Beer - Artan"},
          "named_boxes includes late boxes when the student asks about late tasks")
    # query_boxes: what the agent uses in the lookup loop for unlisted boxes.
    q_oeh, q_total = plan.query_boxes(every, projects, project="#oeh")
    check(len(q_oeh) == 21 and q_total == 21 and all(b["project"] == "oeh" for b in q_oeh),
          "query_boxes finds every open box of a project by tag")
    check(plan.query_boxes(every, projects, project="ÖH")[1] == 21
          and plan.query_boxes(every, projects, project="Students Union")[1] == 21,
          "…and resolves umlauts and project names")
    q_none, _ = plan.query_boxes(every, projects, project="no course")
    check(len(q_none) == 46 and all(b["project"] == "" for b in q_none),
          "…and finds boxes with no course")
    q_where, _ = plan.query_boxes(every_h, projects, project="", words="christmas party")
    check({b["key"] for b in q_where} == {"oeh\t- Beer - Artan", "oeh\t- Cost plan"},
          "query_boxes matches words in heading paths too, and empty project means any course")
    q_late, _ = plan.query_boxes(every_h, projects, project="oeh", late=True)
    check([b["key"] for b in q_late] == ["oeh\t- Beer - Artan"],
          "query_boxes filters late boxes, combined with project")
    with_named = plan.open_boxes(tasks, [], today, named=named)
    check(len(with_named) == plan.MAX_BOXES + 21 and with_named[:plan.MAX_BOXES] == shown,
          "the boxes the words name are in the list too, after the forty it always holds")
    rest = plan.left_out(every, with_named)
    check(rest == {"open_boxes": 7, "by_course": {"no course": 7}} and plan.left_out(every, every) == {},
          f"what a list does not hold is counted, by course ({rest})")

    # A day for a box: the planner's rules, and what the student's asking adds.
    days = [{"date": (today + dt.timedelta(days=i)).isoformat()} for i in range(14)]
    ledger = {"next": 1, "items": []}
    cands = plan.candidates(tasks, [], today, limit=None)
    asks = [{"kind": "do-date", "key": f"oeh\t- stand {i}", "date": "2026-12-02", "why": "asked"} for i in range(21)]
    work = [{"key": f"\t- essay part {i}", "title": f"essay part {i}", "priority": 1, "kind": "task", "age": 3, "date": "2026-11-29"}
            for i in range(8)]
    planned, _ = plan.validate({"proposals": [{"kind": "do-date", "key": w["key"], "date": "2026-12-03", "why": "room"} for w in work]},
                               plan.candidates(work, [], today), days, ledger, today, plan.open_boxes(work, [], today))
    check(len(planned) == plan.MAX_PROPOSALS and plan.validate({"proposals": asks}, cands, days, ledger, today, every)[0] == [],
          f"a plan still makes five proposals at most, and none for a box with no date or priority ({len(planned)})")
    asked, _ = plan.validate({"proposals": asks}, plan.candidates(tasks, [], today), days, ledger, today, every, asked=True,
                             most=plan.MAX_ASKED)
    check(len(asked) == 21 and all(x["kind"] == "do-date" and x["date"] == "2026-12-02" for x in asked),
          f"asked for in a conversation, every one of them gets its day, though none is among the twelve candidates ({len(asked)})")
    late = [{"kind": "do-date", "key": "respro\t- Critical Review", "date": "2026-12-02", "why": "asked"}]
    check(plan.validate({"proposals": late}, cands, days, ledger, today, every)[0] == []
          and len(plan.validate({"proposals": late}, cands, days, ledger, today, every, asked=True)[0]) == 1,
          "a box past its due date gets a day after it when the student asks, and never from a plan")
    note = [{"kind": "do-date", "key": "\t- a thought", "date": "2026-12-03", "why": "asked"}]
    check(plan.validate({"proposals": note}, cands, days, ledger, today, every)[0] == []
          and len(plan.validate({"proposals": note}, cands, days, ledger, today, every, asked=True)[0]) == 1,
          "a box with no date and no priority (a note box) is no work to a plan, and gets its day when the student asks")


def main() -> int:
    units()
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="bulk-test-"))
    vault = tmp / "vault"
    (vault / "Daily").mkdir(parents=True)
    today = dt.date.today()
    day = today.isoformat()
    old, week = (today - dt.timedelta(days=12)).isoformat(), (today - dt.timedelta(days=6)).isoformat()
    (vault / "Daily" / f"{old}.md").write_text("Things.\n\n" + "".join(f"- [ ] chore number {i}\n" for i in range(45)))
    (vault / "Daily" / f"{week}.md").write_text("# Students Union #oeh\n\n" + "".join(f"- [ ] party stand {i}\n" for i in range(21)))
    (vault / "Daily" / f"{day}.md").write_text("Today.\n")
    daily = vault / "agents/longhand/daily"
    daily.mkdir(parents=True)
    for d in (old, week):                      # the agent ran then: those days are not before its horizon
        (daily / f"{d}.json").write_text(json.dumps({"blocks": {}}))
    know = vault / "agents/longhand/knowledge/projects"
    know.mkdir(parents=True)
    (know / "oeh.md").write_text("# Students Union\n\nThe union's party, on the 12th.\n")
    # A copy the sync set aside (a real one stood in his vault): no project, no knowledge.
    (know / "oeh.sync-conflict-20261201-191953-2CO7JQ5.md").write_text("# Students Union\n\nAN OLD COPY of the file.\n")
    cfgdir = tmp / "config"
    (cfgdir / "longhand").mkdir(parents=True)
    cfg = cfgdir / "longhand" / "config.json"
    cfg.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily", "format": "YYYY-MM-DD"},
                               "agentDir": "agents/longhand", "model": "stub/m"}))
    bindir = tmp / "bin"
    bindir.mkdir()
    (bindir / "opencode").write_text(STUB)
    (bindir / "opencode").chmod(0o755)
    stub = tmp / "stub"
    stub.mkdir()
    env = dict(os.environ, LONGHAND_CONFIG=str(cfg), XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(cfgdir),
               STUB_DIR=str(stub), PATH=f"{bindir}{os.pathsep}{os.environ['PATH']}")

    def agent(*args):
        r = subprocess.run([sys.executable, str(AGENT), *args], capture_output=True, text=True, env=env)
        assert r.returncode == 0, r.stderr + r.stdout
        return r

    def calls():
        return [json.loads(f.read_text()) for f in sorted(stub.glob("call-*.json"))]

    def shown(call: dict) -> dict | None:
        import re
        m = re.search(r"# What you may propose.*?```json\n(.*?)\n```", call["stdin"] + call["argv"][-1], re.S)
        return json.loads(m.group(1)) if m else None

    def state():
        return json.loads((daily / f"{day}.json").read_text())

    agent("install")
    projects = json.loads(agent("projects").stdout)
    check([p["tag"] for p in projects] == ["oeh"],
          f"a copy of a project's file the sync set aside is not a second project ({[p.get('tag') for p in projects]})")

    # A first message that names no course: the forty, and how many more.
    agent("day", "--message", "what is on today?")
    data = shown(calls()[-1])
    check(len(data["open_boxes"]) == 40 and not any(b["project"] == "oeh" for b in data["open_boxes"])
          and data["not_listed"] == {"open_boxes": 26, "by_course": {"oeh": 21, "no course": 5}},
          f"with more open boxes than its list holds, the agent is told how many are not in it, by course ({data.get('not_listed')})")
    check("AN OLD COPY" not in calls()[-1]["stdin"] and "The union's party" in calls()[-1]["stdin"],
          "…and the sync's copy of a knowledge file is not read to it")

    # An empty boxes query does not trigger a lookup round.
    n_before = len(calls())
    agent("day", "--message", "EMPTY_BOXES")
    check(len(calls()) == n_before + 1 and state()["day"]["turns"][-1]["text"] == "no round two",
          "an empty boxes query does not start a pointless lookup round")

    # The student does not name the course or tag, so its 21 boxes are still
    # not_listed; the agent fetches them itself via `boxes` in the same turn
    # and proposes all 21 without asking the student to send `#oeh`.
    n_before = len(calls())
    agent("day", "--message", "FETCHBOXES bring those remaining ones to today")
    check(len(calls()) == n_before + 2
          and shown(calls()[-2]) is None
          and "## Open boxes in #oeh" in calls()[-1]["argv"][-1],
          "when boxes are unlisted, the agent fetches them itself in the lookup loop")
    turn_f = state()["day"]["turns"][-1]
    cards_f = turn_f.get("proposals") or []
    check(len(cards_f) == 21 and all(c["kind"] == "do-date" and c["date"] == day and c["project"] == "oeh" for c in cards_f),
          f"…and proposes all 21 fetched boxes in the same answer ({len(cards_f)})")
    check(turn_f.get("boxes") == [{"project": "oeh", "words": "", "late": False, "count": 21}],
          f"…and the turn records the boxes lookup ({turn_f.get('boxes')})")

    # Reset open proposals so the explicit-name bulk check below records cleanly.
    (tmp / "state" / "longhand" / "proposals.json").unlink()

    # He names the course, as he says it: its boxes come into the list, and
    # every one of them gets its card.
    agent("day", "--message", "can you bring all of the ÖH related tasks that have no date for today? BULK")
    data = shown(calls()[-1])
    check(data is not None and sum(b["project"] == "oeh" for b in data["open_boxes"]) == 21 and len(data["open_boxes"]) == 61
          and data["not_listed"] == {"open_boxes": 5, "by_course": {"no course": 5}},
          f"a course named in the message has its boxes in the list, sent again as it stands now ({data and data.get('not_listed')})")
    turn = state()["day"]["turns"][-1]
    cards = turn.get("proposals") or []
    check(len(cards) == 21 and all(c["kind"] == "do-date" and c["date"] == day and c["project"] == "oeh" for c in cards)
          and sorted(c["title"] for c in cards) == sorted(f"party stand {i}" for i in range(21)),
          f"asked for all of them, all of them are offered: a card each, twenty-one ({len(cards)})")
    check(any("no such box" in x for x in turn.get("unoffered") or []) and len(turn.get("unoffered") or []) == 1,
          f"…and one for a box that is not there is not, and said ({turn.get('unoffered')})")
    ledger = json.loads((tmp / "state" / "longhand" / "proposals.json").read_text())
    check(sum(1 for x in ledger["items"] if x["kind"] == "do-date" and x["status"] == "open") == 21,
          "…each of them the list's own item, open, as the dashboard's rows")

    # He goes on without naming it again: the list is as it was, so nothing
    # is sent again, and what he named a message ago is still in it.
    agent("day", "--message", "why not? Please suggest the change so I accept")
    again = shown(calls()[-1])
    check(again is None or sum(b["project"] == "oeh" for b in again["open_boxes"]) == 21,
          "a later message that names no course keeps the boxes named before in the list")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
