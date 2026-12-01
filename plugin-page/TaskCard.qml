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
Item {
  id: card
  required property Item page
  property alias keysRef: keysCatch
  property alias fieldRef: field
  readonly property var t: page.cardTask
  readonly property var now: new Date(page.dashNow)
  readonly property bool shut: !!t && (!!t.done || !!t.cancelled || !!page.doneNow[page.rowKey({ kind: "task", task: t })])
  readonly property bool late: !!t && page.taskLate(t)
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
    for (var i = 0; i < page.projects.length; i++) if (page.projects[i].tag === t.project) name = String(page.projects[i].name || "")
    return name !== "" && name.toLowerCase() !== String(t.project).toLowerCase() ? name + "  ·  #" + t.project : "#" + t.project
  }
  readonly property var prioWords: ({ "3": "🔺 highest", "2": "⏫ high", "1": "🔼 medium", "0": "", "-1": "🔽 low", "-2": "⏬ lowest" })
  // The fields, in Page.cardFields' order. `act`: the key that changes it.
  readonly property var rows: !t ? [] : [
    { id: "due", label: "Due", value: t.due ? Say.sayDate(t.due, card.now) : "", none: "no due date",
      tone: card.late ? "late" : t.due ? "due" : "", act: "cardDue" },
    { id: "when", label: "Do on", value: t.when ? Say.sayDo(t.when, card.now).replace(/^do /, "") + (page.agentDates[t.key] === t.when ? " ◇" : "") : "",
      none: "no day yet", tone: "", act: "dashWhen" },
    { id: "prio", label: "Priority", value: card.prioWords[String(card.prio)] || "", none: "none",
      tone: card.prio >= 1 ? "due" : "", act: "dashPriority" },
    { id: "project", label: "Project", value: card.projectSaid, none: "none", tone: "", act: "" },
    { id: "est", label: "Takes", value: t.est || "", none: "not said", tone: "", act: "" }
  ]
  // What the card holds beside its fields, in the order the keys walk it:
  // the links on the task's line and under it (the student's own), the
  // documents made for it and for its series (the agent's, agent/shelf.py),
  // what the series' other tasks were given, and those tasks themselves.
  readonly property var shelf: page.talkData && page.talkData.shelf ? page.talkData.shelf : ({ task: [], series: [], name: "" })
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
  readonly property var groups: {
    if (!t) return []
    var seen = {}
    var own = card.linksIn([t.text || ""].concat(card.details), t.date, "", seen)
    var docs = (card.shelf.task || []).map(function (d) { return { kind: "doc", doc: d, say: d.title } })
    var shared = (card.shelf.series || []).map(function (d) { return { kind: "doc", doc: d, say: d.title } })
    var others = card.series ? card.series.others || [] : []
    for (var i = 0; i < others.length; i++) shared = shared.concat(card.linksIn(others[i].links || [], others[i].date, others[i].title, seen))
    var earlier = others.slice(0, 5).map(function (o) { return { kind: "task", title: o.title, date: o.date, line: o.line, done: o.done || o.cancelled, say: o.title } })
    var out = []
    if (own.length > 0) out.push({ head: "Links", items: own })
    if (docs.length > 0) out.push({ head: "Documents", items: docs })
    if (shared.length > 0 || earlier.length > 0)
      out.push({ head: "Every “" + (card.series ? card.series.name : card.shelf.name) + "”", items: shared.concat(earlier) })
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
      var hay = (String(f.name || "") + " " + String(f.file || "")).toLowerCase()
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
  readonly property bool docNow: !!card.doc && card.doc.versions.length > 0 && card.doc.n === card.doc.versions[card.doc.versions.length - 1].n
  function scrollDoc(dir, whole) {
    var step = whole ? Math.round(docFlick.height * 0.85) : page.sp(60)
    docFlick.contentY = Math.max(0, Math.min(Math.max(0, docFlick.contentHeight - docFlick.height), docFlick.contentY + dir * step))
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
    border.color: keysCatch.activeFocus || field.activeFocus ? page.accent : page.faint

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
    function takeKeys() { if (card.editing) field.forceActiveFocus(); else keysCatch.forceActiveFocus() }
    MouseArea { anchors.fill: parent; onClicked: win.takeKeys(); onWheel: function (wheel) { wheel.accepted = true } }

    // The task: its box, its words, where it was written.
    Item {
      id: head
      x: win.pad
      y: win.pad
      width: win.width - win.pad * 2
      height: Math.max(title.y + title.implicitHeight, box.y + box.height) + page.sp(4) + crumb.implicitHeight

      Rectangle {
        id: box
        readonly property int size: Math.max(page.sp(13), Math.round(page.fs(Style.font.title) * 0.72))
        width: size
        height: size
        y: Math.max(2, Math.round((page.fs(Style.font.title) * 1.3 - size) / 2))
        radius: Math.max(2, Math.round(Style.cornerRadius / 2))
        color: card.shut ? (card.t && card.t.cancelled ? page.dim : page.palette.green) : "transparent"
        border.width: card.shut ? 0 : Math.max(1, Math.round(page.textSize * 0.08))
        border.color: boxArea.containsMouse && page.handOn ? page.accent : card.late ? page.urgent : page.dim
        Text {
          visible: card.shut
          anchors.centerIn: parent
          renderType: Text.QtRendering
          textFormat: Text.PlainText
          text: card.t && card.t.cancelled ? "–" : "✓"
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
        text: card.t ? Say.taskTitle(card.t) : page.talkData && page.talkData.title ? page.talkData.title : "…"
        font.strikeout: card.shut
        color: card.shut ? page.dim : card.late ? page.urgent : page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.title)
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.IBeamCursor
          onDoubleClicked: if (card.t) { keysCatch.forceActiveFocus(); page.startDashRename(card.t) }
        }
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
        y: (card.editKind === "rename" ? box.y + box.height : title.y + title.implicitHeight) + page.sp(4)
        width: head.width - x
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
              readonly property bool closed: !!sub && (!!sub.done || !!sub.cancelled)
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
                  color: detailRow.closed ? (detailRow.sub.cancelled ? page.dim : page.palette.green) : "transparent"
                  border.width: detailRow.closed ? 0 : 1
                  border.color: page.faint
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
      Item {
        id: chatHost
        y: addRow.y + addRow.height + page.sp(8)
        width: left.width
        height: left.height - y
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
            color: on ? Style.selectedFill : rowArea.containsMouse && page.handOn ? Style.hoverFill : "transparent"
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
            }
          }
        }
      }
      // What the open field reads, or why it did not.
      Text {
        id: fieldSays
        readonly property var parsed: (card.editKind === "when" || card.editKind === "due") && field.text.trim() !== ""
          ? Dates.read(field.text.trim(), new Date()) : null
        visible: card.editKind === "when" || card.editKind === "due"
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
    }

    // Under the fields: its links, its documents, its series.
    Flickable {
      id: shelfFlick
      acceptedButtons: Qt.NoButton
      QC.ScrollBar.vertical: ScrollMark { page: card.page }
      TouchScroll { flickable: shelfFlick }
      x: side.x
      y: side.y + fieldsCol.height + (fieldSays.visible ? fieldSays.height + page.sp(8) : 0) + page.sp(16)
      width: side.width
      height: Math.max(0, side.y + side.height - y)
      contentWidth: width
      contentHeight: shelfCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      Column {
        id: shelfCol
        width: shelfFlick.width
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
              color: shelfRow.on ? Style.selectedFill : itemArea.containsMouse && page.handOn ? Style.hoverFill : "transparent"
              Rectangle { visible: shelfRow.on; width: page.sp(2); height: parent.height; color: page.accent }
              Text {
                id: glyph
                x: page.sp(10)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: !shelfRow.it ? "" : shelfRow.it.kind === "doc" ? "◇" : shelfRow.it.kind === "link" ? "↗" : shelfRow.it.done ? "✓" : "□"
                color: shelfRow.it && shelfRow.it.kind === "doc" ? page.accent : page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              Text {
                id: meta
                anchors.right: parent.right
                anchors.rightMargin: page.sp(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: !shelfRow.it ? "" : shelfRow.it.kind === "doc" ? (shelfRow.it.doc.n > 1 ? "v" + shelfRow.it.doc.n : "")
                  : shelfRow.on ? page.keyName("cardAct") : ""
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              Text {
                x: glyph.x + glyph.implicitWidth + page.sp(8)
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - meta.implicitWidth - page.sp(14)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: shelfRow.it ? shelfRow.it.say : ""
                font.strikeout: !!shelfRow.it && shelfRow.it.kind === "task" && !!shelfRow.it.done
                color: shelfRow.it && shelfRow.it.kind === "task" && shelfRow.it.done ? page.faint : page.foreground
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
                    ? "Made by the agent in this card" + (shelfRow.it.doc.scope === "series" ? ", for every task of the series" : "") + " · version " + shelfRow.it.doc.n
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
            color: on ? Style.selectedFill : "transparent"
            Text {
              x: page.sp(10)
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - x - kindSays.implicitWidth - page.sp(20)
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: modelData.name || modelData.file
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

    // A document, read in the card: as it is, or as a version had it.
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
      Text {
        id: docTitle
        width: parent.width
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: card.doc ? "◇ " + card.doc.title + "    version " + card.doc.n + " of " + (card.doc.versions.length > 0 ? card.doc.versions[card.doc.versions.length - 1].n : card.doc.n) : ""
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      Text {
        id: docSays
        y: docTitle.implicitHeight + page.sp(3)
        width: parent.width
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: {
          var v = card.docVersion
          if (!v) return ""
          var parts = [card.sayWhen(v.at), v.who === "you" ? "you" : "the agent"]
          if (v.why !== "") parts.push("“" + v.why + "”")
          if (v.n > 1) parts.push("+" + v.added + " −" + v.removed + " lines")
          return (card.docNow ? "" : "An earlier version  ·  ") + parts.filter(function (x) { return x !== "" }).join("  ·  ")
        }
        color: card.docNow ? page.faint : page.accent
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      Rectangle { id: docRule; y: docSays.y + docSays.implicitHeight + page.sp(8); width: parent.width; height: 1; color: page.faint; opacity: 0.45 }
      Flickable {
        id: docFlick
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { page: card.page }
        TouchScroll { flickable: docFlick }
        y: docRule.y + page.sp(10)
        width: parent.width
        height: parent.height - y
        contentWidth: width
        contentHeight: docText.implicitHeight + page.sp(12)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Text {
          id: docText
          width: docFlick.width - page.sp(14)
          wrapMode: Text.WordWrap
          textFormat: Text.MarkdownText
          // Its headings two steps smaller: a document's first heading drew
          // at twice the card's own title, and shouted over it.
          text: card.doc ? String(card.doc.text).replace(/^(#{1,4}) /gm, "$1## ") : ""
          color: card.docNow ? page.foreground : page.dim
          linkColor: page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
          onTextChanged: docFlick.contentY = 0
        }
      }
    }

    // The one field of the card: the task's words (rename), or a date,
    // over the thing it changes.
    TextField {
      FieldMenu { page: card.page; field: parent }
      id: field
      readonly property int rowAt: card.editKind === "due" ? 0 : 1
      visible: card.editing
      readonly property bool wide: card.editKind === "under" || card.editKind === "link"
      x: card.editKind === "rename" ? head.x + title.x : wide ? left.x : side.x + side.labelW - page.sp(6)
      y: card.editKind === "rename" ? head.y - page.sp(4)
        : wide ? left.y + addRow.y + Math.round((addRow.height - height) / 2)
        : side.y + fieldsCol.y + rowAt * side.rowH + Math.round((side.rowH - height) / 2)
      width: card.editKind === "rename" ? head.width - title.x - leave.width - page.sp(12)
        : wide ? left.width : side.width - side.labelW
      z: 2
      placeholderText: card.editKind === "rename" ? "its words" : card.editKind === "under" ? "a line under it, in its note"
        : card.editKind === "link" ? "a note's or a paper's name, or a web address" : ""
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(card.editKind === "rename" ? Style.font.body : Style.font.bodySmall)
      foreground: page.foreground
      onTextChanged: if (card.visible) { page.dashWhenText = text; card.linkAt = 0 }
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
        if (page.dashWhenFor) { field.text = page.dashFieldStart; field.forceActiveFocus(); field.selectAll() }
        else keysCatch.forceActiveFocus()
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
        : card.doc ? page.footKeys([[page.keyName("cardDocOlder") + " " + page.keyName("cardDocNewer") + " versions", "cardDocOlder"],
                                    card.docNow ? null : [page.keyName("cardDocRestore") + " back to this version", "cardDocRestore"],
                                    [page.keyName("cardDocRemove") + " off the shelf", "cardDocRemove"],
                                    [page.keyName("marginBack") + " the card", ""], [page.keyName("keys") + " keys", "keys"]])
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
