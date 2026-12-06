import QtQuick
import qs.Commons

// A button that says its key (2026-12-05, the update card): its words, and
// the key that does the same drawn as a key beside them, so a mouse finds
// what to press and the keyboard learns it from the same place. `primary`
// is the one thing the sheet is for (Update now): filled in the accent,
// one to a sheet. `key` is as Shortcuts.js names it ("Enter", "Ctrl+R"),
// read live by the caller (page.keyName), or "" for none.
Rectangle {
  id: btn
  required property Item page
  property string text: ""
  property string key: ""
  property bool primary: false
  property bool quiet: false            // words alone, no edge: a lesser way out (Skip this version)
  // In a list's row (2026-12-06, archiving's question in the sidebar): the
  // caption's size, and only as tall as its caps need.
  property bool small: false
  property string tip: ""
  signal clicked()

  readonly property bool hot: area.containsMouse && page.handOn
  implicitWidth: row.implicitWidth + page.sp(btn.quiet ? 8 : btn.small ? 14 : 22)
  implicitHeight: btn.small ? row.implicitHeight + page.sp(8) : Math.max(row.implicitHeight + page.sp(14), page.sp(32))
  width: implicitWidth
  height: implicitHeight
  radius: Style.cornerRadius
  color: btn.primary ? (btn.hot ? Qt.lighter(page.accent, 1.08) : page.accent)
    : btn.hot ? page.hoverFill : "transparent"
  border.width: btn.primary || btn.quiet ? 0 : 1
  border.color: btn.hot ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.7)
    : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)

  Row {
    id: row
    anchors.centerIn: parent
    spacing: page.sp(btn.small ? 6 : 8)
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: btn.text
      color: btn.primary ? page.background : btn.quiet && !btn.hot ? page.dim : btn.hot ? page.accent : page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.weight: btn.primary ? Font.DemiBold : Font.Normal
      font.pixelSize: page.fs(btn.small ? Style.font.caption : Style.font.bodySmall)
    }
    KeyCaps {
      anchors.verticalCenter: parent.verticalCenter
      visible: btn.key !== ""
      page: btn.page
      key: btn.key
      size: btn.small ? Math.round(page.fs(Style.font.caption) * 0.92) : page.fs(Style.font.caption)
      // On the accent fill a cap of the page's paper was a dark hole in the
      // button (Pedro, 2026-12-05): clear, drawn in the button's own ink.
      face: btn.primary ? "transparent" : page.sheetColor
      edge: btn.primary ? Qt.rgba(page.background.r, page.background.g, page.background.b, 0.45)
        : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
      ink: btn.primary ? page.background : page.dim
    }
  }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: btn.clicked()
    Tip { host: btn.page; shown: parent.containsMouse && btn.tip !== ""; text: btn.tip }
  }
}
