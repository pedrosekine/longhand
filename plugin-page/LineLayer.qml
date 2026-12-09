import QtQuick
import qs.Commons

// Moved out of Page.qml on 2026-12-09 (the split of the page into its
// parts): what is drawn in the note's gutter and under its words, below
// the editor in the note's Flickable: the agent's marks on a block, the
// click that opens a block's reply, the private blocks' paper and locks.
// `page` is the page, `flick` the note's Flickable.
Item {
  id: lineLayer
  required property Item page
  required property Item flick
  anchors.fill: parent

  // Gutter marks: a block in flight, a light travelling down it
  // for as long as the agent has it; a block with a reply, accent
  // until it has been read and dim after; one whose ask failed, in
  // the urgent colour, its chat saying why (2026-11-29). Nothing else is marked —
  // a block that could be sent is every block, and saying so was
  // noise (2026-10-15).
  Repeater {
    model: page.paint
    Item {
      required property var modelData
      // Under the hand, an answered block's bar widens in the
      // accent: it opens the chat (barArea below; the second pass).
      readonly property bool lit: page.barHover === modelData.hash && page.handOn
      visible: modelData.reply || modelData.sending || modelData.failed
      x: page.sp(2)
      y: modelData.y
      width: page.sp(lit ? 5 : 3)
      height: modelData.h
      clip: true

      Rectangle {
        anchors.fill: parent
        radius: Style.cornerRadius
        color: parent.modelData.sending ? page.dim
          : parent.lit ? page.accent : parent.modelData.failed ? page.urgent
          : parent.modelData.unread ? page.accent : page.dim
        opacity: parent.modelData.sending ? 0.3 : 1
        Behavior on color { ColorAnimation { duration: 240 } }
        Behavior on opacity { NumberAnimation { duration: 240 } }
      }

      // The light. It only runs while the block is away, so a mark
      // that moves means "still thinking" and a mark that rests
      // means "answered" — the two are never the same thing.
      Rectangle {
        id: spark
        width: parent.width
        height: Math.max(page.sp(20), parent.height * 0.5)
        radius: Style.cornerRadius
        visible: parent.modelData.sending
        gradient: Gradient {
          GradientStop { position: 0.0; color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0) }
          GradientStop { position: 0.5; color: page.accent }
          GradientStop { position: 1.0; color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0) }
        }
        // Standing at the bar's middle with Reduce Motion.
        y: (parent.height - height) / 2
        SequentialAnimation on y {
          running: spark.visible && !Style.reduceMotion
          loops: Animation.Infinite
          onStopped: spark.y = (spark.parent.height - spark.height) / 2
          NumberAnimation { from: -spark.height; to: spark.parent.height
                            duration: 1500; easing.type: Easing.InOutSine }
        }
      }
    }
  }
  // An answered block's bar opens its chat, as Ctrl+Enter in the
  // block does and as the dashboard's bar does (2026-11-25, the
  // mouse pass: it looked like the dashboard's and did nothing).
  // Over the bars, wider than them, so the narrow mark is easy to hit.
  Repeater {
    model: page.paint
    MouseArea {
      id: barArea
      required property var modelData
      visible: modelData.reply || modelData.failed
      x: 0
      y: modelData.y
      width: page.sp(10)
      height: modelData.h
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onContainsMouseChanged: page.barHover = containsMouse ? barArea.modelData.hash : (page.barHover === barArea.modelData.hash ? "" : page.barHover)
      onClicked: {
        var r = page.editorItem.rows[barArea.modelData.line]
        if (!r) return
        page.editorItem.setCursor(r.start + r.prefixLen, true)
        page.openBlockReply()
        page.mouseDid("ask")
      }
      Tip { host: page; shown: parent.containsMouse; text: page.tip("The agent's reply to it", "") }
    }
  }

  // Private blocks, sunk into the darker paper, and their locks in
  // the gutter (B · Paper). Under the words.
  Repeater {
    model: page.privatePaint
    Item {
      required property var modelData
      x: 0
      // Over exactly the block's lines: its margin above and below
      // is inside them (NoteEditor's paperPad), so the paper never
      // reaches over the line before or after it.
      y: modelData.y
      width: lineLayer.flick.width
      height: modelData.h
      // The gutter is narrow (the agent's marks live there): the
      // paper reaches a little into it, the lock stands left of it.
      Rectangle {
        x: page.gutter - page.sp(5)
        width: page.editorItem.width + page.sp(10)
        height: parent.height
        radius: Style.cornerRadius
        color: page.sunk
      }
      LockMark {
        x: Math.max(0, page.gutter - page.sp(5) - width - page.sp(3))
        y: Math.round(modelData.lockY - modelData.y - height / 2)
        width: page.sp(10)
        color: page.magenta
        // What the lock means, for the hand (2026-12-09). Its hint only: a
        // click here would act on a block the cursor is not in, so it
        // passes to what is under it.
        MouseArea {
          id: lockArea
          anchors.fill: parent
          anchors.margins: -page.sp(3)
          hoverEnabled: true
          acceptedButtons: Qt.NoButton
          Tip { host: page; shown: lockArea.containsMouse
                text: page.tips([["Private: the agent never reads this block", ""], ["Not private, from its lines", "privateBlock"]]) }
        }
      }
    }
  }
}
