"""tools/install, and what keeps it working (docs/install.md).

On Windows, `tools/install --tools`: after winget, what it installed is
found though this process's PATH predates it (MiKTeX's initexmf), and what
cannot be found or run is said, not a crash. winget, the registry's PATH
and MiKTeX are played by the test: nothing is installed, no PATH is read
or written.

On Linux, a fresh install, `longhand update` and `longhand uninstall`
(tools/upkeep.py, 2026-11-29), end to end in a home of the test's own: a
copy of the repo as it is now, made a git checkout with a remote of its
own (a bare one beside it), installed by its own tools/install with
Omarchy's shell played (LONGHAND_SKIP_SHELL_CHECK, a shell.json, Hyprland
by tests/fake_hyprctl.py, `omarchy hook install` by a stand-in). Nothing
outside the test's folder is read or written, and no shell is restarted.
What it says too (2026-11-29, docs/install.md → "an install you can
read"): one line for the commands and one for the plugins, the doctor's
summary, the block it ends with; nothing for a step that changed nothing
when run again; an update that says what changed and that block only.

Run: python3 tests/run_all.py install
"""
import contextlib
import importlib.machinery
import importlib.util
import io
import os
import pathlib
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def load_install():
    loader = importlib.machinery.SourceFileLoader("longhand_tools_install", str(ROOT / "tools" / "install"))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def windows_tools() -> None:
    sys.path.insert(0, str(ROOT / "windows"))
    import shortcuts
    install = load_install()

    tmp = pathlib.Path(tempfile.mkdtemp(prefix="install-test-"))
    tools = tmp / "winget-tools"          # where winget stands, on this process's PATH
    tools.mkdir()
    (tools / "winget.exe").write_bytes(b"")
    miktex = tmp / "local" / "Programs" / "MiKTeX" / "miktex" / "bin" / "x64"
    registry: list[str] = []               # the PATH a new terminal would get
    calls: list[list[str]] = []

    def fake_run(cmd, **kw):
        calls.append([str(c) for c in cmd])
        if pathlib.Path(cmd[0]).stem == "winget" and "MiKTeX.MiKTeX" in cmd:
            # As MiKTeX's installer does: the program, and its folder on the
            # registry's PATH only.
            miktex.mkdir(parents=True, exist_ok=True)
            (miktex / "initexmf.exe").write_bytes(b"")
            registry.append(str(miktex))

    def plain(cmd, **kw):
        calls.append([str(c) for c in cmd])

    install.run = fake_run
    shortcuts.new_terminal_path = lambda: list(registry)
    # MiKTeX's own folders, the test's: nothing there until "installed".
    os.environ["LOCALAPPDATA"] = str(tmp / "local")
    os.environ["ProgramFiles"] = str(tmp / "programs")

    def tools_run(packages, path):
        calls.clear()
        env = {"PATH": path}
        os.environ["PATH"] = path
        out = io.StringIO()
        try:
            with contextlib.redirect_stdout(out):
                install.install_tools(packages, env)
            return out.getvalue(), env, None
        except Exception as e:  # noqa: BLE001 — what the test is about
            return out.getvalue(), env, e

    # 1. Fresh: MiKTeX installed by winget, its folder only in the registry.
    said, env, err = tools_run(["JohnMacFarlane.Pandoc", "MiKTeX.MiKTeX"], str(tools))
    check(err is None, f"winget then initexmf in one run does not crash ({err!r})")
    check([pathlib.Path(c[0]).stem for c in calls] == ["winget", "winget", "initexmf"],
          f"each package by winget, then initexmf ({[c[:4] for c in calls]})")
    check(calls and [os.path.normcase(calls[-1][0]), *calls[-1][1:]]
          == [os.path.normcase(miktex / "initexmf.exe"), "--set-config-value=[MPM]AutoInstall=1"],
          "initexmf is the one MiKTeX just installed, told to fetch packages by itself")
    check(str(miktex) in env["PATH"].split(os.pathsep) and str(miktex) in os.environ["PATH"].split(os.pathsep),
          "the registry's new folder is on this process's PATH, and its children's")
    check(env["PATH"].split(os.pathsep)[0] == str(tools), "…at the end: what was there first stays first")
    check("open a new terminal" in said, "it says a new terminal has them")

    # 2. Not on the registry's PATH (it was not written yet): MiKTeX's own folder.
    registry.clear()
    install.run = plain
    said, env, err = tools_run(["MiKTeX.MiKTeX"], str(tools))
    check(err is None and calls[-1][0] == str(miktex / "initexmf.exe"),
          f"initexmf found in MiKTeX's folder for the person, though not on PATH ({calls[-1:]})")

    # 3. Nowhere (the install failed, or went elsewhere): said, by hand.
    (miktex / "initexmf.exe").unlink()
    said, env, err = tools_run(["MiKTeX.MiKTeX"], str(tools))
    check(err is None, f"no initexmf anywhere: no crash ({err!r})")
    check([pathlib.Path(c[0]).stem for c in calls] == ["winget"], "…and nothing started in its name")
    check("initexmf --set-config-value=[MPM]AutoInstall=1" in said and "new terminal" in said,
          "…and it says what to run, in a new terminal")

    # 4. For all users: MiKTeX under Program Files.
    allusers = tmp / "programs" / "MiKTeX" / "miktex" / "bin" / "x64"
    allusers.mkdir(parents=True)
    (allusers / "initexmf.exe").write_bytes(b"")
    check(install.find_initexmf(str(tools)) == str(allusers / "initexmf.exe"), "initexmf found under Program Files")

    # 5. A failure to start it (a broken install) is said too.
    def refusing(cmd, **kw):
        calls.append([str(c) for c in cmd])
        if pathlib.Path(cmd[0]).stem == "initexmf":
            raise OSError(193, "%1 is not a valid Win32 application")
    install.run = refusing
    said, env, err = tools_run(["MiKTeX.MiKTeX"], str(tools))
    check(err is None and "initexmf --set-config-value" in said, f"initexmf that cannot start: said, no crash ({err!r})")

    # 6. No winget at all: nothing run, everything said.
    install.run = fake_run
    said, env, err = tools_run(["Gitleaks.Gitleaks", "MiKTeX.MiKTeX"], str(tmp / "nothing-here"))
    check(err is None and not calls, f"no winget: nothing started, no crash ({err!r})")
    check("winget install Gitleaks.Gitleaks" in said and "winget install MiKTeX.MiKTeX" in said
          and "initexmf --set-config-value" in said, "…and every command is said, to run by hand")


SHELL_JSON = {"plugins": [{"id": "someone.else"}],
              "bar": {"layout": {"left": [{"id": "omarchy.workspaces"}], "centerEnd": [{"id": "omarchy.weather"}],
                                 "right": [{"id": "omarchy.tray"}, "omarchy.clock"]}}}
FAKE_OMARCHY = """#!/bin/sh
# `omarchy hook install TYPE FILE`, as Omarchy's does it (a copy under $HOME); anything else: nothing.
echo "$@" >> "$HOME/omarchy-calls"
if [ "$1 $2" = "hook install" ]; then
  mkdir -p "$HOME/.config/omarchy/hooks/$3.d" && cp -- "$4" "$HOME/.config/omarchy/hooks/$3.d/" && exit 0
fi
exit 0
"""

# Quickshell, as longhand-window asks it: no page's process answers (so an
# update's `restart` and the uninstall's `quit` find none), and each call is
# kept. Without it the update restarted the page's window of the session
# the test ran in, on the test's copy of the page.
FAKE_QUICKSHELL = """#!/bin/sh
echo "$@" >> "$HOME/quickshell-calls"
exit 1
"""


def linux_upkeep() -> None:
    import json
    import shutil
    import subprocess
    sys.path.insert(0, str(ROOT / "tests"))
    import fakes

    tmp = pathlib.Path(tempfile.mkdtemp(prefix="upkeep-test-"))
    home = tmp / "home"
    cfg = home / ".config"
    env = dict(os.environ, **fakes.machine(tmp, cfg))
    env.update(HOME=str(home), XDG_CONFIG_HOME=str(cfg), XDG_DATA_HOME=str(home / ".local" / "share"),
               XDG_STATE_HOME=str(home / ".local" / "state"), LONGHAND_SKIP_SHELL_CHECK="1",
               GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.invalid",
               GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.invalid", LANG="C.UTF-8")
    env.pop("LONGHAND_CONFIG", None)
    (tmp / "fakebin" / "omarchy").write_text(FAKE_OMARCHY)
    (tmp / "fakebin" / "omarchy").chmod(0o755)
    (tmp / "fakebin" / "quickshell").write_text(FAKE_QUICKSHELL)
    (tmp / "fakebin" / "quickshell").chmod(0o755)
    env["LONGHAND_WINDOW_ROOT"] = str(tmp / "window")
    # The config names an opencode model: its program is there to find, as
    # on a machine that chose it (CI's Arch has none, and the doctor warned).
    (tmp / "fakebin" / "opencode").write_text("#!/bin/sh\nexit 0\n")
    (tmp / "fakebin" / "opencode").chmod(0o755)
    # …and signed in to a provider (its auth.json; the doctor asks, 2026-12-09).
    (home / ".local" / "share" / "opencode").mkdir(parents=True, exist_ok=True)
    (home / ".local" / "share" / "opencode" / "auth.json").write_text('{"opencode-go": {"type": "api"}}')

    def run(*cmd, cwd=None):
        return subprocess.run([str(c) for c in cmd], capture_output=True, text=True, env=env, cwd=cwd,
                              stdin=subprocess.DEVNULL, timeout=300)

    # The repo as it is now (what is not committed yet too), as a checkout
    # with a remote of its own.
    co = tmp / "longhand"
    listed = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                            capture_output=True, text=True, check=True).stdout.split("\0")
    for rel in filter(None, listed):
        src = ROOT / rel
        if src.is_file():
            (co / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, co / rel)
    remote = tmp / "remote.git"
    for cmd in (["git", "init", "-q", "-b", "main", co], ["git", "-C", co, "add", "-A"],
                ["git", "-C", co, "commit", "-qm", "as it is"], ["git", "clone", "-q", "--bare", co, remote],
                ["git", "-C", co, "remote", "add", "origin", remote], ["git", "-C", co, "fetch", "-q", "origin"],
                ["git", "-C", co, "branch", "-q", "-u", "origin/main"]):
        r = run(*cmd)
        if r.returncode:
            check(False, f"the test's checkout made ({cmd[1:4]}: {r.stderr.strip()})")
            return

    # Omarchy's shell, played: its settings file, a theme, the person's own
    # files beside Longhand's.
    (cfg / "omarchy").mkdir(parents=True)
    (cfg / "omarchy" / "shell.json").write_text(json.dumps(SHELL_JSON))
    theme = home / ".local" / "state" / "omarchy" / "current" / "theme"
    theme.mkdir(parents=True)
    (theme / "colors.toml").write_text('background = "#1e1e2e"\nforeground = "#cdd6f4"\naccent = "#89b4fa"\n')
    bindir = home / ".local" / "bin"
    bindir.mkdir(parents=True)
    (bindir / "mine").write_text("#!/bin/sh\n")
    vault = tmp / "vault"
    vault.mkdir()
    (cfg / "longhand").mkdir()
    (cfg / "longhand" / "config.json").write_text(json.dumps(
        {"vault": str(vault), "daily": {"dir": "Daily"}, "model": "opencode-go/kimi-k2"}))
    bindings = cfg / "hypr" / "bindings.lua"
    bindings.write_text('o.bind("SUPER + Q", "Close", "close")\n' + bindings.read_text())
    before = bindings.read_text()

    # 1. A fresh install.
    r = run(sys.executable, co / "tools" / "install", "--no-open")
    check(r.returncode == 0, f"a fresh install passes its doctor (exit {r.returncode}; {r.stdout[-400:]!r} {r.stderr[-300:]!r})")
    said = r.stdout.splitlines()
    check("commands → ~/.local/bin (pomo, longhand-agent, longhand-check, longhand-read, longhand-doctor, longhand, longhand-window)" in said
          and not any(line.startswith("linked ") for line in said),
          f"…the commands said in one line, from ~, not a `linked` line each ({said[:3]})")
    check("plugins → ~/.config/omarchy/plugins (page, timer, deadlines)" in said
          and not any(line.startswith("same  ") for line in said),
          "…the plugins in one line, not `same  longhand.page (91 files)` for each")
    check(any(line.startswith("launcher → ~/.local/share/applications/longhand.desktop") for line in said)
          and any(line.startswith("shell.json → the page") and "shell.json.bak-longhand-" in line for line in said),
          "…one line for the launcher, one for the bar (the copy of shell.json named)")
    check(any(line.startswith("longhand doctor: all ") and line.endswith(" checks pass") for line in said)
          and not any(line.startswith("ok   ") for line in said) and "--- longhand doctor ---" not in r.stdout,
          "…the doctor's summary, not its rows")
    check(said[-4:-2] == ["Longhand is installed, from this copy.",
                          "Open it: the app launcher (Super+Alt+Space, \"Longhand\"), or the page's seal in the bar"]
          and said[-2].startswith("From anywhere: Super+Alt+= the page, Super+Alt+\\ as a window, once the page's first run binds them")
          and said[-1].startswith("Update: longhand update · Remove: longhand uninstall"),
          f"…and it ends on the block: which Longhand, how to open it, its keys, update and remove ({said[-4:]})")
    check(len(said) <= 16, f"…in a few lines ({len(said)})")
    calls = (home / "omarchy-calls").read_text() if (home / "omarchy-calls").exists() else ""
    check(calls.count("hook install theme-set") == 1, f"…the theme-set hook installed ({calls.strip()!r})")
    r = run(sys.executable, co / "tools" / "install", "--no-open")
    said = r.stdout.splitlines()
    calls = (home / "omarchy-calls").read_text() if (home / "omarchy-calls").exists() else ""
    check(r.returncode == 0 and not any(line.startswith(("commands →", "plugins →", "launcher →", "shell.json →"))
                                        for line in said) and calls.count("hook install theme-set") == 1,
          f"run again: nothing said of steps that changed nothing, the hook not installed again ({said[:4]}, {calls.count('hook install')})")
    modes = (oct((cfg / "longhand").stat().st_mode & 0o777), oct((cfg / "longhand" / "config.json").stat().st_mode & 0o777))
    check(modes == ("0o700", "0o600"), f"the config folder and config.json its owner's alone (a calendar's token) ({modes})")
    links = [bindir / n for n in ("pomo", "longhand-agent", "longhand-check", "longhand-read", "longhand-doctor", "longhand", "longhand-window")]
    check(all(p.is_symlink() and os.path.realpath(p).startswith(str(co)) for p in links),
          "every command linked into the checkout, `longhand` too")
    plugins = cfg / "omarchy" / "plugins"
    check(all((plugins / pid / "manifest.json").is_file() for pid in ("longhand.page", "longhand.pomo", "longhand.deadline")),
          "the three plugins copied")
    entry = home / ".local" / "share" / "applications" / "longhand.desktop"
    hook = home / ".config" / "omarchy" / "hooks" / "theme-set.d" / "longhand-icon"
    check(entry.is_file() and not entry.is_symlink() and hook.is_file(), "the themed launcher entry, and its theme-set hook")
    agents = cfg / "opencode" / "agent"
    check((agents / "longhand.md").is_file(), "the agent's definitions (`longhand-agent install`, a model in the config)")
    # The page keeps the keys (its sheet's "Let the page keep these keys").
    r = run(sys.executable, co / "plugin-page" / "hyprkeys.py", "adopt")
    check(r.returncode == 0 and (cfg / "hypr" / "longhand.lua").is_file(), f"the page keeps the keys ({r.stdout[-200:]})")
    adopted = bindings.read_text()

    # 2. Update: refused while it cannot pull as it is.
    longhand = bindir / "longhand"
    readme = co / "README.md"
    kept = readme.read_text()
    readme.write_text(kept + "mine\n")
    r = run(longhand, "update")
    check(r.returncode == 1 and "changes of yours" in r.stdout and "README.md" in r.stdout and "commit" in r.stdout,
          f"update with a file changed: refused, saying commit or stash ({r.stdout.strip()[-200:]})")
    readme.write_text(kept)
    run("git", "-C", co, "checkout", "-q", "--detach")
    r = run(longhand, "update")
    check(r.returncode == 1 and "on no branch" in r.stdout, f"…on no branch: refused ({r.stdout.strip()[-160:]})")
    run("git", "-C", co, "checkout", "-q", "main")
    run("git", "-C", co, "branch", "-q", "--unset-upstream")
    r = run(longhand, "update")
    check(r.returncode == 1 and "follows no remote branch" in r.stdout, f"…with no remote branch: refused ({r.stdout.strip()[-160:]})")
    run("git", "-C", co, "branch", "-q", "-u", "origin/main")

    # A commit elsewhere, pushed: the update pulls it and the page has it.
    other = tmp / "elsewhere"
    run("git", "clone", "-q", remote, other)
    (other / "plugin-page" / "Updated.qml").write_text("// a change to the page\n")
    run("git", "-C", other, "add", "-A")
    run("git", "-C", other, "commit", "-qm", "a change to the page")
    run("git", "-C", other, "push", "-q", "origin", "main")
    old = run("git", "-C", co, "rev-parse", "--short", "HEAD").stdout.strip()
    # A file the repo no longer has (a QML file deleted or renamed) left in
    # the install: the update takes it away.
    (plugins / "longhand.page" / "Gone.qml").write_text("// taken out of the repo\n")
    r = run(longhand, "update")
    new = run("git", "-C", co, "rev-parse", "--short", "HEAD").stdout.strip()
    check(r.returncode == 0 and old != new and f"{old} → {new} (1 commit)" in r.stdout,
          f"update pulls, and says old → new ({r.stdout.strip()[-200:]!r} {r.stderr.strip()[-200:]!r})")
    check((plugins / "longhand.page" / "Updated.qml").is_file(), "…and the installed page has the change (copied again)")
    check(not (plugins / "longhand.page" / "Gone.qml").exists(), "…and not a file the repo no longer has")
    qs = (home / "quickshell-calls").read_text() if (home / "quickshell-calls").exists() else ""
    check(f"ipc -p {tmp / 'window'} call page state" in qs, f"…the page's window asked to restart, the test's own ({qs.strip()!r})")
    calls = (home / "omarchy-calls").read_text() if (home / "omarchy-calls").exists() else ""
    check("reloads by itself" in r.stdout and "restart" not in calls,
          f"…the page reloads by itself, nothing restarted ({calls.strip()!r})")
    said = r.stdout.splitlines()
    check(r.stdout.count("Longhand updated") == 1 and r.stdout.count("Open it: ") == 1
          and not any(line.startswith(("commands →", "plugins →", "longhand doctor: all")) for line in said),
          f"…and it says what changed and the install's last block, once, not the install again ({said})")
    check("From anywhere: Super+Alt+= the page, Super+Alt+\\ as a window" in said,
          f"…the keys the page keeps now, as they are ({[l for l in said if l.startswith('From anywhere')]})")
    check((home / ".local" / "state" / "longhand" / "update.log").is_file()
          and "longhand doctor: " in (home / ".local" / "state" / "longhand" / "update.log").read_text(),
          "…the install's whole output kept in the state folder's update.log")
    check(bindings.read_text() == adopted, "…the page's keys untouched by an update")
    r = run(longhand, "update")
    check(r.returncode == 0 and "already the newest" in r.stdout and "reloads by itself" not in r.stdout,
          f"update again: already the newest, and nothing said to reload ({r.stdout.strip()[-120:]})")

    # 3. Uninstall: Longhand's things only, the person's left.
    (bindir / "longhand-check").unlink()
    (bindir / "longhand-check").symlink_to(other / "cli" / "longhand-check")   # another checkout's
    r = run(longhand, "uninstall")                  # no terminal: not asked
    check(r.returncode == 0, f"uninstall ends well ({r.stdout[-300:]!r} {r.stderr[-300:]!r})")
    qs = (home / "quickshell-calls").read_text() if (home / "quickshell-calls").exists() else ""
    check(qs.strip().endswith(f"ipc -p {tmp / 'window'} call page quit"), f"…the page's window asked to quit first ({qs.strip()[-120:]!r})")
    check(not any(p.is_symlink() for p in links if p.name != "longhand-check") and (bindir / "mine").is_file()
          and (bindir / "longhand-check").is_symlink(),
          "the links into the checkout gone; the person's own file and another checkout's link left")
    check(not any((plugins / pid).exists() for pid in ("longhand.page", "longhand.pomo", "longhand.deadline")),
          "the plugins' folders gone")
    sh = json.loads((cfg / "omarchy" / "shell.json").read_text())
    check(sh == SHELL_JSON, f"shell.json as it was before the install ({sh})")
    check(len(list((cfg / "omarchy").glob("shell.json.bak-longhand-*"))) >= 1, "…a copy of it kept first")
    check(bindings.read_text() == before and not (cfg / "hypr" / "longhand.lua").exists(),
          "bindings.lua as it was before the page kept the keys, longhand.lua gone")
    icons = home / ".local" / "state" / "longhand" / "icon"
    check(not entry.exists() and not hook.exists() and not list(icons.glob("*.svg")),
          "the launcher entry, its themed icons and the theme-set hook gone")
    check(not (home / ".local" / "share" / "icons" / "hicolor" / "scalable" / "apps" / "longhand.svg").exists(),
          "the launcher's icon link gone")
    check(not any((agents / n).exists() for n in ("longhand.md", "longhand-plan.md", "longhand-judge.md", "longhand-day.md")),
          "the agent's definitions gone")
    check((cfg / "longhand" / "config.json").is_file() and vault.is_dir() and co.is_dir(), "the config, the notes and the code left")
    check("left as they are" in r.stdout and f"your notes: {vault}" in r.stdout and f"the code: {co}" in r.stdout
          and str(cfg / "longhand") in r.stdout, f"…and said to be left ({r.stdout[-300:]!r})")
    check(f"the copies of shell.json kept before each change: {cfg / 'omarchy' / 'shell.json.bak-longhand-*'}" in r.stdout
          and "rm -rf" not in r.stdout, "…the copies of shell.json kept said too; a checkout gets no line to remove it")
    r = run(sys.executable, co / "cli" / "longhand", "uninstall", "--yes")
    check(r.returncode == 0 and "removed" not in r.stdout, f"uninstall again: nothing left to remove ({r.stdout[-200:]!r})")

    # A launcher entry that is not Longhand's is left.
    sys.path.insert(0, str(ROOT / "tools"))
    import upkeep
    mine = tmp / "mine.desktop"
    mine.write_text("[Desktop Entry]\nName=Longhand (mine)\nExec=my-thing\nIcon=mine\n")
    check(not upkeep.launcher_ours(mine, icons), "a launcher entry of the person's own is not taken for Longhand's")
    shutil.rmtree(tmp, ignore_errors=True)


def packaged_modules() -> None:
    """Every module of the Windows and Mac hosts is named in its
    pyproject.toml (menukey, themes and statusbar were not, 2026-12-09):
    an editable install finds them all the same, any other build would
    leave them out."""
    import tomllib
    for host in ("windows", "macos"):
        with open(ROOT / host / "pyproject.toml", "rb") as f:
            named = set(tomllib.load(f)["tool"]["setuptools"]["py-modules"])
        there = {p.stem for p in (ROOT / host).glob("*.py")}
        check(named == there, f"{host}/pyproject.toml names every module there (missing {sorted(there - named)}, "
                              f"not there {sorted(named - there)})")


def own_files_kept() -> None:
    """A command's link in ~/.local/bin (tools/install's `link`, on
    Omarchy): a program of the person's under the same name is left and
    said (it was deleted until 2026-12-09); a link elsewhere, an older
    checkout's, is replaced."""
    install = load_install()
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="install-link-test-"))
    src, other = tmp / "repo" / "cli" / "pomo", tmp / "old" / "cli" / "pomo"
    for path in (src, other):
        path.parent.mkdir(parents=True)
        path.write_text("#!/bin/sh\n")
    bindir = tmp / "bin"
    bindir.mkdir()
    mine = bindir / "pomo"
    mine.write_text("#!/bin/sh\necho mine\n")
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        made = install.link(src, mine)
    check(not made and not mine.is_symlink() and "echo mine" in mine.read_text() and "left as it is" in out.getvalue(),
          f"a program of the person's named like a command is left, and said ({out.getvalue().strip()!r})")
    theirs = bindir / "longhand-check"
    theirs.symlink_to(other)
    with contextlib.redirect_stdout(io.StringIO()):
        made = install.link(src, theirs)
    check(made and theirs.resolve() == src.resolve(), "…a link to another checkout is replaced")
    with contextlib.redirect_stdout(io.StringIO()):
        again = install.link(src, theirs)
    check(not again, "…and linked again, nothing is made")


def config_private() -> None:
    """config.json written by agent/firstrun.py (the first run, Settings'
    model and notes folder) is its owner's alone, its .bak too: it can hold
    a calendar's address with its token (0644 until 2026-12-09)."""
    sys.path.insert(0, str(ROOT / "agent"))
    import firstrun
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="install-config-test-"))
    cfg_path = tmp / "config" / "longhand" / "config.json"
    firstrun.write(cfg_path, str(tmp / "vault"), {}, "none", create=True)
    first = oct(cfg_path.stat().st_mode & 0o777)
    cfg_path.chmod(0o644)                    # one written before
    firstrun.set_key(cfg_path, "fallbackModel", "opencode-go/kimi-k2")
    bak = cfg_path.with_name("config.json.bak")
    modes = (first, oct(cfg_path.stat().st_mode & 0o777), oct(bak.stat().st_mode & 0o777))
    check(modes == ("0o600", "0o600", "0o600"), f"config.json written 0600, and again over a 0644 one, its .bak too ({modes})")


def main() -> int:
    packaged_modules()
    if os.name != "nt":
        own_files_kept()
        config_private()
    if os.name == "nt":
        windows_tools()
    elif sys.platform.startswith("linux"):
        linux_upkeep()
    else:
        print("skip: winget's tools are Windows', and update and uninstall are tested end to end on Linux "
              "(macOS's run in CI, .github/workflows/tests.yml)")
    print(f"\n{failures} failure(s)")
    return failures


if __name__ == "__main__":
    sys.exit(main())
