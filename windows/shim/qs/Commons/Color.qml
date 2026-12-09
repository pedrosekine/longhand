pragma Singleton
import QtQuick
import LonghandHost

// The shell's palette, where the shell is Windows, macOS or another Linux
// desktop: the theme picked in the page's Settings (2026-11-29;
// windows/themes.py), light or dark as the system's app mode says, followed
// live. "System" is the system's own colours and the accent the person
// picked there, as it was before themes. The names are omarchy-shell's
// (qs.Commons Color), so the page's ThemeColors takes them as it takes a
// theme's. A colors.toml at ~/.local/state/omarchy/current/theme/ still
// wins there.
QtObject {
  id: root

  readonly property SystemPalette sys: SystemPalette { colorGroup: SystemPalette.Active }
  readonly property bool dark: Qt.styleHints.colorScheme === Qt.ColorScheme.Dark
  readonly property bool onMac: Qt.platform.os === "osx"
  // Increase Contrast (a Mac's Accessibility → Display): greys and edges
  // closer to the text, as macOS draws its own.
  readonly property bool more: Host.increaseContrast

  // The theme shown: Settings' pick, or the one its list is on while it is
  // walked (useTheme, from the page). Its colours for the system's mode;
  // {} for "System", where the system's own below stand.
  property string theme: Host.themeChosen()
  // The list Settings offers, read again each time it opens (a folder of
  // the person's own may have come since).
  property var themes: Host.themeList()
  function reloadThemes() { root.themes = Host.themeList() }
  readonly property string themeFile: Host.themeFile()
  // Asked again when the theme's own file changes under it (Settings'
  // colour editor, 2026-12-09: reloadTheme), the host watching no file.
  property int themeRev: 0
  readonly property var themed: { root.themeRev; return Host.themeKeys(root.theme, root.dark) }
  function reloadTheme() { root.themeRev++; root.reloadThemes() }
  function useTheme(id) {
    if (!id || id === root.theme) return
    Host.showTheme(id, root.dark)   // first: what the page reads again when these change
    root.theme = id
  }
  // The host says the theme's colors.toml for the mode drawn here, never
  // one of its own: offscreen, Qt knows no mode while macOS's settings say
  // dark, and the page was drawn light in the dark file's colours.
  onDarkChanged: Host.showTheme(root.theme, root.dark)
  Component.onCompleted: Host.showTheme(root.theme, root.dark)
  // A theme's paper, ink and colours, in the system's mode or the one
  // asked (`dark`), for Settings' samples (plugin-page/ThemeSheet.qml).
  function sample(id, dark) { return Host.themeSample(id, dark === undefined ? root.dark : !!dark) }
  function pick(name, fallback) { var v = root.loaded[name] || root.themed[name]; return v ? v : fallback }
  // Colours given by loadColors (as Omarchy's shell is given a colors.toml;
  // the page test's harness): over the theme's, the bindings below kept.
  // Until 2026-12-09 it set the colours themselves, which undid their
  // bindings for good: no theme picked after it was ever drawn.
  property var loaded: ({})

  // System grounds and semantic colours for each mode (Windows 11 Fluent / macOS HIG).
  property color foreground: pick("foreground", onMac ? (dark ? "#f5f5f7" : "#1d1d1f") : (dark ? "#f3f3f3" : "#1b1b1b"))
  property color background: pick("background", onMac ? (dark ? "#1e1e1e" : "#ffffff") : (dark ? "#202020" : "#f9f9f9"))
  property color accent: pick("accent", sys.accent)
  property color urgent: pick("red", onMac ? (dark ? "#ff6961" : "#d70015") : (dark ? "#ff99a4" : "#c42b1c"))
  property color warning: pick("yellow", onMac ? (dark ? "#ffd426" : "#a05a00") : (dark ? "#fce100" : "#9d5d00"))
  // A theme's own grey, taken halfway to the text with Increase Contrast.
  readonly property string themeMuted: root.loaded.muted || root.themed.muted || ""
  property color muted: root.themeMuted ? (more ? Qt.tint(root.themeMuted, root.fade(root.foreground, 0.5)) : root.themeMuted)
    : more ? (dark ? "#c7c7cc" : "#48484a")
    : onMac ? (dark ? "#98989d" : "#6e6e73") : (dark ? "#9a9a9a" : "#6b6b6b")
  readonly property real edge: more ? 0.45 : 0.16

  readonly property var shellValues: ({})

  function loadColors(raw) {
    var lines = String(raw || "").split("\n"), got = {}
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^\s*([A-Za-z0-9_-]+)\s*=\s*["']?(#[0-9A-Fa-f]{6})/)
      if (m) got[m[1]] = m[2]
    }
    var keep = {}
    var names = ["foreground", "background", "accent", "red", "yellow", "muted"]
    for (var k = 0; k < names.length; k++) if (got[names[k]]) keep[names[k]] = got[names[k]]
    root.loaded = keep
  }
  function loadShell(raw) { /* shell.toml overrides, unused on Windows */ }

  function fade(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  readonly property QtObject menu: QtObject {
    property color background: root.background
    property color text: root.foreground
    property color border: root.fade(root.foreground, root.edge)
    property color scrim: root.fade(root.background, 0.5)
  }
  readonly property QtObject tooltip: QtObject {
    property color background: root.themed.background ? root.pick("dark_background", Qt.darker(root.background, 1.2))
      : root.dark ? "#2c2c2c" : "#f3f3f3"
    property color text: root.foreground
    property color border: root.fade(root.foreground, root.edge)
  }
  readonly property QtObject popups: QtObject {
    property color background: root.background
    property color text: root.foreground
    property color border: root.fade(root.foreground, root.edge)
  }
  readonly property QtObject bar: QtObject {
    property color background: root.background
    property color text: root.foreground
    property color active: root.urgent
  }
}
