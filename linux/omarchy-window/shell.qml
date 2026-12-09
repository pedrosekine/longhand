import Quickshell
import Quickshell.Io
import QtQuick
import "page"

// Longhand's page in a Quickshell process of its own on Omarchy.
//
// Inside omarchy-shell, a FloatingWindow carries the shell's Wayland app id
// (`org.quickshell`, one per process), so the dock and floating titlebar showed
// Quickshell's gear and the dock hid the window (Quickshell's .desktop is
// NoDisplay). Running the page once here with QS_APP_ID=longhand gives the
// window Longhand's own Wayland app id (matching longhand.desktop and its icon),
// while the overlay (PanelWindow, layer-shell) works identically without
// appearing in the dock or titlebar — and omarchy-shell keeps only the tiny
// bar widget.
ShellRoot {
  id: shellRoot

  QtObject {
    id: host
    // What the page asks of omarchy-shell when dismissing the overlay.
    function hide(id) { page.close(); return true }
  }

  Page { id: page; shell: host }

  property bool quitting: false
  Connections {
    target: page.noteService
    function onSavingChanged() { if (shellRoot.quitting && !page.noteService.saving) Qt.quit() }
  }
  Timer { id: quitTimeout; interval: 2000; onTriggered: Qt.quit() }

  // The first call starts this process, and its summon comes as soon as the
  // IPC answers, which can be before the page has read its config: today's
  // note would then not open and the window would map blank. A summon waits
  // until the config is read (or found missing), in order, as the Windows
  // and Mac host's does (windows/Main.qml).
  property bool configRead: false
  property var waiting: []
  function open(payload) {
    if (!shellRoot.configRead) { shellRoot.waiting = shellRoot.waiting.concat([payload]); return }
    page.open(payload)
  }
  function ready() {
    if (shellRoot.configRead) return
    shellRoot.configRead = true
    var asked = shellRoot.waiting
    shellRoot.waiting = []
    for (var i = 0; i < asked.length; i++) shellRoot.open(asked[i])
  }
  Connections {
    target: page.noteService
    function onConfigChanged() { shellRoot.ready() }
  }
  Timer { interval: 1500; running: true; onTriggered: shellRoot.ready() }

  IpcHandler {
    target: "page"
    function summon(payload: string): void { shellRoot.open(payload || "{}") }
    function toggle(payload: string): void {
      if (page.opened) page.dismiss()
      else shellRoot.open(payload || "{}")
    }
    function close(): void {
      if (page.overlayOpen) page.dismiss()
      if (page.windowOpen) page.putAway()
    }
    // Before an update or uninstall takes the page away: save the note and
    // wait for any async FileView write to land before exiting.
    function quit(): void {
      shellRoot.quitting = true
      if (page.overlayOpen) page.dismiss()
      if (page.windowOpen) page.putAway()
      else page.flush()
      if (!page.noteService.saving) Qt.quit()
      else quitTimeout.restart()
    }
    function state(): string {
      return JSON.stringify({ window: page.windowOpen, overlay: page.overlayOpen, active: page.windowActive,
                              ready: page.editorItem.enabled, title: page.windowTitle })
    }
    // Hooks for tests/page/window_app_id.py.
    function pin(): void { page.togglePin() }
    function text(): string { return page.editorItem.text }
    function insert(s: string): void { var e = page.editorItem; e.insert(e.cursorPosition, s) }
  }
}
