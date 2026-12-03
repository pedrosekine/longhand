import QtQuick
import qs.Commons

// The quiet line under the date (2026-11-29; Updates.qml): "Longhand
// v0.2.0 is out · what's new · update · not now", while a newer release
// is out and its line was not put away (per version: the next one says
// itself again). Small and faint, as the way back to today is; never a
// pop-up, a sound or a mark on the seal (docs/brand/README.md). It says
// an update on its way too, and one that did not end well, with its log,
// until that is seen. The keys: the action "whatsNew" opens the card,
// where Enter updates and Del is "not now" (WhatsNewSheet.qml).
Item {
  id: line
  required property Item page
  readonly property var up: page.updates
  readonly property string mode: up.failed ? "failed" : up.startError !== "" ? "startError" : up.updating ? "updating" : up.notice ? "notice" : ""
  visible: mode !== "" && !page.whatsNewOpen && !page.noteService.needsSetup
  height: visible ? row.implicitHeight : 0

  Flow {
    id: row
    width: parent.width
    spacing: page.sp(8)

    Text {
      id: said
      textFormat: Text.PlainText
      width: Math.min(implicitWidth, row.width)
      elide: Text.ElideRight
      text: line.mode === "failed" ? "The update did not finish: " + (line.up.lastUpdate.why || "it stopped") + "."
        : line.mode === "startError" ? line.up.startError
        : line.mode === "updating" ? "Updating to " + line.up.latest + "… " + (page.inShell ? "the page reloads by itself" : "Longhand quits and opens again")
        : "Longhand " + line.up.latest + " is out"
      color: line.mode === "failed" || line.mode === "startError" ? page.urgent : line.mode === "updating" ? page.accent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    Repeater {
      model: line.mode === "failed" ? [
          { words: "the log", tip: "What the update said: " + line.up.lastUpdate.log, act: "log" },
          { words: "ok", tip: "Seen: the line goes", act: "ack" }]
        : line.mode === "notice" ? [
          { words: "what's new", tip: page.tip("What is new in " + line.up.latest + ", before you update", "whatsNew"), act: "whatsNew", key: "whatsNew" },
          { words: "update", tip: page.tips([["Update to " + line.up.latest + " now", ""], ["…or read what is new first, and Enter there", "whatsNew"]]), act: "update" },
          { words: "not now", tip: "Not this version: the line goes until the next one", act: "hide" }]
        : []
      Row {
        required property var modelData
        spacing: page.sp(8)
        Text {
          textFormat: Text.PlainText
          text: "·"
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
        Text {
          id: word
          textFormat: Text.PlainText
          text: modelData.words
          color: wordArea.containsMouse && page.handOn ? page.accent : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
          MouseArea {
            id: wordArea
            anchors.fill: parent
            anchors.topMargin: -page.sp(5); anchors.bottomMargin: -page.sp(5)
            anchors.leftMargin: -page.sp(3); anchors.rightMargin: -page.sp(3)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: page.updateLineDo(modelData.act)
            Tip { host: line.page; shown: parent.containsMouse; text: modelData.tip }
          }
          KeyBadge {
            host: line.page
            act: modelData.key || ""
            place: !!modelData.key
            anchors.top: parent.bottom
            anchors.topMargin: line.page.sp(4)
            anchors.horizontalCenter: parent.horizontalCenter
          }
        }
      }
    }
  }
}
