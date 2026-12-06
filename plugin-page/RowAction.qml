import QtQuick
import qs.Commons

// A row's own action while the row is hovered (2026-12-06, the archive
// polish, sketch A): its word in the accent and its key as caps, on the
// row's right, well in from the row's end. The row's words are not
// narrowed for it (they would jump); they fade out under it, into the
// row's own fill (`fill`). Give it the row's height (anchors top and bottom).
Item {
  id: ra
  required property Item page
  property string text: ""
  property string key: ""               // Shortcuts.js id: its caps, and the tip's key
  property string tip: ""
  property color fill: page.hoverFill   // the row's colour under it, to fade into
  property color base: page.background  // what the row lies on: a row's fill is see-through
  readonly property color solid: Qt.tint(ra.base, ra.fill)
  property real inset: page.sp(8)
  signal clicked()
  readonly property bool hovered: area.containsMouse
  readonly property bool hot: area.containsMouse && page.handOn
  width: words.implicitWidth + ra.inset + page.sp(6)

  // The fade: the row's words thin out under the action, never cut.
  Rectangle {
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    width: parent.width + ra.page.sp(26)
    radius: Style.cornerRadius
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: Qt.rgba(ra.solid.r, ra.solid.g, ra.solid.b, 0) }
      GradientStop { position: ra.page.sp(24) / (ra.width + ra.page.sp(26)); color: ra.solid }
      GradientStop { position: 1; color: ra.solid }
    }
  }
  // Under the hand: a soft mark around the words, inside the row.
  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    anchors.right: words.right
    anchors.rightMargin: -ra.page.sp(4)
    width: words.implicitWidth + ra.page.sp(8)
    height: words.implicitHeight + ra.page.sp(4)
    radius: Style.cornerRadius
    color: ra.hot ? Qt.rgba(ra.page.accent.r, ra.page.accent.g, ra.page.accent.b, 0.14) : "transparent"
  }
  Row {
    id: words
    anchors.right: parent.right
    anchors.rightMargin: ra.inset
    anchors.verticalCenter: parent.verticalCenter
    spacing: ra.page.sp(6)
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: ra.text
      color: ra.page.accent
      font.family: ra.page.fontFamily
      font.styleName: ra.page.fontStyle
      font.pixelSize: ra.page.fs(Style.font.caption)
    }
    KeyCaps {
      anchors.verticalCenter: parent.verticalCenter
      visible: ra.key !== ""
      page: ra.page
      key: ra.key !== "" ? ra.page.keyName(ra.key) : ""
      size: Math.round(ra.page.fs(Style.font.caption) * 0.92)
    }
  }
  MouseArea {
    id: area
    anchors.fill: words
    anchors.margins: -ra.page.sp(4)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: ra.clicked()
    Tip { host: ra.page; act: ra.key; shown: parent.containsMouse && ra.tip !== ""; text: ra.page.tip(ra.tip, ra.key) }
  }
}
