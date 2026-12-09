"""The PDF engines fetched once and pinned (engines.py, 2026-12-06): what a
first PDF would fetch; a download checked against its SHA-256 and never
used when it differs; the one program taken out of its archive, tar or
zip, by its name; kept, so a second export fetches nothing; and nothing
fetched where fetching is turned off. Against a stand-in release server
on localhost, with made-up archives (nothing here runs a program). With
LONGHAND_ENGINE_TEST=1 (CI) the real Typst and pandoc are fetched too and
asked their versions.

Run: python3 tests/test_engines.py
"""
import hashlib
import http.server
import io
import os
import pathlib
import subprocess
import sys
import tarfile
import tempfile
import threading
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "agent"))
import engines  # noqa: E402

failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def tar_of(files: dict) -> bytes:
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as t:
        for name, data in files.items():
            info = tarfile.TarInfo(name)
            info.size = len(data)
            t.addfile(info, io.BytesIO(data))
    return buf.getvalue()


def zip_of(files: dict) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)
    return buf.getvalue()


class Server(http.server.BaseHTTPRequestHandler):
    files: dict = {}
    asked: list = []

    def do_GET(self):
        Server.asked.append(self.path)
        data = Server.files.get(self.path)
        if self.path == "/cut.zip":
            # A connection cut mid-file: a chunk said and never sent whole,
            # which http.client raises as IncompleteRead (no OSError).
            self.send_response(200)
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            self.wfile.write(b"1000\r\n" + b"x" * 100)
            self.close_connection = True
            return
        if data is None:
            self.send_response(404)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *a):
        pass


def pinned() -> None:
    for name in ("typst", "pandoc"):
        got = engines.ASSETS[name]
        check(set(got) == {(o, c) for o in ("linux", "darwin", "windows") for c in ("x86_64", "arm64")},
              f"{name}: pinned for Linux, macOS and Windows, Intel and ARM")
        check(all(u.startswith("https://github.com/") and engines.VERSION[name] in u and len(sha) == 64
                  and all(ch in "0123456789abcdef" for ch in sha) and n > 1_000_000 for u, sha, n in got.values()),
              f"{name}: each from its own GitHub release, at its pinned version, with a SHA-256 and a size")
    check(engines.this_computer() in engines.ASSETS["typst"], f"this computer is one they are made for {engines.this_computer()}")


def fetching() -> None:
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Server)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{srv.server_port}"
    here = engines.this_computer()
    prog = {"typst": b"#!/bin/sh\necho typst\n", "pandoc": b"#!/bin/sh\necho pandoc\n"}
    exe = engines.exe
    archives = {
        # A tar with a decoy deeper down: the program nearest the top is taken.
        "typst": ("/typst.tar.gz", tar_of({f"typst-x/{exe('typst')}": prog["typst"],
                                           f"typst-x/docs/old/{exe('typst')}": b"decoy", "typst-x/LICENSE": b"Apache"})),
        "pandoc": ("/pandoc.zip", zip_of({f"pandoc-{engines.PANDOC}/bin/{exe('pandoc')}": prog["pandoc"],
                                          f"pandoc-{engines.PANDOC}/COPYING.rtf": b"GPL"})),
    }
    saved = {n: dict(engines.ASSETS[n]) for n in archives}
    was = os.environ.get("LONGHAND_ENGINES")
    with tempfile.TemporaryDirectory() as t:
        os.environ["LONGHAND_ENGINES"] = t
        os.environ.pop("LONGHAND_NO_FETCH", None)
        try:
            for name, (p, data) in archives.items():
                Server.files[p] = data
                engines.ASSETS[name][here] = (url + p, hashlib.sha256(data).hexdigest(), len(data))
            check(engines.home() == pathlib.Path(t), "LONGHAND_ENGINES says where they are kept")
            gone = engines.missing()
            check([m["name"] for m in gone] == ["typst", "pandoc"] and all(m["bytes"] > 0 and m["made"] for m in gone),
                  f"none here: a first PDF fetches both, and says how much ({gone})")

            os.environ["LONGHAND_NO_FETCH"] = "1"
            try:
                engines.fetch("typst")
                check(False, "LONGHAND_NO_FETCH: nothing fetched")
            except engines.Unavailable as e:
                check("LONGHAND_NO_FETCH" in str(e) and not Server.asked, "LONGHAND_NO_FETCH: nothing fetched, and said")
            del os.environ["LONGHAND_NO_FETCH"]

            # A download that is not the pinned file is never kept.
            good = engines.ASSETS["typst"][here]
            engines.ASSETS["typst"][here] = (good[0], "0" * 64, good[2])
            try:
                engines.fetch("typst")
                check(False, "a checksum that differs is refused")
            except engines.Unavailable as e:
                check("checksum" in str(e) and engines.path("typst") is None and not any(pathlib.Path(t).iterdir()),
                      f"a checksum that differs is refused, and nothing is kept ({e})")
            engines.ASSETS["typst"][here] = good

            seen = []
            got = engines.fetch("typst", lambda done, total: seen.append((done, total)))
            check(got == pathlib.Path(t) / f"typst-{engines.TYPST}" / exe("typst") and got.read_bytes() == prog["typst"],
                  "a tar: the program nearest its top taken out, kept under its version")
            check(os.name == "nt" or os.access(got, os.X_OK), "…and it can be run")
            check(seen and seen[-1][0] == len(archives["typst"][1]), f"…the download's progress said as it comes ({seen[-1:]})")
            got = engines.fetch("pandoc")
            check(got.read_bytes() == prog["pandoc"] and engines.path("pandoc") == got, "a zip: its bin/pandoc taken out")
            check(engines.missing() == [] and engines.pandoc_for_word() == str(got),
                  "both here: nothing to fetch, and Word takes Longhand's own pandoc")
            before = len(Server.asked)
            engines.fetch("typst")
            engines.fetch("pandoc")
            check(len(Server.asked) == before, "a second export fetches nothing")
            check(not [p for p in pathlib.Path(t).iterdir() if p.name.startswith(".")], "no half-made folder is left")

            # A file where the engine's folder goes: replaced, not a crash.
            os.environ["LONGHAND_ENGINES"] = t + "/file"
            engines.folder("typst").parent.mkdir(parents=True)
            engines.folder("typst").write_text("not a folder")
            got = engines.fetch("typst")
            check(got.read_bytes() == prog["typst"], "a file where its folder goes is replaced by the engine")
            os.environ["LONGHAND_ENGINES"] = t

            # An archive that has no such program, and a release not there.
            Server.files["/empty.zip"] = zip_of({"README": b"x"})
            data = Server.files["/empty.zip"]
            engines.ASSETS["pandoc"][here] = (url + "/empty.zip", hashlib.sha256(data).hexdigest(), len(data))
            os.environ["LONGHAND_ENGINES"] = t + "/other"
            for what, asset in (("no program in it", engines.ASSETS["pandoc"][here]),
                                ("a download that fails", (url + "/gone.zip", "0" * 64, 10)),
                                ("a download cut off (IncompleteRead, no OSError)", (url + "/cut.zip", "0" * 64, 100000))):
                engines.ASSETS["pandoc"][here] = asset
                try:
                    engines.fetch("pandoc")
                    check(False, what)
                except engines.Unavailable as e:
                    check(engines.path("pandoc") is None, f"{what}: said, not kept ({e})")

            engines.ASSETS["typst"].pop(here)
            try:
                engines.fetch("typst")
                check(False, "a computer no Typst is made for")
            except engines.Unavailable as e:
                check("not made for this computer" in str(e) and engines.missing()[0]["made"] is False,
                      "a computer no Typst is made for: said so, never fetched")
        finally:
            for n, a in saved.items():
                engines.ASSETS[n] = a
            os.environ.pop("LONGHAND_ENGINES", None)
            if was:
                os.environ["LONGHAND_ENGINES"] = was
            srv.shutdown()


def path_pandoc() -> None:
    """Word takes PATH's pandoc only when it reads all a note holds (3.1.12
    on, `mark`); an older one is used only when Longhand's cannot be had."""
    if os.name == "nt":
        print("skip PATH's pandoc: the stand-ins are shell scripts")
        return
    was = {k: os.environ.get(k) for k in ("PATH", "LONGHAND_ENGINES")}
    with tempfile.TemporaryDirectory() as t:
        os.environ["LONGHAND_ENGINES"] = t + "/engines"
        try:
            for v, word in (("3.1.11", False), ("3.10.1", True), ("2.9.2", None)):
                d = pathlib.Path(t) / v
                d.mkdir()
                (d / "pandoc").write_text(f"#!/bin/sh\necho 'pandoc {v}'\necho 'Features: +server'\n")
                (d / "pandoc").chmod(0o755)
                os.environ["PATH"] = str(d)
                want = str(d / "pandoc")
                check(engines.pandoc_for_word() == (want if word else None)
                      and engines.pandoc_on_path() == (want if word is not None else None),
                      f"PATH's pandoc {v}: " + ("Word's" if word else "Longhand's own fetched first, this one if it cannot be"
                                                if word is False else "too old for citations, never used"))
        finally:
            for k, v in was.items():
                os.environ.pop(k, None)
                if v is not None:
                    os.environ[k] = v


def real() -> None:
    """CI only: the pinned releases themselves, fetched and checked."""
    if not os.environ.get("LONGHAND_ENGINE_TEST"):
        print("skip the real engines (LONGHAND_ENGINE_TEST=1 fetches them)")
        return
    for name, want in (("typst", engines.TYPST), ("pandoc", engines.PANDOC)):
        got = engines.fetch(name)
        out = subprocess.run([str(got), "--version"], capture_output=True, text=True, timeout=60).stdout
        check(want in out, f"{name} {want} fetched, checked and runs ({out.splitlines()[0] if out else 'nothing'})")


def engine_home() -> None:
    """LONGHAND_ENGINE_TEST fetches the real engines into one folder of the
    machine's temporary one, shared by the tests, never the home folder."""
    if os.environ.get("LONGHAND_ENGINE_TEST") and not os.environ.get("LONGHAND_ENGINES"):
        os.environ["LONGHAND_ENGINES"] = str(pathlib.Path(tempfile.gettempdir()) / "longhand-engine-test")


def main() -> int:
    engine_home()
    pinned()
    fetching()
    path_pandoc()
    real()
    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
