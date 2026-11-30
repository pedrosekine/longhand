import QtQuick
import qs.Commons
import qs.Ui

// One of a few, side by side (2026-11-30, the settings page): the one in
// use filled, the others a click away; ←→ on its row step through them
// (Page.qml, stepSetting).
Row {
  id: choice
  required property Item page
  property var options: []       // [{ value, text }]
  property string current: ""
  property string tip: ""
  signal picked(string value)
  spacing: page.sp(4)

  Repeater {
    model: choice.options
    Rectangle {
      id: opt
      required property var modelData
      readonly property bool on: modelData.value === choice.current
      width: word.implicitWidth + choice.page.sp(18)
      height: word.implicitHeight + choice.page.sp(9)
      radius: Style.cornerRadius
      color: on ? Qt.rgba(choice.page.accent.r, choice.page.accent.g, choice.page.accent.b, 0.16)
        : area.containsMouse && choice.page.handOn ? Style.hoverFill : "transparent"
      border.width: 1
      border.color: on ? Qt.rgba(choice.page.accent.r, choice.page.accent.g, choice.page.accent.b, 0.7)
        : Qt.rgba(choice.page.foreground.r, choice.page.foreground.g, choice.page.foreground.b, 0.14)
      Text {
        id: word
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: opt.modelData.text
        color: opt.on ? choice.page.foreground : area.containsMouse && choice.page.handOn ? choice.page.accent : choice.page.dim
        font.family: choice.page.fontFamily
        font.styleName: choice.page.fontStyle
        font.pixelSize: choice.page.fs(Style.font.bodySmall)
      }
      MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: choice.picked(opt.modelData.value)
        Tip { host: choice.page; shown: parent.containsMouse && choice.tip !== ""; text: choice.tip }
      }
    }
  }
}
