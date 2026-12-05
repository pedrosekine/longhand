import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui

// The faces installed, under the writing or code font's row (2026-11-30,
// the settings page): each name drawn in its own face, words typed narrow
// them, ↑↓ pick one, Enter takes it, Esc keeps the one in use (Page.qml,
// fontKey). One row a family, its variants found by their own words
// (Faces.js); first, while nothing is typed, "System" (the desktop's face,
// followed as it changes) and the page's own (2026-12-05).
Column {
  id: pick
  required property Item page
  required property string kind
  property alias field: field
  readonly property bool open: page.fontPicking === kind
  readonly property string inUse: page.fontInUse(kind)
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
      color: on ? pick.page.selectedFill : faceArea.containsMouse && pick.page.handOn ? pick.page.hoverFill : "transparent"
      readonly property bool isSystem: modelData.face === "system"
      Text {
        id: label
        anchors.left: parent.left
        anchors.leftMargin: pick.page.sp(10)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, used.x - x - detail.implicitWidth - pick.page.sp(20))
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: face.modelData.label
        color: pick.page.foreground
        font.family: face.isSystem ? (pick.kind === "codeFont" ? pick.page.systemCodeFace : pick.page.systemFace)
          : face.modelData.face === "" ? (pick.kind === "codeFont" ? Style.font.family : pick.page.fontFamily) : face.modelData.face
        font.pixelSize: pick.page.fs(Style.font.body)
      }
      // What System is now, and how many more faces a family's row holds.
      Text {
        id: detail
        anchors.left: label.right
        anchors.leftMargin: pick.page.sp(10)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: face.isSystem ? (pick.kind === "codeFont" ? pick.page.systemCodeFaceName : pick.page.systemFaceName)
          : face.modelData.more > 0 ? "+" + face.modelData.more : ""
        color: pick.page.faint
        font.family: pick.page.fontFamily
        font.styleName: pick.page.fontStyle
        font.pixelSize: pick.page.fs(Style.font.caption)
      }
      Text {
        id: used
        anchors.right: parent.right
        anchors.rightMargin: pick.page.sp(10)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: face.modelData.face === pick.inUse || face.modelData.members.indexOf(pick.inUse) >= 0 ? "in use" : ""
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
        onClicked: pick.page.setFont(pick.kind, face.modelData.face)
      }
    }
  }
  Connections {
    target: pick.page
    function onFontFocusChanged() { if (pick.open) list.positionViewAtIndex(pick.page.fontFocus, ListView.Contain) }
  }
}
