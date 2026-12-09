#!/usr/bin/env python3
"""updates — which Longhand this is, whether a newer one is out, and what
changed (2026-11-29; README → Updates, docs/install.md).

Until then nothing in Longhand said a new version existed: `longhand
update` in a terminal was the only way, and only for someone who thought
to type it. And what had changed was in commit messages, written for the
one who wrote them.

  longhand version                  "Longhand v0.1.0", and the newer one when one was seen
  longhand version --json           all of it, as the page and the menu read it (nothing is asked)
  longhand version --json --if-due  …after asking GitHub, when the daily look is on and a day has passed
  longhand version --json --check   …after asking GitHub now (Check for Updates…), on or off
  longhand version --seen V         what's new in V was shown: not again
  longhand version --dismiss V      the line about V goes, until a newer one
  longhand version --ack            the last update's end was said
  tools/updates.py --changelog V    CHANGELOG.md's section for V, as a release's notes
                                    (docs/install.md → Making a release)

What is asked, and what is not. The look is one GET of
https://api.github.com/repos/pedrosekine/longhand/releases?per_page=10,
GitHub's newest releases: no version, no name, no identifier in it; a
User-Agent of "Longhand" (GitHub refuses a request without one) and the
Accept header GitHub documents. The newest published one (not a draft,
not a pre-release) is the one an update takes, as the one-line install's
`releases/latest`; the others are there for their notes, so someone a
few versions behind reads every version they are missing, not only the
newest's (2026-11-30: v0.2.0 was shown v0.2.2's alone, and v0.2.1's
notes were nowhere). At most once a day (`DAY`), and
never when `updateCheck` is false in settings.json (Settings → Updates);
"Check for Updates…" asks when the person asks, on or off. A failure is
silent and counts as the day's look: an offline laptop is not asked
again every hour. What it answered is kept in the state folder's
updates.json, with what was seen and dismissed.

Which Longhand this is (`installed`): a copy the one-line install made
has a RELEASE file (`tag=v0.1.0`); a git clone says `git describe
--tags` (v0.1.0-12-gabc1234: twelve commits past v0.1.0). A clone is
compared by its newest tag (the part before the commits): a developer
twelve commits past v0.1.0 is not told v0.1.0 is out, and is told of
v0.2.0 once it is, as anyone (the update there is `git pull --ff-only`,
which `longhand update` runs).

What's new, once: the first time the page opens after the installed
version changed (a clone: its newest tag), the CHANGELOG.md section of
that version, which is local. The version shown is kept as `seen`. With
no `seen` yet (the first run, or the update from a Longhand before this
file), it is shown only when the copy before this one (app.old, which an
update keeps) was another release: a new person is not greeted by a
changelog over their first questions.
"""
from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPO = "pedrosekine/longhand"
LATEST = f"https://api.github.com/repos/{REPO}/releases?per_page=10"
RELEASES = f"https://github.com/{REPO}/releases"
DAY = 24 * 3600
TIMEOUT = 6                 # seconds: a look that takes longer is a look that failed
NOTES_KEPT = 12000          # characters of a release's notes kept in updates.json
RELEASES_KEPT = 10          # releases kept with their notes: what someone that far behind reads


def config_home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or pathlib.Path.home() / ".config")


def state_home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local" / "state")


def state_path() -> pathlib.Path:
    return state_home() / "longhand" / "updates.json"


def result_path() -> pathlib.Path:
    """What the last update from the app ended with (upkeep.app_update)."""
    return state_home() / "longhand" / "update-result.json"


def latest_url() -> str:
    """GitHub's answer, or a stand-in for it (LONGHAND_UPDATES_URL, the
    tests' file:// or local server, which may answer one release as
    `releases/latest` does): never another address in use."""
    return os.environ.get("LONGHAND_UPDATES_URL") or LATEST


# ------------------------------------------------------------ versions


VERSION = re.compile(r"^v?(\d+)\.(\d+)(?:\.(\d+))?(?:-(\d+)-g[0-9a-f]+)?(?:-dirty)?$")


def parse(tag: str) -> tuple[int, int, int, int] | None:
    """v0.1.0 → (0, 1, 0, 0); a clone's v0.1.0-12-gabc1234 → (0, 1, 0, 12).
    None for what is not a version (a pre-release's v0.2.0-rc1, a bare
    commit): never newer, never older."""
    m = VERSION.match((tag or "").strip())
    if not m:
        return None
    return int(m.group(1)), int(m.group(2)), int(m.group(3) or 0), int(m.group(4) or 0)


def newer(latest: str, mine: str) -> bool:
    """Whether the release `latest` is past `mine`: by the release's three
    numbers, so commits past a tag do not count (a clone ahead of the
    release is not behind it)."""
    a, b = parse(latest), parse(mine)
    return bool(a and b and a[:3] > b[:3])


def base(tag: str) -> str:
    """The release a version is of: v0.1.0-12-gabc1234 → v0.1.0."""
    p = parse(tag)
    if not p:
        return ""
    return f"v{p[0]}.{p[1]}.{p[2]}"


def _git(root: pathlib.Path, *args: str) -> str:
    try:
        r = subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True, timeout=5,
                           stdin=subprocess.DEVNULL, encoding="utf-8", errors="replace")
    except (OSError, subprocess.SubprocessError):
        return ""
    return r.stdout.strip() if r.returncode == 0 else ""


def release_tag(root: pathlib.Path) -> str:
    try:
        for line in (root / "RELEASE").read_text(encoding="utf-8").splitlines():
            if line.startswith("tag="):
                return line[4:].strip()
    except OSError:
        pass
    return ""


def installed(root: pathlib.Path = ROOT) -> dict:
    """This Longhand: `kind` release (the one-line install's copy) or clone
    (git), `version` as it is said, `base` the release it is compared by.
    LONGHAND_INSTALLED says it instead, as a release's tag: the page's test
    pins it, since a CI checkout has no tags and its clone said only a
    commit (2026-11-29)."""
    pinned = os.environ.get("LONGHAND_INSTALLED", "").strip()
    if pinned:
        return {"kind": "release", "version": pinned, "base": base(pinned)}
    if (root / "RELEASE").is_file() and not (root / ".git").exists():
        tag = release_tag(root)
        return {"kind": "release", "version": tag, "base": base(tag)}
    if (root / ".git").exists():
        said = _git(root, "describe", "--tags") or _git(root, "rev-parse", "--short", "HEAD")
        return {"kind": "clone", "version": said, "base": base(said) or base(_git(root, "describe", "--tags", "--abbrev=0"))}
    return {"kind": "", "version": "", "base": ""}


# ------------------------------------------------------------ the state


def read_state() -> dict:
    try:
        data = json.loads(state_path().read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def write_json(path: pathlib.Path, data: dict) -> None:
    """Whole or not at all: the page and the menu read it as it changes."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=path.name + ".", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=1, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def enabled() -> bool:
    """The daily look: on unless Settings turned it off (`updateCheck`
    false in settings.json, the page's own file)."""
    try:
        data = json.loads((config_home() / "longhand" / "settings.json").read_text(encoding="utf-8"))
        return not (isinstance(data, dict) and data.get("updateCheck") is False)
    except (OSError, ValueError):
        return True


# How Longhand updates (2026-12-09, Settings → Updates; the choice left over
# from the update card): "tell" says a newer one under the date and waits
# for the person, as before; "ready" gets it in the background once the
# look has seen it (a release's archive kept in the state folder, a
# clone's `git fetch`), so the update is one restart with nothing to
# download; "quit" gets it ready too and installs it when Longhand quits
# (on Omarchy, where nothing quits, when the page is put away). Kept as
# `updateMode` in settings.json, the page's own file.
MODES = ("tell", "ready", "quit")


def mode() -> str:
    try:
        data = json.loads((config_home() / "longhand" / "settings.json").read_text(encoding="utf-8"))
        got = data.get("updateMode") if isinstance(data, dict) else None
        return got if got in MODES else "tell"
    except (OSError, ValueError):
        return "tell"


def ready_path() -> pathlib.Path:
    """What was got ready (upkeep.prepare): {"tag", "kind", "file" or
    "commit", "at"}."""
    return state_home() / "longhand" / "update-ready.json"


def ready(mine: dict | None = None) -> dict | None:
    """The newer version got ready, when it is still newer than this one
    and still there (its archive, or for a clone the commit fetched); None
    otherwise."""
    try:
        data = json.loads(ready_path().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    mine = installed() if mine is None else mine
    tag = str(data.get("tag") or "")
    if not newer(tag, mine.get("base") or mine.get("version") or ""):
        return None
    latest = str(read_state().get("latest") or "")
    if latest and newer(latest, tag):
        return None                 # a newer one since: that one is got ready instead
    if data.get("kind") != (mine.get("kind") or ""):
        return None
    if data.get("kind") == "release" and not pathlib.Path(str(data.get("file") or "")).is_file():
        return None
    if data.get("kind") == "clone" and not data.get("commit"):
        return None
    return data


def alive(pid: int) -> bool:
    """Whether a process `pid` runs now, on any system."""
    if pid <= 0:
        return False
    if os.name == "nt":
        import ctypes
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        handle = kernel.OpenProcess(0x1000, False, pid)        # PROCESS_QUERY_LIMITED_INFORMATION
        if not handle:
            return ctypes.get_last_error() == 5                  # access denied: it runs, as someone else's
        try:
            code = ctypes.c_ulong()
            return bool(kernel.GetExitCodeProcess(handle, ctypes.byref(code))) and code.value == 259   # STILL_ACTIVE
        finally:
            kernel.CloseHandle(handle)
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True                 # someone else's: it runs
    except OSError:
        return False
    return True


def lock_held(path: pathlib.Path, stale: float = 30 * 60) -> bool:
    """A lock (upkeep's prepare.lock, update.lock) held by a run on its way:
    there, not older than `stale`, and the process it names still running.
    Until 2026-12-09 only its age counted, and a Longhand quit during a
    download said "Downloading in the background…" for half an hour."""
    try:
        if time.time() - path.stat().st_mtime >= stale:
            return False
        said = path.read_text(encoding="utf-8").split()
    except OSError:
        return False
    try:
        pid = int(said[0]) if said else 0
    except ValueError:
        pid = 0
    return alive(pid) if pid else True        # no process named (an older lock): its age alone


def preparing() -> bool:
    """A download on its way (upkeep.prepare's lock, held)."""
    return lock_held(state_home() / "longhand" / "prepare.lock")


def fetch(url: str, timeout: float = TIMEOUT) -> dict:
    """The one request: GitHub's newest releases, as JSON."""
    import urllib.request
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "Longhand"})
    with urllib.request.urlopen(req, timeout=timeout) as r:     # noqa: S310 — GitHub's API, or the tests' stand-in
        return json.loads(r.read().decode("utf-8"))


def due(st: dict, now: float) -> bool:
    """A day since the last look (or never looked, or a clock set back)."""
    checked = st.get("checked")
    return not isinstance(checked, (int, float)) or not (0 <= now - checked < DAY)


def look(now: float | None = None, fetcher=None, force: bool = False) -> dict:
    """Ask GitHub, when it is time (or `force`: the person asked), and keep
    what it said; the state either way. Nothing is asked while the daily
    look is off, unless forced."""
    now = time.time() if now is None else now
    st = read_state()
    if not force and (not enabled() or not due(st, now)):
        return st
    st["checked"] = now
    try:
        kept = releases((fetcher or fetch)(latest_url()))
        if not kept:
            raise ValueError("no released version in the answer")
        top = kept[0]
        st.update({"latest": top["tag"], "url": top["url"], "notes": top["notes"], "published": top["published"],
                   "releases": kept})
        st.pop("error", None)
    except Exception as e:  # noqa: BLE001 — offline, refused, slow, malformed: silent, and the day's look
        st["error"] = f"could not reach GitHub ({type(e).__name__})"
    try:
        write_json(state_path(), st)
    except OSError:
        pass
    return st


def releases(data) -> list[dict]:
    """GitHub's answer as the releases kept, newest first: a list (the
    `releases` endpoint) or one release (`releases/latest`, a stand-in's);
    drafts, pre-releases and what is not a version left out."""
    out = []
    for r in data if isinstance(data, list) else [data]:
        if not isinstance(r, dict) or r.get("draft") or r.get("prerelease"):
            continue
        tag = str(r.get("tag_name") or "")
        if not parse(tag):
            continue
        out.append({"tag": tag, "url": str(r.get("html_url") or f"{RELEASES}/tag/{tag}"),
                    "notes": str(r.get("body") or "")[:NOTES_KEPT], "published": str(r.get("published_at") or "")[:10]})
    out.sort(key=lambda r: parse(r["tag"])[:3], reverse=True)
    return out[:RELEASES_KEPT]


def missing(st: dict, mine: str) -> list[dict]:
    """The releases past `mine`, newest first, as the look kept them; the
    newest alone when the look kept no list (an updates.json from before)."""
    kept = [r for r in st.get("releases") or [] if isinstance(r, dict) and newer(str(r.get("tag") or ""), mine)]
    if kept:
        return kept
    latest = str(st.get("latest") or "")
    if not newer(latest, mine):
        return []
    return [{"tag": latest, "url": st.get("url") or RELEASES, "notes": st.get("notes", ""), "published": st.get("published", "")}]


def gap_notes(behind: list[dict]) -> str:
    """What the card shows before an update: the newest's notes as they
    are; several versions, each under its own heading, newest first."""
    if len(behind) == 1:
        return str(behind[0].get("notes") or "")
    parts = []
    for r in behind:
        head = f"## {r['tag']}" + (f" — {r['published']}" if r.get("published") else "")
        parts.append(head + "\n\n" + (str(r.get("notes") or "").strip() or "(no notes came with it)"))
    return "\n\n".join(parts)


def remember(**fields) -> dict:
    st = read_state()
    st.update(fields)
    try:
        write_json(state_path(), st)
    except OSError:
        pass
    return st


# ------------------------------------------------------------ what changed


def changelog(root: pathlib.Path = ROOT) -> str:
    try:
        return (root / "CHANGELOG.md").read_text(encoding="utf-8")
    except OSError:
        return ""


def section(text: str, version: str) -> str:
    """The words under CHANGELOG.md's heading for `version` (`## v0.1.0 —
    2026-11-29`, `## Unreleased`), up to the next; "" when it has none."""
    want = version.strip().lower().lstrip("v")
    out, inside = [], False
    for line in text.splitlines():
        m = re.match(r"^##\s+(\S+)", line)
        if m:
            if inside:
                break
            inside = m.group(1).strip().lower().lstrip("v") == want
            continue
        if inside:
            out.append(line)
    return "\n".join(out).strip()


def plain(text: str) -> str:
    """Markdown's marks off a line, keys (`Ctrl+E`) kept in their
    backticks: the card draws those as keys (Notes.js, styled)."""
    s = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", str(text))
    s = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", s)
    s = re.sub(r"\*\*([^*]+)\*\*", r"\1", s)
    s = re.sub(r"__([^_]+)__", r"\1", s)
    s = re.sub(r"(^|[\s(])\*([^*\s][^*]*)\*", r"\1\2", s)
    s = re.sub(r"(^|[\s(])_([^_\s][^_]*)_", r"\1\2", s)
    s = re.sub(r"<[^>]+>", "", s)
    return re.sub(r"\s+", " ", s).strip()


HIGHLIGHTS = "highlights"


def outline(md: str) -> dict:
    """A version's notes as the card lays them out (2026-12-05, the update
    card): its `title`, the line under its heading (CHANGELOG.md's
    "Themes your way, and an Esc that just closes"), and its `groups`,
    each a `### Highlights` / `### New` / `### Keys` / `### Fixed` heading
    and its items; an item's `lead` is its bold first words (`- **One Esc
    closes the sidebar.** Wherever…`), its `text` the rest. Notes written
    before (bullets alone, a GitHub release's own words) are one group
    with no name, items with no lead: drawn as they are. `count`: every
    item, the highlights among them."""
    title, groups, item, in_title = "", [], None, False
    for raw in str(md or "").splitlines():
        line = raw.rstrip()
        if not line.strip():
            item, in_title = None, False
            continue
        h = re.match(r"^#{1,6}\s+(.*)$", line)
        if h:
            groups.append({"name": plain(h.group(1)), "items": []})
            item, in_title = None, False
            continue
        b = re.match(r"^\s*[-*+]\s+(.*)$", line)
        if b:
            if not groups:
                groups.append({"name": "", "items": []})
            item = {"raw": b.group(1).strip()}
            groups[-1]["items"].append(item)
            in_title = False
            continue
        if item is not None:
            item["raw"] += " " + line.strip()
            continue
        if not groups and (in_title or not title):
            title = (title + " " + line.strip()).strip()
            in_title = True
        # A paragraph among the items (GitHub's "Full Changelog: …"): not an item.
    out = []
    for g in groups:
        items = []
        for it in g["items"]:
            m = re.match(r"^\*\*(.+?)\*\*[\s:.]*(.*)$", it["raw"])
            lead, rest = (m.group(1), m.group(2)) if m else ("", it["raw"])
            lead = plain(lead).rstrip(".:")
            if plain(rest) or lead:
                items.append({"lead": lead, "text": plain(rest)})
        if items:
            out.append({"name": g["name"], "items": items})
    return {"title": plain(title), "groups": out, "count": sum(len(g["items"]) for g in out)}


def blocks(text: str) -> list[dict]:
    """CHANGELOG.md's sections, as written (newest first): each version's
    `tag`, `published` (the date after its dash) and `body`."""
    out: list[dict] = []
    cur = None
    for line in text.splitlines():
        m = re.match(r"^##\s+([^\s—–]+)(?:\s+[—–-]+\s+(\S+))?", line)
        if m:
            cur = {"tag": m.group(1).strip(), "published": (m.group(2) or "").strip(), "lines": []}
            out.append(cur)
        elif cur is not None:
            cur["lines"].append(line)
    return [{"tag": b["tag"], "published": b["published"], "body": "\n".join(b["lines"]).strip()} for b in out]


def history(st: dict, mine: str, root: pathlib.Path = ROOT) -> list[dict]:
    """The versions Settings → Updates lists and the card steps through
    (← older, → newer), newest first: the releases past this one, as the
    look kept them, then CHANGELOG.md's own up to this one. Each with its
    outline; `mine` marks the one installed, `newer` one not yet."""
    out, have = [], set()
    for r in missing(st, mine):
        tag = str(r.get("tag") or "")
        have.add(base(tag))
        out.append({"tag": tag, "published": str(r.get("published") or ""), "url": str(r.get("url") or RELEASES),
                    "newer": True, "mine": False, **outline(str(r.get("notes") or ""))})
    mine_t = parse(mine)
    for b in blocks(changelog(root)):
        t = parse(b["tag"])
        if not t or not b["body"] or (mine_t and t[:3] > mine_t[:3]) or base(b["tag"]) in have:
            continue
        tag = "v" + b["tag"].lstrip("vV")
        have.add(base(tag))
        out.append({"tag": tag, "published": b["published"], "url": f"{RELEASES}/tag/{tag}", "newer": False,
                    "mine": bool(mine_t) and t[:3] == mine_t[:3], **outline(b["body"])})
    return out[:RELEASES_KEPT]


def progress_path() -> pathlib.Path:
    """How far the update from the app has got (upkeep.app_update)."""
    return state_home() / "longhand" / "update-progress.json"


def progress() -> dict | None:
    try:
        data = json.loads(progress_path().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def previous_release(root: pathlib.Path = ROOT) -> str:
    """The release the copy before this one was (app.old, which an update
    keeps beside the new copy); "" when there is none."""
    return release_tag(root.with_name(root.name + ".old"))


def sections_since(text: str, prev: str, current: str) -> str:
    """Every changelog section past `prev` up to `current`, newest first.
    One version returns its notes as-is; several carry `### vX.Y.Z` headings."""
    cur_t = parse(current)
    prev_t = parse(prev) if prev else None
    if not cur_t or not prev_t or prev_t >= cur_t:
        return section(text, current)
    blocks: list[tuple[str, str]] = []
    cur_tag = ""
    buf: list[str] = []
    for line in text.splitlines():
        m = re.match(r"^##\s+([^\s—–-]+)", line)
        if m:
            if cur_tag:
                blocks.append((cur_tag, "\n".join(buf).strip()))
            cur_tag = m.group(1).strip()
            buf = []
        elif cur_tag:
            buf.append(line)
    if cur_tag:
        blocks.append((cur_tag, "\n".join(buf).strip()))
    picked = []
    for tag, body in blocks:
        pt = parse(tag)
        if pt and prev_t < pt <= cur_t and body:
            picked.append((f"v{tag.lstrip('vV')}", body))
    if not picked:
        return section(text, current)
    if len(picked) == 1:
        return picked[0][1]
    return "\n\n".join(f"### {tag}\n\n{body}" for tag, body in picked)


def whats_new(st: dict, mine: dict, root: pathlib.Path = ROOT) -> dict | None:
    """What's new in this version (and any versions skipped since the one
    seen before), when it has not been shown yet: the module's docstring has
    the rule."""
    version = mine.get("base") or ""
    if not version:
        return None
    seen = str(st.get("seen") or "")
    if seen == version:
        return None
    before = seen
    if not before:
        before = previous_release(root)
        if not before or base(before) == version:
            return None
    notes = sections_since(changelog(root), before, version)
    return {"version": version, "notes": notes} if notes else None


def last_update() -> dict | None:
    """The last update from the app, until its end has been said."""
    try:
        data = json.loads(result_path().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) and not data.get("said") else None


def status(st: dict | None = None, root: pathlib.Path = ROOT) -> dict:
    """All the page and the menu say about versions, from what is kept:
    nothing is asked here."""
    st = read_state() if st is None else st
    mine = installed(root)
    latest = str(st.get("latest") or "")
    is_newer = newer(latest, mine["base"] or mine["version"])
    behind = missing(st, mine["base"] or mine["version"]) if is_newer else []
    return {
        "version": mine["version"], "kind": mine["kind"], "base": mine["base"],
        "enabled": enabled(), "checked": st.get("checked"), "error": st.get("error", ""),
        "latest": latest, "newer": is_newer, "url": st.get("url") or RELEASES,
        # Every version past this one, so v0.2.0 reads v0.2.1's notes too.
        "notes": gap_notes(behind), "published": st.get("published", ""),
        "behind": [r["tag"] for r in behind],
        # The line under the date: a newer release, not put away for this one.
        "notice": is_newer and latest != st.get("dismissed"),
        "changes": section(changelog(root), mine["base"]) if mine["base"] else "",
        "whatsNew": whats_new(st, mine, root),
        "lastUpdate": last_update(),
        # The card and Settings → Updates (2026-12-05): every version past
        # this one laid out, and the versions to step through.
        "outlines": [{"tag": r["tag"], "published": r.get("published", ""), **outline(r.get("notes", ""))} for r in behind],
        "history": history(st, mine["base"] or mine["version"], root),
        "progress": progress(),
        # How it updates, and what is ready for it (2026-12-09).
        "mode": mode(),
        "ready": {"tag": r["tag"], "at": r.get("at")} if (r := ready(mine)) and is_newer else None,
        "preparing": preparing(),
        # How the page updates: as `longhand update` does, whatever the system.
        "command": "longhand update",
    }


def said(mine: dict, st: dict) -> str:
    """What `longhand version` prints."""
    line = f"Longhand {mine['version'] or '(version unknown)'}"
    if mine["kind"] == "clone":
        line += " (a git clone)"
    latest = str(st.get("latest") or "")
    if newer(latest, mine["base"] or mine["version"]):
        line += f"\n{latest} is out: `longhand update` takes it ({st.get('url') or RELEASES})"
    elif latest and st.get("checked"):
        line += f"\nthe newest ({time.strftime('%Y-%m-%d', time.localtime(st['checked']))} it was {latest})"
    return line


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="longhand version", description="Which Longhand this is, and whether a newer one is out")
    ap.add_argument("--json", action="store_true", help="everything, as JSON (the page's and the menu's)")
    when = ap.add_mutually_exclusive_group()
    when.add_argument("--check", action="store_true", help="ask GitHub now (one request), even with the daily look off")
    when.add_argument("--if-due", action="store_true", help="ask GitHub when the daily look is on and a day has passed")
    ap.add_argument("--seen", metavar="V", help="what's new in V was shown")
    ap.add_argument("--dismiss", metavar="V", help="no line about V until a newer one")
    ap.add_argument("--ack", action="store_true", help="the last update's end was said")
    ap.add_argument("--changelog", metavar="V", help="print CHANGELOG.md's section for V (a release's notes); 1 when it has none")
    args = ap.parse_args(argv)
    if args.changelog:
        notes = section(changelog(), args.changelog)
        if not notes:
            print(f"CHANGELOG.md has no section for {args.changelog} (a heading `## {args.changelog} — date`)", file=sys.stderr)
            return 1
        print(notes)
        return 0
    if args.seen:
        remember(seen=args.seen)
    if args.dismiss:
        remember(dismissed=args.dismiss)
    if args.ack:
        try:
            data = json.loads(result_path().read_text(encoding="utf-8"))
            data["said"] = True
            write_json(result_path(), data)
        except (OSError, ValueError):
            pass
    st = look(force=True) if args.check else look() if args.if_due else read_state()
    if args.json:
        print(json.dumps(status(st), ensure_ascii=False))
    else:
        print(said(installed(), st))
    return 0


if __name__ == "__main__":
    sys.exit(main())
