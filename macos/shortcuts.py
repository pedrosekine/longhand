"""Longhand in ~/Applications, started at login (LaunchAgent), and on PATH.

On Omarchy `tools/install` writes a desktop entry and the shell starts the
plugins. On macOS `longhand install` sets up the user-level equivalents
(nothing system-wide, no sudo):

- `~/Applications/Longhand.app`: a native macOS app bundle (Spotlight,
  Launchpad, Dock, Cmd+Tab) whose icon is generated from `launcher/longhand.svg`
  (the canonical A2 seal on its tile, docs/brand/README.md) as a multi-size
  `.icns`.
- `~/Library/LaunchAgents/org.longhand.agent.plist`: starts `longhand --tray`
  at login so global hotkeys and the menu bar are ready (`--no-autostart`
  skips or removes it).
- `~/.local/bin`: symlinks to the six CLI commands (`pomo`, `longhand-agent`,
  `longhand-check`, `longhand-read`, `longhand-doctor`, `longhand`) in
  Longhand's venv (`--no-path` skips or removes them).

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
    try:
        r = subprocess.run([shell, "-l", "-i", "-c", 'printf "\n__LONGHAND_PATH__%s\n" "$PATH"'],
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


def write_app_bundle() -> Path:
    """Create or update `~/Applications/Longhand.app`."""
    bundle = app_path()
    macos_dir = bundle / "Contents" / "MacOS"
    res_dir = bundle / "Contents" / "Resources"
    macos_dir.mkdir(parents=True, exist_ok=True)
    res_dir.mkdir(parents=True, exist_ok=True)

    write_icns(REPO / "launcher" / "longhand.svg", res_dir / "longhand.icns")

    info = {
        "CFBundleName": APP_NAME,
        "CFBundleDisplayName": APP_NAME,
        "CFBundleIdentifier": BUNDLE_ID,
        "CFBundleVersion": "0.1.0",
        "CFBundleShortVersionString": "0.1.0",
        "CFBundlePackageType": "APPL",
        "CFBundleExecutable": APP_NAME,
        "CFBundleIconFile": "longhand.icns",
        "NSHighResolutionCapable": True,
        "LSMinimumSystemVersion": "13.0",
    }
    plist_path = bundle / "Contents" / "Info.plist"
    tmp_plist = plist_path.with_name("Info.plist.tmp")
    tmp_plist.write_bytes(plistlib.dumps(info))
    os.replace(tmp_plist, plist_path)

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
    return bundle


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
    data = {
        "Label": AGENT_LABEL,
        "ProgramArguments": [*launcher_argv(), "--tray"],
        "RunAtLoad": True,
        "KeepAlive": False,
        "EnvironmentVariables": {
            "PATH": _default_path_env(),
            "PYTHONUTF8": "1",
        },
    }
    tmp = plist.with_name(plist.name + ".tmp")
    tmp.write_bytes(plistlib.dumps(data))
    os.replace(tmp, plist)
    if _is_real_launch_agents():
        subprocess.run(["launchctl", "bootout", f"gui/{uid}", str(plist)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["launchctl", "bootstrap", f"gui/{uid}", str(plist)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def autostart() -> str:
    """What the LaunchAgent runs at login; "" when absent."""
    plist = launch_agent_path()
    if not plist.is_file():
        return ""
    try:
        data = plistlib.loads(plist.read_bytes())
        argv = data.get("ProgramArguments") or []
        return " ".join(str(x) for x in argv)
    except (OSError, ValueError):
        return ""


def place_commands(say) -> bool:
    """Symlink the six commands from Longhand's venv into ~/.local/bin."""
    scripts = Path(sys.executable).parent
    folder = bin_dir()
    unmade = [name for name in COMMANDS if not (scripts / name).is_file()]
    if unmade:
        say(f"longhand: no {', '.join(unmade)} in {scripts}: `pip install -e macos` (from the repo) makes "
            f"{'it' if len(unmade) == 1 else 'them'}, then `longhand install` again")
    if len(unmade) == len(COMMANDS):
        return True
    folder.mkdir(parents=True, exist_ok=True)
    placed = []
    for name in COMMANDS:
        if name in unmade:
            continue
        src, dst = scripts / name, folder / name
        if dst.is_symlink() and dst.resolve() == src.resolve():
            placed.append(name)
            continue
        if dst.is_symlink() or dst.exists():
            dst.unlink()
        dst.symlink_to(src)
        placed.append(name)
    if placed:
        say(f"commands → {folder} ({', '.join(placed)})")
    path_entries = [os.path.normpath(os.path.expanduser(p)) for p in os.environ.get("PATH", "").split(":") if p]
    if os.path.normpath(str(folder)) not in path_entries:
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


def install(with_autostart: bool = True, out=None, with_path: bool = True) -> int:
    say = lambda line: print(line, file=out or sys.stdout, flush=True)
    if sys.platform != "darwin" and not os.environ.get("LONGHAND_APPS_DIR"):
        say("longhand install (macos) is for macOS")
        return 2
    if with_path:
        place_commands(say)
    else:
        remove_commands(say)
        say(f"commands → not linked (--no-path): they are in {Path(sys.executable).parent}")
    bundle = write_app_bundle()
    say(f"Applications → {bundle}")
    set_autostart(with_autostart)
    say(f"at login → {launch_agent_path()}" if with_autostart else "at login → not started (--no-autostart)")
    return 0


def uninstall(out=None) -> int:
    say = lambda line: print(line, file=out or sys.stdout, flush=True)
    if sys.platform != "darwin" and not os.environ.get("LONGHAND_APPS_DIR"):
        say("longhand uninstall (macos) is for macOS")
        return 2
    bundle = app_path()
    if bundle.exists():
        shutil.rmtree(bundle)
        say(f"removed {bundle}")
    if autostart():
        set_autostart(False)
        say(f"removed {launch_agent_path()}")
    remove_commands(say)
    return 0
