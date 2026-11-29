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
    links = [bindir / n for n in ("pomo", "longhand-agent", "longhand-check", "longhand-read", "longhand-doctor", "longhand")]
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
    r = run(longhand, "update")
    new = run("git", "-C", co, "rev-parse", "--short", "HEAD").stdout.strip()
    check(r.returncode == 0 and old != new and f"{old} → {new} (1 commit)" in r.stdout,
          f"update pulls, and says old → new ({r.stdout.strip()[-200:]!r} {r.stderr.strip()[-200:]!r})")
    check((plugins / "longhand.page" / "Updated.qml").is_file(), "…and the installed page has the change (copied again)")
    calls = (home / "omarchy-calls").read_text() if (home / "omarchy-calls").exists() else ""
    check("reloads by itself" in r.stdout and "--- longhand doctor ---" in r.stdout and "restart" not in calls,
          f"…the page reloads by itself, nothing restarted, and the doctor ran ({calls.strip()!r})")
    check(bindings.read_text() == adopted, "…the page's keys untouched by an update")
    r = run(longhand, "update")
    check(r.returncode == 0 and "was up to date" in r.stdout, f"update again: up to date, the install run again ({r.stdout.strip()[-120:]})")

    # 3. Uninstall: Longhand's things only, the person's left.
    (bindir / "longhand-check").unlink()
    (bindir / "longhand-check").symlink_to(other / "cli" / "longhand-check")   # another checkout's
    r = run(longhand, "uninstall")                  # no terminal: not asked
    check(r.returncode == 0, f"uninstall ends well ({r.stdout[-300:]!r} {r.stderr[-300:]!r})")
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
    r = run(sys.executable, co / "cli" / "longhand", "uninstall", "--yes")
    check(r.returncode == 0 and "removed" not in r.stdout, f"uninstall again: nothing left to remove ({r.stdout[-200:]!r})")

    # A launcher entry that is not Longhand's is left.
    sys.path.insert(0, str(ROOT / "tools"))
    import upkeep
    mine = tmp / "mine.desktop"
    mine.write_text("[Desktop Entry]\nName=Longhand (mine)\nExec=my-thing\nIcon=mine\n")
    check(not upkeep.launcher_ours(mine, icons), "a launcher entry of the person's own is not taken for Longhand's")
    shutil.rmtree(tmp, ignore_errors=True)


def main() -> int:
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
