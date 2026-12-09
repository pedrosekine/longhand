"""Searching the vault for the day's conversation (docs/agent.md, "The day
conversation", slice 2, 2026-10-21).

The agent asks — words to search for, or a file to read whole — and local
code answers, from the folders the student switched on in Settings and
never from what must not be shared. Four layers, applied here before
anything reaches the model:

1. **By place:** a note marked private (`agent: false`) and every
   `[!private]` block; a daily note from before the agent's horizon
   (docs/files.md, 2026-10-26); anything under `_Secrets`; folders
   switched off.
2. **By type:** only `.md`, `.txt`, and `.pdf` with a text layer.
3. **By name**, English and German: identity, money, health, contract and
   secret documents (the inbox's rule, widened).
4. **By content:** every passage and every file is put through gitleaks
   before it is sent; what it flags is withheld. IBAN- and card-shaped
   strings are masked.

What was withheld is counted, never named, so the payload log shows that
the rules work without showing what they kept back. Plain files and
keyword search: an answer can say which file and line it came from.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import tempfile
import time
import unicodedata
from pathlib import Path

import blocks as blocklib
import documents as doclib

# Folders on unless the student switched them off; every other folder is
# off unless switched on. `_Secrets` is never listed at all.
DEFAULT_ON = {"human/Daily", "human/Studies", "projects", "human/Reference", "human/Career", "human/Archive"}
NEVER_DIRS = {"_Secrets", ".obsidian", ".git", ".stversions", ".stfolder", ".trash"}
TYPES = {".md", ".txt", ".pdf"}
NAMES = doclib.NAMES          # the inbox's rule (documents.py `personal`), by name
IBAN = doclib.IBAN
CARD = re.compile(r"\b(?:\d[ -]?){13,19}\b")
PASSAGES = 8
PASSAGE_CHARS = 600
WHOLE_MAX = 30_000
PDF_BUDGET = 8.0          # seconds a search may spend reading PDFs not read before
PDF_RETRY = 600.0         # seconds before a PDF pdftotext failed on (or timed out) is read again


# ------------------------------------------------------------------ places

def folders(vault: Path) -> list[str]:
    """The folders a student can switch on or off: `human/<x>` and every
    other top-level folder, never `_Secrets`."""
    out = []
    for top in sorted(p for p in vault.iterdir() if p.is_dir() and not p.name.startswith(".")):
        if top.name in NEVER_DIRS:
            continue
        if top.name == "human":
            out += [f"human/{p.name}" for p in sorted(top.iterdir())
                    if p.is_dir() and not p.name.startswith(".") and p.name not in NEVER_DIRS]
        else:
            out.append(top.name)
    return out


def switched(vault: Path, settings: dict | None) -> dict[str, bool]:
    """Each folder, on or off: the student's choice in settings.json
    (`searchFolders`), else the default — the daily notes' own folder (the
    config's `daily.dir`) always among those on."""
    chosen = (settings or {}).get("searchFolders") or {}
    daily = str(((settings or {}).get("daily") or {}).get("dir") or "").strip("/")
    on = DEFAULT_ON | ({daily} if daily else set())
    return {f: bool(chosen[f]) if f in chosen else f in on for f in folders(vault)}


def _never(rel: str) -> str:
    """Why a path is never shared, or ""."""
    parts = rel.split("/")
    if any(p in NEVER_DIRS for p in parts):
        return "place"
    if Path(rel).suffix.lower() not in TYPES:
        return "type"
    if NAMES.search(Path(rel).name):
        return "name"
    return ""


def files(vault: Path, on: dict[str, bool], withheld: dict, hide=None) -> list[Path]:
    """`hide(rel)` is true for a file kept back by a rule of the runner's
    (a day before the horizon); counted as `horizon`."""
    out = []
    for folder, yes in on.items():
        if not yes:
            continue
        for p in sorted((vault / folder).rglob("*")):
            if not p.is_file():
                continue
            why = _never(p.relative_to(vault).as_posix())
            if why:
                if why != "type" or p.suffix.lower() in (".docx", ".pptx", ".xlsx", ".odt", ".json", ".env", ".pem", ".key"):
                    withheld[why] = withheld.get(why, 0) + 1
                continue
            if hide and hide(p.relative_to(vault).as_posix()):
                withheld["horizon"] = withheld.get("horizon", 0) + 1
                continue
            out.append(p)
    return out


# ------------------------------------------------------------------ text

AGENT_OFF = re.compile(r"^agent:\s*false\s*$", re.M)


def agent_off(front: str) -> bool:
    """Whether a note's frontmatter (or the head of the note) says `agent:
    false`: the one test of a note marked private (the runner asks it here
    too; names.py keeps one of its own)."""
    return AGENT_OFF.search(front or "") is not None


def marked_private(blks: list[dict]) -> bool:
    """Whether a note, split into blocks, is marked private."""
    return bool(blks) and blks[0].get("kind") == "frontmatter" and agent_off(blks[0]["text"])


def _md_paragraphs(text: str) -> list[tuple[int, str]] | None:
    """A note's visible paragraphs with their first line (1-based); None
    for a note marked private."""
    blks = blocklib.split(text)
    if marked_private(blks):
        return None
    out = []
    for b in blks:
        if b.get("private") or b.get("kind") == "frontmatter":
            continue
        out.append((b["start"] + 1, b["text"]))
    return out


def _pdf_pages(p: Path, cache: Path, budget: dict) -> list[str] | None:
    st = p.stat()
    key = hashlib.sha1(f"{p}\0{st.st_mtime_ns}\0{st.st_size}".encode()).hexdigest()
    f = cache / f"{key}.json"
    try:
        got = json.loads(f.read_text())
        if "pages" in got:
            return got["pages"]
        # pdftotext failed on it a moment ago (half synced, locked, broken,
        # too slow): not read again at every search until a while has
        # passed, or the file changed (its key). 2026-12-09 review: each
        # search read a failing PDF anew, up to 60 s.
        if time.time() - float(got.get("failed") or 0) < PDF_RETRY:
            return []
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        pass
    left = budget["until"] - time.monotonic()
    if left <= 0:
        budget["skipped"] = budget.get("skipped", 0) + 1
        return None
    try:
        # Never past the search's budget for PDFs (it was 60 s a PDF).
        r = subprocess.run(["pdftotext", "-layout", str(p), "-"], capture_output=True, text=True,
                           encoding="utf-8", errors="replace", timeout=max(1.0, min(60.0, left)),
                           stdin=subprocess.DEVNULL)
    except OSError:
        return []                     # no pdftotext: asked again next time, not kept as empty
    except subprocess.TimeoutExpired:
        _keep(cache, f, {"failed": time.time()})
        return []
    if r.returncode != 0:
        _keep(cache, f, {"failed": time.time()})
        return []                     # a PDF half synced or locked now may read later
    pages = [re.sub(r"[ \t]+\n", "\n", x).strip() for x in r.stdout.split("\f")]
    while pages and not pages[-1]:
        pages.pop()
    _keep(cache, f, {"pages": pages})
    return pages


def _keep(cache: Path, f: Path, data: dict) -> None:
    """Written whole, through a copy of this search's own, and renamed over:
    written in place, a search beside it (the page searches as the person
    types) read half a file, took it for none and read the PDF again; and
    a cache that could not be written is only a cache."""
    tmp = f.with_name(f"{f.name}.{os.getpid()}.tmp")
    try:
        cache.mkdir(parents=True, exist_ok=True)
        tmp.write_text(json.dumps(data))
        os.replace(tmp, f)
    except OSError:
        pass
    finally:
        tmp.unlink(missing_ok=True)


def paragraphs(p: Path, cache: Path, budget: dict, withheld: dict) -> list[tuple[str, str]]:
    """(where, text) for each paragraph: "line 14" or "p. 3"."""
    if p.suffix.lower() == ".pdf":
        pages = _pdf_pages(p, cache, budget)
        if not pages or not any(pages):
            return []
        return [(f"p. {n}", para) for n, page in enumerate(pages, 1) for para in re.split(r"\n\s*\n", page) if para.strip()]
    try:
        text = p.read_text(errors="replace")
    except OSError:
        return []
    if p.suffix.lower() == ".txt":
        out, line = [], 1
        for para in re.split(r"(\n\s*\n)", text):
            if para.strip() and not re.fullmatch(r"\n\s*\n", para):
                out.append((f"line {line}", para))
            line += para.count("\n")
        return out
    paras = _md_paragraphs(text)
    if paras is None:
        withheld["private"] = withheld.get("private", 0) + 1
        return []
    return [(f"line {n}", t) for n, t in paras]


def mask(text: str) -> str:
    text = IBAN.sub("[IBAN masked]", text)
    return CARD.sub(lambda m: "[number masked]" if len(re.sub(r"\D", "", m.group(0))) >= 13 else m.group(0), text)


def leaks(texts: list[str]) -> set[int]:
    """Which of the texts gitleaks flags (their indices). Each text is one
    or more lines; they are sent together, one gitleaks run."""
    if not texts:
        return set()
    # The report goes to a file of its own, in a folder only this run can
    # read, deleted at once. It was asked for at "/dev/stdout", a file
    # gitleaks has to open; where it cannot (a container, a service whose
    # stdout is a socket) it found the secret, ended with 1 and wrote
    # nothing, which read as "nothing found": the passage was sent whole
    # (2026-11-24, the suite's first run on GitHub). Then at "-", which
    # gitleaks reads as its stdout only from 8.22; before that it wrote a
    # file named "-" into whatever folder Longhand stood in (2026-12-05).
    # A run that ends badly and reports nothing has checked nothing.
    #
    # Each finding is given to the text that holds it, by the secret
    # itself, not by its line: gitleaks counts a stdin line from 0 up to
    # 8.26 and from 1 since 8.27, so a line number read the one way sent a
    # token on the first line and withheld the passage before another
    # (2026-12-05, gitleaks 8.24 and 8.26). Hence no --redact: the report
    # holds the secret, in that private folder, for as long as this takes.
    # A finding found in no text is not understood: share nothing.
    try:
        with tempfile.TemporaryDirectory(prefix="longhand-leaks-") as d:
            report = Path(d) / "report.json"
            r = subprocess.run(["gitleaks", "stdin", "--no-banner", "--report-format", "json",
                                "--report-path", str(report)],
                               input="\n".join(texts), capture_output=True, text=True, timeout=30, cwd=d)
            body = report.read_text(encoding="utf-8").strip() if report.exists() else ""
        if r.returncode != 0 and not body:
            return set(range(len(texts)))           # unchecked: share nothing
        found = json.loads(body or "[]")
    except (OSError, subprocess.TimeoutExpired, ValueError):
        return set(range(len(texts)))               # cannot check: share nothing
    bad: set[int] = set()
    for x in found:
        said = [s for s in (x.get("Secret"), x.get("Match")) if isinstance(s, str) and s]
        held = {i for i, t in enumerate(texts) if any(s in t for s in said)}
        if not held:
            return set(range(len(texts)))           # not understood: share nothing
        bad |= held
    return bad


# ------------------------------------------------------------------ search

def terms(words: str) -> list[str]:
    out = []
    for t in re.findall(r"\w[\w'-]*", words.casefold()):
        if len(t) > 2:
            out.append(t[:-1] if len(t) > 4 and t.endswith("s") else t)
    return out


def search(vault: Path, on: dict[str, bool], words: str, cache: Path, folder: str = "", hide=None) -> dict:
    """The passages that hold the most of the words, best first — newest
    note first among equals — each with its file and where in it; and what
    was withheld (counts)."""
    withheld: dict = {}
    want = terms(words)
    if not want:
        return {"hits": [], "withheld": withheld}
    scope = {f: y for f, y in on.items() if not folder or f == folder or f.startswith(folder + "/")}
    budget = {"until": time.monotonic() + PDF_BUDGET}
    found = []
    for p in files(vault, scope, withheld, hide):
        rel = p.relative_to(vault).as_posix()
        for where, para in paragraphs(p, cache, budget, withheld):
            low = para.casefold()
            hits = sum(1 for t in set(want) if t in low)
            if hits:
                found.append((hits, sum(low.count(t) for t in want), rel, where, para))
    found.sort(key=lambda x: (-x[0], -x[1], [-ord(c) for c in x[2]]))
    top = found[:PASSAGES * 2]
    texts = [mask(re.sub(r"\s+\n", "\n", x[4]).strip())[:PASSAGE_CHARS] for x in top]
    bad = leaks(texts)
    if bad:
        withheld["secret"] = withheld.get("secret", 0) + len(bad)
    hits = [{"path": x[2], "where": x[3], "text": t + ("…" if len(x[4]) > PASSAGE_CHARS else "")}
            for i, (x, t) in enumerate(zip(top, texts)) if i not in bad][:PASSAGES]
    if budget.get("skipped"):
        withheld["unread_pdfs"] = budget["skipped"]
    return {"hits": hits, "withheld": withheld}


def read(vault: Path, on: dict[str, bool], rel: str, cache: Path, hide=None, limit: int = 0) -> dict:
    """A file whole, under the same rules: its visible paragraphs with
    their lines (or its pages), up to WHOLE_MAX characters."""
    rel = rel.strip().lstrip("/")
    p = (vault / rel).resolve()
    if vault.resolve() not in p.parents or not p.is_file():
        return {"error": "not a file in the vault"}
    rel = p.relative_to(vault.resolve()).as_posix()
    if _never(rel):
        return {"error": "never shared"}
    if not any(y and (rel == f or rel.startswith(f + "/")) for f, y in on.items()):
        return {"error": "in a folder that is switched off"}
    if hide and hide(rel):
        return {"error": "a day before the agent's horizon"}
    withheld: dict = {}
    paras = paragraphs(p, cache, {"until": time.monotonic() + 30}, withheld)
    if not paras:
        return {"error": "private" if withheld.get("private") else "no text in it"}
    chunks = [f"[{where}]\n{mask(text.strip())}" for where, text in paras]
    bad = leaks(chunks)
    chunks = ["[withheld: looked like a secret]" if i in bad else c for i, c in enumerate(chunks)]
    text, complete = "", True
    for c in chunks:
        if len(text) + len(c) > (limit or WHOLE_MAX):
            complete = False
            break
        text += c + "\n\n"
    return {"path": rel, "text": text.rstrip(), "complete": complete, "withheld": {"secret": len(bad)} if bad else {}}


def say_withheld(w: dict) -> str:
    names = {"private": "private notes", "name": "files by name", "type": "files by type", "place": "files by place",
             "secret": "passages that looked like secrets", "unread_pdfs": "PDFs not read yet",
             "horizon": "days before the horizon"}
    return ", ".join(f"{n} {names.get(k, k)}" for k, n in sorted(w.items()) if n)


# What a line of a note draws, for the user's own search (Ctrl+O ? words):
# the marks of emphasis, a link's target and a block's id are not words,
# and accents fold, as the switcher and the sidebar's find fold them
# ("uber" finds "über", "read chapter" finds "read **chapter**").
_EMPH = re.compile(r"(\*\*|__|~~|==|`)")
_WIKI = re.compile(r"!?\[\[([^\]|#]*)(?:#[^\]|]*)?(?:\|([^\]]*))?\]\]")
_MDLINK = re.compile(r"!?\[([^\]]*)\]\([^)]*\)")
_BLOCK_ID = re.compile(r"\s\^[\w-]+\s*$")
_LEAD = re.compile(r"^\s*(?:>\s*)*(?:#{1,6}\s+|(?:[-*+]|\d+[.)])\s+(?:\[.\]\s+)?)?")
_HEADING = re.compile(r"^#{1,6}\s+(.*?)\s*#*\s*$")
_FENCE = re.compile(r"^\s*(```|~~~)")


def _fold(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", s) if not unicodedata.combining(c)).casefold()


def drawn(line: str) -> str:
    """A line as the page draws it: no emphasis marks, a link as its name,
    no block id, no bullet, box or heading marks, one space between words."""
    t = _WIKI.sub(lambda m: m.group(2) or m.group(1).rsplit("/", 1)[-1], line)
    t = _MDLINK.sub(lambda m: m.group(1), t)
    t = _BLOCK_ID.sub("", t)
    t = _LEAD.sub("", t, count=1)
    t = _EMPH.sub("", t)
    return re.sub(r"\s+", " ", t).strip()


def find_mine(vault: Path, words: str, daily_dir: str = "", agent_dir: str = "agents/longhand", limit: int = 12,
              is_day=None) -> list[dict]:
    """Full-text search across the student's own vault notes (find_mine_counted's hits)."""
    return find_mine_counted(vault, words, daily_dir, agent_dir, limit, is_day)[0]


def find_mine_counted(vault: Path, words: str, daily_dir: str = "", agent_dir: str = "agents/longhand", limit: int = 12,
                      is_day=None) -> tuple[list[dict], int]:
    """Full-text search across the student's own vault notes — local only,
    never sent to a model, so private notes, private callouts and days before
    the horizon are all included. Skips dot-folders and the agent's own dir.
    Matches what a line draws, accents aside; a file gives its three best
    lines, wherever they are in it. A note in the daily folder is a day only
    when its name is one (`is_day`, the configured format). Returns the best
    `limit` hits and how many lines matched in all."""
    want = sorted(set(t for t in re.findall(r"\S+", _fold(words)) if t), key=lambda t: -len(t))
    if not want:
        return [], 0
    phrase = " ".join(re.findall(r"\S+", _fold(words)))
    daily_norm = daily_dir.strip("/")
    agent_norm = agent_dir.strip("/")
    found = []
    total = 0
    for root_dir, dirnames, filenames in os.walk(vault):
        rel_dir = Path(root_dir).relative_to(vault)
        rel_dir_s = "" if rel_dir == Path(".") else rel_dir.as_posix()
        dirnames[:] = sorted(
            d for d in dirnames
            if not d.startswith(".")
            and d not in {".obsidian", ".git", ".stversions", ".stfolder", ".trash"}
            and (not agent_norm or (f"{rel_dir_s}/{d}".strip("/") != agent_norm))
        )
        for name in sorted(filenames):
            if not name.lower().endswith((".md", ".txt")):
                continue
            p = Path(root_dir) / name
            rel = p.relative_to(vault).as_posix()
            if agent_norm and (rel == agent_norm or rel.startswith(agent_norm + "/")):
                continue
            try:
                text = p.read_text(errors="replace")
            except OSError:
                continue
            lines = text.splitlines()
            # The header: between a first `---` and the next. A `---` with
            # none after it is a rule, not a header, and the note is read
            # whole (it was skipped whole).
            body_start = 0
            if lines and lines[0].strip() == "---":
                for k in range(1, len(lines)):
                    if lines[k].strip() == "---":
                        body_start = k + 1
                        break
            if body_start < len(lines) and re.match(r"^\[\[[^\]\n]*\|agent\]\]\s*$", lines[body_start]):
                body_start += 1
            in_daily = bool(daily_norm and rel.startswith(daily_norm + "/") and "/" not in rel[len(daily_norm) + 1:]
                            and rel.endswith(".md"))
            stem = rel[len(daily_norm) + 1:-3] if in_daily else ""
            is_daily = in_daily and (is_day is None or bool(is_day(stem)))
            stamp = stem if is_daily else ""
            heading = ""
            fence = False
            mine = []
            for idx in range(body_start + 1, len(lines) + 1):
                raw = lines[idx - 1]
                if _FENCE.match(raw):
                    fence = not fence
                    continue
                if not fence:
                    h = _HEADING.match(raw)
                    if h:
                        heading = drawn(h.group(1))
                shown = drawn(raw)
                low = _fold(shown)
                matched = sum(1 for t in want if t in low)
                if matched < len(want):
                    continue
                exact = 1 if phrase in low else 0
                snippet = shown
                if len(snippet) > 160:
                    pos = shown.casefold().find(want[0])
                    if pos < 0:
                        pos = max(0, low.find(want[0]))
                    start = max(0, pos - 40)
                    snippet = ("…" if start > 0 else "") + snippet[start:start + 150].strip() + "…"
                mine.append((exact, -idx, {"path": rel, "line": idx, "body_line": max(1, idx - body_start), "date": stamp,
                                           "heading": heading, "text": snippet}))
            total += len(mine)
            # The file's three best lines: an exact phrase low in a note
            # before loose words near its top.
            mine.sort(key=lambda x: (-x[0], -x[1]))
            for exact, neg_idx, hit in mine[:3]:
                found.append((exact, 1 if is_daily else 0, [-ord(c) for c in rel], neg_idx, hit))
    found.sort(key=lambda x: (-x[0], -x[1], x[2], -x[3]))
    return [x[4] for x in found[:max(1, limit)]], total
