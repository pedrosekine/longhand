import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui

// The faces installed, under the writing or code font's row (2026-11-30,
// the settings page): each name drawn in its own face, words typed narrow
// them, ↑↓ pick one, Enter takes it, Esc keeps the one in use (Page.qml,
// fontKey). The first row, while nothing is typed, is the page's own.
Column {
  id: pick
  required property Item page
  required property string kind
  property alias field: field
  readonly property bool open: page.fontPicking === kind
  readonly property string inUse: kind === "font" ? String(page.settingsData.font || "") : String(page.settingsData.codeFont || "")
  visible: open
  width: parent ? parent.width : 0
  height: open ? implicitHeight : 0
  spacing: page.sp(8)

  TextField {
    FieldMenu { page: pick.page; field: parent }
    id: field
    width: parent.width
    placeholderText: pick.kind === "codeFont" ? "find a face (monospaced ones first)" : "find a face"
    font.family: pick.page.fontFamily
    font.styleName: pick.page.fontStyle
    font.pixelSize: pick.page.fs(Style.font.body)
    foreground: pick.page.foreground
    onTextChanged: if (pick.open) { pick.page.fontQuery = text; pick.page.fontFocus = 0 }
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function (event) { if (pick.page.fontKey(event)) event.accepted = true }
  }

  Text {
    visible: pick.open && pick.page.fontList.length === 0
    textFormat: Text.PlainText
    text: "No face installed is called that."
    color: pick.page.faint
    font.family: pick.page.fontFamily
    font.styleName: pick.page.fontStyle
    font.pixelSize: pick.page.fs(Style.font.bodySmall)
  }

  ListView {
    id: list
    width: parent.width
    height: Math.min(contentHeight, pick.page.sp(34) * 7)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: pick.open ? pick.page.fontList : []
    QC.ScrollBar.vertical: ScrollMark { id: listBar; page: pick.page }
    delegate: Rectangle {
      id: face
      required property var modelData
      required property int index
      readonly property bool on: index === pick.page.fontFocus
      width: list.width - listBar.lane   // clear of the scroll bar (2026-12-02)
      height: pick.page.sp(34)
      radius: Style.cornerRadius
      color: on ? Style.selectedFill : faceArea.containsMouse && pick.page.handOn ? Style.hoverFill : "transparent"
      Text {
        anchors.left: parent.left
        anchors.leftMargin: pick.page.sp(10)
        anchors.right: used.left
        anchors.rightMargin: pick.page.sp(10)
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: face.modelData === "" ? "The page's own" : face.modelData
        color: pick.page.foreground
        font.family: face.modelData === "" ? (pick.kind === "codeFont" ? Style.font.family : pick.page.fontFamily) : face.modelData
        font.pixelSize: pick.page.fs(Style.font.body)
      }
      Text {
        id: used
        anchors.right: parent.right
        anchors.rightMargin: pick.page.sp(10)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: face.modelData === pick.inUse ? "in use" : ""
        color: pick.page.faint
        font.family: pick.page.fontFamily
        font.styleName: pick.page.fontStyle
        font.pixelSize: pick.page.fs(Style.font.caption)
      }
      MouseArea {
        id: faceArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pick.page.setFont(pick.kind, face.modelData)
      }
    }
  }
  Connections {
    target: pick.page
    function onFontFocusChanged() { if (pick.open) list.positionViewAtIndex(pick.page.fontFocus, ListView.Contain) }
  }
}
