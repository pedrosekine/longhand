"""Longhand in ~/Applications, started at login (LaunchAgent), and on PATH.

On Omarchy `tools/install` writes a desktop entry and the shell starts the
plugins. On macOS `longhand install` sets up the user-level equivalents
(nothing system-wide, no sudo):

- `~/Applications/Longhand.app`: a native macOS app bundle (Spotlight,
  Launchpad, Dock, Cmd+Tab) whose icon is generated from `launcher/longhand.svg`
  (the canonical A2 seal on its tile, docs/brand/README.md) as a multi-size
  `.icns`. Its executable is its own copy of the venv's Python (2026-11-29,
  `own_python`), so the process *is* Longhand.app: its name and icon in the
  Dock and Activity Monitor, a notification centre of its own
  (usernotify.py), the person's answer to whether it may notify kept under
  its name. It reads the venv's packages and the
  repo's code where they are: a pull is still the update.
- `~/Library/LaunchAgents/org.longhand.agent.plist`: starts `longhand --tray`
  at login so global hotkeys and the menu bar are ready (`--no-autostart`
  skips or removes it).
- `~/.local/bin`: symlinks to the six CLI commands (`pomo`, `longhand-agent`,
  `longhand-check`, `longhand-read`, `longhand-doctor`, `longhand`) in
  Longhand's venv (`--no-path` skips or removes them).

`longhand uninstall` quits the Longhand running and takes the three away,
with the agent's definitions in opencode's folder, and says what it leaves
(the notes, the config, the state folder, Longhand's Python, the code), as
Windows and Omarchy do (tools/upkeep.py, 2026-11-29). `longhand update` is
a `git pull` and the install again (upkeep.update).

Paths can be redirected for tests: LONGHAND_APPS_DIR, LONGHAND_LAUNCH_AGENTS,
LONGHAND_BIN.
"""
from __future__ import annotations

import functools
import os
import plistlib
import shlex
import shutil
import struct
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
APP_NAME = "Longhand"
BUNDLE_ID = "org.longhand.app"
AGENT_LABEL = "org.longhand.agent"
COMMANDS = ("pomo", "longhand-agent", "longhand-check", "longhand-read", "longhand-doctor", "longhand")

# Modern PNG-in-ICNS icon types supported by macOS 10.7+.
ICNS_SIZES = (
    (b"icp4", 16),
    (b"icp5", 32),
    (b"icp6", 64),
    (b"ic07", 128),
    (b"ic08", 256),
    (b"ic09", 512),
    (b"ic10", 1024),
)


def apps_dir() -> Path:
    return Path(os.environ.get("LONGHAND_APPS_DIR") or Path.home() / "Applications")


def app_path() -> Path:
    return apps_dir() / f"{APP_NAME}.app"


def launch_agents_dir() -> Path:
    return Path(os.environ.get("LONGHAND_LAUNCH_AGENTS") or Path.home() / "Library" / "LaunchAgents")


def launch_agent_path() -> Path:
    return launch_agents_dir() / f"{AGENT_LABEL}.plist"


def bin_dir() -> Path:
    return Path(os.environ.get("LONGHAND_BIN") or Path.home() / ".local" / "bin")


def login_path() -> list[str]:
    """The PATH a Terminal window has: the person's login shell asked once,
    at install. Started from the Dock or at login, Longhand gets launchd's
    bare PATH, which has none of what a shell's startup adds: nvm's, fnm's,
    volta's, mise's or asdf's node, bun, pnpm, npm's global prefix — where
    claude, codex and opencode are often installed (2026-11-29). Empty when
    the shell cannot be asked, or in tests (LONGHAND_LOGIN_PATH stands in)."""
    given = os.environ.get("LONGHAND_LOGIN_PATH")
    if given is not None:
        return [p for p in given.split(":") if p]
    if sys.platform != "darwin":
        return []
    return list(_shell_path())


@functools.lru_cache(maxsize=1)
def _shell_path() -> tuple[str, ...]:
    shell = os.environ.get("SHELL") or "/bin/zsh"
    # The PATH as the environment has it, written by a program of its own
    # (printenv), not by the shell: fish puts "$PATH" in words with spaces
    # between them, not colons. `;` and printf are every shell's.
    line = 'printf "\n__LONGHAND_PATH__"; /usr/bin/printenv PATH'
    try:
        r = subprocess.run([shell, "-l", "-i", "-c", line],
                           capture_output=True, text=True, timeout=10, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        return ()
    for line in r.stdout.splitlines():
        if line.startswith("__LONGHAND_PATH__"):
            return tuple(p for p in line[len("__LONGHAND_PATH__"):].split(":") if p and os.path.isabs(p))
    return ()


def _default_path_env() -> str:
    parts = [
        str(Path(sys.executable).parent),
        str(bin_dir()),
        "/opt/homebrew/bin",
        "/opt/homebrew/sbin",
        "/usr/local/bin",
        "/Library/TeX/texbin",
        *login_path(),
        "/usr/bin",
        "/bin",
        "/usr/sbin",
        "/sbin",
    ]
    seen: set[str] = set()
    return ":".join(p for p in parts if not (p in seen or seen.add(p)))


def launcher_argv() -> list[str]:
    """Command to launch Longhand's host: venv `longhand` if present, else python + host."""
    cmd = Path(sys.executable).with_name("longhand")
    if cmd.is_file():
        return [str(cmd)]
    return [sys.executable, str(REPO / "windows" / "longhand_host.py")]


def write_icns(svg: Path, out: Path) -> Path:
    """Render `launcher/longhand.svg` into a multi-size macOS `.icns` file."""
    from PySide6.QtCore import QBuffer, QByteArray, QIODevice, QRectF
    from PySide6.QtGui import QGuiApplication, QImage, QPainter
    from PySide6.QtSvg import QSvgRenderer

    app = QGuiApplication.instance() or QGuiApplication(sys.argv[:1])  # noqa: F841
    renderer = QSvgRenderer(str(svg))
    if not renderer.isValid():
        raise OSError(f"{svg} is not an SVG Qt can draw")
    chunks = bytearray()
    for tag, size in ICNS_SIZES:
        image = QImage(size, size, QImage.Format.Format_ARGB32)
        image.fill(0)
        painter = QPainter(image)
        painter.setRenderHint(QPainter.RenderHint.Antialiasing)
        painter.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
        renderer.render(painter, QRectF(0, 0, size, size))
        painter.end()
        data = QByteArray()
        buf = QBuffer(data)
        buf.open(QIODevice.OpenModeFlag.WriteOnly)
        image.save(buf, "PNG")
        buf.close()
        png = bytes(data)
        chunks += tag + struct.pack(">I", 8 + len(png)) + png
    blob = b"icns" + struct.pack(">I", 8 + len(chunks)) + bytes(chunks)
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_name(out.name + ".tmp")
    tmp.write_bytes(blob)
    os.replace(tmp, out)
    return out


def icns_sizes(icns: Path) -> list[int]:
    """Return the pixel sizes stored in an `.icns` file (for tests)."""
    data = icns.read_bytes()
    if len(data) < 8 or data[:4] != b"icns":
        return []
    by_tag = dict(ICNS_SIZES)
    sizes: list[int] = []
    pos = 8
    while pos + 8 <= len(data):
        tag = data[pos:pos + 4]
        length = struct.unpack_from(">I", data, pos + 4)[0]
        if length < 8 or pos + length > len(data):
            break
        if tag in by_tag:
            sizes.append(by_tag[tag])
        pos += length
    return sizes


# Longhand.app's executable, when it is its own Python (`own_python`).
#
# macOS gives an app what is its own (a notification centre, the answers
# the person gave it, its name in the Dock) only when the process *is* the
# executable its Info.plist names: usernoted refused Longhand while a
# script there started a Python beside it ("This process is not the
# executable of a bundle", 2026-11-29 on the Air). So the executable is a
# copy of Python itself. Opened from the Dock it is given no arguments, and
# a Python with none reads its program from its input: the environment
# Info.plist gives it (LSEnvironment) points PYTHONPATH at Resources, where
# sitecustomize.py, which Python imports as it starts, makes boot.py that
# input. Arguments come as LONGHAND_ARGS (a Python takes "--tray" as one of
# its own options): from the LaunchAgent and from `longhand` in a terminal
# (longhand_launch.through_app).
SITECUSTOMIZE = """import os
if os.environ.pop("LONGHAND_APP", "") == "1":
    _boot = os.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "boot.py"), os.O_RDONLY)
    os.dup2(_boot, 0)
    os.close(_boot)
"""

# What it runs: the venv's packages, the venv's Python for what Longhand
# starts (its children need the venv, not the app), then Longhand.
BOOT = """import json, os, site, sys
_null = os.open(os.devnull, os.O_RDONLY)
os.dup2(_null, 0)                      # boot.py was the input: not the children's
os.close(_null)
for _k in ("PYTHONHOME", "PYTHONPATH", "PYTHONDONTWRITEBYTECODE"):
    os.environ.pop(_k, None)           # how this Python found itself: not for the venv's
sys.dont_write_bytecode = False
_args = json.loads(os.environ.pop("LONGHAND_ARGS", "") or "[]")
for folder in {sites!r}:
    site.addsitedir(folder)
sys.executable = {venv_python!r}
sys.path.insert(0, {macos!r})
os.environ["LONGHAND_IN_APP"] = "1"
sys.argv = ["longhand", *_args]
import longhand_launch
sys.exit(longhand_launch.host())
"""


def framework_build() -> bool:
    """Whether Longhand's Python is a framework build (python.org's
    installer, Homebrew's python@3.x): one `own_python` cannot copy. uv's
    Pythons are not."""
    if os.environ.get("LONGHAND_FRAMEWORK_PYTHON") is not None:        # tests
        return os.environ["LONGHAND_FRAMEWORK_PYTHON"] == "1"
    import sysconfig
    return bool(sysconfig.get_config_var("PYTHONFRAMEWORK"))


def base_python() -> Path:
    """The interpreter the venv was made from, as a file (not a link)."""
    return Path(os.path.realpath(getattr(sys, "_base_executable", "") or sys.executable))


def python_home() -> str:
    """Where the base interpreter's standard library is (its prefix)."""
    return getattr(sys, "base_prefix", sys.prefix)


def venv_sites() -> list[str]:
    import site
    return [p for p in site.getsitepackages() if os.path.isdir(p)]


def app_environment(contents: Path) -> dict[str, str]:
    """What Longhand.app's Python starts with, however it is started."""
    return {
        "LONGHAND_APP": "1",
        "PYTHONHOME": python_home(),
        "PYTHONPATH": str(contents / "Resources"),
        "PYTHONNOUSERSITE": "1",
        # sitecustomize.py's .pyc would be written into the signed bundle and
        # break its seal: none while starting, boot.py turns it back on.
        "PYTHONDONTWRITEBYTECODE": "1",
        "PYTHONUTF8": "1",
        "PATH": _default_path_env(),
    }


def own_python(contents: Path) -> bool:
    """Contents/MacOS/Longhand: a copy of the base interpreter, with
    sitecustomize.py and boot.py in Resources. Tried before it is used:
    True when, started as the app starts it, it finds Qt. A Python that
    cannot be copied so (a framework build, whose `python3` hands over to
    another program) leaves the app as it was before 2026-11-29: a script
    that starts the venv's Python."""
    src = base_python()
    exe = contents / "MacOS" / APP_NAME
    tmp = exe.with_name(APP_NAME + ".tmp")
    res = contents / "Resources"
    if framework_build():
        # Its python3 starts another program (Python.app inside the
        # framework), which would be the process macOS sees: not the
        # bundle's own executable. Said by `longhand install` and the doctor.
        for leftover in (exe, tmp, res / "boot.py", res / "sitecustomize.py"):
            if leftover.is_file() and leftover.read_bytes()[:2] != b"#!":
                leftover.unlink(missing_ok=True)
        return False
    try:
        shutil.copy2(src, tmp)
        os.replace(tmp, exe)
        sites = venv_sites()
        (res / "sitecustomize.py").write_text(SITECUSTOMIZE, encoding="utf-8")
        # The timer's bell, where a notification finds its sound by name
        # (usernotify.post), at the volume it rings at everywhere else.
        bell = REPO / "sounds" / "done.wav"
        if bell.is_file():
            quieter(bell, res / bell.name, BELL_VOLUME)
        (res / "boot.py").write_text(BOOT.format(sites=sites, venv_python=sys.executable, macos=str(HERE)),
                                     encoding="utf-8")
        for stale in (contents / "pyvenv.cfg", contents / "MacOS" / "longhand-python"):   # an earlier try's
            stale.unlink(missing_ok=True)
        env = {**os.environ, **app_environment(contents)}
        env.pop("LONGHAND_APP")
        probe = "import site\nfor f in %r: site.addsitedir(f)\nimport PySide6.QtCore" % (sites,)
        r = subprocess.run([str(exe), "-c", probe], capture_output=True, text=True, timeout=60, env=env)
        if r.returncode == 0:
            return True
    except (OSError, subprocess.SubprocessError):
        pass
    for leftover in (exe, tmp, res / "boot.py", res / "sitecustomize.py"):
        leftover.unlink(missing_ok=True)
    return False


# What the bell rings at elsewhere: pw-play --volume=0.6 on Omarchy, afplay
# -v 0.6 here (play_sound.py). A notification's sound has no volume of its
# own, it plays at the alert volume: so the copy in the bundle is made
# quieter instead.
BELL_VOLUME = 0.6


def quieter(src: Path, dst: Path, volume: float) -> None:
    """`src`, a 16-bit PCM WAV, written to `dst` at `volume` of its loudness;
    copied as it is when it is anything else."""
    import array
    import wave
    try:
        with wave.open(str(src), "rb") as w:
            params = w.getparams()
            frames = w.readframes(params.nframes)
        if params.sampwidth != 2 or params.comptype != "NONE":
            raise wave.Error("not 16-bit PCM")
        samples = array.array("h", frames)
        if sys.byteorder == "big":
            samples.byteswap()
        for i, v in enumerate(samples):
            samples[i] = int(v * volume)
        if sys.byteorder == "big":
            samples.byteswap()
        tmp = dst.with_name(dst.name + ".tmp")
        with wave.open(str(tmp), "wb") as out:
            out.setparams(params)
            out.writeframes(samples.tobytes())
        os.replace(tmp, dst)
    except (wave.Error, EOFError):
        shutil.copy2(src, dst)


# What macOS takes for "the same app" when it keeps the person's answers
# (Notifications, Files and Folders): an ad-hoc signature's own requirement
# is its code's hash, and Info.plist is in the hash — the login PATH, the
# venv, PYTHONHOME are written there — so a reinstall after any of them
# moved made another app to macOS, and the answers were asked again
# (2026-11-29, measured: a PATH change changed it). Named by its identifier
# instead, it is Longhand however often it is installed.
REQUIREMENT = f'designated => identifier "{BUNDLE_ID}"'


def sign_argv(codesign: str, bundle: Path) -> list[str]:
    return [codesign, "--force", "--sign", "-", "--identifier", BUNDLE_ID, f"-r={REQUIREMENT}", str(bundle)]


def sign(bundle: Path) -> bool:
    """An ad-hoc signature over the bundle, named as the bundle: the name
    macOS knows the process by (usernotificationsd refused one signed under
    the Python's own name), and, as its designated requirement, what keeps
    the person's answers to Longhand with it (REQUIREMENT)."""
    codesign = shutil.which("codesign") or "/usr/bin/codesign"
    if sys.platform != "darwin" or not os.path.isfile(codesign):
        return False
    r = subprocess.run(sign_argv(codesign, bundle), capture_output=True, text=True)
    if r.returncode != 0:
        print(f"longhand: could not sign {bundle.name}: {r.stderr.strip()}", file=sys.stderr)
        return False
    return True


def register(bundle: Path) -> None:
    """LaunchServices reads Info.plist (and its environment) again: a new
    install is what the Dock and usernoted find."""
    lsregister = ("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework"
                  "/Support/lsregister")
    if sys.platform == "darwin" and os.path.isfile(lsregister) and not os.environ.get("LONGHAND_APPS_DIR"):
        subprocess.run([lsregister, "-f", str(bundle)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def app_executable() -> Path:
    return app_path() / "Contents" / "MacOS" / APP_NAME


def app_runs_own_python() -> bool:
    """Whether Longhand.app is its own Python (not a script starting the venv's)."""
    try:
        with open(app_executable(), "rb") as f:
            return f.read(2) != b"#!"
    except OSError:
        return False


def app_python_gone() -> str:
    """What Longhand.app's own Python needs and no longer finds — the
    standard library it was copied from (PYTHONHOME), the venv it was made
    from — after that Python was upgraded or removed; "" when all is there
    (or the app is a script)."""
    try:
        info = plistlib.loads((app_path() / "Contents" / "Info.plist").read_bytes())
    except (OSError, ValueError):
        return ""
    home = (info.get("LSEnvironment") or {}).get("PYTHONHOME")
    if home and not os.path.isdir(home):
        return str(home)
    venv = info.get("LonghandVenv")
    if home and venv and not os.path.isfile(os.path.join(venv, "bin", "python")):
        return str(venv)
    return ""


# The files Longhand opens (Finder's "Open With", a drop on the Dock's icon):
# as a viewer, never claiming to be their default app.
DOCUMENT_TYPES = [
    {"CFBundleTypeName": "PDF document", "CFBundleTypeRole": "Viewer", "LSHandlerRank": "Alternate",
     "LSItemContentTypes": ["com.adobe.pdf"]},
    {"CFBundleTypeName": "Markdown note", "CFBundleTypeRole": "Editor", "LSHandlerRank": "Alternate",
     "LSItemContentTypes": ["net.daringfireball.markdown", "public.markdown"],
     "CFBundleTypeExtensions": ["md", "markdown"]},
]


def version() -> str:
    """Longhand's version, for Info.plist (Finder's Get Info, About): the
    release a one-line install fetched (RELEASE's tag), else this folder's
    pyproject.toml. It was "0.1.0" whatever was installed (2026-11-29)."""
    try:
        for line in (REPO / "RELEASE").read_text(encoding="utf-8").splitlines():
            tag = line[4:].strip().lstrip("v") if line.startswith("tag=") else ""
            if tag[:1].isdigit():
                return tag
    except OSError:
        pass
    try:
        import tomllib
        with open(REPO / "macos" / "pyproject.toml", "rb") as f:
            return str(tomllib.load(f)["project"]["version"])
    except (OSError, KeyError, ValueError):
        return "0.1.0"


def write_app_bundle() -> Path:
    """Create or update `~/Applications/Longhand.app`."""
    bundle = app_path()
    contents = bundle / "Contents"
    macos_dir = contents / "MacOS"
    res_dir = contents / "Resources"
    macos_dir.mkdir(parents=True, exist_ok=True)
    res_dir.mkdir(parents=True, exist_ok=True)

    write_icns(REPO / "launcher" / "longhand.svg", res_dir / "longhand.icns")
    own = own_python(contents)

    info = {
        "CFBundleName": APP_NAME,
        "CFBundleDisplayName": APP_NAME,
        "CFBundleIdentifier": BUNDLE_ID,
        "CFBundleVersion": version(),
        "CFBundleShortVersionString": version(),
        "CFBundlePackageType": "APPL",
        "CFBundleExecutable": APP_NAME,
        "CFBundleIconFile": "longhand.icns",
        "NSHighResolutionCapable": True,
        "LSMinimumSystemVersion": "13.0",
        # No NSAppSleepDisabled: macOS may nap Longhand while no timer
        # session runs; one running keeps it awake (cocoa.stay_awake).
        # The venv this app was made from: `longhand` from that venv goes
        # through the app (longhand_launch.through_app).
        "LonghandVenv": sys.prefix,
        # What macOS says when it asks the person (Files and Folders): the
        # Downloads inbox, where course documents and papers are found
        # (agent/documents.py); Documents, where a vault or a PDF to read
        # is often kept.
        "NSDownloadsFolderUsageDescription":
            "Longhand looks in Downloads for course documents and papers to file into your notes.",
        "NSDocumentsFolderUsageDescription":
            "Longhand opens notes and PDFs you keep in Documents.",
        # A PDF or a Markdown note dropped on the Dock's icon, or opened
        # with "Open With": Longhand opens it in the page (cocoa.on_open_files).
        "CFBundleDocumentTypes": DOCUMENT_TYPES,
    }
    if own:
        info["LSEnvironment"] = app_environment(contents)
    plist_path = contents / "Info.plist"
    tmp_plist = plist_path.with_name("Info.plist.tmp")
    tmp_plist.write_bytes(plistlib.dumps(info))
    os.replace(tmp_plist, plist_path)

    if not own:
        exec_cmd = " ".join(shlex.quote(a) for a in launcher_argv())
        wrapper = (
            "#!/bin/sh\n"
            f'export PATH={shlex.quote(_default_path_env())}":$PATH"\n'
            'export PYTHONUTF8=1\n'
            f'exec {exec_cmd} "$@"\n'
        )
        exe = macos_dir / APP_NAME
        tmp_exe = exe.with_name(APP_NAME + ".tmp")
        tmp_exe.write_text(wrapper, encoding="utf-8")
        tmp_exe.chmod(0o755)
        os.replace(tmp_exe, exe)
    else:
        shutil.rmtree(res_dir / "__pycache__", ignore_errors=True)
        sign(bundle)
    register(bundle)
    return bundle


def logs_dir() -> Path:
    """Where Longhand started at login writes what it says (~/Library/Logs/
    Longhand; beside the LaunchAgents folder a test gives)."""
    return Path(os.environ.get("LONGHAND_LOGS") or launch_agents_dir().parent / "Logs" / "Longhand")


def _is_real_launch_agents() -> bool:
    return not os.environ.get("LONGHAND_LAUNCH_AGENTS") and sys.platform == "darwin"


def set_autostart(on: bool) -> None:
    plist = launch_agent_path()
    uid = os.getuid() if hasattr(os, "getuid") else 0
    if not on:
        if _is_real_launch_agents() and plist.exists():
            subprocess.run(["launchctl", "bootout", f"gui/{uid}", str(plist)],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        plist.unlink(missing_ok=True)
        return
    plist.parent.mkdir(parents=True, exist_ok=True)
    if app_runs_own_python():
        # The app itself: Longhand at login is Longhand.app, as when it is
        # opened from the Dock; `--tray` as LONGHAND_ARGS (see SITECUSTOMIZE).
        argv = [str(app_executable())]
        env = {**app_environment(app_path() / "Contents"), "LONGHAND_ARGS": '["--tray"]'}
    else:
        argv = [*launcher_argv(), "--tray"]
        env = {"PATH": _default_path_env(), "PYTHONUTF8": "1"}
    # What it says reaches a file, not nowhere: a Longhand that fails at
    # login says why there (launchd makes the file, not the folder).
    logs = logs_dir()
    logs.mkdir(parents=True, exist_ok=True)
    data = {
        "Label": AGENT_LABEL,
        "ProgramArguments": argv,
        "RunAtLoad": True,
        "KeepAlive": False,
        "EnvironmentVariables": env,
        "StandardOutPath": str(logs / "longhand.log"),
        "StandardErrorPath": str(logs / "longhand.log"),
        # Whose it is, for System Settings → General → Login Items &
        # Extensions: Longhand, with its icon, not an unnamed item to allow.
        "AssociatedBundleIdentifiers": [BUNDLE_ID],
    }
    tmp = plist.with_name(plist.name + ".tmp")
    tmp.write_bytes(plistlib.dumps(data))
    os.replace(tmp, plist)
    if _is_real_launch_agents():
        subprocess.run(["launchctl", "bootout", f"gui/{uid}", str(plist)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        # The Longhand it stopped is still saving and quitting for a moment
        # (SIGTERM, longhand_host.quit_on_term), and until it is gone launchd
        # refuses the new one ("Bootstrap failed: 5: Input/output error").
        import time
        for _ in range(20):
            r = subprocess.run(["launchctl", "bootstrap", f"gui/{uid}", str(plist)],
                               stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, check=False)
            if r.returncode == 0:
                break
            time.sleep(0.25)
        else:
            print(f"longhand: launchctl did not load {plist.name}: {r.stderr.strip()} — "
                  "it starts at the next login", file=sys.stderr)


def autostart() -> str:
    """What the LaunchAgent runs at login; "" when absent."""
    plist = launch_agent_path()
    if not plist.is_file():
        return ""
    try:
        data = plistlib.loads(plist.read_bytes())
        argv = [str(x) for x in data.get("ProgramArguments") or []]
        given = (data.get("EnvironmentVariables") or {}).get("LONGHAND_ARGS")
        if given:
            import json
            argv += [str(a) for a in json.loads(given)]
        return " ".join(argv)
    except (OSError, ValueError):
        return ""


def place_commands(say, path_note: bool = True) -> bool:
    """Symlink the six commands from Longhand's venv into ~/.local/bin,
    said in one line naming those linked now. `path_note`: say when
    ~/.local/bin is not on the PATH the person's terminal had
    (LONGHAND_PATH_BEFORE, from install.sh; tools/install says it in its
    last block instead)."""
    scripts = Path(sys.executable).parent
    folder = bin_dir()
    unmade = [name for name in COMMANDS if not (scripts / name).is_file()]
    if unmade:
        say(f"longhand: no {', '.join(unmade)} in {scripts}: `pip install -e macos` (from the repo) makes "
            f"{'it' if len(unmade) == 1 else 'them'}, then `longhand install` again")
    if len(unmade) == len(COMMANDS):
        return True
    folder.mkdir(parents=True, exist_ok=True)
    placed, kept = [], []
    for name in COMMANDS:
        if name in unmade:
            continue
        src, dst = scripts / name, folder / name
        if dst.is_symlink() and dst.resolve() == src.resolve():
            continue                            # there already: nothing to say on a second install
        if dst.exists() and not dst.is_symlink():
            kept.append(name)                   # a program of the person's own: never replaced
            continue
        if dst.is_symlink():
            dst.unlink()
        dst.symlink_to(src)
        placed.append(name)
    if placed:
        say(f"commands → {folder} ({', '.join(placed)})")
    if kept:
        say(f"commands: {', '.join(kept)} in {folder} {'is' if len(kept) == 1 else 'are'} not Longhand's (left as {'it is' if len(kept) == 1 else 'they are'})")
    path = os.environ.get("LONGHAND_PATH_BEFORE") or os.environ.get("PATH", "")
    path_entries = [os.path.normpath(os.path.expanduser(p)) for p in path.split(":") if p]
    if path_note and os.path.normpath(str(folder)) not in path_entries:
        say(f'note: add {folder} to PATH in ~/.zshrc:  export PATH="$HOME/.local/bin:$PATH"')
    return True


def remove_commands(say) -> None:
    folder = bin_dir()
    for name in COMMANDS:
        path = folder / name
        if path.is_symlink():
            path.unlink()
            say(f"removed {path}")


def reachable(name: str) -> str:
    """Where a shell finds `name` (PATH or ~/.local/bin); "" when nowhere."""
    found = shutil.which(name)
    if found:
        return found
    candidate = bin_dir() / name
    if candidate.is_file() and os.access(candidate, os.X_OK):
        return str(candidate)
    return ""


def install(with_autostart: bool = True, out=None, with_path: bool = True, path_note: bool = True) -> int:
    say = lambda line: print(line, file=out or sys.stdout, flush=True)
    if sys.platform != "darwin" and not os.environ.get("LONGHAND_APPS_DIR"):
        say("longhand install (macos) is for macOS")
        return 2
    if with_path:
        place_commands(say, path_note=path_note)
    else:
        remove_commands(say)
        say(f"commands → not linked (--no-path): they are in {Path(sys.executable).parent}")
    bundle = write_app_bundle()
    say(f"Applications → {bundle}" + ("" if app_runs_own_python()
        else " (starts the venv's Python: notifications come from Script Editor, the Dock says Python"
             + ("; it is a framework build (Homebrew's or python.org's): make .venv with uv for Longhand's own"
                if framework_build() else "") + ")"))
    set_autostart(with_autostart)
    say(f"at login → {launch_agent_path()}" if with_autostart else "at login → not started (--no-autostart)")
    return 0


def uninstall(out=None, ask: bool = True) -> int:
    say = lambda line: print(line, file=out or sys.stdout, flush=True)
    if sys.platform != "darwin" and not os.environ.get("LONGHAND_APPS_DIR"):
        say("longhand uninstall (macos) is for macOS")
        return 2
    upkeep = _upkeep()
    if upkeep.declined("Longhand.app, its start at login and its commands", say, ask=ask):
        return 1
    # The Longhand running goes first (what is typed is saved as it quits),
    # then what starts it at login, then the app it runs from.
    if quit_running():
        say("quit the Longhand running")
    if autostart():
        set_autostart(False)
        say(f"removed {launch_agent_path()}")
    bundle = app_path()
    if bundle.exists():
        shutil.rmtree(bundle)
        say(f"removed {bundle}")
    remove_commands(say)
    # The agent's definitions, and what is left said, as on Windows and
    # Omarchy (tools/upkeep.py, 2026-11-29).
    upkeep.remove_agent_definitions(say)
    upkeep.say_left_behind(say, ask=ask)            # a release copy: its size, and asked whether to remove it
    return 0


def _upkeep():
    import importlib.util
    spec = importlib.util.spec_from_file_location("longhand_upkeep", REPO / "tools" / "upkeep.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def quit_running(wait: float = 5.0) -> bool:
    """Ask the Longhand running for this config to quit (its socket,
    notify.instance_name), and wait until it is gone; False when none ran."""
    import json
    import socket
    import time
    # macos/notify.py by its path: windows/ has a notify.py too, which may
    # be the one imported by that name (longhand_host.mac_module).
    import importlib.util
    spec = importlib.util.spec_from_file_location("longhand_macos_notify_for_quit", HERE / "notify.py")
    notify = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(notify)
    path = notify.instance_name()
    if not os.path.exists(path):
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.0)
            s.connect(path)
            s.sendall((json.dumps({"do": "quit"}) + "\n").encode("utf-8"))
    except OSError:
        return False
    until = time.monotonic() + wait
    while os.path.exists(path) and time.monotonic() < until:
        time.sleep(0.1)
    return True
