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
