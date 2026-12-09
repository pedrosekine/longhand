"""Search for the day's conversation (agent/search.py, slice 2): the folders
the student switches on, the never-list — private notes and blocks,
_Secrets, types, names, what gitleaks flags — masking, citations by file and
line; and the runner's search-then-answer, against a stub model.

Run: python3 tests/test_search.py
"""
import datetime as dt
import json
import os
import pathlib
import random
import shutil
import string
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
AGENT = ROOT / "agent" / "longhand-agent"
sys.path.insert(0, str(ROOT / "agent"))
sys.path.insert(0, str(ROOT / "tests"))
import search  # noqa: E402
from test_documents import pdf  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def vault_at(tmp: pathlib.Path) -> pathlib.Path:
    v = tmp / "vault"
    day = v / "human" / "Daily"
    day.mkdir(parents=True)
    (day / "2026-10-12.md").write_text("# Research Proficiency #respro\n\nShortlist of supervisors: Frauenberger or Neffke.\n\n"
                                       "> [!private]\n> The shortlist worries me, secretly.\n")
    (day / "2026-10-13.md").write_text("---\nagent: false\n---\nThe shortlist, privately.\n")
    r = random.Random(3)
    token = "ghp_" + "".join(r.choice(string.ascii_letters + string.digits) for _ in range(36))
    (day / "2026-10-14.md").write_text(f"Shortlist script token {token}\n\nPay the shortlist fee to AT61 1904 3002 3457 3201.\n")
    (v / "human" / "Studies").mkdir(parents=True)
    (v / "human" / "Studies" / "Reflexive thematic analysis.md").write_text("Braun and Clarke: themes are built, not found.\n")
    pdf(v / "human" / "Studies" / "RTA reading.pdf", "Shortlist of themes in reflexive analysis")
    (v / "human" / "Studies" / "Rechnung Oktober.md").write_text("Shortlist invoice\n")
    (v / "human" / "Studies" / "slides.docx").write_text("Shortlist in a docx\n")
    (v / "human" / "Personal").mkdir(parents=True)
    (v / "human" / "Personal" / "diary.md").write_text("The shortlist, personally.\n")
    (v / "human" / "_Secrets").mkdir(parents=True)
    (v / "human" / "_Secrets" / "shortlist.md").write_text("Shortlist secret.\n")
    return v


def units(tmp: pathlib.Path) -> None:
    v = vault_at(tmp)
    cache = tmp / "cache"
    check("human/_Secrets" not in search.folders(v), "_Secrets is never even listed")
    on = search.switched(v, {})
    check(on["human/Daily"] and on["human/Studies"] and not on["human/Personal"], "defaults: Daily and Studies on, Personal off")
    check(search.switched(v, {"searchFolders": {"human/Personal": True, "human/Studies": False}})["human/Personal"]
          and not search.switched(v, {"searchFolders": {"human/Studies": False}})["human/Studies"],
          "the student's switches win over the defaults")

    r = search.search(v, on, "shortlist", cache)
    paths = {h["path"] for h in r["hits"]}
    texts = " ".join(h["text"] for h in r["hits"])
    check("human/Daily/2026-10-12.md" in paths and any(h["where"] == "line 3" for h in r["hits"] if h["path"] == "human/Daily/2026-10-12.md"),
          f"a passage comes with its file and line ({sorted(paths)})")
    check("secretly" not in texts and "privately" not in texts, "never a private block, never a private note")
    check(not any("Personal" in p or "_Secrets" in p or "Rechnung" in p or p.endswith(".docx") for p in paths),
          "never a folder switched off, _Secrets, a name of money, or another type")
    check("ghp_" not in texts and r["withheld"].get("secret", 0) >= 1, "a passage gitleaks flags is withheld, and counted")
    # A gitleaks that ends badly and reports nothing (it could not write its
    # report: 2026-11-24, in a container) has checked nothing.
    mute = tmp / "mute-bin"
    mute.mkdir()
    (mute / "gitleaks").write_text("#!/bin/sh\ncat > /dev/null\nexit 1\n")
    (mute / "gitleaks").chmod(0o755)
    path = os.environ["PATH"]
    os.environ["PATH"] = f"{mute}{os.pathsep}{path}"
    try:
        check(search.leaks(["one passage", "and another"]) == {0, 1},
              "a gitleaks that ends badly and says nothing has checked nothing: every passage is withheld")
    finally:
        os.environ["PATH"] = path
    check(search.leaks(["nothing secret here", "nor here"]) == set(), "…and one that finds nothing withholds nothing")
    # A finding belongs to the text that holds its secret, whatever line
    # gitleaks says: it counts a stdin line from 0 up to 8.26 and from 1
    # since, and a line read the one way sent a token on the first line
    # (2026-12-05). The real one, a token first and one further down:
    g = random.Random(5)
    first, later = ("ghp_" + "".join(g.choice(string.ascii_letters + string.digits) for _ in range(36)) for _ in range(2))
    check(search.leaks([f"token {first}", "nothing here", f"a line\nand a token {later}"]) == {0, 2},
          "a token on the very first line is withheld, and only the passages that hold one")
    # …and one that says each line number, both ways, and a secret in none.
    for base in (0, 1):
        said = tmp / f"said-{base}"
        said.mkdir()
        (said / "gitleaks").write_text(
            "#!/usr/bin/env python3\nimport json, sys\nlines = sys.stdin.read().split('\\n')\n"
            "at = sys.argv[sys.argv.index('--report-path') + 1]\n"
            "found = [{'StartLine': n + %d, 'Secret': l.split()[-1], 'Match': l} for n, l in enumerate(lines) if 'SECRET' in l]\n"
            "found.append({'StartLine': 1, 'Secret': 'never-in-a-text'}) if '--odd' in lines else None\n"
            "open(at, 'w').write(json.dumps(found))\nsys.exit(1 if found else 0)\n" % base)
        (said / "gitleaks").chmod(0o755)
        os.environ["PATH"] = f"{said}{os.pathsep}{path}"
        try:
            check(search.leaks(["SECRET one", "plain", "two\nSECRET three"]) == {0, 2},
                  f"…by its secret, not its line, counted from {base}")
            check(search.leaks(["plain", "--odd"]) == {0, 1}, f"…and a finding in no text is not understood: nothing is shared ({base})")
        finally:
            os.environ["PATH"] = path
    check("AT61" not in texts and "[IBAN masked]" in texts, "an IBAN is masked")
    check(any(h["path"].endswith("RTA reading.pdf") and h["where"] == "p. 1" for h in r["hits"]), "a PDF's passage comes with its page")
    # pdftotext not there (or failing, or slow) is not kept as an empty PDF:
    # the next search reads it.
    fresh, path = tmp / "pdf-cache", os.environ["PATH"]
    os.environ["PATH"] = str(tmp / "no-such-bin")
    try:
        gone = search._pdf_pages(v / "human" / "Studies" / "RTA reading.pdf", fresh, {"until": float("inf")})
    finally:
        os.environ["PATH"] = path
    back = search._pdf_pages(v / "human" / "Studies" / "RTA reading.pdf", fresh, {"until": float("inf")})
    check(gone == [] and (not shutil.which("pdftotext") or any("Shortlist" in p for p in back)),
          f"a PDF pdftotext could not read is read again next time, not cached as empty ({back[:1]})")
    # One pdftotext fails on, or is slow with: not read again at every
    # search, and never past the search's budget (2026-12-09 review).
    if os.name == "posix":
        fake = tmp / "slowbin"
        fake.mkdir()
        (fake / "pdftotext").write_text('#!/bin/sh\necho x >> "$TRIES"\n[ -n "$SLOW" ] && exec sleep 30\nexit 1\n')
        (fake / "pdftotext").chmod(0o755)
        tries = tmp / "tries"
        os.environ.update(PATH=str(fake) + os.pathsep + path, TRIES=str(tries))
        try:
            bad = v / "human" / "Studies" / "broken.pdf"
            bad.write_bytes(b"%PDF-1.4 broken")
            a = search._pdf_pages(bad, fresh, {"until": float("inf")})
            b = search._pdf_pages(bad, fresh, {"until": float("inf")})
            n = len(tries.read_text().split())
            os.environ["SLOW"] = "1"
            slow = v / "human" / "Studies" / "slow.pdf"
            slow.write_bytes(b"%PDF-1.4 slow")
            t0 = time.monotonic()
            c = search._pdf_pages(slow, fresh, {"until": time.monotonic() + 1.5})
            took = time.monotonic() - t0
        finally:
            os.environ["PATH"] = path
            os.environ.pop("SLOW", None)
        check(a == b == [] and n == 1, f"a PDF pdftotext fails on is not read again at the next search ({n} reads)")
        check(c == [] and took < 10, f"…a slow one is given up within the search's budget ({took:.1f} s)")
        bad.unlink()
        slow.unlink()
    check(r["withheld"].get("private") == 1 and r["withheld"].get("name") == 1 and r["withheld"].get("type") == 1,
          f"what was withheld is counted, never named ({r['withheld']})")

    w = search.read(v, on, "human/Studies/Reflexive thematic analysis.md", cache)
    check(w.get("complete") and "[line 1]" in w["text"] and "Braun and Clarke" in w["text"], "a file is read whole, with its lines")
    check(search.read(v, on, "human/Personal/diary.md", cache).get("error") == "in a folder that is switched off",
          "…never one in a folder switched off")
    check(search.read(v, on, "human/Daily/2026-10-13.md", cache).get("error") == "private", "…never a private note")
    check(search.read(v, on, "human/_Secrets/shortlist.md", cache).get("error") == "never shared", "…never _Secrets")
    check(search.read(v, on, "../../etc/passwd", cache).get("error") == "not a file in the vault", "…never outside the vault")

    # User-only full-text search (Ctrl+O ? <words>): includes private notes,
    # private callouts and personal folders, skips agents/longhand.
    (v / "agents" / "longhand" / "daily").mkdir(parents=True)
    (v / "agents" / "longhand" / "daily" / "2026-10-12.md").write_text("shortlist in agent log\n")
    mine = search.find_mine(v, "shortlist", daily_dir="human/Daily", agent_dir="agents/longhand")
    mine_paths = {h["path"] for h in mine}
    mine_texts = " ".join(h["text"] for h in mine)
    check("human/Daily/2026-10-13.md" in mine_paths and "privately" in mine_texts and "secretly" in mine_texts,
          f"find_mine includes private notes and callouts ({sorted(mine_paths)})")
    check("human/Personal/diary.md" in mine_paths, "find_mine searches folders switched off for the agent too")
    check(not any(p.startswith("agents/longhand") for p in mine_paths), "find_mine skips the agent folder")
    d12 = next(h for h in mine if h["path"] == "human/Daily/2026-10-12.md")
    check(d12["date"] == "2026-10-12" and d12["line"] == 3 and "Research Proficiency" in d12["heading"],
          f"find_mine returns daily stamp, 1-based line, and section heading ({d12})")


STUB = """#!/usr/bin/env python3
import json, os, sys
d = os.environ["STUB_DIR"]
args = sys.argv[1:]
if args[:1] != ["run"]:
    sys.exit(0)
n = len([f for f in os.listdir(d) if f.startswith("call-")])
json.dump({"argv": args, "stdin": sys.stdin.read()}, open(os.path.join(d, f"call-{n}.json"), "w"))
if n == 0:
    reply = {"reply": "", "knowledge": [], "search": [{"words": "shortlist supervisors"}], "read": []}
elif n == 1:
    reply = {"reply": "", "knowledge": [], "search": [], "read": [{"file": "human/Daily/2026-10-12.md"}]}
else:
    reply = {"reply": "You wrote it in human/Daily/2026-10-12.md line 3.", "knowledge": [], "search": [], "read": []}
print(json.dumps({"type": "text", "sessionID": "ses_s", "part": {"type": "text", "text": "```json\\n" + json.dumps(reply) + "\\n```"}}))
"""


def end_to_end(tmp: pathlib.Path) -> None:
    v = vault_at(tmp / "e2e")
    cfgdir = tmp / "config"
    (cfgdir / "longhand").mkdir(parents=True)
    cfg = cfgdir / "longhand" / "config.json"
    cfg.write_text(json.dumps({"vault": str(v), "daily": {"dir": "human/Daily", "format": "YYYY-MM-DD"}, "horizon": "2000-01-01",
                               "agentDir": "agents/longhand", "model": "stub/m"}))
    (v / "human" / "Daily" / f"{dt.date.today().isoformat()}.md").write_text("A plain day.\n")
    bindir = tmp / "bin"
    bindir.mkdir()
    (bindir / "opencode").write_text(STUB)
    (bindir / "opencode").chmod(0o755)
    stub = tmp / "stub"
    stub.mkdir()
    env = dict(os.environ, LONGHAND_CONFIG=str(cfg), XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(cfgdir),
               STUB_DIR=str(stub), PATH=f"{bindir}{os.pathsep}{os.environ['PATH']}")
    r = subprocess.run([sys.executable, str(AGENT), "day", "--message", "where did I write about the shortlist?"],
                       capture_output=True, text=True, env=env)
    assert r.returncode == 0, r.stderr
    calls = [json.loads(f.read_text()) for f in sorted(stub.glob("call-*.json"))]
    check(len(calls) == 3, f"search, then read, then the answer: three runs, one session ({len(calls)})")
    check("# What you may search" in calls[0]["stdin"] and "`human/Daily`" in calls[0]["stdin"]
          and "`human/Personal`" not in calls[0]["stdin"], "the first message names the folders it may search")
    second = calls[1]["argv"][-1]
    check("## Searched for “shortlist supervisors”" in second and "`human/Daily/2026-10-12.md` line 3" in second
          and "secretly" not in second and "Withheld by the student's rules" in second,
          "the search's passages come back with their file and line; what was withheld is said, not shown")
    third = calls[2]["argv"][-1]
    check("## `human/Daily/2026-10-12.md` — whole" in third and "ask again if you must (2 more at most)" in third,
          "a file asked for is read whole, and the round says how many more it may ask (four in all, since slice 5)")
    shown = [x[len("status: "):] for x in r.stderr.splitlines() if x.startswith("status: ")]
    check(shown[0] == "thinking" and "thinking · step 2" in shown and "thinking · step 3" in shown
          and not shown[-1].endswith("step 4"),
          f"each pass after a lookup says which step it is; three passes, three steps ({shown})")
    check("for everything still missing in one reply" in third,
          "the round asks for what is still missing at once, not one thing a round (2026-11-22)")
    st = json.loads(next((v / "agents/longhand/daily").glob("*.json")).read_text())
    turn = st["day"]["turns"][-1]
    check(turn["text"].startswith("You wrote it in") and turn["searched"][0]["hits"][0]["path"] == "human/Daily/2026-10-12.md"
          and turn["files"][0]["path"] == "human/Daily/2026-10-12.md", "the answer keeps what was searched and read")


def horizon(tmp: pathlib.Path) -> None:
    """The agent's horizon (docs/files.md, 2026-10-26): daily notes from
    before it are held back like private ones; unset, it is the first day
    the agent kept, or today on a vault it never ran in."""
    print("-- the horizon")
    tmp = tmp / "horizon"
    tmp.mkdir()
    v = vault_at(tmp)
    cache = tmp / "cache"
    hide = lambda rel: rel.startswith("human/Daily/2026-10-12")
    r = search.search(v, {"human/Daily": True}, "shortlist", cache, hide=hide)
    check(all(h["path"] != "human/Daily/2026-10-12.md" for h in r["hits"]) and r["withheld"].get("horizon") == 1,
          "a hidden day is not searched, and counted as held back")
    check(search.read(v, {"human/Daily": True}, "human/Daily/2026-10-12.md", cache, hide=hide).get("error")
          == "a day before the agent's horizon", "nor read whole")

    cfgdir = tmp / "config"
    cfg = cfgdir / "longhand" / "config.json"
    cfg.parent.mkdir(parents=True)
    cfg.write_text(json.dumps({"vault": str(v), "daily": {"dir": "human/Daily", "format": "YYYY-MM-DD"},
                               "agentDir": "agents/longhand"}))
    env = dict(os.environ, LONGHAND_CONFIG=str(cfg), XDG_STATE_HOME=str(tmp / "state"), XDG_CONFIG_HOME=str(cfgdir))

    def agent(*args):
        r = subprocess.run([sys.executable, str(AGENT), *args], capture_output=True, text=True, env=env)
        assert r.returncode == 0, r.stderr
        return json.loads(r.stdout)

    today = dt.date.today().isoformat()
    h = agent("horizon")
    check(h["horizon"] == today and not h["set"] and h["before"] == 3,
          f"a vault the agent never ran in: the horizon is today, every earlier day behind it ({h})")
    check(agent("search", "--words", "shortlist")["withheld"].get("horizon") == 3, "and search holds them all back")
    kept = v / "agents" / "longhand" / "daily"
    kept.mkdir(parents=True)
    (kept / "2026-10-13.json").write_text("{}")
    (kept / "2026-10-20.json").write_text("{}")
    h = agent("horizon")
    check(h["horizon"] == "2026-10-13" == h["default"] and h["before"] == 1,
          f"unset, it is the first day the agent kept ({h})")
    hits = agent("search", "--words", "shortlist supervisors")["hits"]
    check(not any(x["path"] == "human/Daily/2026-10-12.md" for x in hits), "the day before it is not found")
    (cfg.parent / "settings.json").write_text(json.dumps({"horizon": "2026-10-01"}))
    h = agent("horizon")
    check(h["horizon"] == "2026-10-01" and h["set"] and h["default"] == "2026-10-13" and h["before"] == 0,
          f"set in Settings, it wins ({h})")
    check(any(x["path"] == "human/Daily/2026-10-12.md" for x in agent("search", "--words", "shortlist supervisors")["hits"]),
          "and a day after it is found again")
    # A day's attachments (`<date>.assets/`) are that day's (2026-12-09):
    # behind the horizon, they are neither searched nor read.
    (v / "human" / "Daily" / "2026-09-20.assets").mkdir(parents=True)
    (v / "human" / "Daily" / "2026-09-20.assets" / "scan.md").write_text("The ATTACHED-SHORTLIST of supervisors.\n")
    (v / "human" / "Daily" / "2026-10-12.assets").mkdir(parents=True)
    (v / "human" / "Daily" / "2026-10-12.assets" / "scan.md").write_text("The ATTACHED-SHORTLIST of supervisors.\n")
    found = [x["path"] for x in agent("search", "--words", "ATTACHED-SHORTLIST")["hits"]]
    check(found == ["human/Daily/2026-10-12.assets/scan.md"],
          f"a day's attachments before the horizon are not searched, those after it are ({found})")
    hide = agent_module().horizon_hide({"vault": str(v), "daily": {"dir": "human/Daily", "format": "YYYY-MM-DD"},
                                        "agentDir": "agents/longhand", "horizon": "2026-10-01"})
    check(hide("human/Daily/2026-09-20.assets/scan.md") and hide("human/Daily/2026-09-20.md")
          and not hide("human/Daily/2026-10-12.assets/scan.md") and not hide("human/Studies/2026-09-20.md"),
          "…nor read: the horizon hides every file of the day in the daily folder, and nothing outside it")
    # A day marked private keeps its attachments back too.
    (v / "human" / "Daily" / "2026-10-14.md").write_text("---\nagent: false\n---\nMine.\n")
    (v / "human" / "Daily" / "2026-10-14.assets").mkdir(parents=True)
    (v / "human" / "Daily" / "2026-10-14.assets" / "scan.md").write_text("A PRIVATE-SCAN.\n")
    check(hide("human/Daily/2026-10-14.assets/scan.md") and agent("search", "--words", "PRIVATE-SCAN")["hits"] == [],
          "a private day's attachments are neither searched nor read")


def agent_module():
    import importlib.machinery
    import importlib.util
    loader = importlib.machinery.SourceFileLoader("longhand_agent", str(AGENT))
    spec = importlib.util.spec_from_loader("longhand_agent", loader)
    la = importlib.util.module_from_spec(spec)
    loader.exec_module(la)
    return la


def guard(tmp: pathlib.Path) -> None:
    """The runner writes nothing under the notes root but in the agent's own
    folder (docs/files.md, 2026-10-26); the notes root is `notes`, else the
    daily notes' nesting folder."""
    print("-- the write guard")
    la = agent_module()
    v = tmp / "guard"
    cfg = {"vault": str(v), "daily": {"dir": "human/Daily"}, "agentDir": "agents/longhand"}
    paths = la.Paths(cfg, dt.date.today())

    def refused(rel):
        try:
            la.guard_write(paths, v / rel)
            return False
        except la.Fail:
            return True
    check(la.notes_root(cfg) == "human" and la.notes_root(dict(cfg, notes="notes/")) == "notes"
          and la.notes_root(dict(cfg, daily={"dir": "Daily"})) == "", "the notes root: nested daily folder, or `notes`")
    check(refused("human/Daily/2026-10-26.md") and refused("human/Studies/x.md"), "nothing under the notes is written")
    check(not refused("agents/longhand/daily/x.json") and not refused("projects/x/doc.pdf"), "the agent's places still are")
    flat = la.Paths(dict(cfg, daily={"dir": "Daily"}), dt.date.today())
    paths = flat
    check(refused("Daily/x.md") and not refused("projects/x/doc.pdf"),
          "notes that are the vault itself keep the daily folder's rule only")


def private_boxes(tmp: pathlib.Path) -> None:
    """Boxes the agent may not see (2026-10-27): in a private block, on a
    private day, before the horizon. The dashboard's list has them, marked;
    what the agent is given never does."""
    print("-- private boxes")
    import importlib.machinery
    import importlib.util
    loader = importlib.machinery.SourceFileLoader("longhand_agent_b", str(AGENT))
    spec = importlib.util.spec_from_loader("longhand_agent_b", loader)
    la = importlib.util.module_from_spec(spec)
    loader.exec_module(la)
    v = tmp / "boxes"
    day = v / "human" / "Daily"
    day.mkdir(parents=True)
    today = dt.date.today()
    (day / f"{today.isoformat()}.md").write_text("- [ ] out loud\n\n> [!private]\n> - [ ] therapy on friday\n")
    (day / f"{(today - dt.timedelta(days=1)).isoformat()}.md").write_text("---\nagent: false\n---\n- [ ] on a private day\n")
    (day / f"{(today - dt.timedelta(days=2)).isoformat()}.md").write_text("- [ ] before the horizon\n")
    cfg = {"vault": str(v), "daily": {"dir": "human/Daily", "format": "YYYY-MM-DD"}, "agentDir": "agents/longhand",
           "horizon": (today - dt.timedelta(days=1)).isoformat()}
    mine = {b["title"]: b["private"] for b in la.outcomes(cfg, days=30)}
    check(mine == {"out loud": False, "therapy on friday": True, "on a private day": True, "before the horizon": True},
          f"the dashboard's list has every box, the private ones marked ({mine})")
    theirs = [b["title"] for b in la.outcomes(cfg, days=30, visible_only=True)]
    check(theirs == ["out loud"], f"what the agent is given has none of them ({theirs})")


def find_mine(tmp: pathlib.Path) -> None:
    """The switcher's `? words` (2026-11-28, the switcher pass): what a line
    draws, accents aside; a file's best lines wherever they are; a header
    that never closes is a rule; a heading is a heading; a README in the
    daily folder is no day; the count of every matching line."""
    v = tmp / "find-vault"
    (v / "human" / "Daily").mkdir(parents=True)
    (v / "notes").mkdir(parents=True)
    (v / "notes" / "long.md").write_text(
        "read a chapter\nchapter to read\nread the chapter\nchapter later, then read\n\n" + "filler\n" * 30
        + "## Plan\n- [ ] read **chapter** two ^d12\n")
    (v / "notes" / "rule.md").write_text("---\nNo header here, a rule. Über alles.\n")
    (v / "notes" / "code.md").write_text("# Real heading\n```\n# not a heading\n```\nfencedword here\n#tag fencedword again\n")
    (v / "notes" / "links.md").write_text("see [[projects/thesis/Methods|the methods]] and [[Other note]] linkword\n")
    (v / "notes" / "wide.md").write_text("\t\t\t- " + "x " * 120 + "needle " + "y " * 40 + "\n")
    (v / "human" / "Daily" / "README.md").write_text("how dailies work: dailyword\n")
    (v / "human" / "Daily" / "2026-11-02.md").write_text("dailyword on a day\n")
    is_day = lambda s: len(s) == 10 and s[4] == "-"   # noqa: E731
    got = search.find_mine(v, "read chapter", daily_dir="human/Daily", is_day=is_day)
    longs = [h for h in got if h["path"] == "notes/long.md"]
    check(len(longs) == 3 and longs[0]["line"] == 37 and "read chapter two" == longs[0]["text"],
          f"an exact phrase low in a note comes first, drawn without its marks ({[(h['line'], h['text']) for h in longs]})")
    check(longs[0]["heading"] == "Plan", f"…under its heading ({longs[0]['heading']!r})")
    hits, total = search.find_mine_counted(v, "read chapter", daily_dir="human/Daily", is_day=is_day)
    check(total == 5, f"every matching line is counted, not only those shown ({total})")
    check([h["path"] for h in search.find_mine(v, "uber alles")] == ["notes/rule.md"],
          "a `---` with no end is a rule: the note is searched, accents aside")
    code = search.find_mine(v, "fencedword")
    check({h["heading"] for h in code} == {"Real heading"},
          f"a `#` in a code block or a #tag is no heading ({[h['heading'] for h in code]})")
    links = search.find_mine(v, "the methods other note linkword")
    check(len(links) == 1 and links[0]["text"] == "see the methods and Other note linkword",
          f"a link is found and shown by its name ({links})")
    wide = search.find_mine(v, "needle")
    check(len(wide) == 1 and "needle" in wide[0]["text"], f"a long indented line keeps the word in its snippet ({wide})")
    days = {h["path"]: h["date"] for h in search.find_mine(v, "dailyword", daily_dir="human/Daily", is_day=is_day)}
    check(days == {"human/Daily/README.md": "", "human/Daily/2026-11-02.md": "2026-11-02"},
          f"a note in the daily folder is a day only when its name is one ({days})")


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="search-test-"))
    units(tmp)
    end_to_end(tmp)
    horizon(tmp)
    guard(tmp)
    private_boxes(tmp)
    find_mine(tmp)
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
