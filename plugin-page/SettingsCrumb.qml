import QtQuick
import qs.Commons
import qs.Ui

// The top line of Settings' other sheets: "THE AGENT · WHAT IT KNOWS",
// its first word the way back for the mouse, as Esc is for the keys
// (2026-11-28, the settings pass: a mouse had no way back but to close
// Settings).
Row {
  id: crumb
  required property Item page
  required property string title
  // Where its first word goes back to: the section it is in (2026-11-30,
  // the settings page: Settings' rail is beside it), or the dashboard.
  property string backTo: crumb.page.settingsSectionTitle(crumb.page.settingsSection).toUpperCase()
  signal back()                               // each sheet says where: Settings, or the dashboard
  spacing: 0

  Text {
    textFormat: Text.PlainText
    text: "‹ " + crumb.backTo
    color: backArea.containsMouse && crumb.page.handOn ? crumb.page.accent : crumb.page.dim
    font.family: crumb.page.fontFamily
    font.styleName: crumb.page.fontStyle
    font.pixelSize: crumb.page.fs(Style.font.caption)
    MouseArea {
      id: backArea
      anchors.fill: parent
      anchors.margins: -crumb.page.sp(4)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: crumb.back()
      Tip { host: crumb.page; shown: parent.containsMouse; text: "Back to " + (crumb.backTo === "DASHBOARD" ? "the dashboard" : crumb.page.settingsSectionTitle(crumb.page.settingsSection)) + "   Esc" }
    }
  }
  Text {
    textFormat: Text.PlainText
    text: crumb.title === "" ? "" : " · " + crumb.title
    color: crumb.page.dim
    font.family: crumb.page.fontFamily
    font.styleName: crumb.page.fontStyle
    font.pixelSize: crumb.page.fs(Style.font.caption)
  }
}
