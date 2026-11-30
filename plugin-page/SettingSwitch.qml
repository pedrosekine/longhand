import QtQuick
import qs.Commons
import qs.Ui

// On or off, said and drawn (2026-11-30, the settings page): the word, then
// a switch in the theme's accent. A click turns it; Space or Enter on its
// row does the same (Page.qml, changeSetting).
Row {
  id: sw
  required property Item page
  property bool on: false
  property string tip: ""
  signal toggled()
  spacing: page.sp(10)

  Text {
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    text: sw.on ? "On" : "Off"
    color: sw.on ? sw.page.foreground : sw.page.dim
    font.family: sw.page.fontFamily
    font.styleName: sw.page.fontStyle
    font.pixelSize: sw.page.fs(Style.font.bodySmall)
  }
  Rectangle {
    id: track
    anchors.verticalCenter: parent.verticalCenter
    width: sw.page.sp(38)
    height: sw.page.sp(21)
    radius: height / 2
    color: sw.on ? sw.page.accent : Qt.rgba(sw.page.foreground.r, sw.page.foreground.g, sw.page.foreground.b, area.containsMouse && sw.page.handOn ? 0.24 : 0.16)
    Behavior on color { ColorAnimation { duration: Style.duration(140) } }
    Rectangle {
      width: parent.height - sw.page.sp(6)
      height: width
      radius: width / 2
      y: sw.page.sp(3)
      x: sw.on ? parent.width - width - sw.page.sp(3) : sw.page.sp(3)
      color: sw.on ? sw.page.background : sw.page.foreground
      opacity: sw.on ? 1 : 0.7
      Behavior on x { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    }
    MouseArea {
      id: area
      anchors.fill: parent
      anchors.margins: -sw.page.sp(4)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: sw.toggled()
      Tip { host: sw.page; shown: parent.containsMouse && sw.tip !== ""; text: sw.tip }
    }
  }
}
