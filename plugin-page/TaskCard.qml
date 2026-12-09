import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui
import "Dates.js" as Dates
import "Links.js" as Links
import "Task.js" as Task
import "Say.js" as Say

// A task's card (2026-12-01; docs/explorations/task-card): one window over
// the darkened page, on the larger side and always in the same place,
// whatever it is over. It is where a task is looked at and talked about:
// its words, where it was written, what the note says under it, its
// fields at the right (due, do on, priority, project, how long), and its
// own conversation.
//
// The conversation is the margin's, drawn in the place this card keeps for
// it (`chatRect`; Margin.qml, `inCard`), so its turns, its box, its cards
// and its keys are the ones a task's chat always had. The right pane stays
// today's chat, under the dark like the rest.
//
// The keys are the dashboard's own, on the card's task (Page.cardKey): the
// fields are walked with ↑↓ and changed with Enter or their own key, said
// beside each while the keys or the mouse are on it; N writes a line under
// the task, into its note (the person's words live only in markdown); Tab
// or C goes into the chat, Shift+Tab back; Esc leaves, from anywhere in it. A click
// outside leaves too. `page` is the page.
//
// A document of its shelf, opened, turns the card into that file
// (2026-12-02, the student: "it looks like a task when it should look like
// a file"): its name where the task's words were, a way back to the task
// under it, its words drawn by the note's own editor, read-only (the
// theme's headings, lists, code and links; words selected and copied as in
// a note), and its versions at the right where the task's fields were.
Item {
  id: card
  required property Item page
  property alias keysRef: keysCatch
  // The field open now: the task's words in place of its title (rename),
  // else the one box over a date, a line or a link.
  readonly property Item fieldRef: card.editKind === "rename" ? renameField : field
  property alias linkListRef: linkList
  property alias titleRef: title
  property alias crumbRef: crumb
  readonly property var t: page.cardTask
  readonly property var now: new Date(page.dashNow)
  // As its row says it, this frame (page.rowShut): a box bound to a
  // deadline is ticked on the deadline's row (2026-12-02).
  readonly property var row: t ? { kind: "task", task: t } : null
  readonly property bool shut: page.rowShut(row)
  readonly property bool dropped: shut && page.rowDropped(row)
  readonly property bool late: page.rowLate(row)
  readonly property var details: page.talkData && page.talkData.details ? page.talkData.details : []
  readonly property int prio: {
    if (!t) return 0
    var asked = page.pendingPrio[page.taskKey(t.date, Task.wordsOf(t.text))]
    return asked !== undefined ? asked : (t.priority || 0)
  }
  // Its project by its whole name, its #tag after it (2026-12-01, the
  // student: "seems easier to understand"); the tag alone when the name
  // says no more than the tag does.
  readonly property string projectSaid: {
    if (!t || !t.project) return ""
    var name = ""
    for (var i = 0; i < page.allProjects.length; i++) if (page.allProjects[i].tag === t.project) name = String(page.allProjects[i].name || "")
    return name !== "" && name.toLowerCase() !== String(t.project).toLowerCase() ? name + "  ·  #" + t.project : "#" + t.project
  }
  readonly property var prioWords: ({ "3": "▲▲ highest", "2": "▲ high", "1": "△ medium", "0": "", "-1": "▽ low", "-2": "▽▽ lowest" })
  // The fields, in Page.cardFields' order. `act`: the key that changes it;
  // none, `held` says where it is changed instead (2026-12-09: Project,
  // Takes and a deadline's Due looked like buttons, and only said no).
  readonly property var rows: !t ? [] : [
    { id: "due", label: "Due", value: t.due ? Say.sayDate(t.due, card.now) : "", none: "no due date",
      tone: card.late ? "late" : t.due ? "due" : "", act: t.anchor > 0 ? "" : "cardDue",
      held: t.anchor > 0 ? "A deadline: its date is changed on its line" : "" },
    { id: "when", label: "Do on", value: t.when ? Say.sayDo(t.when, card.now).replace(/^do /, "") + (page.agentDates[t.key] === t.when ? " ◇" : "") : "",
      none: "no day yet", tone: "", act: "dashWhen" },
    { id: "prio", label: "Priority", value: card.prioWords[String(card.prio)] || "", none: "none",
      tone: card.prio >= 1 ? "due" : "", act: "dashPriority" },
    { id: "project", label: "Project", value: card.projectSaid, none: "none", tone: "", act: "",
      held: t.project ? "The #tag on its line, or the heading over it: changed there" : "A #tag on its line gives it one" },
    { id: "est", label: "Takes", value: t.est || "", none: "not said", tone: "", act: "",
      held: "Written on its line, as [est:: 2h]: changed there" }
  ]
  // What the card holds beside its fields, in the order the keys walk it:
  // the links on the task's line and under it (the student's own), the
  // documents made for it and for its series (the agent's, agent/shelf.py),
  // what the series' other tasks were given, and those tasks themselves.
  readonly property var shelf: page.talkData && page.talkData.shelf ? page.talkData.shelf : ({ task: [], series: [], name: "", links: [] })
  readonly property var series: page.talkData && page.talkData.series ? page.talkData.series : null
  function linksIn(lines, date, from, seen) {
    var out = []
    for (var i = 0; i < lines.length; i++) {
      var found = Links.inLine(lines[i])
      for (var k = 0; k < found.length; k++) {
        var l = found[k]
        if (l.url === "" && l.target === "") continue
        var key = (l.url || l.target).toLowerCase()
        if (seen[key]) continue
        seen[key] = true
        var inner = String(lines[i]).substring(l.inner[0], l.inner[1])
        out.push({ kind: "link", link: l, say: inner !== "" ? inner : (l.url || l.target), date: date, from: from })
      }
    }
    return out
  }
  // A link the agent added in this card (2026-12-03: it acts here without
  // asking), kept on its shelf, never in the note: drawn as the note's are,
  // marked as the agent's, and taken off with Del.
  function agentLinks(have, seen) {
    var out = []
    for (var i = 0; i < have.length; i++) {
      var x = have[i]
      var to = String(x.to || "")
      if (to === "") continue
      var web = /^[a-z][a-z0-9+.-]*:\/\//i.test(to)
      var l = { kind: web ? "md" : "wiki", target: web ? "" : to, heading: "", url: web ? to : "" }
      var key = (l.url || l.target).toLowerCase()
      if (seen[key]) continue
      seen[key] = true
      out.push({ kind: "link", link: l, say: x.say || to, date: "", from: "", agent: true, scope: x.scope, to: to, shelf: x.shelf })
    }
    return out
  }
  readonly property var groups: {
    var seen = {}
    var own = t ? card.linksIn([t.text || ""].concat(card.details), t.date, "", seen) : []
    own = own.concat(card.agentLinks(card.shelf.links || [], seen))
    // The documents together, the series' after the task's own (2026-12-02:
    // the series' one stood among its tasks, and read as one of them).
    var docs = (card.shelf.task || []).concat(card.shelf.series || []).map(function (d) { return { kind: "doc", doc: d, say: d.title } })
    var shared = []
    var others = card.series ? card.series.others || [] : []
    for (var i = 0; i < others.length; i++) shared = shared.concat(card.linksIn(others[i].links || [], others[i].date, others[i].title, seen))
    var earlier = others.slice(0, 5).map(function (o) { return { kind: "task", title: o.title, date: o.date, line: o.line, shut: page.rowShut(page.boxRow(o, o.date)), say: o.title } })
    var out = []
    if (docs.length > 0) out.push({ head: "Documents", items: docs })
    if (own.length > 0) out.push({ head: "Links", items: own })
    if (shared.length > 0 || earlier.length > 0) out.push({ head: "Every “" + card.seriesName + "”", items: shared.concat(earlier) })
    return out
  }
  readonly property var items: {
    var out = []
    for (var g = 0; g < card.groups.length; g++) out = out.concat(card.groups[g].items)
    return out
  }
  // The same, with its headings, as the side draws it: { head } or { item, at }.
  readonly property var sideRows: {
    var out = [], at = 0
    for (var g = 0; g < card.groups.length; g++) {
      out.push({ head: card.groups[g].head })
      for (var i = 0; i < card.groups[g].items.length; i++) out.push({ item: card.groups[g].items[i], at: at++ })
    }
    return out
  }
  // A link being picked (L): the notes and papers named like the words typed.
  property int linkAt: 0
  readonly property var linkMatches: {
    if (card.editKind !== "link") return []
    var q = String(page.dashWhenText).toLowerCase().split(/\s+/).filter(function (w) { return w !== "" })
    var out = []
    for (var i = 0; i < page.refFiles.length && out.length < 7 && q.length > 0; i++) {
      var f = page.refFiles[i]
      var hay = (String(f.name || "") + " " + String(f.rel || "")).toLowerCase()
      if (q.every(function (w) { return hay.indexOf(w) >= 0 })) out.push(f)
    }
    return out
  }
  readonly property var linkPick: card.linkMatches.length > 0 ? card.linkMatches[Math.min(card.linkAt, card.linkMatches.length - 1)] : null
  // A document read in the card.
  readonly property var doc: page.cardDoc
  readonly property var docVersion: {
    if (!card.doc) return null
    for (var i = 0; i < card.doc.versions.length; i++) if (card.doc.versions[i].n === card.doc.n) return card.doc.versions[i]
    return null
  }
  readonly property int docNewest: card.doc && card.doc.versions.length > 0 ? card.doc.versions[card.doc.versions.length - 1].n : 0
  readonly property bool docNow: !!card.doc && (card.doc.hand ? card.doc.n === 0 : card.doc.n === card.docNewest)
  readonly property var docVersions: {
    if (!card.doc) return []
    var vs = card.doc.versions.slice().reverse()
    if (card.doc.hand) vs = [{ n: 0, at: "", who: "you", why: "changed by hand", added: 0, removed: 0 }].concat(vs)
    return vs
  }
  // The shelf's own word on it: the task's or the series', changed by hand since.
  readonly property var docEntry: {
    if (!card.doc) return null
    var all = (card.shelf.task || []).concat(card.shelf.series || [])
    for (var i = 0; i < all.length; i++) if (all[i].rel === card.doc.rel) return all[i]
    return null
  }
  readonly property string seriesName: card.series && card.series.name ? card.series.name : card.shelf.name || ""
  // Its words, drawn by the note's editor (docLoader), and whether the
  // keys are in them (a click there: a cursor, a selection).
  readonly property Item docEd: docLoader.item
  readonly property bool docKeys: !!card.docEd && card.docEd.hasFocus
  function showDoc() {
    var ed = card.docEd
    if (!ed || !card.doc) return
    ed.load(String(card.doc.text).replace(/\n+$/, ""))
    ed.setCursor(0, false)
    docFlick.contentY = 0
  }
  onDocChanged: card.showDoc()
  // The words selected in it onto the clipboard, or (none, or `whole`) all
  // of it, as markdown: "some", "all", or "" with no document.
  function copyDoc(whole) {
    var ed = card.docEd
    if (!ed || !card.doc) return ""
    var span = whole ? null : ed.selectedSpan()
    ed.copyText(span ? ed.text.slice(span.a, span.b) : String(card.doc.text))
    return span ? "some" : "all"
  }
  function scrollDoc(dir, whole) {
    var step = whole ? Math.round(docFlick.height * 0.85) : page.sp(60)
    docFlick.contentY = Math.max(0, Math.min(Math.max(0, docFlick.contentHeight - docFlick.height), docFlick.contentY + dir * step))
  }
  // A sheet of paper, small: what marks a document, as a box marks a task.
  component DocMark: Item {
    property real size: 12
    property color ink: "gray"
    width: Math.round(size * 0.78)
    height: Math.round(size)
    Rectangle { anchors.fill: parent; radius: Math.max(1, Math.round(parent.height * 0.12)); color: "transparent"; border.width: 1; border.color: parent.ink }
    Repeater {
      model: [0.3, 0.5, 0.7]
      Rectangle {
        required property real modelData
        required property int index
        x: Math.round(parent.width * 0.26)
        y: Math.round(parent.height * modelData)
        width: Math.round(parent.width * (index === 2 ? 0.3 : 0.48))
        height: 1
        color: parent.ink
        opacity: 0.8
      }
    }
  }
  function sayWhen(at) {
    var d = new Date(String(at))
    if (isNaN(d.getTime())) return ""
    var today = new Date()
    return (d.toDateString() === today.toDateString() ? "today" : Qt.formatDate(d, "d MMM")) + " " + Qt.formatTime(d, "HH:mm")
  }
  readonly property bool editing: !!page.dashWhenFor
  readonly property string editKind: card.editing ? page.dashFieldKind : ""

  // Where the task's conversation is drawn, in the page's own coordinates.
  readonly property rect chatRect: Qt.rect(win.x + left.x + chatHost.x, win.y + left.y + chatHost.y, chatHost.width, chatHost.height)

  anchors.fill: parent
  visible: page.cardOpen
  z: 95

  // The page under it: darker (a tone, not a blur: nothing to draw again
  // each frame). A press there leaves the card; the wheel stays with it.
  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.62)
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.AllButtons
      onClicked: page.leaveTalk()
      onWheel: function (wheel) { wheel.accepted = true }
    }
  }

  Rectangle {
    id: win
    readonly property int pad: page.sp(20)
    width: Math.min(page.sp(980), card.width - page.sp(48))
    height: Math.min(page.sp(680), card.height - page.sp(48))
    x: Math.round((card.width - width) / 2)
    y: Math.round((card.height - height) / 2)
    radius: page.overlayRadius
    color: page.background
    border.width: 1
    border.color: keysCatch.activeFocus || card.fieldRef.activeFocus || card.docKeys || page.cardInChat ? page.accent : page.faint

    Item {
      id: keysCatch
      focus: true
      Keys.onPressed: function (event) {
        page.keysSeen(event)
        if (page.anywhereKey(event)) { event.accepted = true; return }
        if (page.cardKey(event)) event.accepted = true
      }
    }
    // A click in the card is the keys onto its fields, or back into the
    // field that is open (it stays open: Esc ends it).
    function takeKeys() { if (card.editing) card.fieldRef.forceActiveFocus(); else keysCatch.forceActiveFocus() }
    MouseArea { anchors.fill: parent; onClicked: win.takeKeys(); onWheel: function (wheel) { wheel.accepted = true } }

    // The task: its box, its words, where it was written.
    Item {
      id: head
      x: win.pad
      y: win.pad
      width: win.width - win.pad * 2
      height: Math.max(card.editKind === "rename" ? renameField.y + renameField.height : title.y + title.implicitHeight, box.y + box.height)
        + page.sp(4) + crumb.implicitHeight

      DocMark {
        visible: !!card.doc
        size: Math.round(page.fs(Style.font.title) * 0.95)
        x: Math.round((box.width - width) / 2)
        y: Math.max(2, Math.round((page.fs(Style.font.title) * 1.3 - height) / 2))
        ink: page.accent
      }
      Rectangle {
        id: box
        visible: !card.doc
        readonly property int size: Math.max(page.sp(13), Math.round(page.fs(Style.font.title) * 0.72))
        width: size
        height: size
        y: Math.max(2, Math.round((page.fs(Style.font.title) * 1.3 - size) / 2))
        radius: Math.max(2, Math.round(Style.cornerRadius / 2))
        color: card.shut ? (card.dropped ? page.dim : page.palette.green) : "transparent"
        border.width: card.shut ? 0 : Math.max(1, Math.round(page.textSize * 0.08))
        border.color: boxArea.containsMouse && page.handOn ? page.accent : card.late ? page.urgent : page.dim
        Text {
          visible: card.shut
          anchors.centerIn: parent
          renderType: Text.QtRendering
          textFormat: Text.PlainText
          text: card.dropped ? "–" : "✓"
          color: page.background
          font.family: page.fontFamily
          font.styleName: "Bold"
          font.pixelSize: Math.round(box.size * 0.85)
        }
        MouseArea {
          id: boxArea
          anchors.fill: parent
          anchors.margins: -page.sp(5)
          enabled: !!card.t
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { win.takeKeys(); page.tickSpaceTask(card.t) }
          Tip { host: card.page; shown: parent.containsMouse; act: "dashDone"; text: page.tip("Done (again: not done)", "dashDone") }
        }
      }
      Text {
        id: title
        x: box.width + page.sp(10)
        width: head.width - x - leave.width - page.sp(12)
        visible: card.editKind !== "rename"
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
        readonly property string task: card.t ? Say.taskTitle(card.t) : page.talkData && page.talkData.title ? page.talkData.title : "…"
        text: card.doc ? card.doc.title : task
        font.strikeout: card.shut && !card.doc
        color: card.doc ? page.foreground : card.shut ? page.dim : card.late ? page.urgent : page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.title)
        MouseArea {
          anchors.fill: parent
          enabled: !card.doc
          cursorShape: Qt.IBeamCursor
          onDoubleClicked: if (card.t) { keysCatch.forceActiveFocus(); page.startDashRename(card.t) }
        }
      }
      // Its words being rewritten (2026-12-07, Pedro: "this accent box
      // over text does not look good"): written over the title where it
      // stands, in its size and face, with no box, no fill and nothing
      // selected; a quiet line under the words says they are open. The
      // line under it (where it was written) stays below, not under it.
      QC.TextField {
        FieldMenu { page: card.page; field: parent }
        id: renameField
        visible: card.editKind === "rename"
        x: title.x
        y: 0
        width: title.width
        leftPadding: 0
        rightPadding: 0
        topPadding: 0
        bottomPadding: page.sp(3)
        background: Rectangle {
          y: parent.height - height
          width: parent.width
          height: 1
          color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.45)
        }
        placeholderText: "its words"
        placeholderTextColor: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.title)
        color: page.foreground
        selectionColor: page.selectedFill
        selectedTextColor: page.foreground
        onTextChanged: if (card.visible && card.editKind === "rename") page.dashWhenText = text
        Keys.onPressed: function (event) { if (page.anywhereKey(event)) event.accepted = true }
        Keys.onReturnPressed: function (event) { event.accepted = true; page.commitDashWhen() }
        Keys.onEnterPressed: function (event) { event.accepted = true; page.commitDashWhen() }
        Keys.onEscapePressed: function (event) { event.accepted = true; page.dashWhenFor = null; page.dashWhenText = "" }
      }
      Text {
        id: leave
        anchors.right: parent.right
        y: Math.max(0, Math.round((page.fs(Style.font.title) * 1.3 - implicitHeight) / 2))
        textFormat: Text.PlainText
        text: page.keyName("marginBack")
        color: leaveArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        MouseArea {
          id: leaveArea
          anchors.fill: parent
          anchors.margins: -page.sp(6)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { if (card.doc) page.closeCardDoc(); else page.leaveTalk() }
        }
      }
      Text {
        id: crumb
        x: title.x
        y: (card.editKind === "rename" ? renameField.y + renameField.height : title.y + title.implicitHeight) + page.sp(4)
        width: head.width - x
        visible: !card.doc
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: {
          if (!card.t) return ""
          var where = Task.where(card.t)
          var parts = []
          if (where !== "") parts.push(where)
          if (card.t.age !== undefined) parts.push(Say.sayAge(card.t.age))
          return parts.join("  ·  ")
        }
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }

      // A document's: the way back to its task, and whose it is.
      Row {
        visible: !!card.doc
        x: crumb.x
        y: crumb.y
        width: crumb.width
        spacing: 0
        Text {
          id: backSays
          width: Math.min(implicitWidth, Math.round(parent.width * 0.5))
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: "‹ " + title.task
          color: backArea.containsMouse && page.handOn ? page.accent : page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
          MouseArea {
            id: backArea
            anchors.fill: parent
            anchors.margins: -page.sp(4)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: page.closeCardDoc()
            Tip { host: card.page; shown: parent.containsMouse; text: page.tip("Back to the task", "marginBack") }
          }
        }
        Text {
          width: parent.width - backSays.width
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: {
            if (!card.doc) return ""
            var e = card.docEntry
            var parts = ["", "the agent’s, to read"]
            if (e && e.scope === "series" && card.seriesName !== "") parts.push("for every “" + card.seriesName + "”")
            if (e && e.hand && card.docNow) parts.push("changed by hand since")
            return parts.join("  ·  ")
          }
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
    }

    Rectangle { id: rule; x: 0; y: head.y + head.height + page.sp(14); width: win.width; height: 1; color: page.faint; opacity: 0.45 }

    // Left: what the note says under it, then its conversation.
    Item {
      id: left
      x: win.pad
      y: rule.y + page.sp(14)
      width: win.width - win.pad * 2 - side.width - page.sp(20)
      height: foot.y - y - page.sp(10)

      Text {
        id: detailsLabel
        visible: card.details.length > 0
        textFormat: Text.PlainText
        text: "In the note, under it"
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      Flickable {
        id: detailsFlick
        visible: card.details.length > 0
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { page: card.page }
        TouchScroll { flickable: detailsFlick }
        y: detailsLabel.implicitHeight + page.sp(6)
        width: left.width
        height: visible ? Math.min(detailsCol.implicitHeight, Math.round(left.height * 0.32)) : 0
        contentWidth: width
        contentHeight: detailsCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
          id: detailsCol
          width: detailsFlick.width - page.sp(10)
          spacing: page.sp(4)
          Repeater {
            model: card.details
            Row {
              id: detailRow
              required property string modelData
              readonly property var sub: Task.parse(modelData)
              // As the step's own row has it, this frame (page.boxRow).
              readonly property var live: sub ? page.boxRow(sub, card.t ? card.t.date : "") : null
              readonly property bool closed: page.rowShut(live)
              readonly property bool dropped: closed && page.rowDropped(live)
              readonly property string words: {
                if (!sub) return Say.plainLine(modelData)
                var w = sub.text.replace(Task.ANCHOR_RE, "").replace(Task.TID_RE, "")
                Task.MARK_RE.lastIndex = 0
                var m = Task.MARK_RE.exec(w)
                if (m) w = w.slice(0, m.index)
                return Say.plainWords(w.replace(Task.FIELD_RE, " "))
              }
              width: detailsCol.width
              spacing: page.sp(8)
              Item {
                width: page.sp(10)
                height: Math.round(page.fs(Style.font.bodySmall) * 1.35)
                Rectangle {
                  visible: !!detailRow.sub
                  anchors.centerIn: parent
                  width: page.sp(9)
                  height: width
                  radius: Math.max(1, Math.round(Style.cornerRadius / 2))
                  color: detailRow.closed ? (detailRow.dropped ? page.dim : page.palette.green) : "transparent"
                  border.width: detailRow.closed ? 0 : 1
                  border.color: subTickArea.containsMouse && page.handOn ? page.accent : page.faint
                }
                MouseArea {
                  id: subTickArea
                  visible: !!detailRow.sub && !!detailRow.live && !!detailRow.live.task
                  anchors.fill: parent
                  anchors.margins: -page.sp(4)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { keysCatch.forceActiveFocus(); page.tickSpaceTask(detailRow.live.task) }
                }
                Rectangle {
                  visible: !detailRow.sub
                  anchors.centerIn: parent
                  width: page.sp(3)
                  height: width
                  radius: width / 2
                  color: page.faint
                }
              }
              Text {
                width: Math.max(page.sp(40), detailRow.width - page.sp(10) - detailRow.spacing)
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: detailRow.words
                font.strikeout: detailRow.closed
                color: detailRow.closed ? page.faint : page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
            }
          }
        }
      }
      // A line of your own under it, written into its note (N, or a click).
      Item {
        id: addRow
        y: card.details.length > 0 ? detailsFlick.y + detailsFlick.height + page.sp(4) : 0
        width: left.width
        height: Math.round(page.fs(Style.font.bodySmall) * 1.35) + page.sp(8)
        Text {
          visible: !field.wide
          x: page.sp(18)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: (card.details.length > 0 ? "a line under it" : "a line under it, in its note")
            + (addArea.containsMouse && page.handOn ? "  ·  " + page.keyName("cardLine") + "    a link  ·  " + page.keyName("cardLink") : "")
          color: addArea.containsMouse && page.handOn ? page.accent : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
        Text {
          visible: !field.wide
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "+"
          color: addArea.containsMouse && page.handOn ? page.accent : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
        MouseArea {
          id: addArea
          anchors.fill: parent
          enabled: !!card.t
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { keysCatch.forceActiveFocus(); page.startCardLine(card.t) }
        }
      }
      // The conversation's place (Margin.qml draws into it).
      Rectangle {
        id: chatHost
        y: addRow.y + addRow.height + page.sp(8)
        width: left.width
        height: left.height - y
        color: "transparent"
        radius: Style.cornerRadius
        border.width: page.cardInChat ? 1 : 0
        border.color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.45)
      }
    }

    // Right: its fields, each with the key that changes it.
    Item {
      id: side
      readonly property int rowH: Math.round(page.fs(Style.font.bodySmall) * 1.35) + page.sp(12)
      readonly property int labelW: page.sp(74)
      x: win.width - win.pad - width
      y: left.y
      width: Math.min(page.sp(270), Math.round(win.width * 0.3))
      height: left.height

      Column {
        id: fieldsCol
        visible: !card.doc
        width: side.width
        Repeater {
          model: card.rows
          Rectangle {
            id: fieldRow
            required property var modelData
            required property int index
            readonly property bool on: page.cardField === index && (keysCatch.activeFocus || (field.activeFocus && (card.editKind === "when" || card.editKind === "due")))
            readonly property bool hot: on || (rowArea.containsMouse && page.handOn)
            readonly property bool edited: card.editing && ((card.editKind === "due" && modelData.id === "due") || (card.editKind === "when" && modelData.id === "when"))
            width: fieldsCol.width
            height: side.rowH
            radius: Style.cornerRadius
            color: on ? page.selectedFill : rowArea.containsMouse && page.handOn && modelData.act !== "" ? page.hoverFill : "transparent"
            Rectangle { visible: fieldRow.on; width: page.sp(2); height: parent.height; color: page.accent }
            Text {
              x: page.sp(10)
              anchors.verticalCenter: parent.verticalCenter
              width: side.labelW - x
              textFormat: Text.PlainText
              text: fieldRow.modelData.label
              color: page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            Text {
              visible: !fieldRow.edited
              x: side.labelW
              anchors.verticalCenter: parent.verticalCenter
              width: fieldRow.width - x - (keyCap.visible ? keyCap.implicitWidth + page.sp(16) : page.sp(8))
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: fieldRow.modelData.value !== "" ? fieldRow.modelData.value : fieldRow.modelData.none
              color: fieldRow.modelData.value === "" ? page.faint
                : fieldRow.modelData.tone === "late" ? page.urgent : fieldRow.modelData.tone === "due" ? page.accent : page.foreground
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              id: keyCap
              visible: fieldRow.hot && !fieldRow.edited && fieldRow.modelData.act !== ""
              anchors.right: parent.right
              anchors.rightMargin: page.sp(8)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: fieldRow.modelData.act !== "" ? page.keyName(fieldRow.modelData.act) : ""
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            MouseArea {
              id: rowArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: fieldRow.modelData.act !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: { keysCatch.forceActiveFocus(); page.cardField = fieldRow.index; page.cardAct(fieldRow.modelData.id) }
              Tip { host: card.page; shown: parent.containsMouse && !!fieldRow.modelData.held; act: "dashLine"; text: page.tip(fieldRow.modelData.held || "", "dashLine") }
            }
          }
        }
      }
      // What the open field reads, or why it did not.
      Text {
        id: fieldSays
        readonly property var parsed: (card.editKind === "when" || card.editKind === "due") && field.text.trim() !== ""
          ? Dates.read(field.text.trim(), new Date()) : null
        visible: (card.editKind === "when" || card.editKind === "due") && !card.doc && !cardDays.visible
        x: page.sp(10)
        y: fieldsCol.y + fieldsCol.height + page.sp(8)
        width: side.width - x
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: page.dashWhenError !== "" ? page.dashWhenError
          : field.text.trim() === "" ? "friday, tomorrow, 20 dec…"
          : parsed ? "→ " + Qt.formatDate(new Date(parsed.ms), "ddd d MMM") : "not a date"
        color: page.dashWhenError !== "" || (field.text.trim() !== "" && !parsed) ? page.urgent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      // The days asked for most, a click each, while nothing new is typed
      // (2026-12-09, as under the dashboard's field).
      Row {
        id: cardDays
        visible: (card.editKind === "when" || card.editKind === "due") && !card.doc && page.handOn && page.dashWhenError === ""
          && (field.text.trim() === "" || field.text === page.dashFieldStart)
        x: page.sp(10)
        y: fieldsCol.y + fieldsCol.height + page.sp(8)
        spacing: page.sp(10)
        Repeater {
          model: ["today", "tomorrow", "next week"]
          Text {
            required property string modelData
            textFormat: Text.PlainText
            text: modelData
            color: dayArea.containsMouse ? page.accent : page.dim
            font.underline: dayArea.containsMouse
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
            MouseArea {
              id: dayArea
              anchors.fill: parent
              anchors.margins: -page.sp(3)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { field.text = modelData; page.dashWhenText = modelData; page.commitDashWhen() }
            }
          }
        }
      }
    }

    // Under the fields: its links, its documents, its series.
    Flickable {
      id: shelfFlick
      visible: !card.doc
      acceptedButtons: Qt.NoButton
      QC.ScrollBar.vertical: ScrollMark { id: shelfBar; page: card.page }
      TouchScroll { flickable: shelfFlick }
      x: side.x
      y: side.y + fieldsCol.height + (fieldSays.visible ? fieldSays.height + page.sp(8) : cardDays.visible ? cardDays.height + page.sp(8) : 0) + page.sp(16)
      width: side.width
      height: Math.max(0, side.y + side.height - y)
      contentWidth: width
      contentHeight: shelfCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      Column {
        id: shelfCol
        width: shelfFlick.width - shelfBar.lane   // clear of the scroll bar (2026-12-02)
        Repeater {
          model: card.sideRows
          Item {
            id: shelfRow
            required property var modelData
            readonly property var it: modelData.item || null
            readonly property bool on: !!it && page.cardField === page.cardFields.length + modelData.at && keysCatch.activeFocus
            width: shelfCol.width
            height: it ? side.rowH : Math.round(page.fs(Style.font.caption) * 1.4) + page.sp(12)
            onOnChanged: if (on) {
              if (y < shelfFlick.contentY) shelfFlick.contentY = y
              else if (y + height > shelfFlick.contentY + shelfFlick.height) shelfFlick.contentY = y + height - shelfFlick.height
            }
            Text {
              visible: !shelfRow.it
              x: page.sp(10)
              anchors.bottom: parent.bottom
              anchors.bottomMargin: page.sp(3)
              width: parent.width - x
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: shelfRow.modelData.head || ""
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            Rectangle {
              visible: !!shelfRow.it
              anchors.fill: parent
              radius: Style.cornerRadius
              color: shelfRow.on ? page.selectedFill : itemArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
              Rectangle { visible: shelfRow.on; width: page.sp(2); height: parent.height; color: page.accent }
              Text {
                id: glyph
                x: page.sp(10)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: !shelfRow.it || shelfRow.it.kind === "doc" ? "" : shelfRow.it.kind === "link" ? "↗" : shelfRow.it.shut ? "✓" : "□"
                width: Math.max(implicitWidth, docMark.width)
                color: page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              DocMark {
                id: docMark
                visible: !!shelfRow.it && shelfRow.it.kind === "doc"
                x: glyph.x
                anchors.verticalCenter: parent.verticalCenter
                size: Math.round(page.fs(Style.font.bodySmall) * 1.05)
                ink: page.accent
              }
              Text {
                id: meta
                anchors.right: parent.right
                anchors.rightMargin: page.sp(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: !shelfRow.it ? "" : shelfRow.on ? page.keyName("cardAct")
                  : shelfRow.it.kind === "doc" ? (shelfRow.it.doc.scope === "series" ? "every one" : "")
                  : shelfRow.it.agent ? (shelfRow.it.scope === "series" ? "◇ every one" : "◇") : ""
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              Text {
                x: glyph.x + glyph.width + page.sp(8)
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - meta.implicitWidth - page.sp(14)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: shelfRow.it ? shelfRow.it.say : ""
                font.strikeout: !!shelfRow.it && shelfRow.it.kind === "task" && !!shelfRow.it.shut
                color: shelfRow.it && shelfRow.it.kind === "task" && shelfRow.it.shut ? page.faint : page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
              MouseArea {
                id: itemArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { keysCatch.forceActiveFocus(); page.cardField = page.cardFields.length + shelfRow.modelData.at; page.cardOpenItem(shelfRow.it) }
                Tip {
                  host: card.page
                  shown: parent.containsMouse && !!shelfRow.it && (shelfRow.it.kind !== "task")
                  text: !shelfRow.it ? "" : shelfRow.it.kind === "doc"
                    ? "A document the agent made in this card" + (shelfRow.it.doc.scope === "series" ? ", for every “" + card.seriesName + "”" : "")
                      + (shelfRow.it.doc.n > 1 ? " · version " + shelfRow.it.doc.n : "")
                    : shelfRow.it.agent ? "Linked by the agent in this card" + (shelfRow.it.scope === "series" ? ", for every “" + card.seriesName + "”" : "")
                      + " · " + page.keyName("cardUnlink") + " takes it off"
                    : shelfRow.it.from ? "Linked under “" + shelfRow.it.from + "”" : "Linked in your note"
                }
              }
            }
          }
        }
      }
    }

    // The names a link being picked matches, in the conversation's place.
    Rectangle {
      id: linkList
      visible: card.editKind === "link"
      x: left.x
      y: left.y + chatHost.y
      width: left.width
      height: chatHost.height
      z: 2
      color: page.background
      Column {
        width: parent.width
        Repeater {
          model: card.linkMatches
          Rectangle {
            required property var modelData
            required property int index
            readonly property bool on: index === Math.min(card.linkAt, card.linkMatches.length - 1)
            width: parent.width
            height: side.rowH
            radius: Style.cornerRadius
            color: on ? page.selectedFill : "transparent"
            Text {
              x: page.sp(10)
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - x - kindSays.implicitWidth - page.sp(20)
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: modelData.name || modelData.rel
              color: page.foreground
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              id: kindSays
              anchors.right: parent.right
              anchors.rightMargin: page.sp(10)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.kind || ""
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            MouseArea { anchors.fill: parent; onClicked: { card.linkAt = index; page.commitDashWhen() } }
          }
        }
        Text {
          x: page.sp(10)
          topPadding: page.sp(6)
          width: parent.width - x
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: page.dashWhenError !== "" ? page.dashWhenError
            : String(page.dashWhenText).trim() === "" ? "Type a few letters of a note's or a paper's name. Enter links it under the task, in its note."
            : card.linkMatches.length === 0 ? "nothing by that name among your notes and papers" : "↑ ↓ choose  ·  Enter links it  ·  Esc leaves"
          color: page.dashWhenError !== "" ? page.urgent : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
    }

    // A document, read in the card: as it is, or as a version had it. Its
    // words are the note's editor's, read-only: the theme's own headings,
    // lists, code and links, and words that can be selected and copied
    // (2026-12-02; a Text of Qt's markdown before, in neither the theme
    // nor the hand).
    Rectangle {
      id: docView
      visible: !!card.doc
      x: left.x
      y: left.y
      width: left.width
      height: left.height
      z: 3
      color: page.background
      MouseArea { anchors.fill: parent; onClicked: win.takeKeys(); onWheel: function (wheel) { wheel.accepted = false } }
      // An earlier version says so, over its words.
      Rectangle {
        id: docOld
        visible: !!card.doc && !card.docNow
        width: parent.width - page.sp(14)
        height: visible ? oldSays.implicitHeight + page.sp(12) : 0
        radius: Style.cornerRadius
        color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.12)
        Text {
          id: oldSays
          x: page.sp(10)
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - x * 2
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: card.doc ? "Version " + card.doc.n + " of " + card.docNewest + ", as it was  ·  " + page.keyName("cardDocRestore") + " brings it back as a new version"
                           + "  ·  " + page.keyName("cardDocNewer") + " the one after" : ""
          color: page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
      Flickable {
        id: docFlick
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { page: card.page }
        TouchScroll { flickable: docFlick }
        y: docOld.height + (docOld.visible ? page.sp(10) : 0)
        width: parent.width
        height: parent.height - y
        contentWidth: width
        contentHeight: (docLoader.item ? docLoader.item.height : 0) + page.sp(28)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        function keep(r) {
          if (r.y < contentY) contentY = Math.max(0, r.y - page.sp(8))
          else if (r.y + r.height > contentY + height) contentY = Math.min(Math.max(0, contentHeight - height), r.y + r.height - height + page.sp(8))
        }
        Loader {
          id: docLoader
          active: !!card.doc
          width: docFlick.width - page.sp(14)
          onLoaded: card.showDoc()
          sourceComponent: NoteEditor {
            id: docEd
            width: docLoader.width
            height: implicitHeight
            readOnly: true
            cues: false
            viewport: docFlick
            viewTop: docFlick.contentY
            viewBottom: docFlick.contentY + docFlick.height
            pixelRatio: Math.max(1, Screen.devicePixelRatio || 1)
            resolveImage: page.resolveImage
            resolveVersion: page.vaultIndexVersion
            imageSize: page.imageSize
            sizeUnknown: page.sizeUnknown
            sizesVersion: page.imageSizesVersion
            linkColor: page.palette.blueText
            linkKnown: page.linkKnown
            handOn: page.handOn
            fontFamily: page.fontFamily
            fontStyle: page.fontStyle
            codeFamily: page.codeFamily
            // The chat's size: the card's own reading size, a step under the note's.
            textSize: page.chatSize
            leading: page.leading
            foreground: page.foreground
            background: page.background
            dim: page.dim
            faint: page.faint
            selectionColor: page.palette.selection
            cornerRadius: Style.cornerRadius
            accent: page.accent
            urgent: page.urgent
            headingColors: page.palette.headings
            boxColor: page.palette.dim
            checkColor: page.palette.greenText
            bulletColor: page.accent
            quoteColor: page.palette.faint
            privateColor: page.magenta
            codeColor: page.palette.dim
            tabStop: 4 * page.sp(8)
            onCursorRectChanged: if (hasFocus) docFlick.keep(cursorRect)
            // A link in it: a web address beside the card, a note in the
            // card's place (Page.cardOpenItem, as a link under the task).
            onLinkActivated: function (i, l) { page.cardOpenItem({ kind: "link", link: l, date: "" }) }
            onMenuAsked: function (x, y) { page.cardDocMenu(docEd, x, y) }
            // The mouse's menu on its words, while open, has its keys first
            // (Esc closes it, and lets the selection under it be).
            firstKey: function (e) {
              if (page.editMenuKey(e)) return true
              page.keysSeen(e)
              return false
            }
            // The keys while the cursor is in its words: the page's own
            // first, Esc back to the task; moving and selecting (arrows,
            // anything with Ctrl or Shift) stay the words', but Ctrl+C with
            // nothing selected, which copies the whole; the document's
            // letters (versions, R) answer here too. Del and Backspace do
            // nothing in words: off the shelf is asked from beside them.
            keyFilter: function (e) {
              if (page.anywhereKey(e)) return true
              if (e.key === Qt.Key_Backtab || (e.key === Qt.Key_Tab && (e.modifiers & Qt.ShiftModifier))) { keysCatch.forceActiveFocus(); return true }
              var mods = e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier | Qt.MetaModifier)
              var nav = [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Home, Qt.Key_End, Qt.Key_PageUp, Qt.Key_PageDown].indexOf(e.key) >= 0
              if (page.docCopyKey(e) && !docEd.hasSelection()) { page.copyCardDoc(true); return true }
              if (nav || mods) return false
              if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) return true
              return page.cardDocKey(e)
            }
          }
        }
      }
    }

    // A document's side: its versions, the newest first, each with when,
    // whose, and the words that asked for it; under them what can be done
    // with it, and where the file is.
    Item {
      id: docSide
      visible: !!card.doc
      x: side.x
      y: side.y
      width: side.width
      height: side.height
      Text {
        id: versionsLabel
        x: page.sp(10)
        textFormat: Text.PlainText
        text: card.docVersions.length > 1 ? "Versions" : "Made"
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      Flickable {
        id: versionsFlick
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { id: versionsBar; page: card.page }
        TouchScroll { flickable: versionsFlick }
        y: versionsLabel.implicitHeight + page.sp(6)
        width: docSide.width
        height: Math.min(versionsCol.implicitHeight, Math.max(0, docSide.height - y - docActs.height - docWhere.height - page.sp(28)))
        contentWidth: width
        contentHeight: versionsCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
          id: versionsCol
          width: versionsFlick.width - versionsBar.lane   // clear of the scroll bar (2026-12-02)
          Repeater {
            model: card.docVersions
            Rectangle {
              id: vRow
              required property var modelData
              readonly property bool on: !!card.doc && modelData.n === card.doc.n
              readonly property bool many: card.docVersions.length > 1
              width: versionsCol.width
              height: vWhen.implicitHeight + (vWhy.visible ? vWhy.implicitHeight + page.sp(2) : 0) + page.sp(12)
              radius: Style.cornerRadius
              color: on && many ? page.selectedFill : vArea.containsMouse && page.handOn && many ? page.hoverFill : "transparent"
              onOnChanged: if (on) {
                if (y < versionsFlick.contentY) versionsFlick.contentY = y
                else if (y + height > versionsFlick.contentY + versionsFlick.height) versionsFlick.contentY = y + height - versionsFlick.height
              }
              Rectangle { visible: vRow.on && vRow.many; width: page.sp(2); height: parent.height; color: page.accent }
              Text {
                id: vNum
                visible: vRow.many
                x: page.sp(10)
                y: page.sp(6)
                width: visible ? page.sp(20) : 0
                textFormat: Text.PlainText
                text: vRow.modelData.n === 0 ? "·" : vRow.modelData.n
                color: vRow.on ? page.accent : page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
              Text {
                id: vWhen
                x: page.sp(10) + vNum.width
                y: page.sp(6)
                width: parent.width - x - vDiff.implicitWidth - page.sp(14)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: vRow.modelData.n === 0 ? "now  ·  you, by hand"
                  : card.sayWhen(vRow.modelData.at) + "  ·  " + (vRow.modelData.who === "you" ? "you, by hand" : "the agent")
                color: vRow.on || !vRow.many ? page.foreground : page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
              Text {
                id: vDiff
                visible: vRow.modelData.n > 1
                anchors.right: parent.right
                anchors.rightMargin: page.sp(8)
                anchors.baseline: vWhen.baseline
                textFormat: Text.PlainText
                text: "+" + vRow.modelData.added + " −" + vRow.modelData.removed
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              Text {
                id: vWhy
                visible: String(vRow.modelData.why || "") !== ""
                x: vWhen.x
                y: vWhen.y + vWhen.implicitHeight + page.sp(2)
                width: parent.width - x - page.sp(8)
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: "“" + String(vRow.modelData.why || "") + "”"
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              MouseArea {
                id: vArea
                anchors.fill: parent
                enabled: vRow.many
                hoverEnabled: true
                cursorShape: vRow.many ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: { keysCatch.forceActiveFocus(); if (!vRow.on) page.openCardDoc(card.doc.rel, vRow.modelData.n === 0 ? 0 : (!card.doc.hand && vRow.modelData.n === card.docNewest ? 0 : vRow.modelData.n)) }
              }
            }
          }
        }
      }
      // What can be done with it: a click, or the key beside it.
      Column {
        id: docActs
        y: versionsFlick.y + versionsFlick.height + page.sp(16)
        width: docSide.width
        Repeater {
          model: !card.doc ? [] : [
            { say: "Copy it whole", act: "cardDocCopy", go: "copy" },
            card.docNow ? null : { say: "Back to this version", act: "cardDocRestore", go: "restore" },
            { say: "Take it off the shelf", act: "cardDocRemove", go: "remove" }
          ].filter(function (a) { return a })
          Rectangle {
            id: actRow
            required property var modelData
            width: docActs.width
            height: side.rowH
            radius: Style.cornerRadius
            color: actArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
            Text {
              x: page.sp(10)
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - x - actKey.implicitWidth - page.sp(16)
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: actRow.modelData.say
              color: actArea.containsMouse && page.handOn ? page.foreground : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              id: actKey
              anchors.right: parent.right
              anchors.rightMargin: page.sp(8)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: page.keyName(actRow.modelData.act)
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            MouseArea {
              id: actArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                keysCatch.forceActiveFocus()
                if (actRow.modelData.go === "copy") page.copyCardDoc(true)
                else if (actRow.modelData.go === "restore") page.restoreCardDoc()
                else page.removeCardDoc()
              }
            }
          }
        }
      }
      // Where the file is: a plain one in the vault, under the agent's folder.
      Text {
        id: docWhere
        x: page.sp(10)
        y: docActs.y + docActs.height + page.sp(12)
        width: docSide.width - x - page.sp(8)
        // Broken after a folder, not inside a name.
        wrapMode: Text.Wrap
        maximumLineCount: 5
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: card.doc ? "A file in your vault:\n" + String(card.doc.rel).replace(/\//g, "/\u200b") : ""
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
    }

    // The one field of the card: the task's words (rename), or a date,
    // over the thing it changes.
    TextField {
      FieldMenu { page: card.page; field: parent }
      id: field
      readonly property int rowAt: card.editKind === "due" ? 0 : 1
      visible: card.editing && card.editKind !== "rename"
      readonly property bool wide: card.editKind === "under" || card.editKind === "link"
      x: wide ? left.x : side.x + side.labelW - page.sp(6)
      y: wide ? left.y + addRow.y + Math.round((addRow.height - height) / 2)
        : side.y + fieldsCol.y + rowAt * side.rowH + Math.round((side.rowH - height) / 2)
      width: wide ? left.width : side.width - side.labelW
      z: 2
      placeholderText: card.editKind === "under" ? "a line under it, in its note"
        : card.editKind === "link" ? "a note's or a paper's name, or a web address" : ""
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
      foreground: page.foreground
      onTextChanged: if (card.visible && card.editKind !== "rename") { page.dashWhenText = text; card.linkAt = 0 }
      Keys.onPressed: function (event) {
        // A link being picked: ↑↓ among the names it matches.
        if (card.editKind === "link" && (event.key === Qt.Key_Down || event.key === Qt.Key_Up)) {
          var n = card.linkMatches.length
          if (n > 0) card.linkAt = (Math.min(card.linkAt, n - 1) + (event.key === Qt.Key_Down ? 1 : n - 1)) % n
          event.accepted = true
          return
        }
        if (page.anywhereKey(event)) event.accepted = true
      }
      Keys.onReturnPressed: function (event) { event.accepted = true; page.commitDashWhen() }
      Keys.onEnterPressed: function (event) { event.accepted = true; page.commitDashWhen() }
      Keys.onEscapePressed: function (event) { event.accepted = true; page.dashWhenFor = null; page.dashWhenText = "" }
    }
    Connections {
      target: card.page
      function onDashWhenForChanged() {
        if (!page.cardOpen) return
        if (!page.dashWhenFor) { keysCatch.forceActiveFocus(); return }
        // Its words open with the cursor after them, nothing lit; a date
        // or a line opens selected, to be typed over.
        var f = card.fieldRef
        f.text = page.dashFieldStart
        f.forceActiveFocus()
        if (card.editKind === "rename") f.cursorPosition = f.text.length
        else f.selectAll()
      }
    }

    // The foot: a passing word when there is one, else the keys not learnt yet.
    Text {
      id: foot
      x: win.pad
      y: win.height - win.pad + page.sp(6) - implicitHeight
      width: win.width - win.pad * 2
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: page.hint !== "" ? page.hint
        : card.doc ? page.footKeys([[page.keyName("cardDocCopy") + " copy", "cardDocCopy"],
                                    card.docVersions.length > 1 ? [page.keyName("cardDocOlder") + " " + page.keyName("cardDocNewer") + " versions", "cardDocOlder"] : null,
                                    card.docNow ? null : [page.keyName("cardDocRestore") + " back to this version", "cardDocRestore"],
                                    [page.keyName("cardDocDown") + " " + page.keyName("cardDocUp") + " scroll", "cardDocDown"],
                                    [page.keyName("marginBack") + " the task", ""], [page.keyName("keys") + " keys", "keys"]])
        : page.cardInChat ? page.marginItem.footRef.text
        : page.footKeys([[page.keyName("cardNext") + " " + page.keyName("cardPrev") + " fields", "cardNext"],
                         [page.keyName("cardAct") + " change", "cardAct"],
                         [page.keyName("dashDone") + " done", "dashDone"],
                         [page.keyName("dashRename") + " rename", "dashRename"],
                         [page.keyName("cardLine") + " a line", "cardLine"],
                         [page.keyName("cardLink") + " a link", "cardLink"],
                         [page.keyName("cardChat") + " chat", "cardChat"],
                         [page.keyName("dashLine") + " its line", "dashLine"],
                         [page.keyName("marginBack") + " leave", "marginBack"],
                         [page.keyName("keys") + " keys", "keys"]])
      color: page.hint !== "" ? page.dim : page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
}
