"""The PDF engines, fetched once and pinned (2026-12-06, Pedro's pick: Typst).

A PDF used to need pandoc and xelatex on PATH, which meant a TeX install
of several GB before the first PDF. Now Longhand fetches the two programs
it needs the first time a PDF is written: Typst, which sets the page, and
pandoc, which reads the note and formats its citations. Each is one file
from its own GitHub release, pinned to a version and checked against the
SHA-256 written here before it is unpacked, kept in Longhand's data
folder (`~/.local/share/longhand/engines/<name>-<version>/`, the OS's own
data folder elsewhere) and never touched again. Nothing on PATH is used
for a PDF, so every computer makes the same page.

Word needs only pandoc, and takes the one on PATH when it is new enough
(3.1.12, the first to read ==marked== words), else this one; with no
connection to fetch it, PATH's older one (2.11 on formats citations),
asked without what it does not know.
"""
from __future__ import annotations

import functools
import hashlib
import http.client
import io
import os
import platform
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path

TYPST = "0.15.1"
PANDOC = "3.10.1"

# (url, sha256, bytes) per (os, cpu). Taken from the releases on 2026-12-06.
_T = f"https://github.com/typst/typst/releases/download/v{TYPST}/"
_P = f"https://github.com/jgm/pandoc/releases/download/{PANDOC}/"
ASSETS = {
    "typst": {
        ("linux", "x86_64"): (_T + "typst-x86_64-unknown-linux-musl.tar.xz",
                              "a6d077d0a95eed5a2eba715b2dae06be954f624ccbf85758a03f389ded33118c", 17462992),
        ("linux", "arm64"): (_T + "typst-aarch64-unknown-linux-musl.tar.xz",
                             "5aa8d74a3d906e60ea12a66ac2f37f8eef1b14cbad7182a745e393a10c23dcee", 16216812),
        ("darwin", "x86_64"): (_T + "typst-x86_64-apple-darwin.tar.xz",
                               "7f9fdd9584866245de9a79e0add8f9236fae6f40a8a45e2c4771ccc14db4e0fa", 15635600),
        ("darwin", "arm64"): (_T + "typst-aarch64-apple-darwin.tar.xz",
                              "48f62ed034aa3a7978309579ac6ca00045e2ef0da73114e8af27cfd8e74dc05a", 14438168),
        ("windows", "x86_64"): (_T + "typst-x86_64-pc-windows-msvc.zip",
                                "19ce3551153c2fe7ee9fa2f95208310c8f4d3209fedb699e0333faf8913f6736", 22463684),
        ("windows", "arm64"): (_T + "typst-aarch64-pc-windows-msvc.zip",
                               "4ab28e1b71ec3184d38d580ab797f499b6770d952b6b19167be5cea5c2662e14", 21246627),
    },
    "pandoc": {
        ("linux", "x86_64"): (_P + f"pandoc-{PANDOC}-linux-amd64.tar.gz",
                              "72948bf5784f560d5ad1876709daca27e0667f262da727bb33f77b58e52df2f5", 34873851),
        ("linux", "arm64"): (_P + f"pandoc-{PANDOC}-linux-arm64.tar.gz",
                             "cd3963da375793a4804c65ae538b4f7b9c23f87cac7f6c74a1cf5e2fff7e8d59", 37328794),
        ("darwin", "x86_64"): (_P + f"pandoc-{PANDOC}-x86_64-macOS.zip",
                               "76430dd0ce5305fc4b91d8c0d5c22a00c8d2197ad3cef3937f65048f087164f7", 26096585),
        ("darwin", "arm64"): (_P + f"pandoc-{PANDOC}-arm64-macOS.zip",
                              "8607160694a70ed9aa63776caa44acef3afb729c379c7c283724b7e27455bfda", 41741911),
        # No Windows on ARM build: the x64 one runs there.
        ("windows", "x86_64"): (_P + f"pandoc-{PANDOC}-windows-x86_64.zip",
                                "4725a1883e2171c2e181e6fd45003acb59ca4e9cbe031fdd3b79ef0d697d36aa", 41675076),
        ("windows", "arm64"): (_P + f"pandoc-{PANDOC}-windows-x86_64.zip",
                               "4725a1883e2171c2e181e6fd45003acb59ca4e9cbe031fdd3b79ef0d697d36aa", 41675076),
    },
}
VERSION = {"typst": TYPST, "pandoc": PANDOC}
TIMEOUT = 60


class Unavailable(RuntimeError):
    """An engine could not be fetched or is not made for this computer."""


def this_computer() -> tuple[str, str]:
    osname = "windows" if os.name == "nt" else "darwin" if sys.platform == "darwin" else "linux"
    cpu = platform.machine().lower()
    return osname, "arm64" if cpu in ("arm64", "aarch64") else "x86_64" if cpu in ("x86_64", "amd64", "x64") else cpu


def home() -> Path:
    """Where the engines are kept: `$LONGHAND_ENGINES`, else the OS's
    data folder."""
    if os.environ.get("LONGHAND_ENGINES"):
        return Path(os.environ["LONGHAND_ENGINES"]).expanduser()
    if os.name == "nt":
        base = Path(os.environ.get("LOCALAPPDATA") or Path.home() / "AppData" / "Local")
    elif sys.platform == "darwin":
        base = Path.home() / "Library" / "Application Support"
    else:
        base = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")
    return base / "longhand" / "engines"


def exe(name: str) -> str:
    return name + (".exe" if os.name == "nt" else "")


def folder(name: str) -> Path:
    return home() / f"{name}-{VERSION[name]}"


def path(name: str) -> Path | None:
    """The engine's program when it is here, else None. Asks nothing."""
    f = folder(name) / exe(name)
    return f if f.is_file() else None


def missing() -> list[dict]:
    """What a first PDF would fetch: [{name, version, bytes}]."""
    out = []
    for name in ("typst", "pandoc"):
        if path(name) is None:
            got = ASSETS[name].get(this_computer())
            out.append({"name": name, "version": VERSION[name], "bytes": got[2] if got else 0, "made": bool(got)})
    return out


def _download(url: str, size: int, progress=None) -> bytes:
    buf = io.BytesIO()
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "longhand"}), timeout=TIMEOUT) as r:
        while True:
            chunk = r.read(1 << 16)
            if not chunk:
                break
            buf.write(chunk)
            if progress:
                progress(buf.tell(), size)
    return buf.getvalue()


def _program(data: bytes, url: str, name: str) -> bytes:
    """The one program out of its release archive, found by its name."""
    want = exe(name)
    if url.endswith(".zip"):
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            hits = [n for n in z.namelist() if n.rsplit("/", 1)[-1] == want]
            if hits:
                return z.read(min(hits, key=len))
    else:
        with tarfile.open(fileobj=io.BytesIO(data)) as t:
            hits = [m for m in t.getmembers() if m.isfile() and m.name.rsplit("/", 1)[-1] == want]
            if hits:
                f = t.extractfile(min(hits, key=lambda m: len(m.name)))
                if f:
                    return f.read()
    raise Unavailable(f"{name}'s download has no {want} in it")


def fetch(name: str, progress=None) -> Path:
    """The engine, fetched when it is not here: downloaded, checked against
    its pinned SHA-256 (a file that differs is never run), the program
    taken out and moved into place whole. `progress(done, total)` as it
    downloads."""
    have = path(name)
    if have:
        return have
    got = ASSETS[name].get(this_computer())
    if not got:
        raise Unavailable(f"{name} {VERSION[name]} is not made for this computer ({'/'.join(this_computer())})")
    url, sha, size = got
    if os.environ.get("LONGHAND_NO_FETCH"):
        # Tests that must not reach the network (the page, live).
        raise Unavailable(f"{name} {VERSION[name]} is not here, and fetching it is turned off (LONGHAND_NO_FETCH)")
    try:
        data = _download(url, size, progress)
    except (OSError, http.client.HTTPException) as e:
        # A connection cut mid-file is http.client's IncompleteRead, no OSError.
        raise Unavailable(f"{name} could not be downloaded ({getattr(e, 'reason', None) or type(e).__name__}): "
                          "check the connection and try again") from None
    if hashlib.sha256(data).hexdigest() != sha:
        raise Unavailable(f"{name}'s download is not the file Longhand expects (its checksum differs), so it was not used")
    prog = _program(data, url, name)
    dest = folder(name)
    try:
        dest.parent.mkdir(parents=True, exist_ok=True)
        tmp = Path(tempfile.mkdtemp(dir=dest.parent, prefix=f".{name}-"))
    except OSError as e:
        raise Unavailable(f"{name} could not be kept in {dest.parent} ({e.strerror or e})") from None
    try:
        f = tmp / exe(name)
        f.write_bytes(prog)
        f.chmod(f.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
        if path(name) is None:
            # What stands in its place without the program: a folder left
            # half made, or a file (or link) by its name.
            if dest.is_symlink() or dest.is_file():
                dest.unlink()
            elif dest.exists():
                shutil.rmtree(dest, ignore_errors=True)
        try:
            tmp.replace(dest)
        except OSError:
            # Another export fetched it at the same time: theirs is as good.
            if path(name) is None:
                raise
    except OSError as e:
        raise Unavailable(f"{name} could not be put in {dest} ({e.strerror or e})") from None
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return dest / exe(name)


MARK = (3, 1, 12)        # the first pandoc to read ==marked== words (the `mark` extension)
CITEPROC = (2, 11)       # the first to format citations itself


@functools.lru_cache(maxsize=8)
def pandoc_version(program: str) -> tuple[int, ...] | None:
    """A pandoc's version, (3, 1, 11), from its `--version`; None when it
    says none."""
    try:
        out = subprocess.run([program, "--version"], capture_output=True, text=True, encoding="utf-8",
                             errors="replace", timeout=20, stdin=subprocess.DEVNULL).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    m = re.search(r"\b(\d+)\.(\d+)(?:\.(\d+))?(?:\.(\d+))?", out.split("\n", 1)[0])
    return tuple(int(x) for x in m.groups() if x is not None) if m else None


def pandoc_on_path(since: tuple[int, ...] = CITEPROC) -> str | None:
    """PATH's pandoc when it is `since` or newer, else None."""
    found = shutil.which("pandoc")
    v = pandoc_version(found) if found else None
    return found if v and v >= since else None


def pandoc_for_word() -> str | None:
    """pandoc for a Word file: Longhand's own when fetched, else PATH's
    when it reads all a note holds (3.1.12 on); None: Longhand's to fetch."""
    own = path("pandoc")
    return str(own) if own else pandoc_on_path(MARK)
