import QtQuick
import Quickshell

// Thin omarchy-shell overlay forwarder for legacy `omarchy-shell shell
// toggle/summon longhand.page ...` callers. The real Page.qml runs once in its
// own `QS_APP_ID=longhand` Quickshell process (`longhand-window`), so
// omarchy-shell never loads Page.qml into memory.
QtObject {
  id: root
  property var shell: null
  property var manifest: null
  readonly property bool opened: false
  readonly property string launcher: Quickshell.env("LONGHAND_WINDOW") || (Quickshell.env("HOME") + "/.local/bin/longhand-window")

  function open(payloadJson) {
    var raw = String(payloadJson || "{}")
    var parsed = ({})
    try { parsed = JSON.parse(raw) } catch (e) { parsed = ({}) }
    // Plain `{}` comes from `omarchy-shell shell toggle longhand.page '{}'`;
    // anything carrying a shape, view, date or file is a summon.
    var isToggle = Object.keys(parsed).length === 0
    Quickshell.execDetached([root.launcher, isToggle ? "toggle" : "summon", raw])
    Qt.callLater(function () {
      if (root.shell && typeof root.shell.hide === "function")
        root.shell.hide((root.manifest && root.manifest.id) || "longhand.page")
    })
  }

  function close() {}
}
