"""Which Longhand this is, whether a newer one is out, and what changed
(tools/updates.py, 2026-11-29); the update chosen in the page
(tools/upkeep.py: start_app_update, app_update).

- Versions: v0.1.0 and a clone's v0.1.0-12-gabc read; newer by the three
  numbers only, so a clone ahead of the release is not behind it; a
  pre-release or a bare commit is never newer.
- Which: a release copy by its RELEASE file, a clone by `git describe`.
- The look: at most once a day, a failure silent and the day's look all
  the same, nothing asked with the daily look off (settings.json's
  updateCheck false) unless asked now; one GET, its headers only Accept
  and a User-Agent of "Longhand", nothing in the address (a local server
  of the test's own, an ephemeral port; never the network).
- The line: a newer release, until put away for that version.
- What's new once: after the version changed (or, with nothing seen yet,
  when app.old was another release), never on a first run, never twice.
- CHANGELOG.md: its sections read; the repo's has Unreleased first, then
  v0.1.0; `--changelog` prints a release's notes.
- The card's shape of a version's notes (outline): headline, groups,
  each item's point; the versions to step through (history).
- The update from the app: started in a session of its own, said as JSON
  at once, one at a time (a lock, a stale one let go); its end written
  before Longhand starts again, with its log, and why when it failed.

Run: python3 tests/test_updates.py
"""
import http.server
import io
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
TMP = pathlib.Path(tempfile.mkdtemp(prefix="longhand-updates-"))
os.environ["XDG_STATE_HOME"] = str(TMP / "state")
os.environ["XDG_CONFIG_HOME"] = str(TMP / "config")
os.environ.pop("LONGHAND_UPDATES_URL", None)
sys.path.insert(0, str(ROOT / "tools"))
import updates  # noqa: E402
import upkeep  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def fresh_state():
    for p in (updates.state_path(), updates.result_path()):
        p.unlink(missing_ok=True)
    (pathlib.Path(os.environ["XDG_CONFIG_HOME"]) / "longhand" / "settings.json").unlink(missing_ok=True)


def settings(data):
    path = pathlib.Path(os.environ["XDG_CONFIG_HOME"]) / "longhand" / "settings.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data))


def versions():
    check(updates.parse("v0.1.0") == (0, 1, 0, 0) and updates.parse("0.2") == (0, 2, 0, 0), "v0.1.0 and 0.2 read")
    check(updates.parse("v0.1.0-12-gabc1234") == (0, 1, 0, 12), "a clone's v0.1.0-12-gabc1234: twelve past v0.1.0")
    check(updates.parse("v0.2.0-rc1") is None and updates.parse("abc1234") is None and updates.parse("") is None,
          "a pre-release, a bare commit, nothing: no version")
    check(updates.newer("v0.2.0", "v0.1.0") and updates.newer("v0.1.1", "v0.1.0") and updates.newer("v1.0.0", "v0.9.9"),
          "newer by its numbers")
    check(not updates.newer("v0.1.0", "v0.1.0") and not updates.newer("v0.1.0", "v0.2.0"), "the same, or older: not newer")
    check(not updates.newer("v0.1.0", "v0.1.0-12-gabc1234"), "a clone ahead of the release is not behind it")
    check(updates.newer("v0.2.0", "v0.1.0-12-gabc1234"), "…and is told of the next release")
    check(not updates.newer("v0.2.0-rc1", "v0.1.0") and not updates.newer("v0.2.0", "abc1234"),
          "a pre-release, or a version unknown: never newer")
    check(updates.base("v0.1.0-12-gabc1234") == "v0.1.0" and updates.base("0.2") == "v0.2.0", "the release a version is of")


def which():
    copy = TMP / "app"
    copy.mkdir()
    (copy / "RELEASE").write_text("tag=v0.1.0\nsource=https://example.invalid\n")
    check(updates.installed(copy) == {"kind": "release", "version": "v0.1.0", "base": "v0.1.0"}, "a release copy: its RELEASE")
    clone = TMP / "clone"
    clone.mkdir()
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t",
               GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")

    def git(*a):
        subprocess.run(["git", "-C", str(clone), *a], env=env, capture_output=True, check=True, stdin=subprocess.DEVNULL)
    git("init", "-q")
    git("commit", "-q", "--allow-empty", "-m", "one")
    git("tag", "v0.3.0")
    git("commit", "-q", "--allow-empty", "-m", "two")
    got = updates.installed(clone)
    check(got["kind"] == "clone" and got["version"].startswith("v0.3.0-1-g") and got["base"] == "v0.3.0",
          f"a clone: git describe, compared by its newest tag ({got})")
    check(updates.installed(TMP / "nothing") == {"kind": "", "version": "", "base": ""}, "neither: unknown")


class Server(http.server.BaseHTTPRequestHandler):
    seen: list = []
    answer = b"{}"
    status = 200

    def do_GET(self):  # noqa: N802
        Server.seen.append((self.path, {k.lower(): v for k, v in self.headers.items()}))
        self.send_response(Server.status)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(Server.answer)

    def log_message(self, *a):
        pass


def looking():
    fresh_state()
    calls = []

    def fetcher(url):
        calls.append(url)
        return {"tag_name": "v9.0.0", "html_url": "https://example.invalid/v9", "body": "## Hi\n- one", "published_at": "2026-12-01T00:00:00Z"}
    now = 1_800_000_000.0
    st = updates.look(now=now, fetcher=fetcher)
    check(calls == [updates.LATEST] and st["latest"] == "v9.0.0" and st["checked"] == now and st["published"] == "2026-12-01",
          "never looked: GitHub's releases asked, once, and kept")
    updates.look(now=now + 3600, fetcher=fetcher)
    updates.look(now=now + 23 * 3600, fetcher=fetcher)
    check(len(calls) == 1, "within the day: not asked again")
    updates.look(now=now + 24 * 3600 + 1, fetcher=fetcher)
    check(len(calls) == 2, "a day later: asked")
    updates.look(now=now - 3600, fetcher=fetcher)
    check(len(calls) == 3, "a clock set back: asked (not a day of silence forever)")

    def broken(url):
        calls.append(url)
        raise OSError("offline")
    st = updates.look(now=now + 10 * 86400, fetcher=broken)
    check(st["latest"] == "v9.0.0" and st["error"].startswith("could not reach GitHub"), "a failure: silent, what was known kept")
    updates.look(now=now + 10 * 86400 + 60, fetcher=broken)
    check(len(calls) == 4, "…and it is the day's look: an offline laptop is not asked again every hour")
    updates.look(now=now + 12 * 86400, fetcher=lambda u: {"tag_name": "not-a-version"})
    check(updates.read_state()["latest"] == "v9.0.0", "an answer with no version in it changes nothing")

    settings({"updateCheck": False, "tickSound": True})
    n = len(calls)
    updates.look(now=now + 30 * 86400, fetcher=fetcher)
    check(len(calls) == n and not updates.enabled(), "the daily look off (updateCheck false): nothing asked, a month later")
    updates.look(now=now + 30 * 86400, fetcher=fetcher, force=True)
    check(len(calls) == n + 1, "…Check for Updates… asks all the same: the person asked")
    settings({"updateCheck": True})
    check(updates.enabled(), "on again")

    # The real request, to a server of the test's own: what goes out.
    fresh_state()
    srv = http.server.HTTPServer(("127.0.0.1", 0), Server)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        Server.answer = json.dumps([{"tag_name": "v0.4.0", "html_url": "https://example.invalid/v0.4.0", "body": "notes"},
                                    {"tag_name": "v0.3.0", "body": "older"}]).encode()
        os.environ["LONGHAND_UPDATES_URL"] = f"http://127.0.0.1:{srv.server_port}/repos/pedrosekine/longhand/releases?per_page=10"
        st = updates.look(now=time.time())
        path, headers = Server.seen[-1]
        check(st.get("latest") == "v0.4.0" and [r["tag"] for r in st.get("releases", [])] == ["v0.4.0", "v0.3.0"],
              "the request answered: the newest, and the releases with their notes")
        check(path == "/repos/pedrosekine/longhand/releases?per_page=10", f"nothing in the address but the releases asked for ({path})")
        check(updates.LATEST.endswith("/repos/pedrosekine/longhand/releases?per_page=10"), f"…GitHub's own the same ({updates.LATEST})")
        check(headers.get("user-agent") == "Longhand" and headers.get("accept") == "application/vnd.github+json",
              f"a User-Agent of Longhand, GitHub's Accept ({headers})")
        check(set(headers) <= {"host", "user-agent", "accept", "accept-encoding", "connection"},
              f"…and no other header: no version, no name, no identifier ({sorted(headers)})")
        Server.status = 500
        fresh_state()
        st = updates.look(now=time.time())
        check(st.get("error", "").startswith("could not reach GitHub") and "latest" not in st, "a server error: silent")
    finally:
        srv.shutdown()
        os.environ.pop("LONGHAND_UPDATES_URL", None)
        Server.status = 200


def the_line():
    fresh_state()
    root = TMP / "app"           # v0.1.0, which()'s
    updates.write_json(updates.state_path(), {"checked": time.time(), "latest": "v0.2.0", "notes": "n", "url": "u"})
    s = updates.status(root=root)
    check(s["newer"] and s["notice"] and s["notes"] == "n" and s["version"] == "v0.1.0", "v0.2.0 out over v0.1.0: the line")
    updates.remember(dismissed="v0.2.0")
    check(updates.status(root=root)["newer"] and not updates.status(root=root)["notice"], "put away for v0.2.0: no line")
    updates.remember(latest="v0.3.0")
    check(updates.status(root=root)["notice"], "…and v0.3.0 has its line again")
    updates.remember(latest="v0.1.0")
    s = updates.status(root=root)
    check(not s["newer"] and not s["notice"] and s["notes"] == "", "the newest already: nothing")


def several_behind():
    """A few versions behind: the card reads every one past this, not only
    the newest's (2026-11-30, v0.2.0 shown v0.2.2's notes and not v0.2.1's)."""
    answer = [{"tag_name": "v0.3.0-rc1", "prerelease": True, "body": "not yet"},
              {"tag_name": "v0.2.1", "body": "- sync", "published_at": "2026-11-30T08:00:00Z"},
              {"tag_name": "v0.2.2", "body": "- settings", "published_at": "2026-11-30T12:00:00Z", "html_url": "https://example.invalid/v0.2.2"},
              {"tag_name": "v0.2.0", "body": "- themes"},
              {"tag_name": "v0.4.0", "draft": True, "body": "a draft"},
              {"tag_name": "nightly", "body": "no version"}]
    kept = updates.releases(answer)
    check([r["tag"] for r in kept] == ["v0.2.2", "v0.2.1", "v0.2.0"], f"newest first; no pre-release, draft or non-version ({[r['tag'] for r in kept]})")
    check(updates.releases({"tag_name": "v0.2.2", "body": "x"})[0]["tag"] == "v0.2.2", "one release (releases/latest's answer) reads too")

    fresh_state()
    st = updates.look(now=1_900_000_000.0, fetcher=lambda u: answer)
    check(st["latest"] == "v0.2.2" and st["url"] == "https://example.invalid/v0.2.2" and st["notes"] == "- settings",
          "the newest released one is the update's")
    root = TMP / "app020"
    root.mkdir(exist_ok=True)
    (root / "RELEASE").write_text("tag=v0.2.0\n")
    s = updates.status(root=root)
    check(s["newer"] and s["behind"] == ["v0.2.2", "v0.2.1"], f"v0.2.0: two behind ({s['behind']})")
    check(s["notes"] == "## v0.2.2 — 2026-11-30\n\n- settings\n\n## v0.2.1 — 2026-11-30\n\n- sync",
          f"…each one's notes under its heading, newest first ({s['notes']!r})")
    (root / "RELEASE").write_text("tag=v0.2.1\n")
    s = updates.status(root=root)
    check(s["behind"] == ["v0.2.2"] and s["notes"] == "- settings", "one behind: its notes as they are, no heading")
    (root / "RELEASE").write_text("tag=v0.2.2\n")
    s = updates.status(root=root)
    check(not s["newer"] and s["behind"] == [] and s["notes"] == "", "the newest: nothing")
    # An updates.json from before the list: the newest's notes, as then.
    updates.write_json(updates.state_path(), {"checked": 1.0, "latest": "v0.2.2", "notes": "old", "url": "u"})
    (root / "RELEASE").write_text("tag=v0.2.0\n")
    s = updates.status(root=root)
    check(s["behind"] == ["v0.2.2"] and s["notes"] == "old", "kept before the list: the newest's notes alone")


def whats_new():
    text = "# What's new\n\n## Unreleased\n\n- soon\n\n## v0.2.0 — 2026-12-01\n\n- two\n- more\n\n## v0.1.0 — 2026-11-29\n\n- one\n"
    check(updates.section(text, "v0.2.0") == "- two\n- more" and updates.section(text, "0.1.0") == "- one"
          and updates.section(text, "Unreleased") == "- soon" and updates.section(text, "v0.9.0") == "",
          "CHANGELOG.md's sections, by version")
    root = TMP / "w" / "app"
    root.mkdir(parents=True)
    (root / "RELEASE").write_text("tag=v0.2.0\n")
    (root / "CHANGELOG.md").write_text(text)
    mine = updates.installed(root)
    check(updates.whats_new({}, mine, root) is None, "a first run (nothing seen, no copy before): no what's new")
    old = root.with_name("app.old")
    old.mkdir()
    (old / "RELEASE").write_text("tag=v0.1.0\n")
    check(updates.whats_new({}, mine, root) == {"version": "v0.2.0", "notes": "- two\n- more"},
          "updated from a Longhand before this (app.old was v0.1.0): what's new in v0.2.0")
    (old / "RELEASE").write_text("tag=v0.2.0\n")
    check(updates.whats_new({}, mine, root) is None, "…not when app.old was this same release")
    check(updates.whats_new({"seen": "v0.1.0"}, mine, root)["version"] == "v0.2.0", "seen v0.1.0, now v0.2.0: shown")
    check(updates.whats_new({"seen": "v0.2.0"}, mine, root) is None, "seen: not again")
    multi = "# What's new\n\n## v0.3.0 — 2026-12-03\n\n- three\n\n## v0.2.0 — 2026-12-01\n\n- two\n\n## v0.1.0 — 2026-11-29\n\n- one\n"
    (root / "CHANGELOG.md").write_text(multi)
    (root / "RELEASE").write_text("tag=v0.3.0\n")
    skipped = updates.whats_new({"seen": "v0.1.0"}, updates.installed(root), root)
    check(skipped is not None and "### v0.3.0" in skipped["notes"] and "- three" in skipped["notes"]
          and "### v0.2.0" in skipped["notes"] and "- two" in skipped["notes"] and "- one" not in skipped["notes"],
          f"skipping versions combines intermediate changelog sections ({skipped})")
    (root / "CHANGELOG.md").write_text(text)
    (root / "RELEASE").write_text("tag=v0.3.0\n")
    check(updates.whats_new({"seen": "v0.2.0"}, updates.installed(root), root) is None, "a version with no section: nothing to show")

    # Through the command, as the page asks.
    fresh_state()
    out = io.StringIO()
    sys.stdout, real = out, sys.stdout
    try:
        updates.main(["--seen", "v0.1.0", "--dismiss", "v0.5.0", "--json"])
    finally:
        sys.stdout = real
    st = updates.read_state()
    s = json.loads(out.getvalue())
    check(st.get("seen") == "v0.1.0" and st.get("dismissed") == "v0.5.0" and "version" in s and "whatsNew" in s,
          "`longhand version --seen … --dismiss … --json`: kept, and said as JSON")
    check("checked" not in st, "…and without --if-due or --check, GitHub is not asked")


def changelog():
    text = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    heads = [line for line in text.splitlines() if line.startswith("## ")]
    # Its shape, not its words, which every release changes (2026-11-29,
    # v0.2.0): Unreleased first (empty just after a release), then each
    # release, newest first, each with words.
    tags = [h[3:].split(" ")[0] for h in heads[1:]]
    check(heads[:1] == ["## Unreleased"] and "v0.1.0" in tags, f"CHANGELOG.md: Unreleased first, then the releases ({heads[:3]})")
    check(all(updates.parse(t) for t in tags) and [updates.parse(t) for t in tags] == sorted((updates.parse(t) for t in tags), reverse=True),
          f"…newest first ({tags})")
    check(all(updates.section(text, t) != "" for t in tags), "…each with words")
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "updates.py"), "--changelog", "v0.1.0"], capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, encoding="utf-8")
    check(r.returncode == 0 and r.stdout.strip() == updates.section(text, "v0.1.0"), "--changelog v0.1.0: the release's notes")
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "updates.py"), "--changelog", "v9.9.9"], capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, encoding="utf-8")
    check(r.returncode == 1 and "no section" in r.stderr, "…a version it has no section for: refused, saying so")


def laid_out():
    """The card's shape of a version's notes (2026-12-05, the update card):
    the headline, the groups, each item's bold point and the rest; notes
    written before it, or GitHub's own, drawn as they are."""
    o = updates.outline("Themes your way\n\n### Highlights\n- **One Esc closes it.** Wherever you are, `Esc`\n"
                        "  and `←` back.\n- **Swipe.** Two fingers.\n\n### Fixed\n- **Fonts:** one row a [family](https://x)\n"
                        "\n**Full Changelog**: https://x\n")
    check(o["title"] == "Themes your way", f"the line under the heading: the headline ({o['title']!r})")
    check([g["name"] for g in o["groups"]] == ["Highlights", "Fixed"] and o["count"] == 3, f"…its groups, every item counted ({o})")
    check(o["groups"][0]["items"][0] == {"lead": "One Esc closes it", "text": "Wherever you are, `Esc` and `←` back."},
          f"…an item's bold point, then the rest, its keys in backticks ({o['groups'][0]['items'][0]})")
    check(o["groups"][1]["items"][0] == {"lead": "Fonts", "text": "one row a family"}, f"…a colon after the point, a link's words ({o['groups'][1]['items'][0]})")
    old = updates.outline("- Swiping sideways over the **sidebar** switches\n  between Time and Files.\n- Two\n")
    check(old["title"] == "" and len(old["groups"]) == 1 and old["groups"][0]["name"] == ""
          and old["groups"][0]["items"][0] == {"lead": "", "text": "Swiping sideways over the sidebar switches between Time and Files."},
          f"notes from before: one group, items as they are ({old})")
    check(updates.outline("")["count"] == 0 and updates.outline(None)["groups"] == [], "no notes: nothing")
    text = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    seven = updates.outline(updates.section(text, "v0.7.0"))
    check(seven["title"] != "" and seven["groups"][0]["name"] == "Highlights" and 1 <= len(seven["groups"][0]["items"]) <= 3
          and all(i["lead"] for g in seven["groups"] for i in g["items"]),
          "CHANGELOG.md's v0.7.0 in the shape: a headline, up to three highlights first, a point on every item")

    # The versions to step through: past this one, as the look kept them, then CHANGELOG.md's up to it.
    fresh_state()
    st = {"releases": [{"tag": "v9.1.0", "url": "u91", "notes": "Later\n\n### New\n- **A.** a", "published": "2026-12-11"},
                       {"tag": "v9.0.0", "url": "u90", "notes": "- b", "published": "2026-12-10"}]}
    h = updates.history(st, "v0.7.0")
    tags = [x["tag"] for x in h]
    check(tags[:3] == ["v9.1.0", "v9.0.0", "v0.7.0"] and "v0.8.0" not in tags and "Unreleased" not in tags,
          f"history: the releases past this one, newest first, then this one's and before ({tags[:4]})")
    check(h[0]["newer"] and h[0]["title"] == "Later" and h[0]["url"] == "u91" and not h[0]["mine"], "…a newer one laid out, with its page")
    check(h[2]["mine"] and not h[2]["newer"] and h[2]["published"] == "2026-12-05" and h[2]["title"] == seven["title"],
          f"…the one installed marked, its date and headline from CHANGELOG.md ({h[2]['tag']}, {h[2]['published']})")
    check(len(h) <= updates.RELEASES_KEPT, "…at most the releases kept")
    os.environ["LONGHAND_INSTALLED"] = "v0.7.0"            # a CI checkout has no tags to say it
    try:
        st = updates.status({"latest": "v9.1.0", **st}, ROOT)
    finally:
        os.environ.pop("LONGHAND_INSTALLED", None)
    check([o["tag"] for o in st["outlines"]] == ["v9.1.0", "v9.0.0"] and st["outlines"][0]["groups"][0]["name"] == "New",
          "status: every version past this one laid out for the card")


def from_the_app():
    folder = upkeep.app_folder()
    started = []
    upkeep.spawn = lambda argv, **kw: started.append((argv, kw))
    out = io.StringIO()
    check(upkeep.start_app_update(out) == 0, "the update from the app starts")
    said = json.loads(out.getvalue().strip())
    argv, kw = started[-1]
    check(said == {"started": True, "log": str(folder / "update-app.log")}, f"…said at once as JSON, with its log ({said})")
    check(argv[1:] == [str(ROOT / "tools" / "upkeep.py"), "app-update"], f"…upkeep's app-update, in a process of its own ({argv})")
    detached = kw.get("start_new_session") if os.name != "nt" else bool(kw.get("creationflags"))
    check(detached and kw["stdin"] == subprocess.DEVNULL and kw["cwd"] == str(folder),
          "…a session of its own (it outlives the Longhand it quits), out of Longhand's folder")
    out = io.StringIO()
    check(upkeep.start_app_update(out) == 1 and "on its way" in out.getvalue() and len(started) == 1,
          "a second, while the first runs: refused")
    old = time.time() - upkeep.LOCK_STALE - 10
    os.utime(folder / upkeep.LOCK, (old, old))
    check(upkeep.start_app_update(io.StringIO()) == 0 and len(started) == 2, "a lock left by a run that died is let go")
    (folder / upkeep.LOCK).unlink()

    def boom(argv, **kw):
        raise OSError(2, "No such file")
    upkeep.spawn = boom
    out = io.StringIO()
    check(upkeep.start_app_update(out) == 1 and "did not start" in out.getvalue() and not (folder / upkeep.LOCK).exists(),
          "a process that does not start: said, the lock gone")

    # The run itself, with `longhand update` played: what it ends with.
    real = upkeep.update
    order = []

    steps = []

    def ok_update(out=None, ended=None):
        for name in ("fetch", "install"):
            upkeep.step(name)
            steps.append(updates.progress()["step"])
        print("Longhand updated: v0.1.0 → v0.2.0", file=out)
        ended(0, "v0.1.0", "v0.2.0")
        order.append(json.loads((folder / "update-result.json").read_text())["ok"])
        print("Longhand started again (in the menu bar)", file=out)
        return 0

    def refused(out=None, ended=None):
        print("longhand update: the checkout has changes of yours (x.py): commit them. Nothing changed.", file=out)
        ended(1, "abc", "abc")
        return 1

    def crash(out=None, ended=None):
        raise RuntimeError("disk full")
    try:
        upkeep.update = ok_update
        (folder / upkeep.LOCK).write_text("1\n")
        check(upkeep.app_update() == 0, "the run: done")
        res = json.loads((folder / "update-result.json").read_text())
        log = (folder / "update-app.log").read_text()
        check(order == [True], "…its end on the disk before Longhand starts again")
        check(res["ok"] and res["from"] == "v0.1.0" and res["to"] == "v0.2.0" and res["log"] == str(folder / "update-app.log"),
              f"…ok, from and to, and its log ({res})")
        check("v0.1.0 → v0.2.0" in log and "started again" in log, "…what it said, in the log")
        check(not (folder / upkeep.LOCK).exists(), "…the lock gone")
        check(steps == ["fetch", "install"] and updates.status()["progress"]["step"] == "install",
              f"…how far it got, as it went, for the card ({steps})")
        upkeep.step("restart")
        check(updates.progress()["step"] == "install", "…and nothing written once it is over")
        upkeep.spawn = lambda argv, **kw: None
        upkeep.start_app_update(io.StringIO())
        check(updates.progress() is None, "…a new update starts with no steps of the one before")
        (folder / upkeep.LOCK).unlink()
        upkeep.update = refused
        check(upkeep.app_update() == 1, "a refused update: 1")
        res = json.loads((folder / "update-result.json").read_text())
        check(not res["ok"] and res["why"].startswith("the checkout has changes of yours"), f"…and why, for the line ({res['why']})")
        updates_status = updates.last_update()
        check(updates_status and updates_status["ok"] is False, "…which `longhand version --json` says")
        sys.stdout, keep = io.StringIO(), sys.stdout
        try:
            updates.main(["--ack", "--json"])
        finally:
            sys.stdout = keep
        check(updates.last_update() is None, "…until it is seen (--ack)")
        upkeep.update = crash
        check(upkeep.app_update() == 1, "an update that stops on an error: 1")
        res = json.loads((folder / "update-result.json").read_text())
        check(not res["ok"] and "disk full" in res["why"] and "RuntimeError" in (folder / "update-app.log").read_text(),
              f"…said, and its trace in the log ({res['why']})")
    finally:
        upkeep.update = real
        upkeep.spawn = subprocess.Popen


def getting_ready():
    """How it updates (2026-12-09, Settings → Updates): the mode read; a
    newer release got ready in the background (its archive in the state
    folder, checked, kept apart), the update installing from it; a stale
    one let go; a clone's `git fetch`, the update a merge with nothing
    downloaded; the update on the way out only by the person's Quit with
    "install on quit", and not started again."""
    import tarfile
    fresh_state()
    check(updates.mode() == "tell", "how it updates: tell me, unless chosen")
    settings({"updateMode": "ready"})
    check(updates.mode() == "ready", "…get it ready, as chosen")
    settings({"updateMode": "sometimes"})
    check(updates.mode() == "tell", "…a word it does not know: tell me")

    keep = {k: getattr(upkeep, k) for k in ("release_copy", "run_install", "quit_running", "hosted", "reload_window",
                                             "ROOT", "spawn", "update", "kept_choices", "start_window")}
    env_keep = {k: os.environ.get(k) for k in ("LONGHAND_INSTALLED", "LONGHAND_ARCHIVE_URL")}
    try:
        # A release copy (the version pinned, as the page's test pins it).
        os.environ["LONGHAND_INSTALLED"] = "v0.1.0"
        upkeep.release_copy = lambda: True
        upkeep.hosted = lambda: False
        upkeep.quit_running = lambda: False
        upkeep.reload_window = lambda: None
        upkeep.kept_choices = lambda: []
        archives = TMP / "archives"
        archives.mkdir(exist_ok=True)

        def make(tag, good=True):
            src = TMP / f"src-{tag}" / f"longhand-{tag.lstrip('v')}" / "tools"
            src.mkdir(parents=True, exist_ok=True)
            if good:
                (src / "install").write_text("#!/bin/sh\n")
            else:
                (src / "readme").write_text("not a release\n")
            ext = "zip" if os.name == "nt" else "tar.gz"
            out = archives / f"{tag}.{ext}"
            if ext == "zip":
                import shutil
                shutil.make_archive(str(out)[:-4], "zip", src.parent.parent)
            else:
                with tarfile.open(out, "w:gz") as t:
                    t.add(src.parent, arcname=src.parent.name)
        make("v0.2.0")
        make("v0.4.0", good=False)
        os.environ["LONGHAND_ARCHIVE_URL"] = archives.as_uri() + "/{tag}.{ext}"
        updates.remember(latest="v0.1.0")
        out = io.StringIO()
        check(upkeep.prepare(out) == 0 and updates.ready() is None and "nothing to get ready" in out.getvalue(),
              "nothing newer: nothing got ready")
        updates.remember(latest="v0.2.0")
        check(updates.status()["ready"] is None, "a newer one seen, not ready yet")
        out = io.StringIO()
        check(upkeep.prepare(out) == 0, "got ready: " + out.getvalue().strip().replace(chr(10), " / "))
        got = updates.ready()
        check(got and got["tag"] == "v0.2.0" and got["kind"] == "release" and pathlib.Path(got["file"]).is_file()
              and pathlib.Path(got["file"]).parent == upkeep.ready_folder(),
              f"…its archive kept in the state folder's ready/, apart from the copy running ({got})")
        check(updates.status()["ready"]["tag"] == "v0.2.0" and updates.status()["mode"] == "tell",
              "…said by `longhand version --json`, with the mode")
        check(not (upkeep.app_folder() / upkeep.PREPARE_LOCK).exists(), "…its lock gone")
        out = io.StringIO()
        check(upkeep.prepare(out) == 0 and "ready already" in out.getvalue(), "asked again: ready already, nothing downloaded")

        # The update takes it: the installer told to install from it.
        seen = []

        def installed_from(argv, env=None):
            seen.append(dict(env or {}))
            return 0, ""
        upkeep.run_install = installed_from
        # On Windows install.ps1 runs in a window of its own once this ends.
        upkeep.start_window = lambda argv, env, cwd, log=None: seen.append(dict(env))
        said = []
        upkeep.update_release(said.append, None)
        check(seen and seen[-1].get("LONGHAND_TARBALL") == got["file"] and seen[-1].get("LONGHAND_VERSION") == "v0.2.0",
              "the update installs from what was got ready, with nothing to download")
        check(any("got ready earlier" in line for line in said), "…and says so")
        if os.name == "nt":
            check(updates.ready() is not None, "…kept for install.ps1, which runs once this ends (let go of once stale)")
            upkeep.clear_ready()
        else:
            check(updates.ready() is None and not upkeep.ready_folder().exists(), "…which is let go of once installed")

        # Not a release, or a newer one since.
        updates.remember(latest="v0.4.0")
        out = io.StringIO()
        check(upkeep.prepare(out) == 1 and updates.ready() is None and "not a release" in out.getvalue(),
              "an archive that is not a release of Longhand's: refused, nothing ready")
        updates.remember(latest="v0.2.0")
        upkeep.prepare(io.StringIO())
        updates.remember(latest="v0.3.0")
        check(updates.ready() is None and updates.status()["ready"] is None, "a newer release since: what was ready is not")
        upkeep.tidy_ready()
        check(not updates.ready_path().exists() and not upkeep.ready_folder().exists(), "…and goes at the next update")
        # A lock is held while the process it names runs (2026-12-09: until
        # then its age alone, half an hour, counted).
        dead = subprocess.Popen([sys.executable, "-c", "pass"])
        dead.wait()
        check(updates.alive(os.getpid()) and not updates.alive(dead.pid) and not updates.alive(0),
              "a process running is alive, one that ended is not")
        if os.name != "nt":
            check(updates.alive(1), "…someone else's (pid 1, not ours to signal) is alive too")
        lock = upkeep.app_folder() / upkeep.LOCK
        prep = upkeep.app_folder() / upkeep.PREPARE_LOCK
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text(f"{dead.pid}\n")
        prep.write_text(f"{dead.pid}\n")
        check(not upkeep.update_running() and not updates.preparing(),
              "a lock whose process ended: nothing on its way, at once (a Longhand quit mid-download)")
        lock.write_text("")
        check(updates.lock_held(lock), "…one naming no process (an older one): its age alone")
        os.utime(lock, (time.time() - 3600, time.time() - 3600))
        check(not updates.lock_held(lock), "…and old: let go of")
        prep.unlink()

        # An update on its way: nothing got ready beside it (it would take
        # the folder away under the download).
        updates.remember(latest="v0.2.0")
        lock.write_text(f"{os.getpid()}\n")
        out = io.StringIO()
        check(upkeep.prepare(out) == 1 and updates.ready() is None and "an update is on its way" in out.getvalue(),
              f"an update on its way: nothing got ready beside it ({out.getvalue().strip()!r})")
        lock.unlink()
        check(upkeep.prepare(io.StringIO()) == 0 and updates.ready() is not None, "…once it has ended, got ready")
        # Another process getting one ready: an update's clear_ready leaves
        # what it downloads into.
        prep.write_text(f"{os.getpid()}\n")
        upkeep.clear_ready()
        check(updates.ready() is not None and upkeep.ready_folder().is_dir(),
              "an update that ends while another gets one ready: its folder left to it")
        prep.unlink()
        upkeep.clear_ready()
        check(updates.ready() is None and not upkeep.ready_folder().exists(), "…and let go of once it is not")

        # An archive cut short, or spoilt: not a release (the gzip stream's
        # or the zip's own checksums), so never kept as ready.
        good = next(archives.glob("v0.2.0.*"))
        whole = good.read_bytes()
        check(upkeep.a_release(good), "a whole archive: a release")
        short = TMP / f"short{good.suffix}"
        short.write_bytes(whole[: len(whole) - 12])
        check(not upkeep.a_release(short), "…cut short: not")
        spoilt = TMP / f"spoilt{good.suffix}"
        at = len(whole) // 2
        spoilt.write_bytes(whole[:at] + bytes([whole[at] ^ 0xFF]) + whole[at + 1:])
        check(not upkeep.a_release(spoilt), "…a byte spoilt: not")

        updates.remember(latest="v0.5.0")
        out = io.StringIO()
        check(upkeep.prepare(out) == 1 and "could not be downloaded" in out.getvalue(), "offline (no archive): said, nothing ready")

        # On the way out: only with install on quit, something ready, no update that failed unseen.
        updates.remember(latest="v0.2.0")
        upkeep.prepare(io.StringIO())
        started = []
        upkeep.spawn = lambda argv, **kw: started.append(argv)
        settings({"updateMode": "ready"})
        check(not upkeep.after_quit(4242) and not started, "quitting with get it ready: nothing installed on the way out")
        settings({"updateMode": "quit"})
        updates.write_json(updates.result_path(), {"ok": False, "why": "disk full"})
        check(not upkeep.after_quit(4242) and not started, "…install on quit, but the last update failed unseen: not tried again")
        updates.result_path().unlink()
        check(upkeep.after_quit(4242) and started and started[-1][-3:] == ["app-update", "--after-quit", "4242"],
              f"…install on quit: the update started, to wait for Longhand to end ({started[-1][-3:] if started else None})")
        (upkeep.app_folder() / upkeep.LOCK).unlink(missing_ok=True)
        ran = []

        def played(out=None, ended=None, restart=True):
            ran.append(restart)
            ended(0, "v0.1.0", "v0.2.0")
            return 0
        upkeep.update = played
        dead = subprocess.Popen([sys.executable, "-c", "pass"])
        dead.wait()
        check(upkeep.app_update(dead.pid) == 0 and ran == [False], "…it runs once Longhand has ended, and does not start it again")
        check("as Longhand quit" in (upkeep.app_folder() / upkeep.APP_LOG).read_text(), "…said so in its log")
        upkeep.update = keep["update"]
        upkeep.clear_ready()

        # A clone: `git fetch`, and the update a merge.
        os.environ.pop("LONGHAND_INSTALLED", None)
        upkeep.release_copy = lambda: False
        genv = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t",
                    GIT_COMMITTER_EMAIL="t@t", GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")

        def g(where, *a):
            return subprocess.run(["git", "-C", str(where), *a], env=genv, capture_output=True, text=True, check=True,
                                  stdin=subprocess.DEVNULL).stdout.strip()
        origin = TMP / "origin"
        origin.mkdir()
        g(origin, "init", "-q", "-b", "main")
        g(origin, "commit", "-q", "--allow-empty", "-m", "one")
        g(origin, "tag", "v0.1.0")
        mine = TMP / "mine"
        subprocess.run(["git", "clone", "-q", str(origin), str(mine)], env=genv, check=True, capture_output=True)
        g(origin, "commit", "-q", "--allow-empty", "-m", "two")
        g(origin, "tag", "v0.2.0")
        upkeep.ROOT = mine
        os.environ.update({k: genv[k] for k in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM")})
        updates.remember(latest="v0.2.0")
        before = g(mine, "rev-parse", "HEAD")
        # Typed while the update chosen in Longhand is on its way: refused.
        lock = upkeep.app_folder() / upkeep.LOCK
        lock.write_text(f"{os.getpid()}\n")
        said = io.StringIO()
        check(upkeep.update(out=said) == 1 and "on its way already" in said.getvalue()
              and g(mine, "rev-parse", "HEAD") == before,
              f"`longhand update` typed while one from the app runs: refused, nothing changed ({said.getvalue().strip()!r})")
        lock.unlink()
        out = io.StringIO()
        check(upkeep.prepare(out) == 0, f"a clone got ready: {out.getvalue().strip()}")
        got = updates.ready(updates.installed(mine))
        check(got and got["kind"] == "clone" and got["commit"] == g(origin, "rev-parse", "HEAD")
              and g(mine, "rev-parse", "HEAD") == before, "…fetched, the checkout as it was")
        said = io.StringIO()
        upkeep.update(out=said)
        check(g(mine, "rev-parse", "HEAD") == got["commit"] and "got ready earlier" in said.getvalue()
              and "git merge --ff-only" in said.getvalue(), "the update a merge of what was fetched, nothing downloaded")
        check(updates.ready(updates.installed(mine)) is None and not updates.ready_path().exists(), "…and let go of")
    finally:
        for k, v in keep.items():
            setattr(upkeep, k, v)
        for k, v in env_keep.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        os.environ.pop("GIT_CONFIG_GLOBAL", None)
        os.environ.pop("GIT_CONFIG_NOSYSTEM", None)
        settings({})
        upkeep.clear_ready()


def main() -> int:
    versions()
    which()
    looking()
    the_line()
    several_behind()
    whats_new()
    changelog()
    laid_out()
    from_the_app()
    getting_ready()
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
