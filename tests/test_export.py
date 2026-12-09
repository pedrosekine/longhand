"""A note's blocks as a PDF (2026-11-04, the first diary): the section a
line is in, from its upmost heading; which blocks start in or out; the
layer's marks gone and the words kept; the two looks; where the file goes,
never over one an export did not make; and the Downloads inbox never
taking an export for a course document. Against export.py directly, and
the CLI against a throwaway vault (the PDF itself only where Longhand's
own Typst and pandoc are fetched already, or LONGHAND_ENGINE_TEST=1 lets
the test fetch them, as CI does).

Run: python3 tests/test_export.py
"""
import datetime as dt
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
AGENT = ROOT / "agent" / "longhand-agent"
sys.path.insert(0, str(ROOT / "agent"))
import blocks  # noqa: E402
import documents as doclib  # noqa: E402
import engines  # noqa: E402
import export  # noqa: E402

failures = 0

NOTE = """[[agents/longhand/daily/2026-11-02|agent]]

# Project brief #studio
Brief words.

# Reflective Research Diary - 2026.11.02 #studio
- [x] one diary a week until Feb 4th ✅ 2026-11-04
## What has happened
It began with the #studio kick-off, see [[Kick-off notes|the kick-off]] and [[Design Lab]].
## What I have learned
> [!private]
> not for the teachers

> *how do we even define it?*
- first point 📅 2026-11-13 ^d58
- second point
### A smaller heading
Words under it. ^abc-1
# Something else #thesis
Not this.
"""


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def units() -> None:
    bl = blocks.split(NOTE)
    line = NOTE.splitlines().index("## What has happened") + 1
    first, end, title = export.section(bl, line)
    check(title is not None and bl[title]["text"].startswith("# Reflective"),
          "a line under a ## is in the section of its upmost heading, the #")
    check(bl[end]["text"].startswith("# Something else") and all(
        not b["text"].startswith("# Project") for b in bl[first:end]),
          "…which ends at the next heading as high, and starts after the one before")
    check(export.section(bl, None)[:2] == (0, len(bl)), "no line: the whole note")
    check(export.section(bl, 0)[2] is not None and export.section(bl, 0)[:2] == (0, len(bl)),
          "a line above every heading: the whole note too")
    check(export.title_of(bl[title]["text"]) == "Reflective Research Diary - 2026.11.02",
          "the title is the heading's words without its tag")

    why = {b["text"].splitlines()[0][:12]: export.starts_in(b) for b in bl}
    check(why["[[agents/lon"] == (False, "Longhand's link to the agent"), "Longhand's agent link starts out")
    check(why["- [x] one di"] == (False, "a checkbox"), "a checkbox starts out")
    check(why["> [!private]"] == (False, "private"), "a private block starts out")
    check(why["- first poin"] == (True, "") and why["> *how do we"] == (True, ""),
          "a plain list item and a quote start in")

    check(export.clean_line("It began with the #studio kick-off, see [[Kick-off notes|the kick-off]] and [[Design Lab]].")
          == "It began with the kick-off, see the kick-off and Design Lab.",
          "tags go, a wikilink keeps its words (its alias, else its name)")
    check(export.clean_line("- first point 📅 2026-11-13 ^d58") == "- first point", "task dates and block ids go")
    check(export.clean_line("- a ⏫ thing ⏳ 2026-11-03 📅 2026-11-05 17:00") == "- a thing",
          "priorities and dated times go")
    check(export.clean_line("[[agents/longhand/daily/2026-11-02|agent]]") == "agent", "a path's alias")
    check(export.clean_line("C# and #1 and a.b/#frag stay") == "C# and #1 and a.b/#frag stay",
          "what only looks like a tag stays")

    kept = [b for b in bl[first:end] if export.starts_in(b)[0] and b is not bl[title]]
    body = export.assemble(kept, 0, lambda name: None)
    check("- first point\n- second point" in body, "list items next to each other stay one list")
    check("not for the teachers" not in body and "one diary a week" not in body, "nothing that starts out is there")
    check("### A smaller heading" in body and "Words under it." in body and "^abc" not in body,
          "a smaller heading keeps its level under a # title")
    shifted = export.assemble([blocks.split("### Deep\ntext")[0]], 1, lambda name: None)
    check(shifted.startswith("## Deep"), "under a ## title, ### moves up to ##")
    check(export.words("## Not counted\nOne two three.\n- four five") == 5, "words: the prose, not the headings")
    callout = export.clean(blocks.split("> [!note] A title\n> words")[0], 0, lambda n: None)
    check(callout == "> **A title**\n> words", "a callout's kind becomes its title in bold")
    pic = pathlib.Path("/vault/a picture.png")         # a path only: never written
    check(export.clean(blocks.split("![[a picture.png]]")[0], 0, lambda n: pic) == f"![](<{pic}>)"
          and export.clean(blocks.split("![[gone.png]]")[0], 0, lambda n: None) == "",
          "a picture by its path, and one not found is left out")

    # Markdown's own pictures go as embeds do (2026-12-09 review): a PDF's
    # Typst and the Overleaf .zip read only what is copied beside them.
    with tempfile.TemporaryDirectory() as t:
        t = pathlib.Path(t)
        (t / "img").mkdir()
        (t / "img" / "a b.png").write_bytes(b"png")
        (t / "notes #draft").mkdir()
        (t / "notes #draft" / "c.png").write_bytes(b"png")
        find = export.finder(t / "note.md", t, t)
        one = lambda s: blocks.split(s)[0]
        check(export.clean(one("See ![A plot](img/a%20b.png \"t\") and ![gone](nope.png)"), 0, find)
              == f"See ![A plot](<{t / 'img' / 'a b.png'}>) and *gone*"
              and export.lost(one("![gone](nope.png) ![w](https://e.org/x.png)"), find) == ["nope.png"],
              "a Markdown picture by its path beside the note; one not found keeps its words, and is said")
        check(export.clean(one("![[c.png]] and `![[c.png]]`"), 0, find) == f"![](<{t / 'notes #draft' / 'c.png'}>) and `![[c.png]]`"
              and export.lost(one("`![[gone.png]]`"), find) == [],
              "…a #word in its folder's name kept, and an embed written in inline code left as code")
        body = export.assemble(export.split("![A plot](img/a%20b.png)\n\n```\n![c](img/a%20b.png)\n```\n\n"
                                            "![web](https://e.org/x.png) `![i](x.png)`\n"), 0, find)
        out, left = t / "out", []
        out.mkdir()
        got = export.pictures(body, out, (), left)
        check(got == "![A plot](<picture-1.png>)\n\n```\n![c](img/a%20b.png)\n```\n\n*web* `![i](x.png)`\n"
              and [p.name for p in out.iterdir()] == ["picture-1.png"] and left == ["https://e.org/x.png"],
              f"…copied beside the page; code left as written; an address Typst cannot fetch kept as its words ({got!r})")

    fakes = pathlib.Path(tempfile.mkdtemp(prefix="export-test-pandoc-"))
    for v in ("3.1.11", "3.10.1"):
        (fakes / v).write_text(f"#!/bin/sh\necho 'pandoc {v}'\n")
        (fakes / v).chmod(0o755)
    check(os.name == "nt" or (export.reader(str(fakes / "3.1.11")) == export.READER.replace("+mark", "")
                              and export.reader(str(fakes / "3.10.1")) == export.READER),
          "a pandoc before 3.1.12 is asked without `mark`, which it does not know")
    shutil.rmtree(fakes, ignore_errors=True)

    check(export.name_words("Reflective Research Diary - 2026.11.02 #studio") == {"reflective", "research", "diary"},
          "a name's words: no tags, numbers or dates")
    secs = [{"date": "2026-11-09", "line": 3, "level": 1, "heading": "Reflective Research Diary - 2026.11.09 #studio"},
            {"date": "2026-11-02", "line": 2, "level": 1, "heading": "Reflective Research Diary - 2026.11.02 #studio"},
            {"date": "2026-11-03", "line": 0, "level": 1, "heading": "Team meeting #studio"},
            {"date": "2026-11-16", "line": 1, "level": 1, "heading": "Reflective Research Diary - 2026.11.16 #studio"},
            {"date": "2026-11-04", "line": 5, "level": 0, "heading": ""}]
    got = export.candidates(secs, "Reflective Research Diary 2", dt.date(2026, 11, 13), "%Y-%m-%d")
    check([c["date"] for c in got] == ["2026-11-09", "2026-11-02", "2026-11-03", "2026-11-16"],
          "a deadline's section: the headings that share its words, newest first; then the rest, never dropped")
    check([c["late"] for c in got] == [False, False, False, True],
          "…and those written after its day last, marked late (late work, or more time given)")
    got = export.candidates(secs, "Pilot study", dt.date(2026, 11, 13), "%Y-%m-%d")
    check([c["date"] for c in got] == ["2026-11-09", "2026-11-03", "2026-11-02", "2026-11-16"],
          "…and when none does, every headed section by its day, newest first")
    later = secs + [{"date": "2026-11-20", "line": 0, "level": 1, "heading": "Diary, late #studio"}]
    got = export.candidates(later, "Pilot study", dt.date(2026, 11, 13), "%Y-%m-%d")
    check([c["date"] for c in got if c["late"]] == ["2026-11-16", "2026-11-20"],
          "…the late ones nearest its day first")

    # Fenced code is one block, written as it is (2026-11-28, the export pass).
    code = "# Notes\nBefore it.\n```python\n# a comment, no heading\n- no item\nx = '#ffffff'  # #todo\n```\nAfter it.\n"
    cb = export.split(code)
    check([b["kind"] for b in cb] == ["heading", "paragraph", "code", "paragraph"],
          f"a fenced block is one block: its # comment is no heading ({[b['kind'] for b in cb]})")
    check(export.section(cb, 5)[:2] == (0, 4), "…so a section never splits inside code")
    check(export.clean(cb[2], 0, lambda n: None) == "\n".join(code.splitlines()[2:7]),
          "…and goes as written: its #todo and #ffffff stay")
    check(export.words(export.assemble(cb[1:], 0, lambda n: None)) == 4, "…and its words are not the prose's")
    check([b["hash"] for b in export.split(NOTE)] == [b["hash"] for b in blocks.split(NOTE)],
          "a note without fences: blocks.py's own blocks and hashes")
    check(export.split("a\n```\nnever closed\n# x")[-1]["kind"] == "code", "a fence never closed runs to the end")
    check(export.clean_line("use `#include` and `a[[0]]` with #tag") == "use `#include` and `a[[0]]` with",
          "inline code keeps its # and brackets; a tag outside it goes")
    check(export.clean_line("a -> b <- c <-> d `x->y` [l](http://a->b)", True)
          == "a → b ← c ↔ d `x->y` [l](http://a->b)",
          "arrows written as the note draws them, never in code or a link")
    check(export.clean_line("a -> b") == "a -> b", "…and only when asked (a face that has them)")
    check(export.clean(blocks.split("> [!warning]\n> careful")[0], 0, lambda n: None) == "> **Warning**\n> careful"
          and export.clean(blocks.split("> [!my-tip]-\n> x")[0], 0, lambda n: None) == "> **My tip**\n> x",
          "a callout with no title of its own says its kind")
    check(export.words("- [x] done, see [the notes](https://example.com/a/b/c)") == 4,
          "words: a link's label, not its address; a box is no word")
    check(export.shown(blocks.split("- [ ] read **chapter 2** of [[papers/Moser 2026|Moser]] #thesis 📅 2026-11-13 ^d1")[0])
          == "- [ ] read chapter 2 of Moser"
          and export.shown(blocks.split("> [!note] Seen\n> *quoted* -> [here](https://x.y)")[0]) == "Seen\nquoted → here"
          and export.shown(blocks.split("### Deep #studio")[0]) == "Deep",
          "the sheet's rows: the words that go, without the marks")
    pic = pathlib.Path("/vault/a picture.png")
    check(export.lost(blocks.split("![[a picture.png]] ![[gone.png]] ![[Other note]]")[0],
                      lambda n: pic if n == "a picture.png" else None) == ["gone.png", "Other note"],
          "what will be missing: a picture not found, an embedded note")

    projects = [{"name": "Design Studio", "tag": "studio"}, {"name": "Master Thesis", "tag": "thesis"}]
    check(export.course_of(bl, first, end, title, projects) == "Design Studio", "the course from the title's tag")

    got = export.look_vars("omarchy", {"background": "2A2A25", "foreground": "EFEDE4", "accent": "#F5845B"})
    pairs = dict(got[i + 1].split("=", 1) for i in range(0, len(got), 2))
    check(set(got[::2]) == {"-V"} and pairs["lh-bg"] == "#2A2A25" and pairs["lh-fg"] == "#EFEDE4"
          and pairs["lh-accent"] == "#F5845B" and pairs["lh-link"] == "#F5845B" and pairs["lh-dim"] == "#EFEDE4",
          f"omarchy: the theme's ground, text and accent, for the template ({pairs})")
    check(export.look_vars("minimal", {"background": "2A2A25", "foreground": "EFEDE4"}) == []
          and export.look_vars("omarchy", {}) == [],
          "minimal is a white page, and so is omarchy with no theme to read")
    typ = export.TEMPLATE.read_text()
    check("lh-bg" in typ and "fill: lh-bg" in typ and "highlight" in typ and "mix" in typ,
          "the template draws the ground, and a highlight in the accent sunk into it, not yellow under light text")
    import re
    lets = {m.group(1): m.start() for m in re.finditer(r"#let (lh-[a-z]+) =", typ)}
    early = sorted({m.group(1) for m in re.finditer(r"(?<![$\w-])(lh-[a-z]+)(?![$\w-])", typ)
                    if m.group(1) not in lets or m.start() < lets[m.group(1)]
                    and not typ[typ.rfind("\n", 0, m.start()) + 1:m.start()].startswith("#let")})
    check(not early, f"the template uses each colour after it is defined ({early}); Typst stops on one before")
    check('numbering: "1"' in typ and "counter(page)" in typ, "every page numbered at its foot, as xelatex's were")
    check("#show <refs>: set par(hanging-indent:" in typ,
          "the papers cited with a hanging indent (pandoc labels citeproc's list <refs>)")
    check("$if(monofont)$" in typ and export.code_font("No Such Mono XYZ") in ("",) + export.MONOS,
          "code in the page's code face, else the first monospaced face installed, else Typst's own")
    check(export.font() == "Adwaita Sans" and export.font("No Such Face Here") == "Adwaita Sans",
          "the face: the page's own Adwaita Sans, from its cuts, when none asked for is installed")
    check(export.face_options("Adwaita Sans") == ["-V", "mainfont=Adwaita Sans"]
          and export.fonts_dir("Adwaita Sans") == export.OWN_CUTS and export.fonts_dir("Some Face") is None
          and export.face_options("Some Face") == ["-V", "mainfont=Some Face"] and export.face_options("") == [],
          "…found by Typst in its own cuts, so its bold and italic are its own")
    with tempfile.TemporaryDirectory() as t:
        toml = pathlib.Path(t) / "colors.toml"
        toml.write_text('mode = "dark"\naccent = "#F5845B"\nbackground = "#2A2A25"\n')
        check(export.theme_colors(toml) == {"accent": "F5845B", "background": "2A2A25"},
              "the theme's colours read from its colors.toml")

    check(export.file_name("Diary: 1/2?") == "Diary 1 2.pdf", "a title made a file name")
    with tempfile.TemporaryDirectory() as t:
        d = pathlib.Path(t)
        (d / "Diary.pdf").write_bytes(b"theirs")
        check(export.place(d, "Diary", set()).name == "Diary (2).pdf", "never over a file an export did not make")
        check(export.place(d, "Diary", {str(d / "Diary.pdf")}).name == "Diary.pdf", "…but over its own")

    with tempfile.TemporaryDirectory() as t:
        d = pathlib.Path(t)
        mine, theirs = d / "Diary.pdf", d / "Slides.pdf"
        mine.write_bytes(b"%PDF-1.4 mine")
        theirs.write_bytes(b"%PDF-1.4 theirs")
        found = [{"src": str(p), "tag": "studio", "course": "Design Studio", "why": "", "got": "2026-11-04T10:00"}
                 for p in (mine, theirs)]
        new = doclib.proposals(found, [], d / "vault", "projects", skip={doclib.content_hash(mine)})
        check([pathlib.Path(x["src"]).name for x in new] == ["Slides.pdf"],
              "the Downloads inbox never proposes filing an export")

    if os.name == "nt":
        have = export.installed_fonts()
        check("Segoe UI" in have or "Arial" in have, "Windows font discovery finds system fonts without fc-list")
        sample = "Segoe UI" if "Segoe UI" in have else "Arial"
        check(export.font(sample) == sample, f"export.font({sample!r}) resolves an installed Windows face")
        check(export.font("NoSuchLonghandFontXYZ") == export.font(),
              "export.font passes over a face asked for that is not installed")
        check(export.font() == "Adwaita Sans" and export.fonts_dir("Adwaita Sans") == export.OWN_CUTS,
              "with no face asked for, the page's own Adwaita Sans from its cuts, not pandoc's Computer Modern")

        # No theme file on Windows: the omarchy look is Windows' own light
        # or dark and accent, as the page draws there.
        sys.path.insert(0, str(ROOT / "windows"))
        import palette  # noqa: E402
        for dark in (False, True):
            got = palette.theme(dark)
            check(got["background"] == palette.GROUND[dark][0] and got["foreground"] == palette.GROUND[dark][1]
                  and got["accent"].startswith("#") and len(got["accent"]) == 7,
                  f"Windows' {'dark' if dark else 'light'} ground, text and accent under a theme's names")
        if not export.COLORS.is_file():
            got = export.theme_colors()
            check({"background", "foreground", "accent", "muted", "blue"} <= set(got)
                  and all(len(v) == 6 and not v.startswith("#") for v in got.values()),
                  "no colors.toml on Windows: the colours of the theme picked in Settings (Longhand's, or Windows's own under System)")
            check(export.look_vars("omarchy", got)[1].startswith("lh-bg=#"),
                  "…and the omarchy look is drawn in them, not a white page")
        with tempfile.TemporaryDirectory() as t:
            check(export.theme_colors(pathlib.Path(t) / "none.toml") == {},
                  "a colors.toml asked for by name and missing is still no colours")

    if sys.platform == "darwin":
        have = export.installed_fonts()
        check("Helvetica Neue" in have or "Helvetica" in have, "macOS font discovery finds system fonts via CoreText")
        sample = "Helvetica Neue" if "Helvetica Neue" in have else "Helvetica"
        check(export.font(sample) == sample, f"export.font({sample!r}) resolves an installed macOS face")
        check(export.font("NoSuchLonghandFontXYZ") == export.font(),
              "export.font passes over a face asked for that is not installed")
        sys.path.insert(0, str(ROOT / "macos"))
        import palette as mac_palette  # noqa: E402
        for dark in (False, True):
            got = mac_palette.theme(dark)
            check(got["background"] == mac_palette.GROUND[dark][0] and got["foreground"] == mac_palette.GROUND[dark][1]
                  and got["accent"].startswith("#") and len(got["accent"]) == 7,
                  f"macOS's {'dark' if dark else 'light'} ground, text and accent under a theme's names")
        if not export.COLORS.is_file():
            got = export.theme_colors()
            check({"background", "foreground", "accent", "muted", "blue"} <= set(got)
                  and all(len(v) == 6 and not v.startswith("#") for v in got.values()),
                  "no colors.toml on macOS: the colours of the theme picked in Settings (Longhand's, or macOS's own under System)")
            check(export.look_vars("omarchy", got)[1].startswith("lh-bg=#"),
                  "…and the omarchy look is drawn in them, not a white page")


def end_to_end() -> None:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="export-test-"))
    vault = tmp / "vault"
    (vault / "Daily").mkdir(parents=True)
    (vault / "Daily" / "2026-11-02.md").write_text(NOTE)
    folder = vault / "agents" / "longhand" / "knowledge" / "projects"
    folder.mkdir(parents=True)
    (folder / "studio.md").write_text("# Design Studio\n\n- Tag: `#studio`\n")
    cfgdir = tmp / "config"
    (cfgdir / "longhand").mkdir(parents=True)
    cfg = cfgdir / "longhand" / "config.json"
    out = tmp / "Downloads"
    cfg.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily", "format": "YYYY-MM-DD"},
                               "agentDir": "agents/longhand",
                               "export": {"author": "A. Student", "dir": str(out)}}))
    state = tmp / "state"
    env = dict(os.environ, LONGHAND_CONFIG=str(cfg), XDG_STATE_HOME=str(state), XDG_CONFIG_HOME=str(cfgdir))

    def agent(*args, ok=True):
        r = subprocess.run([sys.executable, str(AGENT), *args], capture_output=True, text=True, env=env)
        if ok:
            assert r.returncode == 0, r.stderr + r.stdout
        return r

    line = str(NOTE.splitlines().index("It began with the #studio kick-off, see [[Kick-off notes|the kick-off]] and [[Design Lab]]."))
    got = json.loads(agent("export", "--date", "2026-11-02", "--line", line, "--list").stdout)
    check(got["title"] == "Reflective Research Diary - 2026.11.02" and got["course"] == "Design Studio"
          and got["author"] == "A. Student" and got["date"] == "2 November 2026",
          f"--list: the title, course, author and day ({got['title']!r}, {got['course']!r})")
    check(got["pdf"] == str(out / "Reflective Research Diary - 2026.11.02.pdf"), "…and the file it would write, in Settings' folder")
    ins = [r["text"].splitlines()[0] for r in got["blocks"] if r["in"]]
    check("## What has happened" in ins and not any(t.startswith("- [x]") for t in ins)
          and not any("Project brief" in t or "Something else" in t for t in ins),
          "…and the section's blocks, each in or out")
    check(not out.exists(), "--list writes nothing")
    check(sum(r["words"] for r in got["blocks"] if r["in"]) == got["words"],
          "each block's words add up to the whole, for the sheet's count")

    sel = NOTE.splitlines().index("- first point 📅 2026-11-13 ^d58")
    got = json.loads(agent("export", "--date", "2026-11-02", "--select", f"{sel}:{sel + 1}", "--list").stdout)
    check([r["text"].splitlines()[0] for r in got["blocks"] if r["in"]] == ["- first point 📅 2026-11-13 ^d58", "- second point"]
          and any(r["why"] == "outside the selection" for r in got["blocks"]),
          "a selection: only the blocks it touches, in its section")
    box = NOTE.splitlines().index("- [x] one diary a week until Feb 4th ✅ 2026-11-04")
    got = json.loads(agent("export", "--date", "2026-11-02", "--select", f"{box}:{box + 5}", "--list").stdout)
    ins = {r["text"].splitlines()[0][:12]: r["in"] for r in got["blocks"]}
    why = {r["text"].splitlines()[0][:12]: r["why"] for r in got["blocks"]}
    check(ins["- [x] one di"] and not ins["> [!private]"] and why["> [!private]"] == "private",
          "…a checkbox selected goes in; a private block selected stays out")
    two = NOTE.splitlines().index("Words under it. ^abc-1")
    got = json.loads(agent("export", "--date", "2026-11-02", "--select", f"{two}:{two + 1}", "--list").stdout)
    check([r["text"] for r in got["blocks"] if r["in"]] == ["Words under it. ^abc-1", "# Something else #thesis"],
          f"a selection into the next section: its blocks there too ({[r['text'] for r in got['blocks'] if r['in']]})")
    pick = next(r["hash"] for r in got["blocks"] if r["text"].startswith("> [!private]"))
    got = json.loads(agent("export", "--date", "2026-11-02", "--line", line, "--blocks", pick, "--list").stdout)
    check([r["kind"] for r in got["blocks"] if r["in"]] == ["callout"], "--blocks: the person's picks, a private one too")
    first = next(r for r in got["blocks"] if r["text"] == "- second point")
    check(first["show"] == "- second point" and first["level"] == 0 and first["lost"] == []
          and next(r for r in got["blocks"] if r["kind"] == "heading" and r["why"] != "the title")["level"] == 2,
          "each row says what it shows, its level, and what it will miss")

    (vault / "Daily" / "2026-11-05.md").write_text("# Twice\n\n---\n\nOne.\n\n---\n\nTwo.\n\n---\n")
    got = json.loads(agent("export", "--date", "2026-11-05", "--line", "0", "--list").stdout)
    rules = [r for r in got["blocks"] if r["text"] == "---"]
    check(len(rules) == 3 and len({r["hash"] for r in rules}) == 1, "three rules: one hash")
    got = json.loads(agent("export", "--date", "2026-11-05", "--line", "0", "--list",
                           "--blocks", f"{rules[1]['start']}:{rules[1]['hash']}").stdout)
    check([r["start"] for r in got["blocks"] if r["in"]] == [rules[1]["start"]],
          "--blocks START:HASH picks one of identical blocks, not all three")
    got = json.loads(agent("export", "--date", "2026-11-05", "--line", "0", "--list",
                           "--blocks", f"{rules[1]['start'] + 1}:{rules[1]['hash']}").stdout)
    check(sum(r["in"] for r in got["blocks"]) == 1, "…moved a line, the nearest with its words")
    got = json.loads(agent("export", "--date", "2026-11-05", "--line", "0", "--list", "--blocks", rules[0]["hash"]).stdout)
    check(sum(r["in"] for r in got["blocks"]) == 3, "…and a bare hash (the page before) every block with it")
    r = agent("export", "--date", "2026-11-29", "--list", ok=False)
    check(r.returncode == 2 and "nothing is written on 29 November 2026 yet" in r.stderr and str(vault) not in r.stderr,
          f"a day with no note says so, not its path ({r.stderr.strip()!r})")

    (cfgdir / "longhand" / "settings.json").write_text(json.dumps({"export": {"author": "B. Student"}}))
    got = json.loads(agent("export", "--date", "2026-11-02", "--line", line, "--list").stdout)
    check(got["author"] == "B. Student" and got["pdf"].startswith(str(out)),
          "the name set from the page joins config.json's export, its folder kept")
    (cfgdir / "longhand" / "settings.json").unlink()

    r = agent("export", "--date", "2026-11-02", "--look", "pink", ok=False)
    check(r.returncode == 2 and "--look" in r.stderr, "an unknown look is refused")
    r = agent("export", "--file", "../outside.md", ok=False)
    check(r.returncode == 2 and "outside the vault" in r.stderr, "a file outside the vault is refused")
    cfg.write_text(json.dumps(dict(json.loads(cfg.read_text()), export={"dir": str(vault / "Daily")})))
    r = agent("export", "--date", "2026-11-02", "--line", line, ok=False)
    check(r.returncode == 2 and "refusing to write under the daily folder" in r.stderr
          and not any(p.suffix == ".pdf" for p in (vault / "Daily").iterdir()),
          "never into the notes, wherever Settings points")
    cfg.write_text(json.dumps(dict(json.loads(cfg.read_text()), export={"author": "A. Student", "dir": str(out)})))

    (vault / "Daily" / "2026-11-03.md").write_text("# Reflective Research Diary - 2026.11.03 #studio\nThe second week.\n")
    got = json.loads(agent("export", "--for", "Reflective Research Diary 2", "--tag", "studio", "--due", "2026-11-13", "--list").stdout)
    check(got["from"]["date"] == "2026-11-03" and got["from"]["of"] == 3 and not got["from"]["late"]
          and got["title"] == "Reflective Research Diary 2"
          and got["pdf"].endswith("Reflective Research Diary 2.pdf") and got["date"] == "3 November 2026",
          f"--for a deadline: its likeliest section, named after it ({got.get('from')})")
    got = json.loads(agent("export", "--for", "Reflective Research Diary 2", "--tag", "studio", "--due", "2026-11-13",
                           "--pick", "1", "--list").stdout)
    check(got["from"]["date"] == "2026-11-02" and got["from"]["pick"] == 1, "--pick: the next one found")
    got = json.loads(agent("export", "--for", "Reflective Research Diary 2", "--tag", "studio", "--due", "2026-10-01",
                           "--list").stdout)
    check(got["from"]["late"] and got["from"]["date"] == "2026-11-02",
          f"nothing written by its day: what was written after, said as late ({got['from']})")
    r = agent("export", "--for", "Pilot", "--tag", "nosuch", ok=False)
    check(r.returncode == 2 and "no section of #nosuch" in r.stderr, "no section of its course at all: said, not guessed")

    # A first export's engines as they come: `status:` lines on stderr, a
    # step a megabyte, for the sheet's foot (the engines played here).
    played = ("import importlib.machinery, importlib.util, sys\n"
              f"loader = importlib.machinery.SourceFileLoader('la', {str(AGENT)!r})\n"
              "la = importlib.util.module_from_spec(importlib.util.spec_from_loader('la', loader))\n"
              "loader.exec_module(la)\n"
              "def render(body, meta, look, colors, face, out, beside, progress=None, **kw):\n"
              "    for done in (0, 1 << 19, 1 << 20, (1 << 20) + 5, 3 << 20):\n"
              "        progress('typst', done, 3 << 20)\n"
              "    out.parent.mkdir(parents=True, exist_ok=True)\n"
              "    out.write_bytes(b'%PDF-1.4')\n"
              "    return {}\n"
              "la.exportlib.render = render\n"
              "sys.exit(la.main(sys.argv[1:]))\n")
    r = subprocess.run([sys.executable, "-c", played, "export", "--date", "2026-11-02", "--line", line,
                        "--out", str(tmp / "played")], capture_output=True, text=True,
                       env=dict(env, XDG_STATE_HOME=str(tmp / "played-state")))
    said = [l for l in r.stderr.splitlines() if l.startswith("status:")]
    check(r.returncode == 0 and said == ["status: getting Typst · 0 of 3 MB, the first time only…",
                                         "status: getting Typst · 1 of 3 MB, the first time only…", "status: writing"],
          f"a first export says its engines' download as it comes, a step a megabyte, then that it writes "
          f"({said}, {r.stderr[-300:]!r})")

    if not os.environ.get("LONGHAND_ENGINE_TEST") and engines.missing():
        print("skip the PDF itself: Longhand's Typst and pandoc are not fetched (LONGHAND_ENGINE_TEST=1 fetches them)")
        return
    made = json.loads(agent("export", "--date", "2026-11-02", "--line", line).stdout)
    pdf = pathlib.Path(made["pdf"])
    check(pdf.is_file() and pdf.read_bytes()[:5] == b"%PDF-", "the PDF is made")
    text = subprocess.run(["pdftotext", str(pdf), "-"], capture_output=True, text=True).stdout \
        if shutil.which("pdftotext") else ""
    if text:
        check("Reflective Research Diary" in text and "A. Student" in text and "Design Studio" in text
              and "It began with the kick-off" in text, "…with its header and the kept words")
        check("#studio" not in text and "not for the teachers" not in text and "one diary a week" not in text
              and "d58" not in text, "…and without what was left out")
    check(not made["replaces"], "a first export replaces nothing")
    listed = json.loads(agent("export", "--date", "2026-11-02", "--line", line, "--list").stdout)
    check(listed["replaces"], "…a second says it will replace its own")
    (out / "Theirs.pdf").write_bytes(b"%PDF-1.4 theirs")
    listed = json.loads(agent("export", "--date", "2026-11-02", "--line", line, "--list").stdout)
    check(listed["taken"] == sorted([pdf.name, "Theirs.pdf"]) and listed["ours"] == [pdf.name],
          "…and lists the folder's PDFs and which an export made, for the sheet to name any title's file")
    (out / "Theirs.pdf").unlink()
    again = json.loads(agent("export", "--date", "2026-11-02", "--line", line, "--look", "omarchy").stdout)
    check(again["pdf"] == made["pdf"] and len(list(out.glob("*.pdf"))) == 1, "a second export replaces its own file")
    record = json.loads((state / "longhand" / "exports.json").read_text())["files"]
    check(len(record) == 1 and record[0]["sha256"] == doclib.content_hash(pdf), "…and the record holds what it is now")
    check(not list(out.glob(".*")), "no half-written file is left beside it")
    got = json.loads(agent("export", "--for", "Reflective Research Diary 9", "--tag", "studio", "--due", "2026-11-02",
                           "--list").stdout)
    check(got["from"]["before"] == ["Reflective Research Diary - 2026.11.02"],
          f"…and a deadline's export says that section was exported before, and as what ({got['from']['before']})")
    got = json.loads(agent("export", "--for", "Project brief 9", "--tag", "studio", "--due", "2026-11-02",
                           "--list").stdout)
    check(got["from"]["heading"] == "Project brief" and got["from"]["before"] == [],
          f"…but not another section of that day ({got['from']})")

    # Code and a highlight on the theme's ground: the PDF is made.
    (vault / "Daily" / "2026-11-06.md").write_text("# Code #studio\n==marked== -> on\n```python\n# c\nx = 1\n```\n")
    made = json.loads(agent("export", "--date", "2026-11-06", "--line", "1", "--look", "omarchy").stdout)
    text = subprocess.run(["pdftotext", made["pdf"], "-"], capture_output=True, text=True).stdout \
        if shutil.which("pdftotext") else ""
    check(pathlib.Path(made["pdf"]).is_file() and (not text or ("→ on" in text and "# c" in text)),
          f"…code and a highlight in the omarchy look, the arrow drawn ({text!r})")

    # A table longer than a page breaks across pages (2026-12-09 review: in
    # a box, an 80-row table ran off the page's foot, rows 36–79 lost).
    rows = "\n".join(f"| row{i} | v{i} |" for i in range(80))
    (vault / "Daily" / "2026-11-07.md").write_text(f"# Long #studio\n\n| a | b |\n|---|---|\n{rows}\n\nAfter it.\n")
    made = json.loads(agent("export", "--date", "2026-11-07", "--line", "1").stdout)
    if shutil.which("pdftotext"):
        def page_of(word):
            for n in range(1, 10):
                got = subprocess.run(["pdftotext", "-f", str(n), "-l", str(n), made["pdf"], "-"],
                                     capture_output=True, text=True)
                if got.returncode != 0:
                    break                              # past the last page
                if word in got.stdout.split():
                    return n
            return 0
        first, last = page_of("row0"), page_of("row79")
        check(first >= 1 and last > first and page_of("After") >= last,
              f"…a long table breaks across pages, none of its rows lost (row0 p. {first}, row79 p. {last})")


def engine_home() -> None:
    """LONGHAND_ENGINE_TEST fetches the real engines into one folder of the
    machine's temporary one, shared by the tests, never the home folder."""
    if os.environ.get("LONGHAND_ENGINE_TEST") and not os.environ.get("LONGHAND_ENGINES"):
        os.environ["LONGHAND_ENGINES"] = str(pathlib.Path(tempfile.gettempdir()) / "longhand-engine-test")


def main() -> int:
    engine_home()
    # The theme picked is read from the config's folder (windows/themes.py):
    # a folder of the test's own, never the person's.
    os.environ["XDG_CONFIG_HOME"] = tempfile.mkdtemp(prefix="export-test-config-")
    units()
    end_to_end()
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
