import QtQuick
import qs.Commons
import "Say.js" as Say

// The board (2026-12-01, docs/explorations/dashboard-week): the next seven
// days a column each, and at the left a rail of what has no day and what is
// past the week. Drawn from the same rows as the week (Next.js `byWeek`,
// order "board"), so a card is a row: the keys, the menu and every act on
// it are the list's (Page.weekKey moves between the columns).
//
// A column is never narrower than `minCol`, where Friday's words could not
// be read in the first study (five columns in 700 px); the days that do not
// fit wait past the edge, and the ones shown follow the keys. While a pane
// stands beside the board the rail gives its room to the days.
Item {
  id: board
  required property Item page
  required property Item dash
  readonly property var pal: page.palette

  readonly property var groups: {
    var out = [], cur = null, rows = page.taskRows
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (r.kind === "band") { cur = { band: r, items: [] }; out.push(cur); continue }
      if (cur && (r.kind === "task" || r.kind === "deadline")) cur.items.push({ row: r, i: i })
    }
    return out
  }
  readonly property var days: groups.filter(function (g) { return String(g.band.id).charAt(0) === "d" })
  readonly property var rail: dash.boardRail ? groups.filter(function (g) { return g.band.id === "none" || g.band.id === "later" }) : []

  readonly property int gap: page.sp(10)
  readonly property int railW: rail.length > 0 ? page.sp(220) : 0
  readonly property int minCol: page.sp(150)
  readonly property int edge: page.sp(26)        // room for "+3 →" when days wait past it
  readonly property int nCols: Math.max(1, Math.min(days.length, Math.floor((width - railW) / (minCol + gap))))
  readonly property int colW: Math.floor((width - railW - (railW > 0 ? gap : 0) - (nCols - 1) * gap
                                          - (nCols < days.length ? 2 * (edge + gap) : 0)) / nCols)
  // The first day shown: the day the keys are on stays in view.
  readonly property int focusDay: {
    for (var d = 0; d < days.length; d++)
      for (var k = 0; k < days[d].items.length; k++) if (days[d].items[k].i === page.taskFocus) return d
    return -1
  }
  property int first: 0
  onFocusDayChanged: if (focusDay >= 0) first = Math.max(0, Math.min(focusDay, Math.max(first, focusDay - nCols + 1)))
  onNColsChanged: first = Math.max(0, Math.min(first, days.length - nCols))

  function title(row) { return row.kind === "deadline" ? row.deadline.title : Say.taskTitle(row.task) }
  function done(row) { return row.kind === "deadline" ? row.deadline.status !== "open" : (!!row.task.done || !!row.task.cancelled) }
  function line(row) { return row.kind === "task" ? row.task : page.taskOfAnchor(row.deadline.id) }
  function course(row) {
    var l = line(row)
    return l && l.project ? l.project : row.kind === "deadline" ? (row.deadline.project || "") : ""
  }
  function late(row) {
    if (row.kind === "deadline") return row.deadline.status === "open" && row.deadline.due * 1000 < page.dashNow
    return page.taskLate(row.task)
  }

  component Card: Rectangle {
    id: card
    required property var modelData
    readonly property var row: modelData.row
    readonly property int index: modelData.i
    readonly property bool sel: page.taskFocus === index && page.here === "center" && page.stripAt < 0
    readonly property var lineOf: board.line(row)
    // The task talked about beside the board, while the keys are elsewhere.
    readonly property bool talked: page.talkOpen && !!lineOf && !!lineOf.key
      && (page.talkTask === lineOf.key || page.talkThread === "task:" + lineOf.key || page.talkThread === lineOf.key)
    readonly property bool shut: board.done(row)
    width: parent ? parent.width : 0
    height: cardCol.implicitHeight + page.sp(12)
    radius: Style.cornerRadius
    color: sel ? Style.selectedFill : cardArea.containsMouse && page.handOn ? Style.hoverFill : "transparent"
    border.width: 1
    border.color: sel ? "transparent" : Qt.tint(page.background, Qt.rgba(page.faint.r, page.faint.g, page.faint.b, 0.35))
    onSelChanged: page.selected(card, "center", sel)
    Rectangle {
      visible: card.sel || card.talked
      width: page.sp(2)
      height: parent.height
      radius: 1
      color: card.sel ? page.accent : page.dim
    }
    MouseArea {
      id: cardArea
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onPressed: function (mouse) { if (mouse.button === Qt.RightButton) page.dashMenu(card.index, card, mouse.x, mouse.y) }
      onClicked: function (mouse) {
        if (mouse.button !== Qt.LeftButton) return
        dash.dashKeysRef.forceActiveFocus()
        dash.pointAt(card.index)
        page.activateTask()
      }
    }
    Column {
      id: cardCol
      x: page.sp(8)
      y: page.sp(6)
      width: parent.width - page.sp(16)
      spacing: page.sp(3)
      Row {
        width: parent.width
        spacing: page.sp(6)
        // The box, as the note draws one; a click ticks it.
        Rectangle {
          width: page.sp(10)
          height: width
          y: page.sp(3)
          radius: Math.max(1, Math.round(width * 0.2))
          color: card.shut ? (card.row.kind === "deadline" ? card.row.deadline.status === "cancelled" : !!card.row.task.cancelled) ? page.dim : pal.green : "transparent"
          border.width: card.shut ? 0 : 1
          border.color: boxArea.containsMouse && page.handOn ? page.accent : board.late(card.row) ? page.urgent : page.dim
          MouseArea {
            id: boxArea
            anchors.fill: parent
            anchors.margins: -page.sp(4)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { dash.dashKeysRef.forceActiveFocus(); dash.pointAt(card.index); page.tickFocused() }
          }
        }
        Text {
          width: parent.width - page.sp(16)
          text: board.title(card.row)
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          maximumLineCount: 3
          elide: Text.ElideRight
          font.strikeout: card.shut
          color: card.shut ? page.faint : board.late(card.row) ? page.urgent : page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
      }
      // Its course and what the day does not say: late, a time, a date past it.
      Row {
        x: page.sp(16)
        width: parent.width - x
        spacing: page.sp(8)
        visible: !card.shut
        Text {
          text: board.course(card.row)
          textFormat: Text.PlainText
          color: page.faint
          font.family: page.fontFamily
          font.pixelSize: page.fs(Style.font.caption)
        }
        Repeater {
          model: dash.weekPills(card.row, page.pillsFor(card.row))
          Text {
            required property var modelData
            text: modelData.text
            textFormat: Text.PlainText
            color: modelData.tone === "late" ? page.urgent : modelData.tone === "due" ? page.accent : page.dim
            font.family: page.fontFamily
            font.pixelSize: page.fs(Style.font.caption)
          }
        }
      }
    }
  }

  Row {
    anchors.fill: parent
    spacing: board.gap

    // The rail: what has no day, and what is past the week.
    Column {
      visible: board.rail.length > 0
      width: board.railW - board.gap
      spacing: page.sp(6)
      Repeater {
        model: board.rail
        Column {
          required property var modelData
          width: parent.width
          spacing: page.sp(4)
          Text {
            text: modelData.band.text + "  " + modelData.items.length
            textFormat: Text.PlainText
            color: page.dim
            topPadding: page.sp(6)
            bottomPadding: page.sp(2)
            font.family: page.fontFamily
            font.pixelSize: page.fs(Style.font.caption)
          }
          Repeater { model: modelData.items; Card { } }
        }
      }
    }
    Rectangle {
      visible: board.rail.length > 0
      width: 1
      height: parent.height
      color: page.faint
      opacity: 0.3
    }
    Text {
      visible: board.first > 0
      width: board.edge
      text: board.first + "\n←"
      horizontalAlignment: Text.AlignHCenter
      color: page.faint
      font.family: page.fontFamily
      font.pixelSize: page.fs(Style.font.caption)
    }
    Repeater {
      model: board.days.slice(board.first, board.first + board.nCols)
      Column {
        id: dayCol
        required property var modelData
        readonly property int open: modelData.items.filter(function (x) { return !board.done(x.row) }).length
        width: board.colW
        spacing: page.sp(5)
        Item {
          width: parent.width
          height: dayName.implicitHeight + page.sp(10)
          Text {
            id: dayName
            text: Qt.formatDate(new Date(dayCol.modelData.band.ms), "ddd d") + (dayCol.modelData.band.today ? "  today" : "")
            textFormat: Text.PlainText
            color: dayCol.modelData.band.today ? page.accent : dayCol.modelData.items.length === 0 ? page.faint : page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.body)
          }
          // How full the day is: a mark for each box still open, five at most.
          Row {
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
          }
          Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: dayCol.modelData.band.today ? page.accent : page.faint
            opacity: dayCol.modelData.band.today ? 0.8 : 0.35
          }
        }
        Repeater { model: dayCol.modelData.items; Card { } }
        Text {
          visible: dayCol.modelData.items.length === 0
          text: "free"
          color: page.faint
          font.family: page.fontFamily
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
    }
    Text {
      visible: board.first + board.nCols < board.days.length
      width: board.edge
      text: (board.days.length - board.first - board.nCols) + "\n→"
      horizontalAlignment: Text.AlignHCenter
      color: page.faint
      font.family: page.fontFamily
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
}
