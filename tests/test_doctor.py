"""Health check (`tools/doctor`): no config yet is a fresh install (the page asks), a missing vault a failure, and
a healthy throwaway setup as ok; names the program each configured model
route starts (Antigravity's is `agy`), and whether it can run: opencode's
agents installed where it reads them, Codex's sign-in in Longhand's own
Codex folder, on Windows Antigravity's sign-in in the Credential Manager;
on Omarchy the shell's plugins, on
Windows the Start menu entry and the session's start in their place.
`--summary` (what an install ends with, 2026-11-29): how many checks pass,
only the rows that do not, one line for the features to add and the
command that adds them; the exit code as without it. An xpdf pdftotext
(Git for Windows') is a feature to add, not a warning.

Run: python3 tests/test_doctor.py
"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCTOR = ROOT / "tools" / "doctor"
WINDOWS = os.name == "nt"
MACOS = sys.platform == "darwin"
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="longhand-doctor-"))
    cfg_dir = tmp / "config"
    state_dir = tmp / "state"
    bin_dir = tmp / "bin"
    bin_dir.mkdir()
    for name, rel in (
        ("pomo", "cli/pomo"),
        ("longhand-agent", "agent/longhand-agent"),
        ("longhand-check", "cli/longhand-check"),
        ("longhand-read", "cli/longhand-read"),
        ("longhand", "windows/longhand_host.py"),
        ("agy", ""),
        ("opencode", ""),
        # Omarchy's shell, so Linux's rows are Omarchy's (without it they
        # are the host's: tests/test_linux_desktop.py).
        *((("omarchy-shell", ""), ("longhand-window", "linux/omarchy-window/longhand-window"))
          if not (WINDOWS or MACOS) else ()),
    ):
        if WINDOWS:
            # pip's .exe launchers stand where Linux has links: a .cmd is
            # found by its name the same way.
            (bin_dir / f"{name}.cmd").write_text(f"@echo {name}\n")
        elif rel:
            (bin_dir / name).symlink_to(ROOT / rel)
        else:
            (bin_dir / name).write_text("#!/bin/sh\n")
            (bin_dir / name).chmod(0o755)

    base_env = dict(
        os.environ,
        XDG_CONFIG_HOME=str(cfg_dir),
        XDG_STATE_HOME=str(state_dir),
        # opencode's sign-ins (auth.json) a throwaway folder's, never the machine's.
        XDG_DATA_HOME=str(tmp / "data"),
        PATH=f"{bin_dir}{os.pathsep}{os.environ['PATH']}",
        # Windows: the Start menu under a throwaway APPDATA, the session's
        # start read from a key nothing writes.
        APPDATA=str(tmp / "appdata"),
        LONGHAND_RUN_KEY="Software\\LonghandDoctorTest\\NoSuchRun",
        # …and the person's PATH from a key nothing writes either.
        LONGHAND_ENV_KEY="Software\\LonghandDoctorTest\\NoSuchEnvironment",
        # Windows: Antigravity's sign-in looked for under a name no one has,
        # never the machine's own.
        LONGHAND_AGY_CREDENTIAL="LonghandDoctorTest:no-such-sign-in",
        # macOS: throwaway Applications, LaunchAgents, and bin dir.
        LONGHAND_APPS_DIR=str(tmp / "apps"),
        LONGHAND_LAUNCH_AGENTS=str(tmp / "launch_agents"),
        LONGHAND_BIN=str(bin_dir),
    )
    base_env.pop("LONGHAND_CONFIG", None)
    base_env.pop("LONGHAND_QT_HOST", None)

    # 1. No config.json yet → not a fault: the page's first run asks for it.
    r1 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    check("FAIL config.json" not in r1.stdout and "not set up yet" in r1.stdout,
          f"no config yet is a fresh install, not a failure ({r1.stdout.splitlines()[:1]})")
    # …and no model route asked for: the first run asks which model (a fresh
    # install warned about opencode's agents, the route of an empty model).
    check("model route" not in r1.stdout and "opencode agents" not in r1.stdout,
          f"…no model route looked at with no config ({[l for l in r1.stdout.splitlines() if 'opencode' in l]})")

    # 2. Config pointing at non-existent vault → fails on vault.
    cfg_path = cfg_dir / "longhand" / "config.json"
    cfg_path.parent.mkdir(parents=True)
    cfg_path.write_text(json.dumps({
        "vault": str(tmp / "no-such-vault"),
        "daily": {"dir": "Daily", "format": "YYYY-MM-DD", "template": "agents/longhand/templates/daily"},
        "agentDir": "agents/longhand",
    }))
    r2 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    check(r2.returncode == 1 and "FAIL vault" in r2.stdout, "missing vault folder fails cleanly")
    vault_row = next((l for l in r2.stdout.splitlines() if l.startswith("FAIL vault")), "")
    check("Settings → Your notes" in vault_row and "config.json" not in vault_row,
          f"…saying the page asks where it is now, not to edit the config ({vault_row!r})")
    # A copy the one-line install made (a RELEASE file at its top, no .git):
    # no tools/install anyone knows of, so the fix is the one line again
    # (2026-12-09: the doctor named a path only a clone has).
    rel = tmp / "release-copy"
    (rel / "tools").mkdir(parents=True)
    (rel / "tools" / "doctor").write_bytes(DOCTOR.read_bytes())
    (rel / "RELEASE").write_text("v0.0.1\n")
    rr = subprocess.run([sys.executable, str(rel / "tools" / "doctor")], capture_output=True, text=True,
                        env=dict(base_env, PATH=os.pathsep.join(d for d in [str(pathlib.Path(sys.executable).parent), "/usr/bin", "/bin"]
                                                                # CI's venv holds an installed longhand-agent (macOS):
                                                                # this copy must find none.
                                                                if not any(pathlib.Path(d).glob("longhand-agent*"))),
                                 HOME=str(tmp / "release-home"), USERPROFILE=str(tmp / "release-home")))
    cli = next((l for l in rr.stdout.splitlines() if "cli:longhand-agent" in l), "")
    # On Windows and macOS the doctor also looks beside the Python it runs
    # on, and CI's venv keeps a longhand-agent there: found, rightly.
    beside = any(pathlib.Path(sys.executable).parent.glob("longhand-agent*")) and (os.name == "nt" or sys.platform == "darwin")
    check(beside or cli.startswith("FAIL") and "the one-line install again" in cli and "install." in cli and "tools/install" not in cli,
          f"…and in a copy the one-line install made, its fix is the one line again ({cli!r})")
    check("tools/install" in next((l for l in r2.stdout.splitlines() if "cli:" in l and "FAIL" in l), "tools/install"),
          "…while a clone's is tools/install, by its whole path")

    # 3. Healthy vault + daily folder + template → passes (exit 0).
    vault = tmp / "vault"
    (vault / "Daily").mkdir(parents=True)
    (vault / "agents" / "longhand" / "templates").mkdir(parents=True)
    (vault / "agents" / "longhand" / "templates" / "daily.md").write_text("[[agents/longhand/daily/{{date}}|agent]]\n\n")
    cfg_path.write_text(json.dumps({
        "vault": str(vault),
        "daily": {"dir": "Daily", "format": "YYYY-MM-DD", "template": "agents/longhand/templates/daily"},
        "agentDir": "agents/longhand",
    }))
    r3 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    check(r3.returncode == 0 and "ok   vault" in r3.stdout and "ok   daily template" in r3.stdout,
          f"healthy setup exits 0 ({r3.stdout.strip()})")

    # --summary: one line when every check passes, else the rows that do
    # not; the features to add in one line, with the command; the same exit.
    s2 = subprocess.run([sys.executable, str(DOCTOR), "--summary"], env=base_env, capture_output=True, text=True)
    first = (s2.stdout.splitlines() or [""])[0]
    rows = [l for l in r3.stdout.splitlines() if l[:4] in ("ok  ", "WARN", "FAIL")]
    passed = sum(1 for l in rows if l.startswith("ok"))
    check(s2.returncode == r3.returncode and first == (f"longhand doctor: all {passed} checks pass" if passed == len(rows)
                                                         else f"longhand doctor: {passed} of {len(rows)} checks pass")
          and not any(l.startswith("ok  ") for l in s2.stdout.splitlines())
          and [l[:27] for l in s2.stdout.splitlines() if l.startswith(("WARN", "FAIL"))]
          == [l[:27] for l in r3.stdout.splitlines() if l.startswith(("WARN", "FAIL"))],
          f"--summary: how many checks pass, then only those that do not ({s2.stdout.strip()!r})")
    # `longhand doctor --summary` says the same, as Omarchy's command and as
    # the host's (it passed nothing on, 2026-12-09); `longhand --version`
    # and `-V` say what `longhand version` says.
    clis = [[sys.executable, str(ROOT / "windows" / "longhand_host.py")]] + ([] if WINDOWS else [[sys.executable, str(ROOT / "cli" / "longhand")]])
    for cli in clis:
        name = pathlib.Path(cli[1]).name
        sc = subprocess.run([*cli, "doctor", "--summary"], env=base_env, capture_output=True, text=True, timeout=120)
        check(sc.stdout == s2.stdout and sc.returncode == s2.returncode, f"{name} doctor --summary is the doctor's ({sc.stdout.strip()[:120]!r})")
        said = [subprocess.run([*cli, *a], env=base_env, capture_output=True, text=True, timeout=60).stdout for a in (["version"], ["--version"], ["-V"])]
        check(said[0].startswith("Longhand ") and said.count(said[0]) == 3, f"{name} --version and -V are `version` ({said!r})")
    s1 = subprocess.run([sys.executable, str(DOCTOR), "--summary"], env=dict(base_env, XDG_CONFIG_HOME=str(tmp / "none")),
                        capture_output=True, text=True)
    (tmp / "broken.json").write_text("{not json")
    r2s = subprocess.run([sys.executable, str(DOCTOR), "--summary"], env=dict(base_env, LONGHAND_CONFIG=str(tmp / "broken.json")),
                         capture_output=True, text=True)
    check(r2s.returncode == 1 and " of " in r2s.stdout.splitlines()[0] and "FAIL config.json" in r2s.stdout,
          f"--summary: a failure counted, shown with its fix, and the exit 1 as without it ({r2s.stdout.strip()[:200]!r})")
    check(s1.stdout.startswith("longhand doctor: "), "--summary with no config yet")
    # Nothing optional here: one line names the features, and the command
    # that adds them (on Arch, pacman's packages).
    if not (WINDOWS or MACOS):
        bare = tmp / "bare-bin"
        bare.mkdir()
        for name in os.listdir(bin_dir):
            (bare / name).symlink_to(bin_dir / name)
        (bare / "pacman").write_text("#!/bin/sh\n")
        (bare / "pacman").chmod(0o755)
        # Git for Windows' pdftotext is xpdf's: a feature to add (poppler's), not a WARN.
        (bare / "pdftotext").write_text("#!/bin/sh\necho 'pdftotext version 4.04' >&2\necho 'Copyright 1996-2022 Glyph & Cog, LLC' >&2\n")
        (bare / "pdftotext").chmod(0o755)
        lean = dict(base_env, PATH=str(bare), HOME=str(tmp / "lean-home"))
        s3 = subprocess.run([sys.executable, str(DOCTOR), "--summary"], env=lean, capture_output=True, text=True)
        last = s3.stdout.strip().splitlines()[-1] if s3.stdout.strip() else ""
        check(last == "PDF reading, secret scrubbing and OCR can be added: `sudo pacman -S --needed "
                      "poppler gitleaks tesseract tesseract-data-eng qpdf`"
              and "WARN optional:pdftotext" not in s3.stdout,
              f"--summary: the features to add in one line, with the command that adds them; xpdf's pdftotext no WARN ({last!r})")
        f3 = subprocess.run([sys.executable, str(DOCTOR)], env=lean, capture_output=True, text=True)
        check(any(l.startswith("  +  pdftotext") and "xpdf's" in l and "poppler's" in l for l in f3.stdout.splitlines())
              and "`sudo pacman -S --needed" in f3.stdout,
              f"…and the full list says xpdf's as a feature to add, under the same command ({[l for l in f3.stdout.splitlines() if 'pdftotext' in l]})")

    # Each configured route by the program the agent starts: Antigravity's
    # is `agy` (the doctor looked for `antigravity`, which nobody has).
    cfg_path.write_text(json.dumps({
        "vault": str(vault), "daily": {"dir": "Daily"}, "agentDir": "agents/longhand",
        "model": "antigravity/gemini-3-pro", "fallbackModel": "codex/gpt-5", "codex": str(tmp / "no-such-codex.exe"),
    }))
    r6 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    agy = [l for l in r6.stdout.splitlines() if "model route (agy)" in l]
    check(bool(agy) and agy[0].startswith("ok") and str(bin_dir) in agy[0], f"antigravity/ is agy, found ({agy})")
    codex = [l for l in r6.stdout.splitlines() if "model route (codex)" in l]
    check(bool(codex) and codex[0].startswith("WARN") and "no-such-codex" in codex[0] and "fallbackModel" in codex[0],
          f"the fallback's program, by the path the config gives it ({codex})")
    if WINDOWS:
        sign = [l for l in r6.stdout.splitlines() if "antigravity sign-in" in l]
        check(bool(sign) and sign[0].startswith("WARN") and "agy" in sign[0] and "Credential Manager" in sign[0],
              f"Windows: no Antigravity sign-in is named, with how to make one ({sign})")

    # opencode's route needs Longhand's agents where opencode reads them,
    # $XDG_CONFIG_HOME/opencode/agent (on Windows too), else every run
    # fails "Agent not found".
    cfg_path.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily"}, "agentDir": "agents/longhand",
                                    "model": "opencode/big-pickle"}))
    r8 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    oc = [l for l in r8.stdout.splitlines() if "opencode agents" in l]
    check(bool(oc) and oc[0].startswith("WARN") and "longhand-agent install" in oc[0]
          and str(cfg_dir / "opencode" / "agent") in oc[0], f"opencode's agents missing are named ({oc})")
    agents = cfg_dir / "opencode" / "agent"
    agents.mkdir(parents=True)
    for name in ("longhand", "longhand-day", "longhand-plan", "longhand-judge"):
        (agents / f"{name}.md").write_text("---\n---\n")
    r9 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    oc = [l for l in r9.stdout.splitlines() if "opencode agents" in l]
    check(bool(oc) and oc[0].startswith("ok"), f"…and installed, ok ({oc})")

    # Codex's route needs a sign-in made for Longhand's own Codex folder
    # (the state folder's codex/), not ~/.codex, or the agent refuses every
    # run: named with the line that makes one.
    codex_bin = tmp / ("codex.exe" if WINDOWS else "codex")
    codex_bin.write_text("#!/bin/sh\n")
    codex_bin.chmod(0o755)
    cfg_path.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily"}, "agentDir": "agents/longhand",
                                    "model": "codex/gpt-5", "codex": str(codex_bin)}))
    home = state_dir / "longhand" / "codex"
    r10 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    cx = [l for l in r10.stdout.splitlines() if "codex sign-in" in l]
    check(bool(cx) and cx[0].startswith("WARN") and str(home) in cx[0] and "codex login" in cx[0]
          and ("$env:CODEX_HOME" if WINDOWS else "CODEX_HOME=") in cx[0],
          f"no Codex sign-in for Longhand is named, with the line that makes one ({cx})")
    home.mkdir(parents=True)
    (home / "auth.json").write_text("{}")
    r11 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    cx = [l for l in r11.stdout.splitlines() if "codex sign-in" in l]
    check(bool(cx) and cx[0].startswith("ok"), f"…and signed in, ok ({cx})")
    # A folder the config names is the one asked about.
    other = tmp / "codex-elsewhere"
    cfg_path.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily"}, "agentDir": "agents/longhand",
                                    "model": "codex/gpt-5", "codex": str(codex_bin), "codexHome": str(other)}))
    r12 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    cx = [l for l in r12.stdout.splitlines() if "codex sign-in" in l]
    check(bool(cx) and cx[0].startswith("WARN") and str(other) in cx[0], f"codexHome is the folder asked about ({cx})")

    # A model program off PATH, where its installer put it (Claude Code's
    # ~/.claude/local): the first run found it there and called it ready,
    # and the doctor, on PATH only, said it was missing (2026-12-09). Found
    # where the agent finds it.
    ch_home = tmp / "claude-home"
    local = ch_home / ".claude" / "local"
    local.mkdir(parents=True)
    claude_bin = local / ("claude.cmd" if WINDOWS else "claude")
    claude_bin.write_text("@echo claude\n" if WINDOWS else "#!/bin/sh\n")
    claude_bin.chmod(0o755)
    cfg_path.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily"}, "agentDir": "agents/longhand",
                                    "model": "claude-code/sonnet"}))
    off_path = dict(base_env, PATH=str(bin_dir), HOME=str(ch_home), USERPROFILE=str(ch_home))
    r13 = subprocess.run([sys.executable, str(DOCTOR)], env=off_path, capture_output=True, text=True)
    cl = [l for l in r13.stdout.splitlines() if "model route (claude)" in l]
    check(bool(cl) and cl[0].startswith("ok") and str(local) in cl[0],
          f"a model program off PATH, in its installer's folder, is found as the agent finds it ({cl})")

    # Signed in, as far as can be told without a run (2026-12-09: the
    # doctor said ok and every run failed "not logged in"): Claude Code's
    # .credentials.json (on a Mac the Keychain, played here), opencode's
    # auth.json. Never the machine's own.
    for k in ("ANTHROPIC_API_KEY", "CLAUDE_CONFIG_DIR"):
        off_path.pop(k, None)
    off_path.update(LONGHAND_KEYCHAIN_FOUND="0", XDG_DATA_HOME=str(ch_home / "data"))
    r14 = subprocess.run([sys.executable, str(DOCTOR)], env=off_path, capture_output=True, text=True)
    sign = [l for l in r14.stdout.splitlines() if "claude sign-in" in l]
    check(bool(sign) and sign[0].startswith("WARN") and "/login" in sign[0], f"no Claude sign-in is named ({sign})")
    (ch_home / ".claude" / ".credentials.json").write_text("{}")
    r15 = subprocess.run([sys.executable, str(DOCTOR)], env=dict(off_path, LONGHAND_KEYCHAIN_FOUND="1"),
                         capture_output=True, text=True)
    sign = [l for l in r15.stdout.splitlines() if "claude sign-in" in l]
    check(bool(sign) and sign[0].startswith("ok"), f"…and signed in, ok ({sign})")
    cfg_path.write_text(json.dumps({"vault": str(vault), "daily": {"dir": "Daily"}, "agentDir": "agents/longhand",
                                    "model": "opencode/big-pickle"}))
    oc_env = dict(base_env, XDG_DATA_HOME=str(ch_home / "data"))
    r16 = subprocess.run([sys.executable, str(DOCTOR)], env=oc_env, capture_output=True, text=True)
    sign = [l for l in r16.stdout.splitlines() if "opencode sign-in" in l]
    check(bool(sign) and sign[0].startswith("WARN") and "opencode auth login" in sign[0], f"no opencode sign-in is named ({sign})")
    (ch_home / "data" / "opencode").mkdir(parents=True)
    (ch_home / "data" / "opencode" / "auth.json").write_text('{"opencode": {"type": "api"}}')
    r17 = subprocess.run([sys.executable, str(DOCTOR)], env=oc_env, capture_output=True, text=True)
    sign = [l for l in r17.stdout.splitlines() if "opencode sign-in" in l]
    check(bool(sign) and sign[0].startswith("ok") and "opencode" in sign[0], f"…and signed in, ok, by provider ({sign})")

    if WINDOWS:
        lines = r3.stdout.splitlines()
        check(any(l.startswith("ok") and "page (longhand)" in l for l in lines), "Windows: the page's host is found")
        check(any(l.startswith("WARN") and "start menu" in l and "longhand install" in l for l in lines),
              "Windows: no Start menu entry is named, with what makes one")
        check(any(l.startswith("WARN") and "with the session" in l for l in lines),
              "Windows: not started with the session is named")
        check(any(l.startswith("WARN") and "commands by name" in l and "longhand install" in l for l in lines),
              "Windows: commands a new terminal cannot start by name are named, with what puts them on PATH")
        check(not any("omarchy plugins" in l or "shell.json" in l for l in lines),
              "Windows: Omarchy's plugins are not asked for")
        lnk = tmp / "appdata" / "Microsoft" / "Windows" / "Start Menu" / "Programs" / "Longhand.lnk"
        lnk.parent.mkdir(parents=True)
        lnk.write_bytes(b"")
        r7 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
        check(any(l.startswith("ok") and "start menu" in l for l in r7.stdout.splitlines()),
              "Windows: …and an entry there is ok")
        print("PASS" if failures == 0 else f"{failures} FAILED")
        return 1 if failures else 0

    if MACOS:
        lines = r3.stdout.splitlines()
        check(any(l.startswith("ok") and "page (longhand)" in l for l in lines), "macOS: the page's host is found")
        check(any(l.startswith("WARN") and "Applications" in l and "longhand install" in l for l in lines),
              "macOS: missing Longhand.app is named, with what makes one")
        check(any(l.startswith("WARN") and "at login" in l for l in lines),
              "macOS: missing LaunchAgent is named")
        check(not any("omarchy plugins" in l or "shell.json" in l for l in lines),
              "macOS: Omarchy's plugins are not asked for")
        plist = tmp / "apps" / "Longhand.app" / "Contents" / "Info.plist"
        plist.parent.mkdir(parents=True)
        plist.write_text("")
        # A script starting the venv's Python (the app before 2026-11-29):
        # the Dock says Python, notifications come from Script Editor.
        exe = plist.parent / "MacOS" / "Longhand"
        exe.parent.mkdir(parents=True)
        exe.write_text("#!/bin/sh\nexec python\n")
        r6 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
        check(any(l.startswith("WARN") and "Applications" in l and "Script Editor" in l for l in r6.stdout.splitlines()),
              "macOS: an app that starts the venv's Python is named, to install again")
        exe.write_bytes(b"\xcf\xfa\xed\xfe")               # a Mach-O: its own Python
        r7 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
        check(any(l.startswith("ok") and "Applications" in l for l in r7.stdout.splitlines()),
              "macOS: …and an app that is its own Python is ok")
        print("PASS" if failures == 0 else f"{failures} FAILED")
        return 1 if failures else 0

    # 4. shell.json: a plugin counts as on in plugins[] or as a widget in the
    # bar's layout (2026-11-20: the timer and the deadlines, bar widgets only,
    # were reported as not enabled).
    shell = cfg_dir / "omarchy" / "shell.json"
    shell.parent.mkdir(parents=True)
    shell.write_text(json.dumps({"plugins": [{"id": "longhand.page"}],
                                 "bar": {"layout": {"right": [{"id": "longhand.page"}, {"id": "longhand.deadline"},
                                                              {"id": "longhand.pomo"}]}}}))
    r4 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    check("ok   shell.json" in r4.stdout and "WARN bar" not in r4.stdout,
          f"bar widgets count as enabled ({[l for l in r4.stdout.splitlines() if 'shell.json' in l]})")
    # In plugins[] only (what tools/install wrote until 2026-11-29): on, but
    # the shell draws a widget only from bar.layout, so it is never seen.
    shell.write_text(json.dumps({"plugins": [{"id": "longhand.page"}, {"id": "longhand.pomo"}],
                                 "bar": {"layout": {"right": [{"id": "longhand.deadline"}]}}}))
    r4b = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    bar = [l for l in r4b.stdout.splitlines() if l.startswith("WARN bar")]
    check(bool(bar) and "longhand.page" in bar[0] and "longhand.pomo" in bar[0] and "longhand.deadline" not in bar[0]
          and "tools/install" in bar[0] and "ok   shell.json" not in r4b.stdout,
          f"switched on but not in the bar: named, with the fix ({bar})")
    shell.write_text(json.dumps({"plugins": [{"id": "longhand.page"}], "bar": {"layout": {"right": [{"id": "longhand.pomo"}]}}}))
    r5 = subprocess.run([sys.executable, str(DOCTOR)], env=base_env, capture_output=True, text=True)
    check("WARN shell.json" in r5.stdout and "longhand.deadline" in r5.stdout and "longhand.pomo" not in
          next(l for l in r5.stdout.splitlines() if "shell.json" in l), "…and one in neither is still named")

    # The page's window (linux/omarchy-window): the bar's seal and the keys
    # start it by longhand-window.
    check(any(l.startswith("ok") and "page window" in l for l in r5.stdout.splitlines()),
          "Omarchy: longhand-window found")
    no_window = tmp / "no-window-bin"
    no_window.mkdir()
    for name in os.listdir(bin_dir):
        if name != "longhand-window":
            (no_window / name).symlink_to(bin_dir / name)
    env = dict(base_env, PATH=f"{no_window}{os.pathsep}/usr/bin{os.pathsep}/bin", HOME=str(tmp / "no-window-home"))
    env.pop("LONGHAND_WINDOW", None)
    rw = subprocess.run([sys.executable, str(DOCTOR)], env=env, capture_output=True, text=True)
    missing = [l for l in rw.stdout.splitlines() if "page window" in l]
    check(rw.returncode == 1 and missing and missing[0].startswith("FAIL") and "tools/install" in missing[0],
          f"…and without it, a failure saying what puts it there ({missing})")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
