import QtQuick
import qs.Commons

// A row of settings ↑↓ can pick (Page.qml, settingsKinds): its name and a
// line on it on the left, its control on the right (2026-11-30, the
// settings page: until then a row was its words and its verbs run
// together, and every row had to be read to find one). The control goes
// under the words in a narrow column, or when the row asks (`stacked`: a
// field the column wide). A click picks it too; `chosen` lets the sheet
// give the keys back to its field. Drawn only while Settings shows it
// (Page.qml, settingsShown): its section, or what the find box found.
Item {
  id: row
  required property Item page
  required property string kind
  property string label: page.settingsMeta[kind] ? page.settingsMeta[kind].label : ""
  property string hint: ""
  property color hintColor: page.faint
  property bool stacked: false
  default property alias content: controls.data
  property alias below: belowArea.data
  signal chosen()
  signal focused(Item item)

  readonly property bool picked: page.settingsFocus === page.settingsAt(kind)
  // Only while Settings' main sheet is drawn: hidden, its picked row took
  // the pointer's mark from the note or the dashboard.
  readonly property bool lit: picked && visible && page.here === "center" && page.centerView === "settings" && page.settingsView === "main"
  readonly property bool under: stacked || width < page.sp(440) || controls.implicitWidth > width * 0.58
  onPickedChanged: if (picked) row.focused(row)
  onLitChanged: page.selected(row, "center", lit)
  Component.onCompleted: if (lit) page.selected(row, "center", true)
  visible: page.settingsShown(kind, -1)
  width: parent ? parent.width : 0
  height: visible ? col.implicitHeight + page.sp(18) : 0

  Rectangle {
    anchors.fill: parent
    anchors.leftMargin: -page.sp(12)
    anchors.rightMargin: -page.sp(12)
    radius: Style.cornerRadius
    color: row.picked ? Style.selectedFill : rowHover.hovered && page.handOn ? Style.hoverFill : "transparent"
  }
  HoverHandler { id: rowHover; enabled: !row.picked }
  MouseArea {
    anchors.fill: parent
    cursorShape: row.picked ? Qt.ArrowCursor : Qt.PointingHandCursor
    onClicked: { page.settingsFinding = false; page.settingsFocus = page.settingsAt(row.kind); row.chosen() }
  }

  Column {
    id: col
    y: page.sp(9)
    width: parent.width
    spacing: page.sp(10)

    Item {
      width: parent.width
      height: row.under ? words.height + (controls.children.length > 0 ? page.sp(10) + controls.height : 0)
        : Math.max(words.height, controls.height)

      Column {
        id: words
        width: row.under ? parent.width : Math.max(0, parent.width - controls.width - page.sp(28))
        y: row.under ? 0 : Math.round((parent.height - height) / 2)
        spacing: page.sp(3)
        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: row.label
          color: page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }
        Text {
          visible: text !== ""
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: row.hint
          color: row.hintColor
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
      }

      Row {
        id: controls
        x: row.under ? 0 : parent.width - width
        y: row.under ? words.height + page.sp(10) : Math.round((parent.height - height) / 2)
        spacing: page.sp(8)
      }
    }

    // What opens under the row, the column wide: the faces to choose from.
    Column {
      id: belowArea
      width: parent.width
      visible: childrenRect.height > 0
    }
  }
}
