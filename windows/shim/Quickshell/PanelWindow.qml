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
//
// Anchored to some edges only, with a size of its own (the page's pad,
// 2026-12-10): on Windows and macOS it is that size, in that corner of the
// room the screen leaves (the taskbar, the Dock and the menu bar left
// out), `margins` from its edges. Where it must cover the screen, the page
// draws the pad in the corner itself (Page.qml, padInScreen).
Window {
  id: panel

  readonly property PanelAnchors anchors: PanelAnchors {}
  readonly property PanelMargins margins: PanelMargins {}
  property real implicitWidth: 0
  property real implicitHeight: 0
  readonly property bool sized: implicitWidth > 0 && implicitHeight > 0
    && !(anchors.left && anchors.right) && !(anchors.top && anchors.bottom)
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
    if (panel.sized) { panel.place(s); return }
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

  // Its corner of the room the screen leaves (Host.workArea: the screen
  // the pointer is on, the one the overlay opens on).
  function place(s) {
    var a = Host.workArea()
    if (!a || !(a.width > 0)) a = s ? { x: s.virtualX, y: s.virtualY, width: s.width, height: s.height }
                                    : { x: Screen.virtualX, y: Screen.virtualY, width: Screen.width, height: Screen.height }
    if (s) panel.screen = s
    width = Math.min(panel.implicitWidth, a.width - panel.margins.left - panel.margins.right)
    height = Math.min(panel.implicitHeight, a.height - panel.margins.top - panel.margins.bottom)
    x = anchors.right ? a.x + a.width - width - panel.margins.right
      : anchors.left ? a.x + panel.margins.left : a.x + Math.round((a.width - width) / 2)
    y = anchors.bottom ? a.y + a.height - height - panel.margins.bottom
      : anchors.top ? a.y + panel.margins.top : a.y + Math.round((a.height - height) / 2)
  }
  onImplicitHeightChanged: if (panel.visible && panel.sized && !panel.fullScreenHere) panel.place(panel.screen)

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
