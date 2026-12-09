#!/usr/bin/env python3
"""Cross-platform filesystem and tool helpers for plugin-page/.

Replaces the POSIX-only `find`, `file`, and `sh -c` calls that Page.qml,
FilesPane.qml, and Service.qml used to make — so the page works identically
on Linux, Windows (without Git Bash's usr/bin tools), and macOS.

Subcommands:
    list <dir>                              single-level entries as "<type>\\t<name>"
    walk <root> [root2 ...]                 recursive .md / .pdf paths (POSIX slashes)
    index <vault>                           vault notes & images, skipping dot-entries
    sizes <file1> [file2 ...]               one line per file: "<w>x<h>" or empty
    append <path> <text>                    append text + "\\n" to path (creating dirs)
    attach <vault> <note> <picture|--clipboard> [stamp]
                                            a picture kept for the note: "ok\\t<link path>"
    which <cmd1> [cmd2 ...]                 missing commands joined with " and "
    preflight <vault> <runner> <read> [customRunner] [customRead]
"""
from __future__ import annotations

import os
import re
import shutil
import struct
import sys
from pathlib import Path

WALK_EXTS = (".md", ".pdf")
INDEX_EXTS = (".md", ".pdf", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp", ".svg", ".avif")
SVG_TAG = re.compile(r"<svg\b([^>]*)>", re.IGNORECASE | re.DOTALL)
SVG_ATTR = re.compile(r"""\b(width|height|viewBox)\s*=\s*(?:"([^"]*)"|'([^']*)')""", re.IGNORECASE)
SVG_NUM = re.compile(r"^\s*([0-9]+(?:\.[0-9]+)?)\s*(?:px)?\s*$", re.IGNORECASE)


def _posix_join(prefix: str, rel: str) -> str:
    prefix = prefix.replace("\\", "/").rstrip("/")
    rel = rel.replace("\\", "/").lstrip("/")
    return f"{prefix}/{rel}" if rel else prefix


def cmd_list(args: list[str]) -> int:
    if not args:
        return 0
    folder = args[0]
    try:
        with os.scandir(folder) as it:
            for e in it:
                # A link is what it points at (a folder linked into the
                # vault lists as a folder); one pointing nowhere is left out.
                try:
                    if e.is_dir():
                        kind = "d"
                    elif e.is_file():
                        kind = "f"
                    else:
                        continue
                except OSError:
                    continue
                print(f"{kind}\t{e.name}")
    except OSError:
        pass
    return 0


def _walk(base: str):
    """os.walk, a linked folder walked as what it points at (Files lists it
    as a folder, so its filter and the switcher find what is in it), each
    real folder once: a link back up is not followed round."""
    seen = set()
    for dirpath, dirs, files in os.walk(base, followlinks=True):
        real = os.path.realpath(dirpath)
        if real in seen:
            dirs[:] = []
            continue
        seen.add(real)
        yield dirpath, dirs, files


def cmd_walk(args: list[str]) -> int:
    for root in args:
        if not os.path.isdir(root):
            continue
        base = os.path.normpath(root)
        prefix = root.replace("\\", "/").rstrip("/")
        for dirpath, _dirs, files in _walk(base):
            rel_dir = os.path.relpath(dirpath, base)
            rel_dir = "" if rel_dir == "." else rel_dir.replace("\\", "/")
            for name in files:
                if name.lower().endswith(WALK_EXTS):
                    rel = f"{rel_dir}/{name}" if rel_dir else name
                    print(_posix_join(prefix, rel))
    return 0


def cmd_index(args: list[str]) -> int:
    if not args or not os.path.isdir(args[0]):
        return 0
    root = args[0]
    base = os.path.normpath(root)
    prefix = root.replace("\\", "/").rstrip("/")
    for dirpath, dirs, files in _walk(base):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        rel_dir = os.path.relpath(dirpath, base)
        rel_dir = "" if rel_dir == "." else rel_dir.replace("\\", "/")
        for name in files:
            if name.startswith(".") or not name.lower().endswith(INDEX_EXTS):
                continue
            rel = f"{rel_dir}/{name}" if rel_dir else name
            print(_posix_join(prefix, rel))
    return 0


def _jpeg_size(f) -> tuple[int, int] | None:
    f.seek(2)
    while True:
        b = f.read(1)
        if not b:
            return None
        while b != b"\xff":
            b = f.read(1)
            if not b:
                return None
        while b == b"\xff":
            b = f.read(1)
            if not b:
                return None
        marker = b[0]
        if marker in (0xD8, 0xD9, 0x01) or (0xD0 <= marker <= 0xD7):
            continue
        length_bytes = f.read(2)
        if len(length_bytes) < 2:
            return None
        length = struct.unpack(">H", length_bytes)[0]
        if length < 2:
            return None
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            sof = f.read(5)
            if len(sof) < 5:
                return None
            h, w = struct.unpack(">HH", sof[1:5])
            return (w, h) if w > 0 and h > 0 else None
        f.seek(length - 2, os.SEEK_CUR)


def _webp_size(hdr: bytes) -> tuple[int, int] | None:
    if len(hdr) < 30 or hdr[:4] != b"RIFF" or hdr[8:12] != b"WEBP":
        return None
    chunk = hdr[12:16]
    if chunk == b"VP8 " and hdr[23:26] == b"\x9d\x01\x2a":
        w, h = struct.unpack("<HH", hdr[26:30])
        return (w & 0x3FFF, h & 0x3FFF)
    if chunk == b"VP8L" and hdr[20] == 0x2F:
        bits = struct.unpack("<I", hdr[21:25])[0]
        return ((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1)
    if chunk == b"VP8X":
        w = int.from_bytes(hdr[24:27], "little") + 1
        h = int.from_bytes(hdr[27:30], "little") + 1
        return (w, h)
    return None


def _avif_ispe(data: bytes, start: int, end: int) -> tuple[int, int] | None:
    pos = start
    while pos + 8 <= end:
        size, kind = struct.unpack_from(">I4s", data, pos)
        hdr = 8
        if size == 1:
            if pos + 16 > end:
                return None
            size = struct.unpack_from(">Q", data, pos + 8)[0]
            hdr = 16
        elif size == 0:
            size = end - pos
        if size < hdr or pos + size > end:
            return None
        body = pos + hdr
        stop = pos + size
        if kind == b"ispe" and body + 12 <= stop:
            w, h = struct.unpack_from(">II", data, body + 4)
            return (w, h) if w > 0 and h > 0 else None
        if kind == b"meta" and body + 4 <= stop:
            found = _avif_ispe(data, body + 4, stop)
            if found:
                return found
        elif kind in (b"iprp", b"ipco"):
            found = _avif_ispe(data, body, stop)
            if found:
                return found
        pos = stop
    return None


def _svg_size(raw: bytes) -> tuple[int, int] | None:
    text = raw.decode("utf-8", "ignore")
    m = SVG_TAG.search(text)
    if not m:
        return None
    attrs: dict[str, str] = {}
    for k, v1, v2 in SVG_ATTR.findall(m.group(1)):
        attrs[k.lower()] = v1 if v1 != "" else v2
    mw = SVG_NUM.match(attrs.get("width", ""))
    mh = SVG_NUM.match(attrs.get("height", ""))
    if mw and mh:
        w, h = round(float(mw.group(1))), round(float(mh.group(1)))
        if w > 0 and h > 0:
            return (w, h)
    vb = attrs.get("viewbox", "").replace(",", " ").split()
    if len(vb) == 4:
        try:
            w, h = round(float(vb[2])), round(float(vb[3]))
            if w > 0 and h > 0:
                return (w, h)
        except ValueError:
            pass
    return None


def image_size(path: str) -> tuple[int, int] | None:
    try:
        with open(path, "rb") as f:
            hdr = f.read(64)
            if len(hdr) >= 24 and hdr[:8] == b"\x89PNG\r\n\x1a\n":
                w, h = struct.unpack(">II", hdr[16:24])
                return (w, h) if w > 0 and h > 0 else None
            if len(hdr) >= 10 and hdr[:6] in (b"GIF87a", b"GIF89a"):
                w, h = struct.unpack("<HH", hdr[6:10])
                return (w, h) if w > 0 and h > 0 else None
            if len(hdr) >= 26 and hdr[:2] == b"BM":
                dib = struct.unpack("<I", hdr[14:18])[0]
                if dib == 12:
                    w, h = struct.unpack("<HH", hdr[18:22])
                else:
                    w, h = struct.unpack("<ii", hdr[18:26])
                    h = abs(h)
                return (w, h) if w > 0 and h > 0 else None
            if len(hdr) >= 30 and hdr[:4] == b"RIFF" and hdr[8:12] == b"WEBP":
                return _webp_size(hdr)
            if len(hdr) >= 2 and hdr[:2] == b"\xff\xd8":
                return _jpeg_size(f)
            if len(hdr) >= 12 and hdr[4:8] == b"ftyp":
                f.seek(0)
                buf = f.read(262144)
                return _avif_ispe(buf, 0, len(buf))
            if b"<svg" in hdr.lower() or path.lower().endswith(".svg"):
                f.seek(0)
                return _svg_size(f.read(65536))
    except OSError:
        return None
    return None


def cmd_sizes(args: list[str]) -> int:
    for path in args:
        sz = image_size(path)
        print(f"{sz[0]}x{sz[1]}" if sz else "")
    return 0


def cmd_append(args: list[str]) -> int:
    if len(args) < 2:
        return 2
    target = Path(args[0])
    target.parent.mkdir(parents=True, exist_ok=True)
    with open(target, "a", encoding="utf-8", newline="\n") as f:
        f.write(args[1] + "\n")
    return 0


def cmd_which(args: list[str]) -> int:
    missing = [name for name in args if not shutil.which(name)]
    if missing:
        print(" and ".join(missing), end="")
    return 0


def _is_exec(path: Path) -> bool:
    return path.is_file() and (os.name == "nt" or os.access(path, os.X_OK))


def _has_tool(configured: str, default_name: str, is_custom: bool) -> bool:
    if configured and (_is_exec(Path(configured)) or shutil.which(configured)):
        return True
    if not is_custom:
        if shutil.which(default_name):
            return True
        if _is_exec(Path.home() / ".local" / "bin" / default_name):
            return True
    return False


def cmd_preflight(args: list[str]) -> int:
    if len(args) < 3:
        return 2
    vault, runner, read_bin = args[0], args[1], args[2]
    custom_runner = len(args) > 3 and bool(args[3])
    custom_read = len(args) > 4 and bool(args[4])
    if not os.path.isdir(vault):
        print(f"vault:{vault}")
        return 0
    miss: list[str] = []
    if not _has_tool(runner, "longhand-agent", custom_runner):
        miss.append("longhand-agent")
    if not _has_tool("", "pomo", False):
        miss.append("pomo")
    if not _has_tool(read_bin, "longhand-read", custom_read):
        miss.append("longhand-read")
    if miss:
        print("missing: " + " ".join(miss))
    return 0


IMAGE_EXTS = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp", ".svg", ".avif")


def attachment_dir(vault: str, note: str) -> Path:
    """Where a picture pasted or dropped into `note` goes: Obsidian's
    "Default location for new attachments" when the vault has one
    (`attachmentFolderPath` in .obsidian/app.json: "/" the vault itself,
    "./" beside the note, "./x" a folder x beside it, "x" the vault's
    folder x), else a folder `attachments` beside the note."""
    v, n = Path(vault), Path(note)
    try:
        import json
        app = json.loads((v / ".obsidian" / "app.json").read_text(encoding="utf-8"))
        where = app.get("attachmentFolderPath") if isinstance(app, dict) else None
    except (OSError, ValueError):
        where = None
    if not isinstance(where, str):
        return n.parent / "attachments"
    where = where.replace("\\", "/").strip()
    if where in ("", "/"):
        return v
    if where == "." or where.startswith("./"):
        return n.parent / where[2:] if where != "." else n.parent
    return v / where.strip("/")


def _clipboard_image() -> tuple[bytes, str] | None:
    """The clipboard's picture as (bytes, extension), or None: Wayland's
    wl-paste, X11's xclip, macOS's own clipboard, Windows' through
    PowerShell. Nothing is installed for it; a missing tool is no picture."""
    import subprocess

    def out(cmd: list[str], timeout: float = 5) -> bytes:
        try:
            return subprocess.run(cmd, capture_output=True, timeout=timeout, stdin=subprocess.DEVNULL).stdout
        except (OSError, subprocess.SubprocessError):
            return b""

    kinds = (("image/png", ".png"), ("image/jpeg", ".jpg"), ("image/webp", ".webp"), ("image/gif", ".gif"))
    if sys.platform == "darwin":
        raw = out(["osascript", "-e", "the clipboard as «class PNGf»"]).decode("ascii", "replace")
        m = re.search(r"«data PNGf([0-9A-Fa-f]+)»", raw)
        return (bytes.fromhex(m.group(1)), ".png") if m else None
    if sys.platform.startswith("win"):
        import tempfile
        fd, tmp = tempfile.mkstemp(suffix=".png")
        os.close(fd)
        script = ("Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing; "
                  "$i = [Windows.Forms.Clipboard]::GetImage(); "
                  f"if ($i) {{ $i.Save('{tmp}', [System.Drawing.Imaging.ImageFormat]::Png) }}")
        out(["powershell", "-NoProfile", "-STA", "-Command", script], timeout=10)
        try:
            data = Path(tmp).read_bytes()
        except OSError:
            data = b""
        try:
            os.remove(tmp)
        except OSError:
            pass
        return (data, ".png") if data else None
    if os.environ.get("WAYLAND_DISPLAY") and shutil.which("wl-paste"):
        types = out(["wl-paste", "--list-types"]).decode("utf-8", "replace").split()
        for mime, ext in kinds:
            if mime in types:
                data = out(["wl-paste", "--no-newline", "--type", mime])
                if data:
                    return data, ext
        return None
    if shutil.which("xclip"):
        types = out(["xclip", "-selection", "clipboard", "-t", "TARGETS", "-o"]).decode("utf-8", "replace").split()
        for mime, ext in kinds:
            if mime in types:
                data = out(["xclip", "-selection", "clipboard", "-t", mime, "-o"])
                if data:
                    return data, ext
    return None


def _free_name(folder: Path, name: str, data: bytes | None = None) -> Path:
    """`name` in `folder`, or "name 1", "name 2"… when it is taken by
    another file (the same bytes already there are that file)."""
    stem, ext = os.path.splitext(name)
    k = 0
    while True:
        p = folder / (name if k == 0 else f"{stem} {k}{ext}")
        if not p.exists():
            return p
        if data is not None:
            try:
                if p.read_bytes() == data:
                    return p
            except OSError:
                pass
        k += 1


def cmd_attach(args: list[str]) -> int:
    """attach <vault> <note> <picture | --clipboard> [stamp]: the picture
    kept in the vault for the note (attachment_dir) and its place said as
    the note links it, relative to the note's folder, spaces as %20:
    "ok\\t<path>", else "no\\t<why>". A picture already in the vault is
    linked where it is; one from outside is copied in, under its own name;
    the clipboard's is "Pasted image <stamp>", as Obsidian names it."""
    from urllib.parse import quote
    if len(args) < 3:
        print("no\tnothing given")
        return 0
    vault, note, src = os.path.abspath(args[0]), os.path.abspath(args[1]), args[2]
    stamp = args[3] if len(args) > 3 else ""
    if src == "--clipboard":
        got = _clipboard_image()
        if not got:
            print("no\tno picture on the clipboard")
            return 0
        data, ext = got
        name = "Pasted image " + (stamp or "image") + ext
        dest = None
    else:
        src = os.path.abspath(src)
        if os.path.splitext(src)[1].lower() not in IMAGE_EXTS or not os.path.isfile(src):
            print("no\tnot a picture")
            return 0
        try:
            inside = os.path.commonpath([vault, src]) == vault
        except ValueError:          # another drive, on Windows
            inside = False
        if inside:
            dest = Path(src)
            data = None
        else:
            try:
                data = Path(src).read_bytes()
            except OSError as e:
                print(f"no\t{e.strerror or e}")
                return 0
            name = os.path.basename(src)
            dest = None
    if dest is None:
        folder = attachment_dir(vault, note)
        try:
            folder.mkdir(parents=True, exist_ok=True)
            dest = _free_name(folder, name, data)
            if not dest.exists():
                dest.write_bytes(data)
        except OSError as e:
            print(f"no\t{e.strerror or e}")
            return 0
    rel = os.path.relpath(str(dest), os.path.dirname(note)).replace("\\", "/")
    print("ok\t" + quote(rel, safe="/"))
    return 0


COMMANDS = {
    "attach": cmd_attach,
    "list": cmd_list,
    "walk": cmd_walk,
    "index": cmd_index,
    "sizes": cmd_sizes,
    "append": cmd_append,
    "which": cmd_which,
    "preflight": cmd_preflight,
}


def main(argv: list[str]) -> int:
    if not argv or argv[0] not in COMMANDS:
        return 2
    return COMMANDS[argv[0]](argv[1:])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
