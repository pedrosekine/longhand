import QtQuick
import QtQuick.Controls as QC
import QtQuick.Shapes
import QtQuick.Pdf
import qs.Commons
import "Say.js" as Say
import "Links.js" as Links

// The board (2026-12-01, docs/explorations/dashboard-week): the next seven
// days a column each, at the left a rail of what has no day (Unplanned), and
// after the last day a column of what is past the week ("After Tue 8"). The
// board reads left to right as time: until 2026-12-02 what was past the week
// shared the rail, beside Today, and was taken for the pile to plan. Drawn from the same rows as the week (Next.js `byWeek`,
// order "board"), so a card is a row: the keys, the menu and every act on
// it are the list's (Page.weekKey moves between the columns).
//
// A column is never narrower than `minCol`, where Friday's words could not
// be read in the first study (five columns in 700 px); the days that do not
// fit wait past the edge, and the ones shown follow the keys. While a pane
// stands beside the board the rail gives its room to the days.
Item {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: board
  required property Item page
  required property Item dash
  readonly property var pal: page.palette
  clip: true
  // Sketch C (2026-12-10): the card the keys or the mouse are on, peeked
  // beside the rail.
  property Item peekFrom: null
  function skAnswer(i, act) {
    dash.dashKeysRef.forceActiveFocus()
    dash.pointAt(i)
    if (act === "dashDone") page.tickFocused()
    else if (act === "dashDrop") page.dropFocused()
    else page.openFocused()
  }

  // Drawn from `page.boardRows`: the dashboard's rows, and while a card of
  // the day's chat is shown on the board, the copies of what it would move
  // (Page.boardPreview). A row's `i` is its place in `page.taskRows`, which
  // the keys move along; a copy has none (-1).
  readonly property var groups: {
    var out = [], cur = null, rows = page.boardRows, own = rows === page.taskRows, at = {}
    if (!own) for (var j = 0; j < page.taskRows.length; j++) at[page.rowKey(page.taskRows[j])] = j
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (r.kind === "band") { cur = { band: r, items: [] }; out.push(cur); continue }
      // A heading (From the agent) ends the band above it: what is under
      // it is not that day's, nor past the week (2026-12-02: the agent's
      // own question was drawn in After, the cursor sent off the edge).
      // What the agent asks about no box on the board, or a document to
      // file, waits in the rail under its own heading (2026-12-09: it was
      // left off the board, there only in the week).
      if (r.kind === "head") {
        cur = r.text === "FROM THE AGENT" ? { band: { id: "agent", text: "From the agent" }, items: [] } : null
        if (cur) out.push(cur)
        continue
      }
      if (cur && (r.kind === "task" || r.kind === "deadline" || r.kind === "proposal" || r.kind === "question" || r.kind === "told")) {
        var ghost = r.kind === "task" && !!r.task.ghost
        var k = own ? i : ghost ? -1 : at[page.rowKey(r)]
        // What the agent proposes or asks about a box is a line in the
        // box's card, not a card of its own (2026-12-02: "do today" drawn
        // as if it were a task, under every box). The keys still stop on
        // it, as on the list's row: ↓ from the box, Space, Del.
        var host = cur.items.length > 0 ? cur.items[cur.items.length - 1] : null
        if (r.nested && host && (host.row.kind === "task" || host.row.kind === "deadline")) {
          host.asks = (host.asks || []).concat([{ row: r, i: k === undefined ? -1 : k }])
          continue
        }
        cur.items.push({ row: r, i: k === undefined ? -1 : k })
      }
    }
    return out
  }
  // The days, and "After" the last of them: a column like a day's, so the
  // arrows and the edges reach it as they reach a day past the edge.
  readonly property var days: groups.filter(function (g) { return String(g.band.id).charAt(0) === "d" || g.band.id === "later" })
  readonly property var railAll: groups.filter(function (g) { return g.band.id === "none" || g.band.id === "agent" && g.items.length > 0 })
  readonly property var rail: dash.boardRail ? railAll : []
  readonly property bool emptyBoard: page.taskRows.length === 0 || page.tasksError !== ""

  readonly property int gap: page.sp(10)
  readonly property bool hasRail: rail.length > 0
  readonly property int railW: hasRail ? Math.min(page.sp(220), Math.round(width * 0.25)) : 0
  // Beside a pane, the rail folded to a tab at the board's edge, there to
  // be opened (2026-12-02: the boxes a card of the chat talked about were
  // out of sight, with no way to see them but to close the chat).
  function boxes(items) { return items.filter(function (x) { return x.row.kind === "task" || x.row.kind === "deadline" }) }
  readonly property int railCount: railAll.reduce(function (n, g) { return n + boxes(g.items).length }, 0)
  readonly property int railAsks: railAll.reduce(function (n, g) { return n + (g.band.id === "agent" ? g.items.length : 0) }, 0)
  readonly property int railNamed: railAll.reduce(function (n, g) {
    return n + g.items.filter(function (x) { var l = board.line(x.row); return !!l && !!page.dayCardDays[l.key] }).length
  }, 0)
  // Folded, the rail is its heading alone: the pane icon, UNPLANNED and
  // how many (2026-12-02, the folds study, C′; a sideways tab beside a
  // pane until then).
  readonly property bool hasTab: !hasRail && (railCount > 0 || railAsks > 0)
  readonly property int tabW: Math.ceil(tabHead.implicitWidth)
  // Rail column + 1px divider + the two Row spacings around the divider;
  // or the tab and its spacing.
  readonly property int railSpace: hasRail ? railW + 1 + 2 * gap : hasTab ? tabW + gap : 0
  readonly property int availW: Math.max(0, width - railSpace)
  readonly property int minCol: page.sp(150)
  readonly property int edge: page.sp(28)        // room for "4 →" when days wait past it
  readonly property bool allFit: days.length > 0 && availW >= days.length * minCol + (days.length - 1) * gap
  readonly property int nCols: days.length === 0 ? 1
    : allFit ? days.length
    : Math.max(1, Math.min(days.length - 1, Math.floor((availW - 2 * (edge + gap) + gap) / (minCol + gap))))
  readonly property bool hasLeft: first > 0
  readonly property bool hasRight: first + nCols < days.length
  readonly property int edgeSpace: (hasLeft ? edge + gap : 0) + (hasRight ? edge + gap : 0)
  readonly property int colW: Math.max(page.sp(110), Math.floor((availW - edgeSpace - (nCols - 1) * gap) / Math.max(1, nCols)))

  // The first day shown: the day the keys are on stays in view.
  readonly property int focusDay: {
    for (var d = 0; d < days.length; d++)
      for (var k = 0; k < days[d].items.length; k++) {
        var x = days[d].items[k]
        if (x.i >= 0 && x.i === page.taskFocus) return d
        if ((x.asks || []).some(function (a) { return a.i >= 0 && a.i === page.taskFocus })) return d
      }
    return -1
  }
  property int first: 0
  onFocusDayChanged: if (focusDay >= 0) first = Math.max(0, Math.min(focusDay, Math.max(first, focusDay - nCols + 1)))
  // The day a card of the chat would move its box to stays in view too.
  readonly property int ghostDay: {
    var pv = page.boardPreview
    if (!pv || !pv.ghosts[pv.lit]) return -1
    for (var d = 0; d < days.length; d++)
      for (var k = 0; k < days[d].items.length; k++) {
        var r = days[d].items[k].row
        if (r.kind === "task" && r.task.ghost && r.task.key === pv.lit) return d
      }
    return -1
  }
  onGhostDayChanged: if (ghostDay >= 0) first = Math.max(0, Math.min(ghostDay, Math.max(first, ghostDay - nCols + 1)))
  onNColsChanged: first = Math.max(0, Math.min(first, Math.max(0, days.length - nCols)))

  // Find a rendered card by its row index (for Shift+F10 / Menu).
  function cardItem(idx) {
    function walk(item) {
      if (!item) return null
      if (item.boardCardIndex !== undefined && item.boardCardIndex === idx && item.visible) return item
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) {
        var got = walk(kids[i])
        if (got) return got
      }
      return null
    }
    return walk(boardRow)
  }

  function revealIn(flick, item) {
    if (!flick || !item || !flick.contentItem) return
    var y = item.mapToItem(flick.contentItem, 0, 0).y
    var pad = page.sp(10)
    var limit = Math.max(0, flick.contentHeight - flick.height)
    if (y - pad < flick.contentY) flick.contentY = Math.max(0, y - pad)
    else if (y + item.height + pad > flick.contentY + flick.height)
      flick.contentY = Math.min(limit, y + item.height + pad - flick.height)
  }

  function title(row) {
    if (row.kind === "proposal" || row.kind === "told") return Say.sayAsk(row.item, !!row.nested)
    if (row.kind === "question") return row.item.question || ""
    return row.kind === "deadline" ? row.deadline.title : Say.taskTitle(row.task)
  }
  function done(row) {
    if (row.kind === "proposal" || row.kind === "question" || row.kind === "told") return false
    return page.rowShut(row)
  }
  function cancelled(row) { return page.rowDropped(row) }
  function line(row) {
    if (row.kind === "task") return row.task
    if (row.kind === "deadline") return page.taskOfAnchor(row.deadline.id)
    return null
  }
  function course(row) {
    var l = line(row)
    return l && l.project ? l.project : row.kind === "deadline" ? (row.deadline.project || "") : ""
  }
  function late(row) { return page.rowLate(row) }

  component Card: Rectangle {
    id: card
    required property var modelData
    property Flickable hostFlick: null
    readonly property var row: modelData.row
    readonly property int index: modelData.i
    readonly property int boardCardIndex: modelData.i
    readonly property string kind: row.kind
    readonly property bool asks: kind === "proposal" || kind === "question" || kind === "told"
    readonly property bool sel: page.taskFocus === index && page.here === "center" && page.stripAt < 0
    // Sketch (2026-12-10, Pedro: the rail's card cut its words short): a
    // document to file said as the thing first, then what is asked.
    readonly property bool fileAsk: asks && !!row.item && row.item.kind === "file"
    readonly property string sk: fileAsk ? page.cardSketch : ""
    readonly property bool onIt: sel || cardArea.containsMouse && page.handOn
    readonly property bool whole: sk === "A" || sk === "B" && onIt
    readonly property string docName: !fileAsk ? "" : String(row.item.name || "").replace(/\.pdf$/i, "").replace(/^\d{4}-\d\d-\d\d /, "")
    readonly property string docFacts: !fileAsk ? "" : ["PDF", row.item.pages > 0 ? row.item.pages + " pages" : "",
      "in " + String(row.item.place || "").split("/")[0]].filter(function (b) { return b !== "" }).join(" · ")
    readonly property bool peekMe: sk === "C" && onIt
    onPeekMeChanged: {
      if (peekMe) board.peekFrom = card
      else if (board.peekFrom === card) board.peekFrom = null
    }
    // The agent's lines about this box, and the one the keys are on.
    readonly property var asksIn: modelData.asks || []
    readonly property bool askSel: page.here === "center" && page.stripAt < 0
      && asksIn.some(function (a) { return a.i >= 0 && a.i === page.taskFocus })
    readonly property var lineOf: board.line(row)
    readonly property string author: page.rowAuthor(row)
    readonly property var chat: page.chatOf(row)
    readonly property string chatState: page.chatState(row)
    readonly property bool chatCan: (kind === "task" || kind === "deadline" || asks) && page.noChatWhy(row) === ""
    readonly property bool isPrivate: !!(lineOf && lineOf.private)
    readonly property string prioText: Say.taskMark(lineOf)
    readonly property string courseText: board.course(row)
    readonly property var pills: asks ? [] : dash.weekPills(row, page.pillsFor(row))
    readonly property int chatCards: chat ? (chat.cards || 0) : 0
    // The task talked about beside the board, while the keys are elsewhere.
    readonly property bool talked: page.talkOpen && !!lineOf && !!lineOf.key
      && (page.talkTask === lineOf.key || page.talkThread === "task:" + lineOf.key || page.talkThread === lineOf.key)
    // A copy: where a card of the day's chat would put this box ("lit", the
    // card the keys or the mouse are on; "on", another of its answer).
    readonly property string ghost: kind === "task" && row.task.ghost ? row.task.ghost : ""
    // The box itself, while its card is the one shown (the card's own row,
    // "◇ do today", stands under it).
    readonly property bool previewed: ghost === "" && !!page.boardPreview
      && (!!lineOf && page.boardPreview.lit === lineOf.key || asks && !!row.item && row.item.id === page.boardPreview.id)
    readonly property bool shut: board.done(row)
    readonly property bool dropped: board.cancelled(row)
    readonly property bool isLate: board.late(row)
    readonly property bool hasMeta: !shut && (asks
      ? (kind === "question" && !!(row.item && row.item.recommended)) || (!!(row.item && row.item.why))
      : (courseText !== "" || pills.length > 0 || chatCards > 0 || ghost !== ""))

    width: parent ? parent.width : 0
    height: cardCol.implicitHeight + page.sp(12)
    radius: Style.cornerRadius
    opacity: ghost === "on" ? 0.45 : 1
    color: ghost === "lit" ? Qt.tint(page.background, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.1))
      : ghost !== "" ? "transparent"
      : sel ? page.selectedFill
      : cardArea.containsMouse && page.handOn || talked || previewed || askSel ? page.hoverFill
      : asks ? Qt.tint(page.background, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.06))
      : "transparent"
    border.width: ghost !== "" ? 0 : 1
    border.color: sel ? "transparent"
      : asks ? Qt.tint(page.background, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.4))
      : Qt.tint(page.background, Qt.rgba(page.faint.r, page.faint.g, page.faint.b, shut ? 0.2 : 0.35))
    // The card's own: the board's outlives a card taken away (Later.qml).
    Later { id: cardLater }
    onSelChanged: {
      page.selected(card, "center", sel)
      if (sel && !dash.mouseLed && hostFlick) {
        var b = board, f = hostFlick, c = card
        cardLater.call(function () { if (b && f && c && typeof b.revealIn === "function") b.revealIn(f, c) })
      }
    }
    // The copy the card shows, and the box it moves, scrolled into view.
    function reveal() {
      if (!hostFlick) return
      var b = board, f = hostFlick, c = card
      cardLater.call(function () { if (b && f && c && typeof b.revealIn === "function") b.revealIn(f, c) })
    }
    onGhostChanged: if (ghost === "lit") reveal()
    onAskSelChanged: if (askSel && !dash.mouseLed) reveal()
    onPreviewedChanged: if (previewed) reveal()
    Component.onCompleted: if (ghost === "lit" || previewed) reveal()

    // The copy's edge: dashed, as what is not yet so.
    Shape {
      visible: card.ghost !== ""
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeColor: card.ghost === "lit" ? page.accent : page.dim
        strokeWidth: 1
        strokeStyle: ShapePath.DashLine
        dashPattern: [3, 3]
        fillColor: "transparent"
        PathRectangle { x: 0.5; y: 0.5; width: card.width - 1; height: card.height - 1; radius: card.radius }
      }
    }

    // Left accent/chat bar: focused card, open task space, unread reply, or
    // existing conversation; the box a card of the chat is about.
    Rectangle {
      visible: card.ghost === "" && (card.sel || card.talked || card.previewed || card.chatState !== "")
      width: page.sp(2)
      height: parent.height - page.sp(2)
      y: page.sp(1)
      radius: 1
      color: card.sel || card.previewed || card.chatState === "unread" || card.chatState === "thinking" ? page.accent : page.dim
    }

    MouseArea {
      id: cardArea
      anchors.fill: parent
      enabled: card.ghost === ""
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onPressed: function (mouse) { if (mouse.button === Qt.RightButton) page.dashMenu(card.index, card, mouse.x, mouse.y) }
      onClicked: function (mouse) {
        if (mouse.button !== Qt.LeftButton) return
        dash.dashKeysRef.forceActiveFocus()
        dash.pointAt(card.index)
        page.openFocused()
      }
      Tip {
        host: page
        shown: parent.containsMouse && card.sk === ""
        text: card.kind === "task"
          ? page.tips((card.chatCan ? [["Open task", "dashOpen"], ["Go to its line", "dashLine"]] : [["Go to its line", "dashOpen"]])
                      .concat([["Done", "dashDone"], ["Reschedule", "dashWhen"], ["—"], ["Every key here", "keysHere"]]))
          : card.kind === "deadline"
          ? page.tips((card.row.deadline && card.row.deadline.link === "" ? [["Write it into today's note", "dashOpen"]]
                       : card.chatCan ? [["Open task", "dashOpen"], ["Go to its line", "dashLine"]]
                       : [["Go to its line", "dashOpen"]])
                      .concat([["Done", "dashDone"]])
                      .concat(card.lineOf ? [["The day to work on it", "dashWhen"]] : [])
                      .concat([["—"], ["Every key here", "keysHere"]]))
          : card.kind === "told" ? page.tips([["Keep it", "dashDone"], ["Undo it", "dashDrop"], ["Chat about it", "dashOpen"]])
          : card.kind === "question" ? page.tips([["Accept the recommended answer", "dashDone"], ["Chat about it", "dashOpen"], ["Decline", "dashDrop"]])
          : page.tips([["Accept", "dashDone"], ["Decline", "dashDrop"], ["Chat about it", "dashOpen"]])
      }
    }

    Column {
      id: cardCol
      x: page.sp(8)
      y: page.sp(6)
      width: parent.width - page.sp(16)
      spacing: page.sp(4)
      Row {
        id: cardHead
        width: parent.width
        spacing: page.sp(6)
        // The box, matching the week view and the note: open, ticked with ✓,
        // cancelled with –, diamond for agent, seal for made together.
        Rectangle {
          id: cardBox
          readonly property int size: Math.max(page.sp(10), Math.round(page.fs(Style.font.bodySmall) * 0.82))
          readonly property color shutFill: card.dropped ? page.dim : pal.green
          readonly property color edgeColor: boxArea.containsMouse && page.handOn ? page.accent : card.isLate ? page.urgent : page.dim
          width: size
          height: size
          y: Math.max(1, Math.round((page.fs(Style.font.bodySmall) * 1.25 - size) / 2))
          radius: Math.max(2, Math.round(Style.cornerRadius / 2))
          color: card.shut && card.author === "" ? shutFill : "transparent"
          border.width: card.shut || card.author !== "" ? 0 : 1
          border.color: edgeColor
          Rectangle {
            visible: card.author === "agent"
            anchors.centerIn: parent
            width: Math.round(cardBox.size * 0.74)
            height: width
            rotation: 45
            radius: Math.max(1, Math.round(Style.cornerRadius / 2))
            color: card.shut ? cardBox.shutFill : "transparent"
            border.width: card.shut ? 0 : 1
            border.color: cardBox.edgeColor
          }
          LogoMark {
            visible: card.author === "together"
            anchors.centerIn: parent
            width: Math.round(cardBox.size * 1.12)
            height: width
            outline: !card.shut
            strokePx: 1
            color: card.shut ? cardBox.shutFill : cardBox.edgeColor
          }
          Text {
            visible: card.shut
            anchors.centerIn: parent
            renderType: Text.QtRendering
            textFormat: Text.PlainText
            text: card.dropped ? "–" : "✓"
            color: page.background
            font.family: page.fontFamily
            font.styleName: "Bold"
            font.pixelSize: Math.round(cardBox.size * (card.author === "" ? 0.85 : 0.62))
          }
          MouseArea {
            id: boxArea
            anchors.fill: parent
            anchors.margins: -page.sp(4)
            enabled: card.ghost === ""
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { dash.dashKeysRef.forceActiveFocus(); dash.pointAt(card.index); page.tickFocused() }
            Tip { host: page; shown: parent.containsMouse; text: page.tip(card.asks ? "Accept" : "Done (again: not done)", "dashDone") }
          }
        }
        // Priority mark (▲ / ▽) beside the box, as in the week view.
        Text {
          id: cardPrio
          visible: !card.shut && card.prioText !== ""
          y: Math.max(0, Math.round((page.fs(Style.font.bodySmall) * 1.25 - implicitHeight) / 2))
          textFormat: Text.PlainText
          text: card.prioText
          color: card.lineOf && card.lineOf.priority >= 1 ? page.accent : page.faint
          font.family: page.fontFamily
          font.pixelSize: page.fs(Style.font.caption)
        }
        // Private lock, matching the week view.
        LockMark {
          id: cardLock
          visible: card.isPrivate
          y: Math.max(1, Math.round((page.fs(Style.font.bodySmall) * 1.25 - height) / 2))
          width: page.sp(8)
          color: page.magenta
        }
        Text {
          // No floor: in a narrow column (79px beside the chat on a 701px
          // window) a floor ran the title under the scroll bar (2026-12-03).
          width: Math.max(0, parent.width - cardBox.width - cardHead.spacing
                          - (cardPrio.visible ? cardPrio.implicitWidth + cardHead.spacing : 0)
                          - (cardLock.visible ? cardLock.width + cardHead.spacing : 0))
          text: card.sk !== "" ? card.docName : board.title(card.row)
          textFormat: Text.PlainText
          wrapMode: Text.Wrap   // a word longer than a narrow column breaks, not under the bar
          maximumLineCount: card.sk === "" ? 3 : card.whole ? 12 : 2
          elide: Text.ElideRight
          font.strikeout: card.shut
          color: card.shut ? page.faint : card.isLate ? page.urgent : page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
      }
      // Its course, pills, or agent reason — wrapped cleanly in a Flow, and
      // omitted altogether when empty so cards stay tight.
      Flow {
        x: cardBox.width + cardHead.spacing
        width: Math.max(0, parent.width - x)
        spacing: page.sp(6)
        visible: card.hasMeta || card.sk !== ""
        Text {
          visible: !card.asks && card.courseText !== ""
          text: card.courseText
          textFormat: Text.PlainText
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        Repeater {
          model: card.pills
          Text {
            required property var modelData
            text: modelData.text
            textFormat: Text.PlainText
            color: modelData.tone === "late" ? page.urgent : modelData.tone === "due" ? page.accent : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
        }
        Text {
          visible: card.ghost !== ""
          text: "◇ if accepted"
          textFormat: Text.PlainText
          color: page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        Text {
          visible: !card.asks && card.chatCards > 0
          text: "◇ " + card.chatCards + (card.chatCards === 1 ? " proposal" : " proposals")
          textFormat: Text.PlainText
          color: page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        // Sketch: what is asked, in the accent; then what it is and why.
        Text {
          visible: card.sk !== ""
          width: parent.width
          wrapMode: Text.Wrap
          maximumLineCount: card.whole ? 4 : 1
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: "◇ file it in " + (card.fileAsk ? (card.row.item.title || card.row.item.project) : "") + "?"
          color: page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        Text {
          visible: card.whole
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: card.docFacts + (card.fileAsk && card.row.item.why ? " · " + card.row.item.why : "")
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        // Its answers, under it while the keys or the mouse are on it.
        Item { visible: card.whole && card.onIt; width: parent.width; height: page.sp(2) }
        Repeater {
          model: card.whole && card.onIt ? [{ act: "dashDone", say: "file it" }, { act: "dashDrop", say: "decline" }, { act: "dashOpen", say: "read it" }] : []
          Row {
            id: skWord
            required property var modelData
            spacing: page.sp(4)
            KeyCaps {
              visible: card.sel
              page: board.page
              size: Math.round(page.fs(Style.font.caption) * 0.92)
              key: page.keyName(skWord.modelData.act)
              anchors.verticalCenter: parent.verticalCenter
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: skWord.modelData.say
              color: skWordArea.containsMouse ? page.accent : skWord.modelData.act === "dashDone" ? page.foreground : page.dim
              MouseArea {
                id: skWordArea
                anchors.fill: parent
                anchors.margins: -page.sp(3)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: board.skAnswer(card.index, skWord.modelData.act)
              }
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
          }
        }
        Text {
          visible: card.asks && card.sk === ""
          width: parent.width
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: card.kind === "question" ? ("recommended: " + (card.row.item.recommended || ""))
            : (card.row.item && card.row.item.why ? card.row.item.why : "")
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
      // What the agent proposes or asks about it: a line each, in the
      // accent, its why and its two answers when the keys or the mouse are
      // on it (the same acts as the list's row: Space, Del).
      Repeater {
        model: card.asksIn
        Rectangle {
          id: ask
          required property var modelData
          readonly property var item: modelData.row.item || {}
          readonly property int boardCardIndex: modelData.i      // the menu's anchor (cardItem)
          readonly property string askKind: modelData.row.kind
          readonly property bool on: page.taskFocus === modelData.i && modelData.i >= 0 && page.here === "center" && page.stripAt < 0
          readonly property bool lit: !!page.boardPreview && item.id === page.boardPreview.id
          readonly property bool open: on || lit || askArea.containsMouse && page.handOn
          x: cardBox.width + cardHead.spacing - page.sp(5)
          width: cardCol.width - x
          height: askCol.implicitHeight + page.sp(6)
          radius: Style.cornerRadius
          color: on ? page.selectedFill
            : open ? page.hoverFill
            : Qt.tint(page.background, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.07))
          MouseArea {
            id: askArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function (mouse) {
              dash.dashKeysRef.forceActiveFocus()
              dash.pointAt(ask.modelData.i)
              if (mouse.button === Qt.RightButton) page.dashMenu(ask.modelData.i, ask, mouse.x, mouse.y)
            }
          }
          Column {
            id: askCol
            x: page.sp(5)
            y: page.sp(3)
            width: parent.width - page.sp(10)
            spacing: page.sp(2)
            Text {
              width: parent.width
              readonly property string askTitle: board.title(ask.modelData.row)
              text: "◇ " + askTitle + (ask.askKind === "proposal" && !/\?$/.test(askTitle) ? "?" : "")
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              maximumLineCount: ask.open ? 4 : 1
              elide: Text.ElideRight
              color: page.accent
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            Text {
              visible: ask.open && text !== ""
              width: parent.width
              text: ask.askKind === "question" ? "recommended: " + (ask.item.recommended || "") : (ask.item.why || "")
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              maximumLineCount: 3
              elide: Text.ElideRight
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            // A Flow: in a narrow card, with its keys, the two ran out of
            // the card and under the scroll bar (2026-12-02).
            Flow {
              visible: ask.open
              width: parent.width
              spacing: page.sp(10)
              Repeater {
                model: [{ say: ask.askKind === "told" ? "keep" : "accept", act: "dashDone", yes: true },
                        { say: ask.askKind === "told" ? "undo" : "decline", act: "dashDrop", yes: false }]
                Text {
                  id: askWord
                  required property var modelData
                  text: modelData.say + (ask.on ? "  " + page.keyName(modelData.act) : "")
                  textFormat: Text.PlainText
                  color: wordArea.containsMouse && page.handOn ? page.accent : modelData.yes ? page.foreground : page.dim
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.caption)
                  MouseArea {
                    id: wordArea
                    anchors.fill: parent
                    anchors.margins: -page.sp(3)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      dash.dashKeysRef.forceActiveFocus()
                      dash.pointAt(ask.modelData.i)
                      if (askWord.modelData.yes) page.tickFocused()
                      else page.dropFocused()
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  // Empty or error state: same honest message as the week view.
  Text {
    visible: board.emptyBoard
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: page.tasksError !== "" ? "the list could not be read: " + page.tasksError + (page.taskRows.length > 0 ? "  ·  shown as last read" : "")
      : !page.tasksRead ? "reading the notes…"
      : page.dashNarrowed ? "nothing matches  ·  " + page.keyName("dashAll") + " shows all" : "nothing open"
    color: page.tasksError !== "" ? page.urgent : page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
  }

  Row {
    id: boardRow
    visible: !board.emptyBoard
    anchors.fill: parent
    spacing: board.gap

    // The rail folded: its heading alone, at the top of the board — the
    // pane icon, how much has no day (and how much of it a card of the
    // chat is about). A click opens it.
    Item {
      id: railTab
      visible: board.hasTab
      width: board.tabW
      height: parent.height
      Row {
        id: tabHead
        spacing: page.sp(6)
        topPadding: page.sp(2)
        PaneIcon {
          page: board.page
          side: "left"
          open: false
          size: page.fs(Style.font.caption)
          anchors.verticalCenter: tabWords.verticalCenter
          act: "dashRail"
          tip: page.tip((board.railCount > 0 || board.railAsks === 0 ? "Unplanned" + (board.railNamed > 0 ? ", " + board.railNamed + " of it in today's chat" : "") : "")
                        + (board.railAsks > 0 ? (board.railCount > 0 ? " and what" : "What") + " the agent asks about no day" : "") + ": show it", "dashRail")
          onClicked: { dash.dashKeysRef.forceActiveFocus(); page.toggleRail() }
        }
        Text {
          id: tabWords
          textFormat: Text.StyledText
          text: (board.railCount > 0 || board.railAsks === 0 ? "UNPLANNED  <font color=\"" + page.faint + "\">" + board.railCount + "</font>" : "")
            + (board.railNamed > 0 ? "  <font color=\"" + page.accent + "\">◇ " + board.railNamed + "</font>" : "")
            + (board.railAsks > 0 ? (board.railCount > 0 ? "   " : "") + "FROM THE AGENT  <font color=\"" + page.faint + "\">" + board.railAsks + "</font>" : "")
          color: tabArea.containsMouse && page.handOn ? page.accent : page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
          font.letterSpacing: 0.8
          MouseArea {
            id: tabArea
            anchors.fill: parent
            anchors.margins: -page.sp(4)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { dash.dashKeysRef.forceActiveFocus(); page.toggleRail() }
          }
        }
      }
    }

    // The rail: what has no day, scrolled within.
    Flickable {
      id: railFlick
      visible: board.hasRail
      width: board.railW
      height: parent.height
      clip: true
      contentWidth: width
      contentHeight: railCol.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      acceptedButtons: Qt.NoButton
      QC.ScrollBar.vertical: ScrollMark { id: railBar; page: board.page }
      TouchScroll { flickable: railFlick }
      Column {
        id: railCol
        width: parent.width - railBar.lane   // the bar's room, when it is drawn
        spacing: page.sp(10)
        bottomPadding: page.sp(8)
        // A column a group, kept across saves (only its cards are drawn
        // again), so it keeps where it was scrolled.
        Repeater {
          model: board.rail.length
          Column {
            required property int index
            readonly property var modelData: board.rail[index] || { band: { text: "" }, items: [] }
            width: parent.width
            spacing: page.sp(5)
            Row {
              id: railHead
              spacing: page.sp(6)
              topPadding: page.sp(2)
              // Its door: the pane icon, filled while open; a click folds it.
              PaneIcon {
                id: railDoor
                visible: index === 0   // one door for the rail, on its first heading
                page: board.page
                side: "left"
                open: true
                size: page.fs(Style.font.caption)
                anchors.verticalCenter: railWords.verticalCenter
                act: "dashRail"
                tip: page.tip("Fold the rail: its room to the days", "dashRail")
                onClicked: { dash.dashKeysRef.forceActiveFocus(); page.toggleRail() }
              }
              Text {
                id: railWords
                // Shortened in a narrow rail, its count kept (2026-12-03: on
                // the Mac's wider font both ran under the rail's scroll bar).
                width: Math.min(implicitWidth, Math.max(0, railHead.parent.width - (railDoor.visible ? railDoor.width : 0) - railCount.implicitWidth - 2 * railHead.spacing))
                elide: Text.ElideRight
                text: modelData.band.text.toUpperCase()
                textFormat: Text.PlainText
                color: page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
                font.letterSpacing: 0.8
              }
              Text {
                id: railCount
                text: String(modelData.band.id === "agent" ? modelData.items.length : board.boxes(modelData.items).length)
                textFormat: Text.PlainText
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
            }
            Repeater { model: modelData.items; Card { hostFlick: railFlick } }
          }
        }
      }
    }

    Rectangle {
      visible: board.hasRail
      width: 1
      height: parent.height
      color: page.faint
      opacity: 0.3
    }

    // Earlier days button, clickable when days sit off the left edge.
    Rectangle {
      visible: board.hasLeft
      width: board.edge
      height: page.sp(42)
      radius: Style.cornerRadius
      color: leftEdgeArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
      Text {
        anchors.centerIn: parent
        text: board.first + "\n←"
        horizontalAlignment: Text.AlignHCenter
        color: leftEdgeArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      MouseArea {
        id: leftEdgeArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { dash.dashKeysRef.forceActiveFocus(); board.first = Math.max(0, board.first - 1) }
        Tip { host: page; shown: parent.containsMouse; text: page.tip(board.first === 1 ? "1 earlier day" : board.first + " earlier days", "dashFold") }
      }
    }

    // A column a day shown, kept across saves: only its cards are drawn
    // again. (Made anew at every change until 2026-12-02, each column's
    // scroll bar drew a line down it for a moment, and lost its place.)
    Repeater {
      model: Math.min(board.nCols, Math.max(0, board.days.length - board.first))
      Item {
        id: dayCol
        required property int index
        readonly property var modelData: board.days[board.first + index] || { band: { ms: 0, today: false }, items: [] }
        readonly property bool after: modelData.band.id === "later"
        readonly property int open: modelData.items.filter(function (x) { return (x.row.kind === "task" && !x.row.task.ghost || x.row.kind === "deadline") && !board.done(x.row) }).length
        width: board.colW
        height: parent.height

        Item {
          id: dayHead
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: dayName.implicitHeight + page.sp(10)
          Text {
            id: dayName
            anchors.left: parent.left
            anchors.right: loadPips.left
            anchors.rightMargin: page.sp(6)
            elide: Text.ElideRight
            text: dayCol.after ? dayCol.modelData.band.text
              : Qt.formatDate(new Date(dayCol.modelData.band.ms), "ddd d") + (dayCol.modelData.band.today ? "  today" : "")
            textFormat: Text.PlainText
            color: dayCol.modelData.band.today ? page.accent : dayCol.after ? page.dim
              : dayCol.modelData.items.length === 0 ? page.faint : page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.body)
          }
          // How full the day is: a mark for each box still open, five at most,
          // with "+N" past five so heavy days stay honest.
          // Past the week, how many instead: a load is a day's.
          Text {
            visible: dayCol.after
            anchors.right: parent.right
            anchors.verticalCenter: dayName.verticalCenter
            text: String(board.boxes(dayCol.modelData.items).length)
            textFormat: Text.PlainText
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Row {
            id: loadPips
            visible: !dayCol.after
            anchors.right: parent.right
            anchors.verticalCenter: dayName.verticalCenter
            spacing: page.sp(2)
            Repeater {
              model: 5
              Rectangle {
                required property int index
                width: page.sp(5)
                height: page.sp(8)
                radius: 1
                color: index < dayCol.open ? (dayCol.open >= 4 ? pal.yellow || page.accent : page.accent)
                  : Qt.tint(page.background, Qt.rgba(page.faint.r, page.faint.g, page.faint.b, 0.3))
              }
            }
            Text {
              visible: dayCol.open > 5
              leftPadding: page.sp(2)
              text: "+" + (dayCol.open - 5)
              textFormat: Text.PlainText
              color: pal.yellow || page.accent
              font.family: page.fontFamily
              font.pixelSize: page.fs(Style.font.caption)
            }
            HoverHandler { id: pipsHover }
            Tip { host: page; shown: pipsHover.hovered; text: dayCol.open === 0 ? "Free" : dayCol.open === 1 ? "1 open" : dayCol.open + " open" }
          }
          Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: dayCol.modelData.band.today ? page.accent : page.faint
            opacity: dayCol.modelData.band.today ? 0.8 : 0.35
          }
        }

        Flickable {
          id: dayFlick
          anchors.top: dayHead.bottom
          anchors.topMargin: page.sp(6)
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          clip: true
          contentWidth: width
          contentHeight: dayCards.implicitHeight
          boundsBehavior: Flickable.StopAtBounds
          acceptedButtons: Qt.NoButton
          QC.ScrollBar.vertical: ScrollMark { id: dayBar; page: board.page }
          TouchScroll { flickable: dayFlick }
          Column {
            id: dayCards
            width: parent.width - dayBar.lane   // the bar's room, when it is drawn
            spacing: page.sp(5)
            bottomPadding: page.sp(8)
            Repeater { model: dayCol.modelData.items; Card { hostFlick: dayFlick } }
            Text {
              visible: dayCol.modelData.items.length === 0
              topPadding: page.sp(2)
              text: "free"
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
          }
        }
      }
    }

    // Later days button, clickable when days sit off the right edge.
    Rectangle {
      visible: board.hasRight
      width: board.edge
      height: page.sp(42)
      radius: Style.cornerRadius
      color: rightEdgeArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
      Text {
        anchors.centerIn: parent
        readonly property int more: board.days.length - board.first - board.nCols
        text: more + "\n→"
        horizontalAlignment: Text.AlignHCenter
        color: rightEdgeArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      MouseArea {
        id: rightEdgeArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { dash.dashKeysRef.forceActiveFocus(); board.first = Math.min(board.days.length - board.nCols, board.first + 1) }
        Tip {
          host: page
          shown: parent.containsMouse
          readonly property int more: board.days.length - board.first - board.nCols
          // The last column is "After", not a day, when there is one.
          readonly property var last: board.days[board.days.length - 1]
          readonly property bool after: !!last && last.band.id === "later"
          readonly property int moreDays: more - (after ? 1 : 0)
          text: page.tip((moreDays === 0 ? "" : moreDays === 1 ? "1 more day" : moreDays + " more days")
                         + (after ? (moreDays > 0 ? ", then a" : "A") + last.band.text.slice(1) : ""), "dashUnfold")
        }
      }
    }
  }

  // Sketch C: the document peeked beside its card, as the note's peek
  // (PeekCard.qml) says a paper: what it is, its first page, what the
  // answer does, its keys at its foot.
  Rectangle {
    id: skPeek
    readonly property var it: board.peekFrom ? board.peekFrom.row.item : null
    readonly property int small: page.fs(Style.font.caption)
    property point at: Qt.point(0, 0)
    function place() {
      if (!board.peekFrom) return
      var p = board.peekFrom.mapToItem(board, board.peekFrom.width, 0)
      at = Qt.point(p.x + page.sp(10), Math.max(0, Math.min(p.y - page.sp(4), board.height - height - page.sp(8))))
    }
    Connections { target: board; function onPeekFromChanged() { skPeek.place() } }
    onHeightChanged: place()
    visible: !!it
    x: at.x
    y: at.y
    z: 6
    width: page.sp(470)
    height: skCol.implicitHeight + page.sp(22)
    radius: Style.cornerRadius
    color: page.background
    border.width: 1
    border.color: page.border
    Column {
      id: skCol
      x: page.sp(16)
      y: page.sp(12)
      width: skPeek.width - page.sp(32)
      spacing: page.sp(8)
      Row {
        width: parent.width
        spacing: page.sp(10)
        Text {
          id: skKind
          anchors.baseline: skName.baseline
          text: "PDF"
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.letterSpacing: page.sp(0.6)
          font.pixelSize: Math.round(skPeek.small * 0.85)
        }
        Text {
          id: skName
          width: parent.width - skKind.width - parent.spacing
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: board.peekFrom ? board.peekFrom.docName : ""
          color: page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.weight: Font.DemiBold
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
      }
      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: !skPeek.it ? "" : [skPeek.it.pages > 0 ? skPeek.it.pages + " pages" : "", skPeek.it.made || "",
                                  "in " + String(skPeek.it.place || "").replace(/\/[^/]*$/, "")].filter(function (b) { return b }).join(" · ")
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: skPeek.small
      }
      Row {
        width: parent.width
        spacing: page.sp(14)
        Rectangle {
          id: skThumb
          property real ratio: 1.3
          width: ratio < 1 ? page.sp(150) : page.sp(92)
          height: Math.round(width * ratio)
          radius: 2
          color: "white"
          border.width: 1
          border.color: page.border
          Loader {
            anchors.fill: parent
            anchors.margins: 1
            active: !!skPeek.it
            sourceComponent: Component {
              Item {
                PdfDocument {
                  id: skDoc
                  source: Links.fileUrl(skPeek.it.src)
                  onStatusChanged: if (status === PdfDocument.Ready) { var z = pagePointSize(0); if (z.width > 0) skThumb.ratio = z.height / z.width }
                }
                PdfPageImage {
                  anchors.fill: parent
                  document: skDoc
                  currentFrame: 0
                  asynchronous: true
                  fillMode: Image.PreserveAspectFit
                  sourceSize.width: Math.round(width * 2)
                }
              }
            }
          }
        }
        Column {
          width: parent.width - skThumb.width - parent.spacing
          spacing: page.sp(6)
          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: !skPeek.it ? "" : "◇ File it in " + (skPeek.it.title || skPeek.it.project) + "?"
            color: page.accent
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: !skPeek.it ? "" : "Moves it out of " + String(skPeek.it.place || "").replace(/\/[^/]*$/, "")
              + " into the course's documents, as “" + String(skPeek.it.name || "") + "”."
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: skPeek.small
          }
          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: !skPeek.it ? "" : "Why: " + (skPeek.it.why || "")
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: skPeek.small
          }
        }
      }
      Flow {
        width: parent.width
        spacing: page.sp(16)
        Repeater {
          model: [{ act: "dashDone", say: "file it" }, { act: "dashDrop", say: "decline" }, { act: "dashOpen", say: "read it" }]
          Row {
            id: skHint
            required property var modelData
            spacing: page.sp(6)
            KeyCaps {
              page: board.page
              size: Math.round(skPeek.small * 0.92)
              key: page.keyName(skHint.modelData.act)
              anchors.verticalCenter: parent.verticalCenter
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: skHint.modelData.say
              color: skHintArea.containsMouse ? page.accent : page.dim
              MouseArea {
                id: skHintArea
                anchors.fill: parent
                anchors.margins: -page.sp(3)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (board.peekFrom) board.skAnswer(board.peekFrom.index, skHint.modelData.act)
              }
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: skPeek.small
            }
          }
        }
      }
    }
  }
}
