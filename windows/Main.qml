import QtQuick
import Qt.labs.platform as Platform
import Quickshell
import Quickshell.Io
import LonghandHost
import qs.Commons as Commons
import "../plugin-page"
import "../plugin" as Pomo
import "../plugin-deadline" as Deadline
import "../plugin-page/Shortcuts.js" as Sc

// What omarchy-shell is to Longhand, on Windows: something that holds the
// page, opens it when asked — by a global key, the tray, a second `longhand`
// — and hears it ask to be hidden; and, where the shell has a bar with the
// timer and the next deadline in it, an icon by the clock that says both.
// Page.qml and the two Service.qml are loaded as they are.
Item {
  id: host

  QtObject {
    id: shell
    function hide(id) { page.close(); return true }
    // The page's Quit (Ctrl+Q, Settings → Quit Longhand): where no tray
    // icon shows (GNOME without its extension) the window's close left
    // Longhand running with no way out but `longhand quit` (2026-12-09).
    function quit() { host.leave(); return true }
  }

  Page {
    id: page
    objectName: "longhandPage"
    shell: shell
    manifest: ({ id: "longhand.page" })
  }

  // The bar's two widgets, loaded as they are (plugin/Panel.qml,
  // plugin-deadline/Panel.qml). Each holds its own service — the timer's
  // state, the deadline store, read live, `pomo expired` run when a session
  // runs out — and its popup, which the shim's KeyboardPanel opens as a
  // small window by the clock. Where the shell has a bar to hold their
  // labels, the tray says what the labels say, from the same services.
  Pomo.Panel { id: pomoPanel; bar: barStandIn; onSwitchRequested: host.popup("deadlines") }
  Deadline.Panel { id: deadlinePanel; bar: barStandIn; onSwitchRequested: host.popup("timer") }
  // The bar a widget asks for its colours and its face. There is none: this
  // answers with Windows' own (the shim's palette, the system's text face).
  QtObject {
    id: barStandIn
    readonly property var faces: Qt.fontFamilies()
    readonly property color foreground: Commons.Color.foreground
    readonly property color barForeground: Commons.Color.foreground
    readonly property color urgent: Commons.Color.urgent
    // The system's own on a Mac (San Francisco, which no list of families
    // names) and on Linux (the desktop's, 2026-11-29), Segoe on Windows.
    readonly property string fontFamily: Qt.platform.os !== "windows"
      ? Qt.application.font.family
      : (faces.indexOf("Segoe UI Variable Text") >= 0 ? "Segoe UI Variable Text" : "Segoe UI")
    readonly property string position: Qt.platform.os === "osx" ? "top" : "bottom"
    readonly property bool vertical: false
    readonly property var activePopout: null
  }
  // A widget's service is the one thing in it with a label for the bar.
  function serviceOf(panel) {
    for (var i = 0; i < panel.children.length; i++)
      if (panel.children[i].labelText !== undefined && panel.children[i].text === undefined) return panel.children[i]
    return null
  }
  // The popup's own window inside a widget (the shim's KeyboardPanel).
  function popupWindow(panel) {
    var d = panel.data
    for (var i = 0; i < d.length; i++) if (d[i] && typeof d[i].keepThroughLoss === "function") return d[i]
    return null
  }
  // A double click on a tray icon: its click opened the popup, and the
  // second click hands the keys to the taskbar, which would put it away
  // (KeyboardPanel's `leaving`). The popup keeps them; opened it stays.
  function keepOpen(which) {
    var panel = which === "timer" ? pomoPanel : deadlinePanel
    if (!panel.opened) { host.popup(which); return }
    var w = host.popupWindow(panel)
    if (w) w.keepThroughLoss()
  }
  readonly property var pomo: host.serviceOf(pomoPanel)
  readonly property var deadlines: host.serviceOf(deadlinePanel)

  // One popup at a time, as the bar has one open: the one asked for opens
  // (or, open already, closes), the other goes.
  // A click on a tray icon whose popup is open: the press hands the keys to
  // the taskbar, the popup puts itself away (KeyboardPanel's `leaving`), and
  // the click that ends on release would open it again at once. A popup put
  // away so, a moment before, stays away: the click was to close it.
  function popup(which) {
    var asked = which === "timer" ? pomoPanel : deadlinePanel
    var other = which === "timer" ? deadlinePanel : pomoPanel
    if (other.opened) other.close()
    var w = host.popupWindow(asked)
    // On a Mac the card opens under its own icon in the menu bar, as a
    // menu bar item's own card does (KeyboardPanel.place).
    if (w && host.onMac) {
      var g = host.ownItems ? Host.statusGeometry(which) : (which === "timer" ? timerTray : deadlineTray).geometry
      w.anchorRect = g && g.width > 0 ? Qt.rect(g.x, g.y, g.width, g.height) : null
    }
    if (!asked.opened && w && Date.now() - w.lostAt < 400) return
    asked.toggle()
  }

  // ------------------------------------------------------------ the page

  // The shell has had the page loaded long before anyone summons it; here a
  // summon waits until the page has read its config (or found there is none).
  // Kept in order, all of them (2026-11-29: one slot, and a file opened
  // with "Open With" as Longhand started — its FileOpen and the start's own
  // summon both before the config — was put by the summon in its place, so
  // today's note opened instead of the file).
  property bool configRead: false
  property var waiting: []

  function open(payload) {
    if (!host.configRead) { host.waiting = host.waiting.concat([payload]); return }
    page.open(payload)
  }
  // As shell.qml: summon opens, toggle opens or hides the overlay.
  function summon(payload) { host.open(payload || "{}") }
  function toggle(payload) {
    if (page.opened) shell.hide("longhand.page")
    else host.open(payload || "{}")
  }
  function pinned() { host.summon(JSON.stringify({ shape: "alongside" })) }
  // The menu's line for a key the system would not give: the window, with
  // the keys sheet open on it, where the key is moved (it opened today's
  // note, 2026-12-09). Once the page has its config and the window is up.
  function keysSheet() { host.pinned(); keysLater.tries = 0; keysLater.restart() }
  Timer {
    id: keysLater
    property int tries: 0
    interval: 350
    onTriggered: {
      if (!host.configRead || !page.showing) { if (++tries < 20) restart(); return }
      if (!page.keysOpen) page.toggleKeys()
    }
  }

  function ready() {
    if (host.configRead) return
    host.configRead = true
    var asked = host.waiting
    host.waiting = []
    for (var i = 0; i < asked.length; i++) host.open(asked[i])
  }
  Connections {
    target: page.noteService
    function onConfigChanged() { host.ready() }
  }
  Timer { interval: 1500; running: true; onTriggered: host.ready() }

  // Windows ending the session (longhand_host.py, save_at_session_end): what
  // is typed goes to the disk now, and the host waits while it is saving.
  // Nothing is put away: the person may yet cancel the sign-out.
  readonly property bool noteSaving: page.noteSaving
  function saveNow() { page.flush() }

  // Leaving: the page puts away what it holds, the last save lands (a
  // theme's colours being edited too: Settings' colour editor writes them
  // a moment after each change), then out.
  function leave() {
    page.windowOpen = false
    page.close()
    page.closeThemeEdit()
    leaving.tries = 0
    leaving.restart()
  }
  Timer {
    id: leaving
    property int tries: 0
    interval: 150
    onTriggered: {
      if ((page.noteSaving || page.themeEditSaving) && ++tries < 20) restart()
      else Qt.quit()
    }
  }

  Connections {
    target: hostBridge
    function onSummonRequested(payload) { host.summon(payload) }
    function onToggleRequested(payload) { host.toggle(payload) }
    function onPomoRequested(what) { if (what === "skip") host.pomo.skip(); else host.pomo.toggle() }
    function onPopupRequested(which) { host.popup(which) }
    function onQuitRequested() { host.leave() }
    function onKeysChanged() { host.keysRead++ }
  }

  // Without a tray (the check, a run for one look): put away, the host ends.
  Connections {
    target: page
    function onShowingChanged() { if (!page.showing && !hostResident && !hostKeepAlive) Qt.quit() }
  }

  // ------------------------------------------------------------ the tray

  // A Mac's menu bar (2026-11-29). A status item with a menu opens it on
  // any click (Qt's QCocoaSystemTrayIcon: the menu takes the mouse down),
  // so the timer's and the deadlines' clicks opened their menus over the
  // cards they were for. There the menus are not handed to the items: a
  // click is the item's own, as on Omarchy's bar and Windows' tray, and the
  // right button (or Control-click) opens its menu at the pointer. The
  // pictures are template images, drawn by macOS in the menu bar's own
  // ink, so they read on a light or dark bar over any wallpaper.
  readonly property bool onMac: Qt.platform.os === "osx"
  function trayMenu(reason, menu) {
    if (!host.onMac) return false
    if (reason === Platform.SystemTrayIcon.Context || (reason === Platform.SystemTrayIcon.Trigger && Host.controlHeld())) {
      menu.open()
      return true
    }
    return false
  }

  property int keysRead: 0
  // A global key, said after its menu line. On Windows after a tab, which
  // Qt draws as the line's key. A Mac's menu takes a tab and a key name for
  // a key equivalent of its own, and draws an unknown one as nothing (the
  // line alone, an invalid key, 2026-11-29); a real key equivalent would
  // fire with the Carbon key too. So there the key is in the line's words,
  // in the Mac's own glyphs: "Today's note  ⌃⌥\".
  function key(action) {
    host.keysRead
    var k = hostBridge.keyName(action)
    return k === "" ? "" : host.onMac ? "  " + host.macGlyphs(k) : "\t" + k
  }
  function macGlyphs(k) {
    var parts = String(k).split("+")
    var last = parts.pop()
    if (last === "" && parts.length > 0) { parts.pop(); last = "+" }       // "Ctrl+Opt++"
    var mods = { "Ctrl": "⌃", "Opt": "⌥", "Alt": "⌥", "Shift": "⇧", "Cmd": "⌘", "Super": "⌘", "Meta": "⌃" }
    var keys = { "Left": "←", "Right": "→", "Up": "↑", "Down": "↓", "Return": "↩", "Enter": "↩", "Tab": "⇥",
                 "Backspace": "⌫", "Delete": "⌦", "Del": "⌦", "Esc": "⎋", "Escape": "⎋", "Space": "Space",
                 "Home": "↖", "End": "↘", "PgUp": "⇞", "PgDown": "⇟" }
    var out = ""
    ;["Ctrl", "Meta", "Opt", "Alt", "Shift", "Cmd", "Super"].forEach(function (m) {
      if (parts.indexOf(m) >= 0 && out.indexOf(mods[m]) < 0) out += mods[m]
    })
    return out + (keys[last] || (last.length === 1 ? last.toUpperCase() : last))
  }

  // A key Windows would not give Longhand (another program holds it): said
  // in the menu and in the keys sheet (winkeys.py), since what the host
  // prints reaches no one when Longhand was started from the Start menu.
  readonly property string keyTrouble: {
    host.keysRead
    var why = hostBridge.keyProblems().split("\n").filter(function (s) { return s !== "" })
    return why.length === 0 ? ""
      : why[0] + (why.length > 1 ? " (and " + (why.length - 1) + " more)" : "") + (host.onMac ? " — Cmd+/" : " — Ctrl+/") + " in the page moves it"
  }

  readonly property string timerLine:pomo.phase === "idle" ? ""
    : pomo.expired ? pomo.phaseTitle
    : (pomo.phaseTitle + " " + pomo.fmt(pomo.remaining) + (pomo.live ? "" : pomo.ready ? " ready" : " paused"))
  readonly property string timerAction: pomo.phase === "idle" ? "Start focus"
    : pomo.live ? "Pause · " + host.timerLine
    : pomo.expired ? "Start the next"
    : (pomo.ready ? "Start · " : "Resume · ") + pomo.phaseTitle + " " + pomo.fmt(pomo.remaining)
  readonly property string deadlineLine: deadlines.nextItem
    ? deadlines.nextItem.title + " · " + deadlines.fmtRel(deadlines.nextItem.due) : ""

  // What the bar's page glyph says (plugin-page/BarWidget.qml): a reply
  // waiting that has not been looked at, and what the agent proposes or
  // asks. The tray says both in words, in its tip and its menu — never on
  // the seal, which identifies Longhand and is no status light
  // (docs/brand/README.md), and never as a notification or a sound.
  AgentState { id: agent; config: page.noteService.config }
  property int asks: 0
  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/proposals.json"
    watchChanges: true
    printErrors: false
    onLoaded: {
      try { host.asks = JSON.parse(text()).items.filter(function (x) { return x.status === "open" }).length }
      catch (e) { host.asks = 0 }
    }
    onLoadFailed: host.asks = 0
    onFileChanged: reload()
  }
  readonly property string repliesLine: agent.unread > 0 ? agent.unread + (agent.unread === 1 ? " reply" : " replies") + " waiting" : ""
  readonly property string asksLine: host.asks > 0 ? host.asks + " from the agent, in the dashboard" : ""
  readonly property string agentLine: [host.repliesLine, host.asksLine].filter(function (s) { return s !== "" }).join(" · ")
  // The page, on its dashboard: where what the agent asks is settled.
  function dashboard() { host.summon(JSON.stringify({ shape: "alongside", view: "dashboard" })) }

  // Which Longhand this is, and a newer one (2026-11-29; the page's
  // Updates.qml, tools/updates.py): "About Longhand (v0.1.0)", "Check for
  // Updates…" and, while one is out, "Update to v0.2.0…", each the page's
  // What's new card, where the update is one key (the "…": it asks there
  // first). On a Mac the menu bar's app menu has About and Check for
  // Updates… where every Mac app keeps them.
  readonly property var updates: page.updates
  readonly property string aboutLine: "About Longhand" + (host.updates.version !== "" ? " (" + host.updates.version + ")" : "")
  function whatsNew(mode) {
    host.pinned()
    afterOpen.mode = mode
    afterOpen.restart()
  }
  // The page opened first (a summon waits for the config): then the card.
  Timer {
    id: afterOpen
    property string mode: ""
    interval: 350
    onTriggered: if (!host.configRead) restart(); else if (mode === "look") page.lookForUpdate(); else page.showWhatsNew(mode)
  }

  // A session ran out: `pomo expired`, which the timer's service runs, says
  // it as notify-send says it on Omarchy, and here that comes to the tray
  // (windows/notify.py). The sound is pomo's too.
  Connections {
    target: hostBridge
    function onNotifyRequested(title, body) { if (hostResident) tray.showMessage(title, body) }
  }

  // The seal in Windows' colours, as the launcher's is in the theme's on
  // Omarchy (tools/theme_icon.py): the tile in the ground of the mode the
  // apps are in, the seal in the accent, followed live.
  readonly property string themedIcon: hostResident
    ? Host.themedIcon(String(Commons.Color.background), String(Commons.Color.foreground), String(Commons.Color.accent)) : ""

  Platform.SystemTrayIcon {
    id: tray
    visible: hostResident
    icon.source: host.themedIcon !== "" ? host.themedIcon : Qt.resolvedUrl("../launcher/longhand.svg")
    icon.mask: host.onMac
    // Windows cuts a tip at 127 characters: the agent's line first, it is
    // the one that asks for something.
    tooltip: ["Longhand", host.agentLine, host.timerLine, host.deadlineLine].filter(function (s) { return s !== "" }).join(" · ").slice(0, 127)
    // A click is the page as a window: the place to write. The middle
    // button is the timer's popup, as it is the timer's on the bar.
    onActivated: function (reason) {
      if (host.trayMenu(reason, sealMenu)) return
      if (reason === Platform.SystemTrayIcon.Trigger || reason === Platform.SystemTrayIcon.DoubleClick) host.pinned()
      else if (reason === Platform.SystemTrayIcon.MiddleClick) host.popup("timer")
    }

    menu: host.onMac ? null : sealMenu
  }
  Platform.Menu {
    id: sealMenu
    Platform.MenuItem { text: "Today's note" + host.key("alongside"); onTriggered: host.pinned() }
    // Each where it is: a reply in the note, what the agent asks on the
    // dashboard (one line for both opened the note, which said "in the
    // dashboard").
    Platform.MenuItem { text: host.repliesLine; visible: host.repliesLine !== ""; onTriggered: host.pinned() }
    Platform.MenuItem { text: host.asksLine; visible: host.asksLine !== ""; onTriggered: host.dashboard() }
    Platform.MenuItem { text: "Quick overlay" + host.key("page"); onTriggered: host.toggle("{}") }
    Platform.MenuItem { text: host.keyTrouble; visible: host.keyTrouble !== ""; onTriggered: host.keysSheet() }
    Platform.MenuSeparator {}
    Platform.MenuItem { text: host.timerAction + host.key("pomoToggle"); onTriggered: pomo.toggle() }
    Platform.MenuItem { text: "Skip to the next" + host.key("pomoSkip"); visible: pomo.phase !== "idle"; onTriggered: pomo.skip() }
    Platform.MenuItem { text: "Reset the timer"; visible: pomo.phase !== "idle"; onTriggered: pomo.reset() }
    // The bar's two popups: the timer's (a length typed, the day's count)
    // and the deadlines' (ticked, graded, opened in the note).
    Platform.MenuItem { text: "Timer…" + host.key("pomoPopup"); onTriggered: host.popup("timer") }
    Platform.MenuSeparator {}
    Platform.MenuItem { text: (deadlines.nextItem ? deadlines.tooltipText : "Deadlines") + "…" + host.key("deadlines"); onTriggered: host.popup("deadlines") }
    Platform.MenuSeparator {}
    // Cmd-dragged out of a crowded menu bar (a MacBook's notch): put back here.
    Platform.MenuItem { text: "Show the timer in the menu bar"; visible: host.ownItems && host.hiddenItems.indexOf("timer") >= 0
                        onTriggered: { Host.statusSetVisible("timer", true); host.lookHidden() } }
    Platform.MenuItem { text: "Show the deadlines in the menu bar"; visible: host.ownItems && host.hiddenItems.indexOf("deadlines") >= 0
                        onTriggered: { Host.statusSetVisible("deadlines", true); host.lookHidden() } }
    Platform.MenuSeparator {}
    // NoRole: a Mac would take a line starting "About" for its app menu's.
    Platform.MenuItem { text: host.updates.newer ? "Update to " + host.updates.latest + "…" : "Update…"; visible: host.updates.newer
                        role: Platform.MenuItem.NoRole; onTriggered: host.whatsNew("release") }
    Platform.MenuItem { text: host.aboutLine; role: Platform.MenuItem.NoRole; onTriggered: host.whatsNew("installed") }
    Platform.MenuItem { text: "Check for Updates…"; role: Platform.MenuItem.NoRole; onTriggered: host.whatsNew("look") }
    Platform.MenuItem { text: "Quit Longhand"; onTriggered: host.leave() }
    onAboutToShow: host.lookHidden()
  }

  // The bar's other two widgets, each an icon of its own beside the seal,
  // as they stand beside the page's glyph on Omarchy: what each label says,
  // one click to its popup (2026-11-24, the user: the timer and the
  // deadlines were "inside the Longhand icon", too many clicks away).
  // Windows puts a new icon under the ^ arrow until the person pins it
  // (Settings → Personalization → Taskbar → Other system tray icons).
  function glyph(which, text, role) {
    return Host.trayGlyph(which, text, role, String(Commons.Color.background), String(Commons.Color.foreground),
                          String(Commons.Color.accent), String(Commons.Color.muted), String(Commons.Color.urgent))
  }

  // The timer: the minutes left (or gone, counting up), in the accent while
  // a focus runs, the text's colour in a break, faint paused or not started.
  readonly property string timerGlyph: pomo.phase === "idle" ? "○" : pomo.expired ? "✓"
    : String(pomo.countup ? Math.floor(pomo.remaining / 60)
             : pomo.remaining >= 5940 ? Math.round(pomo.remaining / 3600) + "h" : Math.ceil(pomo.remaining / 60))
  readonly property string timerRole: !pomo.live ? "muted" : pomo.phase === "focus" ? "accent" : "text"
  Platform.SystemTrayIcon {
    id: timerTray
    visible: hostResident && !host.ownItems
    icon.source: host.glyph("timer", host.timerGlyph, host.timerRole) || Qt.resolvedUrl("../launcher/longhand.svg")
    icon.mask: host.onMac
    tooltip: ("Longhand timer · " + (host.timerLine || "not started")).slice(0, 127)
    // A click opens or closes its popup. A double click is that click and
    // then a keep-open: Windows sends the click before it, and the second
    // click's taskbar would put the popup away (keepOpen, 2026-11-25). The middle button skips to the next
    // phase, as on Omarchy's bar; pausing is the menu's first line, where
    // the bar has it on the right button (Windows keeps that for the menu).
    onActivated: function (reason) {
      if (host.trayMenu(reason, timerMenu)) return
      if (reason === Platform.SystemTrayIcon.Trigger) host.popup("timer")
      else if (reason === Platform.SystemTrayIcon.DoubleClick) host.keepOpen("timer")
      else if (reason === Platform.SystemTrayIcon.MiddleClick && pomo.phase !== "idle") pomo.skip()
    }
    menu: host.onMac ? null : timerMenu
  }
  Platform.Menu {
    id: timerMenu
    Platform.MenuItem { text: host.timerAction + host.key("pomoToggle"); onTriggered: pomo.toggle() }
    Platform.MenuItem { text: "Skip to the next" + host.key("pomoSkip"); visible: pomo.phase !== "idle"; onTriggered: pomo.skip() }
    Platform.MenuItem { text: "Reset the timer"; visible: pomo.phase !== "idle"; onTriggered: pomo.reset() }
    Platform.MenuItem { text: "Timer…" + host.key("pomoPopup"); onTriggered: host.popup("timer") }
  }

  // The deadlines: how far off the next one is (4d, 9h, 25m), "!" in the
  // urgent colour once it is late, a tick when all are handed in.
  readonly property string deadlineGlyph: deadlines.nextItem
    ? (deadlines.isLate(deadlines.nextItem.due) ? "!" : deadlines.unit(deadlines.nextItem.due - deadlines.nowSec))
    : deadlines.items.length > 0 ? "✓" : "–"
  readonly property string deadlineRole: !deadlines.nextItem ? "muted"
    : deadlines.isLate(deadlines.nextItem.due) || deadlines.isUrgent(deadlines.nextItem.due) ? "urgent" : "text"
  Platform.SystemTrayIcon {
    id: deadlineTray
    visible: hostResident && !host.ownItems
    icon.source: host.glyph("deadlines", host.deadlineGlyph, host.deadlineRole) || Qt.resolvedUrl("../launcher/longhand.svg")
    icon.mask: host.onMac
    tooltip: ("Longhand deadlines · " + deadlines.tooltipText).slice(0, 127)
    onActivated: function (reason) {
      if (host.trayMenu(reason, deadlineMenu)) return
      // A click only: a double click sends a click first (see the timer's).
      if (reason === Platform.SystemTrayIcon.Trigger) host.popup("deadlines")
      else if (reason === Platform.SystemTrayIcon.DoubleClick) host.keepOpen("deadlines")
    }
    menu: host.onMac ? null : deadlineMenu
  }
  Platform.Menu {
    id: deadlineMenu
    Platform.MenuItem { text: (deadlines.nextItem ? deadlines.tooltipText : "Deadlines") + "…" + host.key("deadlines"); onTriggered: host.popup("deadlines") }
  }

  // ------------------------------------------------------------ a Mac's own menu bar items

  // On a Mac the timer and the deadlines are macOS's own menu bar items
  // (macos/statusbar.py), in words as Omarchy's bar has them: "24:59" in
  // the menu bar's font beside a symbol, dimmed while paused, red once a
  // deadline is late or near. The tray's pictures above stand in where
  // there are none (offscreen, a check). `ownItems` once the first is made.
  property bool ownItems: false
  readonly property var timerItem: {
    var p = host.pomo
    var symbol = p.phase === "idle" ? "timer" : p.expired ? "checkmark.circle"
      : p.countup ? "stopwatch" : p.phase === "break" ? "cup.and.saucer" : "timer"
    var title = p.phase === "idle" ? "" : p.expired ? p.phaseTitle : p.fmt(p.remaining)
    return [title, symbol, p.phase !== "idle" && !p.live && !p.expired, false,
            "Longhand timer · " + (host.timerLine || "not started")]
  }
  readonly property var deadlineItem: {
    var d = host.deadlines
    var next = d.nextItem
    var late = next && d.isLate(next.due)
    return [next ? (late ? "late" : d.unit(next.due - d.nowSec)) : "",
            next ? "calendar" : d.items.length > 0 ? "calendar.badge.checkmark" : "calendar",
            !next, !!next && (late || d.isUrgent(next.due)), "Longhand deadlines · " + d.tooltipText]
  }
  function showItem(which, v) {
    if (!host.onMac || !hostResident) return
    if (Host.statusShow(which, v[0], v[1], v[2], v[3], v[4])) host.ownItems = true
  }
  // A session running keeps Longhand from napping, so its minutes and its
  // bell are on time; with none, a Mac may nap it (cocoa.stay_awake).
  readonly property bool awake: hostResident && host.pomo.live
  onAwakeChanged: Host.stayAwake(host.awake)
  // Drawn pressed while its card is open, as a Mac's menu bar item is.
  Connections { target: pomoPanel; function onOpenedChanged() { if (host.ownItems) Host.statusHighlight("timer", pomoPanel.opened) } }
  Connections { target: deadlinePanel; function onOpenedChanged() { if (host.ownItems) Host.statusHighlight("deadlines", deadlinePanel.opened) } }
  // The seal's place kept under its own name, once Qt has made its item.
  Timer { interval: 600; running: host.onMac && hostResident; onTriggered: Host.statusNameSeal() }
  onTimerItemChanged: host.showItem("timer", host.timerItem)
  onDeadlineItemChanged: host.showItem("deadlines", host.deadlineItem)
  Component.onCompleted: { host.showItem("timer", host.timerItem); host.showItem("deadlines", host.deadlineItem); Host.stayAwake(host.awake) }
  // The ones the person took out of the menu bar, looked at as the seal's menu opens.
  property var hiddenItems: []
  function lookHidden() {
    host.hiddenItems = ["timer", "deadlines"].filter(function (w) { return !Host.statusVisible(w) })
  }
  Connections {
    target: Host
    // The left button its card, the right one (or Control-click) its menu,
    // as the tray's two do above.
    function onStatusClicked(which, right) {
      if (right) (which === "timer" ? timerMenu : deadlineMenu).open()
      else host.popup(which)
    }
  }

  // ------------------------------------------------------------ a Mac's menus

  // The menus a Mac app has in the menu bar (2026-11-29: there was only
  // the app menu Qt makes). Each says the page's own key for it, as the
  // keys sheet has it (moved there, it moves here), and chosen, presses it
  // in the page (Host.sendKey), so it does what the key does where the
  // person is; with the page put away, the page is opened first. Edit's
  // are the text's own keys, pressed in whatever has the keys.
  function keyOf(id) {
    page.keysVersion
    var a = Sc.byId[id]
    return a && a.keys.length > 0 ? a.keys[0].replace(/Super/g, "Meta") : ""
  }
  // An action's first key that holds a modifier: a menu's key is never a
  // bare one (find's next match is Enter first, then Cmd+G).
  function macKey(id) {
    page.keysVersion
    var a = Sc.byId[id]
    var ks = a ? a.keys.filter(function (k) { return k.indexOf("+") > 0 && !/^Shift\+[^+]+$/.test(k) }) : []
    return ks.length > 0 ? ks[0].replace(/Super/g, "Meta") : ""
  }
  function pageKey(id, modified) {
    var k = modified ? host.macKey(id) : host.keyOf(id)
    if (k === "") return
    // Pressed where the page is showing, the window or the overlay (the
    // overlay up, the window was opened instead, under it, 2026-11-29).
    if (page.showing && Host.sendKey(k)) return
    pressLater.key = k
    host.pinned()
    pressLater.restart()
  }
  Timer { id: pressLater; property string key: ""; interval: 350; onTriggered: Host.sendKey(key) }
  Instantiator {
    active: host.onMac && hostResident
    delegate: Platform.MenuBar {
      Platform.Menu {
        title: "File"
        Platform.MenuItem { text: "Today's Note"; shortcut: host.keyOf("today"); onTriggered: host.pageKey("today") }
        Platform.MenuItem { text: "Quick Overlay"; onTriggered: host.toggle("{}") }
        Platform.MenuItem { text: "Dashboard"; shortcut: host.keyOf("dashGo"); onTriggered: host.pageKey("dashGo") }
        // The switcher: a project, a note, a paper, a view, by its name.
        Platform.MenuItem { text: "Open…"; shortcut: host.keyOf("switcher"); onTriggered: host.pageKey("switcher") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Export as PDF…"; shortcut: host.keyOf("exportPdf"); enabled: page.showing
                            onTriggered: host.pageKey("exportPdf") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Close Window"; shortcut: host.keyOf("closeWindow"); enabled: page.showing
                            onTriggered: page.putAway() }
        // The app menu's Settings…, where a Mac app keeps it (Qt moves it there).
        Platform.MenuItem { text: "Settings…"; role: Platform.MenuItem.PreferencesRole; shortcut: host.keyOf("settings")
                            onTriggered: host.pageKey("settings") }
        // …and About and Check for Updates…, above it (Qt moves them there too).
        Platform.MenuItem { text: "About Longhand"; role: Platform.MenuItem.AboutRole; onTriggered: host.whatsNew("installed") }
        Platform.MenuItem { text: "Check for Updates…"; role: Platform.MenuItem.ApplicationSpecificRole; onTriggered: host.whatsNew("look") }
      }
      Platform.Menu {
        title: "Edit"
        Platform.MenuItem { text: "Undo"; shortcut: StandardKey.Undo; enabled: page.showing; onTriggered: Host.sendKey("Ctrl+Z") }
        Platform.MenuItem { text: "Redo"; shortcut: StandardKey.Redo; enabled: page.showing; onTriggered: Host.sendKey("Ctrl+Shift+Z") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Cut"; shortcut: StandardKey.Cut; onTriggered: Host.sendKey("Ctrl+X") }
        Platform.MenuItem { text: "Copy"; shortcut: StandardKey.Copy; onTriggered: Host.sendKey("Ctrl+C") }
        Platform.MenuItem { text: "Paste"; shortcut: StandardKey.Paste; onTriggered: Host.sendKey("Ctrl+V") }
        Platform.MenuItem { text: "Select All"; shortcut: StandardKey.SelectAll; onTriggered: Host.sendKey("Ctrl+A") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Find"; shortcut: host.keyOf("find"); onTriggered: host.pageKey("find") }
        // As in every Mac app; they answer while find is open.
        Platform.MenuItem { text: "Find Next"; shortcut: host.macKey("findNext"); enabled: page.showing
                            onTriggered: host.pageKey("findNext", true) }
        Platform.MenuItem { text: "Find Previous"; shortcut: host.macKey("findPrev"); enabled: page.showing
                            onTriggered: host.pageKey("findPrev", true) }
      }
      Platform.Menu {
        title: "View"
        Platform.MenuItem { text: "Zoom In"; shortcut: host.keyOf("zoomIn"); onTriggered: host.pageKey("zoomIn") }
        Platform.MenuItem { text: "Zoom Out"; shortcut: host.keyOf("zoomOut"); onTriggered: host.pageKey("zoomOut") }
        Platform.MenuItem { text: "Actual Size"; shortcut: host.keyOf("zoomReset"); onTriggered: host.pageKey("zoomReset") }
      }
      Platform.Menu {
        title: "Window"
        Platform.MenuItem { text: "Minimize"; shortcut: "Ctrl+M"; enabled: page.windowOpen && !page.overlayOpen; onTriggered: page.minimizeWindow() }
        Platform.MenuItem { text: "Zoom"; enabled: page.windowOpen && !page.overlayOpen; onTriggered: page.zoomWindow() }
        Platform.MenuSeparator {}
        // NoRole: Qt takes a line starting "Exit" for the app's Quit (its
        // text heuristic) and moved it into the app menu in full screen.
        Platform.MenuItem { text: page.windowFullScreen ? "Exit Full Screen" : "Enter Full Screen"; shortcut: host.keyOf("pin")
                            role: Platform.MenuItem.NoRole
                            enabled: page.windowOpen && !page.overlayOpen; onTriggered: host.pageKey("pin") }
      }
      Platform.Menu {
        title: "Help"
        Platform.MenuItem { text: "Longhand Keys"; shortcut: host.keyOf("keys"); onTriggered: host.pageKey("keys") }
        Platform.MenuItem { text: "What's New in Longhand"; shortcut: host.keyOf("whatsNew"); onTriggered: host.pageKey("whatsNew") }
      }
    }
  }
}
