import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui
import "Notes.js" as Notes

// What's new, and the update (2026-11-29; rebuilt 2026-12-05 as the
// update card, Pedro: "this update screen is not a great experience").
// A card over the middle, as the switcher is, closed by Esc or a click
// outside it. It is in one of three states:
// - "release": a newer Longhand is out (the line under the date, the
//   menu's "Update to …", Settings → Updates). Its headline (the line
//   under the version's heading in CHANGELOG.md), up to three highlights,
//   the rest folded under "All N changes" (Tab), and buttons that say
//   their keys: Update now (Enter), Later (Esc), Skip this version (Del),
//   GitHub (O). A few versions behind, every one past yours.
// - working: the update started (or did not finish): each step as it goes
//   (tools/upkeep.py writes update-progress.json; Updates.qml reads it),
//   or why it stopped, with its log and Try again.
// - "installed": a version here. Once by itself after an update ("You're
//   on v0.7.0"), or from Settings and About Longhand; ← older and → newer
//   step through the versions (tools/updates.py, history), and Ctrl+R
//   looks for a newer one now.
// `page` is the page.
Rectangle {
  id: card
  required property Item page
  readonly property var up: page.updates
  readonly property bool release: page.whatsNewMode === "release" && up.newer
  readonly property bool failed: up.failed || up.startError !== ""
  readonly property bool working: up.updating || card.failed
  property alias keysRef: keysCatch
  readonly property bool stepsShown: stepsCol.visible

  visible: page.whatsNewOpen
  z: 90
  width: Math.min(page.sp(660), parent.width - page.sp(32))
  x: Math.round((parent.width - width) / 2)
  y: Math.max(page.sp(8), Math.min(page.sp(64), Math.round(parent.height * 0.09)))
  height: col.implicitHeight + foot.height
  radius: page.overlayRadius
  color: page.background
  border.width: 1
  border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
  clip: true

  Item {
    id: keysCatch
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function (event) { if (page.whatsNewKey(event)) event.accepted = true }
  }
  // A click inside is no click outside; the wheel stays in the card.
  MouseArea { anchors.fill: parent; onClicked: keysCatch.forceActiveFocus(); onWheel: function (wheel) { wheel.accepted = true } }

  // ---------------------------------------------------------------- what it shows

  readonly property var hist: up.status && up.status.history ? up.status.history : []
  // The version shown when it is not a release's: the one asked for, else this one.
  readonly property int histAt: {
    for (var i = 0; i < card.hist.length; i++) if (page.whatsNewTag !== "" && card.hist[i].tag === page.whatsNewTag) return i
    for (var j = 0; j < card.hist.length; j++) if (card.hist[j].mine) return j
    return -1
  }
  readonly property var shown: !card.release && card.histAt >= 0 ? card.hist[card.histAt] : null
  readonly property var outlines: card.release ? (up.status && up.status.outlines ? up.status.outlines : [])
    : card.shown ? [card.shown] : []
  readonly property var laid: Notes.arrange(card.outlines)
  readonly property bool all: page.whatsNewAll || card.laid.highlights.length === 0
  readonly property bool justUpdated: page.whatsNewUpdated && !card.release && card.shown !== null && card.shown.mine
  // Every item, for the tests and for whoever reads the card's words aloud.
  readonly property var notes: card.laid.highlights.concat(card.laid.rest).map(function (n) {
    return { kind: n.kind, text: Notes.bare(n.lead && n.text ? n.lead + ". " + n.text : n.lead || n.text) }
  })

  readonly property string label: card.working ? (card.failed ? "UPDATE STOPPED" : "UPDATING")
    : card.release ? (up.isReady ? "READY TO INSTALL" : "UPDATE AVAILABLE")
    : card.justUpdated ? "UPDATED"
    : card.shown && card.shown.newer ? "NOT INSTALLED YET"
    : card.shown && !card.shown.mine ? "AN EARLIER VERSION"
    : "WHAT'S NEW"
  readonly property string pill: card.release || card.working ? (up.base || up.version) + "  →  " + up.latest
    : card.shown ? card.shown.tag : up.version
  readonly property string headline: {
    if (card.working) return card.failed ? "The update didn't finish" : "Updating to " + up.latest
    if (card.release) return card.outlines.length > 0 && card.outlines[0].title ? card.outlines[0].title
      : "Longhand " + up.latest + (up.isReady ? " is ready" : " is out")
    if (card.justUpdated) return "You're on " + card.shown.tag
    if (card.shown && card.shown.title) return card.shown.title
    return "Longhand " + (card.shown ? card.shown.tag : up.version !== "" ? up.version : "(its version unknown)")
  }
  function changes(n) { return n === 1 ? "1 change" : n + " changes" }
  // Where this one stands, in a line.
  readonly property string standing: {
    if (card.working) {
      if (up.startError !== "") return "It did not start: " + up.startError + ". Nothing changed."
      if (up.failed) {
        var why = String(up.lastUpdate.why || "it stopped")
        return why.charAt(0).toUpperCase() + why.slice(1) + ". The log says what happened."
      }
      return page.inShell ? "Keep writing. The page reloads by itself when it's done."
        : "Longhand quits, updates and opens again where you were."
    }
    if (card.release) {
      var pub = up.status && up.status.published ? "Released " + up.status.published + "  ·  " : ""
      var behind = up.status && up.status.behind ? up.status.behind.length : 0
      var how = up.isReady ? (page.inShell ? "  ·  downloaded, it takes a few seconds" : "  ·  downloaded, one restart to finish")
        : up.status && up.status.kind === "clone" ? "  ·  a git pull, then the install again"
        : page.inShell ? "  ·  the page reloads by itself" : "  ·  what you typed is saved first"
      return pub + card.changes(card.laid.total) + (behind > 1 ? " in " + behind + " versions" : "") + how
    }
    var parts = []
    if (card.justUpdated && card.shown.title) parts.push(card.shown.title)
    else if (card.shown && card.shown.published) parts.push(card.shown.published)
    if (card.laid.total > 0) parts.push(card.changes(card.laid.total))
    parts.push(card.looking)
    return parts.filter(function (p) { return p !== "" }).join("  ·  ")
  }
  // What the last look found, for the version installed.
  readonly property string looking: {
    if (card.shown && !card.shown.mine) return ""
    if (up.looking) return "looking for a newer one…"
    if (up.newer) return up.latest + " is out"
    if (up.status && up.status.error) return "GitHub could not be reached; " + page.keyName("whatsNewLook") + " tries again"
    var when = up.status ? Notes.looked(up.status.checked, Date.now()) : ""
    if (up.status && up.status.latest && when !== "") return "the newest (looked " + when + ")"
    return page.settingsData.updateCheck !== false ? "not looked for a newer one yet" : "the daily look is off"
  }

  // The buttons, in order; the first marked `primary` is the card's one thing.
  readonly property var acts: (card.working ? (card.failed ? [
      { act: "whatsNewUpdate", words: "Try again", primary: true, shown: up.newer && !up.updating },
      { act: "whatsNewLog", words: "The log", shown: up.failed && !!up.lastUpdate && !!up.lastUpdate.log },
      { act: "", key: "Esc", words: "Close", shown: true }
    ] : [
      { act: "", key: "Esc", words: "Hide, keep writing", shown: true }
    ])
    : card.release ? [
      { act: "whatsNewUpdate", words: up.isReady && !page.inShell ? "Restart to update" : "Update now", primary: true, shown: true },
      { act: "", key: "Esc", words: "Later", shown: true },
      { act: "whatsNewHide", words: "Skip this version", quiet: true, shown: up.notice },
      { act: "whatsNewRelease", words: "GitHub", quiet: true, end: true, shown: true }
    ] : [
      { act: "whatsNewUpdate", words: "Update to " + up.latest, primary: true, shown: up.newer && !(card.shown && card.shown.newer && card.shown.tag !== up.latest) },
      { act: "whatsNewLook", words: "Look now", shown: !up.newer && !up.looking && !(card.shown && !card.shown.mine) },
      { act: "", key: "Esc", words: card.justUpdated ? "Back to writing" : "Close", primary: card.justUpdated && !up.newer, shown: true },
      { act: "whatsNewOlder", words: "Older", quiet: true, end: true, shown: card.histAt >= 0 && card.histAt < card.hist.length - 1 },
      { act: "whatsNewNewer", words: "Newer", quiet: true, end: true, shown: card.histAt > 0 },
      { act: "whatsNewRelease", words: "GitHub", quiet: true, end: true, shown: true }
    ]).filter(function (a) { return a.shown })

  // Tab opened the rest: it scrolls up to meet it, once its rows are laid out.
  Timer { id: revealTimer; interval: 60; onTriggered: card.revealAll() }
  Connections {
    target: card.page
    function onWhatsNewAllChanged() { if (card.page.whatsNewAll) revealTimer.restart() }
  }
  function revealAll() {
    var maxY = Math.max(0, notesFlick.contentHeight - notesFlick.height)
    notesFlick.contentY = Math.min(maxY, Math.max(0, allLine.y - page.sp(4)))
  }
  function scrollNotes(d, byPage) {
    var maxY = Math.max(0, notesFlick.contentHeight - notesFlick.height)
    if (maxY <= 0) return
    var step = byPage ? Math.max(page.sp(60), notesFlick.height - page.sp(24)) : page.sp(42)
    notesFlick.contentY = Math.max(0, Math.min(maxY, notesFlick.contentY + d * step))
  }

  // ---------------------------------------------------------------- the card

  Column {
    id: col
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: page.sp(24)
    anchors.rightMargin: page.sp(24)
    topPadding: page.sp(22)
    bottomPadding: page.sp(14)
    spacing: page.sp(6)

    Row {
      id: headRow
      spacing: page.sp(10)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: card.label
        color: card.failed && card.working ? page.urgent : page.accent
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.weight: Font.DemiBold
        font.letterSpacing: page.fs(Style.font.caption) * 0.08
        font.pixelSize: page.fs(Style.font.caption)
      }
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        visible: card.pill !== ""
        width: pillText.implicitWidth + page.sp(16)
        height: pillText.implicitHeight + page.sp(4)
        radius: height / 2
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
        Text {
          id: pillText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: card.pill
          color: page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
    }

    Text {
      id: headlineText
      width: parent.width
      topPadding: page.sp(4)
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: card.headline
      color: page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.weight: Font.DemiBold
      font.pixelSize: Math.round(page.fs(Style.font.title) * 1.35)
    }
    Text {
      id: standingText
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: card.standing
      color: card.working && card.failed ? page.urgent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    Item { id: headGap; width: 1; height: page.sp(8) }

    // ------------------------------------------------ the steps, while it updates
    // Not when it did not start: nothing was done, and a tick by "saved"
    // and a stop at "Getting" said otherwise (2026-12-09).
    Column {
      id: stepsCol
      visible: card.working && up.startError === ""
      width: parent.width
      spacing: page.sp(14)
      bottomPadding: page.sp(10)
      readonly property string at: up.status && up.status.progress ? String(up.status.progress.step || "") : ""
      readonly property var steps: [
        { id: "saved", words: "What you typed is saved" },
        { id: "fetch", words: up.isReady ? "Taking " + up.latest + ", downloaded already" : "Getting " + up.latest },
        { id: "install", words: "Installing" },
        { id: "restart", words: page.inShell ? "Reloading the page" : "Opening Longhand again" }
      ]
      readonly property int now: {
        var i = ["saved", "fetch", "install", "restart"].indexOf(stepsCol.at)
        return i < 0 ? 1 : i
      }
      Repeater {
        model: stepsCol.steps
        Item {
          id: stepRow
          required property var modelData
          required property int index
          readonly property bool passed: stepRow.index < stepsCol.now
          readonly property bool active: stepRow.index === stepsCol.now
          readonly property bool stopped: stepRow.active && card.failed
          width: stepsCol.width
          height: stepWords.implicitHeight + (stepRow.active && !card.failed ? page.sp(12) : 0)
          Rectangle {
            id: dot
            width: page.sp(18)
            height: width
            radius: width / 2
            y: Math.round((stepWords.implicitHeight - height) / 2)
            color: stepRow.passed ? page.accent : stepRow.stopped ? page.urgent : "transparent"
            border.width: stepRow.passed || stepRow.stopped ? 0 : 2
            border.color: stepRow.active ? page.accent : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.2)
            Text {
              anchors.centerIn: parent
              visible: stepRow.passed || stepRow.stopped
              textFormat: Text.PlainText
              text: stepRow.stopped ? "×" : "✓"
              color: page.background
              font.family: page.fontFamily
              font.weight: Font.Bold
              font.pixelSize: page.fs(Style.font.caption)
            }
          }
          Text {
            id: stepWords
            x: dot.width + page.sp(12)
            width: parent.width - x
            textFormat: Text.PlainText
            text: stepRow.modelData.words
            color: stepRow.passed || stepRow.active ? page.foreground : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.body)
          }
          // The step on its way: a bar with no end, it says how long nothing knows.
          Rectangle {
            visible: stepRow.active && !card.failed
            x: stepWords.x
            anchors.bottom: parent.bottom
            width: Math.min(page.sp(320), stepWords.width)
            height: page.sp(3)
            radius: height / 2
            color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.12)
            clip: true
            Rectangle {
              id: runner
              width: parent.width * 0.3
              height: parent.height
              radius: height / 2
              color: page.accent
              NumberAnimation on x {
                running: stepRow.active && !card.failed && card.visible
                from: -runner.width; to: runner.parent.width
                duration: 1400; loops: Animation.Infinite
              }
            }
          }
        }
      }
    }

    // ------------------------------------------------ the notes
    Flickable {
      id: notesFlick
      visible: !card.working
      acceptedButtons: Qt.NoButton
      QC.ScrollBar.vertical: ScrollMark { page: card.page }
      TouchScroll { flickable: notesFlick }
      width: parent.width + page.sp(12)
      x: -page.sp(12)
      // What is left under the card's head and above its foot, so the foot
      // is never cut off (a short window, a long headline, the foot in two
      // rows); the head counted from its parts, not col, whose height is this.
      readonly property real head: col.topPadding + col.bottomPadding + headRow.height + headlineText.height
        + standingText.height + headGap.height + 4 * col.spacing
      readonly property real room: card.parent ? card.parent.height - card.y - page.sp(8) - foot.height - head : page.sp(380)
      height: visible ? Math.min(notesCol.implicitHeight, Math.max(page.sp(48),
        Math.min(Math.max(page.sp(120), card.parent ? card.parent.height * 0.55 : page.sp(380)), room))) : 0
      contentWidth: width
      contentHeight: notesCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      Column {
        id: notesCol
        width: notesFlick.width - page.sp(12)
        spacing: page.sp(2)

        Text {
          visible: card.notes.length === 0
          x: page.sp(12)
          width: parent.width - x
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: card.release ? "No notes came with it; " + page.keyName("whatsNewRelease") + " opens the release on GitHub."
            : "Nothing is written for this version in CHANGELOG.md."
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        // The highlights: a point each, the sentence under it.
        Repeater {
          model: card.laid.highlights
          Rectangle {
            id: hl
            required property var modelData
            required property int index
            width: notesCol.width
            height: hlCol.implicitHeight + page.sp(20)
            radius: Style.cornerRadius
            color: hl.index === 0 ? Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.05) : "transparent"
            Rectangle {
              x: page.sp(12)
              y: page.sp(10) + Math.round((hlLead.implicitHeight - height) / 2)
              width: page.sp(6)
              height: width
              radius: width / 2
              color: page.accent
            }
            Column {
              id: hlCol
              x: page.sp(28)
              y: page.sp(10)
              width: parent.width - x - page.sp(12)
              spacing: page.sp(3)
              Text {
                id: hlLead
                visible: text !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                text: Notes.styled(hl.modelData.lead || hl.modelData.text, String(page.accent))
                color: page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.weight: Font.DemiBold
                font.pixelSize: page.fs(Style.font.body)
              }
              Text {
                visible: hl.modelData.lead !== "" && hl.modelData.text !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                text: Notes.styled(hl.modelData.text, String(page.foreground))
                color: page.dim
                lineHeight: 1.1
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
            }
          }
        }

        // The rest folds under one line while there are highlights above it.
        Item {
          id: allLine
          visible: card.laid.highlights.length > 0 && card.laid.rest.length > 0
          width: notesCol.width
          height: visible ? allRow.implicitHeight + page.sp(16) : 0
          Row {
            id: allRow
            x: page.sp(12)
            anchors.verticalCenter: parent.verticalCenter
            spacing: page.sp(8)
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: (page.whatsNewAll ? "▾  " : "▸  ") + (page.whatsNewAll ? "Only the highlights" : "All " + card.changes(card.laid.total))
              color: allArea.containsMouse && page.handOn ? page.accent : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            KeyCaps { anchors.verticalCenter: parent.verticalCenter; page: card.page; key: page.keyName("whatsNewAll"); size: page.fs(Style.font.caption) }
          }
          MouseArea {
            id: allArea
            x: 0
            width: allRow.width + page.sp(24)
            height: parent.height
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: page.whatsNewDo("whatsNewAll")
          }
        }

        // Every other change, under its group's name.
        Repeater {
          model: card.all ? card.laid.rest : []
          Item {
            id: restRow
            required property var modelData
            width: notesCol.width
            height: restCol.implicitHeight + (restRow.modelData.kind === "item" ? page.sp(8) : page.sp(4))
            Column {
              id: restCol
              x: page.sp(12)
              y: restRow.modelData.kind === "item" ? page.sp(4) : 0
              width: parent.width - x - page.sp(12)
              topPadding: restRow.modelData.kind === "head" ? page.sp(10) : restRow.modelData.kind === "version" ? page.sp(16) : 0
              spacing: page.sp(2)
              Text {
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: restRow.modelData.kind === "item" ? Text.StyledText : Text.PlainText
                text: restRow.modelData.kind === "head" ? String(restRow.modelData.text).toUpperCase()
                  : restRow.modelData.kind === "version" ? restRow.modelData.text
                  : Notes.styled(restRow.modelData.lead || restRow.modelData.text, String(page.accent))
                color: restRow.modelData.kind === "head" ? page.faint : page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.weight: restRow.modelData.kind === "version" ? Font.DemiBold : restRow.modelData.kind === "item" && restRow.modelData.lead !== "" ? Font.Medium : Font.Normal
                font.letterSpacing: restRow.modelData.kind === "head" ? page.fs(Style.font.caption) * 0.06 : 0
                font.pixelSize: restRow.modelData.kind === "head" ? page.fs(Style.font.caption) : page.fs(Style.font.bodySmall)
              }
              Text {
                visible: restRow.modelData.kind === "item" && restRow.modelData.lead !== "" && restRow.modelData.text !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                text: Notes.styled(restRow.modelData.text, String(page.foreground))
                color: page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
            }
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------- the foot: buttons that say their keys
  Rectangle {
    id: foot
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: footRow.height + page.sp(28)
    color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.03)
    Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.1) }
    Item {
      id: footRow
      x: page.sp(24)
      width: parent.width - page.sp(48)
      height: fits ? Math.max(startRow.height, endRow.height) : startRow.height + page.sp(8) + endRow.height
      anchors.verticalCenter: parent.verticalCenter
      Row {
        id: startRow
        spacing: page.sp(8)
        Repeater {
          model: card.acts.filter(function (a) { return !a.end })
          PageButton {
            required property var modelData
            page: card.page
            text: modelData.words
            key: modelData.key || page.keyName(modelData.act)
            primary: !!modelData.primary
            quiet: !!modelData.quiet
            onClicked: page.whatsNewDo(modelData.act)
          }
        }
      }
      // Beside the others, at the right end; below them when the card is too narrow.
      readonly property bool fits: startRow.width + endRow.width + page.sp(16) <= footRow.width
      Row {
        id: endRow
        x: footRow.fits ? footRow.width - width : 0
        y: footRow.fits ? 0 : startRow.height + page.sp(8)
        spacing: page.sp(4)
        Repeater {
          model: card.acts.filter(function (a) { return a.end })
          PageButton {
            required property var modelData
            page: card.page
            text: modelData.words
            key: modelData.key || page.keyName(modelData.act)
            quiet: true
            onClicked: page.whatsNewDo(modelData.act)
          }
        }
      }
    }
  }
}
