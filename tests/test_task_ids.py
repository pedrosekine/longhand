#!/usr/bin/env python3
"""A task's lasting id (docs/tasks.md, 2026-12-01), the second slice: what is
filed by a box's key follows its id, and what was filed under its words
before stays its own.

- the key: the id's (`^tX`) when a box has one; it still answers to its words;
- the silence clock carried from the words' key to the id's;
- the conversation: the id's joined to the words' by one `aka` turn, the
  same on every machine, merged in order when read, never shown;
- a box whose words another box shares never takes the other's conversation;
- a proposal filed under an id this machine has not seen waits, never moot;
- a margin record found by the id after the words changed (Obsidian too);
- the check writes a fact before both ids, `^tX ^dN`.

Run: python3 tests/test_task_ids.py
"""
import datetime as dt
import importlib.machinery
import importlib.util
import json
import os
import pathlib
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
TMP = pathlib.Path(tempfile.mkdtemp(prefix="longhand-task-ids-"))
os.environ["XDG_STATE_HOME"] = str(TMP / "state")
os.environ["XDG_CONFIG_HOME"] = str(TMP / "config")
sys.path.insert(0, str(ROOT / "agent"))
import lifespan  # noqa: E402
import plan  # noqa: E402
import task as tasklib  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    if not cond:
        failures += 1
    print(("ok   " if cond else "FAIL ") + what)


def load(name: str, path: pathlib.Path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    mod = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, loader))
    loader.exec_module(mod)
    return mod


def box(line: str, project: str = "thesis", date: str = "2026-12-01", n: int = 0) -> dict:
    t = tasklib.parse(line)
    t.update(project=t["project"] or project, date=date, line=n, age=0, done=False, cancelled=False, parent=-1)
    return t


def main() -> int:
    plain = box("- [ ] reread section 3.2 #thesis")
    with_id = box("- [ ] reread section 3.2 #thesis ^tk3f9q2")
    reworded = box("- [ ] reread section 3.2 and the buffer #thesis ^tk3f9q2")

    # The key.
    check(lifespan.key_of(plain) == lifespan.words_key(plain), "a box with no id is known by its words, as before")
    check(lifespan.key_of(with_id) == "^tk3f9q2", f"a box with an id is known by it ({lifespan.key_of(with_id)!r})")
    check(lifespan.words_key(with_id) == lifespan.words_key(plain), "the id is no part of its words")
    check(lifespan.key_of(reworded) == lifespan.key_of(with_id), "rewording keeps the key")
    check(lifespan.keys_of(with_id) == ["^tk3f9q2", lifespan.words_key(plain)], "it still answers to its words")
    check(plan.task_index([with_id]).get(lifespan.words_key(plain)) is with_id, "…and is found by them")
    check(plan.root_key(lifespan.words_key(plain), [with_id]) == "^tk3f9q2", "a key from before the id leads to the id's")

    # The silence clock, carried to the id's key.
    silence = TMP / "silence.json"
    today = dt.date(2026, 12, 1)
    lifespan.apply([dict(plain, kind="task")], silence, today - dt.timedelta(days=10))
    before = json.loads(silence.read_text())["boxes"][lifespan.words_key(plain)]["touched"]
    rows = lifespan.apply([dict(with_id, kind="task", age=10)], silence, today)   # the same line, ten days on
    after = json.loads(silence.read_text())["boxes"].get("^tk3f9q2", {}).get("touched")
    check(after == before, f"the clock its words had goes on under the id ({before} → {after})")
    check(rows[0]["key"] == "^tk3f9q2", "the listing gives the id's key")

    # The conversation.
    wk = lifespan.words_key(plain)
    ledger = {"items": [], "threads": {wk: {"title": "reread", "turns": [
        {"role": "student", "text": "what is the buffer?", "at": "2026-11-30T09:00:00"},
        {"role": "agent", "text": "20 m around each route.", "at": "2026-11-30T09:00:05"}]}}}
    # The moment after its id is written, before anything joined them: still one conversation.
    early = plan.task_thread(ledger, "^tk3f9q2", [with_id])["turns"]
    check([t["text"] for t in early] == ["what is the buffer?", "20 m around each route."],
          "read before the joining, the id's conversation is the words' already")
    check(plan.task_thread(ledger, wk, [with_id])["turns"] == early, "…read by the words' key, the same")
    check(plan.adopt_ids(ledger, [with_id]) == 1, "a box given an id is joined to its words' conversation")
    check(plan.adopt_ids(ledger, [with_id]) == 0, "…once")
    plan.add_turns(ledger, "^tk3f9q2", "reread", [{"role": "student", "text": "and the 50 m one?", "at": "2026-12-01T10:00:00"}])
    turns = plan.thread(ledger, "^tk3f9q2")["turns"]
    check([t["text"] for t in plan.task_thread(ledger, "^tk3f9q2", [with_id])["turns"]] == [t["text"] for t in turns],
          "joined, each turn is read once")
    check([t["text"] for t in turns] == ["what is the buffer?", "20 m around each route.", "and the 50 m one?"],
          f"the id's conversation reads the words' too, in order ({[t['text'] for t in turns]})")
    check(all(t["role"] != plan.AKA for t in turns), "the joining turn is never shown")
    aka = [t for t in ledger["threads"]["^tk3f9q2"]["turns"] if t["role"] == plan.AKA]
    check(aka == [{"role": plan.AKA, "text": wk, "at": ""}],
          "the joining turn is the same on every machine (its id, psync's, is too)")
    talks = plan.plan_talks(ledger, {"^tk3f9q2"})
    check(len(talks) == 1 and len(talks[0]["turns"]) == 3, "the next plan sees the whole conversation, without the joining turn")

    twin = box("- [ ] reread section 3.2 #thesis", date="2026-11-28", n=4)
    fresh = {"items": [], "threads": {wk: {"title": "", "turns": [{"role": "student", "text": "x", "at": "1"}]}}}
    check(plan.adopt_ids(fresh, [with_id, twin]) == 0 and "^tk3f9q2" not in fresh["threads"],
          "a box whose words another shares never takes the other's conversation")

    # Proposals: matched by the words they were filed under; one filed under
    # an id not seen here yet waits.
    at = "2026-12-01T12:00:00"
    led = {"items": [
        {"id": 1, "kind": "priority", "key": wk, "status": "open", "priority": 2, "at": at},
        {"id": 2, "kind": "priority", "key": "^tzzzzzz", "status": "open", "priority": 2, "at": at},
        {"id": 3, "kind": "priority", "key": "thesis\t- gone", "status": "open", "priority": 2, "at": at}]}
    plan.settle_moot(led, [with_id], at)
    status = {x["id"]: x["status"] for x in led["items"]}
    check(status[1] == "open", f"a proposal under the words still has its box ({status[1]})")
    check(status[2] == "open", f"a proposal under an id not seen here waits for its note ({status[2]})")
    check(status[3] == "moot", f"a proposal whose box is gone is still moot ({status[3]})")

    # lifespan.apply exposes both keys (`keys`) so views match proposals filed
    # before the task was stamped with ^tX.
    tmp_life = pathlib.Path(tempfile.mkdtemp(prefix="task-ids-life-"))
    rows_life = [dict(with_id)]
    lifespan.apply(rows_life, tmp_life / "lifespan.json", dt.date(2026, 12, 1))
    check(rows_life[0]["key"] == "^tk3f9q2" and rows_life[0]["keys"] == ["^tk3f9q2", wk],
          f"lifespan exposes both the id key and the prior words key ({rows_life[0].get('keys')})")

    # The margin: a record found by the id after the words changed.
    agent = load("longhand_agent_task_ids", ROOT / "agent" / "longhand-agent")
    check(agent.block_tid("- [ ] reread ^tk3f9q2\n  - a detail") == "k3f9q2", "a block's id is its first line's")
    check(agent.block_tid("just words") == "", "a block with no box has none")
    blocks = {"oldhash": {"state": "reply", "reply": "20 m.", "chat": [], "key": "x", "tid": "k3f9q2", "at": at}}
    block = {"hash": "newhash", "text": "- [ ] reread, reworded in Obsidian ^tk3f9q2"}
    h, rec = agent.block_record(None, [], block, blocks)
    check(h == "oldhash" and rec is blocks["oldhash"], "a block reworded anywhere finds its record by its id")
    # cmd_chat fallback: a block reworded in Obsidian (so hash and words key both
    # changed) is still found by rec["tid"].
    visible = [block]
    found_by_tid = next((b for b in visible if agent.block_tid(b["text"]) == rec["tid"]), None)
    check(found_by_tid is block, "cmd_chat finds a reworded block by its record's tid")

    # The check: a fact goes before both ids.
    chk = load("longhand_check_task_ids", ROOT / "cli" / "longhand-check")
    line = "- [ ] essay 📅 2026-12-04 ^tk3f9q2 ^d31"
    check(chk.with_state(line, "done", "2026-12-02") == "- [x] essay 📅 2026-12-04 ✅ 2026-12-02 ^tk3f9q2 ^d31",
          "ticked by the check: the day it was done goes before both ids")
    epoch = int(dt.datetime(2026, 12, 5, 23, 59).timestamp())
    check(chk.with_due("- [ ] essay ^tk3f9q2 ^d31", epoch) == "- [ ] essay 📅 2026-12-05 ^tk3f9q2 ^d31",
          "a date written by the check goes before both ids")
    check(tasklib.parse(chk.with_state(line, "done", "2026-12-02"))["tid"] == "k3f9q2", "…and the id is still read")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
