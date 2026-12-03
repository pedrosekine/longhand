import QtQuick
import qs.Commons

// What `@` offers to point at, under the words typed after it: blocks of the
// open note, open tasks of other days, notes and papers the agent may see
// (Page.updateDayMention). The same list in every box of the agent's panes
// (slice 2 of "One conversation"): ↑↓ move, Enter or Tab picks, Esc closes,
// a click picks.
Column {
  id: list
  required property Item page
  property bool shown: false
  signal picked()
  visible: shown
  spacing: 0

  // Nothing by that name: said, so Enter is not a surprise (it closes the
  // list first; the next one sends the words as written).
  Text {
    visible: list.shown && !!page.dayMention && page.dayMention.items.length === 0
    width: list.width
    leftPadding: page.sp(4)
    textFormat: Text.PlainText
    elide: Text.ElideRight
    text: page.dayMention ? "nothing called “" + (page.dayMention.sigil || "@") + page.dayMention.query + "” · " + page.keyName("mentionClose") + " closes" : ""
    color: page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
  }
  Repeater {
    model: list.shown && page.dayMention ? page.dayMention.items : []
    Rectangle {
      required property var modelData
      required property int index
      width: list.width
      height: mentionText.implicitHeight + page.sp(4)
      radius: Style.cornerRadius
      color: page.dayMentionFocus === index ? Style.selectedFill : mentionArea.containsMouse && page.handOn ? Style.hoverFill : "transparent"
      Text {
        id: mentionText
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: page.sp(4)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: "↳ " + modelData.head
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      MouseArea {
        id: mentionArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { page.dayMentionFocus = index; page.pickDayMention(index); list.picked() }
      }
    }
  }
}
