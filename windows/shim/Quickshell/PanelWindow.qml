import QtQuick
import LonghandHost

// The overlay, off Wayland: where the shell gives a layer above everything
// with the keyboard, Windows gets a frameless window that stays on top and
// covers a screen — the one the pointer is on, as Hyprland opens a layer on
// the focused monitor.
//
// On a Linux desktop without Omarchy (GNOME, KDE, Sway) a program cannot
// put a window above the others, nor say where it goes: Wayland leaves
// both to the compositor, and GNOME ignores "stay on top" on X11 too. What
// every one of them does is full screen: the overlay is the page full
// screen on the screen the pointer was last seen on, in front and with the
// keys until it is put away (2026-11-29). Offscreen (the tests) it is as
// on Windows.
Window {
  id: panel

  readonly property PanelAnchors anchors: PanelAnchors {}
  property int exclusionMode: 0
  readonly property bool fullScreenHere: Qt.platform.os === "linux" && Qt.platform.pluginName !== "offscreen"

  flags: fullScreenHere ? Qt.FramelessWindowHint : (Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool)
  transientParent: null   // see FloatingWindow

  function screenNamed(name) {
    var all = Qt.application.screens
    for (var i = 0; i < all.length; i++) if (all[i].name === name) return all[i]
    return null
  }

  function cover(s) {
    if (s) {
      panel.screen = s
      x = s.virtualX
      y = s.virtualY
      width = s.width
      height = s.height
    } else {
      x = Screen.virtualX
      y = Screen.virtualY
      width = Screen.width
      height = Screen.height
    }
  }

  onVisibleChanged: {
    // Put away: the keys back to the app that had them, unless another
    // Longhand window is showing (macOS; Host.yieldFocus).
    if (!visible) { Qt.callLater(Host.yieldFocus); return }
    var s = panel.screenNamed(Host.screenHere())
    if (panel.fullScreenHere) {
      if (s) panel.screen = s
      panel.visibility = Window.FullScreen
      raise()
      requestActivate()
      return
    }
    panel.cover(s)
    Host.configureOverlay(panel)
    // Moved onto a screen scaled otherwise than the one it opened on,
    // Windows shifts the window as the scale changes under it (2026-11-24:
    // 282 px to the right on a monitor at 150% beside a laptop at 125%,
    // the left of the screen uncovered); placed again once it is there, it
    // covers the screen.
    reCover.target = s
    reCover.restart()
    Host.activateApp()      // a Mac: Longhand to the front, not all its windows (no Space switch)
    raise()
    requestActivate()
  }
  Timer {
    id: reCover
    property var target: null
    interval: 60
    onTriggered: if (panel.visible) panel.cover(target)
  }
}
