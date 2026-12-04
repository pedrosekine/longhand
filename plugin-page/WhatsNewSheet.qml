import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui
import "Notes.js" as Notes

// What's new (2026-11-29; Updates.qml, tools/updates.py): a small card
// over the middle, as the switcher is, closed by Esc or a click outside
// it. Two ways in, one card:
// - "release": a newer Longhand is out (the line under the date, the
//   menu's "Update to …"): its notes as GitHub has them, and the update a
//   key away — Enter updates, O opens the release on GitHub, Del puts the
//   line away until the next version. A few versions behind, the notes of
//   every one past yours, newest first (tools/updates.py, gap_notes).
// - "installed": the version you have (Settings → Updates, About Longhand,
//   and once by itself after an update): its section of CHANGELOG.md,
//   whether a newer one is out, and Ctrl+R to look now.
// Every action is a word in its foot, with its key, and a click on it does
// what the key does. `page` is the page.
Rectangle {
  id: card
  required property Item page
  readonly property var up: page.updates
  readonly property bool release: page.whatsNewMode === "release" && up.newer
  property alias keysRef: keysCatch

  visible: page.whatsNewOpen
  z: 90
  width: Math.min(page.sp(600), parent.width - page.sp(32))
  x: Math.round((parent.width - width) / 2)
  y: Math.max(page.sp(8), Math.min(page.sp(64), Math.round(parent.height * 0.09)))
  height: col.implicitHeight + page.sp(36)
  radius: page.overlayRadius
  color: page.background
  border.width: 1
  border.color: page.faint

  Item {
    id: keysCatch
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function (event) { if (page.whatsNewKey(event)) event.accepted = true }
  }
  // A click inside is no click outside; the wheel stays in the card.
  MouseArea { anchors.fill: parent; onClicked: keysCatch.forceActiveFocus(); onWheel: function (wheel) { wheel.accepted = true } }

  readonly property string title: card.release ? "WHAT'S NEW · " + up.latest.toUpperCase()
    : up.base !== "" ? "WHAT'S NEW IN " + up.base.toUpperCase() : "LONGHAND"
  function scrollNotes(d, byPage) {
    var maxY = Math.max(0, notesFlick.contentHeight - notesFlick.height)
    if (maxY <= 0) return
    var step = byPage ? Math.max(page.sp(60), notesFlick.height - page.sp(24)) : page.sp(42)
    notesFlick.contentY = Math.max(0, Math.min(maxY, notesFlick.contentY + d * step))
  }
  readonly property string headline: card.release ? "Longhand " + up.latest + " is out"
    : "Longhand " + (up.version !== "" ? up.version : "(its version unknown)")
  // Where this one stands, in a line.
  readonly property string standing: {
    if (card.release) {
      var pub = up.status && up.status.published ? up.status.published + ". " : ""
      // Several versions behind: each one's notes follow, newest first.
      var behind = up.status && up.status.behind ? up.status.behind.length : 0
      return pub + "You have " + up.version + (behind > 1 ? ", " + behind + " versions behind: what is new in each." : ".")
    }
    if (up.looking) return "Looking for a newer one (one request to GitHub)…"
    if (up.newer) return up.latest + " is out."
    if (up.status && up.status.error) return "GitHub could not be reached; nothing changed. " + page.keyName("whatsNewLook") + " tries again."
    var when = up.status ? Notes.looked(up.status.checked, Date.now()) : ""
    if (up.status && up.status.latest && when !== "") return "The newest (looked " + when + ")."
    return page.settingsData.updateCheck !== false ? "Not looked for a newer one yet." : "The daily look is off (Settings → Updates)."
  }
  readonly property string notesText: card.release ? (up.status ? String(up.status.notes || "") : "")
    : (up.status ? String(up.status.changes || "") : "")
  readonly property var notes: Notes.lines(card.notesText)
  // How the update goes, said before it is chosen.
  readonly property string how: !up.newer ? ""
    : up.status && up.status.kind === "clone" ? "A git clone: the update is `git pull --ff-only`, then the install again."
    : page.inShell ? "The page reloads by itself once it is done."
    : "Longhand quits, updates and opens again; what you typed is saved first."
  readonly property var acts: [
    { act: "whatsNewUpdate", words: "update to " + up.latest, shown: up.newer && !up.updating },
    { act: "whatsNewRelease", words: card.release ? "on GitHub" : "releases on GitHub", shown: true },
    { act: "whatsNewHide", words: "not this version", shown: card.release && up.notice },
    { act: "whatsNewLook", words: "look now", shown: !card.release && !up.looking },
    { act: "", key: "Esc", words: "close", shown: true }
  ].filter(function (a) { return a.shown })

  Column {
    id: col
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: page.sp(18)
    spacing: page.sp(8)

    Text {
      textFormat: Text.PlainText
      text: card.title
      color: page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
    Text {
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: card.headline
      color: page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.body)
    }
    Text {
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: card.standing
      color: up.newer && !card.release ? page.accent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    Item { width: 1; height: page.sp(4) }

    Flickable {
      id: notesFlick
      acceptedButtons: Qt.NoButton
      QC.ScrollBar.vertical: ScrollMark { page: card.page }
      TouchScroll { flickable: notesFlick }
      width: parent.width
      height: Math.min(notesCol.implicitHeight, Math.max(page.sp(80), card.parent ? card.parent.height * 0.5 : page.sp(360)))
      contentWidth: width
      contentHeight: notesCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      Column {
        id: notesCol
        width: notesFlick.width - page.sp(12)
        spacing: page.sp(6)
        Text {
          visible: card.notes.length === 0
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: card.release ? "No notes came with it; " + page.keyName("whatsNewRelease") + " opens the release on GitHub."
            : "Nothing is written for this version in CHANGELOG.md."
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
        Repeater {
          model: card.notes
          Text {
            required property var modelData
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            leftPadding: modelData.kind === "item" ? page.sp(14) : 0
            text: modelData.text
            color: modelData.kind === "head" ? (page.palette.headings.length > 0 ? page.palette.headings[0] : page.accent) : page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            Text {
              visible: modelData.kind === "item"
              x: page.sp(2)
              textFormat: Text.PlainText
              text: "·"
              color: page.dim
              font: parent.font
            }
          }
        }
      }
    }

    Item { width: 1; height: page.sp(4) }

    Text {
      visible: text !== ""
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: up.updating ? "Updating to " + up.latest + "… " + (page.inShell ? "The page reloads by itself once it is done." : "Longhand quits, and opens again once it is done.")
        : up.startError !== "" ? "The update did not start: " + up.startError + "."
        : card.how
      color: up.startError !== "" ? page.urgent : up.updating ? page.accent : page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    // The foot: each thing it can do, its key first, as Settings' foot says them.
    Flow {
      width: parent.width
      spacing: page.sp(14)
      Repeater {
        model: card.acts
        Text {
          required property var modelData
          textFormat: Text.PlainText
          text: (modelData.key || page.keyName(modelData.act)) + " " + modelData.words
          color: footArea.containsMouse && page.handOn ? page.accent : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
          MouseArea {
            id: footArea
            anchors.fill: parent
            anchors.margins: -page.sp(3)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: page.whatsNewDo(modelData.act)
          }
        }
      }
    }
  }
}
