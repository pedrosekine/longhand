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


def vault(root: pathlib.Path, name: str, daily: dict | None = None) -> pathlib.Path:
    v = root / name
    (v / ".obsidian").mkdir(parents=True)
    if daily is not None:
        (v / ".obsidian" / "daily-notes.json").write_text(json.dumps(daily))
    return v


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

    # --- tools/install: shell.json, and the doctor's features
    loader = importlib.machinery.SourceFileLoader("longhand_install_probe", str(ROOT / "tools" / "install"))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    install = importlib.util.module_from_spec(spec)
    loader.exec_module(install)
    shell = tmp / "xdg" / "omarchy"
    shell.mkdir(parents=True)
    sj = shell / "shell.json"
    sj.write_text(json.dumps({"bar": {"layout": {"right": [{"id": "longhand.pomo"}]}}, "plugins": [{"id": "other"}]}))
    install.register_plugins(tmp / "xdg")
    sh = json.loads(sj.read_text())
    ids = [p["id"] for p in sh["plugins"]]
    baks = list(shell.glob("shell.json.bak-longhand-*"))
    check(ids == ["other", "longhand.page", "longhand.deadline"] and sh["bar"]["layout"]["right"] == [{"id": "longhand.pomo"}],
          f"the page and the deadlines switched on; the timer already in the bar, left there ({ids})")
    check(len(baks) == 1 and "longhand.page" not in baks[0].read_text(), "…shell.json as it was kept first")
    install.register_plugins(tmp / "xdg")
    check(len(list(shell.glob("shell.json.bak-longhand-*"))) == 1 and json.loads(sj.read_text()) == sh, "…and a second run changes nothing")
    said = "ok   vault  x\n\nfeatures you can add (…):\n  + pandoc                 not installed: PDF export\n  + xelatex                not installed: PDF export\n"
    check(install.missing_tools(said) == ["pandoc", "xelatex"], f"the doctor's features read back ({install.missing_tools(said)})")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
