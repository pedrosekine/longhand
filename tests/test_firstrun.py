"""The first run (`longhand-agent setup`, agent/firstrun.py; docs/install.md):
Obsidian's vaults found where Obsidian lists them on each system, with what
Longhand keeps of their daily-note settings; the model programs found and
whether each is signed in; the config written from the answers and never
over one that is there; "none" keeping the agent off; tools/install
switching the plugins on in shell.json and reading the doctor's "features
you can add".

Run: python3 tests/test_firstrun.py
"""
import importlib.machinery
import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
AGENT = ROOT / "agent" / "longhand-agent"
sys.path.insert(0, str(ROOT / "agent"))
import firstrun  # noqa: E402

WINDOWS = os.name == "nt"
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def program(folder: pathlib.Path, name: str) -> None:
    """A program `shutil.which` finds by its name on this system."""
    if WINDOWS:
        (folder / f"{name}.cmd").write_text("@echo off\n")
    else:
        (folder / name).write_text("#!/bin/sh\n")
        (folder / name).chmod(0o755)


def fake_opencode(folder: pathlib.Path, said: str, code: int = 0) -> None:
    """An opencode whose `models` prints `said` and ends with `code`, and
    keeps the arguments it was given (a .cmd on Windows, running Python)."""
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "said.txt").write_text(said, encoding="utf-8")
    script = folder / "opencode.py"
    script.write_text("import pathlib, sys\nhere = pathlib.Path(__file__).parent\n"
                      "(here / 'args.txt').write_text(' '.join(sys.argv[1:]))\n"
                      "sys.stdout.write((here / 'said.txt').read_text(encoding='utf-8'))\n"
                      f"sys.exit({code})\n", encoding="utf-8")
    if WINDOWS:
        (folder / "opencode.cmd").write_text(f'@"{sys.executable}" "{script}" %*\r\n')
    else:
        (folder / "opencode").write_text(f'#!/bin/sh\nexec "{sys.executable}" "{script}" "$@"\n')
        (folder / "opencode").chmod(0o755)


def vault(root: pathlib.Path, name: str, daily: dict | None = None) -> pathlib.Path:
    v = root / name
    (v / ".obsidian").mkdir(parents=True)
    if daily is not None:
        (v / ".obsidian" / "daily-notes.json").write_text(json.dumps(daily))
    return v


def _with_platform(install, which: str) -> str:
    """tools/install's last lines, as it says them on `which`."""
    saved = install.WINDOWS, install.MACOS
    install.WINDOWS, install.MACOS = which == "win", which == "mac"
    try:
        return install.how_to_open_again()
    finally:
        install.WINDOWS, install.MACOS = saved


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-firstrun-"))
    home = tmp / "home"
    home.mkdir()

    # --- vaults, where Obsidian lists them
    nested = vault(tmp, "Nested", {"folder": "journal/daily", "format": "YYYY.MM.DD", "template": "tpl/day.md"})
    top = vault(tmp, "Top")                                   # never set: Obsidian's defaults
    worded = vault(tmp, "Worded", {"folder": "Days", "format": "dddd, MMMM Do YYYY"})
    reg = home / ".config" / "obsidian"
    reg.mkdir(parents=True)
    (reg / "obsidian.json").write_text(json.dumps({"vaults": {
        "a": {"path": str(top), "ts": 5},
        "b": {"path": str(nested), "ts": 1, "open": True},
        "c": {"path": str(worded), "ts": 9},
        "d": {"path": str(tmp / "gone"), "ts": 99},
    }}))
    env = {"HOME": str(home), "PATH": ""}
    found = firstrun.find_vaults(env, "linux")
    names = [v["name"] for v in found]
    check(names == ["Nested", "Worded", "Top"], f"the open vault first, then the latest used; a vault gone is left out ({names})")
    by = {v["name"]: v for v in found}
    check(by["Nested"]["daily"] == {"dir": "journal/daily", "format": "YYYY.MM.DD", "template": "tpl/day", "changed": []},
          f"a vault's daily notes kept as Obsidian has them ({by['Nested']['daily']})")
    check(by["Top"]["daily"]["dir"] == "Daily" and by["Top"]["daily"]["changed"] == ["folder"],
          f"daily notes at the vault's top: Daily/ instead, and said ({by['Top']['daily']})")
    check(by["Worded"]["daily"]["format"] == "YYYY-MM-DD" and by["Worded"]["daily"]["changed"] == ["format"]
          and by["Worded"]["obsidian"]["format"] == "dddd, MMMM Do YYYY",
          f"a date format with words: YYYY-MM-DD instead, and said ({by['Worded']['daily']})")
    flat = home / ".var" / "app" / "md.obsidian.Obsidian" / "config" / "obsidian"
    check(flat / "obsidian.json" in firstrun.obsidian_registries(env, "linux"), "Flatpak's Obsidian is looked in too")
    mac = firstrun.obsidian_registries(env, "macos")
    check(mac == [home / "Library" / "Application Support" / "obsidian" / "obsidian.json"], f"on a Mac, Application Support ({mac})")
    win = firstrun.obsidian_registries({"APPDATA": str(tmp / "Roaming")}, "windows")
    check(win == [tmp / "Roaming" / "obsidian" / "obsidian.json"], f"on Windows, %APPDATA% ({win})")

    check(firstrun.new_folder(env) == (home / "Longhand").as_posix(), "a new folder: ~/Longhand")
    (home / "Longhand").mkdir()
    (home / "Longhand" / "x.md").write_text("mine")
    check(firstrun.new_folder(env) == (home / "Longhand 2").as_posix(), "…and ~/Longhand 2 when that one holds something")
    (home / "Longhand 2").write_text("a file, not a folder")
    check(firstrun.new_folder(env) == (home / "Longhand 3").as_posix(), "…and past a file of the name, never stopped by it")

    # --- models
    bindir = tmp / "bin"
    bindir.mkdir()
    state = tmp / "state" / "longhand"
    env = {"HOME": str(home), "PATH": str(bindir), "XDG_CONFIG_HOME": str(tmp / "cfg"), "XDG_DATA_HOME": str(tmp / "data")}
    check(firstrun.find_models(env, "linux", state) == [], "no model program: none offered")
    for name in ("claude", "codex", "opencode", "agy"):
        program(bindir, name)
    ms = {m["route"]: m for m in firstrun.find_models(env, "linux", state)}
    check(sorted(ms) == ["claude", "codex", "opencode"], f"Claude Code, Codex and opencode offered; Antigravity not ({sorted(ms)})")
    check(ms["claude"]["signedIn"] is False and ms["claude"]["model"] == "claude-code/sonnet", f"Claude Code with no sign-in ({ms['claude']})")
    check(ms["codex"]["signedIn"] is False and ms["codex"]["signIn"] == "login" and ms["codex"]["model"] == "codex/" + firstrun.CODEX_MODEL,
          f"Codex not signed in for Longhand, and the page can sign it in ({ms['codex']})")
    check(ms["claude"]["signIn"] == "login", f"…Claude Code signed in from the page too, in the browser ({ms['claude']})")
    check(ms["opencode"]["signIn"] == "terminal" and ms["opencode"]["signInCommand"] == "opencode auth login",
          f"…opencode in a terminal: it asks which provider ({ms['opencode']})")
    check(ms["opencode"]["signedIn"] is False and ms["opencode"]["model"] == "", f"opencode with no key ({ms['opencode']})")
    (home / ".claude").mkdir()
    (home / ".claude" / ".credentials.json").write_text("{}")
    (home / ".codex").mkdir()
    (home / ".codex" / "config.toml").write_text('model = "gpt-test"\n')
    (state / "codex").mkdir(parents=True)
    (state / "codex" / "auth.json").write_text("{}")
    (tmp / "cfg" / "opencode").mkdir(parents=True)
    (tmp / "cfg" / "opencode" / "opencode.json").write_text('{\n  "model": "prov/m-1"\n}\n')
    ms = {m["route"]: m for m in firstrun.find_models(env, "linux", state)}
    check(ms["claude"]["signedIn"] is True, "Claude Code signed in: its credentials are there")
    check(ms["codex"]["signedIn"] is True and ms["codex"]["model"] == "codex/gpt-test", f"Codex signed in, on the person's own model ({ms['codex']})")
    check(ms["opencode"]["model"] == "prov/m-1" and ms["opencode"]["signedIn"], f"opencode on its own default model ({ms['opencode']})")
    check(ms["opencode"]["needsModel"] is False, "…so no model has to be chosen for it")

    # --- opencode signed in with no model of its own: which of its models
    # (2026-11-29). `opencode models` prints one id a line, every provider
    # it knows; the sheet lists those of the providers signed in.
    ocbin, ocdata = tmp / "ocbin", tmp / "ocdata"
    (ocdata / "opencode").mkdir(parents=True)
    (ocdata / "opencode" / "auth.json").write_text(json.dumps({"prov": {"type": "api", "key": "k"}, "third": {"type": "oauth"}}))
    oc_env = {"HOME": str(home), "PATH": str(ocbin), "XDG_CONFIG_HOME": str(tmp / "occfg"), "XDG_DATA_HOME": str(ocdata),
              "SYSTEMROOT": os.environ.get("SYSTEMROOT", ""), "USERPROFILE": str(home)}
    listed = ("\x1b[1mother/x-1\x1b[0m\nprov/m-1\nWarning: a model list from the cache\nprov/m-2\nother/x-2\n"
              "third/route/inner-1\nprov/m-1\n\n")
    fake_opencode(ocbin, listed)
    oc = next(m for m in firstrun.find_models(oc_env, "linux", state) if m["route"] == "opencode")
    check(oc["signedIn"] and oc["needsModel"] and oc["model"] == "" and oc["providers"] == ["prov", "third"],
          f"signed in, opencode.json naming no model: a model to choose, the providers signed in said ({oc})")
    check(firstrun.parse_models(listed) == ["other/x-1", "prov/m-1", "prov/m-2", "other/x-2", "third/route/inner-1"],
          "`opencode models` read: its ids in its order, a slash in a model's own name kept, colour, warnings and repeats left out")
    got = firstrun.opencode_models(oc_env, "linux")
    check(got == {"models": ["prov/m-1", "prov/m-2", "third/route/inner-1"], "providers": ["prov", "third"]},
          f"…only the providers signed in, grouped in opencode's order ({got})")
    check((ocbin / "args.txt").read_text().split() == ["models", "--standalone"],
          f"…asked with --standalone, as the runner asks opencode ({(ocbin / 'args.txt').read_text()!r})")
    got = firstrun.opencode_models(oc_env, "linux", first=["third"])
    check(got["models"] == ["third/route/inner-1", "prov/m-1", "prov/m-2"], f"…the provider just signed in first ({got['models']})")
    ids = ["a/1", "opencode-go/z", firstrun.agent_model(), "a/2"]
    check(firstrun.agent_model().startswith("opencode-go/")
          and firstrun.order_models(ids, ["opencode-go", "a"], [], firstrun.agent_model())
          == ["a/1", "a/2", firstrun.agent_model(), "opencode-go/z"],
          "…Longhand's agent's own model first within its provider, opencode's order otherwise")
    check(firstrun.order_models(["a/1", "b/1"], ["zz"]) == ["a/1", "b/1"],
          "…every model when no provider signed in is listed (a key in the environment signs in too)")
    fake_opencode(ocbin, "prov/m-1\n", code=1)
    check(firstrun.opencode_models(oc_env, "linux")["models"] == [], "…opencode failing: no models, nothing raised")

    def too_slow(*a, **k):
        raise subprocess.TimeoutExpired(a[0], k.get("timeout"))
    check(firstrun.opencode_models(oc_env, "linux", run=too_slow) == {"models": [], "providers": ["prov", "third"]},
          "…too slow: no models, nothing raised")
    check(firstrun.opencode_models(dict(oc_env, PATH=str(tmp / "empty")), "linux")["models"] == [],
          "…no opencode: no models")
    fake_opencode(ocbin, listed)

    # --- the config
    cfg_path = tmp / "c1" / "longhand" / "config.json"
    cfg = firstrun.write(cfg_path, str(nested), by["Nested"]["daily"], "none")
    check(cfg["daily"] == {"dir": "journal/daily", "format": "YYYY.MM.DD", "template": "tpl/day"} and cfg["model"] == "none"
          and "variant" not in cfg and json.loads(cfg_path.read_text()) == cfg,
          f"written: the vault's daily notes, no model, no effort ({cfg['daily']}, {cfg['model']})")
    try:
        firstrun.write(cfg_path, str(top), {}, "none")
        check(False, "a second write refused")
    except FileExistsError:
        check(json.loads(cfg_path.read_text())["vault"] == nested.resolve().as_posix(), "a config that is there is never written over")
    cfg = firstrun.write(tmp / "c2" / "config.json", str(top), {}, "claude-code/sonnet")
    check(cfg["daily"] == {"dir": "Daily", "format": "YYYY-MM-DD", "template": firstrun.TEMPLATE} and cfg.get("variant") == "high",
          f"a folder by its path: its own settings, Longhand's template with a model, the effort kept ({cfg['daily']})")
    cfg = firstrun.write(tmp / "c3" / "config.json", str(top), {}, "prov/m-1")
    check("variant" not in cfg, "an opencode model gets no effort from here")
    # The author's own defaults never reach a newcomer (2026-11-29): the
    # languages are the system's, and no folder is read as an inbox.
    check(cfg["inbox"] == "", f"no inbox until one is chosen ({cfg['inbox']!r})")
    for env, want in (({"LANG": "de_DE.UTF-8"}, ["German", "English"]), ({"LC_ALL": "pt_BR.UTF-8", "LANG": "en_US"}, ["Portuguese", "English"]),
                      ({"LANGUAGE": "fr:en", "LANG": "de_DE"}, ["French", "English"]), ({"LANG": "en_GB.UTF-8"}, ["English"]),
                      ({"LANG": "xx_YY.UTF-8"}, ["English"])):
        got = firstrun.first_languages(env, "linux")
        check(got == want, f"languages from the system's: {env} → {got}")
    check(firstrun.make_config(str(top), {}, "none", {"LANG": "es_ES.UTF-8"})["languages"] == ["Spanish", "English"],
          "…written into the first config")
    check(firstrun.system_language({}, "windows") in ("", *firstrun.LANGUAGES) and firstrun.LANGUAGES.get("de") == "German",
          "…and a system with no locale variable asks its own setting, or says nothing")
    new = tmp / "Fresh" / "Notes"
    cfg = firstrun.write(tmp / "c4" / "config.json", str(new), {}, "none", create=True)
    check(new.is_dir() and cfg["daily"]["dir"] == "Daily" and cfg["daily"]["template"] == "", "a new folder made, no template without a model")
    try:
        firstrun.write(tmp / "c5" / "config.json", str(tmp / "nowhere"), {}, "none")
        check(False, "a folder that is not there refused")
    except FileNotFoundError:
        check(not (tmp / "c5").exists(), "a folder that is not there, not made unasked: nothing written")
    firstrun.write(tmp / "c6" / "config.json", str(top), by["Top"]["daily"], "none", obsidian=True)
    dn = json.loads((top / ".obsidian" / "daily-notes.json").read_text())
    check(dn == {"folder": "Daily", "format": "YYYY-MM-DD"}, f"asked to, Obsidian's daily notes pointed at Daily/ ({dn})")
    firstrun.write(tmp / "c7" / "config.json", str(worded), by["Worded"]["daily"], "none", obsidian=True)
    bak = worded / ".obsidian" / "daily-notes.json.bak"
    check(bak.is_file() and json.loads(bak.read_text())["format"] == "dddd, MMMM Do YYYY"
          and json.loads((worded / ".obsidian" / "daily-notes.json").read_text())["format"] == "YYYY-MM-DD",
          "…with Obsidian's old settings kept beside them")
    # "Change Obsidian's setting" answered for a vault, then Back and a new
    # folder: that folder is not made into an Obsidian vault (2026-12-09).
    plain = tmp / "Plain" / "Notes"
    firstrun.write(tmp / "c8" / "config.json", str(plain), {}, "none", create=True, obsidian=True)
    check(plain.is_dir() and not (plain / ".obsidian").exists(), "a folder that is not Obsidian's gets no .obsidian/")

    # --- the model, later (Settings → The agent)
    mp = tmp / "m1" / "config.json"
    firstrun.write(mp, str(top), {}, "none")
    mine = json.loads(mp.read_text())
    mine["languages"] = ["Português"]                         # the person's own edit, kept
    mp.write_text(json.dumps(mine, indent=2, ensure_ascii=False) + "\n")
    said = firstrun.set_model(mp, "codex/gpt-test")
    after = json.loads(mp.read_text())
    check(said["was"] == "none" and said["changed"] and after["model"] == "codex/gpt-test" and after["variant"] == "high",
          f"none → Codex: the model and its effort ({said}, {after.get('variant')})")
    check(after["daily"]["template"] == firstrun.TEMPLATE and said["template"] == firstrun.TEMPLATE,
          f"…Longhand's daily template, which the first run left out with no model ({after['daily']})")
    check({k: v for k, v in after.items() if k not in ("model", "variant", "daily")} == {k: v for k, v in mine.items() if k not in ("model", "daily")}
          and after["languages"] == ["Português"], "…and nothing else of the person's changed")
    check(json.loads((tmp / "m1" / "config.json.bak").read_text()) == mine and not (tmp / "m1" / "config.json.tmp").exists(),
          "…the config as it was kept first, the new one written whole")
    said = firstrun.set_model(mp, "codex/gpt-test")
    check(not said["changed"] and said["backup"] == "", "the same model again: nothing written")
    firstrun.set_model(mp, "prov/m-1")
    after = json.loads(mp.read_text())
    check(after["model"] == "prov/m-1" and "variant" not in after and after["daily"]["template"] == firstrun.TEMPLATE,
          "Codex → an opencode model: no effort from here, the template left as it is")
    firstrun.set_model(mp, "none")
    check(json.loads(mp.read_text())["model"] == "none", "a model → none: the agent off again")
    mine = json.loads(mp.read_text())
    mine["daily"]["template"] = "tpl/mine"
    mp.write_text(json.dumps(mine))
    firstrun.set_model(mp, "claude-code/sonnet")
    check(json.loads(mp.read_text())["daily"]["template"] == "tpl/mine", "…and back to a model: the person's own template kept")
    try:
        firstrun.set_model(tmp / "nowhere.json", "codex/x")
        check(False, "no config: refused")
    except FileNotFoundError:
        check(not (tmp / "nowhere.json").exists(), "no config to change: refused, nothing made")
    (tmp / "broken.json").write_text("{nope")
    try:
        firstrun.set_model(tmp / "broken.json", "codex/x")
        check(False, "a broken config: refused")
    except ValueError:
        check((tmp / "broken.json").read_text() == "{nope" and not (tmp / "broken.json.bak").exists(),
              "a config that does not read: refused, left as it is")

    # --- the effort and the fallback, later (Settings → The agent, 2026-11-30)
    kp = tmp / "k1" / "config.json"
    firstrun.write(kp, str(top), {}, "claude-code/sonnet")
    mine = json.loads(kp.read_text())
    said = firstrun.set_key(kp, "variant", "low")
    after = json.loads(kp.read_text())
    check(said["changed"] and said["was"] == "high" and after["variant"] == "low"
          and {k: v for k, v in after.items() if k != "variant"} == {k: v for k, v in mine.items() if k != "variant"}
          and json.loads((tmp / "k1" / "config.json.bak").read_text()) == mine,
          f"the effort alone changed, the config as it was kept first ({said})")
    check(not firstrun.set_key(kp, "variant", "low")["changed"], "…the same effort again: nothing written")
    for key, value, why in (("variant", "ultra", "an effort the route does not know"), ("vault", "/x", "a key Settings does not set"),
                            ("fallbackModel", "a\nb", "a value over two lines")):
        try:
            firstrun.set_key(kp, key, value)
            check(False, f"{why}: refused")
        except ValueError:
            check(json.loads(kp.read_text())["variant"] == "low", f"{why}: refused, nothing written")
    firstrun.set_key(kp, "fallbackModel", "codex/gpt-test")
    check(json.loads(kp.read_text())["fallbackModel"] == "codex/gpt-test", "a fallback model set")
    firstrun.set_key(kp, "fallbackModel", "none")
    check("fallbackModel" not in json.loads(kp.read_text()), "…and none: taken out")
    firstrun.set_model(kp, "prov/m-1")
    try:
        firstrun.set_key(kp, "variant", "high")
        check(False, "an opencode model takes no effort from here")
    except ValueError:
        check("variant" not in json.loads(kp.read_text()), "an opencode model takes no effort from here")
    check(firstrun.efforts_for("antigravity/gemini") == ("low", "medium", "high", "xhigh")
          and firstrun.efforts_for("codex/x#low") == () and firstrun.efforts_for("none") == (),
          "the efforts each route knows; none for a model naming its own")

    # --- the notes, later (Settings → Your notes, 2026-11-29)
    vp = tmp / "v1" / "config.json"
    firstrun.write(vp, str(top), {}, "codex/gpt-test")
    mine = json.loads(vp.read_text())
    mine["languages"] = ["Português"]
    vp.write_text(json.dumps(mine, indent=2, ensure_ascii=False) + "\n")
    other = tmp / "OtherNotes"
    said = firstrun.set_vault(vp, str(other), {}, create=True)
    after = json.loads(vp.read_text())
    check(said["changed"] and said["was"] == mine["vault"] and after["vault"] == other.resolve().as_posix() and other.is_dir()
          and after["daily"]["dir"] == "Daily" and after["daily"]["template"] == firstrun.TEMPLATE,
          f"another folder: made, the vault and its daily notes changed, Longhand's template with a model ({after['daily']})")
    check({k: v for k, v in after.items() if k not in ("vault", "daily")} == {k: v for k, v in mine.items() if k not in ("vault", "daily")}
          and json.loads((tmp / "v1" / "config.json.bak").read_text()) == mine,
          "…nothing else of the person's changed, the config as it was kept first")
    check(top.is_dir() and any(top.iterdir()), "…and the folder used until now left as it is")
    said = firstrun.set_vault(vp, str(other), {})
    check(not said["changed"], "the same folder again: nothing written")
    firstrun.set_vault(vp, str(worded), by["Worded"]["daily"])
    check(json.loads(vp.read_text())["daily"]["format"] == "YYYY-MM-DD", "an Obsidian vault: its daily notes as Longhand keeps them")
    for bad, why in (("relative/notes", "not a whole path"), (str(tmp / "nowhere-yet"), "no folder")):
        try:
            firstrun.set_vault(vp, bad, {})
            check(False, f"{why}: refused")
        except (ValueError, FileNotFoundError) as e:
            check(why in str(e) and json.loads(vp.read_text())["vault"] == worded.resolve().as_posix(), f"{why}: refused, the config as it was")
    nm = tmp / "v2" / "config.json"
    firstrun.write(nm, str(top), {}, "none")
    firstrun.set_vault(nm, str(other), {})
    check(json.loads(nm.read_text())["daily"]["template"] == "", "with no model: no template of the agent's")
    # The same notes moved and found again (2026-12-09): a folder with no
    # daily-note settings of its own keeps the person's daily folder and
    # names, or the days written before would not be found.
    mv = tmp / "v3" / "config.json"
    firstrun.write(mv, str(top), {"dir": "Journal", "format": "YYYY.MM.DD", "template": ""}, "none")
    moved_to = tmp / "MovedNotes"
    (moved_to / "Journal").mkdir(parents=True)
    firstrun.set_vault(mv, str(moved_to), {})
    d = json.loads(mv.read_text())["daily"]
    check(d["dir"] == "Journal" and d["format"] == "YYYY.MM.DD", f"a folder moved and found again: its daily notes as they were ({d})")

    # --- Tab in the typed path
    fs = tmp / "Folders"
    for name in ("Alpha", "Alphabet", "Beta", ".hidden"):
        (fs / name).mkdir(parents=True)
    (fs / "Alfile.md").write_text("")
    # The paths are this system's, so the platform is too: Linux's rules
    # where it is Linux, a Mac's where it is a Mac, Windows' on Windows.
    plat = "windows" if WINDOWS else "macos" if sys.platform == "darwin" else "linux"
    base = fs.as_posix()
    c = firstrun.complete(base + "/Al", platform=plat)
    check(c == {"text": base + "/Alpha", "matches": ["Alpha", "Alphabet"]}, f"Tab: as far as the folders agree; files left out ({c})")
    c = firstrun.complete(base + "/B", platform=plat)
    check(c == {"text": base + "/Beta/", "matches": ["Beta"]}, f"…one folder: all of it, and on into it ({c})")
    check(firstrun.complete(base + "/", platform=plat)["matches"] == ["Alpha", "Alphabet", "Beta"], "…a hidden folder only when its dot is typed")
    check(firstrun.complete(base + "/.h", platform=plat)["text"] == base + "/.hidden/", "…as it is then")
    c = firstrun.complete(base + "/al", platform=plat)
    if plat == "linux":
        check(c["matches"] == [], "…case counts on Linux")
        c = firstrun.complete(base + "/al", platform="macos")
    check(c["text"] == base + "/Alpha" and len(c["matches"]) == 2, f"…not on a Mac or Windows, and the folder's own case is given ({c})")
    if WINDOWS:
        c = firstrun.complete(str(fs) + "\\B", platform="windows")
        check(c["text"] == base + "/Beta/", f"…Windows' backslashes read, / given back ({c})")
    (home / "Notes").mkdir()
    c = firstrun.complete("~/No", {"HOME": str(home)}, plat)
    check(c["text"] == "~/Notes/", f"…~ stays ~ ({c})")
    check(firstrun.complete("Notes", {"HOME": str(home)}, plat) == {"text": "Notes", "matches": []}, "…a relative path: nothing guessed")
    check(firstrun.complete(base + "/Zz", platform=plat) == {"text": base + "/Zz", "matches": []}, "…no match: as typed")

    # --- a sign-in in a terminal
    marker = tmp / "sign" / "done"
    marker.parent.mkdir()
    cmd, files = firstrun.terminal_command(["/x/opencode", "auth", "login"], marker, "macos")
    check(cmd[0] == "osascript" and 'tell application "Terminal"' in cmd and str(marker.parent / "sign-in.sh") == cmd[-1]
          and "/x/opencode auth login; echo $? > " in next(iter(files.values())), f"a Mac: Terminal.app, running the sign-in ({cmd})")
    cmd, files = firstrun.terminal_command(["C:/x/opencode.cmd", "auth", "login"], marker, "windows")
    body = next(iter(files.values()))
    check(cmd[:3] == ["cmd.exe", "/c", "start"] and "powershell.exe" in cmd and cmd[-1].endswith("sign-in.ps1")
          and "& 'C:/x/opencode.cmd' 'auth' 'login'" in body and "Set-Content -LiteralPath" in body,
          f"Windows: PowerShell in a window of its own ({cmd})")
    # Windows PowerShell 5.1 reads a .ps1 without a byte-order mark in the
    # ANSI code page: a home such as C:\Users\José broke the sign-in.
    cmd, files = firstrun.terminal_command(["C:/Users/José/npm/opencode.cmd", "auth", "login"], marker, "windows")
    firstrun.write_files(files)
    ps1 = marker.parent / "sign-in.ps1"
    check(ps1.read_bytes().startswith(b"\xef\xbb\xbf") and "José" in ps1.read_text(encoding="utf-8-sig"),
          "…its script written with a byte-order mark, the accented path whole")
    cmd, files = firstrun.terminal_command(["/x/opencode", "auth", "login"], marker, "macos")
    firstrun.write_files(files)
    check(not (marker.parent / "sign-in.sh").read_bytes().startswith(b"\xef\xbb\xbf"), "…and a Mac's sh script without one")
    tbin = tmp / "tbin"
    tbin.mkdir()
    if not WINDOWS:
        launcher = tbin / "omarchy-launch-floating-terminal-with-presentation"
        launcher.write_text('#!/bin/sh\n(sleep 0.3; sh -c "$*") >/dev/null 2>&1 &\n')
        launcher.chmod(0o755)
        (tbin / "signin").write_text("#!/bin/sh\nexit 3\n")
        (tbin / "signin").chmod(0o755)
        cmd, _ = firstrun.terminal_command(["signin"], marker, "linux", {"PATH": str(tbin)})
        check(cmd[0] == str(launcher), f"Omarchy: its floating terminal ({cmd})")
        code = firstrun.in_terminal([str(tbin / "signin")], "linux", {"PATH": str(tbin) + os.pathsep + os.environ.get("PATH", "")},
                                    timeout=20, poll=0.1)
        check(code == 3, f"…waited for, its exit code given back ({code})")
    try:
        firstrun.terminal_command(["signin"], marker, "linux", {"PATH": str(tmp / "empty")})
        check(False, "no terminal: said")
    except FileNotFoundError as e:
        check("signin" in str(e), f"no terminal at all: said, with the command to run ({e})")

    # --- the system's folder picker
    check(firstrun.pick_command("linux", {"PATH": str(tmp / "empty")}) == [], "Linux (Omarchy): no picker, the path is typed")
    # A Linux desktop (the PySide6 host says which, LONGHAND_DESKTOP):
    # kdialog on KDE, else zenity, when they are there (2026-11-29).
    pickers = tmp / "pickers"
    pickers.mkdir()
    for tool in ("zenity", "kdialog"):
        (pickers / tool).write_text("#!/bin/sh\n")
        (pickers / tool).chmod(0o755)
    gnome = firstrun.pick_command("linux", {"PATH": str(pickers), "LONGHAND_DESKTOP": "gnome", "HOME": "/home/me"})
    kde = firstrun.pick_command("linux", {"PATH": str(pickers), "LONGHAND_DESKTOP": "kde", "HOME": "/home/me"})
    check(gnome[0].endswith("zenity") and "--directory" in gnome and "--filename=/home/me/" in gnome
          and kde[0].endswith("kdialog") and "--getexistingdirectory" in kde,
          f"a Linux desktop: zenity, kdialog on KDE, starting at the home ({gnome[1:3]}, {kde[1:4]})")
    check(firstrun.pick_command("linux", {"PATH": str(tmp / "empty"), "LONGHAND_DESKTOP": "gnome"}) == []
          and firstrun.picker_name("linux", {"PATH": str(tmp / "empty"), "LONGHAND_DESKTOP": "gnome"}) == ""
          and firstrun.picker_name("linux", {"PATH": str(pickers), "LONGHAND_DESKTOP": "sway"}) == "the file chooser"
          and firstrun.picker_name("linux", {"PATH": str(pickers)}) == "",
          "…none without either, nor under Omarchy's shell; `setup detect` names it for the page")
    mac = firstrun.pick_command("macos")
    said_mac = "\n".join(mac[2::2])
    check(mac[0] == "osascript" and set(mac[1::2]) == {"-e"} and "NSOpenPanel" in said_mac
          and "setCanChooseDirectories:true" in said_mac and f"setLevel:{firstrun.MAC_PICK_LEVEL}" in said_mac,
          f"a Mac: Finder's open panel, for a folder, above the overlay ({said_mac})")
    sys.path.insert(0, str(ROOT / "macos"))
    import cocoa
    check(firstrun.MAC_PICK_LEVEL > cocoa.NSPopUpMenuWindowLevel, "…a level above the overlay's (cocoa.configure_overlay)")
    win = firstrun.pick_command("windows", {"PATH": str(tmp / "empty")})
    import base64
    said_win = base64.b64decode(win[-1]).decode("utf-16-le") if "-EncodedCommand" in win else ""
    check(win[0] == "powershell.exe" and "-STA" in win and "TopMost = $true" in said_win
          and "FileOpenDialog" in said_win and "0x20" in said_win and "LonghandPick]::Folder($o.Handle" in said_win
          and "catch {" in said_win and "FolderBrowserDialog" in said_win,
          f"Windows PowerShell 5.1: Explorer's dialog (IFileDialog, folders), owned by a form on top, the old one if that fails ({win[:4]})")
    seven = firstrun.pick_command("windows", {"PATH": str(tmp / "empty"), "LONGHAND_PICK_SHELL": "pwsh"})
    check("-Command" in seven and "FolderBrowserDialog" in seven[-1] and "TopMost = $true" in seven[-1],
          "…PowerShell 7's own FolderBrowserDialog, which is Explorer's already")
    check(firstrun.pick_command("windows", {"PATH": str(tmp / "empty"), "LONGHAND_PICK_SHELL": "pwsh"})[0] == "pwsh",
          "…or the PowerShell LONGHAND_PICK_SHELL names (tests/picker_check.py)")

    class Ran:
        def __init__(self, code, out):
            self.returncode, self.stdout = code, out.encode("utf-8")
    said = lambda code, out, plat: firstrun.pick_folder(plat, {}, run=lambda *a, **k: Ran(code, out))  # noqa: E731
    check(said(0, "/Users/me/Notes/\n", "macos") == "/Users/me/Notes", "a Mac's answer: the path, no slash at its end")
    check(said(1, "", "macos") == "", "…closed: nothing")
    check(said(0, "C:\\Users\\me\\Notes", "windows") == "C:/Users/me/Notes", "Windows' answer: with / between its parts")
    check(said(0, "D:\\", "windows") == "D:/", "…a drive's top kept as it is")
    check(said(0, "", "windows") == "", "…cancelled: nothing")

    # --- the runner, with no config, then with "none"
    xdg = tmp / "x"
    run_env = dict(os.environ, XDG_CONFIG_HOME=str(xdg / "config"), XDG_STATE_HOME=str(xdg / "state"), HOME=str(home),
                   USERPROFILE=str(home), APPDATA=str(home / "AppData" / "Roaming"), LONGHAND_CONFIG="")
    run_env.pop("LONGHAND_CONFIG")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "detect"], env=run_env, capture_output=True, text=True,
                       stdin=subprocess.DEVNULL, timeout=60)
    d = json.loads(r.stdout) if r.returncode == 0 else {}
    check(r.returncode == 0 and "vaults" in d and "models" in d and d["newFolder"], f"`setup detect` runs with no config ({r.stderr[-200:]})")
    notes = tmp / "MyNotes"
    r = subprocess.run([sys.executable, str(AGENT), "setup", "write", "--vault", str(notes), "--create", "--model", "none"],
                       env=run_env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    out = json.loads(r.stdout.strip().splitlines()[-1]) if r.returncode == 0 and r.stdout.strip() else {}
    check(r.returncode == 0 and out.get("model") == "none" and (xdg / "config" / "longhand" / "config.json").is_file(),
          f"`setup write` writes the config and says so in one line of JSON ({r.stdout[-200:]} {r.stderr[-200:]})")
    check((notes / "Daily").is_dir() and not (notes / "agents").exists(), "…with no model: the daily folder, nothing of the agent's")
    r = subprocess.run([sys.executable, str(AGENT), "run", "--trigger", "open"], env=run_env, capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 2 and "no model chosen yet" in r.stderr, f"a pass with no model is refused, saying why ({r.stderr.strip()})")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "write", "--vault", str(notes), "--model", "none"],
                       env=run_env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 2 and "is there already" in r.stderr, "…and a second `setup write` refused")
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "doctor")], env=run_env, capture_output=True, text=True,
                       stdin=subprocess.DEVNULL, timeout=60)
    check("none chosen yet: the agent is off" in r.stdout and "model route" not in r.stdout,
          f"the doctor: the agent off, no route asked for ({r.stdout[:400]})")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "model"], env=run_env, capture_output=True, text=True,
                       stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 2 and "needs --model" in r.stderr, f"`setup model` with no model named: refused ({r.stderr.strip()})")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "model", "--model", "prov/m-1"], env=run_env, capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, timeout=60)
    out = json.loads(r.stdout.strip().splitlines()[-1]) if r.returncode == 0 and r.stdout.strip() else {}
    cfg = json.loads((xdg / "config" / "longhand" / "config.json").read_text())
    check(r.returncode == 0 and out.get("was") == "none" and out.get("model") == "prov/m-1" and cfg["model"] == "prov/m-1",
          f"`setup model`: the model changed, said in one line of JSON ({r.stdout[-200:]} {r.stderr[-200:]})")
    check((notes / "agents" / "longhand").is_dir() and (notes / "agents" / "longhand" / "templates" / "daily.md").is_file()
          and (xdg / "config" / "opencode" / "agent" / "longhand.md").is_file(),
          "…from none: what `install` makes, the agent's folders, its definitions and the daily template")
    moved = tmp / "MovedNotes"
    r = subprocess.run([sys.executable, str(AGENT), "setup", "vault", "--vault", str(moved), "--create"], env=run_env,
                       capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    out = json.loads(r.stdout.strip().splitlines()[-1]) if r.returncode == 0 and r.stdout.strip() else {}
    cfg = json.loads((xdg / "config" / "longhand" / "config.json").read_text())
    check(r.returncode == 0 and out.get("changed") and cfg["vault"] == moved.resolve().as_posix() and cfg["model"] == "prov/m-1",
          f"`setup vault`: the folder changed, the model kept, said in one line of JSON ({r.stdout[-200:]} {r.stderr[-200:]})")
    check((moved / "Daily").is_dir() and (moved / "agents" / "longhand" / "templates" / "daily.md").is_file()
          and (notes / "agents" / "longhand").is_dir(),
          "…the new folder made ready as `install` makes one, the old one left as it was")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "vault"], env=run_env, capture_output=True, text=True,
                       stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 2 and "needs --vault" in r.stderr, "`setup vault` with no folder: refused")
    # The fallback and the effort, from Settings (2026-11-30): `setup set`.
    r = subprocess.run([sys.executable, str(AGENT), "setup", "set", "--key", "fallbackModel", "--value", "codex/gpt-test"],
                       env=run_env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    out = json.loads(r.stdout.strip().splitlines()[-1]) if r.returncode == 0 and r.stdout.strip() else {}
    cfg = json.loads((xdg / "config" / "longhand" / "config.json").read_text())
    check(r.returncode == 0 and out.get("changed") and cfg["fallbackModel"] == "codex/gpt-test" and cfg["model"] == "prov/m-1",
          f"`setup set`: the fallback set, said in one line of JSON ({r.stdout[-200:]} {r.stderr[-200:]})")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "set", "--key", "variant", "--value", "high"],
                       env=run_env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 2 and "takes no effort" in r.stderr and "variant" not in json.loads((xdg / "config" / "longhand" / "config.json").read_text()),
          f"…an effort for an opencode model: refused, said why ({r.stderr.strip()})")
    # What the page sets in settings.json for the runner, over config.json:
    # the papers' folder, the languages, proposals kept on one machine.
    loader = importlib.machinery.SourceFileLoader("longhand_agent_settable", str(AGENT))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    la = importlib.util.module_from_spec(spec)
    saved_cfg = os.environ.get("LONGHAND_CONFIG")
    os.environ["LONGHAND_CONFIG"] = str(xdg / "config" / "longhand" / "config.json")
    try:
        loader.exec_module(la)
        (xdg / "config" / "longhand" / "settings.json").write_text(json.dumps(
            {"inbox": "~/Papers", "languages": ["Deutsch"], "shareProposals": False, "vault": "/elsewhere"}))
        got = la.load_config()
        check(got["inbox"] == "~/Papers" and got["languages"] == ["Deutsch"] and got["shareProposals"] is False
              and got["vault"] == moved.resolve().as_posix(),
              "settings.json's papers' folder, languages and proposals reach the runner; its vault does not")
        (xdg / "config" / "longhand" / "settings.json").unlink()
    finally:
        if saved_cfg is None:
            os.environ.pop("LONGHAND_CONFIG", None)
        else:
            os.environ["LONGHAND_CONFIG"] = saved_cfg
    r = subprocess.run([sys.executable, str(AGENT), "setup", "complete", "--path", base + "/B"], env=run_env, capture_output=True,
                       text=True, stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 0 and json.loads(r.stdout)["text"] == base + "/Beta/", f"`setup complete` ({r.stdout.strip()})")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "login", "--route", "claude"], env=dict(run_env, PATH=str(tmp / "empty")),
                       capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 2 and "Claude Code is not installed" in r.stderr, f"a sign-in with the program not there: said ({r.stderr.strip()})")
    oc_run = dict(run_env, PATH=str(ocbin) + os.pathsep + os.environ.get("PATH", ""), XDG_DATA_HOME=str(ocdata))
    r = subprocess.run([sys.executable, str(AGENT), "setup", "models", "--route", "opencode", "--first", "third"], env=oc_run,
                       capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    got = json.loads(r.stdout) if r.returncode == 0 else {}
    check(got == {"models": ["third/route/inner-1", "prov/m-1", "prov/m-2"], "providers": ["prov", "third"]},
          f"`setup models --route opencode`: opencode's models for the providers signed in, as JSON ({r.stdout[-300:]} {r.stderr[-200:]})")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "models", "--route", "codex"], env=oc_run,
                       capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    check(r.returncode == 2 and "opencode's models only" in r.stderr, f"…another route's: refused ({r.stderr.strip()})")

    # --- a folder typed by its path, looked at first (setup check)
    c = firstrun.check_folder(str(tmp / "Typed" / "Notes"))
    check(not c["exists"] and c["canMake"] and "problem" not in c, f"a folder not there yet: it can be made ({c})")
    (tmp / "afile.md").write_text("x")
    c = firstrun.check_folder(str(tmp / "afile.md"))
    check(c["exists"] and not c["isDir"] and "file" in c.get("problem", ""), f"a file is no folder ({c.get('problem')})")
    c = firstrun.check_folder("Notes")
    check("whole path" in c.get("problem", "") and not c["exists"], f"a path not from the top refused ({c.get('problem')})")
    c = firstrun.check_folder(str(nested))
    check(c["isDir"] and c["obsidian"] and c["daily"]["dir"] == "journal/daily" and c["daily"]["changed"] == []
          and c["obsidianDaily"]["format"] == "YYYY.MM.DD" and not c["longhand"],
          f"an Obsidian vault typed: its daily notes as Longhand keeps them ({c['daily']})")
    (nested / "agents" / "longhand").mkdir(parents=True)
    c = firstrun.check_folder(str(nested))
    check(c["longhand"] and c["obsidian"], "a vault Longhand wrote in before (synced from another computer) is known")
    check(any(v["name"] == "Nested" and v["longhand"] for v in firstrun.find_vaults({"HOME": str(home), "PATH": ""}, "linux")),
          "…in Obsidian's list too")
    r = subprocess.run([sys.executable, str(AGENT), "setup", "check", "--vault", str(tmp / "Typed" / "Notes")],
                       env=run_env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
    c = json.loads(r.stdout) if r.returncode == 0 else {}
    check(c.get("canMake") is True and not (tmp / "Typed").exists(), f"`setup check` looks, making nothing ({r.stderr[-200:]})")

    # --- where model programs are looked for beyond PATH
    win = firstrun.program_dirs({"USERPROFILE": str(home), "APPDATA": str(tmp / "Roaming")}, "windows")
    check(tmp / "Roaming" / "npm" in win, f"on Windows, npm's global folder (%APPDATA%\\npm) ({win[-2:]})")
    check(pathlib.Path("/opt/homebrew/bin") in firstrun.program_dirs({"HOME": str(home)}, "macos"), "on a Mac, Homebrew's")
    for v in ("v18.2.0", "v22.11.0", "v9.0.0"):
        (home / ".nvm" / "versions" / "node" / v / "bin").mkdir(parents=True)
    nvm = [d for d in firstrun.program_dirs({"HOME": str(home)}, "linux") if ".nvm" in d.parts]
    check([d.parent.name for d in nvm] == ["v22.11.0", "v18.2.0", "v9.0.0"], f"nvm's node folders, the newest first ({nvm})")
    nhome = tmp / "npmhome"
    (nhome / ".npm-global" / "bin").mkdir(parents=True)
    program(nhome / ".npm-global" / "bin", "codex")
    got = [m["route"] for m in firstrun.find_models({"HOME": str(nhome), "PATH": ""}, "linux", tmp / "npmstate")]
    check(got == ["codex"], f"a program in npm's global folder found with no PATH naming it (a Mac app's PATH) ({got})")

    # --- tools/install: shell.json, and the doctor's features
    loader = importlib.machinery.SourceFileLoader("longhand_install_probe", str(ROOT / "tools" / "install"))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    install = importlib.util.module_from_spec(spec)
    loader.exec_module(install)
    shell = tmp / "xdg" / "omarchy"
    shell.mkdir(parents=True)
    sj = shell / "shell.json"
    # The shell draws a widget only from bar.layout (Omarchy's
    # PluginRegistry.qml): each goes in its manifest's section, after the
    # section's anchor ("center" is beside the clock: centerEnd). Until
    # 2026-11-29 they went into plugins[], and were never seen.
    before = {"bar": {"layout": {"left": [{"id": "omarchy.workspaces"}],
                                 "centerEnd": [{"id": "omarchy.weather"}, {"id": "omarchy.elsewhen"}],
                                 "right": [{"id": "omarchy.tray", "pinned": ["x"]}, {"id": "omarchy.audio"},
                                           {"id": "longhand.pomo"}]}},
              "plugins": [{"id": "other"}, {"id": "longhand.page"}], "theme": "kept"}
    sj.write_text(json.dumps(before))
    install.register_plugins(tmp / "xdg")
    sh = json.loads(sj.read_text())
    layout = sh["bar"]["layout"]
    baks = list(shell.glob("shell.json.bak-longhand-*"))
    check(layout["right"] == [{"id": "omarchy.tray", "pinned": ["x"]}, {"id": "longhand.page"}, {"id": "omarchy.audio"},
                              {"id": "longhand.pomo"}],
          f"the page's widget in the bar, after the tray; the timer already there, left where it was ({layout['right']})")
    check(layout["centerEnd"] == [{"id": "omarchy.weather"}, {"id": "longhand.deadline"}, {"id": "omarchy.elsewhen"}],
          f"the deadlines beside the clock (\"center\" is centerEnd), after the weather ({layout['centerEnd']})")
    check(sh["plugins"] == before["plugins"] and sh["theme"] == "kept" and layout["left"] == before["bar"]["layout"]["left"],
          f"…plugins[] and the rest as they were, nothing put twice ({sh['plugins']})")
    check(len(baks) == 1 and json.loads(baks[0].read_text()) == before, "…shell.json as it was kept first")
    install.register_plugins(tmp / "xdg")
    check(len(list(shell.glob("shell.json.bak-longhand-*"))) == 1 and json.loads(sj.read_text()) == sh, "…and a second run changes nothing")
    # A bar with no sections yet (a fresh shell.json): each at its section's end.
    sj.write_text(json.dumps({"plugins": []}))
    install.register_plugins(tmp / "xdg")
    layout = json.loads(sj.read_text())["bar"]["layout"]
    check(layout == {"right": [{"id": "longhand.page"}], "centerEnd": [{"id": "longhand.pomo"}, {"id": "longhand.deadline"}]},
          f"…and into a bar with none of its sections yet ({layout})")

    # Linux without Omarchy's shell: the page in the PySide6 host, as on
    # macOS and Windows (`linux`, 2026-11-29; until then it said Omarchy
    # was needed and stopped). What `linux` does: tests/test_linux_desktop.py.
    import contextlib
    import io
    real_which, real_linux = install.shutil.which, install.linux
    install.shutil.which = lambda name, *a, **kw: None if name == "omarchy-shell" else real_which(name, *a, **kw)
    install.linux = lambda args: ("linux", args)
    os.environ.pop("LONGHAND_SKIP_SHELL_CHECK", None)
    os.environ.pop("LONGHAND_QT_HOST", None)
    try:
        went = install.omarchy("the args")
    finally:
        install.shutil.which, install.linux = real_which, real_linux
    check(went == ("linux", "the args"), f"no omarchy-shell: the install for other Linux desktops, with its arguments ({went})")

    # Omarchy's launcher entry, re-run: the themed one (tools/theme_icon.py
    # writes a file) written again in the theme's colours, not linked over.
    # Not on Windows, which makes symlinks for an administrator only.
    if not WINDOWS:
        sys.path.insert(0, str(ROOT / "tools"))
        import theme_icon
        state = tmp / "themestate"
        colors = state / "omarchy" / "current" / "theme" / "colors.toml"
        colors.parent.mkdir(parents=True)
        colors.write_text('background = "#101010"\nforeground = "#eeeeee"\naccent = "#ff8800"\n')
        saved = theme_icon.COLORS, theme_icon.OUT, theme_icon.install_hook, install.theme_hook_path
        hooked = []
        theme_icon.COLORS, theme_icon.OUT = colors, state / "longhand" / "icon"
        hook = tmp / "hooks" / "theme-set.d" / "longhand-icon"
        install.theme_hook_path = lambda: hook

        def install_hook(quiet=False):         # as `omarchy hook install` does: the hook, in its folder
            hooked.append(1)
            hook.parent.mkdir(parents=True, exist_ok=True)
            hook.write_text(theme_icon.HOOK.format(script=pathlib.Path(theme_icon.__file__).resolve()))
            return 0
        theme_icon.install_hook = install_hook
        entry = tmp / "apps" / "longhand.desktop"
        out = io.StringIO()
        try:
            with contextlib.redirect_stdout(out):
                install.launcher_entry(entry)
                first = entry.read_text()
                install.launcher_entry(entry)
                theme_icon.COLORS = tmp / "no-theme" / "colors.toml"
                install.launcher_entry(entry)
        finally:
            theme_icon.COLORS, theme_icon.OUT, theme_icon.install_hook, install.theme_hook_path = saved
        icons = list((state / "longhand" / "icon").glob("longhand-*.svg"))
        check(not entry.is_symlink() and len(icons) == 1 and f"Icon={icons[0]}" in entry.read_text() and entry.read_text() == first,
              f"the launcher's entry in the theme's colours, kept so on a second run and with no theme to read ({out.getvalue()[-200:]!r})")
        check(len(hooked) == (1 if install.shutil.which("omarchy") else 0),
              f"…the theme-set hook installed where omarchy is, and only once: not again while it is there ({hooked})")
        said = out.getvalue().splitlines()
        check(said == [f"launcher → {install.tilde(entry)} (its icon in the theme's colours"
                       + (", again on each theme change)" if hooked else ")")],
              f"…said in one line, the first time only ({said})")
        plain = tmp / "apps2" / "longhand.desktop"
        theme_icon.COLORS = tmp / "no-theme" / "colors.toml"
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                install.launcher_entry(plain)
        finally:
            theme_icon.COLORS = saved[0]
        check(plain.is_symlink() and plain.resolve() == (ROOT / "launcher" / "longhand.desktop").resolve(),
              "…and with no theme, a link to the repo's")
    check("Spotlight" in _with_platform(install, "mac") and "Start menu" in _with_platform(install, "win")
          and "app launcher" in _with_platform(install, "omarchy"), "every install ends saying how to open Longhand again")
    # The block every install ends with, the same shape on every system.
    for which in ("mac", "win", "omarchy"):
        lines = install.done_block(_with_platform(install, which)).splitlines()
        check(len(lines) >= 4 and lines[0] in ("Longhand is installed, from this copy.", f"Longhand {install.release_tag()} is installed.")
              and lines[1].startswith("Open it: ") and lines[2].startswith("From anywhere: ")
              and lines[-1].startswith("Update: longhand update · Remove: longhand uninstall"),
              f"{which}: the last block, which Longhand, how to open it, its keys, update and remove ({lines})")
    saved_path = os.environ.get("LONGHAND_PATH_BEFORE")
    os.environ["LONGHAND_PATH_BEFORE"] = str(tmp / "no-such-folder")
    try:
        check(install.done_block("Open it: x\nFrom anywhere: y").endswith("(`longhand` by name once ~/.local/bin is on your PATH)")
              if not WINDOWS else "open a new terminal" in install.done_block("x"),
              "…and when the terminal it ran in does not find `longhand` by name, it says so")
    finally:
        if saved_path is None:
            os.environ.pop("LONGHAND_PATH_BEFORE", None)
        else:
            os.environ["LONGHAND_PATH_BEFORE"] = saved_path
    said = "ok   vault  x\n\nfeatures you can add (…):\n  + gitleaks               not installed: secret scrubbing\n  + pdftotext              not installed: PDF reading\n"
    check(install.missing_tools(said) == ["gitleaks", "pdftotext"], f"the doctor's features read back ({install.missing_tools(said)})")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
