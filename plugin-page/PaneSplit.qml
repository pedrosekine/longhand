import QtQuick
import qs.Commons

// Which split the agent's pane is in, at its header's right: the mode
// drawn and its word — an open book and "reading" (the middle wide), two
// speech bubbles and "discussing" (the chat wide). A click flips (Alt+Z);
// under the mouse it names the three ways to size the pane, and the page
// draws where the other split would put the edge (Page.qml, splitPreview),
// so the click's result is seen before it is made.
//
// 2026-12-02, the glyph study (look "I with icons"): until then a small
// window with the chat's share filled (2026-11-22, chat-width look b),
// which looked like the agent's door in the top line (PaneIcon.qml) a few
// centimetres away. The mode is drawn, not the layout, so nothing on the
// screen looks like a door but the doors.
Item {
  id: split
  required property Item page
  readonly property bool shown: page.paneSizable
  readonly property string word: page.paneAlone ? "the chat" : page.paneSplit
  readonly property bool hot: (area.containsMouse && page.handOn) || page.splitPeek
  // The chat wide (discussing, or the chat alone over the middle) or not.
  readonly property bool talking: page.paneAlone || page.paneSplit === "discussing"
  visible: shown
  implicitWidth: shown ? row.implicitWidth + page.sp(12) : 0
  implicitHeight: shown ? row.implicitHeight + page.sp(4) : 0

  Row {
    id: row
    anchors.centerIn: parent
    spacing: page.sp(6)
    // The mode, on the 15 × 11 grid of the study's mock-up.
    Canvas {
      id: mode
      anchors.verticalCenter: parent.verticalCenter
      width: page.sp(17)
      height: Math.round(width * 11 / 15)
      readonly property color ink: label.color
      readonly property bool talking: split.talking
      onInkChanged: requestPaint()
      onTalkingChanged: requestPaint()
      onWidthChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var sx = width / 15, sy = height / 11
        ctx.scale(sx, sy)
        ctx.lineWidth = Math.max(1, page.sp(1.1)) / Math.min(sx, sy)
        ctx.lineJoin = "round"
        ctx.lineCap = "round"
        ctx.strokeStyle = ink
        ctx.beginPath()
        if (!talking) {
          // An open book: two pages from the spine.
          ctx.moveTo(7.5, 2.2)
          ctx.bezierCurveTo(6, 1, 3.6, 0.8, 1, 1.2)
          ctx.lineTo(1, 9.6)
          ctx.bezierCurveTo(3.6, 9.2, 6, 9.6, 7.5, 10.6)
          ctx.bezierCurveTo(9, 9.6, 11.4, 9.2, 14, 9.6)
          ctx.lineTo(14, 1.2)
          ctx.bezierCurveTo(11.4, 0.8, 9, 1, 7.5, 2.2)
          ctx.lineTo(7.5, 10.6)
        } else {
          // Two speech bubbles, the second behind the first.
          ctx.moveTo(1.6, 0.8)
          ctx.lineTo(9.4, 0.8)
          ctx.quadraticCurveTo(10.4, 0.8, 10.4, 1.8)
          ctx.lineTo(10.4, 5.8)
          ctx.quadraticCurveTo(10.4, 6.8, 9.4, 6.8)
          ctx.lineTo(5, 6.8)
          ctx.lineTo(2.6, 8.8)
          ctx.lineTo(2.6, 6.8)
          ctx.lineTo(1.6, 6.8)
          ctx.quadraticCurveTo(0.6, 6.8, 0.6, 5.8)
          ctx.lineTo(0.6, 1.8)
          ctx.quadraticCurveTo(0.6, 0.8, 1.6, 0.8)
          ctx.moveTo(10.4, 3.4)
          ctx.lineTo(13.4, 3.4)
          ctx.quadraticCurveTo(14.4, 3.4, 14.4, 4.4)
          ctx.lineTo(14.4, 8)
          ctx.quadraticCurveTo(14.4, 9, 13.4, 9)
          ctx.lineTo(12.8, 9)
          ctx.lineTo(12.8, 10.6)
          ctx.lineTo(10.8, 9)
          ctx.lineTo(8, 9)
          ctx.quadraticCurveTo(7, 9, 7, 8)
          ctx.lineTo(7, 6.8)
        }
        ctx.stroke()
      }
    }
    Text {
      id: label
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: split.word
      // The header's rule for a thing to click: faint at rest, the accent
      // under the hand.
      color: split.hot ? page.accent : page.faint
      Behavior on color { ColorAnimation { duration: 160 } }
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    // Flipped, the edge is where the preview was: it goes until the hand
    // comes back, rather than at once pointing the other way.
    // One at a time there is no split to flip: the click does what the
    // tip says, the middle shown and the chat in its strip, as the
    // middle's strip does the other way (2026-12-09, the review).
    onClicked: {
      page.splitPeek = false
      if (!page.paneAlone) page.flipPane()
      else if (page.tabsFront === "beside") page.focusPane("beside")
      else page.focusCenter()
    }
    // The other split's edge drawn while this is pointed at.
    onContainsMouseChanged: if (split.visible) page.splitPeek = containsMouse && !page.paneAlone
  }
  // Hidden while pointed at (a flip from under it, the pane gone): no
  // preview left behind.
  onVisibleChanged: if (!visible) page.splitPeek = false
  Tip { host: split.page; act: split.page.paneAlone ? "paneLeft" : "paneFlip"; shown: area.containsMouse; text: split.page.paneTip }
}
