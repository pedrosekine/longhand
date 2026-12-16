import QtQuick
import QtQuick.Controls as QC
import QtQuick.Shapes
import QtQuick.Pdf
import qs.Commons
import "Say.js" as Say
import "Links.js" as Links
import "Next.js" as Next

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
  // The card or line whose peek is shown (page.askPeek), if any.
  property Item peekFrom: null
  readonly property Item askPeekRef: askPeekCard
  function esc(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
  // An answer from the peek: as the keys give it on the row (Space, Del,
  // Enter).
  function peekAnswer(i, act) {
    dash.dashKeysRef.forceActiveFocus()
    dash.pointAt(i)
    if (act === "dashDone") page.tickFocused()
    else if (act === "dashDrop") page.dropFocused()
    else page.activateTask()
  }
  required property Item dash
  readonly property var pal: page.palette
  clip: true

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

  // ------------------------------------------ carrying a card (2026-12-10)
  // A card dragged to another day, or up and down its own (Pedro's pick A:
  // it stays where it is put). What a move writes is the page's
  // (Page.moveCard: the line's ⏳ and nothing else); the board draws the
  // carrying: the card lifts with a small tilt and takes the width of the
  // column it is over, a room opens where it would land and the cards
  // around it make way, the column's head says what a drop does there,
  // and it glides into place and lights once. Shift and the arrows carry
  // it the same way (Page.carryKey), flying from where it was.
  property var drag: null          // { row, cardKey, i, from, fromPos, over, at, v }: the pointer holds it
  property var lift: null          // { cardKey }: the lifted card drawn over the board, held or flying
  property var liftRow: null       // the row the lifted card draws (kept past it, for the copy's bindings)
  property string hiding: ""       // the card drawn as lifted: its own place is empty meanwhile
  property real liftH: 0           // the card's height where it was
  property real grabX: 0           // where in the card it was taken
  property real grabY: 0
  property real dragX: 0           // the pointer, in the board
  property real dragY: 0
  property int edgeDir: 0         // over the days past an edge: -1 / 1
  property bool justDragged: false
  readonly property int cardGap: page.sp(5)
  readonly property alias dayRepRef: dayRep        // for the tests
  readonly property alias railFlickRef: railFlick
  readonly property real gapH: lifted.height + cardGap
  // Where the room is: where the card would land, else where it was.
  readonly property bool slotHome: !drag || drag.at < 0 || drag.over === "" || drag.over === "tab" || drag.over === "later"
  readonly property string slotCol: !drag ? "" : slotHome ? drag.from : drag.over
  readonly property int slotAt: !drag ? -1 : slotHome ? drag.fromPos : drag.at

  function cardsOf(colId) {
    var out = []
    function walk(item) {
      if (!item) return
      if (item.cardKey !== undefined && item.colId === colId && item.pos >= 0) { out.push(item); return }
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) walk(kids[i])
    }
    walk(boardRow)
    out.sort(function (a, b) { return a.pos - b.pos })
    return out
  }
  function cardByKey(key) {
    function walk(item) {
      if (!item) return null
      if (item.cardKey === key && item.pos >= 0 && item.visible) return item
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) { var got = walk(kids[i]); if (got) return got }
      return null
    }
    return key === "" ? null : walk(boardRow)
  }
  // A card's place in its column (a model's items reach a delegate as
  // copies: found by the row's place in the list, or a copy's by its key).
  function placeOf(items, m) {
    for (var i = 0; i < items.length; i++)
      if (items[i].i === m.i && (m.i >= 0 || Next.keyOf(items[i].row) === Next.keyOf(m.row))) return i
    return -1
  }
  // A card's place in its column were the carried one not there.
  function qOf(c) { return board.drag && c.colId === board.drag.from && c.pos > board.drag.fromPos ? c.pos - 1 : c.pos }
  // How far a card makes way: down for the room, up where the carried one
  // left (its own place stays empty while the room is elsewhere).
  function shiftOf(c) {
    var d = board.drag
    if (!d || c.cardKey === d.cardKey || c.pos < 0) return 0
    var below = c.colId === d.from && c.pos > d.fromPos
    var home = board.liftH + board.cardGap
    var want = c.colId === board.slotCol && board.qOf(c) >= board.slotAt ? (board.slotHome ? home : board.gapH) : 0
    return want - (below ? home : 0)
  }
  function topIn(c, item) { return c.parent.mapToItem(item, 0, c.y).y }
  // Where in a column the pointer would put it: before the first card whose
  // middle is below the pointer; never among the closed, which stay last.
  function gapAt(colId, y) {
    var d = board.drag, at = 0
    var list = board.cardsOf(colId).filter(function (c) { return c.cardKey !== d.cardKey })
    for (var i = 0; i < list.length; i++) {
      var c = list[i]
      if (c.shut) break
      var top = board.topIn(c, board) - (c.colId === d.from && c.pos > d.fromPos ? board.liftH + board.cardGap : 0)
      if (y < top + c.height / 2) return board.qOf(c)
      at = board.qOf(c) + 1
    }
    return at
  }
  // The room's top in a column's scrolled content.
  function slotY(colId, flick) {
    if (!board.drag || board.slotCol !== colId || !flick) return 0
    var list = board.cardsOf(colId).filter(function (c) { return c.cardKey !== board.drag.cardKey })
    for (var i = 0; i < list.length; i++)
      if (board.qOf(list[i]) === board.slotAt) return board.topIn(list[i], flick.contentItem) + board.shiftOf(list[i]) - (board.slotHome ? board.liftH + board.cardGap : board.gapH)
    var last = list[list.length - 1]
    return last ? board.topIn(last, flick.contentItem) + board.shiftOf(last) + last.height + board.cardGap : 0
  }
  // The column under the pointer: the rail (or its folded heading), a day,
  // After, or the edge where more days wait.
  function hitCol(x) {
    var half = board.gap / 2
    if (railTab.visible && x < railTab.x + railTab.width + half) return { id: "tab" }
    if (railFlick.visible && x < railFlick.x + railFlick.width + half) return { id: "none" }
    if (leftEdge.visible && x < leftEdge.x + leftEdge.width + half) return { id: "", edge: -1 }
    if (rightEdge.visible && x >= rightEdge.x - half) return { id: "", edge: 1 }
    for (var i = 0; i < dayRep.count; i++) {
      var it = dayRep.itemAt(i)
      if (it && x >= it.x - half && x < it.x + it.width + half) return { id: it.colId, flick: it.flick }
    }
    return { id: "" }
  }
  // The pointer took a card past the threshold.
  function liftCard(c, gx, gy) {
    landing.stop()   // a carry by the keys still landing: this one wins
    flight.stop()
    fade.stop()
    lifted.opacity = 1
    var p = c.mapToItem(board, 0, 0)
    board.grabX = gx
    board.grabY = gy
    board.liftH = c.height
    board.liftRow = c.row
    lifted.width = c.width
    board.lift = { cardKey: c.cardKey }
    board.hiding = c.cardKey
    board.drag = { row: c.row, cardKey: c.cardKey, i: c.index, from: c.colId, fromPos: c.pos, over: c.colId, at: c.pos, v: null }
    lifted.x = p.x
    lifted.y = p.y
    page.carrying = ""
    dash.dashKeysRef.forceActiveFocus()
    if (c.index >= 0) dash.pointAt(c.index)
  }
  function dragTo(x, y) {
    var d = board.drag
    if (!d) return
    board.dragX = x
    board.dragY = y
    lifted.x = x - board.grabX * lifted.width / Math.max(1, board.liftW0)
    lifted.y = y - board.grabY
    var hit = board.hitCol(x)
    board.edgeDir = hit.edge || 0
    var over = hit.id, at = -1, v = null
    if (over !== "") {
      v = page.moveTarget(d.row, over === "tab" ? "none" : over)
      if (v.no === undefined && over !== "tab" && over !== "later") at = board.gapAt(over, y)
    }
    var w = over === "none" ? railCol.width : over !== "" && over !== "tab" && hit.flick ? hit.flick.width : -1
    if (w > 0) lifted.width = w
    if (over !== d.over || at !== d.at) board.drag = Object.assign({}, d, { over: over, at: at, v: v })
  }
  property real liftW0: 1
  onLiftChanged: if (board.lift) liftW0 = Math.max(1, lifted.width)
  // Let go: where the room is, the move; anywhere else, back home.
  function drop() {
    var d = board.drag
    if (!d) return
    board.justDragged = true
    later.call(function () { board.justDragged = false })
    var target = d.over === "tab" ? "none" : d.over
    var v = target !== "" ? page.moveTarget(d.row, target) : { no: "" }
    if (target === "" || v.no !== undefined) {
      if (v.no) page.showHint(v.no)
      board.flyHome()
      return
    }
    if (v.ask) { board.flyHome(); page.moveCard(d.row, "later", 0, "drag"); return }
    if (target === d.from && d.at === d.fromPos) { board.flyHome(); return }
    // Its place among the open tasks of the day, as the page counts them.
    var at = 0
    if (d.at >= 0)
      board.cardsOf(target).forEach(function (c) {
        if (c.cardKey !== d.cardKey && !c.shut && (c.kind === "task" || c.kind === "deadline") && board.qOf(c) < d.at) at++
      })
    board.drag = null
    if (!page.moveCard(d.row, target, at, "drag")) { board.flyHome(); return }
    board.landOn(d.cardKey)
  }
  function putBack() { if (board.drag) board.flyHome() }
  function flyHome() {
    var d = board.drag
    board.drag = null
    board.edgeDir = 0
    if (d) board.landOn(d.cardKey)
  }
  // Shift and the arrows (Page.carryKey), or Ctrl+Z: the card lifts where
  // it is before the move, and flies to where it is drawn after it.
  function takeOff(key) {
    if (!board.visible) return
    var c = board.cardByKey(key)
    if (board.lift && board.lift.cardKey === key) { board.landOn(key); return }   // in flight: on from where it is
    if (!c) return
    flight.stop()
    fade.stop()
    lifted.opacity = 1
    var p = c.mapToItem(board, 0, 0)
    board.liftH = c.height
    board.liftRow = c.row
    lifted.width = c.width
    lifted.x = p.x
    lifted.y = p.y
    board.lift = { cardKey: key }
    board.hiding = key
    board.landOn(key)
  }
  // Once the board is drawn again, the lifted card glides to its card.
  function landOn(key) {
    landing.key = key
    landing.restart()
  }
  Timer {
    id: landing
    property string key: ""
    interval: 40
    onTriggered: {
      if (board.drag) return   // taken up by the pointer meanwhile
      var c = board.cardByKey(key)
      flight.stop()
      if (!c || !board.lift) { fade.restart(); return }
      var p = c.mapToItem(board, 0, 0)
      flyX.to = p.x
      flyY.to = p.y
      flyW.to = c.width
      flight.start()
    }
  }
  ParallelAnimation {
    id: flight
    NumberAnimation { id: flyX; target: lifted; property: "x"; duration: 190; easing.type: Easing.OutCubic }
    NumberAnimation { id: flyY; target: lifted; property: "y"; duration: 190; easing.type: Easing.OutCubic }
    NumberAnimation { id: flyW; target: lifted; property: "width"; duration: 190; easing.type: Easing.OutCubic }
    onFinished: board.landed()
  }
  SequentialAnimation {
    id: fade
    NumberAnimation { target: lifted; property: "opacity"; to: 0; duration: 160 }
    ScriptAction { script: { board.landed(); lifted.opacity = 1 } }
  }
  function landed() {
    var key = board.lift ? board.lift.cardKey : ""
    if (board.drag) return   // taken again on its way
    board.lift = null
    board.hiding = ""
    var c = board.cardByKey(key)
    if (c) c.settle()
  }
  // Over the days past an edge, the board turns to them; near a column's
  // top or bottom, the column scrolls.
  Timer {
    interval: 420
    repeat: true
    running: !!board.drag && board.edgeDir !== 0
    onTriggered: {
      board.first = Math.max(0, Math.min(board.days.length - board.nCols, board.first + board.edgeDir))
      board.dragTo(board.dragX, board.dragY)
    }
  }
  Timer {
    interval: 30
    repeat: true
    running: !!board.drag
    onTriggered: {
      var hit = board.hitCol(board.dragX)
      var f = hit.id === "none" ? railFlick : hit.flick
      if (!f) return
      var top = f.mapToItem(board, 0, 0).y, edge = page.sp(28), step = 0
      if (board.dragY < top + edge) step = -page.sp(8)
      else if (board.dragY > top + f.height - edge) step = page.sp(8)
      if (step === 0) return
      var y = Math.max(0, Math.min(f.contentHeight - f.height, f.contentY + step))
      if (y === f.contentY) return
      f.contentY = y
      board.dragTo(board.dragX, board.dragY)
    }
  }

  // The room a carried card would land in: dashed, as what is not yet so;
  // dim where it was, the accent where it is going.
  component Slot: Item {
    id: slot
    required property string colId
    required property Flickable flick
    visible: board.slotCol === colId && board.slotAt >= 0
    z: -1
    height: board.slotHome ? board.liftH : lifted.height
    y: visible ? board.slotY(colId, flick) : 0
    Behavior on y { enabled: slot.visible; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeColor: board.slotHome ? page.faint : page.accent
        strokeWidth: 1
        strokeStyle: ShapePath.DashLine
        dashPattern: [3, 3]
        fillColor: board.slotHome ? "transparent" : Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.05)
        PathRectangle { x: 0.5; y: 0.5; width: Math.max(0, slot.width - 1); height: Math.max(0, slot.height - 1); radius: Style.cornerRadius }
      }
    }
  }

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
    // A document to file says the thing first, by its own name, then the
    // ask in a few words (2026-12-16: "file “2026-12-10 05 ITU HF…” in
    // Human Factors…" read as "a file", its course cut short).
    readonly property bool fileAsk: asks && !!row.item && row.item.kind === "file"
    readonly property string docName: !fileAsk ? "" : String(row.item.name || "").replace(/\.pdf$/i, "").replace(/^\d{4}-\d\d-\d\d /, "")
    // Its peek: asked for (Alt+Enter, a click), never by passing over it.
    readonly property int peekIndex: index
    readonly property bool peekMe: asks && sel && page.askPeek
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
    // Its column and place in it, as the board draws them, and whether the
    // pointer may carry it (a closed one stays where it was closed; a copy
    // of the chat's, and a deadline no line holds yet, are not tasks here).
    property string colId: ""
    property int pos: -1
    readonly property string cardKey: kind === "task" || kind === "deadline" ? Next.keyOf(row) : ""
    readonly property bool canDrag: ghost === "" && !shut && index >= 0 && cardKey !== "" && !page.boardPreview
      && (kind === "task" || !!lineOf)
    readonly property real dragShift: board.drag ? board.shiftOf(card) : 0
    function settle() { settleRing.opacity = 1; settleFade.restart() }
    readonly property bool hasMeta: !shut && (asks
      ? (kind === "question" && !!(row.item && row.item.recommended)) || (!!(row.item && row.item.why))
      : (courseText !== "" || pills.length > 0 || chatCards > 0 || ghost !== ""))

    width: parent ? parent.width : 0
    height: cardCol.implicitHeight + page.sp(12)
    radius: Style.cornerRadius
    opacity: ghost === "on" ? 0.45 : board.hiding !== "" && board.hiding === cardKey && pos >= 0 ? 0 : 1
    // Making way for a card carried past it (shiftOf).
    transform: Translate {
      y: card.dragShift
      Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    }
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

    // Lit once where it lands (Page.moveCard, the board's flight).
    Rectangle {
      id: settleRing
      anchors.fill: parent
      radius: parent.radius
      color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.08)
      border.width: 1
      border.color: page.accent
      opacity: 0
      NumberAnimation { id: settleFade; target: settleRing; property: "opacity"; from: 1; to: 0; duration: 750; easing.type: Easing.InQuad }
    }

    MouseArea {
      id: cardArea
      property real downX: 0
      property real downY: 0
      anchors.fill: parent
      enabled: card.ghost === "" && card.pos >= 0
      hoverEnabled: true
      preventStealing: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: board.drag ? Qt.ClosedHandCursor : Qt.PointingHandCursor
      onPressed: function (mouse) {
        if (mouse.button === Qt.RightButton) { page.dashMenu(card.index, card, mouse.x, mouse.y); return }
        downX = mouse.x
        downY = mouse.y
      }
      // Carried past a few pixels, it lifts and goes with the pointer.
      onPositionChanged: function (mouse) {
        if (!(mouse.buttons & Qt.LeftButton)) return
        if (!board.drag) {
          if (!card.canDrag || Math.abs(mouse.x - downX) + Math.abs(mouse.y - downY) < page.sp(6)) return
          board.liftCard(card, downX, downY)
        }
        var p = cardArea.mapToItem(board, mouse.x, mouse.y)
        board.dragTo(p.x, p.y)
      }
      onReleased: function (mouse) { if (mouse.button === Qt.LeftButton && board.drag && board.drag.cardKey === card.cardKey) board.drop() }
      onCanceled: if (board.drag && board.drag.cardKey === card.cardKey) board.putBack()
      onClicked: function (mouse) {
        if (mouse.button !== Qt.LeftButton || board.justDragged) return
        dash.dashKeysRef.forceActiveFocus()
        dash.pointAt(card.index)
        // What the agent asks: a click shows it whole; its peek opens it.
        if (card.asks) { page.askPeek = true; return }
        page.openFocused()
      }
      Tip {
        host: page
        shown: parent.containsMouse && !board.drag
        text: card.kind === "task"
          ? page.tips((card.chatCan ? [["Open task", "dashOpen"], ["Go to its line", "dashLine"]] : [["Go to its line", "dashOpen"]])
                      .concat([["Done", "dashDone"], ["Reschedule", "dashWhen"], ["Drag it to another day, or carry it", "dashUnfoldAll"], ["—"], ["Every key here", "keysHere"]]))
          : card.kind === "deadline"
          ? page.tips((card.row.deadline && card.row.deadline.link === "" ? [["Write it into today's note", "dashOpen"]]
                       : card.chatCan ? [["Open task", "dashOpen"], ["Go to its line", "dashLine"]]
                       : [["Go to its line", "dashOpen"]])
                      .concat([["Done", "dashDone"]])
                      .concat(card.lineOf ? [["The day to work on it", "dashWhen"], ["Drag it to another day, or carry it", "dashUnfoldAll"]] : [])
                      .concat([["—"], ["Every key here", "keysHere"]]))
          : card.fileAsk ? page.tips([["Click: see it whole", "dashFollow"], ["File it", "dashDone"], ["Decline", "dashDrop"], ["Read it", "dashOpen"]])
          : card.kind === "told" ? page.tips([["Click: see it whole", "dashFollow"], ["Keep it", "dashDone"], ["Undo it", "dashDrop"], ["Chat about it", "dashOpen"]])
          : card.kind === "question" ? page.tips([["Click: see it whole", "dashFollow"], ["Accept the recommended answer", "dashDone"], ["Chat about it", "dashOpen"], ["Decline", "dashDrop"]])
          : page.tips([["Click: see it whole", "dashFollow"], ["Accept", "dashDone"], ["Decline", "dashDrop"], ["Chat about it", "dashOpen"]])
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
            Tip { host: page; shown: parent.containsMouse && !board.drag; text: page.tip(card.asks ? "Accept" : "Done (again: not done)", "dashDone") }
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
          text: card.fileAsk ? card.docName : board.title(card.row)
          textFormat: Text.PlainText
          wrapMode: Text.Wrap   // a word longer than a narrow column breaks, not under the bar
          maximumLineCount: 3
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
        visible: card.hasMeta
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
        Text {
          visible: card.asks
          width: parent.width
          elide: Text.ElideRight
          textFormat: card.fileAsk ? Text.StyledText : Text.PlainText
          // A document: "◇ file it in hf? · PDF · 38 pages", its course as
          // the other cards say it; its whole why is in its peek.
          text: card.fileAsk
            ? "<font color=\"" + page.accent + "\">◇ " + (card.kind === "told" ? "filed in " : "file it in ") + board.esc(card.row.item.project || "")
              + (card.kind === "told" ? "" : "?") + "</font> · PDF" + (card.row.item.pages > 0 ? " · " + card.row.item.pages + (card.row.item.pages === 1 ? " page" : " pages") : "")
            : card.kind === "question" ? ("recommended: " + (card.row.item.recommended || ""))
            : (card.row.item && card.row.item.why ? card.row.item.why : "")
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
      // What the agent proposes or asks about it: a line each, in the
      // accent. Passing over it changes nothing (2026-12-16, Pedro: it
      // opened under the keys and pushed the cards below down); Alt+Enter
      // or a click shows it whole beside it, with its answers. Only a card
      // of the chat about it (`lit`) still opens it in place.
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
          readonly property bool open: lit
          readonly property var row: modelData.row
          readonly property string docName: ""
          readonly property int peekIndex: modelData.i
          readonly property bool peekMe: on && page.askPeek
          onPeekMeChanged: {
            if (peekMe) board.peekFrom = ask
            else if (board.peekFrom === ask) board.peekFrom = null
          }
          x: cardBox.width + cardHead.spacing - page.sp(5)
          width: cardCol.width - x
          height: askCol.implicitHeight + page.sp(6)
          radius: Style.cornerRadius
          color: on ? page.selectedFill
            : open || askArea.containsMouse && page.handOn ? page.hoverFill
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
              else page.askPeek = true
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
          color: tabArea.containsMouse && page.handOn || board.drag && board.drag.over === "tab" ? page.accent : page.dim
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
      readonly property var verdict: board.drag ? page.moveTarget(board.drag.row, "none") : null
      readonly property bool over: !!board.drag && board.drag.over === "none"
      opacity: verdict && verdict.no !== undefined ? 0.45 : 1
      Behavior on opacity { NumberAnimation { duration: 140 } }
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
      Rectangle {
        z: -2
        width: railFlick.width
        height: Math.max(railFlick.height, railCol.implicitHeight)
        radius: Style.cornerRadius
        color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.06)
        opacity: railFlick.over && railFlick.verdict && railFlick.verdict.no === undefined ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
      }
      Slot { colId: "none"; flick: railFlick; width: railCol.width }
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
            id: railGroup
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
            Repeater {
              model: modelData.items
              Card {
                hostFlick: railFlick
                colId: railGroup.modelData.band.id === "none" ? "none" : "agent"
                pos: board.placeOf(railGroup.modelData.items, modelData)
              }
            }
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
      id: leftEdge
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
      id: dayRep
      model: Math.min(board.nCols, Math.max(0, board.days.length - board.first))
      Item {
        id: dayCol
        required property int index
        readonly property var modelData: board.days[board.first + index] || { band: { ms: 0, today: false }, items: [] }
        readonly property bool after: modelData.band.id === "later"
        readonly property string colId: after ? "later" : Qt.formatDate(new Date(modelData.band.ms), "yyyy-MM-dd")
        readonly property alias flick: dayFlick
        readonly property alias dropWordRef: dropWord
        // A card carried: what a drop here would do, said in the head.
        readonly property var verdict: board.drag ? page.moveTarget(board.drag.row, colId) : null
        readonly property bool over: !!board.drag && board.drag.over === colId
        readonly property bool refused: !!verdict && verdict.no !== undefined
        opacity: over && refused ? 0.5 : 1
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Rectangle {
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          radius: Style.cornerRadius
          color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.06)
          opacity: dayCol.over && !dayCol.refused ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 140 } }
        }
        readonly property int open: modelData.items.filter(function (x) { return (x.row.kind === "task" && !x.row.task.ghost || x.row.kind === "deadline") && !board.done(x.row) }).length
        width: board.colW
        height: parent.height

        Item {
          id: dayHead
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: dayName.implicitHeight + page.sp(10)
          // While a card is carried: over this column, what a drop does
          // ("do Fri 11", "on its due day", "which day?"); past a
          // deadline's day, faintly on every column, "after it is due".
          Text {
            id: dropWord
            readonly property var v: dayCol.verdict
            readonly property bool late: !!v && !!v.late
            visible: !!v && (dayCol.over || late || v.word === "on its due day")
            anchors.right: parent.right
            anchors.verticalCenter: dayName.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, parent.width - dayName.implicitWidth - page.sp(10)))
            elide: Text.ElideRight
            text: !v ? "" : v.no !== undefined ? v.no.split(":")[0]
              : dayCol.over ? (late ? "after it is due" : v.word)
              : late ? "after it is due" : "due"
            textFormat: Text.PlainText
            color: !v || v.no !== undefined ? page.dim : late ? (pal.yellow || page.accent) : page.accent
            opacity: dayCol.over || v && v.no !== undefined ? 1 : 0.6
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Text {
            id: dayName
            anchors.left: parent.left
            anchors.right: dropWord.visible ? dropWord.left : loadPips.left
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
            visible: dayCol.after && !dropWord.visible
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
            visible: !dayCol.after && !dropWord.visible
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
            color: dayCol.over && !dayCol.refused ? (dropWord.late ? (pal.yellow || page.accent) : page.accent)
              : dayCol.modelData.band.today ? page.accent : page.faint
            opacity: dayCol.over && !dayCol.refused ? 1 : dayCol.modelData.band.today ? 0.8 : 0.35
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
          Slot { colId: dayCol.colId; flick: dayFlick; width: dayCards.width }
          Column {
            id: dayCards
            width: parent.width - dayBar.lane   // the bar's room, when it is drawn
            spacing: page.sp(5)
            bottomPadding: page.sp(8)
            Repeater {
              model: dayCol.modelData.items
              Card { hostFlick: dayFlick; colId: dayCol.colId; pos: board.placeOf(dayCol.modelData.items, modelData) }
            }
            Text {
              visible: dayCol.modelData.items.length === 0 && board.slotCol !== dayCol.colId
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
      id: rightEdge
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

  // The card carried: drawn over the board, lifted a little (a tilt, a
  // shadow), the width of the column it is over.
  Item {
    id: lifted
    visible: !!board.lift
    z: 100
    height: liftedCard.item ? liftedCard.item.height : board.liftH
    rotation: board.drag ? 1.2 : 0
    scale: board.drag ? 1.03 : 1
    Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: !!board.drag; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Repeater {
      model: [[page.sp(2), 0.22], [page.sp(6), 0.12], [page.sp(12), 0.06]]
      Rectangle {
        required property var modelData
        x: -modelData[0] / 2
        y: modelData[0] / 2
        width: lifted.width + modelData[0]
        height: lifted.height + modelData[0]
        radius: Style.cornerRadius + modelData[0] / 2
        color: Qt.rgba(0, 0, 0, modelData[1])
        opacity: board.drag ? 1 : 0.4
      }
    }
    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: Qt.tint(page.background, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.08))
    }
    Loader {
      id: liftedCard
      width: parent.width
      active: !!board.lift && !!board.liftRow
      enabled: false
      sourceComponent: Card { modelData: ({ row: board.liftRow, i: -2 }) }
    }
    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: "transparent"
      border.width: 1
      border.color: page.accent
    }
  }
  // What the agent asks, whole, beside its card or line (page.askPeek),
  // drawn as the note's peek (PeekCard.qml) says a paper: what it is
  // about; a document's first page, what filing it does and why; a
  // question's recommended answer; its keys at its foot, each a click.
  Rectangle {
    id: askPeekCard
    readonly property var it: board.peekFrom ? board.peekFrom.row.item : null
    readonly property bool isFile: !!it && it.kind === "file"
    readonly property var about: board.peekFrom && board.peekFrom.row.task ? board.peekFrom.row.task : null
    readonly property int small: page.fs(Style.font.caption)
    property point at: Qt.point(0, 0)
    function place() {
      if (!board.peekFrom) return
      var p = board.peekFrom.mapToItem(board, board.peekFrom.width, 0)
      var x = p.x + page.sp(10)
      if (x + width > board.width) x = Math.max(0, p.x - board.peekFrom.width - width - page.sp(10))
      at = Qt.point(x, Math.max(0, Math.min(p.y - page.sp(4), board.height - height - page.sp(8))))
    }
    Connections { target: board; function onPeekFromChanged() { askPeekCard.place() } }
    onHeightChanged: place()
    visible: !!it
    x: at.x
    y: at.y
    z: 6
    width: page.sp(470)
    height: askPeekCol.implicitHeight + page.sp(22)
    radius: Style.cornerRadius
    color: page.background
    border.width: 1
    border.color: page.border
    Column {
      id: askPeekCol
      x: page.sp(16)
      y: page.sp(12)
      width: askPeekCard.width - page.sp(32)
      spacing: page.sp(8)
      Row {
        width: parent.width
        spacing: page.sp(10)
        Text {
          id: askPeekKind
          anchors.baseline: askPeekName.baseline
          text: askPeekCard.isFile ? "PDF" : "FROM THE AGENT"
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.letterSpacing: page.sp(0.6)
          font.pixelSize: Math.round(askPeekCard.small * 0.85)
        }
        Text {
          id: askPeekName
          width: parent.width - askPeekKind.width - parent.spacing
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: !board.peekFrom ? "" : askPeekCard.isFile ? board.peekFrom.docName : askPeekCard.about ? "about " + Say.taskTitle(askPeekCard.about) : ""
          color: page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.weight: Font.DemiBold
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
      }
      Text {
        visible: askPeekCard.isFile
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: !askPeekCard.it ? "" : [askPeekCard.it.pages > 0 ? askPeekCard.it.pages + " pages" : "", askPeekCard.it.made || "",
                                  "in " + String(askPeekCard.it.place || "").replace(/\/[^/]*$/, "")].filter(function (b) { return b }).join(" · ")
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: askPeekCard.small
      }
      Row {
        width: parent.width
        spacing: page.sp(14)
        Rectangle {
          id: askPeekThumb
          property real ratio: 1.3
          visible: askPeekCard.isFile
          width: !visible ? 0 : ratio < 1 ? page.sp(150) : page.sp(92)
          height: Math.round(width * ratio)
          radius: 2
          color: "white"
          border.width: 1
          border.color: page.border
          Loader {
            anchors.fill: parent
            anchors.margins: 1
            active: askPeekCard.isFile
            sourceComponent: Component {
              Item {
                PdfDocument {
                  id: askPeekDoc
                  source: Links.fileUrl(askPeekCard.it.src)
                  onStatusChanged: if (status === PdfDocument.Ready) { var z = pagePointSize(0); if (z.width > 0) askPeekThumb.ratio = z.height / z.width }
                }
                PdfPageImage {
                  anchors.fill: parent
                  document: askPeekDoc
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
          width: parent.width - askPeekThumb.width - (askPeekThumb.visible ? parent.spacing : 0)
          spacing: page.sp(6)
          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: !askPeekCard.it ? "" : !askPeekCard.isFile ? "◇ " + (askPeekCard.it.question || Say.sayAsk(askPeekCard.it, true))
              : board.peekFrom.row.kind === "told" ? "◇ Filed in " + (askPeekCard.it.title || askPeekCard.it.project)
              : "◇ File it in " + (askPeekCard.it.title || askPeekCard.it.project) + "?"
            color: page.accent
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            visible: text !== ""
            text: !askPeekCard.it ? "" : !askPeekCard.isFile ? (askPeekCard.it.recommended ? "Recommended: " + askPeekCard.it.recommended : "")
              : "Moves it out of " + String(askPeekCard.it.place || "").replace(/\/[^/]*$/, "")
              + " into the course's documents, as “" + String(askPeekCard.it.name || "") + "”."
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: askPeekCard.small
          }
          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            visible: text !== ""
            text: !askPeekCard.it || !askPeekCard.it.why ? "" : "Why: " + askPeekCard.it.why
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: askPeekCard.small
          }
        }
      }
      Flow {
        width: parent.width
        spacing: page.sp(16)
        Repeater {
          readonly property bool told: !!board.peekFrom && board.peekFrom.row.kind === "told"
          model: [{ act: "dashDone", say: told ? "keep it" : askPeekCard.isFile ? "file it"
                                        : askPeekCard.it && askPeekCard.it.recommended ? "accept the recommended" : "accept" },
                  { act: "dashDrop", say: told ? (askPeekCard.isFile ? "put it back" : "undo it") : "decline" },
                  { act: "dashOpen", say: askPeekCard.isFile ? "read it" : "talk about it" },
                  { act: "dashBack", say: "close" }]
          Row {
            id: askPeekHint
            required property var modelData
            spacing: page.sp(6)
            KeyCaps {
              page: board.page
              size: Math.round(askPeekCard.small * 0.92)
              key: page.keyName(askPeekHint.modelData.act)
              anchors.verticalCenter: parent.verticalCenter
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: askPeekHint.modelData.say
              color: askPeekHintArea.containsMouse ? page.accent : page.dim
              MouseArea {
                id: askPeekHintArea
                anchors.fill: parent
                anchors.margins: -page.sp(3)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (askPeekHint.modelData.act === "dashBack") { page.askPeek = false; return }
                  if (board.peekFrom) board.peekAnswer(board.peekFrom.peekIndex, askPeekHint.modelData.act)
                }
              }
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: askPeekCard.small
            }
          }
        }
      }
    }
  }
}
