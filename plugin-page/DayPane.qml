import Quickshell
import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui
import "Shortcuts.js" as Sc
import "Answers.js" as Answers

// The day conversation (docs/agent.md, "The day conversation", 2026-10-21):
// the right pane's home. The student talks to the day, not to a line:
// the morning's observation waits at the top, then the day's turns, then
// the box. Beside the note, in the margin's place; beside the dashboard, in
// the room a task's conversation takes. A past day's conversation reads
// here too, and is talked in no more: today's is where you talk. `page` is
// the page itself.
BorderSurface {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: dayPane
  required property Item page
  readonly property var sheet: page.sheetItem
  property alias dayFieldRef: dayField
  property alias dayFootRef: dayFoot      // the line under the box (tests/page)
  property alias mentionListRef: dayMentionList
  // Where the pane stands (the live suite reads it): how far it is
  // scrolled, where today's rule is, the room under today, the header.
  function viewState() {
    return { y: dayFlick.contentY, top: historyColumn.visible ? historyColumn.y + todayRule.y : -1, h: dayFlick.height,
             ch: dayFlick.contentHeight, room: todayRoom.height, title: dayTitle.text, foot: dayFlick.atFoot,
             sitting: dayPane.sittingTop, sittingLabel: dayPane.sittingRule ? dayPane.sittingRule.label : "" }
  }
  // The newest sitting's rule (DayRule tells it) and where it stands in
  // the column: the room under today is measured from it.
  property Item sittingRule: null
  property real sittingTop: -1
  function measureSitting() {
    var r = dayPane.sittingRule
    dayPane.sittingTop = r && r.visible ? r.mapToItem(dayColumn, 0, 0).y : -1
  }
  onSittingRuleChanged: later.call(dayPane.measureSitting)
  property alias paperKeysRef: paperKeys
  property alias flickRef: dayFlick
  // To the conversation's foot, and kept there: after sending, and on
  // opening another chat.
  function toFoot() {
    dayFlick.atFoot = true
    dayFlick.contentY = Math.max(0, dayFlick.contentHeight - dayFlick.height)
  }
  // …unless a turn is being shown on purpose.
  function atRest() { if (dayPane.pinTurn >= 0) dayPane.toPin(); else dayPane.toFoot() }
  // A turn shown on purpose (a question's answer, from the PDF): the
  // conversation held at it, not at its foot, until a new turn comes; it
  // and the answer after it lit a moment.
  property int pinTurn: -1
  property int pinCount: 0
  property int litTurn: -1
  // The day's last answer: the one its rating keys (Alt+= / Alt+-) act on,
  // and so the one whose "helpful" stays in view.
  readonly property int lastAnswer: {
    for (var i = page.dayTurns.length - 1; i >= 0; i--) if (page.dayTurns[i].role === "agent") return i
    return -1
  }
  function showTurn(i) {
    dayPane.pinTurn = i
    dayPane.pinCount = page.dayTurns.length
    dayPane.litTurn = i
    litTimer.restart()
    later.call(dayPane.toPin)
  }
  function toPin() {
    var it = dayPane.pinTurn >= 0 ? turnsRep.itemAt(dayPane.pinTurn) : null
    if (!it) return
    dayFlick.contentY = Math.max(0, Math.min(dayFlick.contentHeight - dayFlick.height, it.y - page.sp(12)))
  }
  Timer { id: litTimer; interval: 2600; onTriggered: dayPane.litTurn = -1 }

  // Your own questions, one after another (Alt+↑ / Alt+↓, 2026-11-22): the
  // first Alt+↑ goes to the last thing you asked, each next one to the one
  // before; Alt+↓ past the last goes back to the foot. Before the first
  // shown, the earlier sessions unfold.
  property int askAt: -1
  function questions() {
    var out = []
    for (var i = 0; i < page.dayTurns.length; i++)
      if (page.dayTurns[i].role !== "agent" && !(dayPane.folded && i < dayPane.earlier)) out.push(i)
    return out
  }
  function jumpQuestion(d) {
    var q = dayPane.questions()
    if (q.length === 0) { page.showHint("nothing asked here yet"); return }
    var k = dayPane.askAt < 0 ? (d < 0 ? q.length - 1 : -1) : q.indexOf(dayPane.askAt) + d
    if (dayPane.askAt >= 0 && q.indexOf(dayPane.askAt) < 0) k = d < 0 ? q.length - 1 : -1
    if (k < 0 && d < 0 && dayPane.folded) {
      dayPane.earlierOpen = true
      later.call(function () { dayPane.jumpQuestion(-1) })
      return
    }
    if (k < 0 || k >= q.length) {
      dayPane.askAt = -1
      if (d > 0) dayPane.toFoot()
      else page.showHint("the first thing you asked here")
      return
    }
    dayPane.askAt = q[k]
    dayPane.showTurn(q[k])
    page.showHint("your questions: " + (k + 1) + " of " + q.length)
  }
  Connections {
    target: dayPane.page
    function onDayTurnsChanged() { dayPane.askAt = -1 }
    function onRoomRelChanged() { dayPane.askAt = -1; dayPane.earlierOpen = false; later.call(dayPane.atRest) }
    function onNoteRoomChanged() { later.call(dayPane.atRest) }
  }

  // A paper's or a note's chat: its earlier sessions folded to one line
  // (2026-11-22), all but their last exchange, today's turns under it; a
  // click on the line, or Alt+↑ before the first question, unfolds them.
  property bool earlierOpen: false
  readonly property int earlier: {
    if (!(page.paper.room || page.noteRoom)) return 0
    var today = Qt.formatDate(new Date(), "yyyy-MM-dd"), n = 0
    for (var i = 0; i < page.dayTurns.length; i++) {
      if (String(page.dayTurns[i].at || "").slice(0, 10) >= today) break
      n++
    }
    // The last exchange before today stays in view, so the chat opens on
    // where it was left.
    for (var j = n - 1; j >= 0; j--) if (page.dayTurns[j].role !== "agent") return j
    return 0
  }
  readonly property bool folded: !dayPane.earlierOpen && dayPane.earlier >= 2
  Connections {
    target: dayPane.page
    function onDayTurnsChanged() { if (dayPane.pinTurn >= 0 && dayPane.page.dayTurns.length !== dayPane.pinCount) dayPane.pinTurn = -1 }
    function onNoteRoomChanged() { dayPane.pinTurn = -1 }
  }
  // A paper's room (plan.md item 15, step 2): its marks as a list, or its
  // chat; the pane turns between them.
  readonly property bool listing: page.paper.room && page.paper.listing

  readonly property bool besideDash: page.dayBesideDash
  // The flip, named under the box (2026-11-22): where Alt+Z goes from here.
  readonly property string flipHint: !page.paneSizable || besideDash ? ""
    : page.keyName("paneFlip") + " " + (page.paneSplit === "reading" ? "discussing" : "reading") + " · "
  // The rail of quoted words, beside a paper's answers when the pane is wide
  // enough for the measure (at least about 53 characters) and a rail of
  // 180 px; the measure gives way to it down to 440 px.
  readonly property int railFor: page.paper.room && dayPane.room >= page.sp(440) + page.railGap + page.sp(180)
    ? Math.max(page.sp(180), Math.min(page.railWidth, dayPane.room - page.railGap - page.chatMeasure)) : 0
  readonly property int columnWidth: dayPane.railFor > 0 ? Math.min(page.chatMeasure, dayPane.room - page.railGap - dayPane.railFor)
    : Math.min(dayPane.room, page.chatMeasure)
  // What the conversation may fill: the list but its scroll bar's room,
  // which is in the pane's padding (2026-12-02: the cards ran their
  // border under the bar). So the cards still line up with the field.
  readonly property real room: dayFlick.width - page.barLane
  visible: page.dayShown && (besideDash || (page.marginWidth > 0 && page.problem === ""))
  // Against the window's right edge, beside the note or the dashboard;
  // past it while one at a time the middle is shown (Page.paneTucked).
  x: page.paneAlone && page.paneTucked && !besideDash ? page.contentItem.width + page.sp(40) : page.contentItem.width - page.edge - width
  y: besideDash ? (page.alongside ? 0 : page.sheetMargin) : sheet.y - page.tabsH
  height: besideDash ? (page.alongside ? page.contentItem.height : page.contentItem.height - page.sheetMargin * 2) : sheet.height + page.tabsH
  width: besideDash ? page.talkWidth : page.marginWidth
  radius: page.alongside ? 0 : page.overlayRadius
  color: page.background
  borderSpec: page.cardSpec
  padding: page.sp(22)

  MouseArea { anchors.fill: parent; onClicked: page.dayKeysItem().forceActiveFocus() }
  // Opened again: at its foot, wherever it was left.
  onVisibleChanged: if (visible) later.call(dayPane.atRest)
  Component.onCompleted: if (visible) later.call(dayPane.atRest)

  // Its edge, dragged (PaneEdge.qml).
  PaneEdge { page: dayPane.page; visible: on }

  // In the window the pane sits on the same ground as the note; a
  // hairline keeps them apart, as the sidebar's does on its side.
  Rectangle {
    visible: page.alongside
    // On the pane's own edge, where the focus frame is drawn too.
    anchors.left: parent.left
    width: 1
    height: parent.height
    color: page.faint
  }

  // The header's line: the title, and the split's word (PaneSplit) at its
  // right, so the line is there for the word even over today's chat.
  Item {
    id: titleRow
    anchors.top: parent.top
    anchors.topMargin: dayPane.contentTopInset
    anchors.left: parent.left
    anchors.right: parent.right
    height: Math.max(dayTitle.text === "" ? 0 : dayTitle.implicitHeight, paneSplit.visible ? paneSplit.implicitHeight : 0)
  }
  Text {
    id: dayTitle
    anchors.verticalCenter: titleRow.verticalCenter
    anchors.left: parent.left
    anchors.leftMargin: dayPane.contentLeftInset
    anchors.right: roomSwitch.visible ? roomSwitch.left : paneSplit.left
    anchors.rightMargin: page.sp(10)
    elide: Text.ElideRight
    textFormat: Text.PlainText
    // The one chat has no header (2026-11-21): its first line is today's
    // rule, which says where and when, whatever day the middle shows
    // (2026-12-01). A paper's chat still says whose it is.
    visible: text !== ""
    text: page.paper.room ? (page.roomLabel || "").toUpperCase()
      : page.noteRoom && page.tabsOn ? "CHAT · " + (page.roomLabel || "").toUpperCase()
      : page.noteRoom ? "ABOUT " + (page.roomLabel || "").toUpperCase()
      // Under the tabs, whose chat it is, as the paper's says.
      : page.tabsOn ? "CHAT · THE DAY"
      : ""
    color: page.dim
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.caption)
  }

  // A paper's room, its two sides as words with their keys (2026-12-06,
  // Pedro: "there's no clear way of coming back from the chat to that
  // overview"): marks · chat, the one shown lit as the strip's chips, the
  // other with the key that goes there; a click goes too.
  Row {
    id: roomSwitch
    visible: page.paper.room
    spacing: page.sp(6)
    anchors.verticalCenter: titleRow.verticalCenter
    x: (paneSplit.visible ? paneSplit.x - page.sp(10) : dayPane.width - dayPane.contentRightInset) - width
    Repeater {
      model: [{ list: true, label: "marks", key: "marginBack" }, { list: false, label: "chat", key: "paperChat" }]
      Rectangle {
        required property var modelData
        readonly property bool on: dayPane.listing === modelData.list
        width: switchText.implicitWidth + page.sp(14)
        height: switchText.implicitHeight + page.sp(6)
        radius: Style.cornerRadius
        color: on ? page.selectedFill : switchArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
        border.width: 1
        border.color: on ? page.accent : page.faint
        Text {
          id: switchText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: parent.modelData.label + (parent.on ? "" : " " + page.keyName(parent.modelData.key))
          color: parent.on ? page.foreground : page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        MouseArea {
          id: switchArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: if (!parent.on) { if (parent.modelData.list) page.paper.showList(); else page.paper.showChat() }
        }
      }
    }
  }

  // Which split the pane is in, and the way to flip it (PaneSplit.qml).
  PaneSplit {
    id: paneSplit
    page: dayPane.page
    visible: shown && !dayPane.besideDash
    anchors.verticalCenter: titleRow.verticalCenter
    anchors.right: parent.right
    anchors.rightMargin: dayPane.contentRightInset
  }

  // ------------------------------------------------- the paper's marks
  Item {
    id: paperKeys
    anchors.fill: parent
    Keys.onPressed: function (event) { if (page.paper.keyPressed(event)) event.accepted = true }
  }
  Column {
    id: paperView
    visible: dayPane.listing
    anchors.top: titleRow.bottom
    anchors.topMargin: page.sp(12)
    anchors.left: parent.left
    anchors.leftMargin: dayPane.contentLeftInset
    anchors.right: parent.right
    anchors.rightMargin: dayPane.contentRightInset
    anchors.bottom: parent.bottom
    anchors.bottomMargin: dayPane.contentBottomInset
    spacing: page.sp(8)

    // The strip: all, highlights, questions — as the dashboard's courses.
    Row {
      spacing: page.sp(6)
      Repeater {
        model: [{ f: "all", label: "all", key: "paperAll" }, { f: "h", label: "highlights", key: "paperHighlights" },
                { f: "q", label: "questions", key: "paperQuestions" }]
        Rectangle {
          required property var modelData
          readonly property bool on: page.paper.filter === modelData.f
          readonly property int n: page.paper.count(modelData.f)
          width: chipText.implicitWidth + page.sp(14)
          height: chipText.implicitHeight + page.sp(6)
          radius: Style.cornerRadius
          // Under the hand, the hover's fill, as other chips (2026-11-25, the
          // mouse pass).
          color: on ? page.selectedFill : chipArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
          border.width: 1
          border.color: on ? page.accent : page.faint
          Text {
            id: chipText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: parent.modelData.label + " " + parent.n
              + (parent.modelData.f === "q" && page.paper.waiting.length > 0 ? " · " + page.paper.waiting.length + " waiting" : "")
            color: parent.on ? page.foreground : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // As its key: the list from the paper as a whole (it was the
            // first row, the PDF not shown it, and past the end of a list
            // narrowed to none: 2026-11-27).
            onClicked: { page.paper.filter = parent.modelData.f; page.paper.at = -1; paperKeys.forceActiveFocus() }
          }
        }
      }
    }

    // The first row: the paper as a whole — Enter asks about it with
    // nothing attached.
    Rectangle {
      id: wholeRow
      readonly property bool hot: page.paper.at === -1 && paperKeys.activeFocus
      width: parent.width
      height: wholeColumn.implicitHeight + page.sp(8)
      radius: Style.cornerRadius
      color: hot ? page.selectedFill : wholeArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
      border.width: 1
      border.color: hot ? page.accent : page.faint
      onHotChanged: page.selected(wholeRow, "right", hot)
      Column {
        id: wholeColumn
        x: page.sp(8)
        y: page.sp(4)
        width: parent.width - page.sp(16)
        spacing: page.sp(1)
        Text {
          textFormat: Text.PlainText
          text: "the whole paper"
          color: page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: "ask about it as a whole: a summary, its main ideas, anything"
            + (page.paper.answers > 0 ? " · " + page.paper.answers + (page.paper.answers === 1 ? " answer" : " answers") + " so far" : "")
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
      MouseArea {
        id: wholeArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { page.paper.pick(-1); page.paper.marks = []; page.paper.showChat() }
      }
    }

    ListView {
      id: paperListView
      acceptedButtons: Qt.NoButton
      QC.ScrollBar.vertical: ScrollMark { id: paperListBar; page: dayPane.page }
      TouchScroll { flickable: paperListView }
      width: parent.width
      // No rows: no room taken (2026-12-09), so the words on how to mark
      // one and the keys' line stay in the pane, under "the whole paper";
      // the list took the pane's height and pushed both off its foot.
      height: page.paper.rows.length === 0 ? 0 : parent.height - y - paperFoot.implicitHeight - page.sp(8)
      clip: true
      spacing: page.sp(2)
      model: page.paper.rows
      currentIndex: page.paper.at
      boundsBehavior: Flickable.StopAtBounds
      highlightFollowsCurrentItem: false
      onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
      // A mark picked in the PDF: its row brought into view, lit (2026-11-27:
      // lit, it could be twenty rows out of sight).
      Connections {
        target: page.paper.item
        function onPickedChanged() {
          var id = page.paper.item ? page.paper.item.picked : "", rows = page.paper.rows
          for (var i = 0; id !== "" && i < rows.length; i++)
            if (rows[i].id === id) { paperListView.positionViewAtIndex(i, ListView.Contain); return }
        }
      }
      delegate: Rectangle {
        id: markRow
        required property var modelData
        required property int index
        readonly property bool hot: index === page.paper.at && paperKeys.activeFocus
        // Picked in the PDF, the keys there: lit still, so the row and the
        // mark being changed are seen as one.
        readonly property bool shown: !!(page.paper.item && page.paper.item.picked === modelData.id)
        readonly property bool kept: page.paper.kept.indexOf(modelData.id) >= 0
        readonly property string state_: page.paper.markState(modelData)
        // Its "chat": on the lit row, and on the one under the hand.
        readonly property bool offersChat: hot || shown || (markHover.hovered && page.handOn)
        width: paperListView.width - paperListBar.lane   // clear of the scroll bar (2026-12-02)
        height: markColumn.implicitHeight + page.sp(8)
        radius: Style.cornerRadius
        color: hot || shown ? page.selectedFill : markHover.hovered && page.handOn ? page.hoverFill : "transparent"
        border.width: shown && !hot ? 1 : 0
        border.color: page.accent
        onHotChanged: page.selected(markRow, "right", hot)
        HoverHandler { id: markHover }
        Rectangle {
          visible: markRow.kept
          width: 2
          height: parent.height
          color: page.accent
        }
        Column {
          id: markColumn
          x: page.sp(8)
          y: page.sp(4)
          width: parent.width - page.sp(16)
          spacing: page.sp(1)
          Row {
            spacing: page.sp(6)
            Rectangle {
              width: page.sp(7)
              height: page.sp(7)
              radius: 2
              anchors.verticalCenter: parent.verticalCenter
              color: markRow.modelData.kind === "q" ? page.palette.blue : page.palette.yellow
            }
            Text {
              // Room kept for "chat" at the right whether it shows or not,
              // so nothing moves when it does.
              width: Math.min(implicitWidth, markColumn.width - page.sp(13) - markChat.width - page.sp(8))
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: "p. " + markRow.modelData.page + (markRow.modelData.placed ? "" : " · not found on its page")
                + (markRow.state_ === "waiting" ? " · waiting" : markRow.state_ === "answered" ? " · answered" : "")
              color: markRow.state_ === "waiting" ? page.accent : page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
          }
          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: "“" + markRow.modelData.text + "”"
            color: page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.italic: true
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          // An answered question's answer, its first words.
          Text {
            readonly property var answer: markRow.state_ === "answered" ? page.paper.answerOf(markRow.modelData.id) : null
            visible: answer !== null
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: answer ? "→ " + Answers.gist(answer.text, 160).text : ""
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Text {
            visible: !!markRow.modelData.note
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: markRow.modelData.note || ""
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          // A click takes the keys to the mark in the PDF, to change or
          // remove it there. A double click asked about it until
          // 2026-11-25 (the mouse pass), but its first click had already
          // jumped: "chat" on the row asks instead.
          onClicked: page.paper.edit(markRow.index)
        }
        Text {
          id: markChat
          anchors.top: parent.top
          anchors.topMargin: page.sp(4)
          anchors.right: parent.right
          anchors.rightMargin: page.sp(8)
          opacity: markRow.offersChat ? 1 : 0
          textFormat: Text.PlainText
          text: "chat"
          color: markChatArea.containsMouse && page.handOn ? page.accent : page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
          font.underline: markChatArea.containsMouse && page.handOn
          MouseArea {
            id: markChatArea
            anchors.fill: parent
            anchors.margins: -page.sp(4)
            enabled: markRow.offersChat
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { page.paper.attach(markRow.modelData.id); page.paper.showChat() }
            Tip { host: dayPane.page; act: "paperOpen"; shown: parent.containsMouse; text: page.tip("Ask about this mark in the paper's chat", "paperOpen") }
          }
        }
      }
    }

    Text {
      visible: page.paper.rows.length === 0
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: page.paper.count("all") === 0
        ? "Nothing marked yet. Select words in the PDF, then " + page.keyName("pdfMark") + " for a highlight or "
          + page.keyName("pdfQuestion") + " for a question."
        : "None here."
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    Text {
      id: paperFoot
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: page.keyName("paperOpen") + (page.paper.at < 0 ? " chats about the whole paper · " : " asks about this mark · ")
        + page.keyName("paperKeep") + " keeps several · "
        + (page.paper.at >= 0 ? page.keyName("paperEdit") + " or a click edits it in the PDF · " : "")
        + "1 2 3 filter"
        + (page.paper.waiting.length > 0 ? " · " + page.keyName("paperAskWaiting") + " asks the " + page.paper.waiting.length + " waiting" : "")
        + " · " + page.keyName("paperBack") + " closes the chat"
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }

  Flickable {
    id: dayFlick
    acceptedButtons: Qt.NoButton
    QC.ScrollBar.vertical: ScrollMark { page: dayPane.page }
    visible: !dayPane.listing
    anchors.top: titleRow.bottom
    anchors.topMargin: page.sp(14)
    anchors.left: parent.left
    anchors.leftMargin: dayPane.contentLeftInset
    anchors.right: parent.right
    anchors.rightMargin: dayPane.contentRightInset - page.barLane   // the bar in the padding
    anchors.bottom: dayBox.top
    anchors.bottomMargin: page.sp(10)
    clip: true
    contentWidth: width
    contentHeight: dayColumn.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    // A new turn is seen: the conversation keeps to its foot — but for a
    // turn shown on purpose, which it keeps to.
    onContentHeightChanged: {
      dayFlick.seenCh = contentHeight
      // Earlier days brought in at the top: what was in view stays put.
      if (dayFlick.keepFromBottom >= 0) {
        contentY = Math.max(0, contentHeight - dayFlick.keepFromBottom)
        dayFlick.keepFromBottom = -1
        return
      }
      // At the foot by the content shrinking under a still view: at the
      // foot, though contentY never moved to say so.
      if (!dayFlick.atFoot && contentY >= contentHeight - height - page.sp(4)) dayFlick.atFoot = true
      if (dayPane.pinTurn >= 0) dayPane.toPin()
      // At the foot it follows what comes; scrolled up to read, it stays
      // there (2026-11-28: a card settling, a reload, the pane resized —
      // each took the reader back down).
      else if (contentHeight > height) { if (dayFlick.atFoot) contentY = contentHeight - height }
      // Too little to scroll: the days before fill the pane first.
      else if (page.historyMore && page.historyRows.length > 0) later.call(page.moreHistory)
    }
    // At the top, the days before come in, a few at a time (2026-11-21).
    property real keepFromBottom: -1
    onContentYChanged: {
      // A move of the reader's, not the layout's: Flickable nudges contentY
      // as its content or its height changes, before saying so, and that
      // took the pane off its foot with nobody scrolling (2026-11-28).
      if (!dayFlick.resizing && contentHeight === dayFlick.seenCh && height === dayFlick.seenH)
        dayFlick.atFoot = contentY >= contentHeight - height - page.sp(4)
      if (keepFromBottom < 0 && contentHeight > height && contentY < page.sp(40)
          && contentHeight - contentY - height > page.sp(40) && page.historyMore) {
        keepFromBottom = contentHeight - contentY
        if (!page.moreHistory()) keepFromBottom = -1
      }
    }

    TouchScroll { flickable: dayFlick }

    // Kept at its foot when the box grows or shrinks under it (2026-11-22):
    // the last answer's rating stayed half under a box of three lines.
    property bool atFoot: true
    property bool resizing: false
    property real seenCh: 0
    property real seenH: 0
    onHeightChanged: {
      dayFlick.seenH = height
      if (dayFlick.atFoot && contentHeight > height) {
        dayFlick.resizing = true
        contentY = contentHeight - height
        dayFlick.resizing = false
      }
    }

    // The exchange shown on purpose, lit behind its turns a moment.
    Rectangle {
      readonly property Item from: dayPane.litTurn >= 0 ? turnsRep.itemAt(dayPane.litTurn) : null
      readonly property Item to: dayPane.litTurn >= 0 ? turnsRep.itemAt(dayPane.litTurn + 1) || from : null
      visible: from !== null
      x: -page.sp(6)
      y: from ? from.y - page.sp(4) : 0
      width: dayColumn.width + page.sp(12)
      height: from && to ? to.y + to.height - from.y + page.sp(8) : 0
      radius: Style.cornerRadius
      color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.12)
      opacity: litTimer.running ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(500) } }
    }

    Column {
      id: dayColumn
      onHeightChanged: later.call(dayPane.measureSitting)
      // At the chat's measure, against the left (2026-11-22): a wide pane
      // keeps its lines readable, and beside a paper the room past them
      // holds the rail of the words an answer quotes (ChatTurn).
      width: dayPane.columnWidth
      spacing: page.sp(12)

      // The days before, one chat with today's (2026-11-21): each day's
      // rule, then what was said in its own chat, whole, and its other
      // places a line each, in the order said. An answer there can be
      // replied to (Ctrl+R), which brings it into today's message. Cards
      // and ratings stay with their own day.
      Column {
        id: historyColumn
        width: dayColumn.width
        spacing: 0
        visible: page.historyRows.length > 0
        Repeater {
          model: page.historyRows
          Loader {
            id: hrow
            required property var modelData
            width: historyColumn.width
            sourceComponent: modelData.kind === "day" || modelData.kind === "sitting" ? dayRuleRow : modelData.kind === "fold" ? foldRow : turnRow
          }
        }
        DayRule {
          id: todayRule
          page: dayPane.page
          width: historyColumn.width
          label: page.todayLabel
          today: true
        }
      }
      Component {
        id: dayRuleRow
        DayRule {
          page: dayPane.page
          label: parent ? parent.modelData.label : ""
        }
      }
      Component {
        id: foldRow
        Item {
          readonly property var row: parent ? parent.modelData : ({})
          implicitHeight: hfold.height + page.sp(8)
          FoldLine {
            id: hfold
            page: dayPane.page
            width: parent.width
            rowKey: parent.row.key || ""
            flick: dayFlick
            head: parent.row.g ? page.sayFold(parent.row.g) : ""
            tail: parent.row.g ? page.sayFoldLast(parent.row.g) : ""
            onAct: page.convoAct(rowKey)
          }
        }
      }
      Component {
        id: turnRow
        Column {
          readonly property var t: parent ? parent.modelData.t : ({})
          spacing: page.sp(2)
          bottomPadding: t.role === "agent" ? page.chatTurnGap : Math.round(page.chatTurnGap * 0.55)
          Text {
            visible: parent.t.where === "open"
            textFormat: Text.PlainText
            text: "when you opened the page" + (parent.t.at ? " · " + String(parent.t.at).slice(11, 16) : "")
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Turn {
            page: dayPane.page
            width: parent.width
            t: parent.t
            pane: "day"
            flick: dayFlick
            onLinkActivated: function (link) { page.openCitation(link) }
          }
        }
      }

      FoldLine {
        visible: dayPane.folded
        page: dayPane.page
        width: dayColumn.width
        head: dayPane.earlier + " earlier turns about this " + (page.paper.room ? "paper" : "note")
        tail: page.keyName("chatPrevQuestion") + " or a click unfolds them"
        onAct: dayPane.earlierOpen = true
      }
      Repeater {
        id: turnsRep
        model: page.dayTurns
        Column {
          id: turn
          required property var modelData
          visible: !(dayPane.folded && index < dayPane.earlier)
          required property int index
          width: dayColumn.width
          spacing: page.sp(2)
          // Room between turns, so each exchange reads as one (2026-11-19):
          // at 2 px apart the answer, its rating, the next quote and the
          // next bubble ran together.
          // A question sits closer to its answer than to the turn before,
          // so each exchange reads as a pair.
          bottomPadding: modelData.role === "agent" ? page.chatTurnGap : Math.round(page.chatTurnGap * 0.55)
          HoverHandler { id: turnHover }
          // What the agent said unasked on opening the page, before this
          // turn: a turn of its own, answered in the box like any other.
          Repeater {
            model: page.openingBefore(turn.index)
            Column {
              required property var modelData
              width: turn.width
              spacing: page.sp(2)
              DayRule {
                page: dayPane.page
                pane: dayPane
                width: parent.width
                sittingKey: "o:" + parent.modelData.at
                label: page.sittingStarts[sittingKey] || ""
              }
              Text {
                textFormat: Text.PlainText
                text: "when you opened the page" + (modelData.at ? " · " + modelData.at.slice(11, 16) : "")
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              // A turn as any other (Turn.qml): its citations open, its
              // words can be replied to (2026-11-28: it was bare words).
              Turn {
                page: dayPane.page
                width: parent.width
                t: ({ role: "agent", text: modelData.text, at: modelData.at })
                pane: "day"
                flick: dayFlick
                onLinkActivated: function (link) { page.openCitation(link) }
              }
            }
          }
          // Today's other places — a task's chat, a paper's — said before
          // this turn: a line each, in the order said.
          Repeater {
            model: page.convoBefore(turn.index)
            FoldLine {
              required property var modelData
              page: dayPane.page
              width: turn.width
              rowKey: "g::" + modelData.thread
              flick: dayFlick
              head: page.sayFold(modelData)
              tail: page.sayFoldLast(modelData)
              onAct: page.convoAct(rowKey)
            }
          }
          // A sitting begins with this turn: an hour since the last word.
          DayRule {
            page: dayPane.page
            pane: dayPane
            width: turn.width
            sittingKey: "t:" + turn.index
            label: page.sittingStarts[sittingKey] || ""
          }
          // The marks a message about a paper pointed at, over its bubble — clickable to jump to the mark.
          TurnRef {
            page: dayPane.page
            alignTo: dayTurn.bubbleWidth
            clickable: modelData.role === "student" && !!modelData.marks && modelData.marks.length > 0
            onClickedAt: function (i) { if (modelData.marks && modelData.marks[i]) page.jumpToMark(modelData.marks[i]) }
            parts: modelData.role === "student" && !!modelData.marks ? modelData.marks.map(function (id) { return page.paper.head(id) }) : []
          }
          // The turn, drawn as every pane draws one (Turn.qml).
          Turn {
            id: dayTurn
            page: dayPane.page
            width: turn.width
            t: modelData
            pane: "day"
            // The last turn failed: the message before it, to try again.
            asked: !!modelData.error && turn.index === page.dayTurns.length - 1 && turn.index > 0
              && page.dayTurns[turn.index - 1].role !== "agent" ? String(page.dayTurns[turn.index - 1].text || "") : ""
            railRoom: dayPane.railFor
            flick: dayFlick
            onLinkActivated: function (link) { page.openCitation(link) }
          }
          // Many proposed at once (2026-12-02): one word, or one key, for
          // all of this answer's cards still open.
          // A Flow (2026-12-02): in a narrow pane, with the keys shown, the
          // words ran out of the chat and under its scroll bar.
          Flow {
            id: allRow
            width: parent.width
            readonly property var open: modelData.role === "agent" && (modelData.proposals || []).length > 1
              ? page.dayTurnCards(modelData.proposals[0].id) : []
            readonly property bool keysHere: page.dayCardFocus >= 0 && !!page.dayOpenCards[page.dayCardFocus]
              && open.some(function (c) { return c.id === page.dayOpenCards[page.dayCardFocus].id })
            visible: open.length > 1
            topPadding: page.sp(6)
            bottomPadding: page.sp(2)
            spacing: page.sp(14)
            Text {
              textFormat: Text.PlainText
              text: allRow.open.length + " changes"
              color: page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Repeater {
              model: [{ say: "accept all", how: "accept", act: "dayAcceptAll" }, { say: "decline all", how: "decline", act: "dayDeclineAll" }]
              Text {
                id: allWord
                required property var modelData
                textFormat: Text.PlainText
                text: modelData.say + (allRow.keysHere ? "  " + page.keyName(modelData.act) : "")
                color: allArea.containsMouse && page.handOn ? page.accent : modelData.how === "accept" ? page.foreground : page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
                MouseArea {
                  id: allArea
                  anchors.fill: parent
                  anchors.margins: -page.sp(4)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { if (allRow.open.length > 0) page.settleDayCards(allRow.open[0].id, allWord.modelData.how); dayField.forceActiveFocus() }
                  // "accept all" under the mouse: the board shows all of it.
                  onContainsMouseChanged: if (allWord.modelData.how === "accept" && allRow.open.length > 0)
                    page.hoverDayCard(allRow.open[0].id, true, containsMouse)
                  Tip { host: dayPane.page; shown: parent.containsMouse; text: page.tip(allWord.modelData.how === "accept" ? "Do what every card of this answer says" : "Decline every card of this answer", allWord.modelData.act) }
                }
              }
            }
          }
          // What it proposed: a card each, the same item as the dashboard's
          // row — structured, not prose: ◇ and its kind, the box and what
          // changes in it, the day as a pill, the reason faint.
          Repeater {
            id: cards
            readonly property string turnAt: modelData.at || ""
            model: modelData.role === "agent" ? (modelData.proposals || []) : []
            // The margin's card (MarginCard.qml), one card in every pane
            // (2026-11-28: this was a copy of it that had drifted — no
            // room for a long day, no error line).
            MarginCard {
              id: card
              required property var modelData
              width: parent.width
              page: dayPane.page
              p: Object.assign({}, page.dayCardLive(modelData) || modelData, { ledger: modelData.id, at: cards.turnAt })
              flick: dayFlick
              hot: live && page.dayCardFocus >= 0 && !!page.dayOpenCards[page.dayCardFocus]
                && page.dayOpenCards[page.dayCardFocus].id === modelData.id
              onFocused: {
                for (var i = 0; i < page.dayOpenCards.length; i++)
                  if (page.dayOpenCards[i].id === card.modelData.id) page.dayCardFocus = i
                dayField.forceActiveFocus()
              }
              onAccepted: page.settleDayCardById(card.modelData.id, "accept")
              onDeclinedClick: page.settleDayCardById(card.modelData.id, "decline")
              onUndone: page.undoSettledCard(card.modelData.id)
              // Under the mouse, the board shows what it would do.
              HoverHandler { onHoveredChanged: page.hoverDayCard(card.modelData.id, false, hovered) }
            }
          }
          // Helpful or not: the student's word on the answer, for the
          // weekly review and the eval cases. A word again takes it back.
          // Under the last answer, with its keys; under an earlier one only
          // while the pointer is on it, or once chosen (2026-11-19): "helpful
          // not helpful" under every answer was noise between the turns. Its
          // room is kept, so nothing moves when it shows.
          // A Flow: in a narrow pane "not helpful" goes to the next line,
          // not under the scroll bar (2026-12-03, the Mac's wider font).
          Flow {
            id: rateRow
            width: parent.width
            readonly property bool last: turn.index === dayPane.lastAnswer
            readonly property bool rated: page.dayRatingOf(turn.index) !== ""
            visible: modelData.role === "agent" && !modelData.error && !!modelData.text
            opacity: last || rated || turnHover.hovered && page.handOn ? 1 : 0
            topPadding: page.sp(4)
            spacing: page.sp(12)
            Repeater {
              model: [{ value: "up", text: "helpful", act: "dayHelpful" }, { value: "down", text: "not helpful", act: "dayNotHelpful" }]
              Row {
                required property var modelData
                readonly property bool chosen: page.dayRatingOf(turn.index) === modelData.value
                spacing: page.sp(5)
                KeyCaps {
                  visible: rateRow.last
                  anchors.verticalCenter: parent.verticalCenter
                  page: dayPane.page
                  size: page.fs(Style.font.caption)
                  key: page.keyName(parent.modelData.act)
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: (parent.chosen ? "✓ " : "") + parent.modelData.text
                  color: parent.chosen ? page.accent : rateArea.containsMouse && page.handOn ? page.foreground : page.faint
                  font.family: page.fontFamily
                  font.pixelSize: page.fs(Style.font.caption)
                  MouseArea {
                    id: rateArea
                    anchors.fill: parent
                    anchors.margins: -page.sp(4)
                    enabled: rateRow.opacity > 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { page.focusPane("right"); page.rateDay(turn.index, parent.parent.modelData.value) }
                  }
                }
              }
            }
          }
        }
      }

      // The morning's words with no turn after them yet.
      Repeater {
        model: page.openingBefore(page.dayTurns.length)
        Column {
          required property var modelData
          width: dayColumn.width
          spacing: page.sp(2)
          DayRule {
            page: dayPane.page
            pane: dayPane
            width: parent.width
            sittingKey: "o:" + parent.modelData.at
            label: page.sittingStarts[sittingKey] || ""
          }
          Text {
            textFormat: Text.PlainText
            text: "when you opened the page" + (modelData.at ? " · " + modelData.at.slice(11, 16) : "")
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Turn {
            page: dayPane.page
            width: parent.width
            t: ({ role: "agent", text: modelData.text, at: modelData.at })
            pane: "day"
            flick: dayFlick
            onLinkActivated: function (link) { page.openCitation(link) }
          }
        }
      }
      // …and those said since the day's last turn.
      Column {
        width: dayColumn.width
        spacing: 0
        visible: tailRep.count > 0
        Repeater {
          id: tailRep
          model: page.convoBefore(page.dayTurns.length)
          FoldLine {
            required property var modelData
            page: dayPane.page
            width: dayColumn.width
            rowKey: "g::" + modelData.thread
            flick: dayFlick
            head: page.sayFold(modelData)
            tail: page.sayFoldLast(modelData)
            onAct: page.convoAct(rowKey)
          }
        }
      }

      // A sitting not begun yet (2026-12-01): the last word is more than an
      // hour old, so the pane opens here, clean, the earlier ones above.
      DayRule {
        page: dayPane.page
        pane: dayPane
        width: dayColumn.width
        sittingKey: "pending"
        label: page.sittingPending
      }

      // How long (2026-11-18); the box below has the square that stops it,
      // and a click on the word stops it too.
      Row {
        spacing: page.sp(12)
        visible: page.dayThinking || page.thinkHeld === "day"
      Text {
        id: dayThinking
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        property double since: 0
        property int elapsed: 0
        onVisibleChanged: { since = visible ? Date.now() : 0; elapsed = 0 }
        Timer {
          interval: 1000
          repeat: true
          running: dayThinking.visible
          onTriggered: dayThinking.elapsed = Math.floor((Date.now() - dayThinking.since) / 1000)
        }
        MouseArea {
          id: dayStopArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.stopAgent("day")
          // What a click does, and its key (the second pass: it said nothing).
          Tip { host: dayPane.page; shown: parent.containsMouse; act: "marginBack"; text: page.tip("Stop it: your words back in the box", "marginBack") }
        }
        text: (page.runnerPhase !== "" ? page.runnerPhase : "thinking") + (elapsed >= 2 ? " · " + elapsed + "s" : "")
        color: dayStopArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        // Still, at full strength, with Reduce Motion (Style.reduceMotion).
        SequentialAnimation on opacity {
          running: dayThinking.visible && !Style.reduceMotion
          loops: Animation.Infinite
          onStopped: dayThinking.opacity = 1
          NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
          NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
        }
      }
      }

      Text {
        visible: page.dayTurns.length === 0 && page.dayOpening.length === 0 && !page.dayThinking
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        // No model chosen (the first run's "not now"): said as it is, with
        // the way to one, not as a past day (2026-11-29); said first, in a
        // note's or a paper's chat too, and a door (2026-12-09): a click, or
        // Enter in the box, opens Settings on the model.
        readonly property bool off: page.agentOffNow
        text: off
          ? "The agent is off: no model chosen yet. Settings → The agent → Model chooses one, on your own plan."
          : page.paper.room
          ? "Chat about this paper. Asking shares what you marked and the passages you attach; the paper whole only when the agent needs it. Attach a mark with ^."
          : page.noteRoom && /\.pdf$/i.test(page.roomRel)
          ? "Chat about this paper, the one on its tab. Asking shares the passages you attach; the paper whole only when the agent needs it."
          : page.noteRoom
          ? "Chat about this note. Chatting shares it with the agent, for this chat only; the note itself is never written. Point at a part with @."
          : page.dayCanSend
          ? "The day's chat: your tasks, your courses, what you wrote. Point at a block, a task, a note or a paper with @."
          : "Nothing was said on this day."
        color: off && offArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        font.underline: off && offArea.containsMouse && page.handOn
        MouseArea {
          id: offArea
          anchors.fill: parent
          enabled: parent.off
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.openSettingsAt("model")
          Tip { host: dayPane.page; shown: parent.containsMouse; text: page.tip("Choose a model: Settings, on The agent", "chatSend") }
        }
      }
      // A new day starts blank (2026-11-21, design A of
      // docs/explorations/chat-history/compare-blank.png): room under
      // today's turns so that, kept to its foot, the pane opens at today's
      // rule, the days before above it, out of sight until scrolled to.
      // Once today fills the pane it is no room at all.
      // A new sitting likewise (2026-12-01): the room is measured from its
      // rule, so the pane opens at it, the earlier sittings above.
      Item {
        id: todayRoom
        width: 1
        readonly property real from: dayPane.sittingTop >= 0 ? dayPane.sittingTop
          : historyColumn.visible ? historyColumn.y + todayRule.y : -1
        readonly property real below: from >= 0 ? todayRoom.y - from : 0
        height: from >= 0 ? Math.max(0, dayFlick.height - below) : 0
      }
    }
  }

  // Scrolled up to read when an answer came (2026-12-09): it is not
  // followed down, so a small "↓ latest" over the foot says one came; a
  // click or its key (chatLatest) goes down, and being there puts it away.
  property int turnsSeen: 0
  property bool behind: false
  Connections {
    target: dayPane.page
    function onDayTurnsChanged() {
      var n = dayPane.page.dayTurns.length
      if (n > dayPane.turnsSeen && !dayFlick.atFoot && dayPane.turnsSeen > 0
          && dayPane.page.dayTurns[n - 1].role === "agent") dayPane.behind = true
      dayPane.turnsSeen = n
    }
  }
  Connections {
    target: dayFlick
    function onAtFootChanged() { if (dayFlick.atFoot) dayPane.behind = false }
  }
  Rectangle {
    id: latestPill
    visible: dayPane.behind && dayFlick.visible && !dayFlick.atFoot
    z: 2
    anchors.horizontalCenter: dayFlick.horizontalCenter
    anchors.bottom: dayFlick.bottom
    anchors.bottomMargin: page.sp(6)
    width: latestWords.implicitWidth + page.sp(18)
    height: latestWords.implicitHeight + page.sp(8)
    radius: height / 2
    color: page.sunk
    border.width: 1
    border.color: latestArea.containsMouse && page.handOn ? page.accent : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
    Text {
      id: latestWords
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "↓ latest"
      color: latestArea.containsMouse && page.handOn ? page.accent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
    MouseArea {
      id: latestArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: { dayPane.toFoot(); dayField.forceActiveFocus() }
      Tip { host: dayPane.page; act: "chatLatest"; shown: parent.containsMouse; text: page.tip("Down to the latest answer", "chatLatest") }
    }
  }

  Column {
    id: dayBox
    visible: !dayPane.listing
    anchors.left: parent.left
    anchors.leftMargin: dayPane.contentLeftInset
    // As wide as the answers above it (2026-11-22): what you write lines up
    // with what you read, at the chat's measure.
    width: dayPane.columnWidth
    anchors.bottom: parent.bottom
    anchors.bottomMargin: dayPane.contentBottomInset
    spacing: page.sp(6)

    // `@`: what to point at (MentionList.qml, the same in every box).
    MentionList {
      id: dayMentionList
      page: dayPane.page
      width: dayBox.width
      shown: !!page.dayMention && !page.dayMention.margin
      onPicked: dayField.forceActiveFocus()
    }

    // The marks the next message points at: removable Chips matching dayChips.
    Chips {
      page: dayPane.page
      width: dayBox.width
      refs: page.paper.room ? page.paper.marks.map(function (id) { return { kind: "mark", head: page.paper.head(id) } }) : []
      marked: page.chipMarked === "day" && page.dayChipsShown.length === 0 ? refs.length - 1 : -1
      onDrop: function (i) {
        page.paper.marks = page.paper.marks.filter(function (_, k) { return k !== i })
        dayField.forceActiveFocus()
      }
    }
    // Replies attached to this message, a pill each (design A).
    ReplyPills {
      page: dayPane.page
      width: parent.width
      pane: "day"
    }

    // What the next message is about: its chips. Backspace in the empty
    // box lets go of the last; a click on one lets it go.
    Chips {
      page: dayPane.page
      width: parent.width
      refs: page.dayChipsShown
      marked: page.chipMarked === "day" ? refs.length - 1 : -1
      onDrop: function (i) { page.dropDayChipAt(i); dayField.forceActiveFocus() }
    }

    // While the box is a reply: which one it is.
    Text {
      visible: !!page.dayReplying
      textFormat: Text.PlainText
      text: page.replyLabel("day")
      color: page.accent
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
    // Today's draft, set aside while a past day is read (it showed, greyed,
    // in that day's box) and back on returning to today.
    property string aside: ""
    Connections {
      target: dayPane.page
      function onDayCanSendChanged() {
        if (dayPane.page.noteRoom) return
        if (!dayPane.page.dayCanSend && dayField.text !== "") { dayBox.aside = dayField.text; dayField.text = "" }
        else if (dayPane.page.dayCanSend && dayBox.aside !== "" && dayField.text === "") {
          dayField.text = dayBox.aside
          dayField.cursorPosition = dayField.text.length
          dayBox.aside = ""
        }
      }
    }
    ChatField {
      id: dayField
      page: dayPane.page
      width: parent.width
      height: implicitHeight
      // Read-only rather than disabled on a past day: the pane still takes
      // the keys, so Esc and the panes' keys work in it.
      readOnly: !page.dayCanSend
      busy: page.dayThinking || page.thinkHeld === "day"
      onStop: page.stopAgent("day")
      placeholderText: busy ? page.keyName("marginBack") + " stops"
        : page.dayReplying ? "your reply…"
        : page.dayReplies.length > 0 ? "write, or reply to another passage…"
        // Said before anything is typed, with the way to one (2026-12-09).
        : page.agentOffNow ? "no model chosen yet · " + page.keyName("chatSend") + ": choose one in Settings"
        : page.paper.room ? (page.paper.marks.length > 0 ? "ask about it…" : "ask about this paper…")
        : page.noteRoom ? "chat about this note…"
        : page.dayCanSend ? "chat with the day…"
        : "a past day: today's is where you chat (" + page.keyName("today") + ")"
      replyQuote: page.dayReplying ? page.dayReplying.quote : ""
      replyN: page.replyNumber("day")
      onCancelReply: { page.cancelReply("day"); dayField.forceActiveFocus() }
      onKeyPressed: function (event) { if (page.dayKey(event)) event.accepted = true }
      // The arrow: what Enter does here.
      onSendClicked: {
        if (page.dayReplying) page.attachReply("day")
        else if (page.sendDay(dayField.text)) { dayField.text = ""; dayPane.toFoot() }
        dayField.forceActiveFocus()
      }
      onTextChanged: { page.dayTyped(text); later.call(page.updateDayMention) }
      chipKeys: (page.noteRoom ? page.dayRefs : page.dayChips).map(page.refKey)
      onMentionGone: function (key) { page.dayRefs = page.dayRefs.filter(function (r) { return page.refKey(r) !== key }) }
      onCursorPositionChanged: later.call(page.updateDayMention)
    }

    // Calm 1-line footer matching Longhand's editorial voice (P2 #16). Each
    // key is said until it has been used three times, then left to the
    // keys sheet, which is always named (page.footKeys, docs/hints.md G).
    // A chip at the cursor gets its Backspace while it can be used.
    readonly property bool chipAtHand: (page.dayChipsShown.length > 0 || (page.paper.room && page.paper.marks.length > 0))
      && dayField.cursorPosition === 0 && !dayField.readOnly
    Text {
      id: dayFoot
      width: parent.width
      textFormat: Text.PlainText
      elide: Text.ElideRight
      readonly property var chip: page.chipMarked === "day" ? ["Backspace again lets it go", ""]
        : dayBox.chipAtHand ? ["Backspace " + (dayField.text === "" ? "lets go of the chip" : "marks the chip"), "chipDrop"] : null
      readonly property var flip: dayPane.flipHint === "" ? null : [dayPane.flipHint.replace(/ · $/, ""), "paneFlip"]
      text: page.footKeys(page.dayReplying ? [[page.keyName("chatSend") + " attaches reply", "chatSend"], [page.keyName("marginBack") + " cancels", "marginBack"], [page.keyName("keys") + " keys", "keys"]]
        : page.dayReplies.length > 0 ? [[page.dayReplies.length + (page.dayReplies.length === 1 ? " reply" : " replies"), ""],
            [page.keyName("chatSend") + " sends", "chatSend"], [page.keyName("chatAnswer") + " more", "chatAnswer"], [page.keyName("keys") + " keys", "keys"]]
        // Shorter (2026-12-07, the review): the split's key is on its word in
        // the header ("reading" there, "discussing" here, named one switch
        // twice), the marks' on their chip.
        : page.paper.room ? [chip, [page.keyName("chatSend") + " sends", "chatSend"], page.dayCardTask ? [page.keyName("dayToCard") + " its card", "dayToCard"] : null, ["^ mark", "paperMark"], ["@ attach", "mention"],
            [page.keyName("keys") + " keys", "keys"]]
        : [chip, [page.keyName("chatSend") + " sends", "chatSend"], page.dayCardTask ? [page.keyName("dayToCard") + " its card", "dayToCard"] : null,
            ["@ attach", "mention"], [page.keyName("chatAnswer") + " reply", "chatAnswer"],
            [page.keyName("keys") + " keys", "keys"]])
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
}
