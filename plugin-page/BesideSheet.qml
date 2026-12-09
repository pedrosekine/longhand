import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui
import "Shortcuts.js" as Sc

// The sheet beside the note (2026-12-06, Pedro's pick 2A on the canvas,
// docs/explorations/peek-beside): a paper or a note opened from a peek
// (Shift+Enter) or with Alt+Shift+Enter, in a second sheet in the middle,
// the note kept where it is, each one a tab (Page.qml, tabs). A pane of
// its own while it is open: Alt+←/→ move into it and out, Esc in it goes
// back to the note (it stays open as its tab), Ctrl+W or its tab's ×
// closes it, and Back opens it again.
//
// A paper is the reader itself (PdfPane, `beside`). A note is shown to
// read; Enter or a double click swaps it with the note to write in it
// (Page.besideWrite), the one editor being the note's.
BorderSurface {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: bs
  required property Item page
  readonly property var b: page.beside
  readonly property var place: page.besidePlace
  readonly property bool hasKeys: (pdfLoader.item && (pdfLoader.item.keysRef.activeFocus || pdfLoader.item.findRef.activeFocus)) || noteKeys.activeFocus
  // One at a time (too narrow for both): shown while the keys are in it.
  property bool front: false
  // The paper's reader, for its room in the agent's pane (Paper.qml).
  readonly property Item pdfItem: pdfLoader.item
  // It stays in front while the keys go on to the agent's pane (paper and
  // chat, the laptop's reading pair); the keys back in the note bring the
  // note.
  Connections {
    target: bs.page
    // Read once the keys have settled: on their way into this sheet they
    // can pass through the note.
    function onHereChanged() { if (bs.page.here === "center") later.call(bs.backToNote) }
  }
  // The page the paper shown is at, from 1 (0: none).
  function currentPage() { return pdfLoader.item && bs.b && bs.b.kind === "pdf" ? pdfLoader.item.current + 1 : 0 }
  // Another tab shown in the same reader: at its own page.
  Connections {
    target: bs.page
    function onBesideChanged() {
      var b = bs.page.beside
      // A tab with no page of its own (opened without #page) opens where
      // it was last read (PdfPane.arrive), not at page 1.
      if (b && b.kind === "pdf" && pdfLoader.item) pdfLoader.item.pageAfter = b.page > 0 ? { page: b.page - 1, y: 0 } : null
      // A note's tab from its top, not where the one before was scrolled.
      if (b && b.kind === "note" && b.rel !== bs.noteWas) noteFlick.contentY = 0
      bs.noteWas = b && b.kind === "note" ? b.rel : ""
    }
  }
  property string noteWas: ""
  function backToNote() {
    if (bs.page.here === "center") bs.front = false
  }
  function takeKeys() {
    // Not shown at all (the dashboard, a PDF, a sheet over the note): the
    // keys stay where they are, never in a sheet no one sees.
    if (!bs.page.besideOn) return
    var shown = bs.visible
    bs.front = true
    // Folded away (one at a time), it is shown first, then given the keys.
    if (shown) bs.giveKeys()
    else later.call(bs.giveKeys)
  }
  function giveKeys() {
    if (!bs.page.besideOn) return
    if (pdfLoader.item) pdfLoader.item.keysRef.forceActiveFocus()
    else noteKeys.forceActiveFocus()
  }

  visible: page.besideOn && !!place && (!place.alone || front)
  z: place && place.alone ? 5 : 0
  x: place ? place.x : 0
  y: (page.alongside ? 0 : page.sheetMargin) + page.tabsH
  width: place ? place.width : 0
  height: (page.alongside ? parent.height : parent.height - page.sheetMargin * 2) - page.tabsH
  radius: page.alongside ? 0 : page.overlayRadius
  color: b && b.kind === "pdf" ? page.sunk : page.sheetColor
  borderSpec: page.cardSpec
  padding: page.sp(18)
  Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

  // A click anywhere on it is the keys into it; on a note, a double click
  // writes in it (Enter's).
  MouseArea {
    anchors.fill: parent
    onClicked: bs.takeKeys()
    onDoubleClicked: if (bs.b && bs.b.kind === "note") bs.page.besideWrite()
  }

  // In the window a hairline marks its inner edge, as each pane's.
  Rectangle {
    visible: page.alongside
    x: -bs.padding
    y: -bs.padding
    width: 1
    height: bs.height
    color: page.border
  }

  Item {
    id: head
    objectName: "besideHead"
    anchors.top: parent.top
    // On the note's head's row (its date, the seal), not a row of its own.
    anchors.topMargin: Math.max(page.sp(2), Math.round(page.headMid - bs.y - height / 2))
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: page.sp(16)
    anchors.rightMargin: page.sp(16)
    height: Math.max(nameText.implicitHeight, page.sp(24)) + page.sp(10)

    Text {
      id: nameText
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, buttons.x - page.sp(12))
      elide: Text.ElideRight
      textFormat: Text.PlainText
      // Its name is on its tab (2026-12-07, the review: it was said twice):
      // here only where it is in it. A note beside is to read.
      text: !b ? "" : b.kind === "pdf" ? (pdfLoader.item && pdfLoader.item.pages > 0 ? "p. " + (pdfLoader.item.current + 1) + " of " + pdfLoader.item.pages : "")
        : bs.page.keyName("besideWrite") + " or a double click: write in it (the note takes this tab)"
      color: bs.hasKeys ? page.foreground : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }
    Row {
      id: buttons
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: page.sp(8)
      // One at a time: the note it hides, a key away.
      PageButton {
        visible: !!bs.place && bs.place.alone && !bs.place.tabs
        page: bs.page
        small: true
        quiet: true
        text: "‹ " + bs.page.noteLabel
        key: bs.page.keyName("paneLeft")
        onClicked: bs.page.focusCenter()
      }
      // Closing is the tab's × (or Ctrl+W), one place for it.
    }
    // The keys' mark is the panes' frame (Page.qml), as on the chat; the
    // middle draws none, the note's own is its cursor.
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: 1
      color: page.border
    }
  }

  // A paper: the reader itself.
  Loader {
    id: pdfLoader
    active: !!bs.b && bs.b.kind === "pdf"
    anchors.top: head.bottom
    anchors.topMargin: page.sp(10)
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    sourceComponent: Component {
      PdfPane {
        anchors.fill: parent
        page: bs.page
        rel: bs.b ? bs.b.rel : ""
        beside: true
      }
    }
    onLoaded: if (bs.b && bs.b.page > 0) item.pageAfter = { page: bs.b.page - 1, y: 0 }
  }

  // A note: its words, to read.
  Flickable {
    id: noteFlick
    visible: !!bs.b && bs.b.kind === "note"
    anchors.top: head.bottom
    anchors.topMargin: page.sp(18)
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.leftMargin: page.sp(14)
    anchors.rightMargin: page.sp(14)
    clip: true
    acceptedButtons: Qt.NoButton
    contentWidth: width
    contentHeight: noteText.implicitHeight + page.sp(40)
    Text {
      id: noteText
      width: noteFlick.width
      textFormat: Text.MarkdownText
      wrapMode: Text.Wrap
      text: bs.page.besideText !== "" ? bs.page.besideText : "…"
      color: page.foreground
      linkColor: page.accent
      lineHeight: 1.35
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.body)
    }
  }
  // The sheet's keys, wherever they are in it (the live test sends them here).
  function key(event) {
    if (pdfLoader.item) return pdfLoader.item.key(event)
    if (bs.page.anywhereKey(event)) return true
    var step = page.sp(60), screen = Math.max(step, noteFlick.height - page.sp(60))
      var most = Math.max(0, noteFlick.contentHeight - noteFlick.height)
    if (Sc.hit(event, "besideClose")) bs.page.closeBeside()
    else if (Sc.hit(event, "besideOut")) bs.page.besideOut()
    else if (Sc.hit(event, "besideWrite")) bs.page.besideWrite()
    else if (Sc.hit(event, "besideDown")) noteFlick.contentY = Math.min(most, noteFlick.contentY + step)
    else if (Sc.hit(event, "besideUp")) noteFlick.contentY = Math.max(0, noteFlick.contentY - step)
    else if (Sc.hit(event, "besidePageDown")) noteFlick.contentY = Math.min(most, noteFlick.contentY + screen)
    else if (Sc.hit(event, "besidePageUp")) noteFlick.contentY = Math.max(0, noteFlick.contentY - screen)
    else return false
    return true
  }
  Item {
    id: noteKeys
    Keys.onPressed: function (event) { if (bs.key(event)) event.accepted = true }
  }
}
