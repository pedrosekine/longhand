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
    os.environ.pop("LONGHAND_PLAY_LOG", None)

    # ------------------------------------------------------------ notify (Unix socket)
    import notify as mac_notify
    sock_path = mac_notify.instance_name()
    sock_p = pathlib.Path(sock_path)
    check(sock_p.name.startswith("longhand-") and sock_p.suffix == ".sock" and len(sock_path) < 95,
          f"notify: stable short socket path ({sock_path})")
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
    # the bundle's own executable), started by its environment.
    info = plistlib.loads(plist_file.read_bytes())
    check(exe_file.read_bytes()[:2] != b"#!" and mac_shortcuts.app_runs_own_python(),
          "shortcuts: the app's executable is its own Python, not a script")
    res = bundle / "Contents" / "Resources"
    check((res / "boot.py").is_file() and (res / "sitecustomize.py").is_file() and (res / "done.wav").is_file(),
          "shortcuts: boot.py, sitecustomize.py and the bell in Resources")
    check(not (res / "__pycache__").exists(), "shortcuts: no bytecode left in the bundle to break its seal")
    env = info.get("LSEnvironment") or {}
    check(env.get("LONGHAND_APP") == "1" and env.get("PYTHONPATH") == str(res) and env.get("PYTHONHOME"),
          f"shortcuts: Info.plist starts it (LSEnvironment {sorted(env)})")
    check(info.get("LonghandVenv") == sys.prefix, "shortcuts: Info.plist names the venv it was made from")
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
    agent_plist = tmp / "LaunchAgents" / "org.longhand.agent.plist"
    check(agent_plist.is_file() and "--tray" in mac_shortcuts.autostart(), "shortcuts: LaunchAgent plist starts --tray")
    agent = plistlib.loads(agent_plist.read_bytes())
    check(agent["ProgramArguments"] == [str(exe_file)] and agent["EnvironmentVariables"].get("LONGHAND_ARGS") == '["--tray"]',
          f"shortcuts: at login it is the app itself ({agent['ProgramArguments']})")
    agent_path = plistlib.loads(agent_plist.read_bytes())["EnvironmentVariables"]["PATH"].split(":")
    check("/opt/fake-nvm/bin" in agent_path and agent_path.index("/opt/fake-nvm/bin") < agent_path.index("/usr/bin"),
          f"shortcuts: the login shell's PATH is the LaunchAgent's, before the system's ({agent_path})")
    check("/opt/fake-nvm/bin" in env.get("PATH", ""), "shortcuts: and the app's (LSEnvironment)")
    # The shell asked as it is: a login shell, its PATH read from its own line.
    fake_shell = tmp / "fake-shell"
    fake_shell.write_text("#!/bin/sh\necho 'welcome!'\nprintf '\\n__LONGHAND_PATH__%s\\n' '/a/b:/c:rel'\n", encoding="utf-8")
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

    rc_un = mac_shortcuts.uninstall()
    check(rc_un == 0 and not bundle.exists() and not agent_plist.exists() and not (tmp / "local-bin" / "longhand").exists(),
          "shortcuts: uninstall removes app bundle, LaunchAgent, and symlinks")

    # ------------------------------------------------------------ qs_io & Main.qml
    import qs_io
    prog, args = qs_io.resolve(["python3", str(ROOT / "plugin-page" / "hyprkeys.py"), "state"])
    check(args[0].endswith("/macos/mackeys.py") and args[1:] == ["state"],
          f"qs_io: rewrites hyprkeys.py to macos/mackeys.py ({args})")
    prog, args = qs_io.resolve(["sh", "-c", "pw-play --volume=0.6 \"$0\" || paplay \"$0\"", str(tick_wav)])
    check(args[0].endswith("/macos/play_sound.py") and args[1:] == [str(tick_wav)],
          f"qs_io: rewrites pw-play sound line to macos/play_sound.py ({args})")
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
        check(os.path.isabs(lines[1]) and os.path.basename(lines[1]).startswith(f"longhand-{os.getuid()}-")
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
    # Without a bundle there is no centre: the caller says it otherwise.
    un_probe = (f"import sys; sys.path.insert(0, {str(ROOT / 'macos')!r}); import usernotify; "
                "print(usernotify.available())")
    r = subprocess.run([sys.executable, "-c", un_probe], capture_output=True, text=True, timeout=60)
    check(r.stdout.strip() == "False", f"usernotify: not available to the venv's Python ({r.stdout.strip()} {r.stderr[-200:]})")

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
