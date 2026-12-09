"""Longhand's macOS host and native integration:
- global keys (macos/mackeys.py & macos/hotkeys.py over Carbon RegisterEventHotKey);
- macOS palette under the theme's colors.toml (macos/palette.py);
- sounds & Focus/DND check (macos/play_sound.py);
- Unix-socket notifications (macos/notify.py);
- AppKit/Cocoa helpers (macos/cocoa.py);
- app bundle, .icns icon, LaunchAgent, and ~/.local/bin links (macos/shortcuts.py);
- qs_io.py macOS resolution and Main.qml loading offscreen.

Run: python3 tests/run_all.py macos_shell
"""
from __future__ import annotations

import json
import os
import pathlib
import plistlib
import socket
import subprocess
import sys
import tempfile
import threading

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures = 0


def check(cond, what):
    global failures
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        failures += 1


def main() -> int:
    if sys.platform != "darwin":
        print("skip: macOS host tests run on macOS only")
        return 0

    tmp = pathlib.Path(tempfile.mkdtemp(prefix="macos-shell-test-"))
    cfg = tmp / "config"
    state = tmp / "state"
    os.environ["XDG_CONFIG_HOME"] = str(cfg)
    os.environ["XDG_STATE_HOME"] = str(state)
    os.environ["QT_QPA_PLATFORM"] = "offscreen"

    sys.path.insert(0, str(ROOT / "windows"))
    sys.path.insert(0, str(ROOT / "macos"))

    # ------------------------------------------------------------ mackeys
    import mackeys
    check(mackeys.to_sheet("Ctrl+Opt+=") == "Alt+Super+=", "mackeys: Ctrl+Opt+= → Alt+Super+=")
    check(mackeys.to_sheet("Ctrl+Opt+\\") == "Alt+Super+\\", "mackeys: Ctrl+Opt+\\ → Alt+Super+\\")
    check(mackeys.to_sheet("Ctrl+Cmd+Shift+K") == "Ctrl+Shift+Super+K", "mackeys: Ctrl+Cmd+Shift+K → Ctrl+Shift+Super+K")
    check(mackeys.from_sheet("Alt+Super+=") == ("Ctrl+Opt+=", ""), "mackeys: Alt+Super+= → Ctrl+Opt+=")
    check(mackeys.from_sheet("Ctrl+K")[0] == "", "mackeys: rejects keys without physical Ctrl (Super)")
    check(mackeys.shown("Ctrl+Opt+=") == "Ctrl+Opt+=", "mackeys: shown formats Ctrl+Opt+=")
    check(mackeys.shown("Opt+Ctrl+p") == "Ctrl+Opt+P", "mackeys: shown normalizes modifier order and case")

    # Layout-aware symbol lookup (mock German layout where '=' is Shift+0, vk 0x1D).
    de_map = {"=": (mackeys.SHIFT_KEY, 0x1D), "\\": (mackeys.SHIFT_KEY | mackeys.OPT_KEY, 0x1A)}
    parsed_de = mackeys.parse("Ctrl+Opt+=", de_map)
    check(parsed_de == (mackeys.CTRL_KEY | mackeys.OPT_KEY | mackeys.SHIFT_KEY, 0x1D),
          f"mackeys: German layout '=' adds Shift and uses key 0 (got {parsed_de})")

    # The keypad is left out of the scan: its + is typed with no Shift, and
    # was found before the main row's Shift+= (2026-11-29).
    real = mackeys._scan_active_layout()
    if real:
        check(all(vk not in mackeys.KEYPAD for _, vk in real.values()),
              "mackeys: the active layout's map names no keypad key")
        check("+" not in real or real["+"][1] not in mackeys.KEYPAD,
              f"mackeys: + is the main row's ({real.get('+')})")
    else:
        print("skip the active layout: no Carbon layout here")

    # State, set, move-conflict, and persistence in macos-keys.json.
    st0 = mackeys.state()
    check(st0["owned"] and st0["wired"] and len(st0["actions"]) == 6, "mackeys: state lists all 6 actions as owned")
    st1 = mackeys.set_keys("page", ["Alt+Super+F9"])
    check(not st1.get("error") and next(a for a in st1["actions"] if a["id"] == "page")["keys"] == ["Alt+Super+F9"],
          "mackeys: set_keys writes custom key")
    check((cfg / "longhand" / "macos-keys.json").is_file(), "mackeys: persisted in macos-keys.json")
    st2 = mackeys.set_keys("alongside", ["Alt+Super+F9"])
    check(not st2.get("error") and "moved here from" in st2.get("note", ""),
          "mackeys: taking another action's key moves it cleanly")
    check(next(a for a in st2["actions"] if a["id"] == "page")["keys"] == [],
          "mackeys: previous owner loses the moved key")

    # macOS's own keys are refused, as System Settings → Keyboard Shortcuts
    # has them now: Carbon registers them for Longhand all the same, and
    # they never reach it (2026-11-29). A stand-in for its defaults: the
    # Spaces' keys on as they come, the input sources' turned off, Mission
    # Control moved to Ctrl+Opt+M.
    hot = tmp / "symbolichotkeys.plist"
    hot.write_bytes(plistlib.dumps({"AppleSymbolicHotKeys": {
        "60": {"enabled": False, "value": {"parameters": [32, 49, 262144], "type": "standard"}},
        "79": {"enabled": True},
        "32": {"enabled": True, "value": {"parameters": [109, 46, 262144 | 524288], "type": "standard"}},
        "118": {"enabled": True, "value": {"parameters": [65535, 18, 262144], "type": "standard"}},
    }}))
    os.environ["LONGHAND_SYMBOLIC_HOTKEYS"] = str(hot)
    try:
        own = mackeys.macos_keys()
        check(mackeys.macos_has("Ctrl+Left") == "moves to the Space on the left", "mackeys: Ctrl+Left is the Spaces'")
        check(mackeys.macos_has("Ctrl+Space") == "", "mackeys: an input source's key turned off is Longhand's to take")
        check(mackeys.macos_has("Ctrl+Opt+M") == "shows Mission Control" and mackeys.macos_has("Ctrl+Up") == "",
              "mackeys: a key moved in System Settings is refused where it went, not where it was")
        check(mackeys.macos_has("Ctrl+1") == "is a macOS shortcut" and mackeys.macos_has("Ctrl+Cmd+Q") == "locks the screen",
              f"mackeys: a desktop's key turned on, and the Apple menu's ({len(own)} known)")
        st_own = mackeys.set_keys("pomoSkip", ["Super+Left"])
        check("macOS's own" in st_own.get("error", "") and "Space on the left" in st_own["error"]
              and next(a for a in st_own["actions"] if a["id"] == "pomoSkip")["keys"] == ["Alt+Super+N"],
              f"mackeys: the keys sheet refuses it, saying why, and the old key stays ({st_own.get('error')})")
    finally:
        os.environ.pop("LONGHAND_SYMBOLIC_HOTKEYS", None)

    # Problems persistence & reporting.
    mackeys.keep_problems({"page": "Ctrl+Opt+= is taken by macOS or another program"})
    check("page" in mackeys.problems(), "mackeys: problems file round-trips")
    mackeys.keep_problems({})
    check(mackeys.problems() == {}, "mackeys: clearing problems removes the file")

    # CLI contract (state, adopt).
    r_state = subprocess.run([sys.executable, str(ROOT / "macos" / "mackeys.py"), "state"],
                             capture_output=True, text=True, env=dict(os.environ))
    check(r_state.returncode == 0 and json.loads(r_state.stdout)["owned"], "mackeys CLI: state returns JSON")

    # ------------------------------------------------------------ hotkeys (Carbon)
    import hotkeys as mac_hotkeys
    seen_hk = []
    hk = mac_hotkeys.Keys(lambda act: seen_hk.append(act))
    hk.register()
    check(hk.on and len(hk.held) >= 5, f"Carbon hotkeys: registered ({len(hk.held)} held, problems={hk.problems})")
    hk.close()
    check(not hk.on and not hk.held, "Carbon hotkeys: close releases all registrations cleanly")

    # ------------------------------------------------------------ palette
    import palette as mac_palette
    for dark in (False, True):
        th = mac_palette.theme(dark)
        check(th["background"] == mac_palette.GROUND[dark][0] and th["foreground"] == mac_palette.GROUND[dark][1],
              f"palette: {'dark' if dark else 'light'} ground and foreground match HIG")
        toml = mac_palette.colors_toml(dark)
        check('red = "#' in toml and 'blue = "#' in toml, f"palette: colors_toml({'dark' if dark else 'light'}) valid")

    # ------------------------------------------------------------ play_sound
    import play_sound as mac_sound
    dnd = tmp / "Assertions.json"
    os.environ["LONGHAND_DND_PATH"] = str(dnd)
    os.environ.pop("LONGHAND_SILENT", None)
    dnd.write_text(json.dumps({"data": [{"storeAssertionRecords": []}]}), encoding="utf-8")
    check(not mac_sound.silenced(), "play_sound: empty storeAssertionRecords is not silenced")
    dnd.write_text(json.dumps({"data": [{"storeAssertionRecords": [{"assertionDetails": {"assertionDetailsModeIdentifier": "dnd"}}]}]}),
                   encoding="utf-8")
    check(mac_sound.silenced(), "play_sound: active Focus/DND assertion silences sound")
    # One on a schedule stays in the file all day, on or not (2026-11-29).
    scheduled = {"assertionDetails": {"assertionDetailsModeIdentifier": "com.apple.donotdisturb.mode.default",
                                      "assertionDetailsLifetime": {"assertionDetailsLifetimeType": "schedule"}}}
    dnd.write_text(json.dumps({"data": [{"storeAssertionRecords": [scheduled]}]}), encoding="utf-8")
    check(not mac_sound.silenced(), "play_sound: a Focus kept on a schedule does not silence all day")
    play_log = tmp / "played.log"
    tick_wav = tmp / "tick.wav"
    os.environ["LONGHAND_PLAY_LOG"] = str(play_log)
    rc = mac_sound.main(["--volume", "0.6", tick_wav.as_uri()])
    check(rc == 0 and play_log.read_text(encoding="utf-8").strip() == str(tick_wav),
          "play_sound: LONGHAND_PLAY_LOG captures file:// URL path")
    play_log.unlink()
    rc = mac_sound.main(["--volume", "0.6", "--force", str(tick_wav)])
    check(rc == 0 and play_log.read_text(encoding="utf-8").strip() == str(tick_wav),
          "play_sound: --force is an option, not the file")
    os.environ.pop("LONGHAND_PLAY_LOG", None)
    # Asked for by hand (Settings' "hear it"), a sound plays in a Focus too;
    # LONGHAND_SILENT still silences it.
    dnd.write_text(json.dumps({"data": [{"storeAssertionRecords": [{"assertionDetails": {}}]}]}), encoding="utf-8")
    heard_player = []
    real_run = mac_sound.subprocess.run
    mac_sound.subprocess.run = lambda argv, **kw: heard_player.append(argv) or subprocess.CompletedProcess(argv, 0)
    try:
        mac_sound.main([str(tick_wav)])
        check(heard_player == [], "play_sound: a tick in a Focus is not played")
        mac_sound.main(["--force", str(tick_wav)])
        check(len(heard_player) == 1 and heard_player[0][-1] == str(tick_wav), "play_sound: --force plays in a Focus")
        os.environ["LONGHAND_SILENT"] = "1"
        mac_sound.main(["--force", str(tick_wav)])
        check(len(heard_player) == 1, "play_sound: LONGHAND_SILENT silences even --force")
    finally:
        os.environ.pop("LONGHAND_SILENT", None)
        mac_sound.subprocess.run = real_run

    # ------------------------------------------------------------ notify (Unix socket)
    import notify as mac_notify
    sock_path = mac_notify.instance_name()
    sock_p = pathlib.Path(sock_path)
    own = sock_p.parent.parts[-3:] == ("Library", "Caches", "Longhand")
    check(sock_p.name.startswith("longhand-") and sock_p.suffix == ".sock" and len(sock_path.encode()) < 100
          and (own or f"longhand-{os.getuid()}-" in sock_p.name),
          f"notify: stable short socket path, in the person's own folder unless too long for one ({sock_path})")
    if own:
        check(sock_p.parent.stat().st_mode & 0o077 == 0, "notify: …a folder only its owner may enter")
    if os.path.exists(sock_path):
        os.unlink(sock_path)
    check(not mac_notify.to_longhand("Pomodoro", "done"), "notify: False when no host socket exists")

    got_msg = []
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(sock_path)
    srv.listen(1)

    def _serve():
        conn, _ = srv.accept()
        with conn:
            got_msg.append(conn.recv(4096).decode("utf-8"))

    t = threading.Thread(target=_serve, daemon=True)
    t.start()
    sent = mac_notify.to_longhand("Pomodoro", "Focus done")
    t.join(timeout=2)
    srv.close()
    os.unlink(sock_path)
    check(sent and json.loads(got_msg[0]) == {"do": "notify", "title": "Pomodoro", "body": "Focus done"},
          "notify: delivers JSON payload over Unix domain socket")

    # ------------------------------------------------------------ cocoa
    import cocoa
    check(cocoa.is_dark("#1e1e1e") and not cocoa.is_dark("#ffffff"), "cocoa: is_dark luminance classification")
    check(not cocoa.paint_title_bar(None, "#1e1e1e", "#f5f5f7"), "cocoa: None window is a safe no-op")

    # ------------------------------------------------------------ shortcuts (.app, .icns, LaunchAgent, bin links)
    import shortcuts as mac_shortcuts
    # The login shell's PATH reaches the app and the LaunchAgent (nvm's
    # node, bun's, …); here a stand-in, never the person's own shell.
    os.environ["LONGHAND_LOGIN_PATH"] = "/opt/fake-nvm/bin:/usr/bin:relative/skipped"
    os.environ["LONGHAND_APPS_DIR"] = str(tmp / "Applications")
    os.environ["LONGHAND_LAUNCH_AGENTS"] = str(tmp / "LaunchAgents")
    os.environ["LONGHAND_BIN"] = str(tmp / "local-bin")

    rc_inst = mac_shortcuts.install(with_autostart=True, with_path=True)
    check(rc_inst == 0, "shortcuts: install exits 0")
    bundle = tmp / "Applications" / "Longhand.app"
    plist_file = bundle / "Contents" / "Info.plist"
    icns_file = bundle / "Contents" / "Resources" / "longhand.icns"
    exe_file = bundle / "Contents" / "MacOS" / "Longhand"
    check(plist_file.is_file() and plistlib.loads(plist_file.read_bytes())["CFBundleIdentifier"] == "org.longhand.app",
          "shortcuts: Longhand.app Info.plist written")
    check(icns_file.is_file() and mac_shortcuts.icns_sizes(icns_file) == [16, 32, 64, 128, 256, 512, 1024],
          f"shortcuts: longhand.icns contains all 7 macOS sizes ({mac_shortcuts.icns_sizes(icns_file)})")
    check(exe_file.is_file() and os.access(exe_file, os.X_OK), "shortcuts: app launcher executable created")
    # Its executable is its own Python (macOS gives notifications only to
    # the bundle's own executable), started by its environment — unless this
    # interpreter is a framework build (Homebrew / python.org), which leaves
    # Longhand.app as a wrapper script.
    info = plistlib.loads(plist_file.read_bytes())
    res = bundle / "Contents" / "Resources"
    env = info.get("LSEnvironment") or {}
    check(info.get("LonghandVenv") == sys.prefix, "shortcuts: Info.plist names the venv it was made from")
    check("NSAppSleepDisabled" not in info, "shortcuts: Info.plist lets macOS nap it while no session runs")
    check("Downloads" in info.get("NSDownloadsFolderUsageDescription", "")
          and "Documents" in info.get("NSDocumentsFolderUsageDescription", ""),
          "shortcuts: Info.plist says why it asks for Downloads and Documents")
    import tomllib
    with open(ROOT / "macos" / "pyproject.toml", "rb") as f:
        own_version = tomllib.load(f)["project"]["version"]
    check(info.get("CFBundleShortVersionString") == mac_shortcuts.version()
          and (mac_shortcuts.version() == own_version or (ROOT / "RELEASE").is_file()),
          f"shortcuts: Info.plist's version is Longhand's ({info.get('CFBundleShortVersionString')}), not a fixed 0.1.0")
    types = {t for d in info.get("CFBundleDocumentTypes") or [] for t in d.get("LSItemContentTypes") or []}
    check({"com.adobe.pdf", "net.daringfireball.markdown"} <= types
          and all(d.get("LSHandlerRank") == "Alternate" for d in info.get("CFBundleDocumentTypes") or []),
          f"shortcuts: it opens PDFs and Markdown notes, never as their default app ({sorted(types)})")
    check('-r=designated => identifier "org.longhand.app"' in mac_shortcuts.sign_argv("codesign", bundle),
          "shortcuts: signed with the identifier as its requirement")
    if mac_shortcuts.framework_build():
        check(exe_file.read_bytes()[:2] == b"#!" and not mac_shortcuts.app_runs_own_python(),
              "shortcuts: framework Python leaves the app a wrapper script")
        check(not env, f"shortcuts: wrapper app has no LSEnvironment ({sorted(env)})")
        started = subprocess.run([str(exe_file), "--help"], capture_output=True, text=True, timeout=120)
        check(started.returncode == 0 and "usage: longhand" in started.stdout,
              f"shortcuts: wrapper app boots Longhand ({started.returncode} {started.stdout[:80]!r} {started.stderr[-300:]})")
        check("/opt/fake-nvm/bin" in exe_file.read_text(encoding="utf-8"), "shortcuts: wrapper carries login PATH")
    else:
        check(exe_file.read_bytes()[:2] != b"#!" and mac_shortcuts.app_runs_own_python(),
              "shortcuts: the app's executable is its own Python, not a script")
        check((res / "boot.py").is_file() and (res / "sitecustomize.py").is_file() and (res / "done.wav").is_file(),
              "shortcuts: boot.py, sitecustomize.py and the bell in Resources")
        check(not (res / "__pycache__").exists(), "shortcuts: no bytecode left in the bundle to break its seal")
        check(env.get("LONGHAND_APP") == "1" and env.get("PYTHONPATH") == str(res) and env.get("PYTHONHOME"),
              f"shortcuts: Info.plist starts it (LSEnvironment {sorted(env)})")
        # Started as macOS starts it: no arguments, the environment, the args as LONGHAND_ARGS.
        started = subprocess.run([str(exe_file)], capture_output=True, text=True, timeout=120,
                                 env={**os.environ, **env, "LONGHAND_ARGS": '["--help"]'})
        check(started.returncode == 0 and "usage: longhand" in started.stdout,
              f"shortcuts: the app's Python boots Longhand ({started.returncode} {started.stdout[:80]!r} {started.stderr[-300:]})")
        if sys.platform == "darwin":
            v = subprocess.run(["codesign", "--verify", "--deep", "--strict", str(bundle)], capture_output=True, text=True)
            check(v.returncode == 0, f"shortcuts: the bundle is signed, and still is after a start ({v.stderr.strip()})")
            ident = subprocess.run(["codesign", "-dv", str(bundle)], capture_output=True, text=True).stderr
            check("Identifier=org.longhand.app" in ident, "shortcuts: signed as org.longhand.app")
            # The designated requirement is the identifier, not the code's
            # hash: a reinstall with Info.plist changed (the login PATH) is
            # the same app to macOS, and its answers stay (2026-11-29).
            req = subprocess.run(["codesign", "-d", "-r-", str(bundle)], capture_output=True, text=True)
            check('designated => identifier "org.longhand.app"' in req.stdout + req.stderr
                  and "cdhash" not in req.stdout + req.stderr,
                  f"shortcuts: its designated requirement is its identifier ({(req.stdout + req.stderr).strip()[-160:]})")
        # The bell in the bundle rings at the 0.6 it rings at elsewhere (a
        # notification's sound has no volume of its own).
        import array
        import wave

        def peak(path):
            with wave.open(str(path), "rb") as w:
                return max(abs(v) for v in array.array("h", w.readframes(w.getnframes())))
        loud, soft = peak(ROOT / "sounds" / "done.wav"), peak(res / "done.wav")
        check(loud > 0 and abs(soft - int(loud * 0.6)) <= 1, f"shortcuts: the bundle's bell is at 0.6 ({soft} of {loud})")
        check(not mac_shortcuts.app_python_gone(), "shortcuts: the app's Python is there")
        check("/opt/fake-nvm/bin" in env.get("PATH", ""), "shortcuts: and the app's (LSEnvironment)")
    agent_plist = tmp / "LaunchAgents" / "org.longhand.agent.plist"
    check(agent_plist.is_file() and "--tray" in mac_shortcuts.autostart(), "shortcuts: LaunchAgent plist starts --tray")
    agent = plistlib.loads(agent_plist.read_bytes())
    log_file = tmp / "Logs" / "Longhand" / "longhand.log"
    check(agent.get("StandardErrorPath") == str(log_file) and agent.get("StandardOutPath") == str(log_file)
          and log_file.parent.is_dir(), f"shortcuts: at login what it says goes to a log ({agent.get('StandardErrorPath')})")
    check(agent.get("AssociatedBundleIdentifiers") == ["org.longhand.app"],
          "shortcuts: Login Items names it Longhand (AssociatedBundleIdentifiers)")
    if not mac_shortcuts.framework_build():
        check(agent["ProgramArguments"] == [str(exe_file)] and agent["EnvironmentVariables"].get("LONGHAND_ARGS") == '["--tray"]',
              f"shortcuts: at login it is the app itself ({agent['ProgramArguments']})")
    agent_path = plistlib.loads(agent_plist.read_bytes())["EnvironmentVariables"]["PATH"].split(":")
    check("/opt/fake-nvm/bin" in agent_path and agent_path.index("/opt/fake-nvm/bin") < agent_path.index("/usr/bin"),
          f"shortcuts: the login shell's PATH is the LaunchAgent's, before the system's ({agent_path})")
    # The shell asked as it is: a login shell, its PATH read from its own line.
    fake_shell = tmp / "fake-shell"
    # It runs the line it is given (-l -i -c LINE), with a PATH of its own.
    fake_shell.write_text("#!/bin/sh\necho 'welcome!'\nshift 3\nPATH='/a/b:/c:rel' exec /bin/sh -c \"$1\"\n",
                          encoding="utf-8")
    fake_shell.chmod(0o755)
    saved = {k: os.environ.get(k) for k in ("LONGHAND_LOGIN_PATH", "SHELL")}
    os.environ.pop("LONGHAND_LOGIN_PATH")
    os.environ["SHELL"] = str(fake_shell)
    mac_shortcuts._shell_path.cache_clear()
    check(mac_shortcuts.login_path() == ["/a/b", "/c"], f"shortcuts: login_path reads the shell's PATH ({mac_shortcuts.login_path()})")
    mac_shortcuts._shell_path.cache_clear()
    for k, v in saved.items():
        if v is None:
            os.environ.pop(k, None)
        else:
            os.environ[k] = v
    check((tmp / "local-bin" / "longhand").is_symlink() and (tmp / "local-bin" / "pomo").is_symlink(),
          "shortcuts: CLI commands linked into bin_dir")

    # The app's Python upgraded away: the doctor says so.
    if not mac_shortcuts.framework_build():
        moved = dict(info)
        moved["LSEnvironment"] = {**env, "PYTHONHOME": str(tmp / "gone-python")}
        plist_file.write_bytes(plistlib.dumps(moved))
        check(mac_shortcuts.app_python_gone() == str(tmp / "gone-python"), "shortcuts: a Python gone from under the app is named")
        plist_file.write_bytes(plistlib.dumps(info))

    # Uninstall quits the Longhand running before it takes its app away.
    asked_to_quit = []
    quit_sock = mac_notify.instance_name()
    if os.path.exists(quit_sock):
        os.unlink(quit_sock)
    qsrv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    qsrv.bind(quit_sock)
    qsrv.listen(1)

    def _quit_serve():
        conn, _ = qsrv.accept()
        with conn:
            asked_to_quit.append(conn.recv(4096).decode("utf-8"))
            asked_to_quit.append(bundle.exists())       # still there when it is told
        qsrv.close()
        os.unlink(quit_sock)                            # gone, as a Longhand that quit is
    tq = threading.Thread(target=_quit_serve, daemon=True)
    tq.start()
    rc_un = mac_shortcuts.uninstall(ask=False)
    tq.join(timeout=5)
    check(rc_un == 0 and not bundle.exists() and not agent_plist.exists() and not (tmp / "local-bin" / "longhand").exists(),
          "shortcuts: uninstall removes app bundle, LaunchAgent, and symlinks")
    check(asked_to_quit[:1] and json.loads(asked_to_quit[0]) == {"do": "quit"} and asked_to_quit[1] is True,
          f"shortcuts: uninstall quits the Longhand running first ({asked_to_quit})")

    # A framework build (Homebrew's python@3.x, python.org's) is not copied
    # into the app: its python3 starts Python.app, which macOS would see.
    os.environ["LONGHAND_FRAMEWORK_PYTHON"] = "1"
    os.environ["LONGHAND_APPS_DIR"] = str(tmp / "Applications-framework")
    try:
        mac_shortcuts.write_app_bundle()
        fw_exe = tmp / "Applications-framework" / "Longhand.app" / "Contents" / "MacOS" / "Longhand"
        check(fw_exe.read_bytes()[:2] == b"#!" and not mac_shortcuts.app_runs_own_python(),
              "shortcuts: a framework Python leaves the app a script")
    finally:
        os.environ.pop("LONGHAND_FRAMEWORK_PYTHON", None)
        os.environ["LONGHAND_APPS_DIR"] = str(tmp / "Applications")

    # ------------------------------------------------------------ qs_io & Main.qml
    import qs_io
    prog, args = qs_io.resolve(["python3", str(ROOT / "plugin-page" / "hyprkeys.py"), "state"])
    check(args[0].endswith("/macos/mackeys.py") and args[1:] == ["state"],
          f"qs_io: rewrites hyprkeys.py to macos/mackeys.py ({args})")
    prog, args = qs_io.resolve(["sh", "-c", "pw-play --volume=0.6 \"$0\" || paplay \"$0\"", str(tick_wav)])
    check(args[0].endswith("/macos/play_sound.py") and args[1:] == ["--force", str(tick_wav)],
          f"qs_io: rewrites pw-play sound line to macos/play_sound.py, asked by hand: --force ({args})")
    dnd_line = '[ "$(omarchy-shell notifications isDnd 2>/dev/null)" = on ] && exit 0; pw-play "$0" || paplay "$0"'
    prog, args = qs_io.resolve(["sh", "-c", dnd_line, str(tick_wav)])
    check(args[1:] == [str(tick_wav)], f"qs_io: a line that asks about Do Not Disturb is not forced ({args})")
    prog, args = qs_io.resolve(["pomo", "status"])
    check(args[0].endswith("/cli/pomo.py") and args[1:] == ["status"],
          f"qs_io: resolves pomo to cli/pomo.py ({args})")

    # Load Main.qml offscreen with PySide6 and check Host icon generation.
    from PySide6.QtCore import QUrl
    from PySide6.QtGui import QGuiApplication
    from PySide6.QtQml import QQmlAbstractUrlInterceptor, QQmlApplicationEngine

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication.instance() or QGuiApplication(sys.argv[:1])  # noqa: F841
    import host_api
    import qs_wayland  # noqa: F401

    seal_url = host_api.themed_icon("#1e1e1e", "#f5f5f7", "#409cff")
    seal_svg = pathlib.Path(QUrl(seal_url).toLocalFile()).read_text(encoding="utf-8")
    check("a2-open-cuts" in seal_svg and "#000000" in seal_svg and "#f5f5f7" not in seal_svg,
          "host_api: macOS menu bar seal is the a2-open-cuts mark, drawn black for a template image")
    glyph_url = host_api.tray_glyph("25", "accent", "#1e1e1e", "#f5f5f7", "#409cff", "#98989d", "#ff6961")
    glyph_svg = pathlib.Path(QUrl(glyph_url).toLocalFile()).read_text(encoding="utf-8")
    check("<rect " not in glyph_svg and "25" in glyph_svg,
          "host_api: macOS menu bar glyph renders transparent (no tile box)")
    check('fill="#000000"' in glyph_svg and "fill-opacity" not in glyph_svg,
          "host_api: a running timer's glyph is a solid template")
    faint = pathlib.Path(QUrl(host_api.tray_glyph("25", "muted", "#1e1e1e", "#f5f5f7", "#409cff", "#98989d", "#ff6961"))
                         .toLocalFile()).read_text(encoding="utf-8")
    check('fill-opacity="0.5"' in faint, "host_api: a paused one is half there")

    class Shared(QQmlAbstractUrlInterceptor):
        def intercept(self, url, kind):
            if url.isLocalFile() and url.fileName() == "Store.js" and "/plugin-deadline/" in url.path():
                return QUrl.fromLocalFile(str(ROOT / "plugin-page" / "Store.js"))
            return url

    warnings: list[str] = []
    engine = QQmlApplicationEngine()
    shared = Shared()
    engine.addUrlInterceptor(shared)
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.addImportPath(str(ROOT / "windows" / "shim"))
    ctx = engine.rootContext()
    ctx.setContextProperty("hostBridge", host_api.BRIDGE)
    ctx.setContextProperty("hostResident", False)
    ctx.setContextProperty("hostKeepAlive", True)
    engine.load(QUrl.fromLocalFile(str(ROOT / "windows" / "Main.qml")))
    check(bool(engine.rootObjects()), f"Main.qml loads cleanly on macOS (warnings={warnings})")
    # The menu bar items: no menu handed to macOS (it would open on a left
    # click, over the card), template pictures.
    if engine.rootObjects():
        from PySide6.QtCore import QObject
        root = engine.rootObjects()[0]
        trays = [o for o in root.findChildren(QObject) if "SystemTrayIcon" in o.metaObject().className()]
        check(len(trays) == 3, f"Main.qml: three menu bar items ({len(trays)})")
        from PySide6.QtQml import QQmlExpression

        def said(obj, js):
            value, bad = QQmlExpression(engine.contextForObject(obj) or engine.rootContext(), obj, js).evaluate()
            return None if bad else value
        check([said(t, "menu === null") for t in trays] == [True] * 3,
              "Main.qml: no menu handed to a menu bar item on macOS")
        check([said(t, "icon.mask") for t in trays] == [True] * 3, "Main.qml: menu bar pictures are template images")
        # The Mac's menus say the page's own keys, in Qt's words (Super is Meta).
        check(said(root, 'keyOf("pin")') == "Ctrl+Meta+F" and said(root, 'keyOf("settings")') == "Ctrl+,",
              f"Main.qml: the menus' keys are the page's ({said(root, 'keyOf(\"pin\")')})")
        # The tray's menus say a global key in the line, in the Mac's
        # glyphs (a tab made it a key equivalent macOS could not read).
        check(said(root, 'macGlyphs("Ctrl+Opt+\\\\")') == "⌃⌥\\" and said(root, 'macGlyphs("Ctrl+Opt+Shift+P")') == "⌃⌥⇧P"
              and said(root, 'macGlyphs("Ctrl+Cmd+Left")') == "⌃⌘←",
              f"Main.qml: a key in a Mac's glyphs ({said(root, 'macGlyphs(\"Ctrl+Opt+Shift+P\")')})")
        # Find's next and previous in the Edit menu: their modified keys, not Enter.
        check(said(root, 'macKey("findNext")') == "Ctrl+G" and said(root, 'macKey("findPrev")') == "Ctrl+Shift+G",
              f"Main.qml: Find Next is Cmd+G ({said(root, 'macKey(\"findNext\")')})")
        # What is asked before the config is read is kept, every one, in
        # order (a file opened with "Open With" as Longhand starts).
        check(said(root, 'configRead = false, waiting = [], open("{\\"open\\":\\"/x.pdf\\"}"), open("{}"), waiting.length') == 2,
              f"Main.qml: two asked before the config, two kept ({said(root, 'JSON.stringify(waiting)')})")
        said(root, "waiting = [], configRead = true")
        # Reduce Motion and Increase Contrast, as the person set them, reach the shell's Style.
        check(said(root, "typeof Commons.Style.reduceMotion === 'boolean' && typeof Commons.Style.increaseContrast === 'boolean'"),
              "Main.qml: Style says Reduce Motion and Increase Contrast")
        import cocoa as cocoa_probe
        opts = cocoa_probe.display_options()
        check(said(root, "Commons.Style.reduceMotion") == opts["reduceMotion"]
              and said(root, "Commons.Style.increaseContrast") == opts["increaseContrast"],
              f"Main.qml: …as macOS says them ({opts})")
        # The timer's own menu bar item: a symbol alone while idle.
        check(said(root, "timerItem[0]") == "" and said(root, "timerItem[1]") == "timer",
              f"Main.qml: the idle timer is its symbol alone ({said(root, 'JSON.stringify(timerItem)')})")
    del engine

    # ------------------------------------------------------------ one Longhand
    # The Longhand started at login (`--tray`) imports qs_io, which puts
    # windows/ back in front of sys.path, before it listens; a `longhand`
    # run after it asks before importing anything. Both must name the same
    # socket, or the second starts a Longhand of its own (2026-11-28).
    probe = (
        f"import sys; sys.path.insert(0, {str(ROOT / 'windows')!r});"
        "import longhand_host; asked = longhand_host.instance_name();"
        "import qs_io; listened = longhand_host.instance_name();"
        "import notify; print(asked); print(listened); print(notify.__file__)"
    )
    r = subprocess.run([sys.executable, "-c", probe], cwd=str(tmp), capture_output=True, text=True,
                       env={**os.environ, "QT_QPA_PLATFORM": "offscreen"}, timeout=60)
    lines = r.stdout.split()
    check(r.returncode == 0 and len(lines) == 3, f"one Longhand: the probe runs ({r.stderr.strip()[-300:]})")
    if len(lines) == 3:
        check(lines[0] == lines[1], f"one Longhand: asking and listening name one socket ({lines[0]} / {lines[1]})")
        name = os.path.basename(lines[1])
        own = pathlib.Path(lines[1]).parent.parts[-3:] == ("Library", "Caches", "Longhand")
        check(os.path.isabs(lines[1]) and name.startswith("longhand-" if own else f"longhand-{os.getuid()}-")
              and lines[1].endswith(".sock"),
              f"one Longhand: the socket is macOS's own, a full path ({lines[1]})")
        check(lines[2].replace("\\", "/").endswith("windows/notify.py"),
              "one Longhand: the probe did hit the shadowing (a plain `import notify` is Windows' after qs_io)")

    # ------------------------------------------------------------ the Dock's click
    # cocoa.on_reopen hears AppKit's reopen (the Dock's icon clicked) and
    # still gives Qt's own answer. Run in a cocoa app of its own: no window
    # is made or brought forward.
    reopen = (
        "import ctypes, sys\n"
        f"sys.path.insert(0, {str(ROOT / 'macos')!r})\n"
        "from PySide6.QtGui import QGuiApplication\n"
        "app = QGuiApplication([])\n"
        "import cocoa\n"
        "if app.platformName() != 'cocoa':\n"
        "    print('skip'); sys.exit(0)\n"
        "heard = []\n"
        "print(cocoa.on_reopen(lambda: heard.append(1)))\n"
        "ns_app = cocoa._msg(ctypes.c_void_p)(cocoa._cls(b'NSApplication'), cocoa._sel(b'sharedApplication'))\n"
        "delegate = cocoa._msg(ctypes.c_void_p)(ns_app, cocoa._sel(b'delegate'))\n"
        "sel = cocoa._sel(b'applicationShouldHandleReopen:hasVisibleWindows:')\n"
        "print(cocoa._msg(ctypes.c_bool, ctypes.c_void_p, ctypes.c_bool)(delegate, sel, ns_app, False))\n"
        "print(len(heard))\n"
    )
    env = {k: v for k, v in os.environ.items() if k != "QT_QPA_PLATFORM"}
    r = subprocess.run([sys.executable, "-c", reopen], cwd=str(tmp), capture_output=True, text=True, env=env, timeout=60)
    got = r.stdout.split()
    if got[:1] == ["skip"]:
        print("skip the Dock's click: no cocoa platform here")
    else:
        check(got == ["True", "True", "1"], f"cocoa.on_reopen: the Dock's click is heard once, Qt still answers ({got} {r.stderr.strip()[-200:]})")

    # ------------------------------------------------------------ the windows' frames
    # On real NSWindows, made and never shown: the overlay stays when
    # another app comes to the front (AppKit hides a Qt tool window then),
    # the page's title is not drawn over its paper, a card's shadow is
    # drawn again for its new size.
    frames = (
        "import ctypes, sys, json\n"
        f"sys.path.insert(0, {str(ROOT / 'macos')!r})\n"
        "from PySide6.QtGui import QGuiApplication, QWindow\n"
        "from PySide6.QtCore import Qt\n"
        "app = QGuiApplication([])\n"
        "import cocoa\n"
        "if app.platformName() != 'cocoa':\n"
        "    print('skip'); sys.exit(0)\n"
        "m, sel = cocoa._msg, cocoa._sel\n"
        "tool = QWindow(); tool.setFlags(Qt.Tool | Qt.FramelessWindowHint); tool.create()\n"
        "page = QWindow(); page.create()\n"
        "out = [cocoa.configure_overlay(tool), cocoa.configure_popup(tool), cocoa.paint_title_bar(page, '#f7f3ea', '#222222')]\n"
        "out.append(bool(m(ctypes.c_bool)(cocoa.native_window(tool), sel(b'hidesOnDeactivate'))))\n"
        "out.append(m(ctypes.c_long)(cocoa.native_window(page), sel(b'titleVisibility')))\n"
        "print(json.dumps(out))\n"
    )
    r = subprocess.run([sys.executable, "-c", frames], cwd=str(tmp), capture_output=True, text=True, env=env, timeout=60)
    if r.stdout.strip() == "skip":
        print("skip the windows' frames: no cocoa platform here")
    else:
        check(r.stdout.strip() == "[true, true, true, false, 1]",
              f"cocoa: the overlay stays, the title is not drawn ({r.stdout.strip()} {r.stderr.strip()[-200:]})")

    # ------------------------------------------------------------ the menu bar's own items
    # The timer and the deadlines as macOS's own status items: words, a
    # symbol, dimmed, a tip; a click heard as Longhand's (macos/statusbar.py).
    items_probe = (
        "import ctypes, sys, json\n"
        f"sys.path.insert(0, {str(ROOT / 'macos')!r})\n"
        "from PySide6.QtGui import QGuiApplication\n"
        "app = QGuiApplication([])\n"
        "import cocoa, statusbar\n"
        "if app.platformName() != 'cocoa':\n"
        "    print('skip'); sys.exit(0)\n"
        "heard = []\n"
        "items = statusbar.Items(lambda w, r: heard.append([w, r]))\n"
        "m, sel = cocoa._msg, cocoa._sel\n"
        "out = [items.show('timer', '24:59', 'timer', tip='Longhand timer'), items.show('deadlines', 'late', 'calendar', urgent=True)]\n"
        "b = items.buttons['timer']\n"
        "out.append(cocoa.text(m(ctypes.c_void_p)(b, sel(b'title'))))\n"
        "out.append(cocoa.text(m(ctypes.c_void_p)(b, sel(b'toolTip'))))\n"
        "out.append(bool(m(ctypes.c_void_p)(b, sel(b'image'))))\n"
        "items.show('timer', '24:59', 'timer', faded=True, tip='Longhand timer')\n"
        "out.append(bool(m(ctypes.c_bool)(b, sel(b'appearsDisabled'))))\n"
        "m(None, ctypes.c_void_p)(b, sel(b'performClick:'), None)\n"
        "out.append(heard)\n"
        "items.close()\n"
        "print(json.dumps(out))\n"
    )
    r = subprocess.run([sys.executable, "-c", items_probe], cwd=str(tmp), capture_output=True, text=True, env=env, timeout=60)
    if r.stdout.strip() == "skip":
        print("skip the menu bar's own items: no cocoa platform here")
    else:
        check(r.stdout.strip() == '[true, true, "24:59", "Longhand timer", true, true, [["timer", false]]]',
              f"statusbar: the timer says its minutes, dims, and its click is heard ({r.stdout.strip()} {r.stderr.strip()[-200:]})")

    # ------------------------------------------------------------ a notification, said
    # Run as the venv's Python (no bundle, no notification centre), the
    # running Longhand says pomo's notifications by osascript, and rings
    # the bell they bring by afplay (2026-11-28, 2026-11-29).
    said_probe = (
        "import sys, threading\n"
        f"sys.path.insert(0, {str(ROOT / 'windows')!r})\n"
        "import longhand_host\n"
        "notify = longhand_host.mac_module('notify')\n"
        "heard = []\n"
        "notify.osascript_notify = lambda t, b: heard.append((t, b))\n"
        "notify.ring = lambda s: heard.append(('ring', s))\n"
        "class Bridge:\n"
        "    class notifyRequested:\n"
        "        @staticmethod\n"
        "        def emit(*a): heard.append(('tray',) + a)\n"
        "longhand_host.say(Bridge, 'Pomodoro', 'Break over')\n"
        "longhand_host.say(Bridge, 'Pomodoro', 'Focus done', '/x/done.wav')\n"
        "for t in threading.enumerate():\n"
        "    if t is not threading.current_thread(): t.join(5)\n"
        "print(heard)\n"
    )
    r = subprocess.run([sys.executable, "-c", said_probe], cwd=str(tmp), capture_output=True, text=True,
                       env={**os.environ, "QT_QPA_PLATFORM": "offscreen"}, timeout=60)
    check(r.stdout.strip() == "[('Pomodoro', 'Break over'), ('Pomodoro', 'Focus done'), ('ring', '/x/done.wav')]",
          f"say: a notification goes to macOS, not to the tray ({r.stdout.strip()} {r.stderr.strip()[-200:]})")

    # pomo's bell goes with its notification, to the running Longhand.
    got_bell = []
    if os.path.exists(sock_path):
        os.unlink(sock_path)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(sock_path)
    srv.listen(1)

    def _serve_bell():
        conn, _ = srv.accept()
        with conn:
            got_bell.append(conn.recv(4096).decode("utf-8"))
    t = threading.Thread(target=_serve_bell, daemon=True)
    t.start()
    rc = mac_notify.main(["--sound", "/x/done.wav", "Pomodoro", "Focus done"])
    t.join(timeout=2)
    srv.close()
    os.unlink(sock_path)
    check(rc == 0 and json.loads(got_bell[0]).get("sound") == "/x/done.wav",
          f"notify: --sound goes with the notification to Longhand ({got_bell})")
    # One identifier for each kind: the session after replaces the one before
    # in Notification Centre instead of piling up beside it.
    import usernotify as un_ids
    check(un_ids.request_id("Pomodoro") == un_ids.request_id("Pomodoro") == "longhand-pomodoro"
          and un_ids.request_id("Longhand") != un_ids.request_id("Pomodoro"),
          f"usernotify: one id per kind ({un_ids.request_id('Pomodoro')})")
    # Without a bundle there is no centre: the caller says it otherwise.
    un_probe = (f"import sys; sys.path.insert(0, {str(ROOT / 'macos')!r}); import usernotify; "
                "print(usernotify.available())")
    r = subprocess.run([sys.executable, "-c", un_probe], capture_output=True, text=True, timeout=60)
    check(r.stdout.strip() == "False", f"usernotify: not available to the venv's Python ({r.stdout.strip()} {r.stderr[-200:]})")

    # In front, a notification still rings (its sound in the options), and
    # refused, no banner comes as Script Editor's: only the bell.
    sys.path.insert(0, str(ROOT / "macos"))
    import usernotify
    check(usernotify.PRESENT & (1 << 1), "usernotify: shown in front with its sound")
    refused_probe = (
        "import sys, threading, types\n"
        f"sys.path.insert(0, {str(ROOT / 'windows')!r})\n"
        "import longhand_host\n"
        "notify = longhand_host.mac_module('notify')\n"
        "heard = []\n"
        "notify.osascript_notify = lambda t, b: heard.append((t, b))\n"
        "notify.ring = lambda s: heard.append(('ring', s))\n"
        "un = types.SimpleNamespace(available=lambda: True,\n"
        "    post=lambda t, b, sound='', otherwise=None, refused=None: (refused(), True)[1])\n"
        "sys.modules['longhand_macos_usernotify'] = un\n"
        "longhand_host.say(None, 'Pomodoro', 'Focus done', '/x/done.wav')\n"
        "print(heard)\n"
    )
    r = subprocess.run([sys.executable, "-c", refused_probe], cwd=str(tmp), capture_output=True, text=True,
                       env={**os.environ, "QT_QPA_PLATFORM": "offscreen"}, timeout=60)
    check(r.stdout.strip() == "[('ring', '/x/done.wav')]",
          f"say: notifications refused, the bell alone ({r.stdout.strip()} {r.stderr.strip()[-200:]})")

    # A second `longhand` (or `longhand quit`) tells the running one over
    # its socket before Qt makes an app of its own (a Dock icon).
    told = []
    if os.path.exists(sock_path):
        os.unlink(sock_path)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(sock_path)
    srv.listen(1)

    def _serve_told():
        conn, _ = srv.accept()
        with conn:
            told.append(conn.recv(4096).decode("utf-8"))
    t = threading.Thread(target=_serve_told, daemon=True)
    t.start()
    sys.path.insert(0, str(ROOT / "windows"))
    import longhand_host
    sent = longhand_host.tell_running_mac({"do": "quit"})
    t.join(timeout=2)
    srv.close()
    os.unlink(sock_path)
    check(sent and json.loads(told[0]) == {"do": "quit"}, f"longhand_host: told over the socket without Qt ({told})")
    check(not longhand_host.tell_running_mac({"do": "quit"}), "longhand_host: none running, none told")
    r = subprocess.run([sys.executable, str(ROOT / "windows" / "longhand_host.py"), "quit"], cwd=str(tmp),
                       capture_output=True, text=True, timeout=60, env={**os.environ, "LONGHAND_NO_APP": "1"})
    check(r.returncode == 0, f"longhand quit with none running ends at once ({r.returncode} {r.stderr[-200:]})")

    # From a terminal into the app: the app's PATH first, then what the
    # terminal has that it has not.
    import longhand_launch
    saved_path = os.environ.get("PATH", "")
    os.environ["PATH"] = "/terminal/new:/usr/bin"
    try:
        merged = longhand_launch.app_environment({"PATH": "/venv/bin:/usr/bin", "LONGHAND_APP": "1"}, ["--tray"])
    finally:
        os.environ["PATH"] = saved_path
    check(merged["PATH"] == "/venv/bin:/usr/bin:/terminal/new" and merged["LONGHAND_ARGS"] == '["--tray"]',
          f"longhand_launch: one PATH, the app's first ({merged['PATH']})")
    # …opened by LaunchServices and not exec'd: the terminal gets its prompt
    # back, and its tab closed does not quit Longhand (2026-11-29).
    kept = {k: os.environ.get(k) for k in ("PATH", "LONGHAND_LOGS", "LONGHAND_SANDBOXED_BY", "HOMEBREW_PREFIX")}
    os.environ.update(PATH="/terminal/new:/usr/bin", LONGHAND_LOGS=str(tmp / "logs"),
                      LONGHAND_SANDBOXED_BY="test", HOMEBREW_PREFIX="/opt/homebrew")
    try:
        argv = longhand_launch.open_argv(pathlib.Path("/Apps/Longhand.app"), {"PATH": "/venv/bin:/usr/bin", "LONGHAND_APP": "1"},
                                         ["--sandbox", "try", "timer"], "/Users/someone/work")
    finally:
        for k, v in kept.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
    given = dict(a.split("=", 1) for a in argv[argv.index("-a") + 2:] if "=" in a and not a.startswith("/"))
    check(argv[:4] == ["/usr/bin/open", "-n", "-a", "/Apps/Longhand.app"], f"longhand_launch: `open -n -a` the app ({argv[:4]})")
    check(json.loads(given.get("LONGHAND_ARGS", "[]")) == ["--sandbox", "/Users/someone/work/try", "timer"],
          f"longhand_launch: the arguments, a path made whole (the app starts in /) ({given.get('LONGHAND_ARGS')})")
    check(given.get("PATH") == "/venv/bin:/usr/bin:/terminal/new" and given.get("LONGHAND_SANDBOXED_BY") == "test"
          and "HOMEBREW_PREFIX" not in given and "LONGHAND_APP" not in given,
          f"longhand_launch: the PATH and what says where Longhand's files are, nothing else ({sorted(given)})")
    check(argv[-4:] == ["--stdout", str(tmp / "logs" / "longhand.log"), "--stderr", str(tmp / "logs" / "longhand.log")],
          "longhand_launch: what it says goes to the log, as at login")
    r = subprocess.run([sys.executable, "-c", "import os, sys; sys.path.insert(0, %r); import longhand_launch; "
                        "longhand_launch.through_app(); print('returned')" % str(ROOT / "macos")],
                       capture_output=True, text=True, timeout=60,
                       env={**os.environ, "LONGHAND_APPS_DIR": str(tmp / "no-apps")})
    check(r.stdout.strip() == "returned", f"longhand_launch: with no app made from this venv, Longhand runs here ({r.stderr[-200:]})")

    # The doctor finds Antigravity's sign-in in the login Keychain.
    import importlib.machinery
    import importlib.util
    loader = importlib.machinery.SourceFileLoader("longhand_doctor_probe", str(ROOT / "tools" / "doctor"))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    doctor = importlib.util.module_from_spec(spec)
    loader.exec_module(doctor)
    for found, level in (("1", "ok"), ("0", "warn")):
        os.environ["LONGHAND_KEYCHAIN_FOUND"] = found
        rows = doctor._route_ready("agy", {})
        check(rows and rows[0][0] == level and "Keychain" in rows[0][2], f"doctor: agy's sign-in in the Keychain ({rows})")
    os.environ.pop("LONGHAND_KEYCHAIN_FOUND", None)

    # No App Nap while a session runs, and back to nappable once it stops;
    # no keys handed back to an app Longhand never took them from.
    awake = (f"import sys; sys.path.insert(0, {str(ROOT / 'macos')!r}); import cocoa; "
             "print(cocoa.stay_awake(True), cocoa.stay_awake(True), cocoa.stay_awake(False), cocoa._activity[0], "
             "cocoa.stay_awake(True), cocoa.yield_focus())")
    r = subprocess.run([sys.executable, "-c", awake], cwd=str(tmp), capture_output=True, text=True, timeout=60,
                       env={**os.environ, "QT_QPA_PLATFORM": "offscreen"})
    check(r.stdout.split() == ["True", "True", "False", "0", "True", "False"],
          f"cocoa: stay_awake holds an activity, and lets it go ({r.stdout.strip()} {r.stderr[-200:]})")

    # ------------------------------------------------------------ SIGTERM
    # `launchctl bootout` and `kill` say SIGTERM: Longhand quits as Cmd+Q
    # does, through aboutToQuit, where what is typed is saved (2026-11-29).
    term = (
        "import os, signal, sys\n"
        f"sys.path.insert(0, {str(ROOT / 'windows')!r})\n"
        "from PySide6.QtGui import QGuiApplication\n"
        "from PySide6.QtCore import QTimer\n"
        "app = QGuiApplication([])\n"
        "import longhand_host\n"
        "held = longhand_host.quit_on_term(app)\n"
        "app.aboutToQuit.connect(lambda: print('saved', flush=True))\n"
        "QTimer.singleShot(300, lambda: os.kill(os.getpid(), signal.SIGTERM))\n"
        "QTimer.singleShot(5000, lambda: (print('ignored', flush=True), app.exit(3)))\n"
        "sys.exit(app.exec())\n"
    )
    r = subprocess.run([sys.executable, "-c", term], cwd=str(tmp), capture_output=True, text=True,
                       env={**os.environ, "QT_QPA_PLATFORM": "offscreen"}, timeout=60)
    check(r.returncode == 0 and r.stdout.split() == ["saved"],
          f"SIGTERM: Longhand quits through aboutToQuit ({r.returncode} {r.stdout.split()} {r.stderr.strip()[-200:]})")

    # ------------------------------------------------------------ the app's name
    # Longhand runs as the venv's Python: without cocoa.name_app the app
    # menu said "Quit python3.13" (2026-11-28).
    named = (
        "import ctypes, sys\n"
        f"sys.path.insert(0, {str(ROOT / 'macos')!r})\n"
        "import cocoa\n"
        "print(cocoa.name_app('Longhand'))\n"
        "from PySide6.QtGui import QGuiApplication\n"
        "from PySide6.QtCore import QTimer\n"
        "app = QGuiApplication([])\n"
        "if app.platformName() != 'cocoa':\n"
        "    print('skip'); sys.exit(0)\n"
        "m, sel = cocoa._msg, cocoa._sel\n"
        "def text(o): return (m(ctypes.c_char_p)(o, sel(b'UTF8String')) or b'').decode()\n"
        "def look():\n"
        "    ns = m(ctypes.c_void_p)(cocoa._cls(b'NSApplication'), sel(b'sharedApplication'))\n"
        "    menu = m(ctypes.c_void_p)(ns, sel(b'mainMenu'))\n"
        "    sub = m(ctypes.c_void_p)(m(ctypes.c_void_p, ctypes.c_long)(menu, sel(b'itemAtIndex:'), 0), sel(b'submenu'))\n"
        "    for i in range(m(ctypes.c_long)(sub, sel(b'numberOfItems'))):\n"
        "        print(repr(text(m(ctypes.c_void_p)(m(ctypes.c_void_p, ctypes.c_long)(sub, sel(b'itemAtIndex:'), i), sel(b'title')))))\n"
        "    app.quit()\n"
        "QTimer.singleShot(200, look)\n"
        "app.exec()\n"
    )
    r = subprocess.run([sys.executable, "-c", named], cwd=str(tmp), capture_output=True, text=True, env=env, timeout=60)
    got = r.stdout.splitlines()
    if got[1:2] == ["skip"]:
        print("skip the app's name: no cocoa platform here")
    else:
        check(got[:1] == ["True"] and "'Quit Longhand'" in got and "'Hide Longhand'" in got,
              f"cocoa.name_app: the app menu says Longhand ({got} {r.stderr.strip()[-200:]})")

    print("PASS" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
