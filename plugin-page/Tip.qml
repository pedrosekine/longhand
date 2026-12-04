import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui

// A hover's hint (docs/hints.md). Shown only while the hand is on the
// mouse (the page's `handOn`, 2026-10-30), and warm: the first waits, and
// while one is open, or just after, the next opens at once, so a row of
// words read with the mouse is one strip, not a wait at each.
//
// Drawn as keycaps (2026-10-30, the canvas's direction 1): on the darker
// paper with a faint edge, what it does on the left and its key on the
// right, each part of the key a cap. The text is the page's `tip()` /
// `tips()`, read back: a line is "words   key" (three spaces), words
// after ": " go under the first in the faint ink, and a line "—" is a rule.
// Built lazily: there are over a hundred Tip sites (several inside Repeaters),
// so the PanelToolTip, GridLayout and KeyCaps only exist while hovered.
Item {
  id: tip
  required property Item host   // the page
  property bool shown: false    // the mouse is on its thing
  property string act: ""       // what a click on it does, as a key would (C)
  property string text: ""
  property bool isOpen: false
  visible: false
  width: 0
  height: 0

  Loader {
    id: loader
    active: (tip.shown && tip.host.handOn && tip.text !== "") || tip.isOpen
    sourceComponent: tooltipComp
  }

  Component {
    id: tooltipComp
    PanelToolTip {
      id: popup
      parent: tip.parent
      visible: tip.shown && tip.host.handOn && tip.text !== ""
      text: tip.text
      delay: tip.host.tipWarm ? 0 : 500
      onOpened: { tip.isOpen = true; tip.host.tipOpened() }
      onClosed: { tip.isOpen = false; tip.host.tipClosed() }
      Component.onDestruction: if (popup.opened) { tip.isOpen = false; tip.host.tipClosed() }

      readonly property color edge: Qt.rgba(tip.host.foreground.r, tip.host.foreground.g, tip.host.foreground.b, 0.16)
      readonly property int size: tip.host.fs(Style.font.bodySmall)
      // The words wrap at a short paragraph's width, and never past the
      // window (2026-11-30: a Settings section's sentence was one line wider
      // than the window, cut at both edges).
      readonly property real wordsMax: Math.max(tip.host.sp(160), Math.min(tip.host.sp(420), tip.host.width - tip.host.sp(140)))
      // Each line as cells for the grid: the words, then the key's caps.
      readonly property var cells: {
        var out = []
        popup.text.split("\n").forEach(function (line) {
          if (line === "—") { out.push({ kind: "rule" }); return }
          var parts = line.split(/ {3,}/)
          var words = parts[0], c = words.indexOf(": ")
          var key = parts.length > 1 ? parts.slice(1).join(" ") : ""
          out.push({ kind: "words", words: c > 0 ? words.substring(0, c) : words, more: c > 0 ? words.substring(c + 2) : "" })
          // "no key (… gives it one)" is words, not a key.
          out.push(key.indexOf("no key") === 0 ? { kind: "words", words: "", more: key }
                   : { kind: "key", caps: key === "" ? [] : key.split(/\+(?=.)/) })
        })
        return out
      }

      padding: tip.host.sp(9)
      background: Rectangle {
        radius: tip.host.overlayRadius
        color: tip.host.sunk
        border.width: 1
        border.color: popup.edge
      }
      contentItem: GridLayout {
        columns: 2
        columnSpacing: tip.host.sp(18)
        rowSpacing: tip.host.sp(6)
        Repeater {
          model: popup.cells
          Loader {
            required property var modelData
            Layout.alignment: modelData.kind === "key" ? Qt.AlignRight | Qt.AlignTop : Qt.AlignLeft | Qt.AlignTop
            Layout.columnSpan: modelData.kind === "rule" ? 2 : 1
            Layout.fillWidth: modelData.kind === "rule"
            sourceComponent: modelData.kind === "rule" ? rule : modelData.kind === "key" ? caps : words
            property var cell: modelData
          }
        }
      }

      Component {
        id: words
        Column {
          spacing: tip.host.sp(1)
          Text {
            visible: text !== ""
            width: Math.min(implicitWidth, popup.wordsMax)
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: parent.parent.cell.words
            color: tip.host.foreground
            font.family: tip.host.fontFamily
            font.styleName: tip.host.fontStyle
            font.pixelSize: popup.size
          }
          Text {
            visible: text !== ""
            width: Math.min(implicitWidth, popup.wordsMax)
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: parent.parent.cell.more
            color: tip.host.faint
            font.family: tip.host.fontFamily
            font.styleName: tip.host.fontStyle
            font.pixelSize: popup.size
          }
        }
      }

      // The key's caps, drawn as everywhere else (KeyCaps.qml).
      Component {
        id: caps
        KeyCaps {
          page: tip.host
          size: popup.size
          parts: parent && parent.cell ? parent.cell.caps : []
        }
      }

      Component {
        id: rule
        Rectangle { implicitHeight: 1; color: popup.edge }
      }
    }
  }

  // A plain click on its thing: the page may name the key that does the
  // same (docs/hints.md, C). A Ctrl- or Shift-click is another action.
  Connections {
    target: tip.act !== "" ? tip.parent : null
    ignoreUnknownSignals: true
    function onClicked(mouse) {
      if (!(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) tip.host.mouseDid(tip.act)
    }
  }
}
