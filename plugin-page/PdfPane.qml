import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls as QC
import QtQuick.Pdf
import qs.Commons
import qs.Ui
import "Shortcuts.js" as Sc
import "PdfPlaces.js" as Places
import "PdfMarks.js" as Marks
import "Answers.js" as Answers
import "Links.js" as Links
import "Layout.js" as Layout

// A PDF in the middle, in the note's place (docs/files.md, step 5,
// 2026-10-27): its pages one under the next, fitted to the column, drawn as
// they come into view (PdfPages.qml, Longhand's own view since 2026-11-22:
// docs/explorations/pdf-view). Loaded only while a PDF is open — the document and its
// pages are let go of when it closes — so a page that never opens a PDF
// pays nothing for it. Read only: a PDF is not written here.
//
// Keys (Shortcuts.js, "in a PDF"): arrows or j/k scroll, PgUp/PgDn and
// Space a page, Home/End the ends, Ctrl+F finds, + / - / 0 size it, o opens
// it in its own application, Esc closes it (back to the note under it).
//
// Find (Ctrl+F or /, 2026-11-17): `longhand-read search` finds the words as
// a mark's are found, loosely — a word broken over a line, a ligature, an
// accent never hides one; a capital typed makes the case count. As letters
// are typed the next place from where it is read is shown, every place lit
// on the pages and listed with the words round it; Enter goes on, Shift+
// Enter back, ↑/↓ too, a row clicked to it. Esc closes, leaving the view
// where it was found, and the back key returns to where the reading was.
// Words selected when it opens are what it finds.
//
// Each PDF opens where it was left (plan.md, item 9, "Left by the build"):
// the page, how far down it, the size, kept in pdfs.json in the state
// folder by the file's path. Never in the vault: it is the machine's.
//
// Marks (plan.md, item 15, 2026-11-15): words selected with the mouse, then
// `m` keeps them as a highlight and `q` as a question; a mark clicked is
// picked, and then `m`/`q` switch its kind and `x`/Del/Backspace remove it
// (Esc, or a click on the page away from the marks, lets go of it);
// `c` comments on the words selected (a highlight is made for them), else
// on the mark picked, else the last one made; a comment is written under
// its quote and never asks the agent (2026-12-05, `n` before). Every
// mark is kept in the paper's reading note in the vault by
// `longhand-read`, which also finds its words on the page again and hands
// back the rectangles drawn here, over each page drawn (`marksLayer`, the
// view's `overlay`).
//
// Acronyms (plan.md item 18, 2026-11-16): `longhand-read acronyms` finds,
// once per paper, what each acronym stands for where the paper spells it
// out, and every place each is written. Hovered, one says so and on which
// page; a click or Enter goes there (the words lit a moment), and the
// page's back key returns to where it was read. One the paper never spells
// out says so, and Enter asks the paper's chat, as a guess. `a` lists them
// all, every one underlined on the pages while the list is open.
//
// A mark hovered says what came of it (2026-11-16): a question, the first
// sentences of its answer in the paper's chat (Answers.js), and Enter opens
// the chat at that exchange; a question not asked yet says so, and Enter
// asks it; a highlight with a note shows the note. Enter does the same for
// the mark clicked. A click still picks a mark, to change or remove it.
Item {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: pane
  required property Item page
  property string rel: ""
  property alias keysRef: keys
  property alias findRef: findField
  property alias findBarRef: findBar
  property alias noteRef: noteField
  property alias acroFieldRef: acroField
  property alias keyFieldRef: keyField
  // What the tip under the pointer says, for the harness.
  readonly property string tipSays: acroTipBox.has ? (acroTipAsked.visible ? acroTipAsked.text + " | " : "") + acroTipLine.text + " | " + acroTipMore.text : ""
  property real zoom: 1                 // over the column's width
  property bool finding: false
  readonly property var view: loader.item ? loader.item.view : null
  readonly property int pages: loader.item ? loader.item.doc.pageCount : 0
  // The page being read: the one across the view's middle.
  readonly property int current: pane.view ? pane.view.currentPage : 0
  readonly property bool ready: loader.item ? loader.item.doc.status === PdfDocument.Ready : false
  readonly property string error: loader.item && loader.item.doc.status === PdfDocument.Error ? "this PDF could not be read" : ""

  // Where each PDF was left: path → { page, frac, zoom, at } (PdfPlaces.js).
  property var places: ({})
  // False until the PDF just opened is back at its place, so the scroll that
  // opening makes is never taken for where it was left.
  property bool settled: false
  // The place it opened at, or null at the top (the harness reads it).
  property var resumed: null

  // The paper's marks, as longhand-read last said: its note, tags, marks
  // (each with its rectangles), how many could not be placed, whether the
  // PDF has words at all.
  property var read: ({ marks: [], unplaced: 0, text: true, note: "", tags: [] })
  // A mark to show once the PDF is open and its marks are read (a waiting
  // question picked in a project's view, 2026-11-16); "" when none.
  property string showAfter: ""
  // Asked for while its paper is already open and read, nothing else would
  // show it: no arrival, no fresh read (seen 2026-11-19, a second question
  // picked in the project's list did nothing). Later, once whatever opens
  // in the same breath has opened; a paper still opening bails here and
  // shows it on arrival.
  onShowAfterChanged: if (showAfter !== "") later.call(pane.showPending)
  // Words to light once the PDF is open (a quote of another paper in a
  // chat, 2026-11-19): { page, words }, null when none.
  property var flashAfter: null
  onFlashAfterChanged: if (flashAfter) later.call(pane.showPending)
  // A page to go to once the PDF is open (a link's #page=12, a citation of
  // the agent's): { page (from 0), y (points down it) }, null when none.
  // Arriving, it is put there at once (arrive); already open, glided to,
  // the back key returning.
  property var pageAfter: null
  // In the sheet beside the note (Page.qml, besideOn): Esc goes back to
  // the note, the paper kept as its tab; Ctrl+W closes the tab.
  property bool beside: false
  onPageAfterChanged: if (pageAfter) later.call(pane.showPending)
  function showPending() {
    if (pane.pageAfter && pane.settled) {
      var g = pane.pageAfter
      pane.pageAfter = null
      pane.jumpAway("link", Math.max(0, Math.min(pane.pages - 1, g.page)), g.y || 0)
    }
    if (pane.flashAfter && pane.settled) {
      var w = pane.flashAfter
      pane.flashAfter = null
      pane.flash(w.page, w.words)
    }
    if (pane.showAfter === "" || !pane.settled || !pane.markById(pane.showAfter)) return
    var id = pane.showAfter
    pane.showAfter = ""
    pane.showMark(id)
  }
  property string picked: ""            // a mark clicked
  property string lastMade: ""          // the last mark made while it is open
  property string readError: ""
  // Said in the foot a moment, then the foot is back (2026-11-27: an error
  // stayed, over the page number and every word of the foot, until another
  // PDF was opened).
  Timer { id: readErrorTimer; interval: 6000; onTriggered: pane.readError = "" }
  onReadErrorChanged: if (readError !== "") readErrorTimer.restart(); else readErrorTimer.stop()
  // Not an error, said the same way: "removed · u brings it back".
  property string footSaid: ""
  Timer { id: footSaidTimer; interval: 6000; onTriggered: pane.footSaid = "" }
  function say(t) { pane.footSaid = t; footSaidTimer.restart() }
  // The mark last removed, to bring back (`u`): { id, kind, page, text,
  // note, day }; null when none. One deep, for this paper only.
  property var removed: null
  property bool noting: false
  property string notingId: ""
  // A comment being written when its paper was left (another paper or a
  // note opened, the page put away): { rel: { id, text } }, its field
  // opened again with its words when the paper is (2026-12-09: they were
  // dropped, where a click away keeps them). For this session only.
  property var noteDrafts: ({})
  property string relShown: ""
  // The project asked for on a paper's first mark: the projects, narrowing
  // as a name or tag is typed.
  property bool askingTag: false
  property string pendingAskMark: ""
  property string pendingCommentMark: ""  // the same for a comment (`c` on words): its field opens after
  property int tagFocus: 0
  property string tagSaid: ""          // "#thesis": said a moment in the foot, once given
  Timer { id: tagSaidTimer; interval: 4000; onTriggered: pane.tagSaid = "" }
  readonly property var tagChoices: {
    var q = tagField.text.toLowerCase().replace(/^#/, "")
    return page.projects.filter(function (p) {
      return q === "" || String(p.tag).toLowerCase().indexOf(q) >= 0 || String(p.name).toLowerCase().indexOf(q) >= 0
    }).slice(0, 8)
  }
  function askProject() {
    pane.askingTag = true
    pane.tagFocus = 0
    tagField.text = ""
    tagField.forceActiveFocus()
  }
  // `away`: a press went elsewhere (pressedAway): none chosen, and they are
  // left where they went; a question waiting is not opened in the chat
  // then, which would take them again (it stays a mark, Enter asks it).
  function chooseProject(tag, away) {
    pane.askingTag = false
    pane.jumpingPage = false
    if (tag) { pane.readRun(["tag", "--tag", tag]); pane.tagSaid = "#" + tag; tagSaidTimer.restart(); page.used("pdf", "project") }
    var ask = pane.pendingAskMark, comment = pane.pendingCommentMark
    pane.pendingAskMark = ""
    pane.pendingCommentMark = ""
    if (away) return
    if (ask !== "") later.call(function () { page.paper.askAbout(ask, pane) })
    else if (comment !== "") later.call(function () { pane.picked = comment; pane.startNote() })
    else keys.forceActiveFocus()
  }
  // The paper's acronyms (longhand-read acronyms): short → { short, long,
  // page, rects, defined }, and where each is written, page → [{ r, a }].
  property var acro: ({ byShort: {}, list: [], spots: {} })
  property var hoverAcro: null          // { a, item, page }: the one under the pointer
  property bool tipOn: false           // a tip shown (a moment after the pointer stops)
  property bool acroListing: false      // `a`: the list open, every acronym underlined
  property int acroFocus: 0
  property bool acroLoaded: false       // read for this paper (none found is read too)
  // Where each jump left from, the last on top: a definition gone to, a
  // link followed, a page typed, a quote of the agent's, a mark chosen in
  // the paper's list, a place found (2026-11-27: one deep, and kept only by
  // the first three, so the back key after checking a quote closed the
  // PDF instead of returning to where it was read).
  property var jumpBacks: []
  readonly property var jumpBack: pane.jumpBacks.length ? pane.jumpBacks[pane.jumpBacks.length - 1] : null
  // The last jump kept: its kind and where it lands, so steps of one kind
  // in a row (the paper's marks one after another) keep one way back.
  property string jumpKind: ""
  property real jumpLanding: -1
  readonly property var acroChoices: {
    var q = acroField.text.trim().toLowerCase()
    return pane.acro.list.filter(function (x) {
      return q === "" || x.short.toLowerCase().indexOf(q) === 0 || (x.long || "").toLowerCase().indexOf(q) >= 0
    }).sort(function (a, b) {
      // What starts with the letters typed first, then those spelled out, then by their letters (Qt's sort is not
      // stable, so the order is said whole).
      var sa = a.short.toLowerCase().indexOf(q) === 0 ? 0 : 1, sb = b.short.toLowerCase().indexOf(q) === 0 ? 0 : 1
      if (sa !== sb) return sa - sb
      if (a.defined !== b.defined) return a.defined ? -1 : 1
      return a.short.toLowerCase() < b.short.toLowerCase() ? -1 : a.short.toLowerCase() > b.short.toLowerCase() ? 1 : 0
    })
  }
  // `T`: the PDF's contents, as its outline lists them (2026-12-09 audit).
  // The outline is read once a paper, the first time it is asked for
  // (readContents), and kept flat: { title, level, page (from 0), y }.
  property bool tocListing: false
  property int tocFocus: 0
  property bool tocRead: false
  property var tocRows: []
  readonly property var tocChoices: {
    var q = tocField.text.trim().toLowerCase()
    if (q === "") return pane.tocRows
    return pane.tocRows.filter(function (r) { return r.title.toLowerCase().indexOf(q) >= 0 })
  }
  function openContents() {
    if (!pane.ready || !loader.item) return
    if (!pane.tocRead) { pane.readContents(); return }
    if (pane.tocRows.length === 0) { pane.say("this PDF lists no contents of its own"); return }
    pane.tocListing = true
    pane.tocFocus = 0
    tocField.text = ""
    tocField.forceActiveFocus()
    page.used("pdf", "contents")
  }
  // Read when first asked for: a model made for the moment, its rows kept
  // flat (Places.outline), and let go of.
  function readContents() {
    var m = tocModel.createObject(pane, { document: loader.item.doc })
    pane.tocRows = m ? Places.outline(m, 2000) : []
    if (m) m.destroy()
    pane.tocRead = true
    pane.openContents()
  }
  function tocPick() {
    var r = pane.tocChoices[pane.tocFocus]
    pane.closeContents()
    if (r) pane.tocGo(r)
  }
  function tocGo(r) {
    pane.jumpAway("contents", Math.max(0, Math.min(pane.pages - 1, r.page)), Math.max(0, r.y - 30))
    keys.forceActiveFocus()
  }
  function closeContents(away) {
    pane.tocListing = false
    if (!away) keys.forceActiveFocus()
  }

  function acroRead(o) {
    var by = {}, list = []
    ;(o.acronyms || []).forEach(function (x) { by[x.short] = { short: x.short, long: x.long, page: x.page, rects: x.rects, defined: true }; list.push(by[x.short]) })
    ;(o.undefined || []).forEach(function (x) { by[x.short] = { short: x.short, long: "", page: x.page, count: x.count, defined: false }; list.push(by[x.short]) })
    pane.acro = { byShort: by, list: list, spots: o.spots || {} }
    pane.acroLoaded = true
  }
  function esc(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
  // A place found, as a row: a few words before it, it, the words after.
  function findRow(h) {
    var before = h.before.length > 42 ? "…" + h.before.substring(h.before.length - 42).replace(/^\S*\s/, "") : h.before
    return pane.esc(before) + (before ? " " : "") + "<b><font color=\"" + page.foreground + "\">" + pane.esc(h.match) + "</font></b> " + pane.esc(h.after)
  }
  function acroOn(index) { return pane.acro.spots[String(index)] || [] }
  // Is the spot `r` on page `index` (from 0) the place the acronym is spelled out?
  function acroIsDef(a, index, r) {
    var d = pane.acro.byShort[a]
    if (!d || !d.defined || d.page - 1 !== index) return false
    var cx = r[0] + r[2] / 2, cy = r[1] + r[3] / 2
    return d.rects.some(function (q) { return cx >= q[0] && cx <= q[0] + q[2] && cy >= q[1] && cy <= q[1] + q[3] })
  }
  function acroHover(a, item, index) {
    pane.hoverAcro = { a: a, item: item, page: index }
    pane.tipWait()
  }
  function acroLeave(item) {
    if (!pane.hoverAcro || pane.hoverAcro.item !== item) return
    tipLeaveTimer.restart()
  }
  function tipWait() {
    tipLeaveTimer.stop()
    if (!pane.tipOn) tipShowTimer.restart()
  }
  // The marks under the pointer (one inside another: both), each a
  // rectangle of it: { id, item, area }. The smallest is the one meant.
  property var markHovers: []
  readonly property var hoverMarkAt: {
    var best = null
    for (var i = 0; i < pane.markHovers.length; i++)
      if (!best || pane.markHovers[i].area < best.area) best = pane.markHovers[i]
    return best
  }
  readonly property string hoverMark: pane.hoverMarkAt ? pane.hoverMarkAt.id : ""
  // A mark's size, all its lines: as a click weighs it (PdfMarks.pick), so
  // the one hovered is the one a click there picks (2026-11-27: hovered by
  // one line's rectangle, a question's short last line beat the highlight
  // the click picked).
  function markArea(id) {
    var m = pane.markById(id)
    return m ? Marks.area(m) : Infinity
  }
  function markHover(id, item, area) {
    pane.markHovers = pane.markHovers.filter(function (h) { return h.item !== item }).concat([{ id: id, item: item, area: area }])
    pane.tipWait()
  }
  function markLeave(item) {
    pane.markHovers = pane.markHovers.filter(function (h) { return h.item !== item })
    if (pane.markHovers.length === 0 && !pane.hoverAcro) tipLeaveTimer.restart()
  }
  // What was marked in Zotero's own reader, under the pointer: { a, item }.
  // Its tip is the marks' own, by it (2026-12-09, the audit: it was said in
  // the hint line at the window's top, far from the words).
  property var hoverZotero: null
  function zoteroHover(a, item) {
    pane.hoverZotero = { a: a, item: item }
    pane.tipWait()
  }
  function zoteroLeave(item) {
    if (!pane.hoverZotero || pane.hoverZotero.item !== item) return
    pane.hoverZotero = null
    if (pane.markHovers.length === 0 && !pane.hoverAcro) tipLeaveTimer.restart()
  }
  // What a mark's tip says: { line (styled), more (plain) }, or null.
  function markTip(id) {
    var m = pane.markById(id)
    if (!m) return null
    if (m.kind !== "q") return m.note ? { line: pane.esc(m.note), more: "your comment · " + page.keyName("pdfNote") + " edits it"
      + (page.paper.paneAskable(pane) ? " · " + page.keyName("pdfGo") + " talks about it in the paper's chat" : "") } : null
    var a = Answers.forMark(page.noteTalk && page.noteTalk.turns ? page.noteTalk.turns : [], id)
    if (a) {
      var g = Answers.gist(a.text, 260)
      return { asked: Answers.gist(a.asked, 200).text, line: pane.esc(g.text), more: page.keyName("pdfGo") + " opens it in the paper's chat"
        + (a.more > 0 ? " · " + a.more + (a.more === 1 ? " more answer" : " more answers") + " after it" : "") }
    }
    if (page.dayPending && (page.dayPending.marks || []).indexOf(id) >= 0) return { line: "<i>being answered…</i>", more: "" }
    if (!page.paper.paneAskable(pane)) return { line: "<i>your question</i>", more: pane.read.private || Links.isAbs(pane.rel) ? page.paper.unaskableOf(pane) : "" }
    return { line: "<i>your question, not asked yet</i>", more: page.keyName("pdfGo") + " asks it" }
  }
  // Enter on a mark: an answered question's exchange in the chat; else the
  // paper's chat with it attached, for the words to be typed — a question
  // not asked yet, or a highlight to talk about (2026-11-17: Enter on a
  // highlight wrote its note, as `n` does, and nothing took a highlight to
  // the agent from the page; now Enter does here what it does on a row of
  // the paper's marks). Nothing is sent by Enter.
  function markGo(id) {
    var m = pane.markById(id)
    if (!m) return false
    pane.tipOn = false
    pane.markHovers = []
    if (m.kind === "q" && page.paper.showAnswer(id, pane)) return true
    if (!page.paper.paneAskable(pane)) {
      pane.readError = page.paper.unaskableOf(pane)
      return true
    }
    page.paper.askAbout(id, pane)
    return true
  }
  Timer {
    id: tipShowTimer
    // As every hint waits (Tip.qml): warm, at once (2026-11-25, the mouse pass).
    interval: page.tipWarm ? 0 : 500
    onTriggered: {
      pane.tipY = pane.view ? pane.view.flick.contentY : 0
      pane.tipOn = pane.tipHas()
    }
  }
  // A scroll takes the word from under the tip: it goes. Not the view
  // settling a pixel or two after a jump (2026-11-16: it let go of the
  // acronym hovered just after End, so Enter did nothing).
  property real tipY: 0
  function tipScrolled() {
    if (!pane.tipOn || !pane.view || Math.abs(pane.view.flick.contentY - pane.tipY) < page.sp(12)) return
    pane.tipOn = false
    pane.hoverAcro = null
    pane.markHovers = []
    pane.hoverZotero = null
  }
  Timer { id: tipLeaveTimer; interval: 180; onTriggered: { pane.hoverAcro = null; pane.tipOn = pane.tipHas() } }
  // Something to say under the pointer: an acronym, or a mark with a tip (a
  // highlight with no note has none).
  function tipHas() {
    return pane.hoverAcro !== null || (pane.hoverMarkAt !== null && pane.markTip(pane.hoverMarkAt.id) !== null) || pane.hoverZotero !== null
  }
  // To where the paper spells it out: the place read now kept for the back
  // key, the words lit a moment. One it never spells out: its chat asked.
  function acroGo(a) {
    var d = pane.acro.byShort[a]
    if (!d) return
    pane.hoverAcro = null
    pane.tipOn = false
    if (!d.defined) { page.paper.askAcronym(a, pane); return }
    var box = { page: d.page - 1, rects: d.rects }
    pane.flashMissed = ""
    pane.flashBoxes = [box]
    pane.goToBox(box, "acronym")
    flashTimer.restart()
    keys.forceActiveFocus()
    page.used("pdf", "acronym")
  }
  // The back key: to where the last jump left from.
  function jumpReturn() {
    var n = pane.jumpBacks.length
    if (n === 0 || !pane.view || !loader.item) return
    var p = pane.jumpBacks[n - 1]
    pane.jumpBacks = pane.jumpBacks.slice(0, n - 1)
    var h = loader.item.doc.pagePointSize(p.page).height
    pane.jumpTo(p.page, p.frac * h)
    page.used("pdf", "acronym-back")
  }
  function openAcronyms() {
    // Still being read (a large paper, just opened): said so, not "none".
    if (!pane.acroLoaded) { pane.say("still reading the paper's acronyms…"); return }
    if (pane.acro.list.length === 0) { pane.readError = "no acronyms found in this paper"; return }
    pane.acroListing = true
    pane.acroFocus = 0
    acroField.text = ""
    acroField.forceActiveFocus()
    page.used("pdf", "acronyms")
  }
  // Enter in the list: the row chosen, gone to.
  function acroPick() {
    var c = pane.acroChoices[pane.acroFocus]
    pane.closeAcronyms()
    if (c) pane.acroGo(c.short)
  }
  function closeAcronyms(away) {
    pane.acroListing = false
    if (!away) keys.forceActiveFocus()
  }
  // A press outside a popover that takes typing — on the pages, in another
  // pane — closes it as Esc does, but leaves the keys where the click puts
  // them (2026-11-25, the mouse pass; the page's `pressedAt`). A press,
  // not the keys leaving: the page moves them itself on its way (a note
  // read, a jump), and that closed them under the keys. What was open at
  // the press is closed after the click is done, so a click that opens one
  // is not taken for leaving it.
  // (x, y) in the pane over one of its boxes that shows (find, go to page,
  // note, project question, acronyms): not the pages.
  function overBox(x, y) {
    var boxes = [findBar, gotoField, noteBar, tagAsk, acroList, tocList, keyField]
    for (var i = 0; i < boxes.length; i++) {
      var b = boxes[i]
      if (!b || !b.visible) continue
      var q = b.mapFromItem(pane, x, y)
      if (q.x >= 0 && q.y >= 0 && q.x < b.width && q.y < b.height) return true
    }
    return false
  }
  function outsideOf(item, at) {
    if (!item || !item.visible) return true
    var q = item.mapFromItem(null, at.x, at.y)
    return q.x < 0 || q.y < 0 || q.x > item.width || q.y > item.height
  }
  Connections {
    target: pane.page
    function onPressedAt(at) {
      if (!pane.visible) return
      var was = { find: pane.finding && pane.outsideOf(findBar, at), go: pane.jumpingPage && pane.outsideOf(gotoField, at),
                  note: pane.noting && pane.outsideOf(noteBar, at), tag: pane.askingTag && pane.outsideOf(tagAsk, at),
                  acro: pane.acroListing && pane.outsideOf(acroList, at), key: pane.keyAsking && pane.outsideOf(keyField, at),
                  toc: pane.tocListing && pane.outsideOf(tocList, at) }
      later.call(function () { pane.pressedAway(was) })
    }
  }
  function pressedAway(was) {
    if (was.find && pane.finding) pane.closeFind(true)
    if (was.go && pane.jumpingPage) pane.closeGoto(true)
    // A note with words in it waits for Enter or Esc: a click away never loses them.
    if (was.note && pane.noting && noteField.text.trim() === "") pane.closeNote(true)
    if (was.tag && pane.askingTag) pane.chooseProject("", true)
    if (was.acro && pane.acroListing) pane.closeAcronyms(true)
    if (was.toc && pane.tocListing) pane.closeContents(true)
    if (was.key && pane.keyAsking && keyField.text.trim() === "") pane.keyCancel(true)
  }

  // Words the agent quoted, shown where they are for a moment (never kept).
  property var flashBoxes: []
  property string flashMissed: ""
  // Opened from a row that proposes filing it (page.peekDocument): the foot
  // says the answers, E and D give them.
  readonly property bool asking: !pane.beside && !!page.pdfAsk && page.pdfAsk.src === pane.rel
  readonly property string askLine: !pane.asking ? "" : page.keyName("pdfFileIt") + " file it in " + (page.pdfAsk.title || page.pdfAsk.project)
    + " as “" + pane.cutTo(String(page.pdfAsk.name || "").replace(/\.pdf$/i, ""), 48) + "”   ·   "
    + page.keyName("pdfDecline") + " decline   ·   " + page.keyName("pdfClose") + " back"
  readonly property string statusLine: footStatus.visible ? footStatus.text : ""
  function cutTo(t, n) { return t.length <= n ? t : t.slice(0, n - 1).replace(/\s+$/, "") + "…" }
  // Marks are kept only for a PDF in the vault, or one Zotero keeps
  // (longhand-read says which, 2026-12-06), with words in it.
  readonly property bool markable: rel !== "" && (!Links.isAbs(rel) || !!read.zotero) && read.text !== false
  readonly property string readPath: (page.noteService.config && page.noteService.config.read)
    || (Quickshell.env("HOME") + "/.local/bin/longhand-read")
  property var readQueue: []
  property int selectionRev: 0

  visible: rel !== ""
  property bool readyForRel: false
  Component.onCompleted: {
    try { var o = JSON.parse(placesFile.text()); if (o && typeof o === "object") pane.places = o } catch (e) {}
    try { var d = JSON.parse(darkFile.text()); if (d && typeof d === "object") pane.darkPapers = d } catch (e) {}
    pane.readyForRel = true
    if (pane.rel !== "") pane.relLoaded()
  }
  onRelChanged: if (pane.readyForRel) pane.relLoaded()
  function relLoaded() {
    if (pane.relShown !== "" && pane.noting && pane.notingId !== "" && noteField.text.trim() !== "") {
      var kept = Object.assign({}, pane.noteDrafts)
      kept[pane.relShown] = { id: pane.notingId, text: noteField.text }
      pane.noteDrafts = kept
    }
    pane.relShown = pane.rel
    pane.zoom = 1; pane.finding = false; findField.text = ""; pane.clearFind()
    pane.settled = false; pane.resumed = null; pane.fitBase = 0
    pane.read = ({ marks: [], unplaced: 0, text: true, note: "", tags: [] })
    pane.wholePage = false
    pane.askingTag = false
    pane.jumpingPage = false
    pane.pendingAskMark = ""; pane.pendingCommentMark = ""; pane.commentAfter = ""
    pane.picked = ""; pane.lastMade = ""; pane.readError = ""; pane.noting = false; noteField.text = ""
    pane.footSaid = ""; pane.removed = null
    // What the paper left was still to be told (its state, its acronyms,
    // words to find) goes; a change to it still waiting (a mark, a
    // comment, a removal, a tag) is written all the same: each names its
    // own paper (--pdf). Until 2026-12-09 those went too, unsaid.
    pane.readQueue = pane.readQueue.filter(function (j) { return ["state", "acronyms", "find", "word"].indexOf(j.cmd[1]) < 0 })
      .map(function (j) { return { cmd: j.cmd, mark: false, ask: false, sel: "", acro: false } })
    pane.acro = ({ byShort: {}, list: [], spots: {} }); pane.acroLoaded = false
    pane.hoverAcro = null; pane.tipOn = false; pane.markHovers = []; pane.acroListing = false
    pane.tocListing = false; pane.tocRead = false; pane.tocRows = []
    pane.jumpBacks = []; pane.jumpKind = ""; pane.jumpLanding = -1
    // A scan being read is this paper's only: another's says nothing of it
    // (2026-11-27: its "reading the scan…" stayed on every PDF opened after).
    pane.ocrProgress = ocrProc.running && ocrProc.forRel === pane.rel ? ocrProc.last : null
    // Outside the vault too: whether Zotero keeps it, and its marks if so.
    if (pane.rel !== "") pane.readRun(["state"])
    if (pane.rel !== "") pane.readRun(["acronyms"], { acro: true })
    var draft = pane.noteDrafts[pane.rel]
    if (draft) {
      var rest = Object.assign({}, pane.noteDrafts)
      delete rest[pane.rel]
      pane.noteDrafts = rest
      pane.notingId = draft.id
      pane.picked = draft.id
      noteField.text = draft.text
      pane.noting = true
    }
    later.call(pane.arrive)
  }

  // Where the view is now, or null while there is nothing to read: the
  // page and how far down it at the view's top, or `down` (0 to 1) of the
  // way down the view. Read from where the view lays each page, which is
  // where `jumpTo` goes.
  function here(down) {
    if (!pane.view || !pane.ready) return null
    var f = pane.view.flick
    var at = pane.view.placeAt(f.contentY + (down || 0) * f.height)
    if (!at) return null
    at.zoom = pane.zoom
    if (pane.wholePage) at.whole = true
    return at
  }
  // A page down or up (PgDn, Space, PgUp): as far down the next page as
  // the view's top is down this one, when a page fits in the view. A page
  // taller than the view (fitted by its text on a laptop, or sized up) goes
  // a view at a time, a few lines kept (2026-11-27: Space from a page's
  // top went to the next page's, and the foot of every page went unread).
  function turn(d) {
    var at = pane.here()
    if (!at || !pane.view) return
    var f = pane.view.flick
    if (loader.item.doc.pagePointSize(at.page).height * pane.view.renderScale > f.height * 1.02) {
      pane.jumpKind = ""
      pane.view.glideTo(f.contentY + d * f.height * 0.88)
      return
    }
    var to = Math.max(0, Math.min(pane.pages - 1, at.page + d))
    if (to === at.page) return
    var h = loader.item.doc.pagePointSize(to).height
    pane.jumpTo(to, at.frac * h)
  }
  // Sideways, when sized up past the fit (or on a page wider than the
  // paper's others): ←/→ as Shift and the wheel do.
  function pan(dx) {
    if (!pane.view || !pane.view.canSideways()) return
    var f = pane.view.flick
    f.contentX = pane.view.clampX(f.contentX + dx)
  }
  // Note where this PDF is, now; Page.qml asks before it opens another or
  // closes this one, and a pause in scrolling asks too.
  function keep() {
    if (!pane.settled || pane.rel === "") return
    var at = pane.here()
    if (!at) return
    var next = Places.put(pane.places, pane.rel, at, Date.now())
    if (JSON.stringify(next) === JSON.stringify(pane.places)) return
    pane.places = next
    placesFile.setText(JSON.stringify(next) + "\n")
  }
  // The PDF is read: back to where it was left, or at the top.
  function arrive() {
    // The document must be this PDF, not the one before it (Qt writes a
    // URL's spaces decoded, so both are compared decoded).
    if (pane.settled || !pane.ready || !loader.item
        || decodeURIComponent(String(loader.item.doc.source)) !== decodeURIComponent(pane.url())) return
    var p = Places.get(pane.places, pane.rel, pane.pages)
    if (p) { pane.zoom = p.zoom; pane.wholePage = !!p.whole }
    later.call(function () {
      pane.fit()
      // Opened for a page (a link's #page=12, a citation): put there at
      // once, not where it was left and then glided from (2026-11-27: the
      // page was dropped, the PDF not being read yet).
      var go = pane.pageAfter
      pane.pageAfter = null
      if (go && pane.view) {
        pane.view.place(Math.max(0, Math.min(pane.pages - 1, go.page)), go.y || 0)
      } else if (p && pane.view) {
        var h = loader.item.doc.pagePointSize(p.page).height
        pane.view.place(p.page, p.frac * h)
        pane.resumed = p
      }
      pane.settled = true
      pane.showPending()
      // A comment left half written here: its field has the keys again.
      if (pane.noting) noteField.forceActiveFocus()
    })
  }

  function url() {
    // A path in the vault, or a whole one: an export written to Downloads.
    var v = pane.page.noteService.config.vault
    // A scan read (plan.md item 15, step 5): its copy with words, which
    // looks as the scan does; the scan itself is never written.
    var path = pane.read && pane.read.ocr ? pane.read.ocr : Links.isAbs(pane.rel) ? pane.rel : v + "/" + pane.rel
    return Links.fileUrl(path)
  }

  function scrollBy(dy) { if (pane.view) pane.view.scrollBy(dy) }
  // A jump to a place: page `index` (from 0), `y` points down it at the
  // view's top. It glides there up or down only, the page kept centred
  // (2026-11-19: Qt's own jump slid the page sideways), to where the view
  // lays the page (2026-11-22: Qt's view laid pages elsewhere than their
  // heights said after a resize far down, and a quote on page 14 went to
  // page 16).
  function jumpTo(index, y) {
    if (!pane.ready || !pane.view) return
    pane.jumpKind = ""
    pane.view.jumpTo(index, y)
  }
  // A jump the back key returns from: where it left is kept first. Jumps
  // of one kind in a row, the view still where the last put it (the
  // paper's marks stepped through, acronym after acronym), keep one way
  // back: to where they began.
  function jumpAway(kind, index, y) {
    if (!pane.ready || !pane.view) return
    var still = pane.jumpKind === kind && pane.jumpBacks.length > 0
      && (pane.view.gliding || Math.abs(pane.view.flick.contentY - pane.jumpLanding) < 4)
    // Already there: nowhere to come back from.
    var there = Math.abs(pane.view.flick.contentY - pane.view.placeOf(index, y)) < 4
    var from = pane.here()
    if (from && !still && !there) pane.jumpBacks = pane.jumpBacks.slice(-49).concat([from])
    pane.view.jumpTo(index, y)
    pane.jumpKind = kind
    pane.jumpLanding = pane.view.placeOf(index, y)
  }
  // A link inside the PDF: glided to, as any jump, and the back key
  // returns (a reference followed to the bibliography, then back).
  function followLink(link) {
    if (link.page < 0) { Qt.openUrlExternally(link.url); return }
    pane.jumpAway("link", link.page, Math.max(0, (link.location.y >= 0 ? link.location.y : 0) - 30))
    keys.forceActiveFocus()
    page.used("pdf", "link")
  }
  // Fitted by its text (2026-11-15): a paper's margins are a fifth of its
  // width or more, so the text, not the paper, is fitted to the column,
  // about the page's middle (the page stays centred): as large as the
  // text's farther side allows. A paper with even margins fills the
  // column; a lopsided one a little less, never cut. `0` switches to the
  // whole page and back. A PDF with no words (or too few) is fitted by its
  // first page's width.
  property bool wholePage: false
  readonly property var span: !pane.wholePage && pane.read && pane.read.span ? pane.read.span : null
  readonly property real spanPad: 14     // points kept beside the text
  // What the fit makes before the zoom: a pinch is taken back as the zoom
  // over it, so the next fit keeps it.
  property real fitBase: 0
  // Where the next size is taken about, in the view's pixels, and whether
  // the pictures wait for it to rest: { x, y, live }; null for the view's
  // top, the pages centred (a fit).
  property var zoomAbout: null
  // Sized about a point (2026-11-27: every size kept the view's top, so a
  // figure low in the view, sized up with Ctrl and the wheel, slid out of
  // it): the pointer's for the wheel, the view's middle for + and -.
  function zoomTo(z, x, y, live) {
    z = Math.max(0.3, Math.min(4, z))
    if (Math.abs(z - pane.zoom) < 1e-4) return
    pane.zoomAbout = { x: x, y: y, live: !!live }
    pane.zoom = z
  }
  function zoomStep(r) {
    var f = pane.view ? pane.view.flick : null
    pane.zoomTo(pane.zoom * r, f ? f.width / 2 : -1, f ? f.height / 2 : 0)
  }
  function fit(live) {
    if (!pane.view || !pane.ready) return
    var w = Math.max(100, pane.width)
    if (pane.span) {
      var mid = pane.span.w / 2
      var reach = Math.max(mid - pane.span.x0, pane.span.x1 - mid) + pane.spanPad
      pane.fitBase = (w / 2) / Math.max(1, reach)
    }
    // By the width most pages have: a landscape cover first is not the paper.
    else pane.fitBase = w / Math.max(1, pane.view.usualWidth || loader.item.doc.pagePointSize(0).width)
    var a = pane.zoomAbout
    pane.zoomAbout = null
    // The view's top kept where it is, the pages centred, unless sized about a point.
    pane.view.setScale(pane.fitBase * pane.zoom, a ? a.x : -1, a ? a.y : 0, a ? a.live : live === true)
  }
  // A pane's edge dragged: each step stretched, drawn sharp once it rests,
  // as a pinch is (2026-11-27: every pixel of the drag drew every page in
  // view again).
  function fitLive() { pane.fit(true) }
  onWidthChanged: later.call(pane.fitLive)
  onZoomChanged: { later.call(pane.fit); if (pane.settled) keepTimer.restart() }
  onWholePageChanged: if (pane.settled) keepTimer.restart()
  onSpanChanged: later.call(pane.fit)
  onReadyChanged: if (ready) { later.call(pane.fit); later.call(pane.arrive) }

  // A pause in scrolling notes the place.
  Timer { id: keepTimer; interval: 800; onTriggered: pane.keep() }
  Connections {
    target: pane.settled && pane.view ? pane.view.flick : null
    function onContentYChanged() { keepTimer.restart(); pane.tipScrolled(); if (pane.view.selectedText !== "") pane.selectionRev++ }
    // The selection's pill follows the words sideways too (2026-11-27).
    function onContentXChanged() { if (pane.view.selectedText !== "") pane.selectionRev++ }
  }
  Connections {
    target: pane.view
    // …and as the pages are sized.
    function onRenderScaleChanged() { if (pane.view.selectedText !== "") pane.selectionRev++ }
    // Words selected on a page bring the keys here, wherever they were (a
    // PDF opened from the Files tree leaves them in the sidebar): `m` and
    // `q` must reach the words just selected.
    function onSelectionMade(text) {
      pane.selectionRev++
      if (text !== "" && !pane.noting) keys.forceActiveFocus()
    }
    // A double click selects its word, a triple click its line (wordGot).
    function onWordAsked(index, x, y, line) { pane.askWord(index, x, y, line) }
    // A pinch sizes the view itself, about the fingers: taken as the zoom.
    function onPinched() { if (pane.fitBase > 0) pane.zoom = pane.view.renderScale / pane.fitBase }
  }
  FileView {
    id: placesFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/pdfs.json"
    blockLoading: true
    atomicWrites: true
    printErrors: false
    // Read again when written elsewhere: `longhand-read` moves a paper's
    // place with the paper (2026-11-16), and the next keep() must not
    // write the old record back over it.
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { var o = JSON.parse(text()); if (o && typeof o === "object") pane.places = o } catch (e) { console.warn("longhand.page pdfs.json: " + e) }
    }
  }

  // ---------------------------------------------------------- find

  property var findHits: []             // longhand-read search's: { page, rects, before, match, after }
  property var findOnPage: ({})         // page (from 0) → [{ r, i }]
  property int findTotal: 0             // how many there are (the first 500 are listed)
  property int findAt: -1               // the one shown
  property bool findCased: false        // a capital typed: the case counts
  property string findFor: ""           // the words the hits are for
  property string findSaid: ""          // "from the top again", a moment
  property var findFrom: null           // where the reading was before the first shown
  readonly property bool findBusy: searchProc.running || findTimer.running
  Timer { id: findTimer; interval: 120; onTriggered: pane.runFind() }
  Timer { id: findSaidTimer; interval: 2500; onTriggered: pane.findSaid = "" }

  function openFind() {
    if (pane.rel === "") return
    var sel = pane.selected(), was = findField.text
    if (sel) findField.text = sel.text.replace(/[\ufffe\u00ad]\s*/g, "").replace(/\s+/g, " ").trim().substring(0, 120)
    pane.finding = true
    pane.findFrom = null
    findField.forceActiveFocus()
    findField.selectAll()
    // The same words as before: their places again, from where it is now.
    if (findField.text === was) { findTimer.stop(); pane.runFind() }
    page.used("pdf", "find")
  }
  // The find field's keys; the rest are typed.
  // The note's find keys (2026-11-25): one find, moved in one place.
  function findKey(event) {
    if (page.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    if (Sc.hit(event, "findNext")) pane.findGo(1)
    else if (Sc.hit(event, "findPrev")) pane.findGo(-1)
    // Shift+Esc: closed, back where the reading was, as its key says
    // (2026-11-27: it stayed on the place found, as Esc does).
    else if (Sc.hit(event, "findBack")) pane.closeFind(false, true)
    else if (Sc.hit(event, "findClose") || Sc.hit(event, "findGo")) pane.closeFind()
    else if (Sc.hit(event, "pdfFind") && seq !== "/") findField.selectAll()
    else if (seq === "PgDn") pane.turn(1)
    else if (seq === "PgUp") pane.turn(-1)
    else return false
    return true
  }
  function clearFind() {
    findTimer.stop()
    pane.findHits = []; pane.findOnPage = ({}); pane.findTotal = 0; pane.findAt = -1
    pane.findFor = ""; pane.findSaid = ""; pane.findCased = false
  }
  // Esc: the view stays where it was found; the back key returns to where
  // the reading was, if it moved.
  // `back`: to where the reading was instead (Shift+Esc).
  function closeFind(away, back) {
    var from = pane.findFrom, now = pane.here()
    pane.finding = false
    pane.clearFind()
    var moved = from && now && (from.page !== now.page || Math.abs(from.frac - now.frac) > 0.02)
    if (moved && back && loader.item) pane.jumpTo(from.page, from.frac * loader.item.doc.pagePointSize(from.page).height)
    else if (moved) { pane.jumpBacks = pane.jumpBacks.slice(-49).concat([from]); pane.jumpKind = "" }
    pane.findFrom = null
    if (!away) keys.forceActiveFocus()
  }
  function runFind() {
    findTimer.stop()
    var q = findField.text.trim()
    if (q.length < 2 || pane.rel === "") { pane.clearFind(); return }
    if (searchProc.running) { searchProc.again = true; return }
    searchProc.command = [pane.readPath, "search", "--pdf", pane.rel, "--text=" + q]
    searchProc.running = true
  }
  function findDone(out) {
    var o = null
    try { o = JSON.parse(out) } catch (e) { o = null }
    if (!o || o.pdf !== pane.rel || !pane.finding || o.search !== findField.text.trim()) return
    var by = {}
    o.hits.forEach(function (h, i) {
      var k = String(h.page)
      by[k] = (by[k] || []).concat(h.rects.map(function (r) { return { r: r, i: i } }))
    })
    var start = pane.findStart(o.hits)
    pane.findHits = o.hits
    pane.findOnPage = by
    pane.findTotal = o.total
    pane.findCased = !!o.cased
    pane.findFor = o.search
    pane.findAt = -1
    if (start >= 0) pane.findShow(start)
  }
  // The first place at or after the one shown, else at or after the top of
  // the view: typing on narrows from where it is, never back to page 1.
  function findStart(hits) {
    if (hits.length === 0) return -1
    var from = null
    var cur = pane.findAt >= 0 ? pane.findHits[pane.findAt] : null
    if (cur) from = { page: cur.page, y: cur.rects[0][1] }
    else {
      var at = pane.here()
      if (at && loader.item) from = { page: at.page, y: at.frac * loader.item.doc.pagePointSize(at.page).height }
    }
    if (!from) return 0
    for (var i = 0; i < hits.length; i++)
      if (hits[i].page > from.page || (hits[i].page === from.page && hits[i].rects[0][1] >= from.y - 1)) return i
    pane.findSaid = "from the top again"
    findSaidTimer.restart()
    return 0
  }
  function findGo(d) {
    if (findTimer.running) { pane.runFind(); return }
    // Words typed still being looked for: the places found are the last
    // words', and Enter would step through them (2026-11-27).
    if (searchProc.running && pane.findFor !== findField.text.trim()) return
    var n = pane.findHits.length
    if (n === 0) return
    var i = pane.findAt + d
    if (i >= n) { i = 0; pane.findSaid = "from the top again"; findSaidTimer.restart() }
    else if (i < 0) { i = n - 1; pane.findSaid = "from the end again"; findSaidTimer.restart() }
    else pane.findSaid = ""
    pane.findShow(i)
  }
  function findShow(i) {
    var h = pane.findHits[i]
    if (!h) return
    if (pane.findFrom === null) pane.findFrom = pane.here()
    pane.findAt = i
    pane.reveal(h)
  }
  // A place brought into view, a third of the way down it, unless it is in
  // view already (above the find bar): the pages move only when they must.
  function reveal(box) {
    if (!pane.view || !box || !box.rects || box.rects.length === 0) return
    pane.revealX(box)
    var s = pane.view.renderScale, first = box.rects[0], last = box.rects[box.rects.length - 1]
    var top = pane.view.pageTop(box.page) + first[1] * s
    var foot = pane.view.pageTop(box.page) + (last[1] + last[3]) * s
    var bottom = pane.finding ? findBar.y : pane.height
    if (top >= page.sp(24) && foot <= bottom - page.sp(12)) return
    var room = (pane.finding ? findBar.y : pane.height) * 0.3
    pane.jumpTo(box.page, Math.max(0, first[1] - room / s))
  }
  // Sized up and moved sideways, a place in the other column is brought
  // across too (2026-11-27: only up or down, and it stayed out of view).
  function revealX(box) {
    if (!pane.view || !pane.view.canSideways() || !box || !box.rects || box.rects.length === 0) return
    var f = pane.view.flick, s = pane.view.renderScale, r = box.rects[0]
    var left = pane.view.pageLeft(box.page) + r[0] * s, right = left + r[2] * s
    if (left >= 0 && right <= f.width) return
    f.contentX = pane.view.clampX(f.contentX + left - f.width * 0.15)
  }
  Process {
    id: searchProc
    property bool again: false
    stdout: StdioCollector { id: searchOut; onStreamFinished: pane.findDone(searchOut.text) }
    stderr: StdioCollector {
      id: searchErr
      onStreamFinished: { var t = searchErr.text.trim(); if (t !== "") console.warn("longhand.page search: " + t) }
    }
    onRunningChanged: if (!running && again) { again = false; later.call(pane.runFind) }
  }

  // ---------------------------------------------------------- marks

  // One longhand-read command at a time, in the order asked. Each a job:
  // { cmd, mark (a mark made: its id is the one new), ask (a question: its
  // chat opens), sel (the words it was made from), acro }. What a job is
  // for goes with it (2026-11-27: kept on the pane, a mark made while the
  // paper's state was still being read was taken for that state's, and
  // its question's chat never opened).
  function readRun(args, job) {
    if (pane.rel === "") return
    var j = { cmd: [pane.readPath, args[0], "--pdf", pane.rel].concat(args.slice(1)),
              mark: !!(job && job.mark), ask: !!(job && job.ask), sel: job && job.sel ? job.sel : "", acro: !!(job && job.acro),
              word: job && job.word ? job.word : 0 }
    pane.readQueue = pane.readQueue.concat([j])
    pane.readNext()
  }
  function readNext() {
    if (readProc.running || pane.readQueue.length === 0) return
    readProc.job = pane.readQueue[0]
    readProc.command = readProc.job.cmd
    pane.readQueue = pane.readQueue.slice(1)
    readProc.running = true
  }
  // A mark being made: its words stay selected, the pill gone, until it
  // is drawn (2026-11-27: they were let go of at once, and for the moment
  // longhand-read takes they looked unmarked).
  readonly property bool marking: (readProc.running && !!readProc.job && readProc.job.mark)
    || pane.readQueue.some(function (j) { return j.mark })
  function readDone(out) {
    var o = null
    try { o = JSON.parse(out) } catch (e) { o = null }
    var job = readProc.job || {}
    if (!o || o.pdf !== pane.rel) return
    if (o.word !== undefined) { pane.wordGot(o); return }
    if (o.acronyms !== undefined) { pane.acroRead(o); return }
    if (o.found !== undefined && o.marks === undefined) { pane.flashDone(o); return }
    if (job.mark) {
      var before = (pane.read.marks || []).map(function (m) { return m.id })
      var fresh = o.marks.filter(function (m) { return before.indexOf(m.id) < 0 })
      if (fresh.length === 1) pane.lastMade = fresh[0].id
      // A comment asked for on these words (startNote): its field opens
      // on the mark just made.
      var commenting = pane.commentAfter !== "" && job.sel === pane.commentAfter
      if (commenting) pane.commentAfter = ""
      if (job.sel !== "" && pane.view && pane.view.selectedText === job.sel) pane.clearSelection()
      // The paper's first mark: its project, guessed when plain, else
      // asked once (Esc leaves it with none; its note can name one later).
      var askedProj = false
      if (fresh.length === 1 && (pane.read.marks || []).length === 0 && (o.tags || []).length === 0) {
        var guess = page.paperProject(pane.rel)
        if (guess !== "") { pane.readRun(["tag", "--tag", guess]); pane.tagSaid = "#" + guess; tagSaidTimer.restart() }
        else if (page.projects.length > 0) { pane.askProject(); askedProj = true }
      }
      // A question marked: its chat opens with it attached, for the
      // question in words; nothing is sent until Enter (plan.md item 15).
      // Wait for the project picker when this first mark opened it.
      if (fresh.length === 1 && fresh[0].kind === "q" && job.ask) {
        if (askedProj) pane.pendingAskMark = fresh[0].id
        else later.call(function () { page.paper.askAbout(fresh[0].id, pane) })
      }
      if (commenting && fresh.length === 1) {
        var made = fresh[0].id
        if (askedProj) pane.pendingCommentMark = made
        else later.call(function () { pane.picked = made; pane.startNote() })
      }
    }
    if (pane.picked !== "" && !o.marks.some(function (m) { return m.id === pane.picked })) pane.picked = ""
    pane.read = o
    pane.readError = ""
    // Not looked at yet: its key is found in the background (Page.lookupPdfKeys).
    if (o.key && (o.key.state === "new" || o.key.state === "due")) page.lookupPdfKeys([o.pdf])
    // Its reading behind Zotero's: written there a moment later (Page.sendToZotero).
    var zs = o.zotero && o.zotero.sent ? o.zotero.sent.state : ""
    if (zs === "new" || zs === "due" || (zs === "failed" && !job.mark)) page.sendToZotero(o.pdf, false)
    later.call(pane.showPending)
  }

  // ------------------------------------------------- how it is cited
  //
  // Its citation key in the foot (2026-12-09, Pedro: "go ahead with the
  // two"; agent/pdfkeys.py): `@gero1990design`, a click copies [@key]; a PDF
  // of the vault Zotero and no .bib know is given one by the DOI it names,
  // looked up as it opens. With none found, "give it its DOI" opens a box
  // to paste the DOI or the article's link into (a right click on a key
  // too, for a paper taken for another).
  readonly property var keyOf: pane.read && pane.read.zotero && pane.read.zotero.citekey
    ? { state: "zotero", citekey: String(pane.read.zotero.citekey), say: "", label: "", title: "" }
    : pane.read && pane.read.key ? pane.read.key : null
  readonly property bool keyLooking: { page.pdfKeysQueue; return !!pane.keyOf && pane.rel !== "" && page.pdfKeyBusy(pane.rel) }
  readonly property string keyWord: !pane.keyOf ? ""
    : pane.keyLooking ? "·  finding its citation key…"
    : pane.keyOf.citekey ? "·  @" + pane.keyOf.citekey
    : pane.keyOf.state === "new" || pane.keyOf.state === "due" ? ""
    : "·  no citation key: give its DOI"
  readonly property string keyTip: !pane.keyOf ? ""
    : pane.keyOf.citekey ? "Copy [@" + pane.keyOf.citekey + "] to cite it"
      + (pane.keyOf.state === "elsewhere" ? " (Zotero or your .bib has this paper)" : "")
      + (pane.keyOf.title ? ". Found as “" + pane.keyOf.title + "”" : "")
      + (pane.keyOf.state === "keyed" ? ". Right click if that is the wrong paper" : "")
    : (pane.keyOf.say ? pane.keyOf.say.charAt(0).toUpperCase() + pane.keyOf.say.slice(1) + ". " : "")
      + "Paste its DOI or the article's link to give it a key"
  property bool keyAsking: false
  function keyClicked(right) {
    if (!pane.keyOf || pane.keyLooking) return
    if (pane.keyOf.citekey && !(right && pane.keyOf.state === "keyed")) {
      page.copyPlain("[@" + pane.keyOf.citekey + "]", "[@" + pane.keyOf.citekey + "]")
      return
    }
    if (pane.keyOf.state === "zotero" || pane.keyOf.state === "bib") return
    pane.keyAsking = true
    keyField.text = ""
    keyField.forceActiveFocus()
  }
  function keyGive() {
    var t = keyField.text.trim()
    pane.keyAsking = false
    keys.forceActiveFocus()
    if (t !== "") page.givePdfDoi(pane.rel, t)
  }
  function keyCancel(away) {
    pane.keyAsking = false
    if (!away) keys.forceActiveFocus()
  }
  // Its reading in Zotero (2026-12-09, agent/zoteronotes.py): said in the
  // foot beside its key, a click on it showing the note in Zotero.
  readonly property var sentOf: pane.read && pane.read.zotero && pane.read.zotero.sent ? pane.read.zotero.sent : null
  readonly property bool sending: { page.zoteroSendQueue; return pane.rel !== "" && page.zoteroSending(pane.rel) }
  readonly property string sentWord: !pane.sentOf ? ""
    : pane.sending ? "·  writing it into Zotero…"
    : pane.sentOf.state === "sent" ? "·  in Zotero ✓"
    : pane.sentOf.state === "changed" ? "·  its Zotero note was changed there: kept"
    : pane.sentOf.state === "deleted" ? "·  its Zotero note was deleted: write it again"
    : pane.sentOf.state === "failed" ? "·  not in Zotero yet"
    : pane.sentOf.state === "refused" || pane.sentOf.state === "unsupported" || pane.sentOf.state === "alone" ? "·  not written into Zotero"
    : !page.zoteroWriteOn ? "" : pane.sentOf.state === "due" ? "·  to Zotero soon" : ""
  readonly property string sentTip: !pane.sentOf ? ""
    : pane.sentOf.state === "sent" ? "Your highlights, questions and comments are a note on this paper in Zotero, kept up to date. Click to see it there"
    : pane.sentOf.state === "changed" ? "Changed in Zotero since Longhand wrote it, so Longhand leaves it as you made it. Click to see it there; right click to write Longhand's over it (the changes made in Zotero are lost)"
    : pane.sentOf.state === "deleted" ? "Deleted in Zotero, so Longhand stopped writing it. Click to write it again"
    : pane.sentOf.state === "failed" ? (pane.sentOf.say ? pane.sentOf.say.charAt(0).toUpperCase() + pane.sentOf.say.slice(1) + ". " : "") + "Click to try now"
    : pane.sentOf.state === "unsupported" ? "Zotero 10 or newer takes notes from Longhand; this one does not. Click to try again"
    : pane.sentOf.state === "refused" || pane.sentOf.state === "alone" ? (pane.sentOf.say ? pane.sentOf.say.charAt(0).toUpperCase() + pane.sentOf.say.slice(1) + ". " : "") + "Longhand waits before asking again. Click to try now"
    : "Written into Zotero a moment after your last mark"
  function sentClicked(right) {
    var s = pane.sentOf ? pane.sentOf.state : ""
    if (pane.sending || s === "") return
    if ((s === "sent" || s === "changed") && !right && pane.sentOf.note) {
      Qt.openUrlExternally("zotero://select/library/items/" + pane.sentOf.note)
      return
    }
    if (s === "changed" && !right) return
    page.sendToZotero(pane.rel, s === "changed" || s === "deleted" || s === "refused" || s === "unsupported" || s === "alone")
  }
  Connections {
    target: pane.page
    function onZoteroSent(got) {
      if (!got || got.pdf !== pane.rel || !pane.read || !pane.read.zotero) return
      var r = Object.assign({}, pane.read)
      r.zotero = Object.assign({}, r.zotero, { sent: got })
      pane.read = r
    }
  }
  Connections {
    target: pane.page
    function onPdfKeysGot(papers, given) {
      for (var i = 0; i < papers.length; i++)
        if (papers[i].pdf === pane.rel && pane.read && pane.read.pdf === pane.rel) {
          var r = Object.assign({}, pane.read)
          r.key = papers[i]
          if (papers[i].label) r.name = papers[i].label
          pane.read = r
          // A DOI given by hand: what came of it, said for a moment.
          if (given) pane.say(papers[i].citekey && !papers[i].say ? "cited as [@" + papers[i].citekey + "] now · " + (papers[i].title || "")
                              : (papers[i].say || "no key found") + " · try again from the foot")
        }
    }
  }

  // Words quoted in the paper's chat, “like this” (p. 12): found on their
  // page (or around it) and lit there a moment, the page brought to them.
  function flash(page1, words) {
    pane.flashBoxes = []
    pane.flashMissed = ""
    pane.readRun(["find", "--page", String(page1), "--text=" + words])
  }
  function flashDone(o) {
    if (!o.boxes || o.boxes.length === 0) { pane.flashMissed = "not found on that page"; flashTimer.restart(); return }
    pane.flashBoxes = o.boxes
    pane.goToBox(o.boxes[0], "quote")
    flashTimer.restart()
  }
  Timer { id: flashTimer; interval: 2600; onTriggered: { pane.flashBoxes = []; pane.flashMissed = "" } }
  function flashOn(index) {
    var out = []
    for (var b = 0; b < pane.flashBoxes.length; b++)
      if (pane.flashBoxes[b].page === index) out = out.concat(pane.flashBoxes[b].rects)
    return out
  }
  // The view brought to a box's first line, a little above it; the back
  // key returns, `kind` saying what took it there.
  function goToBox(box, kind) {
    if (!pane.view || !box || !box.rects || box.rects.length === 0) return
    pane.revealX(box)
    pane.jumpAway(kind || "box", box.page, Math.max(0, box.rects[0][1] - 60))
  }
  // A mark chosen in the paper's list: shown and picked.
  function showMark(id) {
    var m = pane.markById(id)
    if (!m) return
    pane.picked = id
    if (m.boxes && m.boxes.length) pane.goToBox(m.boxes[0], "mark")
  }

  // The rectangles to draw on page `index` (from 0): { id, kind, r }.
  function rectsOn(index) {
    var out = []
    var ms = pane.read.marks || []
    for (var i = 0; i < ms.length; i++)
      for (var b = 0; b < ms[i].boxes.length; b++)
        if (ms[i].boxes[b].page === index)
          for (var r = 0; r < ms[i].boxes[b].rects.length; r++)
            out.push({ id: ms[i].id, kind: ms[i].kind, r: ms[i].boxes[b].rects[r] })
    return out
  }
  // What was marked in Zotero's own reader (2026-12-08, Pedro: "Yes, any
  // Zotero PDF"), on this page: drawn beside Longhand's marks in Zotero's
  // colour, never changed here (it is fixed in Zotero).
  readonly property var zoteroMarks: pane.read.zotero && pane.read.zotero.annotations ? pane.read.zotero.annotations : []
  function zoteroOn(index) {
    var out = []
    for (var i = 0; i < pane.zoteroMarks.length; i++) {
      var a = pane.zoteroMarks[i]
      for (var b = 0; b < (a.boxes || []).length; b++)
        if (a.boxes[b].page === index)
          for (var r = 0; r < a.boxes[b].rects.length; r++)
            out.push({ id: a.id, kind: a.kind, color: a.color, text: a.text, note: a.note, r: a.boxes[b].rects[r] })
    }
    return out
  }
  // Its tip's line: its comment, else its words, else what it is.
  function zoteroLine(a) {
    var said = a.note ? a.note : a.text && a.kind !== "h" ? a.text : ""
    return said !== "" ? pane.esc(said.length > 300 ? said.substring(0, 300) + "…" : said)
      : "<i>" + (a.kind === "c" ? "a comment in Zotero" : "highlighted in Zotero") + "</i>"
  }
  function markById(id) {
    var ms = pane.read.marks || []
    for (var i = 0; i < ms.length; i++) if (ms[i].id === id) return ms[i]
    return null
  }

  // A mouse drag selects words; it never moves the pages (PdfPages.qml).
  // The touchpad and a plain wheel scroll it as they do the note: the
  // pages' own Flickable, with TouchScroll's glide (2026-11-25). Ctrl and
  // Shift with the wheel come here (PdfPages.modifiedWheel); so does a
  // wheel over the pane where the pages are not.
  // `at`: where the pointer is, in the view's pixels (the view's top-left
  // is the pane's).
  function wheel(ev, at) {
    var t = pane.view ? pane.view.flick : null
    if (!t) { ev.accepted = false; return }
    // Ctrl and the wheel: larger or smaller, as = and - (2026-11-19: it
    // did nothing; only a pinch zoomed, Qt's own, and the next fit lost it),
    // about the pointer, the pictures drawn again once it rests.
    if (ev.modifiers & Qt.ControlModifier) {
      var steps = ev.angleDelta.y !== 0 ? ev.angleDelta.y / 120 : ev.pixelDelta.y / 40
      if (steps !== 0) pane.zoomTo(pane.zoom * Math.pow(1.1, steps), at ? at.x : t.width / 2, at ? at.y : t.height / 2, true)
      return
    }
    // The touchpad's travel times TouchScroll's gain: 2 on Omarchy (its
    // 0.4 taken back), the travel itself on Windows (2026-11-25, the mouse
    // pass: it was twice the note's speed there).
    var gain = (Qt.platform.os === "windows" || Qt.platform.os === "osx") ? 1 : 2
    var dy = ev.pixelDelta.y !== 0 ? ev.pixelDelta.y * gain : ev.angleDelta.y / 120 * page.sp(60)
    var dx = ev.pixelDelta.x !== 0 ? ev.pixelDelta.x * gain : ev.angleDelta.x / 120 * page.sp(60)
    // Shift and the wheel: sideways, as a wide table in the note does
    // (2026-11-25, the mouse pass), when it is sized up past the fit; fitted,
    // there is nowhere sideways to go, and it does nothing (it jumped down).
    if (ev.modifiers & Qt.ShiftModifier) {
      if (!pane.view.canSideways()) return
      if (dx === 0) { dx = dy; dy = 0 }
    }
    if (dy !== 0) pane.scrollBy(-dy)
    // Sideways only when it is sized up past the fit: fitted, the margins
    // beside the text are out of view on purpose.
    if (dx !== 0 && pane.view.canSideways()) t.contentX = pane.view.clampX(t.contentX - dx)
  }
  WheelHandler {
    id: paneWheel
    target: null
    onWheel: function (ev) { pane.wheel(ev, paneWheel.point.position) }
  }

  // Dark pages (plan.md item 15, step 4): `i` draws the paper's pages in
  // the theme's colours — white paper the ground, black ink the text, a
  // figure's colours kept (dark-page.frag) — off by default, kept per paper
  // in pdf-dark.json in the state folder.
  property var darkPapers: ({})
  // The page's ground: the sheet's, a breath towards the ink, so a page's
  // edge still shows against the pane.
  readonly property color darkGround: Qt.tint(page.sheetColor, Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.05))
  readonly property bool dark: !!pane.darkPapers[pane.rel]
  function toggleDark() {
    if (pane.rel === "") return
    var d = JSON.parse(JSON.stringify(pane.darkPapers))
    if (d[pane.rel]) delete d[pane.rel]
    else d[pane.rel] = true
    pane.darkPapers = d
    darkFile.setText(JSON.stringify(d) + "\n")
    page.used("pdf", pane.dark ? "dark" : "light")
  }
  Component {
    id: darkPage
    ShaderEffect {
      property color ground: pane.darkGround
      property color ink: page.foreground
      fragmentShader: Qt.resolvedUrl("dark-page.frag.qsb")
    }
  }
  FileView {
    id: darkFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/pdf-dark.json"
    blockLoading: true
    atomicWrites: true
    printErrors: false
    onLoaded: { try { var o = JSON.parse(text()); if (o && typeof o === "object") pane.darkPapers = o } catch (e) {} }
  }

  // A scan has no words to select, find or ask about. `r` reads it
  // (`longhand-read ocr`: each page drawn and read by tesseract into a copy
  // with an invisible text layer), saying how far it is; read, the copy
  // takes its place and it is marked as any paper is.
  property var ocrProgress: null        // { page, pages } while it reads
  readonly property bool ocrable: pane.rel !== "" && !Links.isAbs(pane.rel) && !!pane.read.scanned && !pane.read.ocr
  function readScan() {
    if (!pane.ocrable || ocrProc.running) return
    pane.ocrProgress = { page: 0, pages: pane.pages }
    ocrProc.last = pane.ocrProgress
    ocrProc.forRel = pane.rel
    ocrProc.command = [pane.readPath, "ocr", "--pdf", pane.rel]
    ocrProc.running = true
    page.used("pdf", "ocr")
  }
  Process {
    id: ocrProc
    property string forRel: ""
    property var last: null              // how far it is, kept for its paper opened again
    stdout: SplitParser {
      onRead: function (line) {
        var o = null
        try { o = JSON.parse(line) } catch (e) { return }
        if (!o.pdf && o.ocr && typeof o.ocr === "object") ocrProc.last = o.ocr
        if (ocrProc.forRel !== pane.rel) return
        // The state at the end has `ocr` too (the copy's path): it is told
        // apart by `pdf`. The copy takes the scan's place: opened again
        // where it is read (2026-11-27: it went back to page 1).
        if (o.pdf === pane.rel) {
          pane.keep()
          pane.settled = false
          pane.ocrProgress = null
          pane.read = o
          pane.readRun(["acronyms"], { acro: true })
          // Read already (a small copy, at once) or on its way (onReadyChanged).
          later.call(pane.arrive)
        }
        else if (o.ocr && typeof o.ocr === "object") pane.ocrProgress = o.ocr
      }
    }
    stderr: StdioCollector {
      id: ocrErr
      onStreamFinished: { var t = ocrErr.text.trim(); if (t !== "") { pane.readError = t.replace(/^longhand-read:\s*/, ""); pane.ocrProgress = null } }
    }
    onRunningChanged: if (!running) { ocrProc.last = null; if (ocrProc.forRel === pane.rel) pane.ocrProgress = null }
  }

  // The words selected now: { page (from 0), text, y (points), holder }, or null.
  function selected() {
    pane.selectionRev
    if (!pane.view || pane.view.selectedText === "") return null
    var ds = pane.view.drawn()
    for (var i = 0; i < ds.length; i++) {
      var h = ds[i]
      if (h.selection.text === "" || h.selection.text !== pane.view.selectedText) continue
      var s = pane.view.renderScale || 1
      // Where it begins: the higher end (a drag up the page ends there).
      var top = h.selection.from.y <= h.selection.to.y ? h.selection.from : h.selection.to
      return { page: h.index, text: h.selection.text, y: top.y / s, x: top.x / s, holder: h }
    }
    return null
  }
  readonly property var currentSel: pane.selected()
  readonly property var selBox: {
    pane.selectionRev
    pane.current
    var sel = pane.currentSel
    if (!sel || !sel.holder || !sel.holder.selection || !sel.holder.selection.parent) return null
    var s = sel.holder.selection
    var topY = Math.min(s.from.y, s.to.y)
    var botY = Math.max(s.from.y, s.to.y)
    var midX = (s.from.x + s.to.x) / 2
    var pTop = s.parent.mapToItem(pane, midX, topY)
    var pBot = s.parent.mapToItem(pane, midX, botY)
    return { x: pTop.x, top: pTop.y, bottom: pBot.y }
  }

  // Inline go-to-page jump (`g` or clicking `page X / Y` in the footer).
  property bool jumpingPage: false
  function openGoto() {
    if (!pane.ready || pane.pages <= 1) return
    pane.jumpingPage = true
    gotoField.text = String(pane.current + 1)
    gotoField.selectAll()
    gotoField.forceActiveFocus()
  }
  function closeGoto(away) {
    pane.jumpingPage = false
    if (!away) keys.forceActiveFocus()
  }
  // A number that is no page keeps the field, and says the pages there
  // are (2026-12-09, the audit: it closed and nothing moved, unsaid).
  function commitGoto() {
    var t = gotoField.text.trim(), n = parseInt(t, 10)
    if (t === "") { pane.closeGoto(); return }
    if (isNaN(n) || !/^\d+$/.test(t) || n < 1 || n > pane.pages) {
      pane.say("no page " + t + ": pages 1 to " + pane.pages)
      gotoField.selectAll()
      return
    }
    pane.jumpingPage = false
    pane.footSaid = ""
    pane.jumpAway("goto", n - 1, 0)
    keys.forceActiveFocus()
  }
  function fitToggle() {
    if (Math.abs(pane.zoom - 1) > 0.01) pane.zoom = 1
    else { pane.wholePage = !pane.wholePage; later.call(pane.fit) }
  }
  function clearSelection() { if (pane.view) pane.view.clearSelection() }

  // Keep the words given as a mark (`h` or `q`).
  // `x`, with `y`: where it begins, so the same words in the other column
  // are not taken for it (2026-11-27).
  function markText(pageIndex, text, y, kind, x) {
    if (!pane.markable) { pane.readError = Links.isAbs(pane.rel) ? "only a PDF in the vault, or one Zotero keeps, takes marks" : "a scan, no words to mark: " + page.keyName("pdfOcr") + " reads it"; return false }
    var args = ["mark", "--page", String(pageIndex + 1), "--text=" + text, "--kind", kind]
    if (y !== undefined && y !== null && !isNaN(y)) args.push("--y", String(Math.round(y * 10) / 10))
    if (x !== undefined && x !== null && !isNaN(x)) args.push("--x", String(Math.round(x * 10) / 10))
    pane.readRun(args, { mark: true, ask: kind === "q", sel: text })
    page.used("pdf", kind === "q" ? "question" : "highlight")
    return true
  }
  function mark(kind) {
    var sel = pane.selected()
    if (sel) {
      // Pressed again before it is drawn: one mark, not two.
      var again = pane.marking && pane.readQueue.concat(readProc.running ? [readProc.job] : [])
        .some(function (j) { return j && j.mark && j.sel === sel.text })
      if (!again) pane.markText(sel.page, sel.text, sel.y, kind, sel.x)
      keys.forceActiveFocus()
      return true
    }
    var m = pane.markById(pane.picked)
    if (m) {
      if (m.kind !== kind) pane.readRun(["kind", "--id", m.id, "--kind", kind])
      return true
    }
    pane.readError = "select words first, then " + page.keyName(kind === "q" ? "pdfQuestion" : "pdfMark")
    return true
  }
  function pick(id) {
    if (pane.rel === "") return
    pane.picked = pane.picked === id ? "" : id
    keys.forceActiveFocus()
  }
  // A click on the marks of page `index`, at `x`/`y` in the page's own
  // points: the smallest mark there, again the next larger (PdfMarks.js),
  // so a word highlighted inside a question can be clicked (2026-11-16).
  // Each mark's rectangle under the click hears it: it is acted on once.
  property var lastTap: null
  function tapAt(index, x, y, s) {
    if (pane.rel === "") return
    var now = Date.now(), t = pane.lastTap
    pane.lastTap = { at: now, index: index, x: x, y: y }
    if (t && now - t.at < 80 && t.index === index && Math.abs(t.x - x) < 2 && Math.abs(t.y - y) < 2) return
    pane.tapPick = Marks.pick(pane.read.marks || [], index, x, y, pane.picked, 1.5 / Math.max(0.01, s))
    later.call(pane.settleTap)
  }
  // A click heard by a mark and by an acronym inside it is one click: the
  // acronym's (its definition), never both. Settled once both have heard it.
  property var tapPick: undefined
  property string tapAcro: ""
  function acroTap(a) {
    pane.tapAcro = a
    later.call(pane.settleTap)
  }
  function settleTap() {
    var a = pane.tapAcro, p = pane.tapPick
    pane.tapAcro = ""
    pane.tapPick = undefined
    if (a !== "") { pane.acroGo(a); return }
    if (p !== undefined) { pane.picked = p; pane.pickedByHand = p !== ""; keys.forceActiveFocus() }
  }
  // A click on the page away from every mark lets go of the mark picked,
  // as Esc does (2026-11-17: picked, it stayed until another was clicked).
  // The marks under a click hear it themselves (tapAt). It brings the keys
  // here too, as a click on a mark does (2026-11-25, the mouse pass: a
  // click on the words left them in the sidebar, or in the find field).
  // A double click's word, or a triple click's line (2026-12-09 audit: a
  // word took a drag). Not on a mark: a click there picks it. Only the
  // last asked is selected, and only while nothing else has been since.
  property int wordAsks: 0
  property string wordPinned: ""
  function askWord(index, x, y, line) {
    if (pane.rel === "") return
    var s = pane.view ? pane.view.renderScale : 1
    if (Marks.under(pane.read.marks || [], index, x, y, 1.5 / Math.max(0.01, s)).length > 0) return
    pane.wordAsks++
    pane.readRun(["word", "--page", String(index + 1), "--x", x.toFixed(2), "--y", y.toFixed(2)].concat(line ? ["--line"] : []),
                 { word: pane.wordAsks })
  }
  function wordGot(o) {
    var job = readProc.job || {}
    if (job.word !== pane.wordAsks || !o.word || !pane.view || pane.view.selecting) return
    var now = pane.view.selectedText
    if (now !== "" && now !== pane.wordPinned) return
    if (pane.view.pinWords(o.page - 1, o.word.from, o.word.to)) pane.wordPinned = pane.view.selectedText
  }
  function tapAway(index, x, y, s) {
    if (pane.rel === "") return
    if (Marks.under(pane.read.marks || [], index, x, y, 1.5 / Math.max(0.01, s)).length > 0) return
    if (!pane.noting) pane.picked = ""
    keys.forceActiveFocus()
  }
  // A mark picked by a click gets its pill (pickPill): what its keys do,
  // to be clicked (2026-11-25, the mouse pass). Picked by the keys (a
  // question chosen in the paper's list), the foot says them.
  property bool pickedByHand: false
  onPickedChanged: pane.pickedByHand = false
  // The picked mark's first lines in the pane: { x, top, bottom }, or null.
  readonly property var pickBox: {
    var m = pane.pickedByHand ? pane.markById(pane.picked) : null
    if (!m || !pane.view || !m.boxes || m.boxes.length === 0) return null
    var b = m.boxes[0]
    if (!b.rects || b.rects.length === 0) return null
    var s = pane.view.renderScale, first = b.rects[0], last = b.rects[b.rects.length - 1]
    var top = pane.view.pageTop(b.page)
    return { x: pane.view.pageLeft(b.page) + (first[0] + first[2] / 2) * s,
             top: top + first[1] * s, bottom: top + (last[1] + last[3]) * s }
  }
  // The selection's pill: what its keys do on the words selected. Comment
  // and copy too (2026-12-09, the audit: only `c` and Ctrl+C did them).
  readonly property var selWords: [
    { word: "highlight", act: "pdfMark", dot: "h", does: "Highlight the selected passage" },
    { word: "question", act: "pdfQuestion", dot: "q", does: "Mark as a question and ask in chat" },
    { word: "comment", act: "pdfNote", dot: "", does: "Comment on it, kept as a highlight (never sent to the agent to answer)" },
    { word: "copy", act: "", key: "Ctrl+C", dot: "", does: "Copy the words, as one line" }]
  function selDo(word) {
    if (word === "highlight") pane.mark("h")
    else if (word === "question") pane.mark("q")
    else if (word === "comment") pane.startNote()
    else if (word === "copy") pane.copySelection()
  }
  // The words selected, as one line, a word a line broke joined again
  // (2026-11-27: nothing was copied; the chat's key let it by).
  function copySelection() {
    if (!pane.view || pane.view.selectedText === "") return false
    page.editorItem.copyText(pane.view.selectedText.replace(/[￾­]\s*/g, "").replace(/\s+/g, " ").trim())
    page.showHint("copied")
    page.used("pdf", "copy")
    keys.forceActiveFocus()
    return true
  }
  // The pill's words, each what a key does on the mark picked, as the foot
  // names them: chat, the other kind, comment, remove.
  readonly property var pickWords: {
    var m = pane.markById(pane.picked)
    if (!m) return []
    var out = []
    if (page.paper.paneAskable(pane)) out.push({ word: "chat", act: "pdfGo", dot: "",
      does: m.kind === "q" ? "Its question in the paper's chat" : "Talk about it in the paper's chat" })
    out.push(m.kind === "q" ? { word: "highlight", act: "pdfMark", dot: "h", does: "Make it a highlight" }
                            : { word: "question", act: "pdfQuestion", dot: "q", does: "Make it a question" })
    out.push({ word: "comment", act: "pdfNote", dot: "", does: m.note ? "Edit its comment" : "Comment on it (never sent to the agent to answer)" })
    out.push({ word: "remove", act: "pdfRemove", dot: "", does: "Remove it, and its comment (" + page.keyName("pdfUndo") + " brings them back)" })
    return out
  }
  // A word of the pill clicked: what its key does in `key`.
  function pickDo(act) {
    if (act === "pdfGo") pane.markGo(pane.picked)
    else if (act === "pdfMark") pane.mark("h")
    else if (act === "pdfQuestion") pane.mark("q")
    else if (act === "pdfNote") pane.startNote()
    else if (act === "pdfRemove") pane.remove()
  }
  // Removed at once, as before, and `u` brings it back, with its name and
  // note (2026-11-27: a Backspace on a mark picked lost it and its note
  // for good, and the paper's chat said it by its bare name after).
  function remove() {
    var m = pane.markById(pane.picked)
    if (!m) return false
    pane.removed = { id: m.id, kind: m.kind, page: m.page, text: m.text, note: m.note || "", day: m.day || "" }
    pane.readRun(["remove", "--id", m.id])
    page.used("pdf", "remove")
    pane.picked = ""
    pane.say("removed · " + page.keyName("pdfUndo") + " brings it back")
    return true
  }
  function undoRemove() {
    var r = pane.removed
    if (!r) { pane.say("nothing removed to bring back"); return }
    pane.removed = null
    pane.footSaid = ""
    var args = ["mark", "--page", String(r.page), "--text=" + r.text, "--kind", r.kind, "--id", r.id]
    if (r.day !== "") args.push("--day", r.day)
    if (r.note !== "") args.push("--note=" + r.note)
    pane.readRun(args)
    page.used("pdf", "remove-undone")
  }
  // The mark a note goes under: the one picked, else the last made when it
  // is on the page in view, else the first there, else the last made
  // (2026-11-27: the last made, twenty pages back, took it unseen).
  function noteTarget() {
    if (pane.markById(pane.picked)) return pane.picked
    var onPage = function (m) { return m && m.placed && m.boxes.length && m.boxes[0].page === pane.current }
    var last = pane.markById(pane.lastMade)
    if (onPage(last)) return pane.lastMade
    var ms = pane.read.marks || []
    for (var i = 0; i < ms.length; i++) if (onPage(ms[i])) return ms[i].id
    return last ? pane.lastMade : ""
  }
  // Words selected: they are kept as a highlight first, and the comment
  // opens on that mark once longhand-read has made it (readDone), so `c`
  // on a selection is one press, as a comment in any editor is.
  property string commentAfter: ""
  function startNote() {
    var sel = pane.selected()
    if (sel) {
      pane.commentAfter = sel.text
      pane.mark("h")
      return
    }
    var id = pane.noteTarget()
    if (id === "") { pane.readError = "select words first, then " + page.keyName("pdfNote"); return }
    // A comment of several lines is edited here too (2026-12-09, the
    // audit: the field was one line, so one of several went to the
    // reading note instead): the field wraps and Shift+Enter starts a line.
    pane.notingId = id
    pane.picked = id
    noteField.text = pane.markById(id).note || ""
    pane.noting = true
    noteField.forceActiveFocus()
    noteField.selectAll()
  }
  // Esc in the note's field: nothing kept.
  function closeNote(away) {
    pane.noting = false
    if (!away) keys.forceActiveFocus()
  }
  function saveNote() {
    if (pane.notingId !== "") pane.readRun(["note", "--id", pane.notingId, "--text=" + noteField.text])
    page.used("pdf", "note")
    pane.noting = false
    keys.forceActiveFocus()
  }

  Process {
    id: readProc
    property var job: null               // what it runs now, and what for (readRun)
    stdout: StdioCollector { id: readOut; onStreamFinished: pane.readDone(readOut.text) }
    stderr: StdioCollector {
      id: readErr
      onStreamFinished: {
        var t = readErr.text.trim()
        if (t !== "") { pane.readError = t.replace(/^longhand-read:\s*/, ""); console.warn("longhand.page " + t) }
      }
    }
    onRunningChanged: if (!running) {
      // The acronyms' read done, found or not: `a` says what it found.
      if (readProc.job && readProc.job.acro && readProc.job.cmd[3] === pane.rel) pane.acroLoaded = true
      later.call(pane.readNext)
    }
  }

  // The layer over each page drawn: the marks on it.
  Component {
    id: marksLayer
    // Not `layer`: every Item has a `layer` of its own (its effects), and
    // inside a mark's Rectangle that name meant the Rectangle's, so every
    // mark came out with no size (2026-11-15).
    Item {
      id: sheet
      property int index: -1
      readonly property real s: pane.view ? pane.view.renderScale : 1
      readonly property var rects: pane.rectsOn(sheet.index)
      readonly property int count: painted.count
      TapHandler {
        acceptedDevices: PointerDevice.AllDevices
        onTapped: function (point) { pane.tapAway(sheet.index, point.position.x / sheet.s, point.position.y / sheet.s, sheet.s) }
      }
      // Zotero's own marks, under Longhand's: in its colour, lighter, with a
      // line under each so they read as another reader's (2026-12-08).
      Repeater {
        model: pane.zoteroOn(sheet.index)
        delegate: Item {
          id: zbox
          required property var modelData
          readonly property color ink: zbox.modelData.color !== "" ? zbox.modelData.color : page.palette.yellow
          x: modelData.r[0] * sheet.s
          y: modelData.r[1] * sheet.s
          width: Math.max(modelData.r[2] * sheet.s, sheet.s * 6)
          height: Math.max(modelData.r[3] * sheet.s, sheet.s * 6)
          Rectangle {
            anchors.fill: parent
            color: Qt.rgba(zbox.ink.r, zbox.ink.g, zbox.ink.b, zbox.modelData.kind === "c" ? 0.5 : 0.22)
            radius: zbox.modelData.kind === "c" ? 2 : 0
          }
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.max(1, sheet.s * 0.8)
            color: Qt.rgba(zbox.ink.r, zbox.ink.g, zbox.ink.b, 0.85)
          }
          HoverHandler {
            onHoveredChanged: hovered ? pane.zoteroHover(zbox.modelData, zbox) : pane.zoteroLeave(zbox)
          }
          Component.onDestruction: if (pane) pane.zoteroLeave(zbox)
        }
      }
      // The marks see-through, each place painted once: where two cover the
      // same words the colour is the same, never darker (2026-11-15), and
      // where a question crosses a highlight the later one shows. No layer
      // (PdfMarks.paint says why).
      Repeater {
        id: painted
        // Joined at the size drawn, not each step of a pinch.
        model: Marks.paint(sheet.rects, 1.5 / (pane.view ? pane.view.drawScale : 1))
        delegate: Rectangle {
          required property var modelData
          x: modelData.x * sheet.s
          y: modelData.y * sheet.s
          width: modelData.w * sheet.s
          height: modelData.h * sheet.s
          radius: modelData.round ? 2 : 0
          readonly property color ink: modelData.kind === "q" ? page.palette.blue : page.palette.yellow
          color: Qt.rgba(ink.r, ink.g, ink.b, 0.4)
        }
      }
      // Each mark's own rectangles, unseen: what the pointer hovers and clicks.
      Repeater {
        model: sheet.rects
        delegate: Item {
          id: box
          required property var modelData
          readonly property real pad: 1.5
          x: modelData.r[0] * sheet.s - pad
          y: modelData.r[1] * sheet.s
          width: modelData.r[2] * sheet.s + 2 * pad
          height: modelData.r[3] * sheet.s
          HoverHandler {
            // A click picks it (its pill): the hand says so, as over an
            // acronym (the second pass).
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: hovered ? pane.markHover(box.modelData.id, box, pane.markArea(box.modelData.id)) : pane.markLeave(box)
          }
          // Every box is made again when a mark comes or goes (the model is
          // the page's rectangles, read again), and one gone while hovered
          // never says it was left: its mark stayed "hovered" wherever the
          // pointer went, and being small it beat the mark really under the
          // pointer (2026-12-05: a question hovered showed the highlight made
          // just before it, the pointer still on it when the question came;
          // macOS and Windows CI, now and then).
          Component.onDestruction: if (pane) pane.markLeave(box)
          TapHandler {
            acceptedDevices: PointerDevice.AllDevices
            onTapped: function (point) {
              pane.tapAt(sheet.index, (box.x + point.position.x) / sheet.s, (box.y + point.position.y) / sheet.s, sheet.s)
            }
          }
        }
      }
      // The acronyms written on this page: hovered, each says what it
      // stands for; underlined while hovered, and all while the list is open.
      Repeater {
        model: pane.acroOn(sheet.index)
        delegate: Item {
          id: spot
          required property var modelData
          readonly property var def: pane.acro.byShort[modelData.a] || null
          readonly property bool lit: pane.hoverAcro !== null && pane.hoverAcro.item === spot
          // Where the paper spells it out: a click there goes nowhere (it
          // flashed in place, and took the back key's place: 2026-11-27).
          readonly property bool atDef: pane.acroIsDef(modelData.a, sheet.index, modelData.r)
          x: modelData.r[0] * sheet.s
          y: modelData.r[1] * sheet.s
          width: modelData.r[2] * sheet.s
          height: modelData.r[3] * sheet.s
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -Math.max(1, sheet.s)
            height: Math.max(1, sheet.s * 0.7)
            color: spot.def && spot.def.defined ? page.accent : page.dim
            // Hovered only while the hand is on the mouse (docs/hints.md, D).
            opacity: spot.lit && page.handOn ? 0.9 : pane.acroListing ? 0.5 : 0
          }
          HoverHandler {
            cursorShape: spot.atDef ? Qt.IBeamCursor : Qt.PointingHandCursor
            onHoveredChanged: hovered ? pane.acroHover(spot.modelData.a, spot, sheet.index) : pane.acroLeave(spot)
          }
          TapHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
            onTapped: if (!spot.atDef) pane.acroTap(spot.modelData.a)
          }
        }
      }
      // Words the agent quoted, lit a moment where they are.
      Repeater {
        model: pane.flashOn(sheet.index)
        delegate: Rectangle {
          required property var modelData
          x: modelData[0] * sheet.s - 2
          y: modelData[1] * sheet.s - 1
          width: modelData[2] * sheet.s + 4
          height: modelData[3] * sheet.s + 2
          radius: 2
          color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.22)
          border.width: 2
          border.color: page.accent
          opacity: flashTimer.running ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(400) } }
        }
      }
      // What Ctrl+F found, lit while it is open; the one shown, outlined.
      Repeater {
        model: pane.finding ? pane.findOnPage[String(sheet.index)] || [] : []
        delegate: Rectangle {
          required property var modelData
          readonly property bool shown: modelData.i === pane.findAt
          x: modelData.r[0] * sheet.s - 2
          y: modelData.r[1] * sheet.s - 1
          width: modelData.r[2] * sheet.s + 4
          height: modelData.r[3] * sheet.s + 2
          radius: 2
          color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, shown ? 0.3 : 0.14)
          border.width: shown ? 2 : 0
          border.color: page.accent
        }
      }
      // The mark picked, outlined at full strength above them.
      Repeater {
        model: pane.picked === "" ? [] : sheet.rects.filter(function (r) { return r.id === pane.picked })
        delegate: Rectangle {
          required property var modelData
          x: modelData.r[0] * sheet.s - 1.5
          y: modelData.r[1] * sheet.s
          width: modelData.r[2] * sheet.s + 3
          height: modelData.r[3] * sheet.s
          radius: 2
          color: "transparent"
          border.width: 2
          border.color: page.accent
        }
      }
    }
  }

  function key(event) {
    page.keysSeen(event)
    // Back from a definition gone to, before the page's own back.
    if (pane.jumpBack && Sc.hit(event, "linkBack")) { pane.jumpReturn(); return true }
    if (page.anywhereKey(event)) return true
    // A document the agent proposes to file, looked at first: its answers.
    if (pane.asking && Sc.hit(event, "pdfFileIt")) return page.answerPeek("accept")
    if (pane.asking && pane.picked === "" && Sc.hit(event, "pdfDecline")) return page.answerPeek("decline")
    if (page.chatSelectionKey(event, !!(pane.view && pane.view.selectedText !== ""))) return true
    // Ctrl+C: the words selected, as one line (copySelection).
    if (pane.view && pane.view.selectedText !== "" && Sc.fromEvent(event) === "Ctrl+C") return pane.copySelection()
    if (Sc.hit(event, "pdfGo")) {
      // The keys' own mark first while the hand is off the mouse (one
      // chosen in the paper's list): the pointer resting on an acronym
      // minutes ago is not what Enter means then (2026-11-27).
      if (pane.picked !== "" && !page.handOn) return pane.markGo(pane.picked)
      // An acronym where the paper spells it out goes nowhere: the mark under it, if any.
      if (pane.hoverAcro && !acroTipBox.here) { pane.acroGo(pane.hoverAcro.a); return true }
      if (pane.hoverMark !== "") return pane.markGo(pane.hoverMark)
      if (pane.picked !== "") return pane.markGo(pane.picked)
    }
    if (Sc.hit(event, "pdfUndo")) { pane.undoRemove(); return true }
    if (Sc.hit(event, "pdfAcronyms")) { pane.openAcronyms(); return true }
    if (Sc.hit(event, "pdfContents")) { pane.openContents(); return true }
    if (Sc.hit(event, "pdfMark")) return pane.mark("h")
    if (Sc.hit(event, "pdfQuestion")) return pane.mark("q")
    if (Sc.hit(event, "pdfNote")) { pane.startNote(); return true }
    if (pane.picked !== "" && Sc.hit(event, "pdfRemove")) return pane.remove()
    if (Sc.hit(event, "keysHere")) { page.toggleKeys(); return true }
    if (Sc.hit(event, "pdfDark")) { pane.toggleDark(); return true }
    if (Sc.hit(event, "pdfOcr")) { if (pane.ocrable) pane.readScan(); else pane.readError = pane.read.ocr ? "this scan was read already" : "this PDF has words of its own"; return true }
    if (pane.beside && Sc.hit(event, "besideClose")) { page.closeBeside(); return true }
    if (Sc.hit(event, "pdfClose")) {
      // Esc lets go of what is picked or selected first.
      if (pane.picked !== "") { pane.picked = ""; return true }
      if (pane.view && pane.view.selectedText !== "") { pane.clearSelection(); return true }
    }
    var step = page.sp(60)
    if (Sc.hit(event, "pdfDown")) pane.scrollBy(step)
    else if (Sc.hit(event, "pdfUp")) pane.scrollBy(-step)
    else if (Sc.hit(event, "pdfNextPage")) pane.turn(1)
    else if (Sc.hit(event, "pdfPrevPage")) pane.turn(-1)
    // The ends: the top of the first page, the top of the last (as far as
    // it goes). goToPage keeps the place inside the page, so it is not
    // used for them: from the foot of a page it would land on another's foot.
    else if (Sc.hit(event, "pdfFirst")) pane.jumpTo(0, 0)
    else if (Sc.hit(event, "pdfLast")) pane.jumpTo(Math.max(0, pane.pages - 1), 0)
    else if (Sc.hit(event, "pdfLeft")) pane.pan(-step)
    else if (Sc.hit(event, "pdfRight")) pane.pan(step)
    else if (Sc.hit(event, "pdfGoto")) pane.openGoto()
    else if (Sc.hit(event, "pdfBigger")) pane.zoomStep(1.2)
    else if (Sc.hit(event, "pdfSmaller")) pane.zoomStep(1 / 1.2)
    else if (Sc.hit(event, "pdfFit")) pane.fitToggle()
    else if (Sc.hit(event, "pdfFind")) pane.openFind()
    else if (Sc.hit(event, "pdfOpen")) { page.used("pdf", "open-elsewhere"); Qt.openUrlExternally(pane.url()) }
    else if (Sc.hit(event, "pdfReadingNote")) noteBtnArea.go()
    else if (Sc.hit(event, "pdfClose")) { if (pane.beside) page.besideOut(); else page.closePdf() }
    else return false
    return true
  }

  Item {
    id: keys
    anchors.fill: parent
    Keys.onPressed: function (event) { if (pane.key(event)) event.accepted = true }
  }

  // `c`: a comment under a mark, in a panel as the find bar's (2026-11-22:
  // a bare field, see-through, lay over the page's words).
  Rectangle {
    id: noteBar
    visible: pane.noting
    z: 3
    anchors.bottom: foot.top
    anchors.bottomMargin: page.sp(6)
    width: Math.min(parent.width, page.sp(520))
    height: noteColumn.implicitHeight + page.sp(16)
    radius: Style.cornerRadius
    color: page.palette.background
    border.width: 1
    border.color: page.accent
    // The wheel over it stays in it: a list at its end, or none, never
    // scrolls the pages under it (2026-11-25, the mouse pass). A click on
    // its edge or words too, which reached the page and took the keys.
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.AllButtons; onWheel: function (w) { w.accepted = true } }
    Column {
      id: noteColumn
      x: page.sp(10)
      y: page.sp(8)
      width: parent.width - page.sp(20)
      spacing: page.sp(4)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        text: {
          var m = pane.markById(pane.notingId)
          var t = !m ? "" : m.text.length > 60 ? m.text.substring(0, 60) + "…" : m.text
          return (m ? "A comment on “" + t + "” (p. " + m.page + ")" : "A comment") + " · Enter keeps it · Shift+Enter a new line · Esc"
        }
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      // A box that wraps and grows, as the chat's (2026-12-09, the audit: a
      // one-line field, so a comment of several lines could not be written
      // here). Enter keeps it; Shift+Enter is left to the box, a new line.
      ChatField {
        id: noteField
        page: pane.page
        width: parent.width
        height: implicitHeight
        maxLines: 6
        placeholderText: "your comment"
        onKeyPressed: function (event) {
          if (page.anywhereKey(event)) { event.accepted = true; return }
          var seq = Sc.fromEvent(event)
          if (seq === "Enter") { pane.saveNote(); event.accepted = true }
          else if (seq === "Esc") { pane.closeNote(); event.accepted = true }
        }
      }
    }
  }

  // The tip of the acronym under the pointer.
  Rectangle {
    id: acroTipBox
    readonly property var d: pane.hoverAcro ? pane.acro.byShort[pane.hoverAcro.a] || null : null
    // A mark's, when no acronym is under the pointer.
    readonly property var m: !d && pane.hoverMark !== "" ? pane.markTip(pane.hoverMark) : null
    // Zotero's, when neither is: what it is, read-only here.
    readonly property var zot: !d && !m && pane.hoverZotero ? pane.hoverZotero.a : null
    readonly property Item anchor: d && pane.hoverAcro ? pane.hoverAcro.item : m && pane.hoverMarkAt ? pane.hoverMarkAt.item
      : zot ? pane.hoverZotero.item : pane.hoverMarkAt ? pane.hoverMarkAt.item : null
    readonly property point at: {
      pane.tipOn
      if (!anchor) return Qt.point(0, 0)
      return anchor.mapToItem(pane, 0, anchor.height)
    }
    readonly property bool here: !!(d !== null && pane.hoverAcro !== null && pane.hoverAcro.item
      && pane.acroIsDef(d.short, pane.hoverAcro.page, pane.hoverAcro.item.modelData.r))
    // Something to say; drawn only while the hand is on the mouse, as every
    // hint (docs/hints.md, A), and warm with them: it opens and closes as
    // one of the page's (2026-11-25, the mouse pass). Enter still acts on
    // what is under the pointer, shown or not.
    readonly property bool has: pane.tipOn && (d !== null || m !== null || zot !== null)
    // Not over words being selected, or selected with their pill up: the
    // tip lay over the same passage (2026-11-27).
    visible: has && page.handOn && !selectionPill.visible && !(pane.view && pane.view.selecting)
    property bool opened: false
    onVisibleChanged: if (visible !== opened) { opened = visible; if (visible) page.tipOpened(); else page.tipClosed() }
    Component.onDestruction: if (opened) page.tipClosed()
    z: 4
    width: Math.min(pane.width - page.sp(16), Math.max(acroTipLine.width, acroTipMore.implicitWidth,
                                                        acroTipAsked.visible ? acroTipAsked.width : 0) + page.sp(20))
    height: acroTipCol.implicitHeight + page.sp(14)
    x: Math.max(page.sp(8), Math.min(pane.width - width - page.sp(8), at.x - page.sp(10)))
    y: at.y + page.sp(6) + height > pane.height - foot.height ? at.y - (anchor ? anchor.height : 0) - height - page.sp(6) : at.y + page.sp(6)
    radius: page.overlayRadius
    color: page.sunk
    border.width: 1
    border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
    Column {
      id: acroTipCol
      x: page.sp(10)
      y: page.sp(7)
      spacing: page.sp(3)
      // The question as it was asked, over its answer (2026-11-16: "can I
      // see the question that was asked?").
      Text {
        id: acroTipAsked
        visible: !!(acroTipBox.m && acroTipBox.m.asked)
        width: Math.min(implicitWidth, page.sp(440), pane.width - page.sp(36))
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: acroTipBox.m && acroTipBox.m.asked ? "you asked: “" + acroTipBox.m.asked + "”" : ""
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.italic: true
        font.pixelSize: page.fs(Style.font.caption)
      }
      Text {
        id: acroTipLine
        width: Math.min(implicitWidth, page.sp(440), pane.width - page.sp(36))
        wrapMode: Text.WordWrap
        textFormat: Text.StyledText
        text: acroTipBox.m ? acroTipBox.m.line
          : acroTipBox.zot ? pane.zoteroLine(acroTipBox.zot)
          : !acroTipBox.d ? "" : "<b>" + acroTipBox.d.short + "</b>&nbsp;&nbsp;"
          + (acroTipBox.d.defined ? pane.esc(acroTipBox.d.long) : "<i>not spelled out in this paper</i>")
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      Text {
        id: acroTipMore
        textFormat: Text.PlainText
        text: acroTipBox.m ? acroTipBox.m.more : acroTipBox.zot ? "marked in Zotero · read-only here, changed in Zotero" : !acroTipBox.d ? ""
          : !acroTipBox.d.defined ? (page.paper.paneAskable(pane) ? "Enter or a click asks the paper's chat, as a guess" : "")
          : acroTipBox.here ? "spelled out here"
          : "p. " + acroTipBox.d.page + " · Enter or a click goes there"
        visible: text !== ""
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
    }
  }

  // Ctrl+F: the words to find, how many places, and each with the words
  // round it; the one shown is the row lit.
  Rectangle {
    id: findBar
    visible: pane.finding
    z: 3
    anchors.bottom: foot.top
    anchors.bottomMargin: page.sp(6)
    anchors.right: parent.right
    width: Math.min(parent.width, page.sp(480))
    height: findColumn.implicitHeight + page.sp(16)
    radius: Style.cornerRadius
    color: page.palette.background
    border.width: 1
    border.color: page.accent
    // The wheel over it stays in it: a list at its end, or none, never
    // scrolls the pages under it (2026-11-25, the mouse pass). A click on
    // its edge or words too, which reached the page and took the keys.
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.AllButtons; onWheel: function (w) { w.accepted = true } }
    readonly property string count: findField.text.trim().length < 2 ? ""
      : pane.findBusy && pane.findFor !== findField.text.trim() ? "…"
      : pane.findTotal === 0 ? "none"
      : (pane.findAt + 1) + " of " + pane.findTotal
    readonly property string says: pane.read.text === false && !pane.read.ocr
        ? (pane.ocrable ? "a scan, no words to find: " + page.keyName("pdfOcr") + " reads it" : "no words in this PDF to find")
      // One letter is not looked for (it would light the whole paper):
      // said, rather than nothing happening (2026-12-09, the audit).
      : findField.text.trim().length === 1 ? "one more letter: two or more are looked for · Esc"
      : findField.text.trim().length < 2 ? "words to find in this paper · Esc"
      : pane.findFor !== "" && pane.findTotal === 0 && !pane.findBusy
        ? "not in this paper" + (pane.findCased ? " (with these capitals: small letters find any)" : "")
      : "Enter next · Shift+Enter before · Esc closes"
        + (pane.findCased ? " · capitals count" : "")
        + (pane.findTotal > pane.findHits.length ? " · the first " + pane.findHits.length + " listed" : "")
    Column {
      id: findColumn
      x: page.sp(10)
      y: page.sp(8)
      width: parent.width - page.sp(20)
      spacing: page.sp(4)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: findBar.says + (pane.findSaid !== "" ? " · " + pane.findSaid : "")
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      Item {
        width: parent.width
        height: findField.implicitHeight
        TextField {
          FieldMenu { page: pane.page; field: parent }
          id: findField
          anchors.left: parent.left
          anchors.right: findCount.left
          anchors.rightMargin: page.sp(8)
          placeholderText: "find in this paper"
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
          foreground: page.foreground
          Keys.priority: Keys.BeforeItem
          Keys.onPressed: function (event) { if (pane.findKey(event)) event.accepted = true }
          onTextChanged: if (pane.finding) findTimer.restart()
        }
        Text {
          id: findCount
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: findBar.count
          color: findBar.count === "none" ? page.urgent : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
      ListView {
        id: findRows
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { id: findRowsBar; page: pane.page }
        TouchScroll { flickable: findRows }
        visible: pane.findHits.length > 0
        width: parent.width
        height: visible ? Math.min(contentHeight, page.sp(200)) : 0
        clip: true
        model: pane.findHits
        currentIndex: pane.findAt
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Rectangle {
          required property var modelData
          required property int index
          width: findRows.width - findRowsBar.lane   // clear of the scroll bar (2026-12-02)
          height: findRowText.implicitHeight + page.sp(4)
          radius: Style.cornerRadius
          // The mouse's faint fill only while the hand is on it, never over
          // the keys' (docs/hints.md, D; 2026-11-25, the mouse pass).
          color: pane.findAt === index ? page.selectedFill : findRowArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
          Text {
            id: findRowText
            anchors.left: parent.left
            anchors.leftMargin: page.sp(4)
            anchors.right: findRowPage.left
            anchors.rightMargin: page.sp(8)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: pane.findRow(modelData)
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            id: findRowPage
            anchors.right: parent.right
            anchors.rightMargin: page.sp(4)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "p. " + (modelData.page + 1)
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          MouseArea {
            id: findRowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { pane.findSaid = ""; pane.findShow(parent.index); findField.forceActiveFocus() }
          }
        }
      }
    }
  }

  // `a`: the paper's acronyms, narrowing as letters are typed; Enter goes
  // to where the one chosen is spelled out.
  Rectangle {
    id: acroList
    visible: pane.acroListing
    z: 3
    anchors.bottom: foot.top
    anchors.bottomMargin: page.sp(6)
    anchors.right: parent.right
    width: Math.min(parent.width, page.sp(460))
    height: acroColumn.implicitHeight + page.sp(16)
    radius: Style.cornerRadius
    color: page.palette.background
    border.width: 1
    border.color: page.accent
    // The wheel over it stays in it: a list at its end, or none, never
    // scrolls the pages under it (2026-11-25, the mouse pass). A click on
    // its edge or words too, which reached the page and took the keys.
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.AllButtons; onWheel: function (w) { w.accepted = true } }
    Column {
      id: acroColumn
      x: page.sp(10)
      y: page.sp(8)
      width: parent.width - page.sp(20)
      spacing: page.sp(4)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: pane.acro.list.length + (pane.acro.list.length === 1 ? " acronym" : " acronyms")
          + ", underlined on the pages · Enter goes to where it is spelled out · Esc"
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      TextField {
        FieldMenu { page: pane.page; field: parent }
        id: acroField
        width: parent.width
        placeholderText: "an acronym, or words of what it stands for"
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        foreground: page.foreground
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function (event) {
          if (page.anywhereKey(event)) { event.accepted = true; return }
          var seq = Sc.fromEvent(event)
          if (seq === "Enter") { pane.acroPick(); event.accepted = true }
          else if (seq === "Esc") { pane.closeAcronyms(); event.accepted = true }
          else if (seq === "Up") { pane.acroFocus = Math.max(0, pane.acroFocus - 1); event.accepted = true }
          else if (seq === "Down") { pane.acroFocus = Math.max(0, Math.min(pane.acroChoices.length - 1, pane.acroFocus + 1)); event.accepted = true }
        }
        onTextChanged: pane.acroFocus = 0
      }
      // Narrowed to none: said, not an empty box.
      Text {
        visible: pane.acroChoices.length === 0
        width: parent.width
        textFormat: Text.PlainText
        text: "none of them starts with that, or stands for it"
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      ListView {
        id: acroRows
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { id: acroRowsBar; page: pane.page }
        TouchScroll { flickable: acroRows }
        width: parent.width
        height: Math.min(contentHeight, page.sp(300))
        clip: true
        model: pane.acroChoices
        currentIndex: pane.acroFocus
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Rectangle {
          required property var modelData
          required property int index
          width: acroRows.width - acroRowsBar.lane   // clear of the scroll bar (2026-12-02)
          height: acroRowText.implicitHeight + page.sp(4)
          radius: Style.cornerRadius
          color: pane.acroFocus === index ? page.selectedFill : acroRowArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
          Text {
            id: acroRowText
            anchors.left: parent.left
            anchors.leftMargin: page.sp(4)
            anchors.right: acroRowPage.left
            anchors.rightMargin: page.sp(8)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: "<b>" + modelData.short + "</b>&nbsp;&nbsp;" + (modelData.defined ? pane.esc(modelData.long) : "<i>not spelled out</i>")
            color: modelData.defined ? page.foreground : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            id: acroRowPage
            anchors.right: parent.right
            anchors.rightMargin: page.sp(4)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: modelData.defined ? "p. " + modelData.page : "ask"
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          MouseArea { id: acroRowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { pane.closeAcronyms(); pane.acroGo(parent.modelData.short) } }
        }
      }
    }
  }

  // The outline, made only when asked for: most papers are never asked.
  Component {
    id: tocModel
    PdfBookmarkModel {}
  }

  // `T`: the PDF's contents, as the acronyms' list: narrowing as words are
  // typed; Enter goes to the heading chosen (the back key returns).
  Rectangle {
    id: tocList
    visible: pane.tocListing
    z: 3
    anchors.bottom: foot.top
    anchors.bottomMargin: page.sp(6)
    anchors.right: parent.right
    width: Math.min(parent.width, page.sp(460))
    height: tocColumn.implicitHeight + page.sp(16)
    radius: Style.cornerRadius
    color: page.palette.background
    border.width: 1
    border.color: page.accent
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.AllButtons; onWheel: function (w) { w.accepted = true } }
    Column {
      id: tocColumn
      x: page.sp(10)
      y: page.sp(8)
      width: parent.width - page.sp(20)
      spacing: page.sp(4)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: "Contents · Enter goes there · Esc"
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      TextField {
        FieldMenu { page: pane.page; field: parent }
        id: tocField
        width: parent.width
        placeholderText: "words of a heading"
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        foreground: page.foreground
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function (event) {
          if (page.anywhereKey(event)) { event.accepted = true; return }
          var seq = Sc.fromEvent(event)
          if (seq === "Enter") { pane.tocPick(); event.accepted = true }
          else if (seq === "Esc") { pane.closeContents(); event.accepted = true }
          else if (seq === "Up") { pane.tocFocus = Math.max(0, pane.tocFocus - 1); event.accepted = true }
          else if (seq === "Down") { pane.tocFocus = Math.max(0, Math.min(pane.tocChoices.length - 1, pane.tocFocus + 1)); event.accepted = true }
        }
        onTextChanged: pane.tocFocus = 0
      }
      Text {
        visible: pane.tocChoices.length === 0
        width: parent.width
        textFormat: Text.PlainText
        text: "no heading has those words"
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      ListView {
        id: tocRowsView
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { id: tocRowsBar; page: pane.page }
        TouchScroll { flickable: tocRowsView }
        width: parent.width
        height: Math.min(contentHeight, page.sp(300))
        clip: true
        model: pane.tocChoices
        currentIndex: pane.tocFocus
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Rectangle {
          required property var modelData
          required property int index
          width: tocRowsView.width - tocRowsBar.lane
          height: tocRowText.implicitHeight + page.sp(4)
          radius: Style.cornerRadius
          color: pane.tocFocus === index ? page.selectedFill : tocRowArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
          Text {
            id: tocRowText
            anchors.left: parent.left
            anchors.leftMargin: page.sp(4) + Math.min(modelData.level, 4) * page.sp(12)
            anchors.right: tocRowPage.left
            anchors.rightMargin: page.sp(8)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: modelData.title
            color: modelData.level === 0 ? page.foreground : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            id: tocRowPage
            anchors.right: parent.right
            anchors.rightMargin: page.sp(4)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "p. " + (modelData.page + 1)
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          MouseArea { id: tocRowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { pane.closeContents(); pane.tocGo(parent.modelData) } }
        }
      }
    }
  }

  // Which project the paper is for, asked once on its first mark.
  Rectangle {
    id: tagAsk
    visible: pane.askingTag
    z: 3
    anchors.bottom: foot.top
    anchors.bottomMargin: page.sp(6)
    width: Math.min(parent.width, page.sp(420))
    height: tagColumn.implicitHeight + page.sp(16)
    radius: Style.cornerRadius
    color: page.palette.background
    border.width: 1
    border.color: page.accent
    // The wheel over it stays in it: a list at its end, or none, never
    // scrolls the pages under it (2026-11-25, the mouse pass). A click on
    // its edge or words too, which reached the page and took the keys.
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.AllButtons; onWheel: function (w) { w.accepted = true } }
    Column {
      id: tagColumn
      x: page.sp(10)
      y: page.sp(8)
      width: parent.width - page.sp(20)
      spacing: page.sp(4)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: "Which project is this paper for? Enter keeps it in its reading note · Esc: none"
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      TextField {
        FieldMenu { page: pane.page; field: parent }
        id: tagField
        width: parent.width
        placeholderText: "a project's name or #tag"
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        foreground: page.foreground
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function (event) {
          if (page.anywhereKey(event)) { event.accepted = true; return }
          var seq = Sc.fromEvent(event)
          // Letters typed that match no project: kept open to be put
          // right, not taken for none (2026-11-27); Esc is none.
          if (seq === "Enter") {
            var c = pane.tagChoices[pane.tagFocus]
            if (c || tagField.text.trim() === "") pane.chooseProject(c ? c.tag : "")
            event.accepted = true
          }
          else if (seq === "Esc") { pane.chooseProject(""); event.accepted = true }
          else if (seq === "Up") { pane.tagFocus = Math.max(0, pane.tagFocus - 1); event.accepted = true }
          else if (seq === "Down") { pane.tagFocus = Math.min(pane.tagChoices.length - 1, pane.tagFocus + 1); event.accepted = true }
        }
        onTextChanged: pane.tagFocus = 0
      }
      Repeater {
        model: pane.tagChoices
        Rectangle {
          required property var modelData
          required property int index
          width: tagColumn.width
          height: tagRowText.implicitHeight + page.sp(4)
          radius: Style.cornerRadius
          color: pane.tagFocus === index ? page.selectedFill : tagRowArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
          Text {
            id: tagRowText
            anchors.left: parent.left
            anchors.leftMargin: page.sp(4)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "#" + modelData.tag + "  " + modelData.name
            color: page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          MouseArea { id: tagRowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pane.chooseProject(parent.modelData.tag) }
        }
      }
    }
  }

  Loader {
    id: loader
    active: pane.rel !== ""
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: foot.top
    sourceComponent: Item {
      property alias doc: doc
      property alias view: view
      PdfDocument { id: doc; source: pane.url() }
      PdfPages {
        id: view
        anchors.fill: parent
        document: doc
        page: pane.page
        live: pane.settled
        minScale: 0.3 * (pane.fitBase || 1)
        maxScale: 4 * (pane.fitBase || 1)
        sidewaysScale: 1.01 * (pane.fitBase || 1)
        slack: page.sp(40)
        dark: pane.dark
        // The paper under each page's picture (see-through around the
        // ink): the ground too, dark.
        paperColor: pane.dark ? pane.darkGround : "white"
        // A page's edge against the pane, light or dark (2026-11-27: white
        // paper on a light theme's white had none).
        edgeColor: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.12)
        // The theme's selection, not Qt's own blue.
        selectionColor: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.3)
        // A text cursor where words can be selected; none over a scan.
        textual: pane.read.text !== false
        darkEffect: darkPage
        overlay: marksLayer
        onLinkTapped: function (link) { pane.followLink(link) }
        onModifiedWheel: function (ev, at) { pane.wheel(ev, at) }
      }
    }
  }

  // Option A: Floating `highlight [m] · question [q] · comment [c] · copy`
  // pill anchored directly above (or below when near top) the selected PDF
  // text passage (comment and copy since 2026-12-09, the audit).
  Rectangle {
    id: selectionPill
    z: 60
    // Not while the words are still being dragged over (it hopped about
    // over them), nor while they are being marked (2026-11-27).
    visible: pane.ready && pane.markable && !!pane.selBox && !pane.noting && !pane.finding && !pane.askingTag && !pane.jumpingPage
      && !(pane.view && pane.view.selecting) && !pane.marking
      && pane.selBox.bottom > 0 && pane.selBox.top < pane.height - foot.height
    width: selPillRow.implicitWidth + page.sp(20)
    height: selPillRow.implicitHeight + page.sp(10)
    radius: page.sp(7)
    color: page.sunk
    border.width: 1
    border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.22)
    x: pane.selBox ? Math.round(Math.max(page.sp(8), Math.min(pane.width - width - page.sp(8), pane.selBox.x - width / 2))) : 0
    y: {
      if (!pane.selBox) return 0
      var above = pane.selBox.top - height - page.sp(10)
      if (above >= page.sp(6)) return Math.round(above)
      return Math.round(Math.min(pane.height - foot.height - height - page.sp(6), pane.selBox.bottom + page.sp(10)))
    }
    // A click between its words is the pill's, as on the mark's pill: it
    // reached the page and let go of the words just selected (2026-11-27).
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.AllButtons; onWheel: function (w) { w.accepted = false } }
    Row {
      id: selPillRow
      anchors.centerIn: parent
      spacing: page.sp(10)
      Repeater {
        model: pane.selWords
        delegate: Row {
          required property var modelData
          required property int index
          anchors.verticalCenter: parent.verticalCenter
          spacing: page.sp(10)
          Rectangle {
            visible: index > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: page.sp(12)
            color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
          }
          Item {
            width: selWordRow.implicitWidth
            height: selWordRow.implicitHeight
            anchors.verticalCenter: parent.verticalCenter
            Row {
              id: selWordRow
              spacing: page.sp(5)
              Rectangle {
                visible: modelData.dot !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: page.sp(7); height: width; radius: width / 2
                color: modelData.dot === "q" ? page.palette.blue : page.palette.yellow
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.word
                color: selWordArea.containsMouse && page.handOn ? page.accent : page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              KeyCaps {
                anchors.verticalCenter: parent.verticalCenter
                page: pane.page
                key: modelData.act !== "" ? page.keyName(modelData.act) : Sc.show(modelData.key)
                size: page.fs(Style.font.caption)
              }
            }
            MouseArea {
              id: selWordArea
              anchors.fill: parent
              anchors.margins: -page.sp(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: pane.selDo(modelData.word)
              Tip { host: pane.page; act: modelData.act; shown: parent.containsMouse
                    text: modelData.act !== "" ? page.tip(modelData.does, modelData.act) : modelData.does + "   " + Sc.show(modelData.key) }
            }
          }
        }
      }
    }
  }

  // A mark clicked: `chat · question · comment · remove` by it, in the
  // selection pill's look, each word doing what its key does on it
  // (2026-11-25, the mouse pass). Not with words selected: their pill is
  // the one shown, and `m`/`q` would mark them.
  Rectangle {
    id: pickPill
    z: 60
    visible: pane.ready && !!pane.pickBox && !pane.selBox && !pane.noting && !pane.finding && !pane.askingTag
      && !pane.jumpingPage && !pane.acroListing
      && pane.pickBox.bottom > 0 && pane.pickBox.top < pane.height - foot.height
    width: pickPillRow.implicitWidth + page.sp(20)
    height: pickPillRow.implicitHeight + page.sp(10)
    radius: page.sp(7)
    color: page.sunk
    border.width: 1
    border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.22)
    x: pane.pickBox ? Math.round(Math.max(page.sp(8), Math.min(pane.width - width - page.sp(8), pane.pickBox.x - width / 2))) : 0
    y: {
      if (!pane.pickBox) return 0
      var above = pane.pickBox.top - height - page.sp(10)
      if (above >= page.sp(6)) return Math.round(above)
      return Math.round(Math.min(pane.height - foot.height - height - page.sp(6), pane.pickBox.bottom + page.sp(10)))
    }
    // A click between its words is the pill's, not the page's (which would
    // let go of the mark); the wheel goes on to the pages.
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.AllButtons; onWheel: function (w) { w.accepted = false } }
    Row {
      id: pickPillRow
      anchors.centerIn: parent
      spacing: page.sp(10)
      Repeater {
        model: pane.pickWords
        delegate: Row {
          required property var modelData
          required property int index
          anchors.verticalCenter: parent.verticalCenter
          spacing: page.sp(10)
          Rectangle {
            visible: index > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: page.sp(12)
            color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
          }
          Item {
            width: pickWordRow.implicitWidth
            height: pickWordRow.implicitHeight
            anchors.verticalCenter: parent.verticalCenter
            Row {
              id: pickWordRow
              spacing: page.sp(5)
              Rectangle {
                visible: modelData.dot !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: page.sp(7); height: width; radius: width / 2
                color: modelData.dot === "q" ? page.palette.blue : page.palette.yellow
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.word
                color: pickWordArea.containsMouse && page.handOn ? page.accent : page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              KeyCaps {
                anchors.verticalCenter: parent.verticalCenter
                page: pane.page
                key: page.keyName(modelData.act)
                size: page.fs(Style.font.caption)
              }
            }
            MouseArea {
              id: pickWordArea
              anchors.fill: parent
              anchors.margins: -page.sp(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: pane.pickDo(modelData.act)
              Tip { host: pane.page; act: modelData.act; shown: parent.containsMouse; text: page.tip(modelData.does, modelData.act) }
            }
          }
        }
      }
    }
  }

  TextField {
    FieldMenu { page: pane.page; field: parent }
    id: gotoField
    z: 55
    visible: pane.jumpingPage
    anchors.bottom: foot.top
    anchors.bottomMargin: page.sp(6)
    anchors.left: parent.left
    width: Math.min(page.sp(260), parent.width)
    placeholderText: "page 1–" + pane.pages + " · Enter jumps · Esc cancels"
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
    foreground: page.foreground
    // The wheel over it stays in it, as over the panels (2026-11-25).
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.NoButton; onWheel: function (w) { w.accepted = true } }
    Keys.onPressed: function (event) {
      // The page's own keys first, as in every box (2026-11-25).
      if (page.anywhereKey(event)) { event.accepted = true; return }
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { pane.commitGoto(); event.accepted = true }
      else if (event.key === Qt.Key_Escape) { pane.closeGoto(); event.accepted = true }
    }
  }

  // Its DOI given by hand (the foot's "give its DOI", 2026-12-09).
  TextField {
    FieldMenu { page: pane.page; field: parent }
    id: keyField
    z: 55
    visible: pane.keyAsking
    anchors.bottom: foot.top
    anchors.bottomMargin: page.sp(6)
    anchors.left: parent.left
    width: Math.min(page.sp(460), parent.width)
    placeholderText: "its DOI or the article's link · Enter gives it a key · Esc cancels"
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
    foreground: page.foreground
    MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.NoButton; onWheel: function (w) { w.accepted = true } }
    Keys.onPressed: function (event) {
      if (page.anywhereKey(event)) { event.accepted = true; return }
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { pane.keyGive(); event.accepted = true }
      else if (event.key === Qt.Key_Escape) { pane.keyCancel(); event.accepted = true }
    }
  }

  // Option A: Quiet split clickable footer — status & clickable page jump on
  // the left; subtle clickable toggles (`dark`, `fit`, `find`, `acronyms`,
  // `reading note`) on the right. Full-width status line takes over when
  // reporting an error, OCR progress, or picked-mark actions. Each word is
  // clicked a little beyond its letters (2026-11-25, the mouse pass).
  Item {
    id: foot
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    // Beside the note the pane runs to its sheet's edges: the foot keeps
    // the header's inset (2026-12-06, it sat flush and its end was cut).
    anchors.leftMargin: pane.beside ? page.sp(16) : 0
    anchors.rightMargin: pane.beside ? page.sp(16) : 0
    height: Math.max(footStatus.implicitHeight, footRight.implicitHeight) + page.sp(2)
    readonly property int count: (pane.read.marks || []).length
    // A mark picked by a click has its pill by it: the foot stays as it is
    // (2026-12-09, the audit: dark, the size, find, the key, "in Zotero ✓"
    // and back all went while one was picked). Picked by the keys, with no
    // pill, the foot says their keys.
    readonly property bool fullStatus: pane.error !== "" || !pane.ready || pane.readError !== "" || pane.footSaid !== "" || pane.asking
      || pane.flashMissed !== "" || !!pane.ocrProgress || (pane.picked !== "" && !pickPill.visible)
    // Narrow (a split, a tab beside the note), the foot's words go one by
    // one, the least needed first, rather than the line's end being cut
    // (2026-12-09, the audit: the key, "read scan", back and a Zotero
    // warning were the ones cut). What warns and the way back never go;
    // each word that goes keeps its key. [wanted, width, rank]: the lowest
    // rank goes first, 99 never.
    readonly property bool sentWarns: !!pane.sentOf && ["changed", "deleted", "failed", "refused", "unsupported", "alone"].indexOf(pane.sentOf.state) >= 0 && !pane.sending
    readonly property var words: [
      [true, pageWord.implicitWidth, 9], [marksWord.wanted, marksWord.implicitWidth, 3],
      [pane.keyWord !== "", keyText.implicitWidth, 7], [pane.sentWord !== "", sentText.implicitWidth, foot.sentWarns ? 99 : 6],
      [pane.ocrable, ocrWord.implicitWidth, 8], [!!pane.jumpBack, backWord.implicitWidth, 99],
      [true, darkWord.implicitWidth, 2], [true, fitWord.implicitWidth, 4], [true, findWord.implicitWidth, 5],
      [pane.acro.list.length > 0, acroWord.implicitWidth, 1], [!!(pane.read && pane.read.note), noteWord.implicitWidth, 0]]
    readonly property int keepFrom: Layout.keepFrom(foot.words, foot.width - page.sp(12), page.sp(10))

    Text {
      id: footStatus
      visible: foot.fullStatus
      anchors.fill: parent
      verticalAlignment: Text.AlignVCenter
      horizontalAlignment: Text.AlignRight
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: pane.error !== "" ? pane.error
        : !pane.ready ? "reading…"
        : pane.readError !== "" ? pane.readError
        : pane.footSaid !== "" ? pane.footSaid
        : pane.asking ? pane.askLine
        : pane.flashMissed !== "" ? "those words are " + pane.flashMissed
        : pane.ocrProgress ? "page " + (pane.current + 1) + " of " + pane.pages + " · reading the scan, page " + Math.max(1, pane.ocrProgress.page) + " of " + (pane.ocrProgress.pages || pane.pages) + "…"
        : "page " + (pane.current + 1) + " / " + pane.pages + "   "
          // Two keys and the sheet of the rest (2026-12-07, the review: five
          // in a line too small to read); the mark's kind and removing it
          // are in the keys sheet, and on its hover.
          + (page.paper.paneAskable(pane) ? page.keyName("pdfGo") + " chat · " : "")
          + page.keyName("pdfNote") + " comment · " + page.keyName("keys") + " keys"
      color: pane.error !== "" || pane.readError !== "" ? page.urgent : pane.asking && pane.footSaid === "" ? page.dim : page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        Tip { host: page; shown: parent.containsMouse && footStatus.truncated; text: footStatus.text }
      }
    }

    Row {
      id: footLeft
      visible: !foot.fullStatus
      anchors.left: parent.left
      anchors.right: footRight.left
      anchors.rightMargin: page.sp(12)
      anchors.verticalCenter: parent.verticalCenter
      spacing: page.sp(8)
      clip: true

      Text {
        id: pageWord
        visible: 9 >= foot.keepFrom
        textFormat: Text.PlainText
        text: "page " + (pane.current + 1) + " / " + pane.pages
        color: pageNumArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: pageNumArea.containsMouse && page.handOn
        MouseArea {
          id: pageNumArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.openGoto()
          Tip { host: page; act: "pdfGoto"; shown: parent.containsMouse; text: page.tip("Jump to a page number", "pdfGoto") }
        }
      }

      Text {
        id: marksWord
        readonly property bool wanted: foot.count > 0 || (pane.read.tags || []).length > 0 || pane.ocrable || !!pane.read.ocr || pane.tagSaid !== "" || pane.read.unplaced > 0
        visible: wanted && 3 >= foot.keepFrom
        textFormat: Text.PlainText
        text: (foot.count > 0 ? "·  " + foot.count + (foot.count === 1 ? " mark" : " marks") : "")
          + ((pane.read.tags || []).length > 0 ? (foot.count > 0 ? "  ·  " : "·  ") + pane.read.tags.map(function (x) { return "#" + x }).join(" ") : "")
          + (pane.tagSaid !== "" ? " (kept in reading note)" : "")
          + (pane.read.ocr ? "  ·  OCR" : "")
          + (pane.read.unplaced > 0 ? "  ·  " + pane.read.unplaced + " unplaced" : "")
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }

      Text {
        id: keyText
        visible: pane.keyWord !== "" && 7 >= foot.keepFrom
        textFormat: Text.PlainText
        text: pane.keyWord
        color: keyArea.containsMouse && page.handOn ? page.accent : pane.keyOf && pane.keyOf.citekey ? page.dim : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: keyArea.containsMouse && page.handOn
        MouseArea {
          id: keyArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          cursorShape: pane.keyLooking ? Qt.ArrowCursor : Qt.PointingHandCursor
          onClicked: function (mouse) { pane.keyClicked(mouse.button === Qt.RightButton) }
          Tip { host: page; shown: parent.containsMouse && pane.keyTip !== ""; text: pane.keyTip }
        }
      }

      Text {
        id: sentText
        visible: pane.sentWord !== "" && (foot.sentWarns || 6 >= foot.keepFrom)
        textFormat: Text.PlainText
        text: pane.sentWord
        color: sentArea.containsMouse && page.handOn ? page.accent : pane.sentOf && pane.sentOf.state === "sent" ? page.dim : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: sentArea.containsMouse && page.handOn
        MouseArea {
          id: sentArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          cursorShape: pane.sending ? Qt.ArrowCursor : Qt.PointingHandCursor
          onClicked: function (mouse) { pane.sentClicked(mouse.button === Qt.RightButton) }
          Tip { host: page; shown: parent.containsMouse && pane.sentTip !== ""; text: pane.sentTip }
        }
      }

      Text {
        id: ocrWord
        visible: pane.ocrable && 8 >= foot.keepFrom
        textFormat: Text.PlainText
        text: "·  read scan"
        color: ocrArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: ocrArea.containsMouse && page.handOn
        MouseArea {
          id: ocrArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.readScan()
          Tip { host: page; act: "pdfOcr"; shown: parent.containsMouse; text: page.tip("Run OCR on this scanned PDF", "pdfOcr") }
        }
      }

      Text {
        id: backWord
        visible: !!pane.jumpBack
        textFormat: Text.PlainText
        text: "·  back"
        color: backJumpArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: backJumpArea.containsMouse && page.handOn
        MouseArea {
          id: backJumpArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.jumpReturn()
          Tip { host: page; act: "linkBack"; shown: parent.containsMouse; text: page.tip("Back to where you were", "linkBack") }
        }
      }
    }

    Row {
      id: footRight
      visible: !foot.fullStatus
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: page.sp(10)

      Text {
        id: darkWord
        visible: 2 >= foot.keepFrom
        textFormat: Text.PlainText
        text: "dark"
        color: darkArea.containsMouse && page.handOn ? page.accent : pane.dark ? page.foreground : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.weight: pane.dark ? Font.Medium : Font.Normal
        font.pixelSize: page.fs(Style.font.caption)
        MouseArea {
          id: darkArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.toggleDark()
          Tip { host: page; act: "pdfDark"; shown: parent.containsMouse; text: page.tip(pane.dark ? "Show original paper colours" : "Dark pages in theme colours", "pdfDark") }
        }
      }

      // The size it is at, as `dark` says it is dark (2026-11-27: always
      // "fit", sized up or not): 140% sized, "whole page" fitted so.
      Text {
        id: fitWord
        visible: 4 >= foot.keepFrom
        readonly property bool sized: Math.abs(pane.zoom - 1) > 0.01
        textFormat: Text.PlainText
        text: sized ? Math.round(pane.zoom * 100) + "%" : pane.wholePage ? "whole page" : "fit"
        color: fitArea.containsMouse && page.handOn ? page.accent : sized || pane.wholePage ? page.foreground : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        MouseArea {
          id: fitArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.fitToggle()
          Tip { host: page; act: "pdfFit"; shown: parent.containsMouse
                text: page.tip(fitWord.sized ? "Fit again" : pane.wholePage ? "Fit by its text" : "Fit the whole page", "pdfFit") }
        }
      }

      Text {
        id: findWord
        visible: 5 >= foot.keepFrom
        textFormat: Text.PlainText
        text: "find"
        color: findArea.containsMouse && page.handOn ? page.accent : pane.finding ? page.foreground : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        MouseArea {
          id: findArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.openFind()
          Tip { host: page; act: "pdfFind"; shown: parent.containsMouse; text: page.tip("Find words in this PDF", "pdfFind") }
        }
      }

      Text {
        id: acroWord
        visible: pane.acro.list.length > 0 && 1 >= foot.keepFrom
        textFormat: Text.PlainText
        text: "acronyms"
        color: acroBtnArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        MouseArea {
          id: acroBtnArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.openAcronyms()
          Tip { host: page; act: "pdfAcronyms"; shown: parent.containsMouse; text: page.tip("List acronyms in this paper", "pdfAcronyms") }
        }
      }

      Text {
        id: noteWord
        visible: !!(pane.read && pane.read.note) && 0 >= foot.keepFrom
        textFormat: Text.PlainText
        text: "reading note"
        color: noteBtnArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: noteBtnArea.containsMouse && page.handOn
        MouseArea {
          id: noteBtnArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: go()
          // Its key too (pdfReadingNote); the back key returns from it.
          function go() {
            if (!pane.read || !pane.read.note) { page.showHint("no reading note for this paper yet"); return }
            page.used("pdf", "reading-note")
            page.openFile(pane.read.note, false)
          }
          Tip { host: page; act: "pdfReadingNote"; shown: parent.containsMouse; text: page.tips([["Open this paper's reading note", "pdfReadingNote"], ["Back here from it", "linkBack"]]) }
        }
      }
    }
  }
}
