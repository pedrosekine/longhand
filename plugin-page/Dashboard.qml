import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls as QC
import QtQuick.Shapes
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

// The dashboard (Ctrl+2, Ctrl+Alt+2): every open box and deadline, worked with keys
// Moved out of Page.qml on 2026-10-18 (tools/extract_sheet.py); `page` is
// the page itself.
BorderSurface {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: dash
  required property Item page
  readonly property var content: page.contentItem
  readonly property var pal: page.palette
  property alias dashKeysRef: dashKeys
  property alias searchFieldRef: searchChip.field
  // The dashboard has the keys: its list and strip, or ⌕'s line of text.
  readonly property bool keysHere: dashKeys.activeFocus || searchChip.field.activeFocus
  // ⌕ has the keys whenever the strip's cursor is on it, folded.
  function syncSearchFocus() {
    var want = page.stripAt === 0 && !page.stripOpen && page.dashOpen
    if (want && dashKeys.activeFocus) searchChip.field.forceActiveFocus()
    else if (!want && searchChip.field.activeFocus) dashKeys.forceActiveFocus()
  }
  Connections {
    target: page
    function onStripAtChanged() { dash.syncSearchFocus() }
    function onStripOpenChanged() { dash.syncSearchFocus() }
    function onDashQueryChanged() { if (searchChip.field.text !== page.dashQuery && !page.dashSearchPending) searchChip.field.text = page.dashQuery }
  }
  property alias dashWhenFieldRef: dashWhenField
  property alias dashWhenRowRef: dashWhenRow   // a press outside it closes it (Page.pressedAt)
  property alias dashColumnRef: dashColumn    // the drawn rows, for the tests
  property alias weekBoardRef: weekBoard      // the board, for the tests
  property alias dashHintRef: dashHint        // the keys' line, for the tests
  // The week and the board (2026-12-01, docs/explorations/dashboard-week):
  // the head says the week's dates where it said "DASHBOARD".
  readonly property bool weekly: page.dashOrder === "week" || page.dashOrder === "board"
  readonly property string weekWords: {
    var a = new Date(page.dashNow), b = new Date(page.dashNow + 6 * 86400000)
    return a.getMonth() === b.getMonth() ? Qt.formatDate(a, "d") + " – " + Qt.formatDate(b, "d MMMM")
      : Qt.formatDate(a, "d MMM") + " – " + Qt.formatDate(b, "d MMM")
  }
  // The board's rail (what has no day) folds to its heading: beside a pane
  // it starts folded, giving its room to the days (with it, on a laptop,
  // three days were left, cramped); with none it starts open. Each fold is
  // kept (U, or its pane icon; 2026-12-02).
  readonly property bool paneBeside: (page.talkOpen && !page.cardOpen) || page.dayBesideDash
  readonly property bool boardRail: paneBeside ? page.railBeside : !page.railFolded
  onBoardRailChanged: if (page.dashOrder === "board") later.call(page.settleBoardFocus)
  // The head, the strip and the rows share one left edge: the list's, or
  // the board's when it is shown.
  readonly property int headX: page.dashOrder === "board" ? weekBoard.x : dashFlick.x + dashColumn.x
  readonly property int headW: page.dashOrder === "board" ? weekBoard.width : dashColumn.width
  // A row is one line: its box, its words, its course and its dates, each
  // in a column of its own (2026-12-01; where it was written is said for
  // the row the keys are on, in the foot).
  readonly property int pillCol: page.sp(104)
  readonly property int courseCol: page.sp(62)
  // In the week and on the board a day the band already says is not said
  // again: no "do" pill unless it is late, and "due" alone on its own day.
  function weekPills(row, pills) {
    if (!dash.weekly) return pills
    var line = row.kind === "task" ? row.task : row.kind === "deadline" ? page.taskOfAnchor(row.deadline.id) : null
    var today = Qt.formatDate(new Date(page.dashNow), "yyyy-MM-dd")
    var weekEnd = Qt.formatDate(new Date(page.dashNow + 7 * 86400000), "yyyy-MM-dd")
    var when = line && line.when ? String(line.when).split(" ")[0] : ""
    var due = row.kind === "deadline" ? Qt.formatDate(new Date(row.deadline.due * 1000), "yyyy-MM-dd")
      : line && line.due ? String(line.due).split(" ")[0] : ""
    var placed = when || due
    if (placed < today) placed = today
    return pills.filter(function (p) { return !(p.tone === "do" && when >= today) }).map(function (p) {
      if (p.tone !== "due" || due !== placed || placed >= weekEnd) return p
      var m = String(p.text).match(/(\d{1,2}:\d{2})$/)
      return { text: "due" + (m ? " " + m[1] : ""), tone: p.tone }
    })
  }
  property alias orderRowRef: orderRow        // the three orders, for the tests
  property alias sealRef: dashSeal            // the seal, for the tests: where the note's is
  // One height for every chip of the head's second line: ⌕'s, the tallest.
  FontMetrics { id: chipMetrics; font.family: page.fontFamily; font.pixelSize: Math.round(page.fs(Style.font.body) * 1.2) }
  readonly property int chipH: Math.ceil(chipMetrics.height) + Math.round(page.textSize * 0.3)
  property alias unfoldedRef: unfoldCard      // the strip unfolded: a press outside it folds it (Page.pressedAt)

  // The cursor put on a row by the mouse: the list is not scrolled to it,
  // since it is where the pointer is (revealFocused).
  property bool mouseLed: false
  function pointAt(i) {
    if (page.taskFocus === i) return
    dash.mouseLed = true
    page.taskFocus = i
  }
  function revealFocused() { dashFlick.revealFocused() }
  // Left of the rows, room for the chat key that stands beside the one
  // selected, however long its key's name (a key bound to Ctrl+Enter
  // stood clipped).
  TextMetrics { id: talkInk; font.family: page.fontFamily; font.pixelSize: page.fs(Style.font.caption); text: page.keyName("dashTalk") }
  readonly property int gutter: Math.max(page.sp(28), Math.ceil(talkInk.tightBoundingRect.width) + page.sp(24))
  // The strip unfolded, scrolled to the row its cursor is on.
  function showUnfolded(item) {
    var y = item.mapToItem(unfoldCol, 0, 0).y
    if (y < unfoldFlick.contentY) unfoldFlick.contentY = y
    else if (y + item.height > unfoldFlick.contentY + unfoldFlick.height)
      unfoldFlick.contentY = Math.min(unfoldFlick.contentHeight - unfoldFlick.height, y + item.height - unfoldFlick.height)
  }
  // PgUp / PgDn: a view's worth of rows at a time, onto a row that acts.
  function pageStep(d) {
    if (page.dashOrder === "board") {
      var cols = page.weekColumns()
      for (var c = 0; c < cols.length; c++) {
        var at = cols[c].indexOf(page.taskFocus)
        if (at >= 0) {
          page.taskFocus = cols[c][Math.max(0, Math.min(cols[c].length - 1, at + d * 5))]
          return
        }
      }
      return
    }
    var from = dashFlick.rowItem(page.taskFocus)
    if (!from) { page.moveTaskFocus(d); return }
    var goal = from.y + d * Math.max(page.sp(40), dashFlick.height - page.sp(40))
    var best = page.taskFocus
    for (var i = page.taskFocus + d; i >= 0 && i < page.taskRows.length; i += d) {
      if (!page.rowActs(page.taskRows[i])) continue
      var it = dashFlick.rowItem(i)
      if (!it) continue
      best = i
      if (d > 0 ? it.y >= goal : it.y <= goal) break
    }
    page.taskFocus = best
  }

  visible: page.dashOpen && !page.keysOpen && !page.settingsOpen
  x: page.wideX
  // Making room for the sidebar slides, as the note does (Page.qml, `sheet`).
  Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
  y: page.alongside ? 0 : page.sheetMargin
  width: page.dashWidth
  height: page.alongside ? content.height : content.height - page.sheetMargin * 2
  radius: page.alongside ? 0 : page.overlayRadius
  color: page.background
  borderSpec: page.cardSpec
  padding: page.sheetPadding

  MouseArea { anchors.fill: parent; onClicked: dashKeys.forceActiveFocus() }

  // A chip on the course strip: lit where the strip's cursor is,
  // underlined when the list shows its course (2026-11-14: outlined, it
  // read as a warning, the one orange box on the page). The ⌕ chip holds a line of text of its
  // own (2026-11-13), with every key a line of text has — Ctrl+A, paste,
  // the arrows, Shift to select, Ctrl+Backspace, undo — and its own caret,
  // right after the last letter. It was drawn words and a drawn caret
  // beside them, a space away, and took only letters and Backspace.
  component Chip: Rectangle {
    id: chip
    required property Item page
    property bool keys: false            // the dashboard has the keys
    property int at: -1
    property string label: ""
    property string count: ""
    property bool on: false
    property bool search: false
    property bool alert: false           // its words in the accent: something waits there
    property string tip: ""
    property var action: null            // a click does this, not what a chip picks
    // `at` -1 is an order not shown, which is no stop of the strip: stripAt
    // is -1 too whenever the cursor is in the list, and both unshown orders
    // drew as the cursor.
    readonly property bool cur: at >= 0 && page.stripAt === at && !page.stripOpen && keys
    property alias field: searchField
    property int rowH: 0                 // the line's height: every chip on it the same
    onCurChanged: page.selected(chip, "center", cur)
    width: chipRow.implicitWidth + page.sp(16)
    height: Math.max(rowH, chipRow.implicitHeight + Math.round(page.textSize * 0.3))
    radius: Style.cornerRadius
    color: cur ? page.selectedFill : chipHover.hovered && page.handOn ? page.hoverFill : "transparent"
    HoverHandler { id: chipHover }
    Tip { host: chip.page; shown: chip.tip !== "" && chipHover.hovered; text: chip.tip }
    Rectangle {
      visible: chip.on
      anchors.bottom: parent.bottom
      anchors.horizontalCenter: parent.horizontalCenter
      width: chipRow.implicitWidth
      height: Math.max(2, page.sp(2))
      color: page.accent
    }
    Row {
      id: chipRow
      anchors.centerIn: parent
      spacing: page.sp(5)
      // A key the line of text left alone stops here: passed on to the
      // dashboard, ⌕'s old keys would type it a second time.
      Keys.onPressed: function (event) { event.accepted = chip.search }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        // ⌕ draws low in its face: up onto the words' middle.
        anchors.verticalCenterOffset: chip.search ? -Math.round(font.pixelSize * 0.4) : 0
        textFormat: Text.PlainText
        text: chip.label
        color: chip.on || chip.alert ? page.accent : chip.cur ? page.foreground : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: chip.search ? Math.round(page.fs(Style.font.body) * 1.2) : page.fs(Style.font.bodySmall)
      }
      // What is typed into ⌕: its own words at once, the list narrowed a
      // moment after (page.dashSearchEdited), so a letter is never waiting on
      // the list to show.
      TextInput {
        id: searchField
        visible: chip.search && (chip.cur || activeFocus || text !== "")
        enabled: chip.search
        anchors.verticalCenter: parent.verticalCenter
        // As wide as its words, up to a measure: a long paste scrolls in it
        // rather than pushing the chips off the row (2026-11-27).
        width: Math.min(Math.round(page.measure * 0.5), Math.max(1, contentWidth + (activeFocus ? cursorRectangle.width : 0)))
        clip: contentWidth > width
        color: chip.on ? page.accent : page.foreground
        selectionColor: page.palette.selection
        selectedTextColor: page.foreground
        selectByMouse: true
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        onTextChanged: if (text !== page.dashQuery || page.dashSearchPending) page.dashSearchEdited(text)
        onActiveFocusChanged: if (activeFocus && page.stripAt !== chip.at) page.stripAt = chip.at
        // The strip's own keys first (Esc, ↓, Enter, → past the last
        // letter, the page's global keys); the rest are the line's.
        Keys.onPressed: function (event) { if (page.editMenuKey(event) || page.dashSearchKey(event, searchField)) event.accepted = true }
      }
      Text {
        visible: chip.count !== ""
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: chip.count
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
    }
    // The page's menu on ⌕ too, over the whole chip (the box itself is
    // only as wide as its words; the third pass, 2026-11-25).
    FieldMenu { page: dash.page; field: searchField; enabled: chip.search }
    MouseArea {
      anchors.fill: parent
      // On ⌕ the pointer reaches the words, to place the caret and select.
      enabled: !(chip.search && searchField.activeFocus)
      cursorShape: chip.search ? Qt.IBeamCursor : Qt.PointingHandCursor
      onClicked: chip.action ? chip.action() : page.clickChip(chip.at)
    }
  }

  // A row of the strip unfolded: a course with what it holds, or an order.
  component Unfolded: Rectangle {
    id: urow
    required property Item page
    property bool keys: false
    property int pick: -1
    property string digit: ""
    property bool on: false
    property string name: ""
    property string tag: ""
    property string holds: ""
    property string next: ""
    signal clicked()
    readonly property bool cur: page.stripOpen && page.stripPick === pick && keys
    onCurChanged: { page.selected(urow, "center", cur); if (cur) dash.showUnfolded(urow) }
    width: parent ? parent.width : 0
    height: ucol.implicitHeight + page.sp(8)
    color: cur ? page.selectedFill : uHover.hovered && page.handOn ? page.hoverFill : "transparent"
    HoverHandler { id: uHover }
    Column {
      id: ucol
      x: page.sp(12)
      width: parent.width - page.sp(24)
      anchors.verticalCenter: parent.verticalCenter
      spacing: page.sp(1)
      Item {
        width: parent.width
        height: uname.implicitHeight
        Text {
          id: udigit
          width: page.sp(18)
          textFormat: Text.PlainText
          text: urow.digit
          color: page.faint
          font.family: page.codeFamily
          font.pixelSize: page.fs(Style.font.caption)
          anchors.verticalCenter: parent.verticalCenter
        }
        Text {
          id: udot
          anchors.left: udigit.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: urow.on ? "●" : "○"
          color: urow.on ? page.accent : page.faint
          font.pixelSize: page.fs(Style.font.caption)
        }
        Text {
          id: uname
          anchors.left: udot.right
          anchors.leftMargin: page.sp(8)
          // Its name and tag leave room for what it holds (2026-11-27: a
          // long name ran under it).
          width: Math.min(implicitWidth, Math.max(0, parent.width - x - utag.implicitWidth - uholds.implicitWidth - page.sp(24)))
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: urow.name
          color: page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }
        Text {
          id: utag
          anchors.left: uname.right
          anchors.leftMargin: page.sp(8)
          anchors.baseline: uname.baseline
          visible: urow.tag !== ""
          textFormat: Text.PlainText
          text: urow.tag
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        Text {
          id: uholds
          anchors.right: parent.right
          anchors.baseline: uname.baseline
          textFormat: Text.PlainText
          text: urow.holds
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
      Text {
        visible: urow.next !== ""
        x: udigit.width + udot.implicitWidth + page.sp(8)
        width: parent.width - x
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: urow.next
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { page.stripPick = urow.pick; urow.clicked() } }
  }

  Item {
    id: dashKeys
    anchors.fill: parent
    anchors.topMargin: dash.contentTopInset
    anchors.rightMargin: dash.contentRightInset
    anchors.bottomMargin: dash.contentBottomInset
    anchors.leftMargin: dash.contentLeftInset
    Keys.onPressed: function (event) {
      if (page.anywhereKey(event)) { event.accepted = true; return }
      if (page.dashKey(event)) event.accepted = true
    }
    // Shift let go: a carry on the board ends, its steps one Ctrl+Z.
    Keys.onReleased: function (event) { if (event.key === Qt.Key_Shift) page.carrying = "" }
    // The keys given back to the dashboard while the strip's cursor is on
    // ⌕ (the pane keys, a sheet closed): on to its line of text.
    onActiveFocusChanged: if (activeFocus) later.call(dash.syncSearchFocus)

    // The dashboard's head, two lines as the note's header has (2026-12-02,
    // the seal study, A). The first is the frame the note has too: the
    // sidebar's door, the name, the seal on the window's centre, what the
    // agent asks, the agent's door. The second holds the dashboard's own
    // tools, where the note says "For today": the views, then ⌕ and the
    // courses on one baseline, which drop to a line of their own when
    // they do not fit beside the views.
    Item {
      id: dashTitle
      anchors.top: parent.top
      x: dash.headX
      width: dash.headW
      // The note's header line, so the seal and the doors sit where they do
      // there (Page.headLineH).
      height: Math.max(page.headLineH, sideDoor.height)
      // The panes' doors, one at each end of the line, as over the note
      // (PaneIcon, 2026-12-02).
      PaneIcon {
        id: sideDoor
        page: dash.page
        side: "left"
        open: page.sidebarOpen
        act: "sidebar"
        x: page.dashOrder === "board" ? 0 : page.sp(10)
        anchors.verticalCenter: parent.verticalCenter
        tip: page.tips([[page.sidebarOpen ? "Close the sidebar" : "The sidebar: calendar, projects, keys and settings", "sidebar"],
                        ["Go there; in it, close it", "pane1"], ["Time ↔ Files", "sideSpace"]])
        onClicked: { dashKeys.forceActiveFocus(); page.sideDoorClicked() }
      }
      KeyBadge {
        host: page
        act: "sidebar"
        words: "sidebar"
        place: !page.noteService.needsSetup
        anchors.top: sideDoor.bottom
        anchors.topMargin: page.sp(6)
        anchors.left: sideDoor.left
      }
      PaneIcon {
        id: agentDoor
        page: dash.page
        side: "right"
        open: page.rightView !== ""
        act: "day"
        x: dashTitle.width - width
        anchors.verticalCenter: parent.verticalCenter
        tip: page.tips([[page.rightView !== "" ? "Close the agent's pane" : "The agent's pane: the day's chat", "day"],
                        ["Go there; in it, close it", "pane3"], ["The day's chat ↔ this one", "roomSwap"]])
        onClicked: { page.used("agent-door"); page.toggleRight() }
      }
      KeyBadge {
        host: page
        act: "day"
        words: "agent"
        place: !page.noteService.needsSetup
        anchors.top: agentDoor.bottom
        anchors.topMargin: page.sp(6)
        anchors.right: agentDoor.right
      }
      Text {
        id: dashName
        x: sideDoor.x + sideDoor.width + page.sp(12)
        // Up to the seal: a long status is cut short there, whole in its tip.
        width: Math.min(implicitWidth, Math.max(page.sp(80), (dashSeal.visible ? dashSeal.x - page.sp(24) : agentChip.x - page.sp(16)) - x))
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: (dash.weekly ? dash.weekWords : page.dashOrder === "course" ? "Courses" : "Dashboard")
          + (page.dashStatus === "" ? "" : "   ·   " + page.dashStatus)
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.body)
        // Why the agent could not plan, whole, when it is cut short.
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.NoButton
          Tip { host: page; shown: parent.containsMouse && dashName.truncated; text: page.dashStatus }
        }
      }
      // The seal on the window's centre, where the note's header has it:
      // Longhand's one fixed point, home ↔ the dashboard (Page.sealClicked,
      // docs/brand/README.md). Lit in the dim grey here, faint over the
      // note; shown, it turns a fifth of a turn (one lobe, so it ends in
      // its own shape), as the page changes under it.
      LogoMark {
        id: dashSeal
        visible: !page.noteService.needsSetup
        x: Math.round(dash.width / 2 - dash.contentLeftInset - dashTitle.x - width / 2)
        anchors.verticalCenter: parent.verticalCenter
        width: page.sealSize
        height: width
        color: dashSealArea.containsMouse && page.handOn ? page.accent : page.dim
        Behavior on color { ColorAnimation { duration: 240 } }
        NumberAnimation on rotation { id: dashSealTurn; running: false; from: -72; to: 0; duration: Style.duration(320); easing.type: Easing.OutCubic }
        MouseArea {
          id: dashSealArea
          anchors.fill: parent
          anchors.margins: -page.sp(6)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.sealClicked()
          Tip { host: page; act: "pane2"; shown: parent.containsMouse; text: page.tip(page.pdfShown ? "Back to the paper" : page.exportOpen ? "Back to the export" : "Back to the note", "pane2") }
        }
      }
      KeyBadge {
        host: page
        act: "pane2"
        words: page.pdfShown ? "paper" : "note"
        place: !page.noteService.needsSetup
        anchors.top: dashSeal.bottom
        anchors.topMargin: page.sp(6)
        anchors.horizontalCenter: dashSeal.horizontalCenter
      }
      Connections {
        target: page
        function onDashOpenChanged() { if (page.dashOpen) dashSealTurn.restart() }
      }
      // The agent's: what it asks of the courses shown, and what is new
      // since the last visit, where the note's header has its own words.
      // Not a filter and not a stop of the strip: a click goes to the next
      // thing it asks, as N does.
      Chip {
        id: agentChip
        page: dash.page
        at: -2
        rowH: dash.chipH
        visible: page.dashAgent.asks > 0
        anchors.right: agentDoor.left
        anchors.rightMargin: page.sp(6)
        anchors.verticalCenter: parent.verticalCenter
        alert: page.dashAgent.fresh > 0
        label: "◇ " + page.dashAgent.asks + (page.dashAgent.fresh > 0 ? " · " + page.dashAgent.fresh + " new" : "")
        tip: page.tip("Go to the next thing the agent asks", "dashNextAsk")
        action: page.clickAgentChip
      }
    }

    // The second line: the views, then ⌕ and the courses (the strip, below).
    // Its left edge is the sidebar door's, as the note's "For today" is.
    Item {
      id: toolRow
      anchors.top: dashTitle.bottom
      anchors.topMargin: page.sp(8)
      x: dash.headX
      width: dash.headW
      height: dash.chipH
      // By date: every band at once (2026-11-03). The word that would
      // change nothing is faint.
      Row {
        id: foldAllRow
        x: orderRow.x + orderRow.width + page.sp(14)
        visible: page.dashOrder === "date" && page.taskRows.some(function (r) { return r.kind === "band" && r.count > 0 && !r.fixed })
        readonly property bool anyShut: page.taskRows.some(function (r) { return r.kind === "band" && r.count > 0 && !r.fixed && !r.open })
        readonly property bool anyOpen: page.taskRows.some(function (r) { return r.kind === "band" && r.count > 0 && !r.fixed && r.open })
        anchors.verticalCenter: parent.verticalCenter
        spacing: page.sp(6)
        Repeater {
          model: [{ word: "expand all", open: true, key: "dashUnfoldAll" }, { word: "collapse all", open: false, key: "dashFoldAll" }]
          Text {
            required property var modelData
            required property int index
            readonly property bool live: modelData.open ? foldAllRow.anyShut : foldAllRow.anyOpen
            textFormat: Text.PlainText
            text: (index > 0 ? "·  " : "") + modelData.word
            color: foldHover.containsMouse && live && page.handOn ? page.accent : live ? page.dim : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
            MouseArea {
              id: foldHover
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: parent.live ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: { dashKeys.forceActiveFocus(); page.foldAll(modelData.open) }
              Tip { host: page; shown: parent.containsMouse; text: page.tip(modelData.open ? "Expand every band" : "Collapse every band", modelData.key) }
            }
          }
        }
      }
      // Every order at once, the one shown underlined (2026-11-15: one
      // word, "by date ▾", hid the other two behind a menu and never said
      // which date). One stop of the strip, its last, though drawn up
      // here: ← → reach the order shown, Space goes on to the next, Enter
      // unfolds them; a click picks one.
      Row {
        id: orderRow
        // The words, not the chips' padding, on the door's edge.
        x: sideDoor.x - page.sp(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        Text {
          visible: false
          anchors.verticalCenter: parent.verticalCenter
          rightPadding: page.sp(4)
          textFormat: Text.PlainText
          text: "order"
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
        Repeater {
          model: page.dashOrders
          Chip {
            required property var modelData
            page: dash.page
            rowH: dash.chipH
            keys: dash.keysHere
            at: page.dashOrder === modelData ? page.stripEnd : -1
            on: page.dashOrder === modelData
            label: strip.orderWords[modelData]
            tip: page.tip(strip.orderTips[modelData], strip.orderKeys[modelData])
            action: function () { dashKeys.forceActiveFocus(); page.setOrder(modelData) }
          }
        }
      }
      // A quiet hairline between the views and the course strip while they
      // share the line.
      Rectangle {
        visible: !strip.stacked && strip.width > 0
        x: Math.max(orderRow.x + orderRow.width, foldAllRow.visible ? foldAllRow.x + foldAllRow.width : 0) + page.sp(8)
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: Math.round(page.fs(Style.font.body) * 0.9)
        color: page.faint
        opacity: 0.35
      }
    }

    // The course strip (2026-11-03): ⌕ to type into, All, a chip for each
    // course with something open, then the agent's chip; the order, its
    // last stop, is drawn on the title row. Under it, what the list shows
    // when it is narrowed; unfolded, every course with what it holds and
    // the orders. ↑ from the first row climbs onto it.
    Item {
      id: strip
      readonly property var orderWords: ({ week: "week", board: "board", course: "course", date: "day", ask: "kind" })
      readonly property var orderMenuWords: ({ week: "week", board: "board", course: "by course", date: "by day", ask: "by kind" })
      readonly property var orderKeys: ({ week: "dashWeek", board: "dashBoard", course: "dashOrder", date: "dashOrder", ask: "dashOrder" })
      readonly property var orderTips: ({
        week: "The next seven days, a band each, then what has no day",
        board: "The next seven days, a column each, what has no day beside them",
        date: "One timeline: each on the day you work on it (do), else the day it is due",
        ask: "By kind: due, doing, to schedule, then notes by course",
        course: "Each course, with what it holds inside" })
      // Measure the chips' own single-line width (independent of strip.width,
      // so there is no binding loop): one calm line when they fit beside the
      // views, two clean left-aligned lines when the window is narrow.
      readonly property int inlineOffset: Math.max(orderRow.x + orderRow.width, foldAllRow.visible ? foldAllRow.x + foldAllRow.width : 0) + page.sp(18)
      readonly property int inlineAvail: Math.max(0, toolRow.width - inlineOffset)
      property int chipsNeed: 0
      function measureChips() {
        var total = 0, vis = 0
        for (var i = 0; i < chipFlow.children.length; i++) {
          var c = chipFlow.children[i]
          if (!c || !c.visible) continue
          total += c.width
          vis++
        }
        chipsNeed = total + Math.max(0, vis - 1) * chipFlow.spacing
      }
      readonly property bool stacked: chipsNeed > inlineAvail
      // Every chip is one height (dash.chipH), so the words share one line
      // with the views' (until 2026-12-02 ⌕, taller, set the rest 3 px high).
      anchors.top: stacked ? toolRow.bottom : toolRow.top
      anchors.topMargin: stacked ? page.sp(4) : 0
      x: stacked ? toolRow.x + orderRow.x : toolRow.x + inlineOffset
      width: stacked ? Math.max(0, toolRow.width - orderRow.x) : inlineAvail
      height: chipFlow.implicitHeight

      Flow {
        id: chipFlow
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: page.sp(4)
        onChildrenChanged: later.call(strip.measureChips)
        Chip {
          id: searchChip
          page: dash.page
          rowH: dash.chipH
          keys: dash.keysHere
          at: 0
          search: true
          label: "⌕"
          tip: page.tip("Search the list: words, or a #tag", "dashSearch")
          // Lit by what is in the line, with the letter itself: by the
          // query it lit a frame later, when the list was narrowed.
          on: searchChip.field.text !== "" || page.dashQuery !== ""
          onWidthChanged: strip.measureChips()
        }
        Chip {
          id: allChip
          page: dash.page
          rowH: dash.chipH
          keys: dash.keysHere
          at: 1
          // Shown when narrowed or while the strip's cursor stands on it,
          // so climbing onto the strip never lands on an invisible chip.
          visible: page.dashLens.length > 0 || page.stripAt === 1
          label: "all"
          on: page.dashLens.length === 0
          tip: page.tip("Every course" + (page.dashQuery !== "" ? ", and the search cleared" : ""), "dashAll")
          onVisibleChanged: strip.measureChips()
          onWidthChanged: strip.measureChips()
        }
        Repeater {
          // By the courses' tags, which typing does not change: the
          // chips stay, only their counts move (2026-11-13). Drawn
          // from stripChips itself, every letter drew them anew.
          model: page.stripChipTags
          onCountChanged: later.call(strip.measureChips)
          Chip {
            required property int index
            readonly property var modelData: page.stripChips[index] || ({ tag: "", label: "", count: 0 })
            page: dash.page
            rowH: dash.chipH
            keys: dash.keysHere
            at: index + 2
            label: modelData.label
            on: page.dashLens.indexOf(modelData.tag) >= 0
            // Its whole name, and its digit (the mouse teaches the keys).
            tip: (modelData.name || modelData.label) + (index < 9 ? "  ·  " + (index + 1) : "")
            onWidthChanged: strip.measureChips()
          }
        }
      }
      Component.onCompleted: later.call(strip.measureChips)
    }

    // What sits under the header bar at full column width: the narrowing
    // notice, and the unfolded course picker (full width so course names and
    // next deadlines are never crushed into the right half of the header).
    Column {
      id: stripBelow
      anchors.top: strip.bottom
      anchors.topMargin: (page.dashNarrowed || page.stripOpen) ? page.sp(6) : 0
      x: dash.headX
      width: dash.headW
      spacing: page.sp(6)

      // What the list shows, when it is narrowed: never a filter you
      // cannot see.
      Text {
        visible: page.dashNarrowed
        x: page.sp(10)
        width: parent.width - page.sp(10)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: !page.dashNarrowed ? ""
          : "showing " + page.dashCourses.shown + " of " + page.dashCourses.total
            + (page.dashLens.length > 0 ? "  ·  " + page.dashLens.map(function (t) { return t === "" ? "no project" : "#" + t }).join(" + ") : "")
            + (page.dashQuery.trim() !== "" ? "  ·  “" + page.dashQuery.trim() + "”" : "")
            + (page.dashCourses.outside > 0 ? "  ·  " + page.dashCourses.outside + " from the agent outside it" : "")
            + "  ·  " + page.keyName("dashAll") + " shows all"
        color: narrowArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        // A click shows all, as 0 does.
        MouseArea {
          id: narrowArea
          anchors.left: parent.left
          width: Math.min(parent.width, parent.implicitWidth)
          height: parent.height
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { dashKeys.forceActiveFocus(); page.dashQuery = ""; page.setLens([]) }
          Tip { host: page; shown: parent.containsMouse; text: page.tip("Show all", "dashAll") }
        }
      }

      // At most half the dashboard tall, its rows scrolled within, so a
      // term of courses never crushes the list under it (2026-11-27).
      Rectangle {
        id: unfoldCard
        visible: page.stripOpen
        width: parent.width
        height: visible ? Math.min(unfoldCol.implicitHeight + page.sp(12), Math.round(dash.height * 0.5)) : 0
        radius: Style.cornerRadius
        color: page.sunk
        border.width: 1
        border.color: page.faint
        clip: true
        Flickable {
          id: unfoldFlick
          acceptedButtons: Qt.NoButton
          anchors.fill: parent
          anchors.topMargin: page.sp(6)
          anchors.bottomMargin: page.sp(6)
          contentWidth: width
          contentHeight: unfoldCol.implicitHeight
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height
          QC.ScrollBar.vertical: ScrollMark { id: unfoldBar; page: dash.page }
          TouchScroll { flickable: unfoldFlick }
        Column {
          id: unfoldCol
          width: parent.width - unfoldBar.lane   // clear of the scroll bar (2026-12-02)
          spacing: 0
          Unfolded {
            page: dash.page
            keys: dash.keysHere
            pick: 0
            name: "⌕ " + (page.dashQuery !== "" ? page.dashQuery : "")
            holds: page.dashQuery === "" ? "type words, or a #tag" : ""
            onClicked: dashKeys.forceActiveFocus()
          }
          Text {
            x: page.sp(12)
            topPadding: page.sp(8)
            textFormat: Text.PlainText
            text: "COURSES"
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
            font.letterSpacing: 0.8
          }
          Repeater {
            model: page.stripChipTags
            Unfolded {
              required property int index
              readonly property var modelData: page.stripChips[index] || ({ tag: "", name: "", due: 0, doing: 0, later: 0, next: null })
              page: dash.page
              keys: dash.keysHere
              pick: index + 1
              digit: index < 9 ? String(index + 1) : ""
              on: page.dashLens.indexOf(modelData.tag) >= 0
              name: modelData.name
              tag: modelData.tag === "" ? "" : "#" + modelData.tag
              holds: [modelData.due > 0 ? modelData.due + " due" : "", modelData.doing > 0 ? modelData.doing + " doing" : "",
                      modelData.later > 0 ? modelData.later + " no day" : ""].filter(function (x) { return x !== "" }).join(" · ")
              next: modelData.next ? "next: " + Qt.formatDate(new Date(modelData.next.due * 1000), "ddd d MMM") + " · " + modelData.next.title : ""
              onClicked: { dashKeys.forceActiveFocus(); page.toggleLens(modelData.tag) }
            }
          }
          Text {
            x: page.sp(12)
            topPadding: page.sp(8)
            textFormat: Text.PlainText
            text: "VIEW"
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
            font.letterSpacing: 0.8
          }
          Repeater {
            model: page.dashOrders
            Unfolded {
              required property var modelData
              required property int index
              page: dash.page
              keys: dash.keysHere
              pick: page.stripChips.length + 1 + index
              digit: page.keyName(strip.orderKeys[modelData])
              on: page.dashOrder === modelData
              name: strip.orderMenuWords[modelData]
              // Picked, and the strip folds: a view is one choice.
              onClicked: { dashKeys.forceActiveFocus(); page.setOrder(modelData); page.stripOpen = false }
            }
          }
        }
        }
      }
    }

    WeekBoard {
      id: weekBoard
      page: dash.page
      dash: dash
      visible: page.dashOrder === "board"
      anchors.top: stripBelow.bottom
      anchors.topMargin: page.sp(14)
      anchors.left: parent.left
      anchors.leftMargin: page.sp(8)
      anchors.right: parent.right
      anchors.rightMargin: page.sp(8)
      anchors.bottom: dashFoot.top
      anchors.bottomMargin: page.sp(10)
    }

    Flickable {
      id: dashFlick
      visible: page.dashOrder !== "board"
      acceptedButtons: Qt.NoButton
      QC.ScrollBar.vertical: ScrollMark { page: dash.page }
      anchors.top: stripBelow.bottom
      anchors.topMargin: page.sp(10)
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: dashFoot.top
      anchors.bottomMargin: page.sp(10)
      clip: true
      contentWidth: width
      contentHeight: dashColumn.implicitHeight
      boundsBehavior: Flickable.StopAtBounds

      TouchScroll { flickable: dashFlick }

      // Keep the focused row in view, with a little of what is around it:
      // a row and a half of room, and going up, the band or heading it is
      // under, so the row is never read without what it belongs to
      // (2026-11-27, as the editor pass gave the note). Not when the mouse
      // put the cursor there: the row is where the pointer already is.
      function rowItem(i) {
        var kids = dashColumn.children
        for (var j = 0; j < kids.length; j++) if (kids[j].index !== undefined && kids[j].index === i) return kids[j]
        return null
      }
      function revealFocused() {
        if (!dash || typeof rowItem !== "function") return
        if (dash.mouseLed) { dash.mouseLed = false; return }
        var k = rowItem(page.taskFocus)
        if (!k) return
        var room = Math.round(page.fs(Style.font.body) * 1.35 * 1.5)
        var top = k.y - room
        // Its heading, when that is near enough to be shown with it.
        for (var i = page.taskFocus - 1; i >= 0 && i >= page.taskFocus - 12; i--) {
          var r = page.taskRows[i]
          if (r.kind !== "head" && r.kind !== "band" && r.kind !== "month") continue
          var h = rowItem(i)
          if (h && k.y + k.height - h.y < height - room) top = Math.min(top, h.y)
          break
        }
        var bottom = k.y + k.height + room
        var limit = Math.max(0, contentHeight - height)
        if (contentY > top) contentY = Math.max(0, top)
        else if (contentY + height < bottom) contentY = Math.min(limit, bottom - height)
      }
      Connections { target: page; function onTaskFocusChanged() { later.call(dashFlick.revealFocused) } }

      Column {
        id: dashColumn
        // Wider than the note's measure, because a row is a title, a
        // place and a date rather than prose — but still a column, not
        // the whole wall.
        // A gutter is kept on each side even in a narrow window, for the
        // chat key that stands left of the selected row (chatKey).
        width: Math.min(parent.width - 2 * dash.gutter, Math.round(page.measure * 1.45))
        x: Math.round((parent.width - width) / 2)
        spacing: 0

        // Nothing to show, said as it is: still reading, or the list could
        // not be read (it showed "nothing open" over both until 2026-11-27).
        Text {
          width: parent.width
          visible: page.taskRows.length === 0 || page.tasksError !== ""
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: page.tasksError !== "" ? "the list could not be read: " + page.tasksError + (page.taskRows.length > 0 ? "  ·  shown as last read" : "")
            : !page.tasksRead ? "reading the notes…"
            : page.dashNarrowed ? "nothing matches  ·  " + page.keyName("dashAll") + " shows all"
            // Where the rows come from, said while there are none (2026-12-09).
            : "nothing open  ·  a box in any note, [] at a line's start, comes here  ·  " + page.keyName("dashAdd") + " writes one into today's note"
          color: page.tasksError !== "" ? page.urgent : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        // Drawn from the page's keyed model (Page.syncDash, 2026-11-13): a
        // row the words leave out is hidden, not thrown away, so typing
        // into ⌕ never draws the list anew. `index` is the row's place in
        // page.taskRows, -1 while hidden.
        Repeater {
          model: page.dashModel
          Rectangle {
            id: dashRow
            required property string rowId
            readonly property var entry: page.dashEntries[rowId] || null
            readonly property int index: entry ? entry.i : -1
            property var lastRow: null
            readonly property var modelData: entry ? entry.row : (lastRow || ({ kind: "" }))
            onEntryChanged: if (entry) lastRow = entry.row
            visible: entry !== null
            readonly property string kind: modelData.kind
            readonly property bool isHead: kind === "head" || kind === "month"
            readonly property var task: kind === "task" ? modelData.task : null
            readonly property var deadline: kind === "deadline" ? modelData.deadline : null
            // The line a deadline stands for: its priority is drawn too.
            readonly property var line: task || (deadline ? page.taskOfAnchor(deadline.id) : null)
            readonly property bool boxed: kind === "task" || kind === "deadline" || asks
            // The agent's proposal or question, under the box it is about.
            readonly property bool asks: kind === "proposal" || kind === "question" || kind === "told"
            readonly property bool fresh: asks && page.isNewAsk(modelData.item)
            readonly property string rowKey: page.rowKey(modelData)
            // Who made it (docs/agent.md): drawn in the box, as in the note.
            readonly property string author: page.rowAuthor(modelData)
            readonly property bool done: page.rowShut(modelData)
            // Closed but not done (2026-11-15): drawn as the note draws
            // `[-]`, grey with a dash, never the green tick.
            readonly property bool cancelled: page.rowDropped(modelData)
            // The tick, felt: the box pops and fills, the check comes in,
            // the words are struck through left to right, the row glows
            // and settles. Only for the row just ticked; a row already
            // done is simply drawn done.
            onDoneChanged: if (done && page.justTicked === rowKey) tickAnim.restart()
            SequentialAnimation {
              id: tickAnim
              ParallelAnimation {
                NumberAnimation { target: box; property: "scale"; from: 1; to: 1.35; duration: Style.duration(110); easing.type: Easing.OutQuad }
                NumberAnimation { target: tickGlow; property: "opacity"; from: 0; to: 0.28; duration: Style.duration(110) }
                NumberAnimation { target: strike; property: "progress"; from: 0; to: 0.15; duration: Style.duration(110) }
              }
              ParallelAnimation {
                NumberAnimation { target: box; property: "scale"; to: 1; duration: Style.duration(300); easing.type: Easing.OutBack; easing.overshoot: 3 }
                NumberAnimation { target: strike; property: "progress"; to: 1; duration: Style.duration(260); easing.type: Easing.OutCubic }
                NumberAnimation { target: tickGlow; property: "opacity"; to: 0; duration: Style.duration(650); easing.type: Easing.OutQuad }
              }
            }
            // By the dashboard's minute (page.dashNow), so a row turns late
            // as its hour passes, not when something else is drawn.
            readonly property bool late: page.rowLate(modelData)
            // Lit only while the dashboard has the keys: one place is lit
            // at a time, in the pane the focus frame is around
            // (docs/navigation.md). The pointer follows it (page.selected).
            // Which row has the cursor goes by its key, not its place: a
            // row moved up by the words is not worked out again for it.
            readonly property bool focusHere: page.dashFocusId === rowId
            readonly property bool hot: focusHere && !isHead && page.here === "center" && page.stripAt < 0
            onHotChanged: page.selected(dashRow, "center", hot)
            Component.onCompleted: if (hot) page.selected(dashRow, "center", true)
            // A click on it does something (activateTask): a hand, and a
            // faint fill while the mouse is over it (2026-10-19).
            readonly property bool acts: ["task", "deadline", "raised", "proposal", "question", "told"].indexOf(kind) >= 0
                                         || (kind === "band" && modelData.count > 0 && !modelData.fixed)
            // Its chat, in brief: the gutter bar's state and the last thing
            // said, on every row that has one (page.chatState).
            readonly property var chat: page.chatOf(modelData)
            readonly property string chatState: page.chatState(modelData)
            // A chat can be opened on it: nothing on a private box, which
            // offers nothing of the agent's, nor on a deadline with no line
            // yet, nor on a document to file (page.noChatWhy).
            readonly property bool chatCan: (kind === "task" || kind === "deadline" || asks) && page.noChatWhy(modelData) === ""
            // The bar's colour, which its key shares: the accent while a
            // reply waits, dim once read, and for a row not talked about yet
            // a faint one, opaque so the bar and the key that grows from it
            // never show where they overlap.
            readonly property color chatTone: chatState === "unread" ? page.accent : chatState !== "" ? page.dim
              : Qt.tint(page.background, Qt.rgba(page.dim.r, page.dim.g, page.dim.b, 0.55))
            HoverHandler { id: rowHover; enabled: dashRow.acts }
            width: dashColumn.width
            // The space above a row comes from what it is and what came
            // before it, the way the note's own rhythm works (Rows.js).
            height: inner.implicitHeight + page.sp(8)
              + (kind === "head" ? page.sp(30) : kind === "month" ? page.sp(16)
                 : kind === "band" && modelData.day ? (modelData.free ? page.sp(14) : page.sp(22))
                 // A run of folded bands reads as one list of headings.
                 : kind === "band" ? (entry && entry.afterBand ? page.sp(10) : page.sp(30)) : 0)
            color: "transparent"

            Rectangle {
              anchors.fill: inner
              anchors.topMargin: -page.sp(7)
              anchors.bottomMargin: -page.sp(6)
              anchors.leftMargin: -page.sp(8)
              anchors.rightMargin: -page.sp(8)
              radius: Style.cornerRadius
              // The row talked about beside, while the keys are there: still
              // marked, faintly, so the list says which one it is.
              color: dashRow.hot ? page.selectedFill
                : rowHover.hovered && page.handOn || (dashRow.focusHere && !isHead && page.talkOpen) ? page.hoverFill : "transparent"
            }

            // The gutter bar, as the note draws one beside a block: the
            // accent while a reply waits unread, dim once read, a light
            // travelling down it while the agent answers; for a box never
            // talked about, only a faint one while its chat key shows, so
            // the key always grows from a bar. As tall as the row's fill,
            // and cornered as the shell is (Style.cornerRadius, Hyprland's
            // rounding; square by default). At the fill's left edge, so on
            // a row set in under the box it is about (the agent's) it moves
            // in with the fill, leaving no gap between them.
            Item {
              id: chatBar
              visible: dashRow.chatState !== "" || chatKey.visible
              x: inner.x - page.sp(9)
              y: inner.y - page.sp(7)
              width: page.sp(3)
              height: inner.height + page.sp(13)
              clip: true
              Rectangle {
                anchors.fill: parent
                radius: Style.cornerRadius
                color: dashRow.chatTone
                opacity: dashRow.chatState === "thinking" ? 0.3 : 1
                Behavior on color { ColorAnimation { duration: 240 } }
                Behavior on opacity { NumberAnimation { duration: 240 } }
              }
              Rectangle {
                id: chatSpark
                width: parent.width
                height: Math.max(page.sp(12), parent.height * 0.5)
                radius: Style.cornerRadius
                visible: dashRow.chatState === "thinking"
                gradient: Gradient {
                  GradientStop { position: 0.0; color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0) }
                  GradientStop { position: 0.5; color: page.accent }
                  GradientStop { position: 1.0; color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0) }
                }
                // Standing at the bar's middle with Reduce Motion.
                y: (parent.height - height) / 2
                SequentialAnimation on y {
                  running: chatSpark.visible && !Style.reduceMotion
                  loops: Animation.Infinite
                  onStopped: chatSpark.y = (chatSpark.parent.height - chatSpark.height) / 2
                  NumberAnimation { from: -chatSpark.height; to: chatSpark.parent.height; duration: 1500; easing.type: Easing.InOutSine }
                }
              }
            }

            // The chat key, grown from the gutter bar as a tab (2026-11-13,
            // A of the bar-grows studies): on the row the keys are on and the
            // one under the mouse, beside the box, in the bar's colour, its
            // letter centred by its ink rather than its line. Outside the
            // row, so selecting a row moves nothing in it or around it: no
            // row's size or place ever depends on which row is selected
            // (docs/navigation.md).
            Rectangle {
              id: chatKey
              visible: dashRow.chatCan && (dashRow.hot || rowHover.hovered && page.handOn || chatKeyArea.containsMouse)
              x: chatBar.x + chatBar.width - width   // its right edge is the bar's
              y: inner.y + box.y + Math.round((box.size - height) / 2)
              height: box.size + page.sp(6)
              width: Math.max(height, Math.ceil(chatKeyInk.tightBoundingRect.width) + page.sp(10)) + page.sp(3)
              radius: Style.cornerRadius
              color: dashRow.chatTone
              TextMetrics {
                id: chatKeyInk
                font: chatKeyText.font
                text: chatKeyText.text
              }
              Text {
                id: chatKeyText
                // Centred in the part of the tab left of the bar it grows from.
                x: Math.round((parent.width - page.sp(3)) / 2 - chatKeyInk.tightBoundingRect.x - chatKeyInk.tightBoundingRect.width / 2)
                y: Math.round(parent.height / 2 - baselineOffset - chatKeyInk.tightBoundingRect.y - chatKeyInk.tightBoundingRect.height / 2)
                textFormat: Text.PlainText
                text: page.keyName("dashTalk")
                color: page.background
                font.family: page.fontFamily
                font.styleName: "Bold"       // the face's own cut; font.bold beside it, Qt emboldens it again
                font.pixelSize: page.fs(Style.font.caption)
              }
              MouseArea {
                id: chatKeyArea
                anchors.fill: parent
                anchors.margins: -page.sp(4)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { dash.pointAt(dashRow.index); page.talkFocused() }
                Tip { host: page; shown: parent.containsMouse; text: page.tip("Chat about it", "dashTalk") }
              }
            }

            // The glow a tick leaves for a moment.
            Rectangle {
              id: tickGlow
              anchors.fill: inner
              anchors.topMargin: -page.sp(7)
              anchors.bottomMargin: -page.sp(6)
              anchors.leftMargin: -page.sp(8)
              anchors.rightMargin: -page.sp(8)
              radius: Style.cornerRadius
              color: pal.green
              opacity: 0
            }

            Item {
              id: inner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.leftMargin: page.sp(10) + (dashRow.asks && !!modelData.nested ? Math.round(page.textSize * 0.72) + page.sp(10) : 0)
              anchors.rightMargin: page.sp(10)
              anchors.bottomMargin: page.sp(5)
              implicitHeight: texts.implicitHeight
              readonly property int lineH: Math.round(page.fs(Style.font.body) * 1.35)

              // A band: the course in full, or what the next rows are
              // asking of you. Drawn like a heading in the note, in the
              // theme's own heading colour.
              Text {
                id: bandText
                visible: dashRow.kind === "head"
                anchors.left: parent.left
                y: 0
                width: Math.min(implicitWidth, Math.max(0, parent.width - bandTag.implicitWidth - page.sp(8)))
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: dashRow.kind === "head" ? modelData.text : ""
                color: {
                  if (pal.headings.length === 0) return page.accent
                  // A course is a heading of its own kind: the three
                  // bands that say what a row asks of you take the
                  // first colour, the courses the second.
                  var course = dashRow.kind === "head" && modelData.tag !== undefined && modelData.tag !== ""
                  return pal.headings[course && pal.headings.length > 1 ? 1 : 0]
                }
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.body)
              }

              Text {
                id: bandTag
                visible: dashRow.kind === "head" && modelData.tag !== undefined && modelData.tag !== ""
                anchors.left: bandText.right
                anchors.leftMargin: page.sp(8)
                anchors.bottom: bandText.bottom
                textFormat: Text.PlainText
                text: dashRow.kind === "head" ? (modelData.tag || "") : ""
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }

              // A band of the timeline (by date): ▾ open, ▸ folded, then
              // how much it holds; folded, what comes first in it.
              Row {
                id: bandRow
                visible: dashRow.kind === "band"
                anchors.left: parent.left
                anchors.right: parent.right
                y: 0
                spacing: page.sp(8)
                readonly property bool empty: dashRow.kind === "band" && modelData.count === 0
                // Drawn, not typed: the font's ▸ and ▾ came out a few
                // pixels wide, too small to read as arrows (2026-11-14).
                // As tall as the band's capitals, standing on its baseline;
                // ▸ folded, turned a quarter to ▾ open.
                Item {
                  id: bandMark
                  visible: dashRow.kind === "band" && !modelData.day
                  width: Math.round(page.fs(Style.font.body) * 0.72)
                  height: width
                  baselineOffset: height
                  anchors.baseline: bandName.baseline
                  Shape {
                    id: bandArrow
                    anchors.fill: parent
                    visible: dashRow.kind === "band" && !modelData.fixed && !bandRow.empty && !modelData.day
                    rotation: dashRow.kind === "band" && modelData.open ? 90 : 0
                    layer.enabled: true
                    layer.samples: 8
                    readonly property real s: width
                    ShapePath {
                      strokeColor: "transparent"
                      fillColor: page.faint
                      startX: bandArrow.s * 0.2; startY: bandArrow.s * 0.08
                      PathLine { x: bandArrow.s * 0.88; y: bandArrow.s * 0.5 }
                      PathLine { x: bandArrow.s * 0.2; y: bandArrow.s * 0.92 }
                      PathLine { x: bandArrow.s * 0.2; y: bandArrow.s * 0.08 }
                    }
                  }
                }
                Text {
                  id: bandName
                  textFormat: Text.PlainText
                  text: dashRow.kind === "band" ? modelData.text : ""
                  color: dashRow.kind === "band" && modelData.free ? page.faint
                    : dashRow.kind === "band" && modelData.today ? page.accent
                    : dashRow.kind === "band" && modelData.day && (modelData.id === "none" || modelData.id === "later") ? page.dim
                    : dashRow.kind === "band" && modelData.day ? page.foreground
                    : bandRow.empty ? page.faint
                    : dashRow.kind === "band" && modelData.fixed ? page.urgent
                    : pal.headings.length > 0 ? pal.headings[0] : page.accent
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.body)
                }
                Text {
                  id: bandCount
                  anchors.baseline: bandName.baseline
                  textFormat: Text.PlainText
                  text: dashRow.kind !== "band" ? "" : bandRow.empty ? (modelData.day ? "" : "nothing due") : String(modelData.count)
                  color: page.faint
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.caption)
                }
                Text {
                  anchors.baseline: bandName.baseline
                  width: Math.max(0, bandRow.width - bandMark.width - bandName.implicitWidth - bandCount.implicitWidth - 3 * bandRow.spacing)
                  visible: dashRow.kind === "band" && !modelData.open && !!modelData.next
                  horizontalAlignment: Text.AlignRight
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: !visible ? "" : "next: " + modelData.next.title
                    + (modelData.next.ms > 0 ? ",  " + Qt.formatDate(new Date(modelData.next.ms), "ddd d MMM") : "")
                  color: page.dim
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.caption)
                }
              }

              // The month the rows under it fall in — the separation the
              // eye needs in a list that runs on.
              Text {
                visible: dashRow.kind === "month"
                anchors.left: parent.left
                y: 0
                textFormat: Text.PlainText
                text: dashRow.kind === "month" ? modelData.text.toUpperCase() : ""
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
                font.letterSpacing: 0.8
              }

              // The box, exactly as the note draws one: open is an
              // outline, done is filled with a tick, cancelled is grey
              // with a dash.
              Rectangle {
                id: box
                readonly property int size: Math.round(page.textSize * 0.72)
                visible: dashRow.boxed
                x: 0
                y: Math.round((inner.lineH - size) / 2)
                width: size
                height: size
                radius: Math.max(2, Math.round(Style.cornerRadius / 2))
                readonly property color shut: dashRow.cancelled ? page.dim : pal.green
                color: dashRow.done && dashRow.author === "" ? shut : "transparent"
                border.width: dashRow.done || dashRow.author !== "" ? 0 : Math.max(1, Math.round(page.textSize * 0.08))
                readonly property color edge: boxArea.containsMouse && page.handOn ? page.accent : dashRow.late ? page.urgent : page.dim
                border.color: edge

                // The agent's: a diamond. Made together: the seal.
                Rectangle {
                  visible: dashRow.author === "agent"
                  anchors.centerIn: parent
                  width: Math.round(box.size * 0.74)
                  height: width
                  rotation: 45
                  radius: Math.max(1, Math.round(Style.cornerRadius / 2))
                  color: dashRow.done ? box.shut : "transparent"
                  border.width: dashRow.done ? 0 : Math.max(1, Math.round(page.textSize * 0.08))
                  border.color: box.edge
                }
                LogoMark {
                  visible: dashRow.author === "together"
                  anchors.centerIn: parent
                  width: Math.round(box.size * 1.12)
                  height: width
                  outline: !dashRow.done
                  strokePx: Math.max(1, Math.round(page.textSize * 0.08))
                  color: dashRow.done ? box.shut : box.edge
                }
                // The outline gives way as the fill comes in, never
                // before: the box is never empty mid-tick.
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.width { NumberAnimation { duration: 140 } }

                Text {
                  anchors.centerIn: parent
                  opacity: dashRow.done ? 1 : 0
                  scale: dashRow.done ? 1 : 0.4
                  // Scaled as it pops in (and with its box): Qt's own
                  // glyphs stay sharp through it where a system's blur
                  // (windows/longhand_host.py, NativeTextRendering).
                  renderType: Text.QtRendering
                  Behavior on opacity { NumberAnimation { duration: 160 } }
                  Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                  textFormat: Text.PlainText
                  text: dashRow.cancelled ? "–" : "✓"
                  color: page.background
                  font.family: page.fontFamily
                  font.pixelSize: Math.round(box.size * (dashRow.author === "" ? 0.85 : 0.62))
                  font.styleName: "Bold"     // the face's own cut; font.bold beside it, Qt emboldens it again
                }

                MouseArea {
                  id: boxArea
                  anchors.fill: parent
                  anchors.margins: -page.sp(6)
                  cursorShape: Qt.PointingHandCursor
                  hoverEnabled: true
                  onClicked: { dashKeys.forceActiveFocus(); dash.pointAt(dashRow.index); page.tickFocused() }
                  // Who made it, said where its mark is (2026-12-09; docs/agent.md,
                  // "Who made it": the diamond and the seal said nothing).
                  Tip { host: page; shown: parent.containsMouse
                        text: page.tips((dashRow.author === "agent" ? [["◇ The agent's: it wrote this box; the words are as it wrote them", ""]]
                                         : dashRow.author === "together" ? [["Written together: the agent's box, in your words now", ""]] : [])
                                        .concat([["Done (again: not done)", "dashDone"]])) }
                }
              }

              // The priority, beside the box rather than in the words.
              Text {
                id: prioMark
                visible: text !== ""
                anchors.left: box.right
                anchors.leftMargin: page.sp(5)
                y: Math.round((inner.lineH - implicitHeight) / 2)
                textFormat: Text.PlainText
                text: Say.taskMark(dashRow.line)
                color: dashRow.line && dashRow.line.priority >= 1 ? page.accent : page.faint
                font.family: page.fontFamily
                font.pixelSize: page.fs(Style.font.caption)
              }

              // Its course, short, in a column of its own before the dates.
              Text {
                id: courseTag
                visible: dashRow.boxed
                anchors.right: parent.right
                anchors.rightMargin: Math.max(dash.pillCol, pills.width) + page.sp(12)
                width: dash.courseCol
                elide: Text.ElideRight
                y: Math.round((inner.lineH - implicitHeight) / 2)
                textFormat: Text.PlainText
                text: dashRow.line && dashRow.line.project ? dashRow.line.project
                  : dashRow.deadline && dashRow.deadline.project ? dashRow.deadline.project : ""
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }

              Row {
                id: pills
                anchors.right: parent.right
                y: Math.round((inner.lineH - height) / 2)
                spacing: page.sp(6)
                Repeater {
                  model: dash.weekPills(dashRow.modelData, page.pillsFor(dashRow.modelData))
                  Rectangle {
                    id: pill
                    required property var modelData
                    readonly property bool filled: modelData.tone === "do"
                    // A day's pill is the row's reschedule, as its key; the
                    // raised row's "dismiss" dismisses it (2026-11-25, the
                    // mouse pass). A time estimate is only read.
                    readonly property bool acts: ["do", "due", "late", "act"].indexOf(modelData.tone) >= 0
                    readonly property bool lit: pillArea.containsMouse && page.handOn
                    readonly property color tint: lit ? page.accent : modelData.tone === "late" ? page.urgent
                      : modelData.tone === "done" ? page.faint : page.dim
                    width: pillText.implicitWidth + Math.round(page.textSize * 0.9)
                    height: pillText.implicitHeight + Math.round(page.textSize * 0.25)
                    radius: Style.cornerRadius
                    color: filled ? page.selectedFill : "transparent"
                    border.width: filled ? 0 : 1
                    border.color: lit ? page.accent : modelData.tone === "late" ? page.urgent : page.faint
                    Text {
                      id: pillText
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: modelData.text
                      color: parent.tint
                      font.family: page.fontFamily
                      font.styleName: page.fontStyle
                      font.pixelSize: Math.round(page.textSize * 0.78)
                    }
                    MouseArea {
                      id: pillArea
                      anchors.fill: parent
                      anchors.margins: -page.sp(3)
                      enabled: pill.acts
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        dashKeys.forceActiveFocus()
                        dash.pointAt(dashRow.index)
                        if (pill.modelData.tone === "act") page.activateTask()
                        else page.startDashWhen()
                      }
                      Tip {
                        host: page
                        shown: parent.containsMouse
                        // Its date is where it was given, in the note; a click
                        // gives the day to work on it, which is what it says.
                        text: pill.modelData.tone === "act" ? page.tip("Dismiss it", "dashOpen")
                          : pill.modelData.tone === "do" ? page.tip("Another day to work on it", "dashWhen")
                          : page.tip("A day to work on it (the date it is due stays)", "dashWhen")
                        act: pill.modelData.tone === "act" ? "dashOpen" : "dashWhen"
                      }
                    }
                  }
                }
              }

              // Ctrl held on the row the keys are on (docs/hints.md, F):
              // done on its box, rename by its words, when by its day.
              KeyBadge {
                host: page
                act: "dashDone"
                place: dashRow.hot && dashRow.boxed
                anchors.bottom: box.top
                anchors.bottomMargin: page.sp(3)
                anchors.horizontalCenter: box.horizontalCenter
              }
              KeyBadge {
                host: page
                act: "dashRename"
                words: "rename"
                place: dashRow.hot && (dashRow.kind === "task" || (dashRow.kind === "deadline" && !dashRow.cancelled))
                x: Math.min(texts.x + titleText.contentWidth + page.sp(10), pills.x - width - page.sp(10))
                y: texts.y + Math.round((titleText.font.pixelSize * 1.3 - height) / 2)
              }
              KeyBadge {
                host: page
                act: "dashWhen"
                words: "when"
                place: dashRow.hot && !!dashRow.line && !dashRow.done
                anchors.top: pills.bottom
                anchors.topMargin: page.sp(4)
                anchors.right: pills.right
              }

              Column {
                id: texts
                anchors.left: parent.left
                anchors.right: courseTag.visible ? courseTag.left : pills.left
                anchors.rightMargin: page.sp(12)
                anchors.leftMargin: (dashRow.boxed
                  ? box.size + page.sp(10) + (prioMark.visible ? prioMark.implicitWidth + page.sp(5) : 0)
                  : 0) + (rowLock.visible ? rowLock.width + page.sp(7) : 0)
                anchors.top: parent.top
                spacing: page.sp(3)

                // A private box (in a private block, on a private day, or
                // before the horizon): yours on the dashboard, with a lock,
                // and nothing of the agent's offered on it (2026-10-27).
                LockMark {
                  id: rowLock
                  parent: texts.parent
                  visible: !!(dashRow.task && dashRow.task.private)
                  x: texts.x - width - page.sp(7)
                  y: texts.y + Math.round((titleText.font.pixelSize * 1.3 - height) / 2)
                  width: page.sp(9)
                  color: page.magenta
                  MouseArea {
                    anchors.fill: parent
                    anchors.margins: -page.sp(4)
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    Tip { host: page; shown: parent.containsMouse; text: "Private: the agent sees nothing of it, and offers nothing on it" }
                  }
                }

                Text {
                  id: titleText
                  width: parent.width
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  maximumLineCount: 1
                  wrapMode: Text.WordWrap
                  text: dashRow.kind === "proposal" || dashRow.kind === "told" ? Say.sayAsk(modelData.item, !!modelData.nested)
                    : dashRow.kind === "question" ? modelData.item.question
                    : dashRow.kind === "raised"
                      ? (modelData.item.kind === "suggestion" ? "◇ " : "· ") + modelData.item.text
                    : dashRow.kind === "deadline" ? modelData.deadline.title
                    : dashRow.kind === "task" ? Say.taskTitle(modelData.task)
                    : " "
                  color: dashRow.isHead ? "transparent"
                    : dashRow.task && dashRow.task.away ? page.dim
                    : dashRow.done ? page.dim
                    : dashRow.late ? page.urgent : page.foreground
                  Behavior on color { ColorAnimation { duration: 300 } }
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.body)
                  // How wide each line is as laid out, for the strike: the
                  // widths gathered as the lines come, kept once the last is.
                  property var lineWidths: []
                  property var laying: []
                  // The row's own: the dashboard's outlives a row taken away (Later.qml).
                  Later { id: widthsLater }
                  onLineLaidOut: function (line) {
                    if (line.number === 0) laying = []
                    laying[line.number] = line.implicitWidth
                    if (line.isLast) {
                      var got = laying.slice()
                      widthsLater.call(function () { if (String(got) !== String(titleText.lineWidths)) titleText.lineWidths = got })
                    }
                  }

                  // Struck through, drawn rather than the font's, so a
                  // tick can draw it left to right (tickAnim) — every line
                  // of it, one after the other (2026-11-27: a title on two
                  // lines was struck on its first alone).
                  Item {
                    id: strike
                    // The row just ticked starts unstruck; its tick draws it.
                    property real progress: dashRow.done && page.justTicked !== dashRow.rowKey ? 1 : 0
                    visible: dashRow.boxed && progress > 0
                    anchors.fill: parent
                    readonly property int lines: Math.max(1, titleText.lineCount)
                    Repeater {
                      model: strike.lines
                      Rectangle {
                        required property int index
                        readonly property real full: Math.min(titleText.width,
                          titleText.lineWidths[index] !== undefined ? titleText.lineWidths[index] : titleText.contentWidth)
                        readonly property real share: Math.max(0, Math.min(1, strike.progress * strike.lines - index))
                        x: 0
                        y: Math.round(titleText.height / strike.lines * (index + 0.5)) - 1
                        height: Math.max(1, Math.round(page.textSize * 0.07))
                        width: full * share
                        color: page.dim
                      }
                    }
                  }
                }

                // The reason line; what the agent proposed since the
                // dashboard was last left says so first, in the accent.
                // A box's place is said in the foot for the row the keys are
                // on; what the agent proposed or raised keeps its reason here.
                Row {
                  visible: (freshMark.visible || cardMark.visible || caption.text !== "")
                           && !((dashRow.kind === "task" || dashRow.kind === "deadline") && !cardMark.visible)
                  width: parent.width
                  spacing: page.sp(8)

                  Text {
                    id: freshMark
                    visible: dashRow.fresh
                    textFormat: Text.PlainText
                    text: "new"
                    color: page.accent
                    font.family: page.fontFamily
                    font.styleName: page.fontStyle
                    font.pixelSize: page.fs(Style.font.caption)
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: page.sp(1)
                  }

                  // A card its chat made that waits for the person
                  // (2026-11-03): said on the row, so a proposal is never
                  // only in a conversation nobody opens.
                  Text {
                    id: cardMark
                    visible: !!dashRow.chat && dashRow.chat.cards > 0
                    textFormat: Text.PlainText
                    // "proposal", the dashboard's word (2026-12-09: "card"
                    // was the page's word for how one is drawn).
                    text: visible ? "◇ " + dashRow.chat.cards + (dashRow.chat.cards === 1 ? " proposal" : " proposals")
                      + " in its chat · " + page.keyName("dashTalk") : ""
                    color: page.accent
                    font.family: page.fontFamily
                    font.styleName: page.fontStyle
                    font.pixelSize: page.fs(Style.font.caption)
                  }

                  Text {
                    id: caption
                    width: parent.width - (freshMark.visible ? freshMark.implicitWidth + parent.spacing : 0)
                      - (cardMark.visible ? cardMark.implicitWidth + parent.spacing : 0)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: dashRow.kind === "proposal" || dashRow.kind === "told" ? (modelData.item.why || "")
                      : dashRow.kind === "question" ? "recommended: " + modelData.item.recommended
                      : dashRow.kind === "task" ? Say.taskWhere(modelData.task, modelData.under, page.allProjects)
                      : dashRow.kind === "deadline" ? page.deadlineWhere(modelData.deadline)
                      : dashRow.kind === "raised" ? (modelData.item.evidence || "")
                      : ""
                    color: page.faint
                    font.family: page.fontFamily
                    font.styleName: page.fontStyle
                    font.pixelSize: page.fs(Style.font.caption)
                  }
                }

                // Where its chat left off, on every row that has one, never
                // only the selected one (2026-11-13): the agent's last word
                // (◇, as its marks are), or yours. One line, so a long or
                // many-lined turn never makes the row taller.
                Text {
                  visible: !!dashRow.chat && !!page.chatLeads[dashRow.rowId]
                  width: parent.width
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  maximumLineCount: 1
                  text: visible ? (dashRow.chat.role === "agent" ? "◇ " : "you: ") + page.sayChat(dashRow.chat.text, dashRow.modelData) : ""
                  color: dashRow.chatState === "unread" ? page.foreground : page.dim
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.caption)
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              enabled: !dashRow.isHead
              // The right button: the row's menu, what its keys do (Page.dashMenu).
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              hoverEnabled: true
              cursorShape: dashRow.acts ? Qt.PointingHandCursor : Qt.ArrowCursor
              onPressed: function (mouse) { if (mouse.button === Qt.RightButton) page.dashMenu(index, parent, mouse.x, mouse.y) }
              onClicked: function (mouse) {
                if (mouse.button !== Qt.LeftButton) return
                dashKeys.forceActiveFocus()
                dash.pointAt(index)
                // A raised row only comes under the keys: dismissing it is
                // its own word, or Enter (2026-11-25, the mouse pass).
                if (dashRow.kind !== "raised") page.openFocused()
              }
              Tip {
                host: page
                readonly property string kind: dashRow.modelData.kind
                shown: parent.containsMouse && (kind === "task" || kind === "deadline" || kind === "raised"
                                                  || kind === "proposal" || kind === "question" || kind === "told" || (kind === "band" && dashRow.acts))
                // The four a row is most used for, then the sheet for the rest
                // (2026-10-30, the canvas's keycaps: ten lines hid the list).
                // A title cut at the row's end, whole first (2026-12-09).
                text: (titleText.truncated && kind !== "band" ? titleText.text.replace(/ {3,}/g, "  ") + "\n—\n" : "") + keysTip
                readonly property string keysTip: kind === "task" ? page.tips((dashRow.chatCan ? [["Open task", "dashOpen"], ["Go to its line", "dashLine"]] : [["Go to its line", "dashOpen"]])
                                                  .concat([["Done", "dashDone"], ["Reschedule", "dashWhen"], ["—"], ["Every key here", "keysHere"]]))
                  : kind === "deadline" ? page.tips((dashRow.deadline && dashRow.deadline.link === "" ? [["Write it into today's note", "dashOpen"]]
                                                     : dashRow.chatCan ? [["Open task", "dashOpen"], ["Go to its line", "dashLine"]]
                                                     : [["Go to its line", "dashOpen"]])
                                                    .concat([["Done", "dashDone"]])
                                                    .concat(dashRow.line ? [["The day to work on it", "dashWhen"]] : [])
                                                    .concat([["—"], ["Every key here", "keysHere"]]))
                  : kind === "told" ? page.tips([["Keep it", "dashDone"], ["Undo it", "dashDrop"], ["Chat about it", "dashOpen"]])
                  : kind === "proposal" && dashRow.modelData.item.kind === "file"
                    ? page.tips([["File it: moved from Downloads into the course's documents", "dashDone"], ["Decline", "dashDrop"], ["Open it first", "dashOpen"]])
                  : kind === "proposal" ? page.tips([["Accept", "dashDone"], ["Decline", "dashDrop"], ["Chat about it", "dashOpen"]])
                  : kind === "question" ? page.tips([["Accept the recommended answer", "dashDone"], ["Chat about it: answer in your words, or ask back", "dashOpen"], ["Decline", "dashDrop"]])
                  : kind === "band" && dashRow.modelData.aside
                    ? page.tip(dashRow.modelData.open ? "Fold it again" : dashRow.modelData.id === "shelf" ? "Show what is set aside" : "Show what waits for a grade", "dashOpen")
                  : kind === "band" && dashRow.modelData.forced ? "Open while the list is narrowed · " + page.keyName("dashAll") + " shows all"
                  : kind === "band" ? page.tips([[dashRow.modelData.open ? "Fold it" : "Open it", "dashOpen"], ["Collapse every band", "dashFoldAll"],
                                                 ["Expand every band", "dashUnfoldAll"]])
                  : page.tip("Dismiss it (or its own word, on the right)", "dashOpen")
              }
              z: -1
            }
          }
        }

      }
    }

    Item {
      id: dashFoot
      x: dash.headX
      width: dash.headW
      anchors.bottom: parent.bottom
      height: Math.max(dashWhenRow.implicitHeight, dashStatus.visible ? dashStatus.implicitHeight : dashHint.implicitHeight)

      // Passing status/errors while on the dashboard (statusText in sheet is
      // hidden whenever dashOpen is true).
      Text {
        id: dashStatus
        anchors.left: parent.left
        anchors.leftMargin: page.sp(10)
        anchors.right: parent.right
        anchors.rightMargin: page.sp(10)
        visible: !page.dashWhenFor && page.status !== ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: page.status
        color: page.accent
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.NoButton
          Tip { host: page; shown: parent.containsMouse && dashStatus.truncated; text: page.status }
        }
      }

      // Where the row the keys are on was written (its course, its heading,
      // when): each row said it on a second line until 2026-12-01; one line
      // a row now, it is said here, for the one row it is about.
      Text {
        id: dashPlace
        readonly property var row: page.taskRows[page.taskFocus] || null
        visible: dashHint.visible && dashHint.plain && text !== ""
        anchors.left: parent.left
        anchors.leftMargin: page.sp(10)
        anchors.right: checkinDoor.visible ? checkinDoor.left : dashHint.left
        anchors.rightMargin: page.sp(18)
        anchors.baseline: dashHint.baseline
        elide: Text.ElideRight
        textFormat: Text.PlainText
        // A document to file: where it is and what it is (page.placeOf).
        text: page.placeOf(row)
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }

      Text {
        id: dashHint
        // The list's own keys, short, at the right; the strip's, whole.
        readonly property bool plain: !page.stripOpen && page.stripAt < 0
        readonly property string viewBit: page.dashOrder === "week" ? page.keyName("dashBoard") + " board"
          : page.dashOrder === "board" ? page.keyName("dashWeek") + " week"
          : page.keyName("dashWeek") + " week  ·  " + page.keyName("dashBoard") + " board"
        readonly property string coreKeys: page.keyName("dashOpen") + " open  ·  " + page.keyName("dashDone") + " done  ·  "
          + viewBit + "  ·  " + page.keyName("keysHere") + " keys"
        readonly property string fullKeys: page.keyName("dashOpen") + " open  ·  " + page.keyName("dashLine") + " its line  ·  "
          + page.keyName("dashDone") + " done  ·  " + viewBit + "  ·  " + page.keyName("keysHere") + " keys"
        readonly property bool showLineKey: dashFoot.width >= page.sp(520)
        readonly property bool showCheckin: page.checkinDue && dashFoot.width >= page.sp(820)
        anchors.left: plain ? undefined : parent.left
        anchors.leftMargin: plain ? 0 : page.sp(10)
        anchors.right: parent.right
        anchors.rightMargin: page.sp(10)
        width: plain ? Math.min(implicitWidth, Math.max(page.sp(160), parent.width - page.sp(20))) : undefined
        horizontalAlignment: plain ? Text.AlignRight : Text.AlignLeft
        visible: !page.dashWhenFor && !page.ctrlShown && page.status === ""   // Ctrl held: its strip says it
        textFormat: Text.PlainText
        wrapMode: plain ? Text.NoWrap : Text.WordWrap
        elide: plain ? Text.ElideLeft : Text.ElideNone
        text: page.stripOpen
          ? page.keyName("stripUp") + page.keyName("stripDown") + " move · " + page.keyName("stripAdd") + " add a course · "
            + page.keyName("stripUnfold") + " only this one · " + page.keyName("dashCourse") + "… a course · typing searches · "
            + page.keyName("stripClear") + " fold"
          : page.stripAt === 0
          ? "type words, or a #tag · " + page.keyName("stripNext") + " the courses · " + page.keyName("stripDown") + " the list · "
            + page.keyName("stripClear") + " clear"
          : page.stripAt > 0
          ? page.keyName("stripPrev") + page.keyName("stripNext") + (page.stripPinned ? " move · " + page.keyName("stripAdd") + " adds or takes out · "
                                                                                    : " pick (shown at once) · " + page.keyName("stripAdd") + " keep it, to add another · ")
            + page.keyName("stripUnfold") + " unfold · " + page.keyName("stripDown") + " the list · " + page.keyName("dashOrder") + " order · "
            + page.keyName("stripClear") + " clear"
          // On the board, on what the agent asks: its peek's key first.
          : page.dashOrder === "board" && page.isAsk(page.taskRows[page.taskFocus]) && !page.askPeek
          ? page.keyName("dashFollow") + " see it whole  ·  " + page.keyName("dashDone") + " accept  ·  " + page.keyName("dashDrop") + " decline  ·  "
            + viewBit + "  ·  " + page.keyName("keysHere") + " keys"
          // The few keys the list is worked with, never clipped mid-key.
          : (showLineKey ? fullKeys : coreKeys)
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }

      // The weekly check-in, while it is due: a door of its own beside the
      // keys, a click or its key (2026-12-09: it was words in the keys'
      // line, no click, and gone under 820 px; shorter now where narrow).
      Text {
        id: checkinDoor
        visible: dashHint.visible && dashHint.plain && page.checkinDue
        anchors.right: dashHint.left
        anchors.rightMargin: page.sp(18)
        anchors.baseline: dashHint.baseline
        textFormat: Text.PlainText
        text: (dashHint.showCheckin ? "how does Longhand feel this week?" : dashFoot.width >= page.sp(520) ? "this week's check-in" : "check-in")
          + "  " + page.keyName("dashCheckin")
        color: checkinArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        MouseArea {
          id: checkinArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.openCheckin(true)
          Tip { host: page; act: "dashCheckin"; shown: parent.containsMouse; text: page.tip("How Longhand felt this week: one minute, seven lines", "dashCheckin") }
        }
      }

      Row {
        id: dashWhenRow
        anchors.left: parent.left
        anchors.right: parent.right
        visible: !!page.dashWhenFor && !page.cardOpen   // a card's field is its own (TaskCard.qml)
        spacing: page.sp(8)

        // What the field is for, shortened to leave the field and what it
        // reads room (2026-11-27: a long title pushed both off the edge).
        Text {
          id: dashWhenLabel
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, Math.round(dashWhenRow.width * 0.4))
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: !page.dashWhenFor ? ""
            : page.dashFieldKind === "add" ? "a task, into today's note" + (page.dashLens.length === 1 && page.dashLens[0] !== "" ? " · #" + page.dashLens[0] : "")
            : page.dashFieldKind === "rename" ? "rename"
            : page.dashFieldKind === "grade" ? "grade · " + page.dashWhenFor.deadline.title
            : "do on · " + Say.taskTitle(page.dashWhenFor)
          color: page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        TextField {
          FieldMenu { page: dash.page; field: parent }
          id: dashWhenField
          width: Math.min(page.dashFieldKind === "rename" || page.dashFieldKind === "add" ? page.sp(460) : page.sp(220),
                          Math.max(page.sp(120), dashWhenRow.width - dashWhenLabel.width - dashWhenRow.spacing
                                   - (dashWhenPreview.visible ? dashWhenPreview.implicitWidth + dashWhenRow.spacing : 0)
                                   - (quickDays.visible ? quickDays.implicitWidth + dashWhenRow.spacing : 0)))
          placeholderText: page.dashFieldKind === "add" ? "its words"
            : page.dashFieldKind === "rename" ? "its words"
            : page.dashFieldKind === "grade" ? "7.5, A-… · empty clears"
            : "friday, tomorrow, 20 oct…"
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
          foreground: page.foreground
          onTextChanged: page.dashWhenText = text
          // The global keys first, as in every box (it was the one box
          // without them until 2026-10-23).
          Keys.onPressed: function (event) { if (page.anywhereKey(event)) event.accepted = true }
          Keys.onReturnPressed: function (event) { event.accepted = true; page.commitDashWhen() }
          Keys.onEnterPressed: function (event) { event.accepted = true; page.commitDashWhen() }
          Keys.onEscapePressed: function (event) { event.accepted = true; page.dashWhenFor = null; page.dashWhenText = "" }
        }

        Text {
          id: dashWhenPreview
          readonly property var parsed: page.dashFieldKind === "when" && dashWhenField.text.trim() !== ""
            ? Dates.read(dashWhenField.text.trim(), new Date()) : null
          // What Enter would write, or why it did not: the line under the
          // list is the field's while it is open, so a hint there is unseen.
          visible: page.dashWhenError !== "" || (page.dashFieldKind === "when" && dashWhenField.text.trim() !== "")
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: page.dashWhenError !== "" ? page.dashWhenError
            : parsed ? "→ " + Qt.formatDate(new Date(parsed.ms), "ddd d MMM") : "not a date"
          color: parsed && page.dashWhenError === "" ? page.dim : page.urgent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        // The days asked for most, one click each (2026-12-09), for the
        // hand on the mouse; the keys type them ("tom", Enter).
        Row {
          id: quickDays
          visible: page.dashFieldKind === "when" && (dashWhenField.text.trim() === "" || dashWhenField.text === page.dashFieldStart) && page.handOn
          anchors.verticalCenter: parent.verticalCenter
          spacing: page.sp(10)
          Repeater {
            model: ["today", "tomorrow", "next week"]
            Text {
              required property string modelData
              textFormat: Text.PlainText
              text: modelData
              color: quickArea.containsMouse ? page.accent : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
              font.underline: quickArea.containsMouse
              MouseArea {
                id: quickArea
                anchors.fill: parent
                anchors.margins: -page.sp(3)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { dashWhenField.text = modelData; page.dashWhenText = modelData; page.commitDashWhen() }
              }
            }
          }
        }
      }

      Connections {
        target: page
        function onDashWhenForChanged() {
          // A task's card open: the field is the card's (TaskCard.qml).
          if (page.cardOpen) return
          if (page.dashWhenFor) { dashWhenField.text = page.dashFieldStart; dashWhenField.forceActiveFocus(); dashWhenField.selectAll() }
          else if (page.dashOpen) dashKeys.forceActiveFocus()
        }
      }
    }
  }
}
