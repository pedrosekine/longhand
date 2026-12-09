"""Longhand's first run: where the notes are and which model answers.

`longhand-agent setup` (docs/install.md). The page asks it what is already
on the machine (`detect`), shows that as two questions, and has it write the
config (`write`); nobody edits JSON. Nothing here calls a model, and nothing
in a vault is changed unless the person said so (`obsidian`).

  detect   the Obsidian vaults Obsidian itself lists, each with its daily-note
           settings and what Longhand can keep of them; the model programs
           installed, and whether each is signed in where that can be told
           without a run; the folder a new vault would go in.
  write    config.json from config.example.json with the answers in it,
           never over one that is there; a new notes folder made when asked.
  model    only `model` and `variant` changed in a config that is there
           (Settings → The agent), a copy of it kept first.
  models   the models opencode can run for the providers signed in
           (`opencode models`), for an opencode whose own config names none.
  login    a model program's sign-in: Codex's into Longhand's own Codex
           folder, Claude Code's in the browser, opencode's in a terminal
           (it asks which provider, so it cannot run unseen).
  check    a folder typed by its path, looked at before anything is
           written: there or not (and whether it can be made), an Obsidian
           vault and its daily notes, and whether Longhand wrote in it before.
  complete the folders a typed path could go on to (Tab in the path).
  pick     the system's own folder picker, on a Mac and on Windows.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXAMPLE = ROOT / "config.example.json"
TEMPLATE = "agents/longhand/templates/daily"    # Longhand's own daily template (`longhand-agent install` writes it)
DAILY_DEFAULT = "Daily"
FORMAT_DEFAULT = "YYYY-MM-DD"
# A date format Longhand reads and writes on every side (the page's
# momentToQt, the runner's moment_to_strftime): these tokens, and between
# them only what a file name takes as it is.
FORMAT_OK = re.compile(r"^(?:YYYY|YY|MM|DD|[-_. ])+$")
# A Codex model when the person's own Codex names none (Longhand runs Codex
# with --ignore-user-config, so a name has to be in the config).
CODEX_MODEL = "gpt-6.2-sol"
CLAUDE_MODEL = "claude-code/sonnet"


def _home(env: dict) -> Path:
    return Path(env.get("HOME") or env.get("USERPROFILE") or Path.home())


def _platform() -> str:
    return "windows" if os.name == "nt" else "macos" if sys.platform == "darwin" else "linux"


# ----------------------------------------------------------------- vaults

def obsidian_registries(env: dict | None = None, platform: str | None = None) -> list[Path]:
    """Where Obsidian keeps its list of vaults (obsidian.json), first found
    first: the app's own folder on each system, and Flatpak's and Snap's."""
    env = dict(os.environ if env is None else env)
    platform = platform or _platform()
    home = _home(env)
    if platform == "windows":
        base = Path(env.get("APPDATA") or home / "AppData" / "Roaming")
        return [base / "obsidian" / "obsidian.json"]
    if platform == "macos":
        return [home / "Library" / "Application Support" / "obsidian" / "obsidian.json"]
    xdg = Path(env.get("XDG_CONFIG_HOME") or home / ".config")
    return [xdg / "obsidian" / "obsidian.json",
            home / ".var" / "app" / "md.obsidian.Obsidian" / "config" / "obsidian" / "obsidian.json",
            home / "snap" / "obsidian" / "current" / ".config" / "obsidian" / "obsidian.json"]


def obsidian_daily(vault: Path) -> dict:
    """The vault's daily-note settings as Obsidian has them: its own
    defaults (the vault's top, YYYY-MM-DD, no template) when the core
    plugin was never set."""
    try:
        raw = json.loads((vault / ".obsidian" / "daily-notes.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        raw = {}
    raw = raw if isinstance(raw, dict) else {}
    return {"folder": str(raw.get("folder") or "").strip("/"),
            "format": str(raw.get("format") or FORMAT_DEFAULT),
            "template": str(raw.get("template") or "").strip("/").removesuffix(".md")}


def daily_plan(obs: dict) -> dict:
    """What Longhand keeps of Obsidian's daily-note settings, and why not
    the rest. Daily notes at the vault's top cannot be Longhand's: nothing
    may be written under the daily folder, and the agent's own files are in
    the vault (Daily/ instead). A format with words or folders in it is not
    one Longhand reads (YYYY-MM-DD instead)."""
    plan = {"dir": obs["folder"], "format": obs["format"], "template": obs["template"], "changed": []}
    if not plan["dir"]:
        plan["dir"] = DAILY_DEFAULT
        plan["changed"].append("folder")
    if not FORMAT_OK.match(plan["format"]):
        plan["format"] = FORMAT_DEFAULT
        plan["changed"].append("format")
    return plan


def find_vaults(env: dict | None = None, platform: str | None = None) -> list[dict]:
    """Obsidian's vaults that are still there, the open one first, then the
    most recently used."""
    seen, out = set(), []
    for reg in obsidian_registries(env, platform):
        try:
            data = json.loads(reg.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        vaults = data.get("vaults") if isinstance(data, dict) else None
        for v in (vaults or {}).values():
            if not isinstance(v, dict) or not v.get("path"):
                continue
            p = Path(str(v["path"]))
            key = os.path.normcase(str(p))
            if key in seen or not p.is_dir():
                continue
            seen.add(key)
            obs = obsidian_daily(p)
            out.append({"path": p.as_posix(), "name": p.name, "open": bool(v.get("open")),
                        "ts": int(v.get("ts") or 0), "obsidian": obs, "daily": daily_plan(obs),
                        "longhand": been_here(p)})
    out.sort(key=lambda v: (not v["open"], -v["ts"]))
    return out


def been_here(folder: Path) -> bool:
    """Whether Longhand has written in this folder before: its agent's
    folder is there (a vault synced from another computer, or a second
    install). What is there is kept; the page says so."""
    return (folder / "agents" / "longhand").is_dir()


def check_folder(path: str) -> dict:
    """A folder given by its path, looked at before anything is written:
    there or not (and then whether it can be made), a folder or a file,
    an Obsidian vault and its daily notes as Longhand would keep them, and
    whether Longhand has been there before. Nothing is changed."""
    p = Path(os.path.expanduser(path.strip()))
    out = {"path": p.as_posix(), "exists": p.exists(), "isDir": p.is_dir(), "obsidian": False,
           "daily": None, "obsidianDaily": None, "longhand": False, "canMake": False}
    if not p.is_absolute():
        out["problem"] = "the whole path, from the top (" + ("C:/…" if _platform() == "windows" else "~/… or /…") + ")"
        return out
    if p.exists() and not p.is_dir():
        out["problem"] = "that is a file, not a folder"
        return out
    if not p.exists():
        # Made only when asked; it can be when the nearest folder above it is.
        up = p.parent
        while not up.exists() and up != up.parent:
            up = up.parent
        out["canMake"] = up.is_dir() and os.access(up, os.W_OK)
        if not out["canMake"]:
            out["problem"] = f"no folder there, and none can be made in {up.as_posix()}"
        return out
    out["obsidian"] = (p / ".obsidian").is_dir()
    obs = obsidian_daily(p)
    out["obsidianDaily"] = obs
    out["daily"] = daily_plan(obs)
    out["longhand"] = been_here(p)
    return out


def new_folder(env: dict | None = None) -> str:
    """Where a new notes folder goes: ~/Longhand, or the next free name.
    A file of that name is passed over too: it stopped `setup detect`, and
    the sheet with it, so the one answer that needs nothing typed was gone
    (2026-11-29, the buttons pass)."""
    home = _home(dict(os.environ if env is None else env))
    p, n = home / "Longhand", 2
    while p.exists() and (not p.is_dir() or any(p.iterdir())):
        p, n = home / f"Longhand {n}", n + 1
    return p.as_posix()


# ----------------------------------------------------------------- models

def program_dirs(env: dict, platform: str | None = None) -> list[Path]:
    """Where a model program can be that the PATH Longhand was started with
    may not name: a Mac app or a login item gets launchd's short PATH, and
    a program installed after Longhand is missing from the PATH it took at
    install. npm's global folder on each system, the installers' own
    folders, Homebrew's on a Mac, and the version managers' (nvm's newest
    node first, Volta, mise, asdf)."""
    platform = platform or _platform()
    home = _home(env)
    dirs = [home / ".local" / "bin", home / ".claude" / "local", home / ".opencode" / "bin", home / ".bun" / "bin",
            home / ".npm-global" / "bin", home / ".volta" / "bin", home / ".local" / "share" / "mise" / "shims",
            home / ".asdf" / "shims"]
    dirs += sorted((home / ".nvm" / "versions" / "node").glob("*/bin"), key=lambda d: _version(d.parent.name), reverse=True)
    if platform == "windows":
        appdata = Path(env.get("APPDATA") or home / "AppData" / "Roaming")
        local = Path(env.get("LOCALAPPDATA") or home / "AppData" / "Local")
        dirs += [appdata / "npm", local / "Programs" / "opencode"]
    elif platform == "macos":
        dirs += [Path("/opt/homebrew/bin"), Path("/usr/local/bin")]
    else:
        dirs += [home / ".linuxbrew" / "bin"]
    return dirs


def _version(name: str) -> tuple:
    return tuple(int(n) for n in re.findall(r"\d+", name)[:3])


def _which(name: str, env: dict, platform: str | None = None) -> str:
    extra = os.pathsep.join(str(d) for d in program_dirs(env, platform))
    return shutil.which(name, path=(env.get("PATH") or "") + os.pathsep + extra) or ""



def _mac_keychain(service: str) -> bool | None:
    try:
        r = subprocess.run(["security", "find-generic-password", "-s", service],
                           capture_output=True, timeout=10, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        return None
    return r.returncode == 0


def _toml_model(path: Path) -> str:
    try:
        m = re.search(r'^\s*model\s*=\s*"([^"]+)"', path.read_text(encoding="utf-8"), re.M)
    except OSError:
        return ""
    return m.group(1) if m else ""


def _opencode_model(env: dict) -> str:
    cfg = Path(env.get("XDG_CONFIG_HOME") or _home(env) / ".config") / "opencode"
    for name in ("opencode.json", "opencode.jsonc"):
        try:
            text = (cfg / name).read_text(encoding="utf-8")
        except OSError:
            continue
        m = re.search(r'^\s{0,4}"model"\s*:\s*"([^"]+)"', text, re.M)
        if m:
            return m.group(1)
    return ""


def _opencode_auth(env: dict) -> dict | None:
    """opencode's sign-ins (auth.json, by provider); None when it is not
    there or cannot be read."""
    path = Path(env.get("XDG_DATA_HOME") or _home(env) / ".local" / "share") / "opencode" / "auth.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


# A model as `opencode models` lists it, one a line: provider/model, the
# model's own name sometimes with a slash in it too (openrouter/x/y).
MODEL_ID = re.compile(r"^[A-Za-z0-9][\w.@:+-]*/\S+$")
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


def agent_model(name: str = "longhand") -> str:
    """The model Longhand's own agent definition names (`model:` in its
    frontmatter): what an opencode with no model of its own runs."""
    try:
        text = (ROOT / "agent" / "opencode" / f"{name}.md").read_text(encoding="utf-8")
    except OSError:
        return ""
    m = re.search(r"^model:\s*(\S+)\s*$", text.split("\n---", 1)[0], re.M)
    return m.group(1) if m else ""


def parse_models(text: str) -> list[str]:
    """The ids in what `opencode models` printed, in its order; anything
    else it says (a warning, a heading) left out."""
    out: list[str] = []
    for line in text.splitlines():
        line = ANSI.sub("", line).strip()
        if MODEL_ID.match(line) and line not in out:
            out.append(line)
    return out


def order_models(ids: list[str], signed: list[str], first: list[str] = (), default: str = "") -> list[str]:
    """The models of the providers signed in (all of them when none listed
    is one: a key in the environment or in opencode.json signs in too),
    grouped by provider in opencode's order, the providers in `first` (just
    signed in) before the rest. Within a provider opencode's order, with
    Longhand's agent's own model first when it is one of them."""
    keep = [i for i in ids if i.split("/", 1)[0] in signed] or list(ids)
    providers: list[str] = []
    for i in keep:
        if i.split("/", 1)[0] not in providers:
            providers.append(i.split("/", 1)[0])
    providers.sort(key=lambda p: first.index(p) if p in first else len(first))
    out: list[str] = []
    for p in providers:
        group = [i for i in keep if i.split("/", 1)[0] == p]
        if default in group:
            group.remove(default)
            group.insert(0, default)
        out += group
    return out


def opencode_models(env: dict | None = None, platform: str | None = None, first: list[str] = (),
                    timeout: float = 20, run=subprocess.run) -> dict:
    """What opencode can run, for the sheet's "which of opencode's
    models?": `opencode models` (about 1.5 s; one id a line, every provider
    it knows), ordered by `order_models`. `providers`: the ones signed in,
    as auth.json lists them. No models when opencode is not there, fails or
    takes too long; it never raises. After `opencode auth login` its config
    often names no model, and "" runs the agent definition's own, maybe on
    a provider the person has no key for (2026-11-29)."""
    env = dict(os.environ if env is None else env)
    platform = platform or _platform()
    signed = list(_opencode_auth(env) or {})
    out = {"models": [], "providers": signed}
    path = _which("opencode", env, platform)
    if not path:
        return out
    # `--standalone`, as the runner's: without it opencode 2 asks its
    # background service, starting one, and fails when another program
    # holds its port (longhand-agent, session_cost).
    try:
        r = run([path, "models", "--standalone"], capture_output=True, stdin=subprocess.DEVNULL, timeout=timeout, env=env)
    except (OSError, ValueError, subprocess.SubprocessError):
        return out
    if r.returncode != 0:
        return out
    said = r.stdout.decode("utf-8", "replace") if isinstance(r.stdout, bytes) else str(r.stdout or "")
    out["models"] = order_models(parse_models(said), signed, list(first), agent_model())
    return out


def find_models(env: dict | None = None, platform: str | None = None, state: Path | None = None) -> list[dict]:
    """Each model program Longhand can run, when installed: its route, the
    model the config would name, and whether it is signed in (None: cannot
    be told without a run). Antigravity is left out on purpose: Google has
    not said scripted use is allowed."""
    env = dict(os.environ if env is None else env)
    platform = platform or _platform()
    home = _home(env)
    state = state or Path(env.get("XDG_STATE_HOME") or home / ".local" / "state") / "longhand"
    out = []
    claude = _which("claude", env, platform)
    if claude:
        if env.get("ANTHROPIC_API_KEY"):
            signed = True
        elif platform == "macos":
            signed = _mac_keychain("Claude Code-credentials")
        else:
            signed = (Path(env.get("CLAUDE_CONFIG_DIR") or home / ".claude") / ".credentials.json").is_file()
        out.append({"route": "claude", "label": "Claude Code", "plan": "your Claude plan", "path": claude,
                    "model": CLAUDE_MODEL, "signedIn": signed,
                    "signIn": "login"})
    codex = _which("codex", env, platform)
    if codex:
        model = _toml_model(home / ".codex" / "config.toml") or CODEX_MODEL
        out.append({"route": "codex", "label": "Codex", "plan": "your ChatGPT plan", "path": codex,
                    "model": f"codex/{model}", "signedIn": (state / "codex" / "auth.json").is_file(),
                    "signIn": "login"})
    opencode = _which("opencode", env, platform)
    if opencode:
        auth = _opencode_auth(env)
        signed = bool(auth)
        model = _opencode_model(env)
        # Signed in, but its own config names no model (2026-11-29): the
        # page asks which of opencode's models (`setup models`), since ""
        # runs the agent definition's own, maybe a provider with no key.
        out.append({"route": "opencode", "label": "opencode", "plan": "your own model key", "path": opencode,
                    "model": model, "signedIn": signed or bool(model), "needsModel": signed and not model,
                    "providers": list(auth) if auth else [],
                    "signIn": "terminal", "signInCommand": "opencode auth login"})
    return out


def detect(env: dict | None = None, platform: str | None = None) -> dict:
    return {"vaults": find_vaults(env, platform), "newFolder": new_folder(env), "models": find_models(env, platform),
            "platform": platform or _platform(), "picker": picker_name(platform, env)}


# ----------------------------------------------------------------- write

# The system's language, by its code, as the agent names languages
# (`languages` in the config). One the table does not know is left out.
LANGUAGES = {"en": "English", "de": "German", "pt": "Portuguese", "es": "Spanish", "fr": "French", "it": "Italian",
             "nl": "Dutch", "sv": "Swedish", "da": "Danish", "nb": "Norwegian", "nn": "Norwegian", "no": "Norwegian",
             "fi": "Finnish", "pl": "Polish", "cs": "Czech", "tr": "Turkish", "el": "Greek", "ru": "Russian",
             "uk": "Ukrainian", "ja": "Japanese", "zh": "Chinese", "ko": "Korean", "ca": "Catalan", "ro": "Romanian",
             "hu": "Hungarian"}


def system_language(env: dict | None = None, platform: str | None = None) -> str:
    """The code of the language the system speaks ("de"), or "" when it
    cannot be told: the locale's variables on Linux and in a Mac's
    terminal, else the system's own setting (Windows' UI language, a Mac's
    AppleLocale), else Python's locale."""
    env = os.environ if env is None else env
    platform = platform or _platform()
    said = ""
    for k in ("LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"):
        v = (env.get(k) or "").split(":")[0].strip()
        if v and v not in ("C", "POSIX") and not v.startswith(("C.", "POSIX.")):
            said = v
            break
    if not said and platform == "windows":
        try:
            import ctypes
            import locale
            said = locale.windows_locale.get(ctypes.windll.kernel32.GetUserDefaultUILanguage(), "")
        except (AttributeError, OSError, ImportError):
            said = ""
    if not said and platform == "macos":
        try:
            said = subprocess.run(["defaults", "read", "-g", "AppleLocale"], capture_output=True, text=True,
                                  timeout=3, stdin=subprocess.DEVNULL).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            said = ""
    if not said:
        try:
            import locale
            said = locale.getlocale()[0] or ""
        except (ValueError, TypeError):
            said = ""
    m = re.match(r"[A-Za-z]{2,3}(?![A-Za-z])", said)
    if m:
        return m.group(0).lower()
    # Windows' locale names a language by its English name ("German_Germany").
    word = re.split(r"[_ (.-]", said, maxsplit=1)[0].lower() if said else ""
    return next((code for code, name in LANGUAGES.items() if name.lower() == word), "")


def first_languages(env: dict | None = None, platform: str | None = None) -> list[str]:
    """The `languages` a first config starts with: the system's language,
    with English beside it (notes are often half in English), else English
    alone — never the author's own four (2026-11-29: a newcomer's agent was
    told they use German, Portuguese and Spanish)."""
    name = LANGUAGES.get(system_language(env, platform), "")
    return [name, "English"] if name and name != "English" else ["English"]


def make_config(vault: str, daily: dict, model: str, env: dict | None = None) -> dict:
    """config.example.json with the answers: the vault, its daily notes,
    and the model ("none": the agent stays off until one is chosen).
    Longhand's own template goes in only with a model, since its first line
    points at the agent's replies. The person's own languages (the
    system's), and no inbox: the Downloads folder is read only once they
    choose it (2026-11-29)."""
    cfg = json.loads(EXAMPLE.read_text(encoding="utf-8"))
    cfg["languages"] = first_languages(env)
    cfg["inbox"] = ""
    cfg["vault"] = Path(os.path.expanduser(vault)).resolve().as_posix()
    template = daily.get("template") or ("" if model == "none" else TEMPLATE)
    cfg["daily"] = {"dir": daily.get("dir") or DAILY_DEFAULT, "format": daily.get("format") or FORMAT_DEFAULT,
                    "template": template}
    cfg["model"] = model
    # The effort is a word Claude Code and Codex both know; an opencode
    # model names its own variants (or none), so it gets none from here.
    if not model.startswith(("claude-code/", "codex/")) or "#" in model:
        cfg.pop("variant", None)
    return cfg


def write_private(cfg_path: Path, text: str) -> None:
    """config.json written whole (a file beside it, then put in its place),
    readable by its owner only: it can hold a calendar's address with its
    token in it (`timetable`). Until 2026-12-09 it was the umask's 0644."""
    tmp = cfg_path.with_name(cfg_path.name + ".tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(tmp, 0o600)            # a .tmp left by a run before keeps its own mode through os.open
    os.replace(tmp, cfg_path)


def write(cfg_path: Path, vault: str, daily: dict, model: str, create: bool = False,
          obsidian: bool = False) -> dict:
    """Write the config, never over one that is there. `create` makes the
    notes folder; `obsidian` points Obsidian's daily notes where Longhand's
    go, with the old settings kept beside them."""
    if cfg_path.exists():
        raise FileExistsError(f"{cfg_path} is there already")
    vp = Path(os.path.expanduser(vault))
    if create:
        vp.mkdir(parents=True, exist_ok=True)
    if not vp.is_dir():
        raise FileNotFoundError(f"no folder at {vp}")
    # A folder given by its path, not picked from Obsidian's list: its own
    # daily-note settings, as far as Longhand can keep them.
    if not daily.get("dir"):
        plan = daily_plan(obsidian_daily(vp))
        daily = {k: plan[k] for k in ("dir", "format", "template")}
    if daily.get("format") and not FORMAT_OK.match(daily["format"]):
        raise ValueError(f"Longhand does not read the date format {daily['format']!r}")
    cfg = make_config(vault, daily, model)
    if obsidian:
        point_obsidian(vp, cfg["daily"])
    cfg_path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    write_private(cfg_path, json.dumps(cfg, indent=2, ensure_ascii=False) + "\n")
    return cfg


def point_obsidian(vault: Path, daily: dict) -> None:
    """Obsidian's daily-notes settings set to Longhand's folder and format,
    the file as it was kept as daily-notes.json.bak (once). Only in an
    Obsidian vault: a folder without `.obsidian/` is not made into one (a
    "change Obsidian's setting" answered for another folder reached a new
    one, 2026-12-09)."""
    if not (vault / ".obsidian").is_dir():
        return
    f = vault / ".obsidian" / "daily-notes.json"
    try:
        old = json.loads(f.read_text(encoding="utf-8"))
        old = old if isinstance(old, dict) else {}
        bak = f.with_name("daily-notes.json.bak")
        if not bak.exists():
            shutil.copy2(f, bak)
    except (OSError, ValueError):
        old = {}
    f.parent.mkdir(parents=True, exist_ok=True)
    new = {**old, "folder": daily["dir"], "format": daily["format"]}
    if daily.get("template"):
        new["template"] = daily["template"]
    f.write_text(json.dumps(new, indent=2) + "\n", encoding="utf-8")


def login_codex(home: Path, codex: str = "codex") -> int:
    """`codex login` into Longhand's own Codex folder: it opens the browser
    and waits for the sign-in."""
    home.mkdir(mode=0o700, parents=True, exist_ok=True)
    return _stoppable([codex, "login"], dict(os.environ, CODEX_HOME=str(home)))


def login_claude(claude: str = "claude") -> int:
    """`claude auth login`: it opens the browser, and the sign-in comes back
    to it on localhost, so nothing has to be typed where it runs."""
    return _stoppable([claude, "auth", "login"], None)


def _stoppable(cmd: list[str], env: dict | None) -> int:
    """A sign-in that waits on the browser, stopped with this process (the
    page's Esc): the program goes too, or it kept its localhost port and
    refused the next sign-in, unseen."""
    p = subprocess.Popen(cmd, env=env, stdin=subprocess.DEVNULL)
    if hasattr(signal, "SIGTERM"):
        signal.signal(signal.SIGTERM, lambda *_: p.terminate())
    try:
        return p.wait()
    finally:
        if p.poll() is None:
            p.terminate()


# ----------------------------------------------------------------- the model, later

def set_model(cfg_path: Path, model: str, agent_dir: str | None = None) -> dict:
    """The model chosen in Settings: only `model` and `variant` change in
    the person's own config.json, a copy of it as it was kept first
    (config.json.bak), the new one written whole or not at all. From "none"
    to a model, Longhand's daily template goes in when the config names
    none: the first run left it out, since its first line points at the
    agent's replies."""
    # "" is opencode on the model its agent definition names, as the first
    # run writes it for an opencode with none of its own.
    model = (model or "").strip()
    if "\n" in model:
        raise ValueError(f"not a model: {model!r}")
    try:
        text = cfg_path.read_text(encoding="utf-8")
    except OSError:
        raise FileNotFoundError(f"no config at {cfg_path}")
    cfg = json.loads(text)
    if not isinstance(cfg, dict):
        raise ValueError(f"{cfg_path} is not a JSON object")
    was = str(cfg.get("model") or "")
    out = {"model": model, "was": was, "changed": model != was, "backup": "", "template": ""}
    if model == was:
        return out
    cfg["model"] = model
    if model != "none":
        # The effort, as make_config gives it: a word Claude Code and Codex
        # both know; an opencode model, or one naming its own, gets none.
        if not model.startswith(("claude-code/", "codex/")) or "#" in model:
            cfg.pop("variant", None)
        elif not cfg.get("variant"):
            cfg["variant"] = json.loads(EXAMPLE.read_text(encoding="utf-8")).get("variant", "high")
        daily = cfg.get("daily") if isinstance(cfg.get("daily"), dict) else None
        if was == "none" and daily is not None and not daily.get("template"):
            agent = (agent_dir or cfg.get("agentDir") or "agents/longhand").strip("/")
            daily["template"] = out["template"] = f"{agent}/templates/daily"
    bak = cfg_path.with_name(cfg_path.name + ".bak")
    shutil.copy2(cfg_path, bak)
    os.chmod(bak, 0o600)
    out["backup"] = str(bak)
    write_private(cfg_path, json.dumps(cfg, indent=2, ensure_ascii=False) + "\n")
    return out


# ----------------------------------------------------------------- the model's effort and fallback, later

# What Settings may set in config.json beside the model (2026-11-30, the
# settings page): the keys that go with the model, so they stay where it
# is. Everything else the page sets lives in its own settings.json.
SETTABLE_KEYS = ("variant", "fallbackModel")
EFFORTS = {"claude-code/": ("low", "medium", "high", "xhigh", "max"),
           "codex/": ("low", "medium", "high", "xhigh", "max"),
           "antigravity/": ("low", "medium", "high", "xhigh")}


def efforts_for(model: str) -> tuple:
    """The efforts a model's route knows; none for an opencode model or one
    that names its own (`#variant`), as make_config has it."""
    model = str(model or "")
    if "#" in model:
        return ()
    return next((e for route, e in EFFORTS.items() if model.startswith(route)), ())


def set_key(cfg_path: Path, key: str, value: str) -> dict:
    """One key of `SETTABLE_KEYS` changed in the person's own config.json,
    as set_model changes the model: a copy as it was kept first
    (config.json.bak), the new one written whole or not at all. "" takes
    the key out. The effort is one the model's route knows."""
    if key not in SETTABLE_KEYS:
        raise ValueError(f"Settings does not set {key!r} (only {', '.join(SETTABLE_KEYS)})")
    value = (value or "").strip()
    if "\n" in value:
        raise ValueError(f"not a value: {value!r}")
    try:
        text = cfg_path.read_text(encoding="utf-8")
    except OSError:
        raise FileNotFoundError(f"no config at {cfg_path}")
    cfg = json.loads(text)
    if not isinstance(cfg, dict):
        raise ValueError(f"{cfg_path} is not a JSON object")
    if key == "variant" and value:
        known = efforts_for(cfg.get("model") or "")
        if not known:
            raise ValueError(f"the model {cfg.get('model') or '(none)'} takes no effort from here")
        if value not in known:
            raise ValueError(f"no effort {value!r} (one of {', '.join(known)})")
    if key == "fallbackModel" and value == "none":
        value = ""
    was = str(cfg.get(key) or "")
    out = {"key": key, "value": value, "was": was, "changed": value != was, "backup": ""}
    if not out["changed"]:
        return out
    if value:
        cfg[key] = value
    else:
        cfg.pop(key, None)
    bak = cfg_path.with_name(cfg_path.name + ".bak")
    shutil.copy2(cfg_path, bak)
    os.chmod(bak, 0o600)
    out["backup"] = str(bak)
    write_private(cfg_path, json.dumps(cfg, indent=2, ensure_ascii=False) + "\n")
    return out


# ----------------------------------------------------------------- the notes, later

def set_vault(cfg_path: Path, vault: str, daily: dict, create: bool = False, obsidian: bool = False) -> dict:
    """Another notes folder, chosen in Settings (2026-11-29: a wrong folder
    on the first day was undone only by editing config.json). Only `vault`
    and `daily` change in the person's own config.json, a copy as it was
    kept first (config.json.bak), the new one written whole or not at all.
    The daily notes as `write` would keep them in that folder (its own
    Obsidian settings when `daily` names no folder); Longhand's template
    with a model, as a first run gives it. Nothing in the folder used until
    now is moved or removed."""
    try:
        cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    except OSError:
        raise FileNotFoundError(f"no config at {cfg_path}")
    if not isinstance(cfg, dict):
        raise ValueError(f"{cfg_path} is not a JSON object")
    vp = Path(os.path.expanduser(vault))
    if not vp.is_absolute():
        raise ValueError(f"not a whole path: {vault}")
    if create:
        vp.mkdir(parents=True, exist_ok=True)
    if not vp.is_dir():
        raise FileNotFoundError(f"no folder at {vp}")
    own = cfg.get("daily") if isinstance(cfg.get("daily"), dict) else {}
    if not daily.get("dir") and own.get("dir") and not (vp / ".obsidian" / "daily-notes.json").is_file():
        # A folder with no daily-note settings of its own (the same notes,
        # moved or renamed and found again; a new folder): the person's
        # own daily folder and names kept. Obsidian's defaults renamed the
        # days to YYYY-MM-DD, and those written before were not found
        # (2026-12-09).
        tpl = str(own.get("template") or "").strip("/")
        daily = {"dir": own["dir"], "format": own.get("format") or FORMAT_DEFAULT,
                 "template": tpl if tpl and (vp / (tpl + ".md")).is_file() else ""}
    elif not daily.get("dir"):
        plan = daily_plan(obsidian_daily(vp))
        daily = {k: plan[k] for k in ("dir", "format", "template")}
    if daily.get("format") and not FORMAT_OK.match(daily["format"]):
        raise ValueError(f"Longhand does not read the date format {daily['format']!r}")
    model = str(cfg.get("model") or "")
    agent = str(cfg.get("agentDir") or "agents/longhand").strip("/")
    new_vault = vp.resolve().as_posix()
    new_daily = {**(cfg.get("daily") if isinstance(cfg.get("daily"), dict) else {}),
                 "dir": daily.get("dir") or DAILY_DEFAULT, "format": daily.get("format") or FORMAT_DEFAULT,
                 "template": daily.get("template") or ("" if model == "none" else f"{agent}/templates/daily")}
    was = str(cfg.get("vault") or "")
    out = {"vault": new_vault, "was": was, "daily": new_daily, "model": model, "backup": "",
           "changed": new_vault != was or new_daily != cfg.get("daily")}
    if obsidian:
        point_obsidian(vp, new_daily)
    if not out["changed"]:
        return out
    cfg["vault"], cfg["daily"] = new_vault, new_daily
    bak = cfg_path.with_name(cfg_path.name + ".bak")
    shutil.copy2(cfg_path, bak)
    os.chmod(bak, 0o600)
    out["backup"] = str(bak)
    write_private(cfg_path, json.dumps(cfg, indent=2, ensure_ascii=False) + "\n")
    return out


# ----------------------------------------------------------------- a terminal

def _ps(s: str) -> str:
    return "'" + s.replace("'", "''") + "'"


def terminal_command(argv: list[str], marker: Path, platform: str | None = None,
                     env: dict | None = None) -> tuple[list[str], dict[Path, str]]:
    """What opens a terminal the person sees running `argv`, and the files
    it needs: Omarchy's floating terminal (any other through
    xdg-terminal-exec), Terminal.app on a Mac, PowerShell on Windows. When
    `argv` ends, its exit code is written to `marker`, which is how the
    runner knows: a terminal launched is not a child it can wait for."""
    import shlex
    env = dict(os.environ if env is None else env)
    platform = platform or _platform()
    folder = marker.parent
    if platform == "windows":
        script = folder / "sign-in.ps1"
        cmd = " ".join(_ps(a) for a in argv)
        body = (f"& {cmd}\r\nSet-Content -LiteralPath {_ps(str(marker))} -Value $LASTEXITCODE\r\n"
                "Write-Host ''\r\nRead-Host 'Done. Enter closes this window, and Longhand checks again'\r\n")
        return (["cmd.exe", "/c", "start", "Longhand sign-in", "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
                 "-File", str(script)], {script: body})
    line = f"{shlex.join(argv)}; echo $? > {shlex.quote(str(marker))}"
    if platform == "macos":
        script = folder / "sign-in.sh"
        body = f"#!/bin/sh\nclear\n{line}\necho\necho 'Done. Longhand checks again; this window can be closed.'\n"
        return (["osascript", "-e", "on run argv", "-e", 'tell application "Terminal"', "-e", "activate",
                 "-e", 'do script "/bin/sh " & quoted form of (item 1 of argv)', "-e", "end tell", "-e", "end run",
                 str(script)], {script: body})
    omarchy = shutil.which("omarchy-launch-floating-terminal-with-presentation", path=env.get("PATH"))
    if omarchy:
        return [omarchy, line], {}
    xte = shutil.which("xdg-terminal-exec", path=env.get("PATH"))
    if xte:
        return [xte, "sh", "-c", line + "; echo; echo 'Done. Enter closes this window.'; read _"], {}
    raise FileNotFoundError("no terminal found to sign in from: run `" + shlex.join(argv) + "` in one")


def write_files(files: dict[Path, str]) -> None:
    """The files a terminal needs, written. A .ps1 with a byte-order mark:
    Windows PowerShell 5.1 reads a script without one in the ANSI code page,
    so a path such as C:\\Users\\José came out wrong and the sign-in did not
    start (2026-11-29). PowerShell 7 reads either."""
    for path, body in files.items():
        path.write_text(body, encoding="utf-8-sig" if path.suffix.lower() == ".ps1" else "utf-8")


def in_terminal(argv: list[str], platform: str | None = None, env: dict | None = None,
                timeout: float = 1800, poll: float = 0.5) -> int:
    """`argv` run in a terminal the person sees, waited for: its exit code,
    or 1 when it is not back within `timeout` seconds."""
    folder = Path(tempfile.mkdtemp(prefix="longhand-sign-in-"))
    marker = folder / "done"
    try:
        launch, files = terminal_command(argv, marker, platform, env)
        write_files(files)
        subprocess.Popen(launch, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         env=None if env is None else dict(env))
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            try:
                said = marker.read_text(encoding="utf-8-sig").strip()
            except OSError:
                time.sleep(poll)
                continue
            if said == "":
                time.sleep(poll)              # written, not yet closed
                continue
            try:
                return int(said)
            except ValueError:
                return 1
        return 1
    finally:
        shutil.rmtree(folder, ignore_errors=True)


# ----------------------------------------------------------------- a path, completed

def complete(typed: str, env: dict | None = None, platform: str | None = None, limit: int = 12) -> dict:
    """The folders a typed path can go on to (Tab in the setup sheet's
    path): `text` is the typed path taken as far as every match agrees, a
    separator after it when only one is left; `matches` the names, at most
    `limit`. `~` stands for the home folder, as typed and as given back."""
    env = dict(os.environ if env is None else env)
    platform = platform or _platform()
    home = _home(env)
    fold = platform in ("windows", "macos")       # their file systems ignore case
    shown = typed.replace("\\", "/") if platform == "windows" else typed
    real = home.as_posix() + shown[1:] if shown == "~" or shown.startswith("~/") else shown
    if shown == "~":
        return {"text": "~/", "matches": []}
    head, _, base = real.rpartition("/")
    if not (real.startswith("/") or (platform == "windows" and re.match(r"^[A-Za-z]:/", real))):
        return {"text": typed, "matches": []}          # a path from nowhere in particular: the whole one is asked for
    folder = Path(head + "/")
    try:
        names = sorted(e.name for e in os.scandir(folder) if e.is_dir()
                       and (e.name.lower().startswith(base.lower()) if fold else e.name.startswith(base))
                       and (base.startswith(".") or not e.name.startswith(".")))
    except OSError:
        names = []
    if not names:
        return {"text": typed, "matches": []}
    common = os.path.commonprefix([n.lower() for n in names] if fold else names)
    common = names[0][:len(common)]
    text = shown[:len(shown) - len(base)] + common + ("/" if len(names) == 1 else "")
    return {"text": text, "matches": names[:limit]}


# ----------------------------------------------------------------- a folder, picked

PICK_PROMPT = "Where are your notes?"
MAC_PICK_LEVEL = 102          # one above the overlay's (macos/cocoa.py, NSPopUpMenuWindowLevel)


def pick_command(platform: str | None = None, env: dict | None = None) -> list[str]:
    """The system's own folder picker, run as a program of its own: a Mac's
    open panel (osascript), Windows' folder dialog through PowerShell (PowerShell 7
    when it is there, whose dialog is Explorer's; owned by a form kept on
    top, so it is not behind Longhand's overlay; Windows PowerShell 5.1's by
    IFileDialog, Explorer's too); on a Linux desktop kdialog or zenity.
    [] where there is none: on Omarchy the path is typed. A program rather than Qt Quick's
    FolderDialog, whose module stopped the page on both systems' hosts
    (2026-11-29, CI). LONGHAND_PICK_SHELL names the PowerShell to run
    (tests/picker_check.py looks at both)."""
    env = dict(os.environ if env is None else env)
    platform = platform or _platform()
    if platform == "macos":
        # Not `choose folder`: its panel is at the modal panels' level (8),
        # under the overlay's (NSPopUpMenuWindowLevel, 101), so it came up
        # behind it (tests/picker_check.py, CI, 2026-11-29). The same
        # Finder panel, NSOpenPanel, lifted one level above the overlay:
        # runModal puts a level set before it back to 8, so a timer in the
        # modal run loop sets it once the panel is up, and again while it
        # is (CI saw the level set first undone).
        lines = ['use framework "AppKit"', "use scripting additions",
                 "property p : missing value",
                 "on lift:t", f"p's setLevel:{MAC_PICK_LEVEL}", "end lift:",
                 "set a to current application's NSApplication's sharedApplication()",
                 "a's setActivationPolicy:1",                      # accessory: windows, no Dock icon
                 "set p to current application's NSOpenPanel's openPanel()",
                 "p's setCanChooseFiles:false", "p's setCanChooseDirectories:true",
                 "p's setCanCreateDirectories:true", f'p\'s setMessage:"{PICK_PROMPT}"',
                 "set t to current application's NSTimer's timerWithTimeInterval:0.2 target:me "
                 'selector:"lift:" userInfo:(missing value) repeats:true',
                 "current application's NSRunLoop's mainRunLoop()'s addTimer:t "
                 "forMode:(current application's NSModalPanelRunLoopMode)",
                 "a's activateIgnoringOtherApps:true",
                 'if (p\'s runModal()) as integer is not 1 then error "User canceled." number -128',
                 "return (p's |URL|()'s |path|()) as text"]
        return ["osascript"] + [x for line in lines for x in ("-e", line)]
    if platform == "windows":
        exe = env.get("LONGHAND_PICK_SHELL") or shutil.which("pwsh", path=env.get("PATH")) or "powershell.exe"
        old = (f"$d = New-Object System.Windows.Forms.FolderBrowserDialog -Property @{{ Description = {_ps(PICK_PROMPT)} }}; "
               "if ($d.ShowDialog($o) -eq [System.Windows.Forms.DialogResult]::OK) { [Console]::Out.Write($d.SelectedPath) }; ")
        if Path(exe).stem.lower() == "powershell":
            # Windows PowerShell 5.1's FolderBrowserDialog is the old "Browse
            # For Folder" tree, with no address bar and no Quick Access
            # (2026-11-29). Explorer's own dialog, as PowerShell 7's is, by
            # IFileDialog with FOS_PICKFOLDERS, owned by the same form; the
            # old one only when that cannot be compiled.
            pick = ("try { Add-Type -TypeDefinition " + _ps(WIN_PICKER) + " -ErrorAction Stop; "
                    f"$p = [LonghandPick]::Folder($o.Handle, {_ps(PICK_PROMPT)}); if ($p) {{ [Console]::Out.Write($p) }} }} "
                    "catch { " + old + "}; ")
        else:
            pick = old
        script = ("[Console]::OutputEncoding = [Text.Encoding]::UTF8; "
                  "Add-Type -AssemblyName System.Windows.Forms; "
                  "$o = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false }; "
                  + pick + "$o.Dispose()")
        if pick is not old:
            # The C# has double quotes, which a command line mangles on
            # their way to PowerShell: the script as UTF-16, in base64.
            import base64
            return [exe, "-NoProfile", "-STA", "-EncodedCommand", base64.b64encode(script.encode("utf-16-le")).decode("ascii")]
        return [exe, "-NoProfile", "-STA", "-Command", script]
    tool = linux_picker(env)
    if tool == "kdialog":
        return [shutil.which("kdialog", path=env.get("PATH")) or "kdialog", "--title", PICK_PROMPT,
                "--getexistingdirectory", str(_home(env))]
    if tool == "zenity":
        return [shutil.which("zenity", path=env.get("PATH")) or "zenity", "--file-selection", "--directory",
                f"--title={PICK_PROMPT}", f"--filename={_home(env).as_posix()}/"]
    return []


def linux_picker(env: dict) -> str:
    """The folder picker a Linux desktop has (2026-11-29): KDE's kdialog on
    KDE, else GNOME's zenity, else kdialog; "" where there is neither, and
    always under Omarchy's shell, which keeps the typed path. Only with the
    PySide6 host, which says its desktop (LONGHAND_DESKTOP)."""
    desktop = env.get("LONGHAND_DESKTOP") or ""
    if not desktop:
        return ""
    have = [t for t in ("kdialog", "zenity") if shutil.which(t, path=env.get("PATH"))]
    if desktop == "kde" and "kdialog" in have:
        return "kdialog"
    return "zenity" if "zenity" in have else have[0] if have else ""


def picker_name(platform: str | None = None, env: dict | None = None) -> str:
    """What the page calls the picker (`setup detect`): Finder, Explorer,
    "the file chooser" on a Linux desktop that has one; "" where the path
    is only typed."""
    env = dict(os.environ if env is None else env)
    platform = platform or _platform()
    if platform == "macos":
        return "Finder"
    if platform == "windows":
        return "Explorer"
    return "the file chooser" if linux_picker(env) else ""


# IFileDialog as a folder picker, for Windows PowerShell 5.1 (pick_command):
# Explorer's own dialog. Only the methods up to GetResult are declared, in
# their vtable's order; Show answers ERROR_CANCELLED's HRESULT when closed.
WIN_PICKER = """using System;
using System.Runtime.InteropServices;
public static class LonghandPick {
  [ComImport, Guid("DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7")] class FileOpenDialog {}
  [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IFileDialog {
    [PreserveSig] int Show(IntPtr owner);
    void SetFileTypes(uint n, IntPtr types);
    void SetFileTypeIndex(uint i);
    void GetFileTypeIndex(out uint i);
    void Advise(IntPtr events, out uint cookie);
    void Unadvise(uint cookie);
    void SetOptions(uint options);
    void GetOptions(out uint options);
    void SetDefaultFolder(IntPtr item);
    void SetFolder(IntPtr item);
    void GetFolder(out IntPtr item);
    void GetCurrentSelection(out IntPtr item);
    void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string name);
    void GetFileName(out IntPtr name);
    void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string title);
    void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string label);
    void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string label);
    void GetResult(out IShellItem item);
  }
  [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IShellItem {
    void BindToHandler(IntPtr bc, ref Guid bhid, ref Guid riid, out IntPtr ppv);
    void GetParent(out IShellItem parent);
    void GetDisplayName(uint sigdn, [MarshalAs(UnmanagedType.LPWStr)] out string name);
  }
  public static string Folder(IntPtr owner, string title) {
    IFileDialog d = (IFileDialog)new FileOpenDialog();
    uint o;
    d.GetOptions(out o);
    d.SetOptions(o | 0x20 | 0x40);            // FOS_PICKFOLDERS, FOS_FORCEFILESYSTEM
    d.SetTitle(title);
    if (d.Show(owner) != 0) return "";
    IShellItem item;
    d.GetResult(out item);
    string path;
    item.GetDisplayName(0x80058000, out path);  // SIGDN_FILESYSPATH
    return path;
  }
}
"""


def pick_folder(platform: str | None = None, env: dict | None = None, run=subprocess.run) -> str:
    """The folder picked, as a path with / between its parts; "" when
    the picker was closed, or there is none."""
    platform = platform or _platform()
    cmd = pick_command(platform, env)
    if not cmd:
        return ""
    try:
        r = run(cmd, capture_output=True, stdin=subprocess.DEVNULL, timeout=3600)
    except (OSError, subprocess.SubprocessError):
        return ""
    if r.returncode != 0:
        return ""                                   # closed: a Mac says "User canceled" and fails
    path = r.stdout.decode("utf-8", "replace").strip()
    if platform == "windows":
        path = path.replace("\\", "/")
    return path.rstrip("/") if len(path) > 1 and not re.match(r"^[A-Za-z]:/$", path) else path
