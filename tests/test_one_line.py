"""install.sh, the one-line install, and `longhand update` on the copy it
makes (2026-11-29; docs/install.md → "the one-line install").

On Linux, end to end in a home of the test's own, with Omarchy's shell
played as tests/test_install.py plays it (LONGHAND_SKIP_SHELL_CHECK, a
shell.json, Hyprland by tests/fake_hyprctl.py, `omarchy` by a stand-in):
two tarballs of the tree as it is now (what is not committed yet too, each
with a file of its own to tell them apart) take the place of GitHub's
releases (LONGHAND_TARBALL), and GitHub's API is a stand-in `curl` on PATH.
Nothing is fetched from the network, nothing outside the test's folder is
read or written, and no shell is restarted.

  - a fresh install: the copy in ~/.local/share/longhand/app with its
    RELEASE, tools/install run from it (the commands linked into it);
  - a second release swapped in: the copy's .venv moved into it, the one
    before kept as app.old, exactly one; again, and still one;
  - `longhand update` on the copy, which runs its install.sh;
  - the newest release there already: said, and the install run again;
  - no release yet, a tarball that does not unpack, one that is not
    Longhand's: said, and the copy there as it was, its .venv too;
  - a git checkout, or a folder of something else, refused.
Each under sh, and under dash when it is here (Ubuntu's sh, a stricter one).

uv, when it is not here (the PySide6 host's way): astral's installer, a
stand-in served by the stand-in `curl`, run with UV_NO_MODIFY_PATH and its
output kept (said only when it fails), no shell's settings written
(2026-11-29).

Then tools/upkeep.update on a release copy, in this process, with the
installer played: what it runs, with what, and what it says; Windows' way
(install.ps1 copied out and started in a window of its own) with the
window played. install.ps1 itself runs only in CI
(.github/workflows/tests.yml).

Run: python3 tests/run_all.py one_line
"""
import io
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


FAKE_OMARCHY = """#!/bin/sh
echo "$@" >> "$HOME/omarchy-calls"
exit 0
"""

# GitHub's API, played: the newest release is $FAKE_LATEST (none: 404).
# Anything else fetched fails, as with no network.
FAKE_CURL = """#!/bin/sh
out=""; write=""; url=""
while [ $# -gt 0 ]; do
  case $1 in
    -o) out=$2; shift ;;
    -w) write=$2; shift ;;
    -H) shift ;;
    -*) ;;
    *) url=$1 ;;
  esac
  shift
done
echo "$url" >> "$FAKE_CURL_LOG"
case $url in
  https://astral.sh/uv/install.sh)
    cat "$FAKE_UV_INSTALLER"
    exit 0 ;;
  https://api.github.com/*)
    if [ -n "${FAKE_LATEST:-}" ]; then
      printf '{\\n  "url": "https://api.github.com/x",\\n  "tag_name": "%s",\\n  "name": "a release"\\n}\\n' "$FAKE_LATEST" > "$out"
      code=200
    else
      printf '{"message": "Not Found"}' > "$out"
      code=404
    fi
    [ -z "$write" ] || printf '%s' "$code"
    exit 0 ;;
esac
echo "curl: (6) Could not resolve host" >&2
exit 6
"""


def tree() -> list[str]:
    listed = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                            capture_output=True, text=True, check=True).stdout.split("\0")
    return [rel for rel in listed if rel and (ROOT / rel).is_file()]


def tarball(path: pathlib.Path, top: str, marker: str, files: list[str], instead: dict | None = None) -> None:
    """A release as GitHub serves one: one folder at the top, the tree in it
    (`instead`: files whose text is other than the repo's)."""
    instead = instead or {}
    with tarfile.open(path, "w:gz") as tar:
        for rel in files:
            if rel not in instead:
                tar.add(ROOT / rel, arcname=f"{top}/{rel}", recursive=False)
        for name, text in [*instead.items(), (marker, marker)]:
            data = text.encode()
            info = tarfile.TarInfo(f"{top}/{name}")
            info.size, info.mode = len(data), 0o755
            tar.addfile(info, io.BytesIO(data))


def one_shell(shell: str, tmp: pathlib.Path, a: pathlib.Path, b: pathlib.Path) -> None:
    sys.path.insert(0, str(ROOT / "tests"))
    import fakes

    home = tmp / "home"
    cfg = home / ".config"
    data = home / ".local" / "share"
    env = dict(os.environ, **fakes.machine(tmp, cfg))
    env.update(HOME=str(home), XDG_CONFIG_HOME=str(cfg), XDG_DATA_HOME=str(data),
               XDG_STATE_HOME=str(home / ".local" / "state"), LONGHAND_SKIP_SHELL_CHECK="1",
               FAKE_CURL_LOG=str(tmp / "curl-calls"), LANG="C.UTF-8")
    for name in ("LONGHAND_CONFIG", "LONGHAND_HOME", "LONGHAND_VERSION", "LONGHAND_TARBALL", "LONGHAND_QT_HOST",
                 "XDG_BIN_HOME"):
        env.pop(name, None)
    for name, text in (("omarchy", FAKE_OMARCHY), ("curl", FAKE_CURL)):
        (tmp / "fakebin" / name).write_text(text)
        (tmp / "fakebin" / name).chmod(0o755)
    (cfg / "omarchy").mkdir(parents=True)
    (cfg / "omarchy" / "shell.json").write_text(json.dumps({"plugins": [], "bar": {"layout": {}}}))
    bindir = home / ".local" / "bin"
    app = data / "longhand" / "app"
    old = data / "longhand" / "app.old"

    def run(*cmd, **extra):
        e = dict(env)
        for k, v in extra.items():
            if v is None:
                e.pop(k, None)
            else:
                e[k] = str(v)
        return subprocess.run([str(c) for c in cmd], capture_output=True, text=True, env=e,
                              stdin=subprocess.DEVNULL, timeout=300, cwd=tmp)

    def install(**extra):
        return run(shell, ROOT / "install.sh", **extra)

    def release() -> str:
        try:
            return (app / "RELEASE").read_text()
        except OSError:
            return ""

    def said(r) -> str:
        return (r.stdout + r.stderr).strip()[-400:]

    def beside() -> list[str]:
        return sorted(p.name for p in (data / "longhand").iterdir())

    # 1. A fresh install, from a release (the tarball in its place).
    r = install(LONGHAND_TARBALL=a, LONGHAND_VERSION="v9.9.9")
    check(r.returncode == 0, f"[{shell}] a fresh install ends well (exit {r.returncode}; {said(r)!r})")
    check("installing Longhand v9.9.9 into ~/.local/share/longhand/app" in r.stdout and "longhand doctor: all " in r.stdout
          and r.stdout.rstrip().splitlines()[-4] == "Longhand v9.9.9 is installed.",
          f"[{shell}] …it says what it installs where (from ~), then tools/install's own, ending on the release installed")
    check((app / "MARKER-A").is_file() and (app / "tools" / "install").is_file(),
          f"[{shell}] the release is in ~/.local/share/longhand/app")
    check(release() == f"tag=v9.9.9\nsource={a}\n", f"[{shell}] …with its RELEASE: the tag and where it came from ({release()!r})")
    links = [bindir / n for n in ("pomo", "longhand-agent", "longhand-check", "longhand-read", "longhand-doctor", "longhand")]
    check(all(p.is_symlink() and os.path.realpath(p).startswith(str(app) + os.sep) for p in links),
          f"[{shell}] tools/install ran from the copy: the commands linked into it")
    check(beside() == ["app"], f"[{shell}] nothing else beside it: no temporary folder left ({beside()})")

    # 2. Another release: swapped in, the copy's Python moved into it.
    (app / ".venv" / "bin").mkdir(parents=True)
    (app / ".venv" / "kept").write_text("Qt, fetched once\n")
    r = install(LONGHAND_TARBALL=b)
    check(r.returncode == 0, f"[{shell}] a second release installs (exit {r.returncode}; {said(r)!r})")
    check((app / "MARKER-B").is_file() and not (app / "MARKER-A").exists(), f"[{shell}] …it is the copy in app now")
    check(release().startswith("tag=longhand-9.9.10\n"), f"[{shell}] …named by its folder when no tag is given ({release()!r})")
    check((app / ".venv" / "kept").is_file() and not (old / ".venv").exists(),
          f"[{shell}] …the copy's .venv moved into it, not left in the old one")
    check((old / "MARKER-A").is_file() and beside() == ["app", "app.old"],
          f"[{shell}] …the copy before kept as app.old, and nothing else ({beside()})")
    check("in place of v9.9.9" in r.stdout, f"[{shell}] …and it says which release it replaced")
    check(all(os.path.realpath(p).startswith(str(app) + os.sep) for p in links),
          f"[{shell}] …the commands point into the new copy")

    r = install(LONGHAND_TARBALL=a, LONGHAND_VERSION="v9.9.9")
    check(r.returncode == 0 and (app / "MARKER-A").is_file() and (old / "MARKER-B").is_file()
          and beside() == ["app", "app.old"] and (app / ".venv" / "kept").is_file(),
          f"[{shell}] a third: one app.old still, the one before it gone, .venv kept ({beside()}; {said(r)!r})")

    # 3. `longhand update` on the copy: its own install.sh, here.
    r = run(bindir / "longhand", "update", LONGHAND_TARBALL=b, LONGHAND_VERSION="v9.9.11")
    check(r.returncode == 0 and "Longhand updated: v9.9.9 → v9.9.11" in r.stdout and (app / "MARKER-B").is_file(),
          f"[{shell}] `longhand update` on a release copy moves to the release, and says old → new ({said(r)!r})")
    check("reloads by itself" in r.stdout and (app / ".venv" / "kept").is_file(),
          f"[{shell}] …the page reloads by itself on Omarchy, and the .venv is kept")
    check(r.stdout.count("v9.9.11") == 2 and "Longhand v9.9.11 is installed." in r.stdout and "installing Longhand" not in r.stdout
          and "already" not in r.stdout and len(r.stdout.strip().splitlines()) <= 8,
          f"[{shell}] …and says only that and the install's last block, not the install again ({r.stdout.strip()!r})")

    # 4. The newest release there already: said, and the install again.
    (tmp / "curl-calls").unlink(missing_ok=True)
    r = install(FAKE_LATEST="v9.9.11")
    calls = (tmp / "curl-calls").read_text().split() if (tmp / "curl-calls").exists() else []
    check(r.returncode == 0 and "v9.9.11 is in" in r.stdout and "already" in r.stdout
          and "longhand doctor: " in r.stdout,
          f"[{shell}] the newest release there already: said, and the install ran again ({said(r)!r})")
    check(calls == ["https://api.github.com/repos/pedrosekine/longhand/releases/latest"] and (old / "MARKER-A").is_file(),
          f"[{shell}] …GitHub asked which is newest, nothing downloaded, nothing swapped ({calls})")

    # 5. What fails leaves the copy as it was.
    def as_it_was(what):
        check((app / "MARKER-B").is_file() and (app / ".venv" / "kept").is_file() and release().startswith("tag=v9.9.11")
              and (old / "MARKER-A").is_file() and beside() == ["app", "app.old"],
              f"[{shell}] …{what}: the copy there as it was, .venv and app.old too ({beside()})")

    r = install(FAKE_LATEST="")
    check(r.returncode != 0 and "no release yet" in r.stderr and "from-a-copy-of-the-repo" in r.stderr,
          f"[{shell}] no release yet: said plainly, pointing at the clone ({said(r)!r})")
    as_it_was("no release")
    r = install(FAKE_LATEST="v9.9.12")
    check(r.returncode != 0 and "could not fetch" in r.stderr and "archive/refs/tags/v9.9.12.tar.gz" in r.stderr,
          f"[{shell}] a release that cannot be fetched: said ({said(r)!r})")
    as_it_was("not fetched")
    broken = tmp / "broken.tar.gz"
    broken.write_bytes(b"not a tarball at all")
    r = install(LONGHAND_TARBALL=broken)
    check(r.returncode != 0 and "did not unpack" in r.stderr, f"[{shell}] a tarball that does not unpack: said ({said(r)!r})")
    as_it_was("not unpacked")
    other = tmp / "other.tar.gz"
    with tarfile.open(other, "w:gz") as tar:
        info = tarfile.TarInfo("something-else/README")
        tar.addfile(info, io.BytesIO(b""))
    r = install(LONGHAND_TARBALL=other)
    check(r.returncode != 0 and "not a release of Longhand" in r.stderr, f"[{shell}] a tarball of something else: said ({said(r)!r})")
    as_it_was("not Longhand's")
    # A release whose install fails once swapped in: the copy before put
    # back, and its install run again (until 2026-12-09 the new one stayed,
    # half installed, the one before left in app.old).
    bad = tmp / "bad.tar.gz"
    tarball(bad, "longhand-9.9.13", "MARKER-C", tree(),
            {"tools/install": "import sys\nprint('the install broke')\nsys.exit(5)\n"})
    r = install(LONGHAND_TARBALL=bad, LONGHAND_VERSION="v9.9.13")
    check(r.returncode == 5 and "the install broke" in r.stdout
          and "v9.9.11 is back in ~/.local/share/longhand/app, as it was" in r.stdout
          and "Longhand v9.9.11 is installed." in r.stdout and not (app / "MARKER-C").exists(),
          f"[{shell}] a release whose install fails: the copy before back in its place, its install run again ({said(r)!r})")
    as_it_was("its install failed")
    check(all(os.path.realpath(p).startswith(str(app) + os.sep) for p in links),
          f"[{shell}] …the commands still point into it")
    # …and when putting it back stops halfway (app.old will not move back):
    # the failed copy stays in app with its Python, not left without one.
    real_mv = shutil.which("mv", path=env["PATH"])
    (tmp / "fakebin" / "mv").write_text(
        '#!/bin/sh\ncase "$1|$2" in *app.old\\|*/app) echo "mv: refused" >&2; exit 1 ;; esac\n'
        f'exec {real_mv} "$@"\n')
    (tmp / "fakebin" / "mv").chmod(0o755)
    r = install(LONGHAND_TARBALL=bad, LONGHAND_VERSION="v9.9.13")
    (tmp / "fakebin" / "mv").unlink()
    check(r.returncode == 5 and "The copy before (v9.9.11) is in" in r.stdout and (app / "MARKER-C").is_file()
          and (app / ".venv" / "kept").is_file() and not (old / ".venv").exists() and (old / "MARKER-B").is_file(),
          f"[{shell}] …a put back that stops halfway: the copy in app keeps its Python, the one before in app.old "
          f"({said(r)!r})")

    # 6. Refused: a git checkout (`longhand update` is its way), a folder of something else.
    checkout = tmp / "checkout"
    (checkout / ".git").mkdir(parents=True)
    (checkout / "mine").write_text("x")
    r = install(LONGHAND_HOME=checkout, LONGHAND_TARBALL=a)
    check(r.returncode != 0 and "git checkout" in r.stderr and "longhand update" in r.stderr
          and sorted(p.name for p in checkout.iterdir()) == [".git", "mine"],
          f"[{shell}] a git checkout: refused, saying `longhand update`, nothing touched ({said(r)!r})")
    elsewhere = tmp / "elsewhere"
    elsewhere.mkdir()
    (elsewhere / "notes.md").write_text("mine\n")
    r = install(LONGHAND_HOME=elsewhere, LONGHAND_TARBALL=a)
    check(r.returncode != 0 and "not a copy of Longhand" in r.stderr and [p.name for p in elsewhere.iterdir()] == ["notes.md"],
          f"[{shell}] a folder of something else: refused, nothing touched ({said(r)!r})")
    empty = tmp / "spare" / "app"
    empty.mkdir(parents=True)
    r = install(LONGHAND_HOME=empty, LONGHAND_TARBALL=a)
    check(r.returncode == 0 and (empty / "RELEASE").is_file() and sorted(p.name for p in empty.parent.iterdir()) == ["app"],
          f"[{shell}] an empty folder is taken, and no empty app.old made of it ({said(r)!r})")


# astral's uv installer, played: what it was run with, its own chatter (the
# real one's PATH advice and "shadowed" WARN), then a uv that brings no
# Python, so install.sh stops right after (nothing else is fetched).
FAKE_UV_INSTALLER = """#!/bin/sh
env | grep '^UV_' | sort > "$FAKE_UV_SEEN"
echo "downloading uv 0.0.0"
echo "everything's installed!"
echo "To add $HOME/.local/bin to your PATH, either restart your shell or run:"
echo "WARN: The following commands are shadowed by other commands in your PATH: uv" >&2
if [ -n "${FAKE_UV_FAIL:-}" ]; then echo "ERROR: the download failed" >&2; exit 1; fi
mkdir -p "$UV_INSTALL_DIR"
printf '#!/bin/sh\\nexit 0\\n' > "$UV_INSTALL_DIR/uv"
chmod +x "$UV_INSTALL_DIR/uv"
"""
# What install.sh needs on PATH before the Python, and nothing more: no uv.
SYSTEM = ("sh", "tar", "gzip", "mkdir", "mv", "rm", "rmdir", "cat", "sed", "head", "dirname", "basename", "uname",
          "ls", "cp", "env", "grep", "sort", "chmod")


def uv_installer(tmp: pathlib.Path, a: pathlib.Path) -> None:
    """uv from astral's installer when it is not here (the PySide6 host's
    way): run with UV_NO_MODIFY_PATH, into ~/.local/bin, what it says kept
    and shown only when it fails; no shell's settings written."""
    home = tmp / "home"
    home.mkdir(parents=True)
    bindir = tmp / "bin"
    bindir.mkdir()
    for name in SYSTEM:
        found = shutil.which(name)
        if found:
            (bindir / name).symlink_to(found)
    (bindir / "curl").write_text(FAKE_CURL)
    (bindir / "curl").chmod(0o755)
    (tmp / "uv-installer.sh").write_text(FAKE_UV_INSTALLER)
    seen = tmp / "uv-env"
    env = {"HOME": str(home), "PATH": str(bindir), "LANG": "C.UTF-8", "LONGHAND_QT_HOST": "1", "LONGHAND_TARBALL": str(a),
           "FAKE_CURL_LOG": str(tmp / "curl-calls"), "FAKE_UV_INSTALLER": str(tmp / "uv-installer.sh"),
           "FAKE_UV_SEEN": str(seen)}

    def install(**extra):
        return subprocess.run(["sh", str(ROOT / "install.sh")], capture_output=True, text=True, env=dict(env, **extra),
                              stdin=subprocess.DEVNULL, timeout=120, cwd=tmp)

    r = install(FAKE_UV_FAIL="1")
    said = r.stdout + r.stderr
    check(r.returncode != 0 and "ERROR: the download failed" in said and "uv was not installed" in said,
          f"uv's installer failing: what it said is shown, and the install stops ({said.strip()[-300:]!r})")
    r = install()
    said = r.stdout + r.stderr
    got = dict(line.split("=", 1) for line in seen.read_text().splitlines()) if seen.exists() else {}
    check(got.get("UV_NO_MODIFY_PATH") == "1" and got.get("UV_INSTALL_DIR") == str(home / ".local" / "bin")
          and got.get("UV_PRINT_QUIET") == "1",
          f"astral's installer run with UV_NO_MODIFY_PATH, quiet, into ~/.local/bin ({got})")
    check("uv installed in ~/.local/bin, for Longhand; your shell's settings left as they are" in r.stdout
          and "everything's installed" not in said and "shadowed" not in said and "To add" not in said,
          f"…said in one line of Longhand's own, its own lines kept out ({r.stdout.strip()!r})")
    check((home / ".local" / "bin" / "uv").is_file() and "uv's Python 3.13 is not there" in said,
          f"…uv found where it put it, and used next ({said.strip()[-200:]!r})")
    check(not any((home / f).exists() for f in (".profile", ".zshrc", ".bashrc", ".bash_profile", ".zshenv",
                                                 ".config/fish")),
          f"…and no shell's settings written ({sorted(p.name for p in home.iterdir())})")


def upkeep_release() -> None:
    """tools/upkeep.update on a release copy, the installer played."""
    sys.path.insert(0, str(ROOT / "tools"))
    import upkeep

    tmp = pathlib.Path(tempfile.mkdtemp(prefix="one-line-upkeep-"))
    copy = tmp / "app"
    copy.mkdir()
    (copy / "RELEASE").write_text("tag=v1.0.0\nsource=https://example.invalid/v1.0.0.tar.gz\n")
    # install.sh, played: what it was run with, and the next release in place.
    (copy / "install.sh").write_text('printf "%s\\n" "$LONGHAND_HOME" "$LONGHAND_UPDATE" "$@" > "$LONGHAND_HOME.ran"\n'
                                     'printf "tag=%s\\n" "${NEXT_TAG:-v1.0.0}" > "$LONGHAND_HOME/RELEASE"\n'
                                     'exit "${INSTALL_EXIT:-0}"\n')
    (copy / "install.ps1").write_text("# played\n")
    saved = {k: getattr(upkeep, k) for k in ("ROOT", "hosted", "quit_running", "kept_choices", "WINDOWS", "start_window",
                                             "hold_lock", "handed_off")}
    saved_env = {k: os.environ.get(k) for k in ("NEXT_TAG", "INSTALL_EXIT", "XDG_STATE_HOME")}
    try:
        os.environ["XDG_STATE_HOME"] = str(tmp / "state")     # update.log and the lock, never the home folder's
        upkeep.ROOT = copy
        upkeep.hosted = lambda: False
        upkeep.kept_choices = lambda: []
        check(upkeep.release_copy() and upkeep.release_tag() == "v1.0.0", "a RELEASE file and no .git: a release copy")

        def update():
            out = io.StringIO()
            code = upkeep.update(out=out)
            ran = (tmp / "app.ran").read_text().splitlines() if (tmp / "app.ran").exists() else []
            (tmp / "app.ran").unlink(missing_ok=True)
            return code, out.getvalue(), ran

        os.environ["NEXT_TAG"] = "v1.1.0"
        code, said, ran = update()
        check(code == 0 and ran == [str(copy), "1", "--no-open"],
              f"update runs the copy's install.sh, LONGHAND_HOME the copy, nothing asked, the page left closed ({ran})")
        check("Longhand updated: v1.0.0 → v1.1.0" in said and "reloads by itself" in said,
              f"…and says the releases, old → new ({said.strip()!r})")
        code, said, ran = update()
        check(code == 0 and ran and said.strip() == "Longhand is already the newest (v1.1.0)",
              f"the same release again: already the newest, said once ({said.strip()!r})")
        os.environ["INSTALL_EXIT"] = "3"
        code, said, ran = update()
        check(code == 3 and "as it was (v1.1.0)" in said and "did not end well" in said and "update.log" in said,
              f"an install that fails: its code, and the copy said to be as it was ({said.strip()!r})")
        # The new release left in place (install.sh could not put the one
        # before back): never "updated" (2026-12-09).
        os.environ["NEXT_TAG"] = "v1.2.0"
        code, said, ran = update()
        check(code == 3 and "Longhand updated" not in said and "v1.2.0 is in place, but its install did not end well" in said
              and "v1.1.0" in said, f"…the new one in place, its install failed: said so, not \"updated\" ({said.strip()!r})")
        os.environ.pop("INSTALL_EXIT")
        os.environ["NEXT_TAG"] = "v1.1.0"
        (copy / "RELEASE").write_text("tag=v1.1.0\n")

        # Windows: the running Longhand quit, install.ps1 copied out of the
        # copy and started in a window of its own; nothing waited for.
        started = []
        upkeep.WINDOWS = True
        upkeep.hosted = lambda: True
        upkeep.quit_running = lambda: True
        upkeep.kept_choices = lambda: ["--no-autostart"]
        upkeep.start_window = lambda argv, env, cwd, log=None: started.append((argv, env, cwd, log)) or 4242
        code, said, ran = update()
        argv, env, cwd, log = started[0] if started else ([], {}, None, None)
        script = pathlib.Path(argv[argv.index("-File") + 1]) if "-File" in argv else pathlib.Path()
        check(code == 0 and not ran and len(started) == 1, "Windows: install.ps1 started, not install.sh, and not waited for")
        check(script.name == "install.ps1" and script.is_file() and copy not in script.parents,
              f"…a copy of it outside the folder it swaps ({script})")
        check(cwd == script.parent.parent and copy not in pathlib.Path(cwd).parents and cwd != copy,
              f"…started beside that copy's folder (which it takes away), not in the one it moves ({cwd})")
        check(argv[1:5] == ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"] and argv[-2:] == ["--no-open", "--no-autostart"],
              f"…by PowerShell, the person's choices kept ({argv})")
        check(env.get("LONGHAND_HOME") == str(copy) and env.get("LONGHAND_START_AFTER") == "1",
              "…LONGHAND_HOME the copy, and Longhand started again after (it was running)")
        check(env.get("LONGHAND_UPDATE_TEMP") == str(script.parent) and env.get("LONGHAND_PAUSE_AT_END") == "1"
              and log is None and "LONGHAND_RESULT" not in env,
              "…its temporary folder named for it to take away; from a terminal, a window that waits")
        check("PowerShell window" in said, f"…and it says the update goes on there ({said.strip()!r})")
        if script.is_file():
            shutil.rmtree(script.parent, ignore_errors=True)

        # Chosen in the page (ended given): no window, nothing waited for,
        # and how it ended is install.ps1's to say once it has (until
        # 2026-12-09 ok was written here before the install had begun).
        started.clear()
        endings, held = [], []
        upkeep.hold_lock = held.append
        upkeep.handed_off = False
        buf = io.StringIO()
        code = upkeep.update_release(lambda s="": buf.write(s + "\n"), buf, ended=lambda *a: endings.append(a))
        argv, env, cwd, log = started[0] if started else ([], {}, None, None)
        check(code == 0 and not endings, f"…from the page: no result written before install.ps1 has run ({endings})")
        check("-NonInteractive" in argv and "LONGHAND_PAUSE_AT_END" not in env and log is not None
              and str(log).endswith("update.log"), f"…with no window and no key waited for ({argv}, {log})")
        check(env.get("LONGHAND_RESULT", "").endswith("update-result.json") and env.get("LONGHAND_LOCK", "").endswith("update.lock")
              and env.get("LONGHAND_START_PAGE") == "1", "…install.ps1 told where to say how it ended, the lock, and to open the page")
        check(held == [4242] and upkeep.handed_off, f"…the lock handed to install.ps1's process ({held})")
        upkeep.handed_off = False
        script = pathlib.Path(argv[argv.index("-File") + 1]) if "-File" in argv else pathlib.Path()
        if script.is_file():
            shutil.rmtree(script.parent, ignore_errors=True)
        upkeep.WINDOWS = False

        # What uninstall says it leaves: the copy, and the one before,
        # with their sizes and the line that removes them; from a terminal,
        # asked (No unless y).
        (tmp / "app.old").mkdir()
        (copy / ".venv").mkdir()
        (copy / ".venv" / "qt").write_bytes(b"\0" * 2_600_000)
        lines = upkeep.left_behind()
        check(f"  the copy of Longhand in {copy} (3 MB, Qt and its Python in it), and the one before it, "
              f"{tmp / 'app.old'} (under 1 MB)" in lines, f"uninstall leaves the copy of Longhand, said with its size ({lines[-1:]})")
        out = io.StringIO()
        upkeep.say_left_behind(lambda line: print(line, file=out), ask=False)
        check(f"to remove the copy of Longhand too:  rm -rf {copy} {tmp / 'app.old'}" in out.getvalue() and copy.is_dir(),
              f"…and the line that removes them, nothing removed ({out.getvalue().splitlines()[-1:]})")
        import builtins

        class Terminal(io.StringIO):
            def isatty(self):
                return True
        saved_input, saved_stdin = builtins.input, upkeep.sys.stdin
        asked = []
        try:
            upkeep.sys.stdin = Terminal()
            builtins.input = lambda prompt="": asked.append(prompt) or ""
            upkeep.say_left_behind(lambda line: None)
            check(len(asked) == 1 and "[y/N]" in asked[0] and "3 MB" in asked[0] and copy.is_dir(),
                  f"from a terminal: asked, with the size; Enter removes nothing ({asked})")
            spare = tmp / "spare"
            shutil.copytree(copy, spare)
            builtins.input = lambda prompt="": "y"
            upkeep.say_left_behind(lambda line: None)
            check(not copy.exists() and not (tmp / "app.old").exists() and (tmp / "spare").is_dir(),
                  "…y removes the copy and the one before it, and nothing else")
            shutil.copytree(spare, copy)
        finally:
            builtins.input, upkeep.sys.stdin = saved_input, saved_stdin
        (copy / ".git").mkdir()
        check(not upkeep.release_copy() and f"  the code: {copy}" in upkeep.left_behind(),
              "with a .git it is a checkout: updated by git pull, said as the code")
    finally:
        for k, v in saved.items():
            setattr(upkeep, k, v)
        for k, v in saved_env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        shutil.rmtree(tmp, ignore_errors=True)


def main() -> int:
    if not sys.platform.startswith("linux"):
        print("skip: install.sh runs end to end on Linux here; macOS's and Windows' one-line installs run in CI "
              "(.github/workflows/tests.yml)")
        return 0
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="one-line-test-"))
    try:
        files = tree()
        a, b = tmp / "a.tar.gz", tmp / "b.tar.gz"
        tarball(a, "longhand-9.9.9", "MARKER-A", files)
        tarball(b, "longhand-9.9.10", "MARKER-B", files)
        shells = ["sh"] + (["dash"] if shutil.which("dash") else [])
        if len(shells) == 1:
            print("(no dash here: install.sh under sh only)")
        for shell in shells:
            folder = tmp / shell
            folder.mkdir()
            one_shell(shell, folder, a, b)
        uv_installer(tmp / "uv", a)
        upkeep_release()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print(f"\n{failures} failure(s)")
    return failures


if __name__ == "__main__":
    sys.exit(main())
