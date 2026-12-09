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

  readonly property bool here: page.centerView === "settings" && page.settingsView === view
  visible: here
  // Left mid sign-in (the crumb, another of Settings' pages, Settings
  // closed): the sign-in stops as Esc stops it, not left running with no
  // sheet to say so (2026-12-09). The page put away is not leaving: the
  // browser is where the sign-in goes on.
  onHereChanged: if (!here && modelSetup.signing !== "") modelSetup.stopSignIn()
  // In Settings' detail, beside its rail (2026-11-30, the settings page).
  x: page.settingsSheetItem.panelX
  y: page.settingsSheetItem.panelY
  width: page.settingsSheetItem.panelWidth
  height: page.settingsSheetItem.panelHeight
  radius: 0
  color: page.background
  borderSpec: Border.none()
  padding: 0

  MouseArea { anchors.fill: parent; onClicked: modelSetup.focusKeys() }

  Item {
    anchors.fill: parent
    anchors.topMargin: modelSheet.contentTopInset
    anchors.rightMargin: modelSheet.contentRightInset
    anchors.bottomMargin: modelSheet.contentBottomInset
    anchors.leftMargin: modelSheet.contentLeftInset

    Item {
      width: parent.width
      height: parent.height

      SettingsCrumb {
        id: modelTitle
        page: modelSheet.page
        anchors.top: parent.top
        anchors.left: parent.left
        title: modelSheet.view === "notes" ? "NOTES FOLDER" : modelSheet.view === "fallback" ? "FALLBACK MODEL" : "THE MODEL"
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
