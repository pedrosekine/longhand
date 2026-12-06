import QtQuick
import qs.Commons

// A row's own action, as an icon on its right while the row is hovered
// (2026-12-06, the archive polish): a square smaller than the row, so its
// hover fill sits inside the row's and never past it; faint at rest, the
// accent under the hand, as the header's icons are. The tip says what it
// does and its key.
Rectangle {
  id: ra
  required property Item page
  property string mode: "away"          // ArchiveIcon's
  property string tip: ""
  property string key: ""               // Shortcuts.js id, for the tip
  property real side: page.sp(20)
  signal clicked()
  readonly property bool hovered: area.containsMouse
  readonly property bool hot: area.containsMouse && page.handOn
  width: side
  height: side
  radius: Math.min(Style.cornerRadius, Math.round(side / 4))
  color: hot ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.14) : "transparent"

  ArchiveIcon {
    anchors.centerIn: parent
    page: ra.page
    mode: ra.mode
    size: ra.page.fs(Style.font.caption)
    ink: ra.hot ? ra.page.accent : ra.page.dim
  }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: ra.clicked()
    Tip { host: ra.page; act: ra.key; shown: parent.containsMouse && ra.tip !== ""; text: ra.page.tip(ra.tip, ra.key) }
  }
}
