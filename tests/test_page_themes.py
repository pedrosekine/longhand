#!/usr/bin/env python3
"""The page's themes on Omarchy (plugin-page/page_themes.py, 2026-12-05):
the list Settings → Appearance → Theme offers there, and your own theme
made from one of them.

- the list: Longhand's own first, then Omarchy's (the person's before its
  stock ones, theirs in place of a stock one of that name), then the
  person's own Longhand themes, which stand in for any of the same name;
  an Omarchy theme with no colors.toml left out; light or dark by its paper;
- which of them Omarchy's theme is now, by its colours, and those colours;
- `make`: a new folder in ~/.config/longhand/themes, never over one there,
  each mode the theme has, each key the page draws with said what it does,
  the name "<theme> (mine)"; and what the page reads back from it;
- `set` (2026-12-09, Settings' own colour editor): one of your own themes'
  colours changed in its file, the rest of it as it was, a key added or
  taken out; never a file outside your themes folder;
- tools/install-plugins carries Longhand's own theme beside the page.

Run: python3 tests/test_page_themes.py
"""
import importlib.util
import json
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
HELPER = ROOT / "plugin-page" / "page_themes.py"
sys.path.insert(0, str(ROOT / "plugin-page"))
import page_themes  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def colors(path: pathlib.Path, bg: str, fg: str, accent: str = "#7aa2f7", name: str = "") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text((f'name = "{name}"\n' if name else "")
                    + f'accent = "{accent}"\nbackground = "{bg}"\nforeground = "{fg}"\nblue = "#0000ff"\n')


with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp)
    home, stock = tmp / "home", tmp / "stock"
    env = {"HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"), "XDG_DATA_HOME": str(home / ".local" / "share"),
           "LONGHAND_OMARCHY_THEMES": str(stock)}
    colors(stock / "tokyo-night" / "colors.toml", "#1a1b26", "#a9b1d6")
    colors(stock / "white" / "colors.toml", "#ffffff", "#000000", "#333333")
    colors(stock / "nebel" / "colors.toml", "#101010", "#eeeeee")            # the person's stands in for it
    (stock / "before-colors").mkdir()
    (stock / "before-colors" / "alacritty.toml").write_text("[colors]\n")
    colors(home / ".config" / "omarchy" / "themes" / "nebel" / "colors.toml", "#202020", "#e0e0e0")
    colors(home / ".config" / "omarchy" / "themes" / "aqua" / "colors.toml", "#f0f8ff", "#102030")
    colors(home / ".config" / "longhand" / "themes" / "mine" / "light.toml", "#fafafa", "#111111", name="Mine")
    colors(home / ".config" / "longhand" / "themes" / "white" / "colors.toml", "#fffff0", "#000000")   # yours over Omarchy's
    current = home / ".local" / "state" / "omarchy" / "current" / "theme" / "colors.toml"
    colors(current, "#1a1b26", "#a9b1d6")

    got = json.loads(subprocess.run([sys.executable, "-I", str(HELPER), "list"], capture_output=True, text=True,
                                    env=env, timeout=20).stdout)
    ids = [t["id"] for t in got["themes"]]
    by = {t["id"]: t for t in got["themes"]}
    check(ids[0] == "longhand" and by["longhand"]["light"] and by["longhand"]["dark"],
          f"Longhand's own theme first, light and dark ({ids})")
    check(ids[1:3] == ["aqua", "nebel"] and by["nebel"]["own"] and by["nebel"]["files"]["dark"].startswith(str(home)),
          f"…then the person's Omarchy themes, theirs in place of a stock one of the same name ({ids[1:3]})")
    check("tokyo-night" in ids and "before-colors" not in ids and "omarchy" not in ids,
          "…the stock ones, and none without a colors.toml")
    check(by["aqua"]["light"] and not by["aqua"]["dark"] and by["tokyo-night"]["dark"] and not by["tokyo-night"]["light"],
          "…each light or dark by its paper")
    check(ids[-2:] == ["mine", "white"] and by["white"]["source"] == "longhand" and by["white"]["own"]
          and ids.count("white") == 1 and by["mine"]["name"] == "Mine",
          f"…the person's own Longhand themes last, standing in for an Omarchy one of that name ({ids[-2:]})")
    check(by["tokyo-night"]["keys"]["dark"]["blue"] == "#0000ff", "…each with its colours, for the list's marks")
    check(got["now"] == "Tokyo Night" and got["nowKeys"]["background"] == "#1a1b26",
          f"which theme Omarchy's is now, by its colours ({got['now']!r})")
    check(got["own"] == str(home / ".config" / "longhand" / "themes"), "…and where your own go")

    # Your own, made from one (Ctrl+E in the list).
    one = page_themes.make("tokyo-night", "Tokyo Night", {"dark": by["tokyo-night"]["keys"]["dark"]}, env)
    f = pathlib.Path(one["files"]["dark"])
    text = f.read_text()
    check(one["id"] == "tokyo-night-mine" and one["name"] == "Tokyo Night (mine)" and f.name == "colors.toml",
          f"make: a dark-only theme is one colors.toml, in <id>-mine ({one})")
    check('background = "#1a1b26"' in text and "# the paper" in text and "# links" in text and 'name = "Tokyo Night (mine)"' in text,
          "…each key said what the page does with it, the name on top")
    check(page_themes.keys(text) == by["tokyo-night"]["keys"]["dark"], "…its colours read back as they were")
    two = page_themes.make("tokyo-night-mine", "Tokyo Night (mine)", {"dark": {"background": "#000000"}}, env)
    check(two["id"] == "tokyo-night-mine-2" and two["name"] == "Tokyo Night (mine) 2" and f.read_text() == text,
          f"…again: a new folder, never over the one there ({two['id']}, {two['name']!r})")
    both = page_themes.make("longhand", "Longhand", by["longhand"]["keys"], env)
    check(sorted(both["files"]) == ["dark", "light"] and all(pathlib.Path(p).name in ("light.toml", "dark.toml") for p in both["files"].values()),
          "…a theme with both modes: light.toml and dark.toml")
    listed = {t["id"]: t for t in page_themes.catalogue(env)}
    check("tokyo-night-mine" in listed and listed["tokyo-night-mine"]["own"] and listed["longhand-mine"]["light"]
          and listed["longhand-mine"]["dark"], "…and each is in the list, yours")
    try:
        page_themes.make("x", "X", {"dark": {"background": "not a colour"}}, env)
        check(False, "make with no colours refuses")
    except ValueError:
        check(True, "make with no colours refuses")

    # Its colours changed in Settings (2026-12-09): the file as it was but
    # for the keys given, comments kept; a key it lacked added among the
    # others, one given back to the page taken out.
    before = f.read_text()
    out = subprocess.run([sys.executable, "-I", str(HELPER), "set", "tokyo-night-mine", "dark",
                          json.dumps({"accent": "#A1B2C3", "cyan": None, "dark_background": "#101018"})],
                         capture_output=True, text=True, env=env, timeout=20)
    after = f.read_text()
    got = json.loads(out.stdout)
    k = page_themes.keys(after)
    check(out.returncode == 0 and got["file"] == str(f), f"set: one of your own, its file said back ({out.stdout.strip()})")
    check(k["accent"] == "#a1b2c3" and "cyan" not in k and k["dark_background"] == "#101018"
          and k["background"] == page_themes.keys(before)["background"],
          "…the colours given changed, one taken out, the rest as they were")
    accent_line = next(l for l in after.splitlines() if l.startswith("accent"))
    check("# H1" in accent_line and after.startswith(before.splitlines()[0]),
          f"…the comment beside a changed colour kept ({accent_line!r})")
    check(len([l for l in after.splitlines() if l.startswith("dark_background")]) == 1, "…a key set twice is one line")
    lh = pathlib.Path(both["files"]["light"])
    lb, db = page_themes.keys(lh.read_text()), pathlib.Path(both["files"]["dark"]).read_text()
    page_themes.set_colours("longhand-mine", "light", {"red": "#aa0000"}, env)
    check(page_themes.keys(lh.read_text())["red"] == "#aa0000" and pathlib.Path(both["files"]["dark"]).read_text() == db
          and len(page_themes.keys(lh.read_text())) == len(lb),
          "…in a theme with both, the mode's own file")
    bare = home / ".config" / "longhand" / "themes" / "bare"
    bare.mkdir()
    (bare / "colors.toml").write_text('# mine\nbackground = "#ffffff"\nforeground = "#000000"\n\n# the rest\nfoo = "bar"\n')
    page_themes.set_colours("bare", "light", {"blue": "#0000aa"}, env)
    lines = (bare / "colors.toml").read_text().splitlines()
    check(lines.index('blue = "#0000aa"'.ljust(30) + "# links") == 3, f"…a new key after the last colour, said what it does ({lines})")
    refused = 0
    for tid, mode, keys in (("../omarchy", "dark", {"accent": "#000000"}), ("tokyo-night", "dark", {"accent": "#000000"}),
                            ("tokyo-night-mine", "sepia", {"accent": "#000000"}),
                            ("tokyo-night-mine", "dark", {"accent": "blue"})):
        r = subprocess.run([sys.executable, "-I", str(HELPER), "set", tid, mode, json.dumps(keys)],
                           capture_output=True, text=True, env=env, timeout=20)
        refused += r.returncode == 1 and "error" in json.loads(r.stdout)
    check(refused == 4 and (stock / "tokyo-night" / "colors.toml").read_text().count("#000000") == 0 and f.read_text() == after,
          "…and refused for a theme not yours, a mode it has not, or what is not a colour, nothing written")

    # A value typed by hand that is not a colour is replaced whole, the
    # file still TOML (2026-12-09: `accent = "blue"` became `"#aabbcc"lue"`).
    import tomllib
    (bare / "colors.toml").write_text('background = "#ffffff"\naccent = "blue"   # mine\nred = 0xff0000\n')
    page_themes.set_colours("bare", "light", {"accent": "#aabbcc", "red": "#aa0000"}, env)
    text = (bare / "colors.toml").read_text()
    check(tomllib.loads(text)["accent"] == "#aabbcc" and tomllib.loads(text)["red"] == "#aa0000" and "# mine" in text,
          f"set over a value that is no colour: replaced whole, its comment kept, still TOML ({text.splitlines()[1]!r})")
    # Its paper given back to the page (Del on "Paper" in the editor): the
    # one colors.toml theme stays in the list, by its ink.
    page_themes.set_colours("bare", "light", {"background": None, "foreground": "#000000"}, env)
    listed = {t["id"]: t for t in page_themes.catalogue(env)}
    check("bare" in listed and listed["bare"]["light"], "a colors.toml with no paper: still listed, light by its dark ink")
    # A mid-light paper is a light one (WCAG's crossover, about 0.18, not 0.5).
    colors(home / ".config" / "longhand" / "themes" / "sand" / "colors.toml", "#b5ad9e", "#222222")
    check(page_themes.mode_of({"background": "#b5ad9e"}) == "light"
          and {t["id"]: t for t in page_themes.catalogue(env)}["sand"]["light"], "a mid-light paper (#b5ad9e) is light")
    # A name with quotes, a backslash or a line break: still one TOML string.
    odd = page_themes.make("odd", 'Say "hi" \\ there\nnow', {"dark": {"background": "#000000", 'x"\ny': "#111111"}}, env)
    raw = pathlib.Path(odd["files"]["dark"]).read_text()
    check(tomllib.loads(raw)["name"] == odd["name"] == 'Say "hi" \\ there now (mine)' and 'x"' not in raw,
          f"make: a name with quotes or a line break written as a TOML string, a key that is no key left out ({odd['name']!r})")
    check({t["id"]: t for t in page_themes.catalogue(env)}["odd-mine"]["name"] == odd["name"], "…and read back whole")

    # Your own named anew and put away (2026-12-09, the review: F2 and Del
    # on it in Settings): each file's name, the folder kept; deleted, moved
    # beside, never removed; nothing but your own.
    two = page_themes.make("pair", "Pair", {"light": {"background": "#ffffff"}, "dark": {"background": "#000000"}}, env)
    out = subprocess.run([sys.executable, "-I", str(HELPER), "rename", two["id"], 'Dusk "2"'], capture_output=True,
                         text=True, env=env, timeout=20)
    check(json.loads(out.stdout) == {"id": two["id"], "name": 'Dusk "2"'}, f"rename: says the new name ({out.stdout!r})")
    for m in ("light", "dark"):
        t = tomllib.loads(pathlib.Path(two["files"][m]).read_text())
        check(t["name"] == 'Dusk "2"' and t["background"] in ("#ffffff", "#000000"), f"…in its {m}.toml, the colours as they were")
    check({t["id"]: t for t in page_themes.catalogue(env)}[two["id"]]["name"] == 'Dusk "2"', "…and listed by it, under the same id")
    noname = home / ".config" / "longhand" / "themes" / "noname" / "colors.toml"
    noname.parent.mkdir(parents=True)
    noname.write_text('# by hand\nbackground = "#101010"\n')
    page_themes.rename("noname", "Hand", env)
    check(tomllib.loads(noname.read_text())["name"] == "Hand" and noname.read_text().startswith("# by hand\n"),
          "rename: a file with no name gets one under its comments")
    for bad in ("../omarchy", "tokyo-night", "omarchy", ""):
        try:
            page_themes.rename(bad, "x", env)
            check(False, f"rename refuses {bad!r}")
        except ValueError:
            check(True, f"rename refuses {bad!r}: not one of your own")
    out = subprocess.run([sys.executable, "-I", str(HELPER), "delete", two["id"]], capture_output=True, text=True, env=env, timeout=20)
    moved = pathlib.Path(json.loads(out.stdout)["moved"])
    check(moved.parent.name == "themes-deleted" and (moved / "light.toml").is_file()
          and two["id"] not in {t["id"] for t in page_themes.catalogue(env)}, "delete: moved to themes-deleted, out of the list")
    again = page_themes.make("pair", "Pair", {"dark": {"background": "#000000"}}, env)
    check(again["id"] == two["id"] and pathlib.Path(page_themes.delete(again["id"], env)["moved"]).name == two["id"] + "-2",
          "…a second of that name moved beside the first, nothing over it")
    out = subprocess.run([sys.executable, "-I", str(HELPER), "delete", "white-nope"], capture_output=True, text=True, env=env, timeout=20)
    check(out.returncode == 1 and "error" in json.loads(out.stdout), "delete: one that is not there says so")

    # install-plugins carries Longhand's own theme beside the page.
    spec = importlib.util.spec_from_loader("install_plugins", loader=None)
    src = (ROOT / "tools" / "install-plugins").read_text()
    mod = importlib.util.module_from_spec(spec)
    mod.__file__ = str(ROOT / "tools" / "install-plugins")
    exec(compile(src.replace('if __name__ == "__main__":', "if False:"), mod.__file__, "exec"), mod.__dict__)
    w = mod.wanted("plugin-page")
    check("themes/longhand/light.toml" in w and "themes/longhand/dark.toml" in w and "page_themes.py" in w,
          "install-plugins: the page carries page_themes.py and Longhand's own theme")
    to = tmp / "plugins"
    to.mkdir()
    import contextlib
    import io
    with contextlib.redirect_stdout(io.StringIO()):
        ok = mod.install(to)
    check(ok and (to / "longhand.page" / "themes" / "longhand" / "dark.toml").is_file(), "…copied, and the install matches")
    inst = subprocess.run([sys.executable, "-I", str(to / "longhand.page" / "page_themes.py"), "list"], capture_output=True,
                          text=True, env=env, timeout=20).stdout
    check(json.loads(inst)["themes"][0]["files"]["light"].startswith(str(to.resolve())), "…and the installed page finds it beside itself")

print(f"\n{'FAIL' if failures else 'ok'}: test_page_themes ({failures} failing)")
sys.exit(1 if failures else 0)
