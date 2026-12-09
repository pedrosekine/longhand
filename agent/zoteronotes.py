"""Your reading, written back into Zotero (2026-12-09, Pedro: "writing notes
and tags back into Zotero, let's go for this one"; docs/zotero.md, "Your
reading in Zotero").

A paper read in Longhand from a PDF Zotero keeps has a reading note in the
vault (its highlights, questions and comments, its project tags). Zotero
is where the person's library lives, on every computer, on zotero.org and
on the phone, so the reading goes there too:

- **One note per paper**, a child note of the paper's item, written and
  kept up to date by Longhand: what was written above the marks, then each
  mark in page order (its words, its page as a link that opens the PDF in
  Zotero there, its comment). It carries Zotero's automatic tag `Longhand`,
  so all of them are found, or removed, in one go.
- **The paper's projects** as tags on the paper's item: `#adaptable`, as
  Zotero's automatic tags (removed all at once by Zotero's "Delete
  Automatic Tags in This Library"). A tag Longhand added is taken off again
  when the note no longer has it; the person's own tags are never touched.

Never more than that: nothing of the person's is changed or removed. If the
note was changed in Zotero since Longhand last wrote it, it is left as it
is ("changed"); if it was deleted there, it is not written again
("deleted"); either way the person can have it written anew (`force`).

What was written is kept in the vault, `.longhand/zotero-notes.json`
({"version": 1, "notes": {attachment key: {item, note, hash,
seen, tags, at}}}), so the person's other computers, which read the same
library, update the same note.

Writes go through Zotero's local API (Zotero 10 or later), with the key
the person allowed once ("Always Allow", agent/getpdf.py).
"""
from __future__ import annotations

import hashlib
import html
import json
import os
import re
import tempfile
import time
import urllib.error
from pathlib import Path

import getpdf
import zotero as zot

VERSION = 1
TAG = "Longhand"
AUTO = 1          # Zotero's tag type for automatic tags


def ledger_file(cfg: dict) -> Path | None:
    v = cfg.get("vault")
    return Path(str(v)).expanduser() / ".longhand" / "zotero-notes.json" if v else None


def kept(cfg: dict) -> dict[str, dict]:
    f = ledger_file(cfg)
    try:
        got = json.loads(f.read_text()) if f else {}
    except (OSError, ValueError):
        return {}
    notes = got.get("notes") if isinstance(got, dict) else None
    return {str(k): v for k, v in notes.items() if isinstance(v, dict)} if isinstance(notes, dict) else {}


def _keep(cfg: dict, att: str, entry: dict | None) -> None:
    f = ledger_file(cfg)
    if not f:
        return
    notes = kept(cfg)
    if entry is None:
        notes.pop(att, None)
    else:
        notes[att] = entry
    try:
        f.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=f.parent, prefix=".zotero-notes-")
        with os.fdopen(fd, "w") as out:
            json.dump({"version": VERSION, "notes": dict(sorted(notes.items()))}, out, ensure_ascii=False, indent=1)
            out.write("\n")
        os.replace(tmp, f)
    except OSError:
        pass


# ------------------------------------------------------------ the note

def _inline(s: str) -> str:
    """A line of the reading note as Zotero's note HTML: escaped, links
    and emphasis kept plain, `[[x|y]]` as y, **b** and *i*."""
    s = re.sub(r"\[\[([^\]|]+)\|([^\]]+)\]\]", r"\2", s)
    s = re.sub(r"\[\[([^\]]+)\]\]", r"\1", s)
    out = html.escape(s, quote=False)
    out = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", out)
    out = re.sub(r"(?<![*\w])\*(?!\s)(.+?)(?<!\s)\*(?![*\w])", r"<em>\1</em>", out)
    return out


def _paras(text: str) -> list[str]:
    out = []
    for para in re.split(r"\n\s*\n", text.strip()):
        lines = [l.strip() for l in para.splitlines() if l.strip()]
        if not lines:
            continue
        if all(re.match(r"^[-*] ", l) for l in lines):
            out.append("<ul>" + "".join(f"<li>{_inline(l[2:])}</li>" for l in lines) + "</ul>")
        else:
            out.append("<p>" + "<br/>".join(_inline(l) for l in lines) + "</p>")
    return out


def render(att: str, reading: dict) -> str:
    """The note's HTML. `reading`: {title, intro (what was written above
    the marks), tags, marks: [{kind h/q, page, day, text, note}]}."""
    parts = [f"<h1>{html.escape(reading.get('title') or 'Reading')} · read in Longhand</h1>",
             "<p><em>Written by Longhand from your reading note, and kept up to date there: "
             "a change made here stops its updates.</em></p>"]
    if reading.get("tags"):
        parts.append("<p>" + " ".join(html.escape("#" + t) for t in reading["tags"]) + "</p>")
    parts += _paras(reading.get("intro") or "")
    for m in sorted(reading.get("marks") or [], key=lambda m: (m.get("page") or 0)):
        page = int(m.get("page") or 0)
        where = (f'<a href="zotero://open-pdf/library/items/{att}?page={page}">p. {page}</a>' if page else "")
        said = " · ".join(x for x in (where, html.escape(m.get("day") or "")) if x)
        if m.get("kind") == "q":
            parts.append(f"<p><strong>Question</strong> ({said}): {_inline(m.get('text') or '')}</p>")
        else:
            parts.append(f"<blockquote><p>{_inline(m.get('text') or '')}</p></blockquote>"
                         + (f"<p>{said}</p>" if said else ""))
        parts += _paras(m.get("note") or "")
    return '<div data-schema-version="9">' + "\n".join(parts) + "</div>"


def digest(att: str, reading: dict) -> str:
    return hashlib.sha256(render(att, reading).encode("utf-8")).hexdigest()[:16]


def wanted_tags(reading: dict) -> list[str]:
    return sorted({"#" + t.lstrip("#") for t in reading.get("tags") or [] if t.strip("#")})


# ------------------------------------------------------------ where it is

# Why a note cannot be written, kept so the page does not try again on
# every open and every mark (2026-12-09 review): Zotero's own dialog asked
# again each time after a "Deny". For a while, then tried again: the person
# may change their mind, update Zotero, or give the PDF a paper.
HELD = {"refused": 7 * 86400,        # Zotero was told not to let Longhand in
        "unsupported": 86400,        # a Zotero before 10 takes no writes
        "alone": 86400}              # a PDF on its own in Zotero: no paper to hang a note under


def state(cfg: dict, att: str, reading: dict) -> dict:
    """What the PDF's foot shows, asking Zotero nothing: {state, note,
    item, at}. state: "none" (nothing marked yet: nothing to write),
    "new" (never written), "due" (the reading changed since),
    "sent", "changed" (edited in Zotero: left alone), "deleted",
    "failed" (the last try did not reach Zotero: `say` why), or one of
    HELD for a while (not tried again by itself)."""
    e = kept(cfg).get(att) or {}
    marks = reading.get("marks") or []
    base = {"note": e.get("note", ""), "item": e.get("item", ""), "at": e.get("at", 0), "say": e.get("say", "")}
    if e.get("state") in ("changed", "deleted"):
        return {**base, "state": e["state"]}
    if e.get("state") in HELD and time.time() - float(e.get("at") or 0) < HELD[e["state"]]:
        return {**base, "state": e["state"]}
    if not e.get("note"):
        if e.get("state") == "failed":
            return {**base, "state": "failed"}
        return {**base, "state": "new" if marks or reading.get("intro") else "none"}
    if e.get("hash") != digest(att, reading) or e.get("tags") != wanted_tags(reading):
        return {**base, "state": "failed" if e.get("state") == "failed" else "due"}
    return {**base, "state": "sent"}


def _version_of(cfg: dict, key: str) -> tuple[int, dict] | None:
    """(its version, its data), None when Zotero no longer has it. Only a
    404 is "no longer has it": the local API turned off (403) or Zotero
    busy (429, 500) is a failed try, never a note taken for deleted."""
    try:
        got, _ = zot.get(cfg, f"items/{key}")
    except zot.Missing:
        return None
    except zot.ApiOff:
        raise getpdf.Failed("Zotero does not let other apps read it now (Settings → Advanced)", "failed") from None
    except zot.Closed:
        raise getpdf.Failed("Zotero is not open: it is written when Zotero is", "failed") from None
    except urllib.error.HTTPError as e:
        raise getpdf.Failed(f"Zotero answered {e.code}: it is written next time", "failed") from None
    except ValueError:
        raise getpdf.Failed("Zotero's answer could not be read: it is written next time", "failed") from None
    if not isinstance(got, dict) or got.get("deleted") or (got.get("data") or {}).get("deleted"):
        return None
    return int(got.get("version") or (got.get("data") or {}).get("version") or 0), got.get("data") or {}


def send(cfg: dict, att: str, reading: dict, force: bool = False) -> dict:
    """Writes the paper's reading into Zotero: its note (made, or brought
    up to date) and its project tags. Returns `state`."""
    about = zot.about(cfg, att)
    item = about.get("item") or ""
    if not item:
        return {**state(cfg, att, reading), "say": "Zotero does not have this PDF's paper"}
    e = dict(kept(cfg).get(att) or {})
    if e.get("state") in ("changed", "deleted") and not force:
        return state(cfg, att, reading)
    if item == att:
        # A PDF on its own in Zotero: an attachment carries no child note.
        _keep(cfg, att, {**e, "item": item, "state": "alone", "at": int(time.time()),
                         "say": "this PDF is on its own in Zotero, with no paper to write a note under"})
        return state(cfg, att, reading)
    body = render(att, reading)
    h = hashlib.sha256(body.encode("utf-8")).hexdigest()[:16]
    tags = wanted_tags(reading)
    note, seen, wrote = e.get("note", ""), e.get("seen", ""), False
    try:
        with getpdf._ZOTERO:
            sid = getpdf.server_id(cfg)
            key = getpdf.authorize(cfg, sid)
            now = _version_of(cfg, note) if note else None
            if note and now is None and not force:
                _keep(cfg, att, {**e, "state": "deleted", "say": "deleted in Zotero", "at": int(time.time())})
                return state(cfg, att, reading)
            # Changed in Zotero: what it holds is not what Longhand left there
            # (by its words, not its version, which Zotero's sync moves on).
            if note and now is not None and _seen(now[1]) != e.get("seen") and not force:
                _keep(cfg, att, {**e, "state": "changed", "say": "changed in Zotero since Longhand wrote it",
                                 "at": int(time.time())})
                return state(cfg, att, reading)
            if note and now is not None:
                seen = _seen(now[1])
                if now[1].get("note") != body:
                    _write(cfg, sid, key, "PATCH", f"items/{note}", {"note": body}, now[0])
                    wrote = True
            else:
                note = _make(cfg, sid, key, item, body)
                wrote = True
            if wrote:
                # What Zotero holds now, known before the tags are tried: a
                # note made is never made twice, nor a note written taken
                # for one the person changed, when only the tags fail.
                seen = _seen({"note": body})
                try:
                    got = _version_of(cfg, note)
                    seen = _seen(got[1]) if got else seen
                except getpdf.Failed:
                    pass
            _tag(cfg, sid, key, item, tags, e.get("tags") or [])
    except getpdf.Failed as x:
        say = "Zotero is not open: it is written when Zotero is" if "not open" in x.say else x.say
        st = "unsupported" if isinstance(x, getpdf.Unsupported) else "refused" if x.state == "refused" else "failed"
        if st == "refused":
            say = "Zotero was told not to let Longhand write to it"
        entry = {**e, "item": item, "state": st, "say": say, "at": int(time.time())}
        if wrote:
            entry.update(note=note, seen=seen, hash=h)
        _keep(cfg, att, entry)
        return state(cfg, att, reading)
    _keep(cfg, att, {"item": item, "note": note, "seen": seen, "hash": h, "tags": tags,
                     "state": "sent", "say": "", "at": int(time.time())})
    zot.forget()
    return state(cfg, att, reading)


def _write(cfg: dict, sid: str, key: str, method: str, path: str, doc, version: int | None = None) -> int:
    heads = {"Content-Type": "application/json"}
    if version is not None:
        heads["If-Unmodified-Since-Version"] = str(version)
    code, out, rheads = getpdf._write(cfg, sid, key, method, path, json.dumps(doc).encode(), heads)
    if code == 401:
        getpdf.forget_key()
        raise getpdf.Failed("Zotero no longer lets Longhand in: open the PDF again to be asked", "failed")
    if code == 412:
        raise getpdf.Failed("Zotero changed it at the same moment: it is written next time", "failed")
    if code >= 300:
        raise getpdf.Failed(f"Zotero did not take it ({code})", "failed")
    try:
        return int(rheads.get("last-modified-version") or 0)
    except ValueError:
        return 0


def _seen(data: dict) -> str:
    """The note's words as Zotero holds them, in short."""
    return hashlib.sha256(str(data.get("note") or "").encode("utf-8")).hexdigest()[:16]


def _make(cfg: dict, sid: str, key: str, item: str, body: str) -> str:
    code, out, _ = getpdf._write(cfg, sid, key, "POST", "items",
                                 json.dumps([{"itemType": "note", "parentItem": item, "note": body,
                                              "tags": [{"tag": TAG, "type": AUTO}], "collections": [],
                                              "relations": {}}]).encode(),
                                 {"Content-Type": "application/json"})
    if code == 401:
        getpdf.forget_key()
        raise getpdf.Failed("Zotero no longer lets Longhand in: open the PDF again to be asked", "failed")
    got = json.loads(out.decode("utf-8") or "{}") if code < 300 else {}
    new = str((got.get("success") or {}).get("0") or "")
    if not new:
        failed = ((got.get("failed") or {}).get("0") or {}).get("message", "") if isinstance(got, dict) else ""
        raise getpdf.Failed(f"Zotero did not take the note ({code}{': ' + failed if failed else ''})", "failed")
    return new


def _tag(cfg: dict, sid: str, key: str, item: str, tags: list[str], ours: list[str]) -> None:
    """The paper's item given the project tags, and those Longhand added
    before and no longer wanted taken off; nothing else of its tags."""
    got = _version_of(cfg, item)
    if not got:
        return
    version, data = got
    have = [t for t in data.get("tags") or [] if isinstance(t, dict) and t.get("tag")]
    names = {t["tag"] for t in have}
    keep = [t for t in have if not (t["tag"] in ours and t["tag"] not in tags and int(t.get("type") or 0) == AUTO)]
    add = [{"tag": t, "type": AUTO} for t in tags if t not in names]
    if add or len(keep) != len(have):
        _write(cfg, sid, key, "PATCH", f"items/{item}", {"tags": keep + add}, version)


def forget(cfg: dict, att: str) -> None:
    """Longhand stops knowing the note (it is not deleted in Zotero)."""
    _keep(cfg, att, None)
