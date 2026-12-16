import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls as QC
import Qt.labs.folderlistmodel
import qs.Commons
import qs.Ui
import "Blocks.js" as Blocks
import "Bound.js" as Bound
import "Dates.js" as Dates
import "Days.js" as Days
import "Task.js" as Task
import "Authorship.js" as Authorship
import "Shortcuts.js" as Sc
import "Say.js" as Say
import "Queue.js" as Queue

// The margin: the agent's side of the page — its reply, its proposals, the conversation
// Moved out of Page.qml on 2026-10-18 (tools/extract_sheet.py); `page` is
// the page itself.
BorderSurface {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: margin
  required property Item page
  readonly property var sheet: page.sheetItem
  property alias chatFieldRef: chatField
  property alias footRef: foot             // the line under the box (tests/page)
  property alias mentionListRef: marginMentionList
  readonly property bool busy: margin.talk ? page.talking || page.thinkHeld === "talk" : page.answering || page.thinkHeld === "margin"
  readonly property string thinkingText: thinking.text
  property alias marginKeysRef: marginKeys
  property alias flickRef: marginFlick
  property alias pinnedRef: pinned          // the card at the top: the task, its state, its steps (tests/page)
  function toFoot() {
    marginFlick.atFoot = true
    marginFlick.contentY = Math.max(0, marginFlick.contentHeight - marginFlick.height)
  }
  // The message a failed turn was to answer, when that turn is the chat's
  // last (Turn.asked): "" otherwise. `get` reads a turn from the list's
  // item (null for a card).
  function failedAsk(list, i, get) {
    var t = list && list[i] ? get(list[i]) : null
    if (!t || !t.error || t.elsewhere) return ""
    for (var k = i + 1; k < list.length; k++) if (get(list[k])) return ""
    for (var j = i - 1; j >= 0; j--) {
      var p = get(list[j])
      if (p) return p.role !== "agent" && !p.elsewhere ? String(p.text || "") : ""
    }
    return ""
  }
  // Another block or task: its chat opens at its foot.
  Connections {
    target: margin.page
    function onMarginSubjectChanged() { margin.askAt = -1; later.call(margin.toFoot) }
  }

  // Your own questions, one after another (Alt+↑ / Alt+↓), as in the day's
  // pane (2026-11-28: the keys were said here and did nothing).
  property int askAt: -1
  function questions() {
    var rep = margin.talk ? talkRep : streamRep, out = []
    for (var i = 0; i < rep.count; i++) {
      var it = rep.itemAt(i)
      if (it && it.asked) out.push(i)
    }
    return out
  }
  function jumpQuestion(d) {
    var q = margin.questions(), rep = margin.talk ? talkRep : streamRep
    if (q.length === 0) { page.showHint("nothing asked here yet"); return }
    var k = margin.askAt < 0 || q.indexOf(margin.askAt) < 0 ? (d < 0 ? q.length - 1 : -1) : q.indexOf(margin.askAt) + d
    if (k < 0 || k >= q.length) {
      margin.askAt = -1
      if (d > 0) margin.toFoot()
      else page.showHint("the first thing you asked here")
      return
    }
    margin.askAt = q[k]
    var it = rep.itemAt(q[k])
    marginFlick.contentY = Math.max(0, Math.min(marginFlick.contentHeight - marginFlick.height, it.y - page.sp(12)))
    page.showHint("your questions: " + (k + 1) + " of " + q.length)
  }
  // The keys every box of the pane shares: a screen up or down, your
  // questions, the last answer's rating.
  function paneKeys(event) {
    if (page.pageFlick(marginFlick, event)) return true
    if (Sc.hit(event, "menu") && page.chatSelection && page.chatSelection.visible && page.chatSelection.selectedText !== "") { page.menuKey(); return true }
    if (Sc.hit(event, "chatPrevQuestion")) { margin.jumpQuestion(-1); return true }
    if (Sc.hit(event, "chatNextQuestion")) { margin.jumpQuestion(1); return true }
    return false
  }
  // The last answer's rating, read before the page's keys: on a French
  // keyboard Alt+- is the digit 6's key, and Alt+6 is a project
  // (Shortcuts.js, boundAnywhere).
  function rateKeys(event) {
    if (!margin.talk && Sc.hit(event, "dayHelpful")) { page.rateMarginLast("up"); return true }
    if (!margin.talk && Sc.hit(event, "dayNotHelpful")) { page.rateMarginLast("down"); return true }
    return false
  }

  // Beside the note, on the block the cursor is in; or beside the
  // dashboard, on a proposal the person is talking with the planner about
  // (`talk`, 2026-10-20) — the same margin, the same keys.
  readonly property bool talk: page.talkOpen
  // A task's own talk is drawn in its card (TaskCard.qml, 2026-12-01): the
  // same conversation, box and keys, in the place the card keeps for them,
  // over the darkened page. What the card says itself (the task, its
  // facts, the lines under it) is not said again here.
  readonly property bool inCard: page.cardOpen
  readonly property rect cardRect: page.taskCardItem ? page.taskCardItem.chatRect : Qt.rect(0, 0, 0, 0)
  visible: talk || (page.marginWidth > 0 && page.problem === "" && page.marginOpen && !page.wideOpen)
  z: inCard ? 97 : 0
  // A document read in the card takes the conversation's place for a while.
  opacity: inCard && (page.cardDoc || page.cardPicking) ? 0 : 1
  enabled: !(inCard && (page.cardDoc || page.cardPicking))
  // Against the window's right edge, beside the note or the dashboard;
  // past it while one at a time the middle is shown (Page.paneTucked).
  x: inCard ? cardRect.x
    : page.paneAlone && page.paneTucked && !talk ? page.contentItem.width + page.sp(40) : page.contentItem.width - page.edge - width
  y: inCard ? cardRect.y : talk ? (page.alongside ? 0 : page.sheetMargin) : sheet.y - page.tabsH
  height: inCard ? cardRect.height
    : talk ? (page.alongside ? page.contentItem.height : page.contentItem.height - page.sheetMargin * 2) : sheet.height + page.tabsH
  width: inCard ? cardRect.width : talk ? page.talkWidth : page.marginWidth
  radius: inCard ? Style.cornerRadius : page.alongside ? 0 : page.overlayRadius
  color: inCard ? Qt.tint(page.background, Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.035)) : page.background
  borderSpec: page.cardSpec
  padding: inCard ? page.sp(12) : page.sp(22)

  // A click in the pane is the keys into it, as everywhere (docs/navigation.md).
  MouseArea { anchors.fill: parent; onClicked: page.focusPane("right") }

  // Its edge, dragged, and which split it is in (PaneEdge, PaneSplit).
  PaneEdge { page: margin.page; visible: on && !margin.inCard }

  // The header's line, as the day's pane has it (2026-11-28): what this
  // chat is about, and the split's word at its right. It scrolled away with
  // the turns, and said a key without being one; a click on it goes to the
  // whole chat, as the key does.
  Item {
    id: titleRow
    anchors.top: parent.top
    anchors.topMargin: margin.contentTopInset
    anchors.left: parent.left
    anchors.right: parent.right
    height: Math.max(aboutTitle.visible ? aboutTitle.implicitHeight : 0, paneSplit.visible ? paneSplit.implicitHeight : 0)
  }
  Text {
    id: aboutTitle
    visible: page.aboutChip !== null && !margin.inCard
    anchors.verticalCenter: titleRow.verticalCenter
    anchors.left: parent.left
    anchors.leftMargin: margin.contentLeftInset
    anchors.right: paneSplit.visible ? paneSplit.left : parent.right
    anchors.rightMargin: paneSplit.visible ? page.sp(10) : margin.contentRightInset
    textFormat: Text.PlainText
    elide: Text.ElideRight
    text: page.aboutChip ? "ABOUT THIS " + String(page.aboutChip.kind).toUpperCase() + "  ·  " + page.keyName("roomSwap") + " the whole chat" : ""
    color: aboutArea.containsMouse && page.handOn ? page.accent : page.dim
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.caption)
    MouseArea {
      id: aboutArea
      anchors.fill: parent
      anchors.margins: -page.sp(4)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: { page.focusPane("right"); page.paneKey("right") }
      Tip { host: margin.page; shown: parent.containsMouse; act: "roomSwap"; text: page.tip("The whole chat", "roomSwap") }
    }
  }
  PaneSplit {
    id: paneSplit
    page: margin.page
    visible: shown && !margin.talk
    anchors.verticalCenter: titleRow.verticalCenter
    anchors.right: parent.right
    anchors.rightMargin: margin.contentRightInset
  }

  // In the window the pane sits on the same ground as the note; a
  // hairline keeps them apart, as the sidebar's does on its side.
  Rectangle {
    visible: page.alongside && !margin.inCard
    // On the pane's own edge, where the focus frame is drawn too.
    anchors.left: parent.left
    width: 1
    height: parent.height
    color: page.faint
  }

  // Keyboard focus while in the margin (proposal rows or the tasks
  // panel). The chat field has its own handling.
  Item {
    id: marginKeys
    anchors.fill: parent
    Keys.onPressed: function (event) {
      page.keysSeen(event)
      if (page.copyChatSelection(event, null)) { event.accepted = true; return }
      if (margin.rateKeys(event)) { event.accepted = true; return }
      if (page.anywhereKey(event)) { event.accepted = true; return }
      if (margin.paneKeys(event)) { event.accepted = true; return }
      if (margin.talk) { if (page.talkKey(event)) event.accepted = true; return }
      if (Sc.hit(event, "marginBack") && page.stopAgent(margin.talk ? "talk" : "margin")) {}
      // On a card: back to the box; else the pane closes (2026-12-05: it went
      // back to the day's chat first, so closing took two Esc or more).
      else if (Sc.hit(event, "marginBack") && page.marginFocus >= 0 && page.marginFocus < page.currentProposals.length) page.moveMarginFocus(page.currentProposals.length)
      else if (Sc.hit(event, "marginBack")) page.closeRight()
      else if (Sc.hit(event, "marginUp")) page.moveMarginFocus(-1)
      else if (Sc.hit(event, "marginDown")) page.moveMarginFocus(1)
      else if (Sc.hit(event, "marginAccept")) page.acceptProposal(page.marginFocus)
      else if (Sc.hit(event, "marginDecline")) page.declineProposal(page.marginFocus)
      else if (Sc.hit(event, "undo")) { if (!page.undoLastCard()) return }
      else if (Sc.hit(event, "keysHere")) page.toggleKeys()
      else if (Sc.hit(event, "marginHelpful")) page.rateMarginLast("up")
      else if (Sc.hit(event, "marginNotHelpful")) page.rateMarginLast("down")
      else return
      event.accepted = true
    }
  }

  Flickable {
    id: marginFlick
    acceptedButtons: Qt.NoButton
    QC.ScrollBar.vertical: ScrollMark { page: margin.page }
    anchors.top: titleRow.bottom
    anchors.topMargin: titleRow.height > 0 ? page.sp(14) : page.sp(4)
    anchors.left: parent.left
    anchors.leftMargin: margin.contentLeftInset
    anchors.right: parent.right
    anchors.rightMargin: margin.contentRightInset - page.barLane   // the bar in the padding (2026-12-02)
    anchors.bottom: chatBox.top
    anchors.bottomMargin: page.sp(10)
    clip: true
    contentWidth: width
    contentHeight: marginColumn.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    TouchScroll { flickable: marginFlick }

    // Kept at its foot, as the day's is (2026-11-28: it never scrolled — a
    // long chat opened on its first turn, and what was sent, "thinking"
    // and the answer all came in under the fold): what comes is followed
    // while at the foot; scrolled up to read, it stays; the box growing
    // under it keeps the last turn in view.
    property bool atFoot: true
    property bool resizing: false
    property real seenCh: 0
    property real seenH: 0
    function keepFoot() {
      if (!(marginFlick.atFoot || contentY >= contentHeight - height - page.sp(4)) || contentHeight <= height) return
      marginFlick.atFoot = true
      marginFlick.resizing = true
      contentY = contentHeight - height
      marginFlick.resizing = false
    }
    onContentHeightChanged: { marginFlick.seenCh = contentHeight; marginFlick.keepFoot() }
    onHeightChanged: { marginFlick.seenH = height; if (marginFlick.atFoot) marginFlick.keepFoot() }
    // A move of the reader's, not the layout's (as in the day's pane).
    onContentYChanged: if (!marginFlick.resizing && contentHeight === marginFlick.seenCh && height === marginFlick.seenH)
      marginFlick.atFoot = contentY >= contentHeight - height - page.sp(4)

    Column {
      id: marginColumn
      // At the chat's measure, however wide the pane (2026-11-22), and
      // clear of the scroll bar's room (2026-12-02).
      width: Math.min(parent.width - page.barLane, page.chatMeasure)
      spacing: page.sp(12)

      // "About this" (docs/agent.md, "One conversation", slice 2): the one
      // conversation's turns about this task or block, its header above
      // (titleRow). What was said about it elsewhere — the day's chat
      // pointing at it, another day's margin for the same task — is merged
      // in by time.
      // The proposal or task talked about, pinned at the top: what it is,
      // its facts, what its note says under it, and its quiet actions.
      Rectangle {
        id: pinned
        readonly property bool hot: page.marginFocus === 0 && page.talkCardFocus < 0 && marginKeys.activeFocus
        readonly property bool isTaskSpace: !page.talkItem && page.talkSettled === ""
        readonly property var spaceTask: !isTaskSpace || page.talkTask === "" ? null
          : page.taskOfKey(page.talkData ? page.talkData.thread : "") || page.taskOfKey(page.talkTask)
        // As its row says it, this frame (page.rowShut): a box bound to a
        // deadline is ticked on the deadline's row.
        readonly property var spaceRow: spaceTask ? { kind: "task", task: spaceTask } : null
        readonly property bool spaceShut: page.rowShut(spaceRow)
        readonly property bool spaceDropped: !!spaceRow && page.rowDropped(spaceRow)
        readonly property bool spaceLate: page.rowLate(spaceRow)
        readonly property string spacePrio: Say.taskMark(spaceTask)
        readonly property var spacePills: spaceTask ? page.pillsFor({ kind: "task", task: spaceTask }) : []
        readonly property var spaceDetails: isTaskSpace && page.talkData && page.talkData.details ? page.talkData.details : []
        onHotChanged: { page.selected(pinned, "right", hot); if (hot) later.call(function () { page.revealIn(marginFlick, pinned) }) }
        visible: margin.talk && !margin.inCard
        width: marginColumn.width
        height: pinnedCol.implicitHeight + page.sp(20)
        radius: Style.cornerRadius
        color: hot ? page.selectedFill : Qt.tint(page.background, Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.025))
        border.width: 1
        border.color: hot ? page.accent : Qt.tint(page.background, Qt.rgba(page.faint.r, page.faint.g, page.faint.b, 0.45))
        Column {
          id: pinnedCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: page.sp(10)
          spacing: page.sp(6)

          // Proposal / settled header (non-task-space)
          Text {
            visible: !pinned.isTaskSpace
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: !page.talkItem ? (page.talkSettled !== "" ? "◇ " + page.talkSettled : "…")
              : page.talkItem.kind === "question" ? "◇ " + page.talkItem.question
              : "◇ " + Say.sayAsk(page.talkItem, false)
            color: page.talkItem ? page.foreground : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.body)
          }

          // Task space header: real interactive checkbox + priority + title.
          Row {
            id: spaceTitleRow
            visible: pinned.isTaskSpace
            width: parent.width
            spacing: page.sp(8)
            Rectangle {
              id: spaceBox
              readonly property int size: Math.max(page.sp(11), Math.round(page.textSize * 0.72))
              readonly property color shutFill: pinned.spaceDropped ? page.dim : page.palette.green
              width: size
              height: size
              y: Math.max(2, Math.round((page.fs(Style.font.body) * 1.3 - size) / 2))
              radius: Math.max(2, Math.round(Style.cornerRadius / 2))
              color: pinned.spaceShut ? shutFill : "transparent"
              border.width: pinned.spaceShut ? 0 : Math.max(1, Math.round(page.textSize * 0.08))
              border.color: spaceBoxArea.containsMouse && page.handOn ? page.accent : pinned.spaceLate ? page.urgent : page.dim
              Text {
                visible: pinned.spaceShut
                anchors.centerIn: parent
                renderType: Text.QtRendering
                textFormat: Text.PlainText
                text: pinned.spaceDropped ? "–" : "✓"
                color: page.background
                font.family: page.fontFamily
                font.styleName: "Bold"
                font.pixelSize: Math.round(spaceBox.size * 0.85)
              }
              MouseArea {
                id: spaceBoxArea
                anchors.fill: parent
                anchors.margins: -page.sp(5)
                enabled: !!pinned.spaceTask
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.tickSpaceTask(pinned.spaceTask)
                Tip { host: page; shown: parent.containsMouse; text: "Done (again: not done)" }
              }
            }
            Text {
              id: spacePrioText
              visible: !pinned.spaceShut && pinned.spacePrio !== ""
              y: Math.max(1, Math.round((page.fs(Style.font.body) * 1.3 - implicitHeight) / 2))
              textFormat: Text.PlainText
              text: pinned.spacePrio
              color: pinned.spaceTask && pinned.spaceTask.priority >= 1 ? page.accent : page.faint
              font.family: page.fontFamily
              font.pixelSize: page.fs(Style.font.caption)
            }
            Text {
              width: Math.max(page.sp(60), parent.width - spaceBox.width - spaceTitleRow.spacing
                              - (spacePrioText.visible ? spacePrioText.implicitWidth + spaceTitleRow.spacing : 0))
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: page.talkData ? page.talkData.title : (pinned.spaceTask ? Say.taskTitle(pinned.spaceTask) : "…")
              font.strikeout: pinned.spaceShut
              color: pinned.spaceShut ? page.dim : pinned.spaceLate ? page.urgent : page.foreground
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.body)
            }
          }

          // A task's space (2026-12-01): what it is — its course, its days,
          // its age — drawn with semantic tones right under its title.
          Flow {
            id: spaceFacts
            visible: pinned.isTaskSpace && !!pinned.spaceTask
            x: spaceBox.width + spaceTitleRow.spacing
            width: Math.max(0, parent.width - x)
            spacing: page.sp(8)
            Text {
              visible: !!pinned.spaceTask && !!pinned.spaceTask.project
              textFormat: Text.PlainText
              text: pinned.spaceTask && pinned.spaceTask.project ? "#" + pinned.spaceTask.project : ""
              color: page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            Repeater {
              model: pinned.spacePills
              Text {
                required property var modelData
                textFormat: Text.PlainText
                text: modelData.text
                color: modelData.tone === "late" ? page.urgent : modelData.tone === "due" ? page.accent : page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
            }
            Text {
              visible: !!pinned.spaceTask && pinned.spaceTask.age !== undefined
              textFormat: Text.PlainText
              text: pinned.spaceTask && pinned.spaceTask.age !== undefined ? Say.sayAge(pinned.spaceTask.age) : ""
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
          }

          // What the note has written under the task: sub-boxes drawn as real
          // mini-boxes, notes with a quiet bullet, separated by a hairline.
          Rectangle {
            visible: pinned.spaceDetails.length > 0
            width: parent.width
            height: 1
            color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.09)
          }
          Column {
            visible: pinned.spaceDetails.length > 0
            width: parent.width
            spacing: page.sp(4)
            Repeater {
              model: pinned.spaceDetails
              Row {
                id: detailRow
                required property string modelData
                readonly property var box: Task.parse(modelData)
                // The step's state as its own row has it (page.boxRow), so a
                // tick there shows here in the same frame.
                readonly property var live: box ? page.boxRow(box, pinned.spaceTask ? pinned.spaceTask.date : "") : null
                readonly property bool shut: page.rowShut(live)
                readonly property bool dropped: shut && page.rowDropped(live)
                readonly property string words: {
                  if (!box) return Say.plainLine(modelData)
                  var w = box.text.replace(Task.ANCHOR_RE, "").replace(Task.TID_RE, "")
                  Task.MARK_RE.lastIndex = 0
                  var m = Task.MARK_RE.exec(w)
                  if (m) w = w.slice(0, m.index)
                  return Say.plainWords(w.replace(Task.FIELD_RE, " "))
                }
                width: parent.width
                spacing: page.sp(7)
                // Mini checkbox for sub-tasks, quiet dot for note lines.
                Item {
                  width: page.sp(10)
                  height: Math.round(page.fs(Style.font.bodySmall) * 1.35)
                  Rectangle {
                    visible: !!detailRow.box
                    anchors.centerIn: parent
                    width: page.sp(9)
                    height: width
                    radius: Math.max(1, Math.round(Style.cornerRadius / 2))
                    color: detailRow.shut ? (detailRow.dropped ? page.dim : page.palette.green) : "transparent"
                    border.width: detailRow.shut ? 0 : 1
                    border.color: page.faint
                    Text {
                      visible: detailRow.shut
                      anchors.centerIn: parent
                      renderType: Text.QtRendering
                      textFormat: Text.PlainText
                      text: detailRow.dropped ? "–" : "✓"
                      color: page.background
                      font.family: page.fontFamily
                      font.styleName: "Bold"
                      font.pixelSize: Math.round(parent.width * 0.8)
                    }
                  }
                  Rectangle {
                    visible: !detailRow.box
                    anchors.centerIn: parent
                    width: page.sp(3)
                    height: width
                    radius: width / 2
                    color: page.faint
                  }
                }
                Text {
                  width: Math.max(page.sp(40), parent.width - page.sp(10) - detailRow.spacing)
                  textFormat: Text.PlainText
                  wrapMode: Text.WordWrap
                  text: detailRow.words
                  font.strikeout: detailRow.shut
                  color: detailRow.shut ? page.faint : page.dim
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.bodySmall)
                }
              }
            }
          }

          Text {
            width: parent.width
            visible: text !== ""
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: !page.talkItem ? ""
              : page.talkItem.kind === "question" ? "recommended: " + (page.talkItem.recommended || "")
              : (page.talkItem.why || "")
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          // Option A quiet footer links on the pinned proposal card when live.
          Item {
            visible: !!page.talkItem
            width: parent.width
            height: visible ? pinnedActRow.implicitHeight + page.sp(7) : 0
            Rectangle {
              anchors.top: parent.top
              anchors.topMargin: page.sp(2)
              width: parent.width
              height: 1
              color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.09)
            }
            Row {
              id: pinnedActRow
              anchors.left: parent.left
              anchors.bottom: parent.bottom
              spacing: page.sp(14)
              Row {
                spacing: page.sp(5)
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: page.talkItem && page.talkItem.told ? "keep"
                    : page.talkItem && page.talkItem.kind === "question" ? "accept recommended" : "accept"
                  color: pinAccArea.containsMouse && page.handOn ? page.accent : page.foreground
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.weight: Font.Medium
                  font.pixelSize: page.fs(Style.font.caption)
                  font.underline: pinAccArea.containsMouse && page.handOn
                  MouseArea {
                    id: pinAccArea
                    anchors.fill: parent
                    anchors.margins: -page.sp(4)   // wider than the word (the second pass)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { page.focusPane("right"); page.acceptTalked() }
                  }
                }
                KeyCaps { visible: pinned.hot; anchors.verticalCenter: parent.verticalCenter; page: margin.page; key: page.keyName("marginAccept"); size: page.fs(Style.font.caption) }
              }
              Row {
                spacing: page.sp(5)
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: page.talkItem && page.talkItem.told ? "undo"
                    : page.talkItem && page.talkItem.kind === "question" ? "set aside" : "decline"
                  color: pinDecArea.containsMouse && page.handOn ? (page.talkItem && page.talkItem.told ? page.accent : page.urgent) : (page.talkItem && page.talkItem.told ? page.accent : page.dim)
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.caption)
                  font.underline: pinDecArea.containsMouse && page.handOn
                  MouseArea {
                    id: pinDecArea
                    anchors.fill: parent
                    anchors.margins: -page.sp(4)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { page.focusPane("right"); page.declineTalked() }
                  }
                }
                KeyCaps { visible: pinned.hot; anchors.verticalCenter: parent.verticalCenter; page: margin.page; key: page.keyName("marginDecline"); size: page.fs(Style.font.caption) }
              }
            }
          }

          // Quiet footer links on the task space card: go to its line in the
          // note, or back to the dashboard list.
          Item {
            visible: pinned.isTaskSpace
            width: parent.width
            height: visible ? spaceActRow.implicitHeight + page.sp(7) : 0
            Rectangle {
              anchors.top: parent.top
              anchors.topMargin: page.sp(1)
              width: parent.width
              height: 1
              color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.09)
            }
            Row {
              id: spaceActRow
              anchors.left: parent.left
              anchors.bottom: parent.bottom
              spacing: page.sp(16)
              Text {
                visible: !!pinned.spaceTask
                textFormat: Text.PlainText
                text: "go to its line  " + page.keyName("dashLine")
                color: lineActArea.containsMouse && page.handOn ? page.accent : page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
                font.underline: lineActArea.containsMouse && page.handOn
                MouseArea {
                  id: lineActArea
                  anchors.fill: parent
                  anchors.margins: -page.sp(4)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: page.goToSpaceTask(pinned.spaceTask)
                }
              }
              Text {
                textFormat: Text.PlainText
                text: "back to list  " + page.keyName("marginBack")
                color: backActArea.containsMouse && page.handOn ? page.accent : page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
                font.underline: backActArea.containsMouse && page.handOn
                MouseArea {
                  id: backActArea
                  anchors.fill: parent
                  anchors.margins: -page.sp(4)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: page.leaveTalk()
                }
              }
            }
          }
        }
        MouseArea {
          anchors.fill: parent
          z: -1
          enabled: !!page.talkItem
          cursorShape: Qt.PointingHandCursor
          onClicked: { page.marginFocus = 0; marginKeys.forceActiveFocus() }
        }
      }

      // The task's one conversation: its own turns (its margin, its talks
      // about proposals) and what was said about it anywhere else, read
      // from the log, in the order said (page.talkStream).
      Repeater {
        id: talkRep
        model: margin.talk ? page.talkStream : []
        Column {
          id: talkRow
          required property var modelData
          required property int index
          readonly property bool asked: modelData.role !== "agent" && !modelData.elsewhere
          width: marginColumn.width
          spacing: page.sp(2)
          bottomPadding: modelData.role === "agent" ? page.chatTurnGap : Math.round(page.chatTurnGap * 0.55)   // as in the day's chat
          Turn {
            page: margin.page
            width: parent.width
            t: modelData
            pane: "margin"
            // The last turn failed: the message before it, to try again.
            asked: margin.failedAsk(page.talkStream, talkRow.index, function (x) { return x })
            flick: marginFlick
            onLinkActivated: function (link) { page.openCitation(link) }
          }
          // What the margin agent proposed in the task's chat: its cards,
          // under the answer that made them, as beside the note
          // (2026-11-03: "Proposed", and nothing here to see).
          Repeater {
            model: modelData.cards || []
            MarginCard {
              required property var modelData
              width: marginColumn.width
              page: margin.page
              p: modelData
              flick: marginFlick
              hot: !!(page.talkCardFocus >= 0 && marginKeys.activeFocus && page.talkCards[page.talkCardFocus]
                && page.talkCards[page.talkCardFocus].index === modelData.index)
              onFocused: {
                for (var k = 0; k < page.talkCards.length; k++)
                  if (page.talkCards[k].index === modelData.index) { page.focusTalkCard(k); return }
                marginKeys.forceActiveFocus()
              }
              onAccepted: page.acceptTalkCard(modelData)
              onDeclinedClick: page.declineTalkCard(modelData)
              onUndone: if (modelData.ledger) page.undoSettledCard(modelData.ledger)
            }
          }
        }
      }

      // What the agent asks or proposes about the task in the card, whole,
      // at the top of its conversation, with its answers (2026-12-16,
      // Pedro: "I wanted to see what the agent 'message' was about": the
      // board's line was cut short and the card showed none of it).
      Repeater {
        model: margin.talk && page.cardOpen ? page.cardAsks : []
        Rectangle {
          id: cardAsk
          objectName: "cardAskBox"
          required property var modelData
          required property int index
          readonly property string kind: Say.askKind(modelData)
          // The card's keys on it (where they start): its answers say their keys.
          readonly property bool keysOn: page.cardAskOn === index
          width: parent.width
          height: cardAskCol.implicitHeight + page.sp(20)
          radius: Style.cornerRadius
          color: Qt.tint(page.background, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.08))
          border.width: cardAsk.keysOn ? 2 : 1
          border.color: cardAsk.keysOn ? page.accent : Qt.tint(page.background, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.35))
          // A click on the box puts the card's keys on it.
          MouseArea {
            anchors.fill: parent
            onClicked: page.cardOnAsk(cardAsk.index)
          }
          Column {
            id: cardAskCol
            x: page.sp(14)
            y: page.sp(10)
            width: parent.width - page.sp(28)
            spacing: page.sp(6)
            Text {
              text: cardAsk.kind === "question" ? "THE AGENT ASKS" : cardAsk.kind === "told" ? "THE AGENT DID" : "THE AGENT PROPOSES"
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.letterSpacing: page.sp(0.6)
              font.pixelSize: Math.round(page.fs(Style.font.caption) * 0.85)
            }
            Text {
              width: parent.width
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              text: "◇ " + (cardAsk.modelData.question || Say.sayAsk(cardAsk.modelData, true))
              color: page.accent
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              visible: text !== ""
              width: parent.width
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              text: cardAsk.modelData.recommended ? "Recommended: " + cardAsk.modelData.recommended : (cardAsk.modelData.why || "")
              color: page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            Flow {
              width: parent.width
              spacing: page.sp(18)
              Repeater {
                // Each answer with its key while the keys are on the box (the
                // board's keys: Space, Del; Tab into the chat); from the chat,
                // the key that comes back to them.
                model: [{ how: "accept", act: "dashDone", say: cardAsk.kind === "told" ? "keep it" : cardAsk.modelData.recommended ? "accept the recommended" : "accept" },
                        { how: "decline", act: "cardUnlink", say: cardAsk.kind === "told" ? "undo it" : "decline" },
                        { how: "words", act: "cardChat", say: "answer in your words" },
                        { how: "keys", act: "cardFields", say: "answer by keys" }]
                Row {
                  id: cardAskWord
                  required property var modelData
                  readonly property Item cardAskAreaRef: cardAskArea
                  readonly property string text: modelData.say
                  visible: modelData.how !== "keys" || (page.cardKeysAway && cardAsk.index === 0)
                  spacing: page.sp(6)
                  KeyCaps {
                    page: margin.page
                    visible: cardAsk.keysOn || cardAskWord.modelData.how === "keys"
                    size: Math.round(page.fs(Style.font.caption) * 0.92)
                    key: page.keyName(cardAskWord.modelData.act)
                    anchors.verticalCenter: parent.verticalCenter
                  }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: cardAskWord.modelData.say
                    textFormat: Text.PlainText
                    color: cardAskArea.containsMouse ? page.accent
                      : cardAskWord.modelData.how === "accept" ? page.foreground
                      : cardAskWord.modelData.how === "decline" ? page.dim : page.faint
                    font.family: page.fontFamily
                    font.styleName: page.fontStyle
                    font.pixelSize: page.fs(Style.font.caption)
                    MouseArea {
                      id: cardAskArea
                      anchors.fill: parent
                      anchors.margins: -page.sp(3)
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        var how = cardAskWord.modelData.how
                        if (how === "words") page.cardChat()
                        else if (how === "keys") page.cardOnAsk(cardAsk.index)
                        else page.answerAsk(cardAsk.modelData, how, page.cardTask)
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }

      Text {
        width: parent.width
        visible: margin.talk && page.talkTurns.length === 0 && !page.talking
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: !page.talkItem ? "Think it through with the agent below — it knows your notes, this course's documents and "
          + "what the planner said about it. Here it can also draft versioned documents and link papers onto the card; the chat stays with the task."
          : (page.talkItem.kind === "question"
          ? "Answer in your words below, or ask back. " : "Ask the planner about it below — why this, or what you would rather. ")
          + "If you two agree, that settles it."
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }

      // The block's first reply, a turn as any other (Turn.qml): its
      // citations open, its words can be replied to (2026-11-28: bare
      // words, neither).
      Turn {
        visible: !margin.talk && !!(page.currentRecord && page.currentRecord.reply)
        page: margin.page
        width: parent.width
        t: page.currentRecord && page.currentRecord.reply
          ? ({ role: "agent", text: page.currentRecord.reply, at: String(page.currentRecord.at || ""), payload: page.currentRecord.payload || "" }) : ({})
        pane: "margin"
        flick: marginFlick
        onLinkActivated: function (link) { page.openCitation(link) }
      }

      // What it read to answer (docs/agent.md, slice 4): the course
      // documents it asked for, and the pages, so a citation can be checked.
      Text {
        width: parent.width
        visible: !margin.talk && text !== ""
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: page.sayReads(page.currentRecord)
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }

      // Was it helpful? Two quiet words; the chosen one stays lit. What
      // the student says here is what the weekly review and the eval set
      // learn from.
      Row {
        id: replyRate
        visible: !margin.talk && !!(page.currentRecord && page.currentRecord.reply)
        // As under the day's answers: with its keys while it is the last
        // answer, else once chosen or under the pointer.
        readonly property bool last: page.marginLastAnswer === null
        opacity: last || page.ratingOf(page.currentRec) !== "" || replyHover.hovered && page.handOn ? 1 : 0
        spacing: page.sp(14)
        HoverHandler { id: replyHover }
        Repeater {
          model: [{ text: "helpful", value: "up", act: "marginHelpful" }, { text: "not helpful", value: "down", act: "marginNotHelpful" }]
          Text {
            required property var modelData
            readonly property bool chosen: page.ratingOf(page.currentRec) === modelData.value
            textFormat: Text.PlainText
            text: (chosen ? "✓ " : "") + modelData.text   // as the follow-up's rating below says it
            color: rateArea.containsMouse && page.handOn ? page.accent : chosen ? page.foreground : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
            font.underline: chosen
            MouseArea {
              id: rateArea
              anchors.fill: parent
              anchors.margins: -page.sp(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.focusPane("right"); page.rateReply(modelData.value) }
              Tip { host: page; shown: parent.containsMouse; text: page.tip(chosen ? "Take it back" : "Say it was " + modelData.text, modelData.act) }
            }
          }
        }
      }

      // The block's conversation, with what was said about its box with
      // the planner merged in by time (one conversation per task), and
      // what the agent proposed as cards in it, each under the answer that
      // made it (page.marginRows) — the day pane's card: ◇ and its kind,
      // what changes, the day as a pill. Done only when the student says
      // so: Enter on a card runs it through the CLI.
      Repeater {
        id: streamRep
        model: margin.talk ? [] : page.marginStream
        Column {
          id: row
          required property var modelData
          readonly property bool isCard: modelData.card !== undefined
          readonly property bool asked: !isCard && turn.role !== "agent" && !turn.elsewhere
          readonly property var turn: modelData.turn || ({})
          readonly property int ci: isCard ? modelData.card : -1
          readonly property var p: isCard ? (page.currentProposals[ci] || ({})) : ({})
          width: marginColumn.width
          spacing: page.sp(2)
          // Room between turns, as in the day's chat; a card stays close
          // under the answer that made it.
          required property int index
          readonly property var next: page.marginStream[index + 1]
          bottomPadding: next && next.card !== undefined ? page.sp(6)
            : !isCard && turn.role !== "agent" ? Math.round(page.chatTurnGap * 0.55) : page.chatTurnGap

          Turn {
            visible: !row.isCard
            page: margin.page
            width: parent.width
            t: row.turn
            pane: "margin"
            asked: margin.failedAsk(page.marginStream, row.index, function (x) { return x.turn || null })
            flick: marginFlick
            onLinkActivated: function (link) { page.openCitation(link) }
          }

          // Each answer of the block's own chat rated on its own (the
          // runner's `rate --turn`; 2026-11-28: these rated the first reply,
          // or nothing). The planner's turns and what was said elsewhere are
          // rated where they were said. Shown as under the day's answers.
          HoverHandler { id: rowHover }
          Row {
            readonly property bool showRate: !row.isCard && page.marginTurnRatable(row.turn)
            visible: showRate
            opacity: row.turn === page.marginLastAnswer || page.marginTurnRating(row.turn) !== "" || rowHover.hovered && page.handOn ? 1 : 0
            topPadding: page.sp(4)
            spacing: page.sp(14)
            Repeater {
              model: [{ text: "helpful", value: "up", act: "marginHelpful" }, { text: "not helpful", value: "down", act: "marginNotHelpful" }]
              Text {
                required property var modelData
                readonly property bool chosen: page.marginTurnRating(row.turn) === modelData.value
                textFormat: Text.PlainText
                text: (chosen ? "✓ " : "") + modelData.text
                color: mRateArea.containsMouse && page.handOn ? page.accent : chosen ? page.foreground : page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
                font.underline: chosen
                // Wider than its word; a click puts the keys in the pane
                // (2026-11-25, the mouse pass).
                MouseArea {
                  id: mRateArea
                  anchors.fill: parent
                  anchors.margins: -page.sp(4)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { page.focusPane("right"); page.rateMarginTurn(row.turn, modelData.value) }
                  Tip { host: page; shown: parent.containsMouse; text: page.tip(chosen ? "Take it back" : "Say it was " + modelData.text, modelData.act) }
                }
              }
            }
          }

          MarginCard {
            visible: row.isCard
            width: parent.width
            page: margin.page
            p: row.p
            flick: marginFlick
            declined: row.isCard && page.blockCardDeclined(page.currentRec, row.ci)
            hot: row.isCard && page.marginFocus === row.ci && marginKeys.activeFocus
            onFocused: { page.marginFocus = row.ci; marginKeys.forceActiveFocus() }
            onAccepted: { page.marginFocus = row.ci; page.acceptProposal(row.ci) }
            onDeclinedClick: { page.marginFocus = row.ci; page.declineProposal(row.ci) }
            onUndone: if (row.p && row.p.ledger) page.undoSettledCard(row.p.ledger)
          }
        }
      }

      // Thinking: where the answer will appear, for as long as the
      // block is away. It breathes rather than spins, and after a few
      // seconds it says how long it has been — which is the difference
      // between a slow pass and a hung one. The word is the agent's
      // own state, not a spinner: nothing else in the page moves.
      // How long (2026-11-18); the box below has the square that stops it,
      // and a click on the word stops it too.
      Row {
        width: parent.width
        visible: margin.busy
      Text {
        id: thinking
        property double since: 0
        readonly property string phaseText: margin.talk ? page.talkPhase : page.runnerPhase
        textFormat: Text.PlainText
        text: (thinking.phaseText !== "" ? thinking.phaseText : "thinking") + (thinking.elapsed >= 2 ? " · " + thinking.elapsed + "s" : "")
        property int elapsed: 0
        // As the day's pane says it (2026-11-28: a title's size, italic).
        color: thinkStopArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        onVisibleChanged: {
          thinking.since = visible ? Date.now() : 0
          thinking.elapsed = 0
        }
        Timer {
          interval: 1000
          repeat: true
          running: thinking.visible
          onTriggered: thinking.elapsed = Math.floor((Date.now() - thinking.since) / 1000)
        }
        MouseArea {
          id: thinkStopArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.stopAgent(margin.talk ? "talk" : "margin")
          // What a click does, and its key (the second pass: it said nothing).
          Tip { host: margin.page; shown: parent.containsMouse; act: "marginBack"; text: page.tip("Stop it: your words back in the box", "marginBack") }
        }
        // Still, at full strength, with Reduce Motion (Style.reduceMotion).
        SequentialAnimation on opacity {
          running: thinking.visible && !Style.reduceMotion
          loops: Animation.Infinite
          onStopped: thinking.opacity = 1
          NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
          NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
        }
      }
      }

      Text {
        width: parent.width
        visible: !margin.talk && !Queue.answered(page.currentRecord) && !page.answering && page.noteTurns.length === 0
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: "Nothing from the agent on this block yet. " + (page.currentTrigger !== ""
          ? page.keyName("ask") + " sends it, or write below." : "Write below to start its chat.")
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
    }
  }

  Item {
    id: chatBox
    anchors.left: parent.left
    anchors.leftMargin: margin.contentLeftInset
    // At the chat's measure, as the answers above (2026-11-22).
    width: Math.min(margin.width - margin.contentLeftInset - margin.contentRightInset, page.chatMeasure)
    anchors.bottom: parent.bottom
    anchors.bottomMargin: margin.contentBottomInset
    height: chatField.visible ? chatField.implicitHeight + above.height + (above.height > 0 ? page.sp(6) : 0)
      + (foot.visible ? foot.implicitHeight + page.sp(6) : 0) : 0

    // Over the box, as in the day's: what `@` offers, then what this
    // message is about — this chat's own thing (letting it go leaves for
    // the day's chat, with what was typed) and what `@` added.
    Column {
      id: above
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: chatField.top
      anchors.bottomMargin: height > 0 ? page.sp(6) : 0
      spacing: page.sp(6)
      MentionList {
        id: marginMentionList
        page: margin.page
        width: parent.width
        shown: chatField.visible && !!page.dayMention && page.dayMention.margin
        onPicked: chatField.forceActiveFocus()
      }
      ReplyPills {
        page: margin.page
        width: parent.width
        pane: "margin"
        visible: chatField.visible && page.marginReplies.length > 0
      }
      Text {
        visible: chatField.visible && !!page.marginReplying
        textFormat: Text.PlainText
        text: page.replyLabel("margin") + "  ·  "
          + page.keyName("chatSend") + " attaches · " + page.keyName("marginBack") + " cancels"
        color: page.accent
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      Chips {
        id: aboutChips
        page: margin.page
        width: parent.width
        fixed: true
        visible: chatField.visible && page.aboutChip !== null && !margin.inCard
        refs: page.aboutChip ? [page.aboutChip] : []
        onDrop: page.aboutToDay()
      }
      Chips {
        page: margin.page
        width: parent.width
        visible: chatField.visible && page.marginRefs.length > 0
        refs: page.marginRefs
        marked: page.chipMarked === "margin" ? refs.length - 1 : -1
        onDrop: function (i) { if (page.marginRefs[i]) chatField.dropMention(page.refKey(page.marginRefs[i])); page.marginRefs = page.marginRefs.filter(function (r, k) { return k !== i }); chatField.forceActiveFocus() }
      }
    }

    ChatField {
      id: chatField
      // The caret at the very start, nothing selected: ↑ leaves the box.
      readonly property bool atStart: cursorPosition === 0 && selectedText === ""
      page: margin.page
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: foot.visible ? foot.top : parent.bottom
      anchors.bottomMargin: foot.visible ? page.sp(6) : 0
      height: implicitHeight
      visible: page.marginOpen || margin.talk
      readOnly: margin.talk && !page.talkCanSend
      replyQuote: page.marginReplying ? page.marginReplying.quote : ""
      replyN: page.replyNumber("margin")
      onCancelReply: { page.cancelReply("margin"); chatField.forceActiveFocus() }
      // No model: said before anything is typed, and Enter is the way to
      // one; its chat still being read, said too, not a blank box
      // (2026-12-09).
      placeholderText: margin.busy ? page.keyName("marginBack") + " stops"
        : page.agentOffNow ? "no model chosen yet · " + page.keyName("chatSend") + ": choose one in Settings"
        : margin.talk && !page.talkCanSend ? "reading its chat…"
        : page.marginReplying ? "your reply…"
        : page.marginReplies.length > 0 ? "write, or reply to another passage…"
        : page.marginCanPoint ? "@ points at a task, a note, a paper…" : "…"
      busy: margin.busy
      onStop: page.stopAgent(margin.talk ? "talk" : "margin")
      onTextChanged: later.call(page.updateMarginMention)
      chipKeys: page.marginRefs.map(page.refKey)
      onMentionGone: function (key) { page.marginRefs = page.marginRefs.filter(function (r) { return page.refKey(r) !== key }) }
      onCursorPositionChanged: later.call(page.updateMarginMention)
      // The arrow: what Enter does here.
      onSendClicked: {
        if (page.marginReplying) page.attachReply("margin")
        else if (page.agentOffNow) page.openSettingsAt("model")
        else if (margin.talk) { page.sendTalk(); if (chatField.text === "") margin.toFoot() }
        else { page.sendChat(); if (chatField.text === "") margin.toFoot() }
        if (!page.settingsOpen) chatField.forceActiveFocus()
      }
      onKeyPressed: function (event) {
        page.keysSeen(event)
        if (page.copyChatSelection(event, chatField)) { event.accepted = true; return }
        if (page.marginMentionKey(event)) { event.accepted = true; return }
        if (page.answerSelected(event)) { event.accepted = true; return }
        if (page.replyKey("margin", event)) { event.accepted = true; return }
        if (margin.rateKeys(event)) { event.accepted = true; return }
        if (page.anywhereKey(event)) { event.accepted = true; return }
        if (margin.paneKeys(event)) { event.accepted = true; return }
        if (page.agentOffNow && Sc.hit(event, "chatSend")) { page.openSettingsAt("model"); event.accepted = true; return }
        if (Sc.hit(event, "chatLatest")) { margin.toFoot(); event.accepted = true; return }
        if (Sc.hit(event, "chatCopyLast")) { page.copyLastAnswer(margin.talk ? page.talkStream : page.marginStream); event.accepted = true; return }
        if (margin.talk) {
          if (margin.inCard && Sc.hit(event, "cardFields")) { page.cardKeys(); event.accepted = true; return }
          if (Sc.hit(event, "chatSend")) { page.sendTalk(); if (text === "") margin.toFoot() }
          else if (Sc.hit(event, "marginBack") && page.stopAgent("talk")) {}
          else if (Sc.hit(event, "marginBack")) page.leaveTalk()
          // The card's Ctrl+Z, said on it, done here too (2026-11-28).
          else if (Sc.hit(event, "undo") && text === "" && page.undoLastCard()) {}
          // ↑ with the caret at the box's start (2026-12-16, Pedro: "if my
          // cursor is in the text box, but in the beginning of it … arrow
          // up … navigate the elements"): up into what is above it.
          else if (Sc.hit(event, "marginUp") && chatField.atStart && page.talkCards.length > 0) page.focusTalkCard(page.talkCards.length - 1)
          else if (Sc.hit(event, "marginUp") && chatField.atStart && page.talkItem) { page.marginFocus = 0; marginKeys.forceActiveFocus() }
          else if (Sc.hit(event, "marginUp") && chatField.atStart && margin.inCard) page.cardUpFromChat()
          else return
          event.accepted = true
          return
        }
        if (Sc.hit(event, "chatSend")) { page.sendChat(); if (text === "") margin.toFoot() }
        else if (Sc.hit(event, "marginBack") && page.stopAgent("margin")) {}
        else if (Sc.hit(event, "marginBack")) page.closeRight()
        else if (Sc.hit(event, "undo") && text === "" && page.undoLastCard()) {}
        else if (Sc.hit(event, "marginUp") && chatField.atStart && page.marginLiveCards.length > 0) page.moveMarginFocus(-1)
        else return
        event.accepted = true
      }
    }

    // The keys, a line under the box, as under the day's (2026-11-28: the
    // margin said none).
    Text {
      id: foot
      visible: !margin.inCard && chatField.visible && !chatField.readOnly && !page.marginReplying
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      textFormat: Text.PlainText
      elide: Text.ElideRight
      // Each key said until used three times, the keys sheet always
      // (page.footKeys, docs/hints.md G); a chip's Backspace while it can be used.
      readonly property var chip: page.chipMarked === "margin" ? ["Backspace again lets it go", ""]
        : page.marginRefs.length > 0 && chatField.cursorPosition === 0 && !chatField.readOnly
          ? ["Backspace " + (chatField.text === "" ? "lets go of the chip" : "marks the chip"), "chipDrop"] : null
      text: page.footKeys(page.marginReplies.length > 0
        ? [[page.marginReplies.length + (page.marginReplies.length === 1 ? " reply" : " replies"), ""],
           [page.keyName("chatSend") + " sends", "chatSend"], [page.keyName("chatAnswer") + " more", "chatAnswer"], [page.keyName("keys") + " keys", "keys"]]
        : [chip, [page.keyName("chatSend") + " sends", "chatSend"], page.marginCanPoint ? ["@ attach", "mention"] : null,
           [page.keyName("chatAnswer") + " reply", "chatAnswer"], [page.keyName("marginBack") + (margin.inCard ? " leave" : margin.talk ? " the list" : " back"), "marginBack"],
           margin.inCard ? [page.keyName("cardFields") + " its fields", "cardFields"] : null,
           [page.keyName("keys") + " keys", "keys"]])
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
}
