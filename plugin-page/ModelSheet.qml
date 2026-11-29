import Quickshell
import QtQuick
import qs.Commons
import qs.Ui

// Which model answers (Settings → The agent, picked and Enter;
// docs/install.md): the first run's model question again, drawn in
// Settings' place. A "not now" undone, or another model chosen, without
// editing config.json: `longhand-agent setup model` changes the model alone
// in it, a copy kept first. Esc goes back; `page` is the page itself.
BorderSurface {
  id: modelSheet
  required property Item page
  required property var svc
  readonly property var content: page.contentItem
  property alias setupRef: modelSetup
  // "model": which model answers; "notes": where the notes are (the first
  // run's folder question, 2026-11-29). The same sheet, its own question.
  property string view: "model"

  visible: page.centerView === "settings" && page.settingsView === view
  x: page.wideX
  Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
  y: page.alongside ? 0 : page.sheetMargin
  width: page.wideWidth
  height: page.alongside ? content.height : content.height - page.sheetMargin * 2
  radius: page.alongside ? 0 : page.overlayRadius
  color: page.background
  borderSpec: page.cardSpec
  padding: page.sheetPadding

  MouseArea { anchors.fill: parent; onClicked: modelSetup.focusKeys() }

  Item {
    anchors.fill: parent
    anchors.topMargin: modelSheet.contentTopInset
    anchors.rightMargin: modelSheet.contentRightInset
    anchors.bottomMargin: modelSheet.contentBottomInset
    anchors.leftMargin: modelSheet.contentLeftInset

    Item {
      width: Math.min(parent.width, Math.round(page.measure * 1.45))
      x: Math.round((parent.width - width) / 2)
      height: parent.height

      SettingsCrumb {
        id: modelTitle
        page: modelSheet.page
        anchors.top: parent.top
        anchors.left: parent.left
        title: modelSheet.view === "notes" ? "YOUR NOTES" : "THE MODEL"
        onBack: page.closeModel()
      }

      SetupSheet {
        id: modelSetup
        page: modelSheet.page
        svc: modelSheet.svc
        mode: modelSheet.view
        shown: modelSheet.visible
        anchors.top: modelTitle.bottom
        anchors.topMargin: page.sp(18)
        // Its words in line with the crumb, the whole column wide; the
        // selection bar reaches past them (SetupSheet.qml, inset).
        anchors.left: parent.left
        anchors.leftMargin: -modelSetup.inset
        anchors.right: parent.right
        anchors.rightMargin: -modelSetup.inset
        anchors.bottom: parent.bottom
        onDone: page.closeModel()
      }
    }
  }
}
