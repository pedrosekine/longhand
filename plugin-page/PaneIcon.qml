import QtQuick
import qs.Commons

// A pane's door (2026-12-02, the folds study, C′): a window drawn small,
// its side panel on the side the pane opens, filled while the pane is
// open. One at each end of the top line — the sidebar's before the date,
// the agent's after the last word — and a smaller one in the board's
// Unplanned column. The header's rule for a thing to click: faint at
// rest, the accent under the hand, brighter while what it opens is open.
Item {
  id: icon
  required property Item page
  property string side: "left"
  property bool open: false
  property string tip: ""
  property string act: ""          // the key a click stands for (Tip's C)
  property real size: page.fs(Style.font.bodySmall)
  signal clicked()
  readonly property bool hot: area.containsMouse && page.handOn
  readonly property color ink: hot ? page.accent : open ? page.dim : page.faint
  implicitWidth: Math.round(size * 1.3)
  implicitHeight: Math.round(size * 0.92)
  width: implicitWidth
  height: implicitHeight

  Rectangle {
    anchors.fill: parent
    radius: Math.max(1, Math.round(icon.size * 0.14))
    color: "transparent"
    border.width: 1
    border.color: icon.ink
    Behavior on border.color { ColorAnimation { duration: 160 } }
  }
  // The side panel: an outline, filled while open.
  Rectangle {
    width: Math.round(icon.width * 0.38)
    height: icon.height
    x: icon.side === "left" ? 0 : icon.width - width
    radius: Math.max(1, Math.round(icon.size * 0.14))
    color: icon.open ? icon.ink : "transparent"
    border.width: 1
    border.color: icon.ink
    Behavior on color { ColorAnimation { duration: 160 } }
  }
  MouseArea {
    id: area
    anchors.fill: parent
    // Wider than the mark, so it is easy to hit (the mouse pass).
    anchors.margins: -icon.page.sp(5)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: icon.clicked()
    Tip { host: icon.page; act: icon.act; shown: parent.containsMouse && icon.tip !== ""; text: icon.tip }
  }
}
