import QtQuick
import qs.Commons
import qs.Ui

// A setting's verb, as a button (2026-11-30, the settings page): "change",
// "open", "choose". Its row's Enter does the first of them.
Rectangle {
  id: link
  required property Item page
  property string text: ""
  property string tip: ""
  signal clicked()
  readonly property bool hovered: area.containsMouse
  width: word.implicitWidth + page.sp(18)
  height: word.implicitHeight + page.sp(9)
  radius: Style.cornerRadius
  color: area.containsMouse && page.handOn ? page.hoverFill : "transparent"
  border.width: 1
  border.color: area.containsMouse && page.handOn ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.7)
    : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)

  Text {
    id: word
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: link.text
    color: area.containsMouse && link.page.handOn ? link.page.accent : link.page.dim
    font.family: link.page.fontFamily
    font.styleName: link.page.fontStyle
    font.pixelSize: link.page.fs(Style.font.bodySmall)
  }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: link.clicked()
    Tip { host: link.page; shown: parent.containsMouse && link.tip !== ""; text: link.tip }
  }
}
