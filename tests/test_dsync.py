"""The deadline store, the same on two machines (agent/dsync.py): two
stores (two XDG_STATE_HOMEs), one vault, the real `pomo` and
`longhand-check`, each run as its own machine (LONGHAND_HOST). The vault is
shared at once, as if the sync tool were instant, except where a test holds
a note back.

Run: python3 tests/test_dsync.py
"""
import datetime as dt
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
POMO = ROOT / "cli" / ("pomo.py" if sys.platform == "darwin" else "pomo")
CHECK = ROOT / "cli" / "longhand-check"
sys.path.insert(0, str(ROOT / "agent"))
import dsync  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def units() -> None:
    # Two seeds that disagree: the same answer whichever is read first.
    a = {"at": 0, "host": "air", "id": 1, "set": {"status": "done", "done_at": 200, "grade": "", "title": "x"}}
    b = {"at": 0, "host": "xmg", "id": 1, "set": {"status": "done", "done_at": 100, "grade": "1.3", "title": "x"}}
    c = {"at": 0, "host": "air", "id": 2, "set": {"status": "open"}}
    d = {"at": 0, "host": "xmg", "id": 2, "set": {"status": "done"}}
    m1, m2 = dsync.merge([a, b, c, d]), dsync.merge([d, c, b, a])
    check(m1 == m2, "seeds settle the same whatever the order")
    check(m1[1]["done_at"] == 100 and m1[1]["grade"] == "1.3" and m1[2]["status"] == "done",
          "…the earliest time it was done, a grade over none, done over open")
    # A real change beats any seed; the newest change wins, field by field.
    e = {"at": 50.0, "host": "air", "id": 1, "set": {"grade": ""}}
    f = {"at": 60.0, "host": "xmg", "id": 1, "set": {"title": "y"}}
    m = dsync.merge([a, b, e, f])
    check(m[1]["grade"] == "" and m[1]["title"] == "y" and m[1]["done_at"] == 100,
          "a change beats a seed; two changes to two fields both stand")


def audit_units() -> None:
    """What the 2026-11-30 audit found, each on its own."""
    # Two deadlines with the same words in two courses are two deadlines;
    # one line moved to another day is still one.
    a = {"title": "Assignment 1", "project": "stats", "link": "[[2026-11-20#^d90]]"}
    b = {"title": "Assignment 1", "project": "hfpi", "link": "[[2026-11-21#^d90]]"}
    c = {"title": "Assignment 1", "project": "stats", "link": "[[2026-11-25#^d90]]"}
    check(not dsync._same(a, b) and dsync._same(a, c), "the same words in two projects are two deadlines; a moved line is one")
    check(dsync._same({"title": "x", "link": "[[d#^d1]]"}, {"title": "X", "project": "p", "link": "[[e#^d1]]"}),
          "…and a record that says no project (a `moved` mark) is matched by its words")
    # Renumbering keeps what the keeping machine did after the clash.
    born = {f: v for f, v in (("due", 100), ("title", "Essay"), ("status", "open"), ("done_at", 0), ("grade", ""),
                                ("project", "dtm"), ("link", "[[a#^d1]]"))}
    quiz = dict(born, title="Quiz", project="hfpi", link="[[b#^d1]]")
    evs = [{"at": 10.0, "host": "xmg", "id": 1, "set": dict(born, removed=False)},
           {"at": 20.0, "host": "pad", "id": 1, "set": dict(quiz, removed=False)},
           {"at": 30.0, "host": "xmg", "id": 1, "set": {"title": "Quiz", "project": "hfpi", "link": "[[b#^d1]]"}},
           {"at": 40.0, "host": "xmg", "id": 1, "set": {"status": "done", "done_at": 40, "grade": "1.7"}}]
    cl = dsync.clashes(evs)
    k = dsync.kept(evs, cl[0]) if cl else {}
    check(len(cl) == 1 and k.get("title") == "Essay" and k.get("status") == "done" and k.get("grade") == "1.7",
          f"the kept deadline keeps its words, and its tick and grade given after the clash ({k})")
    # A machine set up afresh under its old name gets a log of its own.
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="dsync-host-"))
    (tmp / "logs").mkdir()
    (tmp / "logs" / "mac.jsonl").write_text("")
    fresh = dsync.Logs(tmp / "logs", tmp / "state", host="mac")
    check(fresh.host == "mac-2" and dsync.Logs(tmp / "logs", tmp / "state", host="mac").host == "mac-2",
          f"a fresh machine under an old log's name writes a log of its own, and keeps it ({fresh.host})")
    (tmp / "old" / "deadlines.synced.json").parent.mkdir()
    (tmp / "old" / "deadlines.synced.json").write_text("{}")
    check(dsync.Logs(tmp / "logs", tmp / "old", host="mac").host == "mac", "…one that has synced before keeps its name")
    # A deadline adopted from its line is written down as a seed.
    lg = dsync.Logs(tmp / "logs", tmp / "old", host="mac")
    lg.note_changes([dict(born, id=7)], 500.0, weak={7})
    ev = [json.loads(l) for l in (tmp / "logs" / "mac.jsonl").read_text().splitlines() if l.strip()][-1]
    check(ev["id"] == 7 and ev["at"] == 0.0, "a deadline adopted from its line goes into the log as a seed")
    # A log whose last line was cut off: the next record is not glued to it.
    (tmp / "logs" / "cut.jsonl").write_text('{"at": 1, "host": "cut", "id": 1, "set": {"gra')
    dsync.append_jsonl(tmp / "logs" / "cut.jsonl", [{"at": 2, "host": "cut", "id": 2, "set": {"grade": "1.0"}}])
    check(json.loads((tmp / "logs" / "cut.jsonl").read_text().splitlines()[-1])["id"] == 2,
          "a record after a cut-off line is whole")


def two_machines() -> None:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="dsync-test-"))
    vault = tmp / "vault"
    daily = vault / "Daily"
    daily.mkdir(parents=True)
    cfg = tmp / "config.json"
    cfg.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily", "format": "YYYY-MM-DD"}}))
    logs = vault / "agents" / "longhand" / "deadlines"

    def env(host):
        return dict(os.environ, XDG_STATE_HOME=str(tmp / host), LONGHAND_CONFIG=str(cfg), LONGHAND_POMO=str(POMO),
                    LONGHAND_NO_CHECK="1", LONGHAND_HOST=host)

    def pomo(host, *args):
        r = subprocess.run([str(POMO), "deadline", *args], capture_output=True, text=True, env=env(host),
                           stdin=subprocess.DEVNULL)
        assert r.returncode == 0, r.stderr
        return r.stdout

    def run(host, *args):
        r = subprocess.run([str(CHECK), "--json", *args], capture_output=True, text=True, env=env(host),
                           stdin=subprocess.DEVNULL)
        assert r.returncode == 0, r.stderr
        return json.loads(r.stdout)

    def store(host):
        return {d["id"]: d for d in json.loads(pomo(host, "list", "--all", "--json"))["deadlines"]}

    def same():
        return store("air") == store("xmg")

    def both():
        run("air"), run("xmg"), run("air")

    # Two stores that drifted apart before there was any log: each written
    # down as a seed, and settled the same way on both.
    note = daily / "2026-11-10.md"
    note.write_text("# Thesis #thesis\n\n- [x] Revise the proposal 📅 2026-11-13 ✅ 2026-11-12 ^d1\n")
    for host, done_at in (("air", 1794942399), ("xmg", 1794586104)):
        pomo(host, "put", "1", "--due", "1794610740", "--title", "Revise the proposal", "--status", "done",
             "--done-at", str(done_at), "--project", "thesis", "--link", "[[2026-11-10#^d1]]")
    pomo("xmg", "put", "2", "--due", "1795215540", "--title", "Reflective Research Diary 3", "--status", "open",
         "--project", "studio")
    both()
    check(same() and store("air")[1]["done_at"] == 1794586104, "seeds: both keep the earliest time it was done")
    check(2 in store("air"), "…and a deadline only one machine had, waiting for a note, reaches the other")
    check((logs / "air.jsonl").is_file() and (logs / "xmg.jsonl").is_file(), "each machine writes a log of its own")

    # What the line does not hold travels too: a grade, a hide, a deadline
    # with no line, a date moved in the store.
    pomo("air", "grade", "1", "1.3")
    pomo("xmg", "hide", "2")
    both()
    check(store("xmg")[1]["grade"] == "1.3" and store("air")[2]["status"] == "hidden" and same(),
          "a grade given on one and a hide on the other both reach both")
    out = pomo("air", "add", "Initial paper", "--project", "intsem", "2026-11-30")
    new = int(out.split("#")[1].split()[0])
    both()
    check(new in store("xmg") and store("xmg")[new]["title"] == "Initial paper", "a deadline made with no line reaches the other")
    other = int(pomo("xmg", "add", "Something on xmg", "2026-12-01").split("#")[1].split()[0])
    check(other > new, f"…and the other's next id passes it ({other} > {new})")
    both()

    # Concurrent: a date moved on one, a title on the other, between syncs.
    pomo("air", "set", str(new), "2026-12-02")
    pomo("xmg", "set", str(new), "--title", "Initial paper, group part")
    both()
    d = store("air")[new]
    check(same() and d["title"] == "Initial paper, group part"
          and dt.datetime.fromtimestamp(d["due"]).date() == dt.date(2026, 12, 2),
          "a date moved on one and the words changed on the other: both stand")

    # A deadline from the other machine whose note has not arrived yet is
    # not cancelled for want of its line.
    # A note of last week, whatever today is: with a fixed day (17 Nov) the
    # case began to fail on 2 Dec 2026, when that day was fifteen days back.
    recent = (dt.date.today() - dt.timedelta(days=5)).isoformat()
    held = daily / f"{recent}.md"
    late = int(pomo("xmg", "add", "Finish the Themenvorschlag", "--project", "thesis", recent).split("#")[1].split()[0])
    held.write_text(f"- [ ] Finish the Themenvorschlag #thesis 📅 {recent} ^d{late}\n")
    run("xmg")                                   # xmg binds it to its line
    away = tmp / "held.md"
    held.rename(away)                            # …and the note has not reached the Air yet
    out = run("air")
    check(store("air").get(late, {}).get("status") == "open" and not out["cancelled"],
          f"a deadline that came before its note is not cancelled while the note is on its way ({out['cancelled']})")
    away.rename(held)
    both()
    check(store("air")[late]["status"] == "open" and same(), "…and once the note is there, it is simply the line's")

    # Removed outright on one: removed on the other.
    pomo("air", "rm", str(other))
    both()
    check(other not in store("xmg") and same(), "one removed outright on one machine is removed on the other")

    # A dry run writes no log and changes no store.
    before = {f.name: f.read_text() for f in logs.glob("*.jsonl")}
    pomo("air", "grade", "1", "2.0")
    r = subprocess.run([str(CHECK), "--dry-run"], capture_output=True, text=True, env=env("air"), stdin=subprocess.DEVNULL)
    check(r.returncode == 0 and {f.name: f.read_text() for f in logs.glob("*.jsonl")} == before
          and store("xmg")[1]["grade"] == "1.3", "a dry run writes no log")
    both()
    check(store("xmg")[1]["grade"] == "2.0" and same(), "…the real one does")

    # One number, two deadlines: a third machine whose store is new numbers
    # its first deadline #1 before it has read the logs (2026-11-24, an older
    # pomo). The one born later moves to a number of its own, on its line
    # too; the first keeps its number, its grade and its history.
    pad_note = daily / "2026-11-24.md"
    pad_note.write_text("- [ ] Experiment design, group task 📅 2026-12-09 ^d1\n")
    pomo("pad", "put", "1", "--due", "1796857140", "--title", "Experiment design, group task", "--status", "open",
         "--project", "hfpi", "--link", "[[2026-11-24#^d1]]")
    out = run("pad")
    moved = out.get("renumbered") or []
    check(len(moved) == 1 and moved[0]["id"] == 1 and moved[0]["kept"] == "Revise the proposal",
          f"the later of two deadlines numbered alike moves ({moved})")
    to = moved[0]["to"] if moved else 0
    both(), run("pad")
    check(store("pad")[1]["title"] == "Revise the proposal" and store("pad")[1]["grade"] == "2.0"
          and store("pad")[1]["status"] == "done", "…the first keeps its number, words, grade and state")
    check(to > 1 and all(store(h).get(to, {}).get("title") == "Experiment design, group task" and not store(h)[to]["grade"]
                         for h in ("pad", "air", "xmg")), f"…the other is #{to} on every machine, with no grade of the first's")
    check(pad_note.read_text() == f"- [ ] Experiment design, group task 📅 2026-12-09 ^d{to}\n", "…and its line says so")
    check(same() and store("pad") == store("xmg"), "…and the three stores agree")
    check(not (run("xmg").get("renumbered") or run("pad").get("renumbered")), "…once: nothing moves again")

    # A machine set up afresh (2026-11-30: the Mac, reinstalled, had no
    # store at all, and its check stopped at "no deadline store" every time,
    # so none of xmg's deadlines ever reached it). Its first check takes
    # every machine's deadlines in, writes no removal, cancels nothing, and
    # leaves a store behind.
    held_note = daily / "2026-11-26.md"
    away_id = int(pomo("xmg", "add", "Poster draft", "--project", "intsem", "2026-12-03").split("#")[1].split()[0])
    held_note.write_text(f"- [ ] Poster draft #intsem 📅 2026-12-03 ^d{away_id}\n")
    run("xmg")
    held_note.rename(tmp / "held-2.md")             # …its note not on the new machine yet
    out = run("mac")
    check((tmp / "mac" / "longhand" / "deadlines.tsv").is_file(), "a machine with no store at all checks, and is left one")
    check(store("mac") == store("xmg") and away_id in store("mac") and not out["cancelled"],
          f"…with every machine's deadlines in it, nothing cancelled ({out['cancelled']})")
    mac_log = logs / "mac.jsonl"
    check(not mac_log.exists() or not any('"removed": true' in l for l in mac_log.read_text().splitlines()),
          "…and no removal written for what it never had")
    later = int(dt.datetime.now().timestamp()) + 3 * 3600
    out = run("mac", "--now", str(later))
    check(store("mac")[away_id]["status"] == "open" and not out["cancelled"],
          "a deadline from another machine whose note is not here at all waits for it, however long")
    (tmp / "held-2.md").rename(held_note)
    run("mac"), run("xmg")
    check(store("mac") == store("xmg"), "…and once it is, the stores agree")
    # A machine that has synced before and lost its store is still told, not
    # emptied: every tag would look stale.
    (tmp / "mac" / "longhand" / "deadlines.tsv").rename(tmp / "mac-store.away")
    r = subprocess.run([str(CHECK), "--json"], capture_output=True, text=True, env=env("mac"), stdin=subprocess.DEVNULL)
    (tmp / "mac-store.away").rename(tmp / "mac" / "longhand" / "deadlines.tsv")
    check(r.returncode != 0 and "synced before" in r.stderr, "a store lost after syncing stops the check, saying how to rejoin")

    # A check that fails halfway (the store busy, 2026-11-24 on Windows)
    # keeps what it took in and when: the deadline whose note is on its way
    # is not cancelled by the next check, on any machine.
    # The stand-in that fails is a shell script, which Windows does not run
    # as a program; the check's logic is the same there.
    if os.name != "nt":
        failing = tmp / "failing-pomo"
        failing.write_text(f"""#!/bin/sh
if [ "$2" = reserve ]; then echo "store busy" >&2; exit 1; fi
exec "{sys.executable}" "{POMO}" "$@"
""" if POMO.suffix == ".py" else f"""#!/bin/sh
if [ "$2" = reserve ]; then echo "store busy" >&2; exit 1; fi
exec "{POMO}" "$@"
""")
        failing.chmod(0o755)
        note3 = daily / "2026-11-27.md"
        late3 = int(pomo("xmg", "add", "Reading log", "--project", "dtm", "2026-12-04").split("#")[1].split()[0])
        note3.write_text(f"- [ ] Reading log #dtm 📅 2026-12-04 ^d{late3}\n")
        run("xmg")
        note3.rename(tmp / "held-3.md")
        r = subprocess.run([str(CHECK), "--json"], capture_output=True, text=True,
                           env=dict(env("mac"), LONGHAND_POMO=str(failing)), stdin=subprocess.DEVNULL)
        check(r.returncode != 0 and late3 in store("mac"), f"a check failing halfway has still taken the deadline in ({r.returncode})")
        out = run("mac", "--now", str(int(dt.datetime.now().timestamp()) + 3 * 3600))
        check(store("mac")[late3]["status"] == "open" and not out["cancelled"],
              f"…and the next check still knows it arrived: not cancelled ({out['cancelled']})")
        (tmp / "held-3.md").rename(note3)
        run("mac"), run("xmg")
        check(store("mac") == store("xmg"), "…the stores agree")

    # A log line cut short by the sync tool is skipped, not fatal.
    with open(logs / "xmg.jsonl", "a") as f:
        f.write('{"at": 9e9, "host": "xmg", "id": 1, "set": {"grade": "')
    out = run("air")
    check(store("air")[1]["grade"] == "2.0", "a half-written log line is skipped")


def main() -> int:
    units()
    audit_units()
    two_machines()
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
