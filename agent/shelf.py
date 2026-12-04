"""A task's shelf: the documents the agent makes inside a task's card
(2026-12-01; docs/explorations/task-card, "The card is the agent's
sandbox").

The student: "if it is inside the agent sandbox, which is the task card,
it is okay for it to create things … inside the /agents part of my vault."
So a document made in a card is a plain markdown file under
`<agent folder>/tasks/`, in a folder of its task (`t-<id>`) or of its
series (`s-<project>-<name>`), written by local code from the agent's
answer and only ever there. It never enters a note; the card shows it.

A series is the tasks of one project whose words differ only by a number
("Reflective Research Diary 3"): what is made for the series is on the
shelf of every one of them, so a template is found once.

Versions, so the agent may rewrite freely and nothing is lost:

    tasks/s-studio-reflective-research-diary/
      Diary template.md                  the document as it is now
      .history/Diary template/
        0001.md  0002.md  …              every version, whole
        log.jsonl                        one line a version: n, at, who,
                                         why, added, removed, from

- **Every version is kept whole**, the current one too (the file beside
  the folder is a copy of the newest), so a version is read with no
  patching and a damaged file loses one version, not the chain.
- **Going back makes a new version.** `restore` 2 writes version 2's words
  as version 4 (`from: 2`): nothing after it is thrown away, and going
  back can itself be taken back.
- **A change made by hand is a version too.** The file is plain, and
  Obsidian may edit it: when it differs from the newest version, that
  state is kept as a version of the student's before anything else is
  written over it.
- **Each version says why:** the words that asked for it, and how many
  lines it added and took out, so a rewrite can be judged at a glance.
- **Words that did not change make no version.**
- **Removing is going away, not deleting:** the file leaves the shelf, its
  history stays, and making one of the same name carries on from it.

The log is appended to, never rewritten; without it the versions are still
read from their files.
"""
from __future__ import annotations

import datetime as dt
import difflib
import json
import os
import re
import tempfile
import unicodedata
from pathlib import Path

FOLDER = "tasks"            # under the agent's folder
HISTORY = ".history"
TITLE_MAX = 80
TEXT_MAX = 200_000          # characters of one document: more is refused
WHY_MAX = 160


class Refused(ValueError):
    """Asked for something a shelf does not do: said to who asked."""


# ------------------------------------------------------------------ naming

def slug(words: str) -> str:
    """Words as a folder's name: letters and digits, the rest a dash."""
    s = re.sub(r"[^\w]+", "-", str(words or "").lower(), flags=re.UNICODE).strip("-_")
    return s[:60].strip("-") or "x"


NUMBER_RE = re.compile(r"(?<![\w.,/:\-–])#?\d+(?![\w/\-–])(?![.:,]\d)")
QUANTITY_RE = re.compile(
    r"^\s+(?:words?|pages?|pp\.?|papers?|articles?|sources?|slides?|entries|entry|paragraphs?|lines?|sentences?|"
    r"items?|tasks?|points?|examples?|refs?|references?|citations?|figures?|tables?|plots?|charts?|"
    r"minutes?|mins?|hours?|hrs?|days?|weeks?|months?|years?|times?|percent|eur|euros?|usd|cm|mm|km|kg|mg|ml|gb|mb)\b",
    re.I,
)


def series_name(title: str) -> str:
    """What a task's words are without their number, as written, or ""
    when they have none: "Reflective Research Diary 3" → "Reflective
    Research Diary". Only a number standing alone counts (a date, a year,
    a quantity like "500 words", "ch. 4-5" or "A0" is part of the words),
    and only one: two numbers name no series."""
    words = re.sub(r"\s+", " ", str(title or "")).strip()
    matches = list(NUMBER_RE.finditer(words))
    if len(matches) != 1 or re.search(r"\d\s*[-–/:.]\s*\d", words):
        return ""
    m = matches[0]
    digits = m.group(0).lstrip("#")
    if len(digits) == 4 and digits.startswith(("19", "20")):
        return ""
    if not m.group(0).startswith("#") and QUANTITY_RE.match(words[m.end():]):
        return ""
    stem = re.sub(r"\s[:,.\-–](?=\s|$)", "", NUMBER_RE.sub(" ", words))
    stem = re.sub(r"\s+", " ", stem).strip(" -–:,.#")
    return stem if len(re.sub(r"[^\w]", "", stem)) >= 3 else ""


def series_stem(title: str) -> str:
    """The same in small letters, what tells one series from another:
    "Reflective research diary 4" is one of "Reflective Research Diary"."""
    return series_name(title).lower()


def series_key(project: str, title: str) -> str:
    """The series a task is one of ("" when none): its project and its
    words without their number."""
    stem = series_stem(title)
    return f"{slug(project) if project else 'none'}-{slug(stem)}" if stem else ""


def root(agent_dir: Path) -> Path:
    return Path(agent_dir) / FOLDER


def task_folder(agent_dir: Path, tid: str) -> Path | None:
    tid = re.sub(r"[^a-z0-9]", "", str(tid or "").lower())
    return root(agent_dir) / f"t-{tid}" if tid else None


def series_folder(agent_dir: Path, project: str, title: str) -> Path | None:
    key = series_key(project, title)
    return root(agent_dir) / f"s-{key}" if key else None


def clean_title(title: str) -> str:
    """A document's name as a file's: no path, no dots at its ends."""
    t = re.sub(r"\s*[/\\]+\s*", "-", str(title or ""))          # "2026/27" stays one word: 2026-27
    t = re.sub(r"[\x00-\x1f:*?\"<>|#^\[\]]+", " ", t)
    t = re.sub(r"\s+", " ", t).strip(" .-")
    if t.lower().endswith(".md"):
        t = t[:-3].strip(" .-")
    t = t[:TITLE_MAX].strip(" .-")
    # A name Windows keeps for itself (the folder syncs to one): not that name.
    if re.fullmatch(r"(?i)(con|prn|aux|nul|com\d|lpt\d)(\..*)?", t):
        t += " (document)"
    return t


def _fold(name: str) -> str:
    return unicodedata.normalize("NFC", name).casefold()


def spelling(folder: Path, title: str) -> str:
    """A document's name as this shelf already spells it. Names alike but
    for their case, or for how an accent is written, are one document: a
    Mac's disk holds them as one file, and two here would be a conflict
    there, one file with its history under the other's name."""
    want = _fold(title)
    for base, cut in ((folder, 3), (folder / HISTORY, 0)):
        try:
            names = sorted(os.listdir(base))
        except OSError:
            continue
        for n in names:
            if cut and (not n.endswith(".md") or CONFLICT in n):
                continue
            have = n[:-cut] if cut else n
            if _fold(have) == want:
                return have
    return title


CONFLICT = ".sync-conflict-"     # a file Syncthing set aside: never a document of its own


# ----------------------------------------------------------------- history

def _hist(folder: Path, title: str) -> Path:
    return folder / HISTORY / title


def _write(path: Path, text: str) -> None:
    """Whole or not at all, as every file the runner writes."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=path.name + ".", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def _read(path: Path) -> str | None:
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return None


def _numbers(folder: Path, title: str) -> list[int]:
    try:
        names = os.listdir(_hist(folder, title))
    except OSError:
        return []
    return sorted(int(n[:-3]) for n in names if re.fullmatch(r"\d{4,}\.md", n))


def versions(folder: Path, title: str) -> list[dict]:
    """Every version kept, oldest first: n, at, who, why, added, removed,
    from. Read from the log; a version the log does not know (the log lost,
    or cut short) is still listed, by its file."""
    known: dict[int, dict] = {}
    for line in (_read(_hist(folder, title) / "log.jsonl") or "").split("\n"):
        try:
            rec = json.loads(line)
            known[int(rec["n"])] = rec
        except (ValueError, KeyError, TypeError, AttributeError):
            continue
    out = []
    for n in _numbers(folder, title):
        rec = known.get(n) if isinstance(known.get(n), dict) else {}
        f = _hist(folder, title) / f"{n:04d}.md"
        try:
            at = rec.get("at") or dt.datetime.fromtimestamp(f.stat().st_mtime).isoformat(timespec="seconds")
        except OSError:
            at = ""
        out.append({"n": n, "at": str(at), "who": str(rec.get("who") or ""), "why": str(rec.get("why") or ""),
                    "added": _int(rec.get("added")), "removed": _int(rec.get("removed")), "from": _int(rec.get("from"))})
    return out


def _int(v) -> int:
    try:
        return max(0, int(v or 0))
    except (ValueError, TypeError):
        return 0


def _changed(before: str, after: str) -> tuple[int, int]:
    """Lines added and taken out, between two versions."""
    a, b = before.split("\n"), after.split("\n")
    added = removed = 0
    for op, i1, i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
        if op in ("replace", "delete"):
            removed += i2 - i1
        if op in ("replace", "insert"):
            added += j2 - j1
    return added, removed


def _keep(folder: Path, title: str, text: str, who: str, why: str, at: str, source: int = 0) -> dict:
    """One more version, its file first and its line in the log after."""
    nums = _numbers(folder, title)
    n = (nums[-1] if nums else 0) + 1
    before = _read(_hist(folder, title) / f"{nums[-1]:04d}.md") if nums else ""
    added, removed = _changed(before or "", text) if nums else (len(text.split("\n")), 0)
    _write(_hist(folder, title) / f"{n:04d}.md", text)
    rec = {"n": n, "at": at, "who": who, "why": re.sub(r"\s+", " ", why or "").strip()[:WHY_MAX],
           "added": added, "removed": removed}
    if source:
        rec["from"] = source
    with (_hist(folder, title) / "log.jsonl").open("a", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(rec, ensure_ascii=False) + "\n")
    return rec


def _adopt(folder: Path, title: str, at: str) -> None:
    """The file as it is, when it is not the newest version's words: changed
    by hand (Obsidian), so kept as a version of the student's before
    anything is written over it."""
    now = _read(folder / f"{title}.md")
    if now is None:
        return
    nums = _numbers(folder, title)
    # Its words, not its line ends: saved elsewhere with CRLF, or without
    # its last line end, it is the same document.
    if not nums or _norm(_read(_hist(folder, title) / f"{nums[-1]:04d}.md") or "") != _norm(now):
        _keep(folder, title, _norm(now), "you", "changed by hand", at)


def _norm(text: str) -> str:
    """A document's words as they are kept: its line ends the same, one
    line end at its end."""
    return str(text or "").replace("\r\n", "\n").replace("\r", "\n").rstrip() + "\n"


def write(folder: Path, title: str, text: str, who: str = "agent", why: str = "", at: str = "") -> dict:
    """A document made, or made again: the file written and the version
    kept. Returns {title, n, added, removed, new, same}: `same` when the
    words did not change (no version), `new` for a first version."""
    title = clean_title(title)
    if not title:
        raise Refused("a document needs a name")
    title = spelling(folder, title)
    text = _norm(text)
    if not text.strip():
        raise Refused(f"“{title}” has no words")
    if len(text) > TEXT_MAX:
        raise Refused(f"“{title}” is longer than a shelf keeps ({len(text)} characters, {TEXT_MAX} at most)")
    at = at or dt.datetime.now().isoformat(timespec="seconds")
    _adopt(folder, title, at)
    nums = _numbers(folder, title)
    here = (folder / f"{title}.md").is_file()
    if nums and here and _read(_hist(folder, title) / f"{nums[-1]:04d}.md") == text:
        return {"title": title, "n": nums[-1], "added": 0, "removed": 0, "new": False, "same": True}
    rec = _keep(folder, title, text, who, why, at)
    _write(folder / f"{title}.md", text)
    return {"title": title, "n": rec["n"], "added": rec["added"], "removed": rec["removed"], "new": not nums, "same": False}


def read(folder: Path, title: str, n: int = 0) -> str:
    """A document's words: as it is now, or as version `n` had it. `title`
    is the file's own name on the shelf (`locate`, `docs`)."""
    if n:
        text = _read(_hist(folder, title) / f"{int(n):04d}.md")
        if text is None:
            raise Refused(f"“{title}” has no version {n}")
        return text
    text = _read(folder / f"{title}.md")
    if text is None:
        raise Refused(f"no document “{title}” on this shelf")
    return text


def restore(folder: Path, title: str, n: int, at: str = "") -> dict:
    """Back to version `n` (or the newest kept, when `n` is 0), as a new version: nothing after it is lost."""
    if not n:
        nums = _numbers(folder, title)
        if not nums:
            raise Refused(f"“{title}” has no kept version")
        n = nums[-1]
    text = read(folder, title, n)
    at = at or dt.datetime.now().isoformat(timespec="seconds")
    _adopt(folder, title, at)
    nums = _numbers(folder, title)
    if nums and (folder / f"{title}.md").is_file() and _read(_hist(folder, title) / f"{nums[-1]:04d}.md") == text:
        return {"title": title, "n": nums[-1], "same": True}
    rec = _keep(folder, title, text, "you", f"back to version {n}", at, source=int(n))
    _write(folder / f"{title}.md", text)
    return {"title": title, "n": rec["n"], "same": False}


def remove(folder: Path, title: str, at: str = "") -> bool:
    """Off the shelf: the file goes, every version stays (a document made
    again under its name carries on from them)."""
    f = folder / f"{title}.md"
    if not f.is_file():
        return False
    _adopt(folder, title, at or dt.datetime.now().isoformat(timespec="seconds"))
    f.unlink()
    return True


def docs(folder: Path | None, vault: Path, scope: str) -> list[dict]:
    """The documents on a shelf, newest change first: title, rel (its path
    in the vault), scope, n (its version now), versions, at, who, why,
    lines."""
    if folder is None or not folder.is_dir():
        return []
    out = []
    for f in sorted(folder.glob("*.md")):
        if CONFLICT in f.name:
            continue
        title = f.name[:-3]
        vs = versions(folder, title)
        text = _read(f) or ""
        last = vs[-1] if vs else {"n": 0, "at": "", "who": "", "why": "", "added": 0, "removed": 0}
        # Changed by hand since the newest version: said, kept at the next write.
        hand = bool(vs) and _norm(_read(_hist(folder, title) / f"{vs[-1]['n']:04d}.md") or "") != _norm(text)
        try:
            rel = f.relative_to(vault).as_posix()
        except ValueError:
            rel = f.as_posix()
        out.append({"title": title, "rel": rel, "scope": scope, "n": last["n"], "versions": vs, "at": last["at"],
                    "who": "you" if hand else last["who"], "why": "changed by hand" if hand else last["why"],
                    "added": last["added"], "removed": last["removed"], "lines": len(text.rstrip("\n").split("\n")) if text.strip() else 0,
                    "hand": hand})
    out.sort(key=lambda d: d["at"], reverse=True)
    return out


def locate(agent_dir: Path, vault: Path, rel: str) -> tuple[Path, str]:
    """A document named by its path in the vault: (its shelf, its title).
    Only a file straight inside a shelf's folder is one: nothing else in
    the vault is reached this way."""
    p = (Path(vault) / str(rel or "")).resolve()
    base = root(agent_dir).resolve()
    if p.suffix != ".md" or p.parent.parent != base or not re.fullmatch(r"[ts]-[\w-]+", p.parent.name):
        raise Refused(f"{rel} is not a document on a task's shelf")
    return p.parent, p.name[:-3]


# ------------------------------------------------------------------- links
#
# What the agent linked to a task in its card (2026-12-03, the student: "the
# agent can act inside the card without my permission"): a paper, a note, a
# web address, kept on the shelf beside its documents (`links.json`), never
# written into a note. The student's own links stay the lines under the
# task; these are the agent's, shown with them in the card and taken off
# there. A link is a pointer: going is forgetting it, nothing else.

LINKS = "links.json"
LINKS_MAX = 40              # on one shelf: the oldest go first past it


def links(folder: Path | None, scope: str) -> list[dict]:
    """The links on a shelf, oldest first: to (a path in the vault, or a
    web address), at, why, scope, and the shelf's folder."""
    if folder is None:
        return []
    try:
        got = json.loads(_read(folder / LINKS) or "[]")
    except json.JSONDecodeError:
        return []
    return [{"to": str(x["to"]), "at": str(x.get("at") or ""), "why": str(x.get("why") or ""), "scope": scope}
            for x in (got if isinstance(got, list) else []) if isinstance(x, dict) and str(x.get("to") or "").strip()]


def link(folder: Path, to: str, why: str = "", at: str = "") -> bool:
    """`to` onto the shelf; False when it was there already."""
    to = str(to or "").strip()
    if not to:
        raise Refused("a link to nothing")
    have = [{k: x[k] for k in ("to", "at", "why")} for x in links(folder, "")]
    if any(x["to"].lower() == to.lower() for x in have):
        return False
    have.append({"to": to, "at": at or dt.datetime.now().isoformat(timespec="seconds"), "why": str(why or "")[:WHY_MAX]})
    _write(folder / LINKS, json.dumps(have[-LINKS_MAX:], indent=1, ensure_ascii=False) + "\n")
    return True


def unlink(folder: Path, to: str) -> bool:
    """`to` off the shelf; False when it was not on it."""
    have = [{k: x[k] for k in ("to", "at", "why")} for x in links(folder, "")]
    left = [x for x in have if x["to"].lower() != str(to or "").strip().lower()]
    if len(left) == len(have):
        return False
    _write(folder / LINKS, json.dumps(left, indent=1, ensure_ascii=False) + "\n")
    return True


def locate_shelf(agent_dir: Path, vault: Path, rel: str) -> Path:
    """A shelf's folder named by its path in the vault (the card's word for
    where a link is kept): nothing else in the vault is reached this way."""
    p = (Path(vault) / str(rel or "")).resolve()
    if p.parent != root(agent_dir).resolve() or not re.fullmatch(r"[ts]-[\w-]+", p.name):
        raise Refused(f"{rel} is not a task's shelf")
    return p


# ------------------------------------------------------------- the payload

SHOWN_EACH = 6000           # characters of one document shown to the agent whole
SHOWN_ALL = 14000           # …and of all of them together


def link_lines(have: list[dict]) -> list[str]:
    """What the agent is told of a card's links: how to add one, and those
    it added already."""
    out = ["# This task's card: its links", "",
           "Here you may also link a paper, a note or a web address to the task, without asking: when the student "
           "asks you to attach, annex or link one, or plainly wants it kept with the task. A link is kept in the card "
           "(never written into a note), and the student can take it off there. Add to your JSON: `\"links\": "
           "[{\"to\": \"…\", \"scope\": \"task\" | \"series\"}]`, where `to` is the file's path in the vault as "
           "`search` and `read` give it, or its file's name when only one file has it, or the name of a document you "
           "file in this same answer (`file`), or a web address. Link it in the answer that is asked, never \"later\": "
           "local code checks it there and then, and the next message says whether it was linked.", ""]
    if not have:
        return out + ["No link yet.", ""]
    return out + [f"- {x['to']}" + (" (every task of the series)" if x["scope"] == "series" else "") for x in have] + [""]


def payload_lines(task_docs: list[dict], series_docs: list[dict], vault: Path, series_name: str,
                  have_links: list[dict] | None = None) -> list[str]:
    """What the agent is told of a card's shelf: each document's name, its
    version, and its words (the short ones whole, so it can change them),
    and how to make or change one; then its links."""
    return _doc_lines(task_docs, series_docs, vault, series_name) + link_lines(have_links or [])


def _doc_lines(task_docs: list[dict], series_docs: list[dict], vault: Path, series_name: str) -> list[str]:
    out = ["# This task's card: its documents", "",
           "This chat is the task's card, your place to work for the student on this task. Here, and only here, you may "
           "make documents: a template, a checklist, a draft, a summary of what the notes and papers say. They are kept "
           "in your own folder of the vault, shown in the card, never in a note, and every version is kept, so the "
           "student can go back. Make one when the student asks for one, or asks for something that is plainly a "
           "document; not for a short answer.", "",
           "To make or change one, add to your JSON: `\"documents\": [{\"title\": \"…\", \"scope\": \"task\" | "
           "\"series\", \"text\": \"the whole document, markdown\"}]`. The same title again is a new version of it: "
           "send the whole text each time, changed as asked. `scope` \"series\" is for what every task of the series "
           "shares" + (f" (this task is one of “{series_name}”)" if series_name else " (this task is in no series: use \"task\")")
           + "; \"task\" for what is this task's alone. In `reply`, say in a sentence what you made or changed, "
           "not its text. To base one on a note or a paper, read it first (`search`, `read`).", ""]
    both = [("this task", d) for d in task_docs] + [("the series", d) for d in series_docs]
    if not both:
        return out + ["No document yet.", ""]
    left = SHOWN_ALL
    for where, d in both:
        text = _read(Path(vault) / d["rel"]) or ""
        out += [f"## “{d['title']}” ({where}, version {d['n']}, {d['lines']} lines"
                + (", changed by the student by hand" if d.get("hand") else "") + ")", ""]
        if len(text) <= min(SHOWN_EACH, left):
            fence = "`" * max(4, max((len(m) for m in re.findall(r"`+", text)), default=0) + 1)
            out += [fence, text.rstrip("\n"), fence, ""]
            left -= len(text)
        else:
            out += [f"(too long to show here: ask for it in `read`, as {{\"file\": \"{d['rel']}\"}}, before changing it)", ""]
    return out
