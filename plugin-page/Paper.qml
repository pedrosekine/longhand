import QtQuick
import "Shortcuts.js" as Sc
import "Answers.js" as Answers
import "Links.js" as Links

// The paper's room (plan.md item 15, step 2), moved out of Page.qml on
// 2026-11-16 (plan item 4): what the agent's pane holds beside a PDF of the
// vault — its marks as a list, the marks attached to the next message, the
// strip, the keys. `page` is the page; the conversation itself is the note
// room's (Page.qml), its pane DayPane.qml.
Item {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: pp
  required property Item page
  visible: false

  // ------------------------------------------------- the paper's room
  //
  // Reading a paper (plan.md item 15, step 2, 2026-11-15): with a PDF of
  // the vault open, the agent's pane is the paper's — one conversation for
  // the whole paper, never one per mark ("shared context makes more sense",
  // the student). The pane turns between the paper's marks, as a list, and
  // its chat: Enter on a row goes to the chat with that mark attached, Esc
  // comes back. Above the list a strip: all, highlights, questions (the
  // waiting ones first); Ctrl+Enter asks every waiting question at once.
  // `^` in the box attaches a mark, as `@` points at a block.
  // A PDF Zotero keeps is the agent's to read too (2026-12-08, Pedro: "Yes,
  // any Zotero PDF"), its room known as `zotero:<key>` on every computer.
  function zoteroOf(pane) { return pane && pane.read && pane.read.zotero && pane.read.zotero.key ? String(pane.read.zotero.key) : "" }
  readonly property bool shown: page.pdfShown && page.pdfRel !== "" && (!Links.isAbs(page.pdfRel) || pp.zoteroOf(page.pdfItem) !== "")
  // A paper on its tab beside the note (2026-12-06, Pedro: "how to see the
  // notes that a person made about an article while in this
  // visualization"): the pane's chat held to it is its room too, its marks
  // listed as the paper in the middle has them. `item` and `rel` are the
  // paper the room is about, whichever place it is in.
  readonly property Item besideItem: page.besideSheetRef ? page.besideSheetRef.pdfItem : null
  readonly property bool besideOn: !!page.beside && page.beside.kind === "pdf" && (!Links.isAbs(page.beside.rel) || pp.zoteroOf(pp.besideItem) !== "")
    && page.noteRoom && page.paneHeld === page.beside.rel && !!pp.besideItem
  readonly property Item item: pp.besideOn ? pp.besideItem : page.pdfItem
  readonly property string rel: pp.besideOn ? page.beside.rel : page.pdfRel
  // What its chat is kept as: the path, or a Zotero PDF's `zotero:<key>`.
  readonly property string talk: Links.isAbs(pp.rel) && pp.zoteroOf(pp.item) !== "" ? "zotero:" + pp.zoteroOf(pp.item) : pp.rel
  readonly property bool askable: (pp.shown || pp.besideOn) && pp.paneAskable(pp.item)
  function paneAskable(pane) {
    return !!pane && (!Links.isAbs(pane.rel) || pp.zoteroOf(pane) !== "") && pane.read.text !== false && !pane.read.private
  }
  // Why a PDF open is not the agent's to read, said where it is asked.
  // One outside the vault and Zotero is read here, never given to the
  // agent: the vault and Zotero's PDFs are what it sees.
  function unaskableOf(pane) {
    return !pane ? "" : pane.read.private ? "a private PDF is never sent to the agent"
      : Links.isAbs(pane.rel) && pp.zoteroOf(pane) === "" ? "a PDF outside the vault and Zotero is never sent to the agent"
      : "this PDF has no words to ask about"
  }
  readonly property string unaskable: pp.unaskableOf(pp.item)
  readonly property bool room: page.noteRoom && ((pp.shown && page.paneHeld === "") || pp.besideOn)
  // The room of the paper a pane shows, before asking from it: the beside
  // paper's chat held to it, else the middle's.
  function toRoom(pane) {
    if (pane && pane.beside) { page.openPaperChat(pane.rel); return }
    if (!pp.room || pp.besideOn) page.openRoom("", true)
  }
  property var marks: []          // attached to the next message
  property bool listing: true        // the list, or the chat
  property string filter: "all"   // "all", "h", "q"
  // The row the keys are on: -1 is the first, the paper as a whole (asked
  // about with nothing attached: 2026-11-15, the student found no way to
  // just chat with the paper), then the marks from 0.
  property int at: -1
  property var kept: []           // Space on rows: kept, to attach together
  // Another paper in the room: where you were in it, marks or chat
  // (2026-12-06, Pedro: "every time I change tabs and come back to the
  // paper, it comes back to the overview … not having to restart the flow
  // every time"); its marks list only the first time.
  property var seen: ({})
  property string was: ""
  property string stashed: ""
  // Kept before the pane turns away from it (Page.chatFollowTab), the
  // marks attached with it: the pane clears them as it turns.
  function stash(rel) {
    rel = rel === undefined ? pp.rel : rel
    if (rel === "") return
    var s = Object.assign({}, pp.seen)
    s[rel] = { listing: pp.listing, at: pp.at, filter: pp.filter, marks: pp.marks.slice() }
    pp.seen = s
    pp.stashed = rel
  }
  onRelChanged: {
    if (pp.was !== "" && pp.stashed !== pp.was) pp.stash(pp.was)
    pp.stashed = ""
    pp.was = pp.rel
    var w = pp.seen[pp.rel]
    pp.reset()
    if (w) {
      pp.listing = w.listing; pp.filter = w.filter; pp.at = Math.min(w.at, pp.rows.length - 1)
      pp.marks = (w.marks || []).filter(function (id) { return !!pp.markById(id) })
    }
  }
  function reset() { pp.marks = []; pp.kept = []; pp.at = -1; pp.listing = true; pp.filter = "all" }
  // Which marks have had an answer: pointed at by a message answered.
  readonly property var answered: {
    var out = ({})
    var t = (pp.shown || pp.besideOn) && page.noteTalk && page.noteTalk.turns ? page.noteTalk.turns : []
    for (var i = 0; i + 1 < t.length; i++)
      if (t[i].role === "student" && t[i].marks && t[i + 1].role === "agent" && !t[i + 1].error)
        for (var k = 0; k < t[i].marks.length; k++) out[t[i].marks[k]] = true
    return out
  }
  // The paper's answers so far: the agent's turns that came back.
  readonly property int answers: {
    var t = (pp.shown || pp.besideOn) && page.noteTalk && page.noteTalk.turns ? page.noteTalk.turns : []
    return t.filter(function (x) { return x.role === "agent" && !x.error && !!x.text }).length
  }
  function markState(m) {
    if (m.kind !== "q") return m.note ? "note" : ""
    return pp.answered[m.id] ? "answered" : "waiting"
  }
  // The rows, as the strip shows them: in page order; questions with the
  // waiting ones first.
  readonly property var rows: {
    var ms = (pp.item && pp.item.read && pp.item.read.marks) ? pp.item.read.marks : []
    var f = pp.filter
    var rows = ms.filter(function (m) { return f === "all" || m.kind === f })
    if (f === "q") rows = rows.filter(function (m) { return pp.markState(m) === "waiting" })
      .concat(rows.filter(function (m) { return pp.markState(m) !== "waiting" }))
    return rows
  }
  readonly property var waiting: ((pp.item && pp.item.read && pp.item.read.marks) ? pp.item.read.marks : [])
    .filter(function (m) { return m.kind === "q" && !pp.answered[m.id] })
  function count(kind) {
    var ms = (pp.item && pp.item.read && pp.item.read.marks) ? pp.item.read.marks : []
    return ms.filter(function (m) { return kind === "all" || m.kind === kind }).length
  }
  function markById(id) { return pp.item ? pp.item.markById(id) : null }
  function head(id) {
    var m = pp.markById(id)
    // Removed since (its chat still says it): said so, not by its bare name.
    if (!m) return "a mark since removed"
    return "p. " + m.page + " “" + (m.text.length > 48 ? m.text.slice(0, 48) + "…" : m.text) + "”"
  }
  function attach(id) {
    if (!pp.markById(id) || pp.marks.indexOf(id) >= 0) return
    pp.marks = pp.marks.concat([id])
  }
  function showList() {
    pp.listing = true
    page.dayMention = null
    later.call(function () { page.dayPaneItem.paperKeysRef.forceActiveFocus() })
  }
  function showChat() {
    pp.listing = false
    later.call(function () { page.dayPaneItem.dayFieldRef.forceActiveFocus() })
  }
  // A question just marked: its chat, with it attached, the words to come.
  function askAbout(id, pane) {
    pane = pane || pp.item
    if (!pp.paneAskable(pane)) return
    pp.toRoom(pane)
    pp.marks = [id]
    pp.showChat()
  }
  // A question's answer, from its mark hovered in the PDF (2026-11-16): the
  // chat opened at the exchange that answered it, lit a moment. False when
  // none has.
  function answerOf(id) {
    return Answers.forMark(page.noteTalk && page.noteTalk.turns ? page.noteTalk.turns : [], id)
  }
  function showAnswer(id, pane) {
    pane = pane || pp.item
    if (pane && pane.beside && !pp.besideOn) pp.toRoom(pane)
    var a = pp.answerOf(id)
    if (!a || !(pp.shown || pp.besideOn)) return false
    if (!pp.room) page.openRoom("", true)
    pp.marks = []
    pp.listing = false
    later.call(function () { page.dayPaneItem.showTurn(a.student); page.dayPaneItem.dayFieldRef.forceActiveFocus() })
    page.used("paper-talk", "answer-shown")
    return true
  }
  // An acronym the paper never spells out (plan.md item 18): asked in the
  // paper's chat, as a guess. Asked because the person pressed for it, on
  // the acronym, never by hovering.
  function askAcronym(short, pane) {
    pane = pane || pp.item
    if (!pp.paneAskable(pane)) { page.showHint(pp.unaskableOf(pane)); return false }
    pp.toRoom(pane)
    pp.marks = []
    pp.listing = false
    later.call(function () {
      page.sendDay("What does “" + short + "” stand for in this paper? It never spells it out, so answer with your best guess and say that it is one.")
      pp.showChat()
    })
    page.used("paper-talk", "acronym")
    return true
  }
  function pick(i) {
    var n = pp.rows.length
    pp.at = Math.max(-1, Math.min(n - 1, i))
    if (pp.item) {
      if (pp.at >= 0) pp.item.showMark(pp.rows[pp.at].id)
      else pp.item.picked = ""
    }
  }
  // To the mark in the PDF (2026-11-16): picked there, and the keys with
  // it, so m/q change its kind, n writes its note, x removes it — the way
  // to a mark the page will not let a click reach (one inside another).
  function edit(i) {
    pp.pick(i)
    if (pp.at < 0) return
    later.call(function () { if (pp.item) pp.item.keysRef.forceActiveFocus() })
  }
  // Every waiting question in one message, each by its name, the answer
  // to come back question by question (the runner asks for that).
  function askWaiting() {
    var w = pp.waiting
    if (w.length === 0) { page.showHint("no question is waiting"); return }
    pp.marks = w.map(function (m) { return m.id })
    var lines = w.map(function (m) { return "- " + m.id + (m.note ? ": " + m.note : "") })
    page.sendDay((w.length === 1 ? "My question:\n" : "My waiting questions, one by one:\n") + lines.join("\n"))
    pp.showChat()
    page.used("paper-talk", "ask-waiting")
  }
  function keyPressed(event) {
    if (page.anywhereKey(event)) return true
    if (page.chatSelectionKey(event, false)) return true
    var n = pp.rows.length
    if (Sc.hit(event, "paperAll")) { pp.filter = "all"; pp.at = -1; return true }
    if (Sc.hit(event, "paperHighlights")) { pp.filter = "h"; pp.at = -1; return true }
    if (Sc.hit(event, "paperQuestions")) { pp.filter = "q"; pp.at = -1; return true }
    if (Sc.hit(event, "paperAskWaiting")) { pp.askWaiting(); return true }
    if (Sc.hit(event, "paperUp")) { pp.pick(pp.at - 1); return true }
    if (Sc.hit(event, "paperDown")) { pp.pick(pp.at + 1); return true }
    // The ends, and `?`, as in every list (2026-11-25): `?` was typed
    // into the paper's chat.
    var seq = Sc.fromEvent(event)
    // Home is the very first row, the paper as a whole (2026-12-09, the
    // audit: it went to the first mark, past it).
    if (seq === "Home") { pp.pick(-1); return true }
    if (seq === "End") { pp.pick(pp.rows.length - 1); return true }
    if (Sc.hit(event, "keysHere")) { page.toggleKeys(); return true }
    if (Sc.hit(event, "paperKeep")) {
      var row = pp.rows[pp.at]
      if (!row) return true
      var i = pp.kept.indexOf(row.id)
      pp.kept = i >= 0 ? pp.kept.filter(function (x) { return x !== row.id }) : pp.kept.concat([row.id])
      return true
    }
    if (Sc.hit(event, "paperOpen")) {
      var r = pp.at >= 0 ? pp.rows[pp.at] : null
      var ids = pp.kept.length > 0 ? pp.kept.slice() : r ? [r.id] : []
      if (ids.length === 0) pp.marks = []      // the paper as a whole
      ids.forEach(pp.attach)
      pp.kept = []
      pp.showChat()
      return true
    }
    if (Sc.hit(event, "paperChat")) { pp.showChat(); return true }
    if (Sc.hit(event, "paperEdit")) { pp.edit(pp.at); return true }
    if (Sc.hit(event, "paperBack")) {
      if (pp.kept.length > 0) { pp.kept = []; return true }
      page.closeDay(); return true
    }
    // Typing in the list goes to the box, as a dashboard row's chat does:
    // the letter whole, a dead key's accent on it (page.typedChar).
    var typed = page.typedChar(event)
    if (typed !== "") {
      pp.showChat()
      later.call(function () { page.dayPaneItem.dayFieldRef.insert(page.dayPaneItem.dayFieldRef.cursorPosition, typed) })
      return true
    }
    if (page.deadMark !== "") return true
    return false
  }
  // `^` in the paper's box: its marks, narrowing as you type. `@`: the
  // other papers and notes the agent may see (2026-11-19, the student:
  // "@ a different paper so I can mention it to the agent"), as the day's
  // chat offers them, this paper left out; and the open tasks (2026-12-03,
  // "I cannot mention (@) a task"), never crowded out by the papers.
  function updateMention() {
    var f = page.dayPaneItem.dayFieldRef
    var before = f.text.substring(0, f.cursorPosition)
    var at = before.match(/(^|\s)@([^\s@]*)$/)
    if (at) {
      // Read again as a mention begins: a paper added since is offered too,
      // and tasks even if the dashboard has not been opened yet.
      if (!page.dayMention) { page.loadRefFiles(); if (!page.tasksRead) page.refreshTasks() }
      var aq = at[2].toLowerCase()
      var files = page.refFiles.filter(function (x) { return x.rel !== pp.rel && page.refMatches(x, aq) })
        .sort(function (a, b) { return a.kind === b.kind ? 0 : a.kind === "paper" ? -1 : 1 })
      var tasks = page.mentionTasks(aq, 8, false)
      var some = files.slice(0, Math.max(4, 8 - tasks.length))
      var items = some.map(page.refItem).concat(tasks.slice(0, 8 - some.length))
      page.dayMention = { start: f.cursorPosition - at[2].length - 1, query: at[2], items: items }
      if (page.dayMentionFocus > items.length - 1) page.dayMentionFocus = Math.max(0, items.length - 1)
      return
    }
    var m = before.match(/(^|\s)\^([^\s^]*)$/)
    if (!m) { page.dayMention = null; return }
    var q = m[2].toLowerCase()
    var ms = (pp.item && pp.item.read && pp.item.read.marks) ? pp.item.read.marks : []
    var items = ms.filter(function (x) { return q === "" || x.text.toLowerCase().indexOf(q) >= 0 || x.id === q })
      .slice(0, 8).map(function (x) { return { mark: x.id, head: pp.head(x.id) } })
    page.dayMention = { start: f.cursorPosition - m[2].length - 1, query: m[2], sigil: "^", items: items }
    if (page.dayMentionFocus > items.length - 1) page.dayMentionFocus = Math.max(0, items.length - 1)
  }
}
