import Quickshell
import Quickshell.Io
import QtQuick
import QtTest
import qs.Commons
// Qt 6.12's QtQuick has a `Color` of its own that shadows the shell's
// (2026-10-18): the shell's palette is named through the module.
import qs.Commons as Commons
import "page"
import "page/Shortcuts.js" as Sc
import "page/Say.js" as Say
import "page/Task.js" as Task
import "page/Queue.js" as Queue

// The page under test: a stand-in for omarchy-shell (toggle / summon / hide
// as shell.qml does them), plus IPC handles to drive the page without a
// keyboard. tests/page/run.py builds a throwaway config around this file.
ShellRoot {
  QtObject {
    id: fakeShell
    function hide(id) { page.close(); return true }
    property var seenRows: []    // dashDrawn's: the drawn rows seen so far
    property var held: null      // the board's card a pointer holds (boardPress)
    function boardCard(words) {
      var b = page.dashItem.weekBoardRef
      function walk(it) {
        if (!it) return null
        if (it.cardKey !== undefined && it.pos >= 0 && it.visible && b.title(it.row) === words) return it
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) { var f = walk(kids[i]); if (f) return f }
        return null
      }
      return walk(b)
    }
    // The first run's sheet, or the one Settings asks again with.
    function sheetOf(sheet) { return sheet === "model" ? page.modelItem.setupRef : sheet === "notes" ? page.notesItem.setupRef : page.setupItem }
    // What keys put in a line's field. A key inserts characters; `insert`
    // on a rich field reads html — so a row drawn rich for its leading
    // (NoteEditor.leading, 2026-11-19) takes them as text kept as typed:
    // escaped, its spaces and new lines held by pre-wrap.
    function keyIn(it, s) {
      if (it.field.textFormat !== TextEdit.RichText) { it.field.insert(it.field.cursorPosition, s); return }
      var h = s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
      it.field.insert(it.field.cursorPosition, "<span style=\"white-space:pre-wrap\">" + h + "</span>")
    }
  }
  Page {
    id: page; shell: fakeShell; windowTitle: "Page scratch"
    TextMetrics { id: faceText; text: "Hamburgefonstiv" }    // face()'s
  }
  // Real pointer events, delivered through the page's window as a mouse's
  // are (QtTest's), for what only a drag shows: a selection in a PDF.
  TestCase { id: pointer; name: "pointer"; when: false }
  IpcHandler {
    target: "page"
    function summon(payload: string): void { page.open(payload) }
    function toggle(payload: string): void { if (page.opened) fakeShell.hide("longhand.page"); else page.open(payload) }
    function closeAll(): void { page.windowOpen = false; page.closeNow() }
    // The pad (2026-12-10): its layer's size and place, the screen's room
    // it stands on (offscreen: the shim's PanelWindow), and the note's
    // place in it.
    function padBox(): string {
      var w = page.padPanel, c = page.contentItemRef
      var named = function (it, name) {
        if (!it) return null
        if (it.objectName === name) return it
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) { var f = named(kids[i], name); if (f) return f }
        return null
      }
      var seal = named(c, "seal"), date = named(c, "dateText")
      return JSON.stringify({ seal: seal ? { x: seal.x, w: seal.width, h: seal.height } : null,
                              date: date ? { x: date.x, w: date.width, h: date.implicitHeight } : null,
                              shown: w.visible, x: w.x, y: w.y, w: w.width, h: w.height,
                              padW: page.padWidth, padH: page.padHeight, gap: page.padGap,
                              screen: w.screen ? { w: w.screen.width, h: w.screen.height } : null, inScreen: page.padInScreen, leaving: page.padLeaving,
                              opened: page.opened, beyond: page.beyondNote,
                              sheet: { x: page.sheetX, w: page.sheetWidth, cw: c.width, ch: c.height } })
    }
    function state(): string { return JSON.stringify({ overlay: page.overlayOpen, window: page.windowOpen, active: page.windowActive, ready: page.editorItem.enabled }) }
    // The first run (SetupSheet.qml): where it is, and a key to it.
    function setupState(): string {
      var s = page.setupItem, svc = page.noteService
      var svcObj = { configured: svc.configured, needsSetup: svc.needsSetup, ready: svc.ready, note: svc.notePath, err: svc.configError + svc.error }
      if (!s) return JSON.stringify({ visible: false, step: "", pick: 0, found: false, error: "", svc: svcObj,
                                      titles: [], details: [], explain: "", hold: "", binding: false, mark: "", question: "", copied: "", missing: [] })
      return JSON.stringify({ visible: s.visible, step: s.step, pick: s.pick, found: s.found !== null, error: s.error,
                              svc: svcObj,
                              titles: s.options.map(function (o) { return o.title }),
                              details: s.options.map(function (o) { return o.detail }),
                              explain: s.explain, hold: s.hold, binding: s.binding, mark: s.stepMark, question: s.question, copied: s.copied,
                              missing: s.missing.map(function (m) { return m.label + "   " + m.line }) })
    }
    // The first note's welcome: shown or not, and its words.
    function welcome(): string {
      return JSON.stringify({ shown: page.welcomeShown, armed: page.welcome,
                              lines: [page.welcomeWrite, page.welcomeMarks, page.welcomeAsk, page.welcomePrivate, page.welcomeHold, page.welcomeKeys].filter(function (t) { return t !== "" }) })
    }
    function setupKey(k: int): string { return String(page.setupItem.key({ key: k })) }
    // The sheet's buttons (2026-11-29, the buttons pass): those shown, and
    // one clicked through the window as a hand clicks it, at its middle
    // (false when it is not shown, or not clickable). `sheet` is "setup",
    // "model" or "notes".
    function setupButtons(sheet: string): string {
      var s = fakeShell.sheetOf(sheet)
      return JSON.stringify(s.buttons.map(function (n) { var b = s.buttonItem(n); return { name: n, label: b.label, key: b.key, on: b.on } }))
    }
    function setupClick(sheet: string, name: string): bool {
      var b = fakeShell.sheetOf(sheet).buttonItem(name)
      if (!b || !b.visible || !b.on) return false
      pointer.mouseClick(b, b.width / 2, b.height / 2, Qt.LeftButton)
      return true
    }
    // A step that failed, as a command that fails makes it (its Enter and
    // Try again run the step's command again; Esc and Back go to `from`).
    function setupFail(sheet: string, text: string, from: string): void { fakeShell.sheetOf(sheet).fail(text, from) }
    // Whether the keys are where they were: the list's, or the path's.
    function setupFocus(sheet: string): string {
      var s = fakeShell.sheetOf(sheet)
      return s.pathFocus ? "path" : s.listFocus ? "list" : s.filterFocus ? "filter" : "none"
    }
    // A key as the sheet's own keys take it on a first run: the window's few first, then the sheet's.
    function setupPageKey(k: int, mods: int): string {
      var ev = { key: k, text: "", modifiers: mods }
      return String(page.setupKey(ev) || page.setupItem.key(ev))
    }
    function setupTypePath(t: string): void { page.setupItem.typePath(t) }   // typed, then Enter
    // The path's field: typed into, and a key in it (Tab completes).
    function setupPath(): string { return JSON.stringify({ text: page.setupItem.pathText, matches: page.setupItem.matches }) }
    function setupType(t: string): void { page.setupItem.pathText = t }
    function setupPathKey(k: int): string { return String(page.setupItem.pathKey({ key: k, text: "", modifiers: 0 })) }
    // The model question again, from Settings (ModelSheet.qml).
    function modelState(): string {
      var s = page.modelItem ? page.modelItem.setupRef : null
      if (!s) return JSON.stringify({ visible: false, step: "", pick: 0, found: false, error: "", signing: false,
                                      view: page.settingsOpen ? page.settingsView : "", said: page.sayModel(),
                                      titles: [], details: [], current: false, explain: "", filter: "", looking: false })
      return JSON.stringify({ visible: s.visible, step: s.step, pick: s.pick, found: s.found !== null, error: s.error, signing: s.signing,
                              view: page.settingsOpen ? page.settingsView : "", said: page.sayModel(),
                              titles: s.options.map(function (o) { return o.title }),
                              details: s.options.map(function (o) { return o.detail }),
                              current: s.options.map(function (o) { return !!o.current }),
                              explain: s.explain, filter: s.filterText, looking: s.step === "models" && s.ocModels === null })
    }
    function modelKey(k: int): string { return page.modelItem ? String(page.modelItem.setupRef.key({ key: k })) : "false" }
    // A sign-in started (the stub's waits), whether its program runs, and
    // the crumb's way out (ModelSheet.qml).
    function modelSignIn(route: string): void { page.modelItem.setupRef.signIn(route) }
    function modelSigning(): string { return String(!!page.modelItem && page.modelItem.setupRef.loginRunning) }
    function modelLeave(): void { page.closeModel() }
    // The notes' folder again, from Settings (ModelSheet.qml, view "notes").
    function notesState(): string {
      var s = page.notesItem ? page.notesItem.setupRef : null
      if (!s) return JSON.stringify({ visible: false, step: "", pick: 0, found: false, error: "",
                                      view: page.settingsOpen ? page.settingsView : "", said: page.sayNotes(),
                                      titles: [], current: false, explain: "" })
      return JSON.stringify({ visible: s.visible, step: s.step, pick: s.pick, found: s.found !== null, error: s.error,
                              view: page.settingsOpen ? page.settingsView : "", said: page.sayNotes(),
                              titles: s.options.map(function (o) { return o.title }),
                              current: s.options.map(function (o) { return !!o.current }), explain: s.explain })
    }
    function notesKey(k: int): string { return String(page.notesItem.setupRef.key({ key: k })) }
    function notesTypePath(t: string): void { page.notesItem.setupRef.typePath(t) }
    // The notes folder not there (a folder moved or renamed): what the
    // page says, and its card's way to choose it again.
    function problem(): string { return JSON.stringify({ problem: page.problem, missing: page.noteService.vaultMissing }) }
    function chooseNotes(): void { page.chooseNotes() }
    // opencode's models (2026-11-29): the filter typed into, and a key in it.
    function modelType(t: string): void { page.modelItem.setupRef.filterText = t }
    function modelFilterKey(k: int): string { return String(page.modelItem.setupRef.filterKey({ key: k, text: "", modifiers: 0 })) }
    // The note
    function text(): string { return page.editorItem.text }
    // A line of the note holds the window's keys (whether or not the
    // window, told never to take focus, is the active one).
    function noteHasKeys(): bool { return page.editorItem.holdsFocus() }
    // The page's face, and the cuts the machine has of it.
    function face(): string {
      var cut = function (style, weight) {
        faceText.font.family = page.fontFamily
        faceText.font.styleName = style
        faceText.font.weight = weight
        faceText.font.pixelSize = 40
        return Math.round(faceText.advanceWidth * 10) / 10
      }
      return JSON.stringify({ family: page.fontFamily, style: page.fontStyle,
                              regular: cut("", 400), bold: cut("", 700), heading: cut("Bold", 400), semi: cut("SemiBold", 600) })
    }
    // The page photographs itself, whatever is in front of it on screen.
    function shot(path: string): void { page.contentItem.grabToImage(function (r) { r.saveToFile(path) }) }
    function insert(s: string): void { var e = page.editorItem; e.insert(e.cursorPosition, s) }
    // Each letter written and saved at once, so the saves overlap: the
    // last one must be what the file and the page are left with — and until
    // it has landed, the page knows a save is on its way (the check waits
    // for that). Says whether it knew, right after the last save began.
    function saveBurst(s: string): bool {
      var e = page.editorItem
      for (var i = 0; i < s.length; i++) { e.insert(e.length, s.charAt(i)); page.flush() }
      return page.noteSaving
    }
    // As fingers do it: into the focused line's field, so the editor sees
    // typing (typed()), and Enter as the key does it.
    // The row the fingers would be in: the focused one, or — since this
    // window is told never to take focus — the one the cursor sits on.
    function type(s: string): void {
      var e = page.editorItem
      // A new line typed at the end of a line's words starts after its
      // tail (its date, priority, do-date), as the Enter key does
      // (NoteEditor.returnKey); inserted into the field, the tail went down
      // with the new line's words.
      var r = e.rows[page.lineIndexAt(e.cursorPosition)]
      if (s.charAt(0) === "\n" && r && r.suffix !== "" && e.cursorPosition >= r.bodyEnd) {
        e.insert(r.start + r.raw.length, s)
        return
      }
      var it = e.rowItem(e.focusedRow) || e.rowItem(page.lineIndexAt(e.cursorPosition))
      // A row with emphasis in it is rich text, and a rich field reads what
      // is handed to `insert` as html — which keys never are. Go through the
      // note there, the way the key path ends up doing.
      if (it.rich) e.insert(e.cursorPosition, s)
      else fakeShell.keyIn(it, s)
    }
    // Typing that stops once the note holds `stop`, checked in the same
    // breath, so no key lands after it unseen.
    function typeUnless(s: string, stop: string): bool {
      if (page.editorItem.text.indexOf(stop) >= 0) return false
      type(s)
      return true
    }
    function backspace(n: int): void {
      var e = page.editorItem
      var f = (e.rowItem(e.focusedRow) || e.rowItem(page.lineIndexAt(e.cursorPosition))).field
      var at = f.cursorPosition
      f.remove(Math.max(0, at - n), at)
    }
    function enter(): void {
      var e = page.editorItem
      e.returnKey(e.rowItem(e.focusedRow) || e.rowItem(page.lineIndexAt(e.cursorPosition)), false)
    }
    function undo(): void { page.editorItem.undo() }
    function pending(line: int): bool { var it = page.editorItem.rowItem(line); return !!it && it.pending }
    function cursor(pos: int): void { page.editorItem.setCursor(pos, true) }
    function cursorEnd(): void { page.editorItem.setCursor(page.editorItem.length, true) }
    function cursorLine(): int { return page.lineIndexAt(page.editorItem.cursorPosition) }
    function cursorAt(): int { return page.editorItem.cursorPosition }
    function tick(line: int): void { page.editorItem.toggleCheckbox(line) }
    function erase(a: int, b: int): void { page.editorItem.remove(a, b) }
    // The whole lines, marker and tail, deleted as a selection is (an undo
    // step of its own). Both ends are set as they are: a selection's
    // moving end only stops where the cursor can, inside a line's words.
    function removeLines(first: int, last: int): void {
      var e = page.editorItem, a = e.rows[first], b = e.rows[last]
      e.selAnchor = a.start
      e.selCursor = Math.min(e.text.length, b.start + b.raw.length + 1)
      e.removeSpan()
    }
    function removeLine(line: int): void { removeLines(line, line) }
    function openDay(stem: string): void { page.openNote(stem) }
    function header(): string { return page.dateLabel }
    // Prompts and keys
    // Nothing is asked under the cursor any more (2026-10-17): always null.
    function ask(): string { return "null" }
    function marks(): string { return JSON.stringify(page.paint.map(function (m) { return m.sending ? "sending" : m.reply ? (m.unread ? "reply:unread" : "reply") : m.failed ? "failed" : "other" })) }
    function trigger(): string { return page.triggerForBlock(page.currentHash) }
    function sign(): string { return page.currentTrigger }
    function askNow(): void { page.sendCurrent() }
    // Privacy: the note the agent may not see.
    function togglePrivate(): void { page.togglePrivate() }
    function isPrivate(): bool { return page.noteService.notePrivate }
    // The header's right side as it reads (2026-11-26, the header pass):
    // each shown thing left to right, a word as its words, the hairline
    // "|", the saved dot "●".
    function headerWords(): string {
      var find = function (it) {
        if (!it) return null
        if (it.objectName === "headerRight") return it
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) { var f = find(kids[i]); if (f) return f }
        return null
      }
      var row = find(page.contentItem || page)
      if (!row) for (var w = 0; w < page.data.length && !row; w++) row = find(page.data[w])
      if (!row) return "[]"
      var words = []
      var said = function (it) {
        if (typeof it.text === "string") return it.text
        var t = []
        for (var k = 0; k < it.children.length; k++) if (it.children[k].visible) { var w = said(it.children[k]); if (w !== "") t.push(w) }
        return t.join(" ")
      }
      for (var i = 0; i < row.children.length; i++) {
        var c = row.children[i]
        if (!c.visible) continue
        if (typeof c.text === "string" || c.children.length > 0) { var x = said(c); if (x !== "") { words.push(x); continue } }
        if (c.width <= 1.5) words.push("|")
        else if (c.radius > 0) words.push("●")
      }
      return JSON.stringify(words)
    }
    function chatHasKeys(): bool { return !!(page.marginItem && page.marginItem.chatFieldRef.activeFocus) }
    function agentOn(): bool { return page.agentOn }
    // `@` calling a project
    // `@`'s one list: a project by its tag (+tag to make one), a paper as
    // @key, a note as [[name.
    function mention(): string { return JSON.stringify(page.mention ? page.mention.items.map(function (p) { return p.paper ? "@" + p.paper.key : p.note ? "[[" + p.name : (p.make ? "+" : "") + p.tag }) : null) }
    function mentionFocus(): int { return page.mentionFocus }
    function mentionWhy(): string { return JSON.stringify(page.mention ? page.mention.items.map(function (p) { return p.why || "" }) : null) }
    // Making a project: the note's "name?", and the sidebar's field.
    function askingName(): string { return JSON.stringify(page.newProject) }
    function projectName(s: string): void { page.projectNameInput.text = s; page.submitProjectName() }
    function closeProjectName(): void { page.closeProjectName() }
    function sidebarProject(s: string): void { page.openSidebarProject(); page.submitSidebarProject(s) }
    function addingProject(): bool { return page.addingProject }
    function closeSidebarProject(): void { page.closeSidebarProject() }
    function sidebarProjectText(): string { return page.sidebarItem.projectFieldRef.text }
    // How a line is drawn: whether its emphasis is drawn rather than shown,
    // and the plain text the field holds under it — which must be the line.
    function drawn(line: int): string {
      var it = page.editorItem.rowItem(line)
      return it ? JSON.stringify({ rich: it.rich, plain: it.plain(), len: it.field.length }) : "null"
    }
    function shown(line: int): string { var it = page.editorItem.rowItem(line); return it ? it.field.shown : "" }
    // The band above a day's note: the tasks the day is for, from any note.
    function refreshDated(): void { page.refreshDated() }
    function dayTasks(): string { return JSON.stringify({ open: page.dayTasksOpen, done: page.dayTasksDone, titles: page.dayTasks.map(function (t) { return t.title }), at: page.dayTaskAt }) }
    // Typing straight into a drawn line's field, as keys do: what it holds
    // is read back through `plain()`. Only for text with no html in it.
    // A key as the note's line takes it (NoteEditor.key), before the field.
    function noteKey(key: int, mods: int): bool {
      var e = page.editorItem
      var it = e.rowItem(e.focusedRow) || e.rowItem(page.lineIndexAt(e.cursorPosition))
      var ev = { key: key, text: "", modifiers: mods, accepted: false }
      e.key(ev, it)
      return ev.accepted
    }
    function typeField(s: string): void {
      var e = page.editorItem
      var it = e.rowItem(e.focusedRow) || e.rowItem(page.lineIndexAt(e.cursorPosition))
      fakeShell.keyIn(it, s)
    }

    function focusedRow(): string { var e = page.editorItem; return e.focusedRow + "/" + e.rows.length + " item=" + (!!e.rowItem(e.focusedRow)) }
    // Whether the note has the keys (a line's field has them), and where
    // its cursor is: the checkpoint a pane closing gives back.
    function noteFocus(): string {
      var e = page.editorItem, it = e.rowItem(e.focusedRow)
      return JSON.stringify({ row: e.focusedRow, at: e.cursorPosition, active: !!it && it.field.activeFocus })
    }
    function mentionPick(i: int, shift: bool): void { page.mentionFocus = i; page.acceptMention(shift) }
    // Citing (`[@`): the papers listed, and what the cursor's citation names.
    function cites(): string {
      var m = page.mention
      return JSON.stringify(m && m.cite ? { keys: m.items.map(function (x) { return x.paper.key }), mine: m.items.map(function (x) { return x.mine }),
                                            focus: page.mentionFocus, query: m.query, loaded: page.cites !== null } : null)
    }
    function citeHere(): string { var c = page.citeHere; return JSON.stringify(c ? { key: c.key, label: c.paper ? c.paper.label : "" } : null) }
    function loadCites(force: string): void { page.loadCites(force === "true") }
    function citeKnown(k: string): bool { return page.citeKnown(k) }
    // Peek, beside and back (2026-12-06, 1A + 2A + 3A).
    function peek(): string { var t = page.peek; return JSON.stringify(t ? { kind: t.kind, name: t.name, rel: t.rel || "", line: t.line, marks: (page.peekMarks || []).map(function (m) { return m.page + " · " + m.text }), text: page.peekText } : null) }
    function clickLink(pos: int, ctrl: bool): bool {
      var e = page.editorItem
      e.setCursor(pos, true)
      var l = e.linkAtCursor()
      if (!l) return false
      e.linkActivated(page.lineIndexAt(pos), l, { pos: pos, ctrl: ctrl })
      return true
    }
    function beside(): string {
      var b = page.beside
      return JSON.stringify(b ? { kind: b.kind, rel: b.rel, heading: b.heading || "", on: page.besideOn, place: page.besidePlace, keys: page.besideKeys,
                                  shown: !!page.besideSheetRef && page.besideSheetRef.visible, text: page.besideText.length } : null)
    }
    function movePane(d: int): void { page.movePane(d) }
    function closeBeside(): void { page.closeBeside() }
    function showBeside(rel: string): void { page.showBeside(rel, true) }
    function freshIndex(): void { page.vaultIndex = null; page.needIndex() }
    function openInTab(rel: string): bool { return page.openInTab(rel) }
    // Opening what has a tab (Page.toTab): here, by a link, over a PDF, from the calendar.
    function openRelHere(rel: string, heading: string): void { page.openRelHere(rel, heading) }
    function followTo(target: string, heading: string): void { page.followLink({ kind: "wiki", url: "", target: target, heading: heading }, "") }
    function openPdfHere(rel: string): void { page.openPdf(rel) }
    function calendarOpen(y: int, m: int, d: int): void { page.openCalendarDay(new Date(y, m - 1, d)) }
    // What the note's place waits to land on, and Back's last step.
    function pendings(): string {
      var last = page.backStack[page.backStack.length - 1]
      return JSON.stringify({ link: page.pendingLink, line: page.pendingLine, words: page.pendingWords,
                              pageAfter: page.pdfPane ? page.pdfPane.pageAfter : null, back: page.backStack.length,
                              backPdf: last ? last.pdf || "" : "", besidePage: page.besideSheetRef ? page.besideSheetRef.currentPage() : 0 })
    }
    function closeTab(rel: string): void { page.closeBeside(rel) }
    function paneStrip(): int { return page.paneStrip }
    function besides(): string { return JSON.stringify({ list: page.besides.map(function (b) { return b.rel }), pages: page.besides.map(function (b) { return b.page }), shown: page.beside ? page.beside.rel : "",
                                                         bar: page.tabsBar, tabs: page.tabsList.map(function (t) { return t.id }), lit: page.tabsList.filter(function (t) { return page.tabShown(t) }).map(function (t) { return t.id }),
                                                         here: page.here, span: page.tabsSpan }) }
    function typeDay(text: string): void { page.dayPane.dayFieldRef.text = text }
    function chatRoom(): string { return JSON.stringify({ room: page.noteRoom, held: page.paneHeld, label: page.roomLabel, draft: page.dayPane ? page.dayPane.dayFieldRef.text : null }) }
    function tabs(): string { return JSON.stringify({ on: page.tabsOn, front: page.tabsFront, pane: page.tabsPane, h: page.tabsH, here: page.here,
                                                      place: page.besidePlace, note: page.notePlace, besideShown: page.besideSheetRef.visible, chatX: page.paneItem("right") ? page.paneItem("right").x : -1 }) }
    // What the middle's layout is made of: the window, the sheets' widths, the chat's.
    function middleLayout(): string { return JSON.stringify({ width: page.contentItem.width, sheetFor: page.sheetFor, pdfFor: page.pdfFor, chat: page.marginWidth, alone: page.paneAlone,
                                                        side: page.sideSpace, edge: page.edge, tabs: page.tabsOn, place: page.besidePlace, note: page.notePlace, right: page.rightView }) }
    function focusCenter(): void { page.focusCenter() }
    function besideKey(key: int, mods: int): bool { return page.besideSheetRef.key({ key: key, text: "", modifiers: mods }) }
    function pushBack(): void { page.backStack = page.backStack.concat([page.placeNow()]) }
    // The header's left group and the seal, where they are drawn (x, width; shown).
    function headerBoxes(): string {
      var out = {}
      ;["backChip", "dateText", "backToday", "seal"].forEach(function (n) {
        var it = named(page.contentItem, n)
        if (it && it.opacity > 0) { var q = it.mapToItem(null, 0, 0); out[n] = { x: Math.round(q.x), w: Math.round(it.width) } }
      })
      return JSON.stringify(out)
    }
    function backChip(): string { return JSON.stringify({ shown: page.backStack.length > 0, label: page.backLabel }) }
    function notePlace(): string { return JSON.stringify(page.notePlace) }
    function pdfOpen(): string { return page.pdfRel }
    // A document the agent proposes to file, looked at first (2026-12-10).
    function pdfStatus(): string { return page.pdfItem ? page.pdfItem.statusLine : "" }
    function pdfAsking(): bool { return !!page.pdfItem && page.pdfItem.asking }
    function recentRels(): string { return JSON.stringify(page.recentRels) }
    function dashFocusAt(): int { return page.taskFocus }
    function dashPlace(): string { return page.placeOf(page.taskRows[page.taskFocus]) }
    function rowBox(line: int): string { var e = page.editorItem, it = e.rowItem(line)
      return JSON.stringify(it ? { h: it.height, field: it.field.height, line: e.lineHeight, caret: it.field.cursorRectangle.height, y: it.y } : null) }
    // Where in the window a position of the note is drawn (its middle, half a line down).
    function windowAt(pos: int): string { var e = page.editorItem, i = page.lineIndexAt(pos), it = e.rowItem(i), r = e.rows[i]
      if (!it) return "null"
      var c = it.field.positionToRectangle(pos - r.start - r.prefixLen), q = it.field.mapToItem(null, c.x, c.y + c.height / 2)
      return JSON.stringify({ x: q.x, y: q.y }) }
    function linkHover(): string { var h = page.editorItem.hoverLink; return JSON.stringify(h ? { kind: h.link.kind, at: h.link.at } : null) }
    function citeGaps(line: int): string { var it = page.editorItem.rowItem(line); return JSON.stringify(it ? it.citeGaps() : null) }
    function citeViews(line: int): string { var it = page.editorItem.rowItem(line); return JSON.stringify(it ? it.citeViews.map(function (v) { return v.html }) : null) }
    function hint(): string { return page.hint }
    function sayError(e: string): string { return page.sayPlanError(e) }
    // The shell's Reduce Motion (Omarchy's: Hyprland's animations off, as on the test's own desktop).
    function reduceMotion(): bool { return Commons.Style.reduceMotion === true }
    function clearHint(): void { page.hint = "" }
    // Hover hints (docs/hints.md): the hand on the mouse, and a click's key named.
    function handOn(): bool { return page.handOn }
    function hand(): void { page.handOn = true }
    function mouseDid(id: string): void { page.nameKey(id) }
    // Nothing taught yet: the keys the suite pressed so far forgotten.
    function untaught(): void { Sc.takeUses(); page.taught = {} }
    // Hold Ctrl (docs/hints.md, F): shown, and what it shows.
    function ctrlShown(): bool { return page.ctrlShown }
    function ctrlHold(on: bool): void { if (on) page.ctrlShow(); else page.ctrlLetGo() }
    function ctrlKey(id: string): string { return page.ctrlKey(id) }
    function ctrlStrip(): string { return JSON.stringify(page.ctrlStripItems) }
    // The first run's sheet up: the header's doors and the update line wait.
    function inSetup(): bool { return page.inSetup }
    // A hint drawn on demand, for a look at it (tools, not the suite).
    function tipDemo(text: string, x: real, y: real): void {
      var c = Qt.createComponent(Qt.resolvedUrl("page/Tip.qml"))
      var t = c.createObject(page.contentItem, { host: page, text: text, x: x, y: y, delay: 0 })
      page.handOn = true
      t.shown = true
    }
    function yes(): void { page.acceptAsk() }
    function no(): void { page.declineAsk() }
    // A key as the note's own filter sees it (Qt.Key_*, Qt modifiers).
    function keyPage(key: int, mods: int): bool { return page.pageKey({ key: key, text: "", modifiers: mods }) }
    // A key as the cursor's line takes it, in its own field.
    function lineKey(key: int, mods: int): bool {
      var e = page.editorItem, it = e.rowItem(e.focusedRow) || e.rowItem(page.lineIndexAt(e.cursorPosition))
      var ev = { key: key, text: "", modifiers: mods, accepted: false }
      e.key(ev, it)
      return ev.accepted
    }
    function ctrlD(): void { page.deadlineKey() }
    function closeWhen(): void { page.closeWhen() }
    // Where a row sits, and the room a line has opened under it.
    function rowY(i: int): real { var it = page.editorItem.rowItem(i); return it ? it.y : -1 }
    function room(): string { var e = page.editorItem; return JSON.stringify({ row: e.roomRow, top: e.roomTop, height: e.roomHeight }) }
    function status(): string { return page.status }
    function when(s: string): void { page.whenInput.text = s; page.submitWhen() }
    function whenText(): string { return page.whenFor ? page.whenInput.text : "" }
    // Panels
    function sidebar(): void { page.toggleSidebar() }
    function seal(): void { page.sealClicked() }
    // Where the seal is drawn over the note and on the dashboard, in the
    // window: its middle, so the two can be compared.
    function sealAt(): string {
      var at = function (it) { var c = it.mapToItem(page.contentItem, it.width / 2, it.height / 2); return { x: Math.round(c.x * 2) / 2, y: Math.round(c.y * 2) / 2, w: it.width } }
      return JSON.stringify({ note: at(page.sealItem), dash: page.dashItem ? at(page.dashItem.sealRef) : null })
    }
    // The agent's door at the top line's right end (PaneIcon), as a click does.
    function agentDoor(): void { page.used("agent-door"); page.toggleRight() }
    function toggleRail(): void { page.toggleRail(true) }
    function dateClick(): void { page.dateClicked() }
    function searchKey(key: int, mods: int): bool { return page.searchFoldersKey({ key: key, text: "", modifiers: mods }) }
    function searchFolders(): string { return JSON.stringify(page.searchData ? page.searchData.folders.map(function (f) { return f.folder + "=" + (f.on ? "on" : "off") }) : []) }
    function searchFocus(i: int): void { page.searchFocus = i }
    function loadHorizon(): void { page.loadHorizon() }
    // The sidebar's spaces and the Files space (docs/files.md).
    function files(): string {
      var f = page.sidebarItem.filesPaneRef, s = page.noteService
      return JSON.stringify({ space: page.sidebarSpace, open: page.sidebarOpen, here: page.here, pick: f.pick,
        rows: f.shown.map(function (r) { return (r.dir ? (r.open ? "v " : "> ") : "") + r.name + (r.where ? " @" + r.where : "") }),
        filePath: s.filePath, readOnly: s.readOnly, dayNote: page.dayNote, agentOn: page.agentOn, label: page.noteLabel })
    }
    function filesFocus(i: int): void { page.sidebarItem.filesPaneRef.pick = i }
    function filesKey(key: int, mods: int): bool { return page.sidebarItem.keyPressed({ key: key, text: "", modifiers: mods }) }
    function filesFilter(text: string): void { page.sidebarItem.filesPaneRef.filterFieldRef.text = text }
    function openFile(rel: string, readOnly: bool): void { page.openFile(rel, readOnly) }
    // A note's own conversation (docs/files.md).
    function noteTalk(): string {
      return JSON.stringify({ room: page.noteRoom, shown: page.dayShown, askable: page.noteAskable, turns: page.noteTalkTurns,
        here: page.here, path: page.noteTalkPath })
    }
    // "chat about this note" (2026-12-01: the note as a chip in the one chat;
    // beside a PDF, its paper's chat).
    function askNote(): void { if (page.pdfShown) page.openRoom("", true); else page.chatAboutNote() }
    // How private looks (B · Paper).
    function privateLook(): string { return JSON.stringify({ sunk: page.sheetSunk, blocks: page.privatePaint.length }) }
    // A PDF in the middle (step 5).
    function pdf(): string {
      var p = page.pdfItem
      if (!p) return JSON.stringify({ shown: page.pdfShown, label: page.noteLabel, ready: false, pages: 0, finding: false,
        found: 0, here: page.here, at: null, settled: false, resumed: false, zoom: 0, scale: 0, x: 0, centredX: 0,
        cw: 0, pageW: 0, whole: false, width: 0, span: null, dark: false, darkDrawn: false })
      var v = p.view, f = v ? v.flick : null
      return JSON.stringify({ shown: page.pdfShown, label: page.noteLabel, ready: p.ready, pages: p.pages, finding: p.finding,
        found: p.findTotal, here: page.here,
        at: p.here(), settled: p.settled, resumed: p.resumed, zoom: p.zoom,
        scale: v ? v.renderScale : 0, x: f ? f.contentX : 0,
        centredX: f ? (f.contentWidth - f.width) / 2 : 0,
        cw: f ? f.contentWidth : 0, pageW: v && p.ready ? v.document.maxPageWidth * v.renderScale : 0, whole: p.wholePage, width: p.width,
        span: p.read && p.read.span ? p.read.span : null, dark: p.dark,
        darkDrawn: v ? v.drawn().some(function (sh) { return sh.image.layer.enabled }) : false })
    }
    function pdfKey(key: int, mods: int): bool {
      var ev = { key: key, text: "", modifiers: mods }
      return page.pdfItem ? page.pdfItem.key(ev) : page.chatSelectionKey(ev, false)
    }
    // The agent's pane sized by hand (2026-11-22): its split, width, the
    // middle's least, one at a time; and the three ways, as the keys and the
    // edge do them.
    function paneSize(): string {
      return JSON.stringify({ split: page.paneSplit, width: page.marginWidth, kind: page.paneKind, alone: page.paneAlone,
        tucked: page.paneTucked, floor: page.paneOpts.floor, room: page.paneOpts.room, ceiling: page.paneOpts.ceiling,
        sizable: page.paneSizable, right: page.rightView, pdfWidth: page.pdfItem ? page.pdfItem.width : 0, screen: page.paneScreen })
    }
    function paneFlip(): void { page.flipPane() }
    // The split's word pointed at (2026-12-02): the preview of the other
    // split's edge, and where the pane's edge is now.
    function splitPeek(on: string): void { page.splitPeek = on === "true" }
    function splitPreview(): string {
      var pre = page.splitPreviewItem, pane = page.paneItem("right")
      return JSON.stringify({ on: !!pre && pre.on, at: pre ? Math.round(pre.atX) : -1, now: pane ? Math.round(pane.x) : -1,
        other: page.paneOther, otherWidth: page.paneOtherWidth })
    }
    function paneNudge(by: int): void { page.nudgePane(by) }
    function paneDrag(x: int): void { page.dragPane(x); page.endPaneDrag() }
    function paneUnfold(): void { page.dayPaneItem.earlierOpen = true }
    function paneFolded(): string { return JSON.stringify({ folded: page.dayPaneItem.folded, earlier: page.dayPaneItem.earlier, ask: page.dayPaneItem.askAt }) }
    function paneAsk(d: int): void { page.dayPaneItem.jumpQuestion(d) }
    function tasksTrace(): string { return JSON.stringify(page.tasksTrace) }
    // Something copied, as the person copies a DOI in their browser.
    function clip(t: string): void { page.copyPlain(t, "") }
    // Adding a paper (Alt+N, 2026-12-09): the card, what its field holds,
    // what it found, and its steps; typed into and pressed on as a person would.
    function addState(): string {
      var c = page.addCard
      return JSON.stringify({ open: page.addOpen, shown: !!c && c.visible, phase: page.addPhase, text: page.addText,
        state: page.addLook ? page.addLook.state : "", title: page.addLook && page.addLook.found ? page.addLook.found.title : "",
        collection: page.addLook ? page.addLook.collection : "", enter: c ? c.enterSaid : "", say: page.addSay,
        steps: c ? c.steps.map(function (s) { return s.mark + " " + s.words }) : [], focus: !!c && c.fieldRef.activeFocus,
        offered: page.projectRows.some(function (r) { return r.key === "page:add" }),
        row: page.projectRowKey, rows: page.projectRows.filter(function (r) { return r.added }).map(function (r) { return r.title }) })
    }
    function addType(t: string): void { var c = page.addCard; c.fieldRef.text = t; page.addPaperTyped(t) }
    function addEnter(): void { page.addPaperKey({ key: Qt.Key_Return, text: "", modifiers: 0 }) }
    function addEsc(): void { page.addPaperKey({ key: Qt.Key_Escape, text: "", modifiers: 0 }) }
    // A PDF Zotero keeps (2026-12-08): what Zotero's own reader marked on
    // it, how many of those are drawn on its first page, and its room.
    function zoteroPdf(): string {
      var p = page.pdfItem
      var drawn = 0
      for (var i = 0; i < 1; i++) {
        var sh = p && p.view ? p.view.sheet(i) : null
        var kids = sh && sh.marks ? sh.marks.children : []
        for (var k = 0; k < kids.length; k++)
          if (kids[k].modelData !== undefined && kids[k].modelData.color !== undefined && kids[k].width > 4) drawn++
      }
      return JSON.stringify({ annotations: p && p.read.zotero ? (p.read.zotero.annotations || []).length : -1, drawn: drawn,
        talk: page.roomTalk, askable: !!p && page.paper.paneAskable(p), shown: page.paper.shown })
    }
    // Marks (plan.md, item 15): what longhand-read said, the marks drawn on
    // the first page (those with a size: a mark once came out with none),
    // what is selected.
    function pdfMarks(): string {
      var p = page.pdfItem
      if (!p) return JSON.stringify({ read: ({}), picked: "", lastMade: "", error: "", noting: false, dressed: 0, drawn: 0, selected: "", markable: false, dragPans: null })
      var drawn = 0, sh = p.view ? p.view.sheet(0) : null
      // The pieces painted on the first page (PdfMarks.paint), each with a
      // size and a colour.
      var boxes = sh && sh.marks ? sh.marks.children : []
      for (var b = 0; b < boxes.length; b++)
        if (boxes[b].modelData !== undefined && boxes[b].modelData.kind !== undefined && boxes[b].color !== undefined
            && boxes[b].color.a > 0.2 && boxes[b].width > 4 && boxes[b].height > 4) drawn++
      var sel = p.selected()
      return JSON.stringify({ read: p.read, picked: p.picked, lastMade: p.lastMade, error: p.readError, noting: p.noting,
        dressed: p.view ? p.view.drawn().length : 0, drawn: drawn, selected: sel ? sel.text : "", markable: p.markable,
        // Panned by a drag only if it is interactive and takes the left button
        // (it scrolls by the wheel itself since 2026-11-25, its buttons none).
        dragPans: p.view ? p.view.flick.interactive && (p.view.flick.acceptedButtons & Qt.LeftButton) !== 0 : null })
    }
    // A mouse wheel turned on the PDF: how far down it is after.
    function pdfWheel(dy: int): real {
      var p = page.pdfItem
      p.wheel({ pixelDelta: Qt.point(0, 0), angleDelta: Qt.point(0, dy), modifiers: 0, accepted: true })
      return p.view.flick.contentY
    }
    // Ctrl and the wheel on the PDF; a pinch, step by step as the fingers
    // move, about the view's middle; a fit, as a resize or the chat makes.
    function pdfCtrlWheel(dy: int): void {
      page.pdfItem.wheel({ pixelDelta: Qt.point(0, 0), angleDelta: Qt.point(0, dy), modifiers: Qt.ControlModifier, accepted: true })
    }
    function pdfPinch(ratio: real): void { pdfPinchAt(ratio, page.pdfItem.view.width / 2, page.pdfItem.view.height / 2) }
    // What is under (x, y) of the view: the page and the point on it, in
    // its points.
    function pdfUnder(x: real, y: real): string {
      var v = page.pdfItem.view, f = v.flick, s = v.renderScale
      var at = v.placeAt(f.contentY + y)
      return JSON.stringify({ page: at.page, x: (f.contentX + x - v.pageX(at.page)) / s, y: (f.contentY + y - v.tops[at.page]) / s })
    }
    // A pinch with the fingers at (x, y): what was under them before, while
    // they moved (each step) and once lifted.
    function pdfPinchAt(ratio: real, x: real, y: real): string {
      var v = page.pdfItem.view, steps = 8, seen = [JSON.parse(pdfUnder(x, y))]
      for (var i = 0; i < steps; i++) { v.pinchBy(Math.pow(ratio, 1 / steps), x, y); seen.push(JSON.parse(pdfUnder(x, y))) }
      v.pinchEnd()
      return JSON.stringify(seen)
    }
    // Where pages are laid, against their heights added up at the scale
    // shown (pixels): the largest difference over every page.
    function pdfTops(): string {
      var p = page.pdfItem, v = p.view, s = v.renderScale, y = 0, worst = 0
      for (var i = 0; i < p.pages; i++) {
        worst = Math.max(worst, Math.abs(v.laidTop(i) - y))
        y += v.document.pagePointSize(i).height * s + v.gap
      }
      return JSON.stringify({ worst: worst, pages: p.pages, scale: s, height: v.flick.contentHeight, want: y - v.gap })
    }
    function pdfFit(): void { page.pdfItem.fit() }
    // A jump to a place, as a quote or a mark makes: page (from 0), points
    // down it. And how far down page `i` the view's top is, in points, by
    // where the view has laid that page (-9999 when it has not).
    function pdfJump(pageIndex: int, y: real): void { page.pdfItem.jumpTo(pageIndex, y) }
    function pdfLaidAt(pageIndex: int): real {
      var v = page.pdfItem.view, top = v ? v.laidTop(pageIndex) : null
      return top !== null ? (v.flick.contentY - top) / v.renderScale : -9999
    }
    // Select on a page (from 0) from one point to another, in points: both
    // on the words, as a drag starts (pdfium finds no text elsewhere).
    function pdfSelect(pageIndex: int, x0: real, y0: real, x1: real, y1: real): bool {
      var p = page.pdfItem, s = p.view.renderScale, h = p.view.sheet(pageIndex)
      if (!h) return false
      // Qt's selection takes new points only while not held (a drag).
      h.selection.hold = false
      h.selection.from = Qt.point(x0 * s, y0 * s)
      h.selection.to = Qt.point(x1 * s, y1 * s)
      h.selection.hold = true
      return true
    }
    function pdfPick(id: string): void { page.pdfItem.pick(id) }
    // The links inside the PDF on a page drawn (from 0): each one's place
    // in points and where it goes; and one clicked through the window.
    function pdfLinksOn(pageIndex: int): string {
      var v = page.pdfItem.view, sh = v.sheet(pageIndex), out = []
      function walk(it) {
        for (var i = 0; i < it.children.length; i++) {
          var c = it.children[i]
          if (c.link !== undefined && c.rectangle !== undefined)
            out.push({ x: c.rectangle.x, y: c.rectangle.y, w: c.rectangle.width, h: c.rectangle.height, page: c.page })
          else walk(c)
        }
      }
      if (sh) walk(sh)
      return JSON.stringify(out)
    }
    // Whether the keys are with the PDF (its own key handler), as a hand's
    // next key would find them.
    function pdfHasKeys(): bool { return !!(page.pdfItem && page.pdfItem.keysRef.activeFocus) }
    function pdfClickLink(pageIndex: int, i: int): bool {
      var v = page.pdfItem.view, sh = v.sheet(pageIndex), l = JSON.parse(pdfLinksOn(pageIndex))[i], s = v.renderScale
      if (!sh || !l) return false
      pointer.mouseClick(sh, (l.x + l.w / 2) * s, (l.y + l.h / 2) * s, Qt.LeftButton)
      return true
    }
    // The open project's papers (plan.md item 5's first part).
    function projectPapers(): string { return JSON.stringify({ open: page.projectOpen, papers: page.projectPapers.map(function (x) { return x.title }), focus: page.projectPaperFocus, doc: page.docFocus }) }
    // The project asked for on a paper's first mark.
    function pdfAsk(): string { var p = page.pdfItem; return JSON.stringify({ asking: p.askingTag, choices: p.tagChoices.map(function (c) { return c.tag }), said: p.tagSaid, tags: p.read.tags || [] }) }
    function pdfChooseProject(tag: string): void { page.pdfItem.chooseProject(tag) }
    // A scan read (plan.md item 15, step 5).
    function pdfScan(): string { var p = page.pdfItem; return JSON.stringify({ scanned: !!p.read.scanned, ocr: p.read.ocr || "", text: p.read.text, ocrable: p.ocrable, progress: p.ocrProgress, error: p.readError, url: p.url() }) }
    // What was read on the calendar's day (plan.md item 15, step 3).
    function readToday(): string {
      return JSON.stringify({ rows: page.readToday.rows.map(function (r) { return r.title + " · " + page.readToday.summary(r) }),
        focus: page.readToday.at, due: page.dueFocus, proj: page.projFocus, day: Qt.formatDate(page.calFocus, "yyyy-MM-dd") })
    }
    // A paper's room (plan.md item 15, step 2): what the agent's pane shows.
    function paper(): string {
      var p = page.paper.item, d = page.dayPaneItem
      return JSON.stringify({ room: page.paper.room, shown: page.dayShown, list: page.paper.listing, filter: page.paper.filter,
        focus: page.paper.at, rows: page.paper.rows.map(function (m) { return m.id }), marks: page.paper.marks,
        waiting: page.paper.waiting.map(function (m) { return m.id }), answered: Object.keys(page.paper.answered),
        kept: page.paper.kept, here: page.here, picked: p ? p.picked : "", askable: page.paper.askable,
        flash: p ? p.flashBoxes.length : 0, missed: p ? p.flashMissed : false, hint: page.hint,
        pin: d ? d.pinTurn : -1, lit: d ? d.litTurn : -1 })
    }
    // The mouse resting on the link the cursor is in (its tip shown).
    function hoverHere(): bool {
      var ed = page.editorItem, l = ed.linkAtCursor()
      if (!l) return false
      page.handOn = true
      ed.hoverLink = { i: page.lineIndexAt(ed.cursorPosition), link: l }
      return true
    }
    function paperShowList(): void { page.paper.showList() }
    function paperListHasKeys(): bool { return !!(page.dayPaneItem && page.dayPaneItem.paperKeysRef.activeFocus) }
    function paperKey(key: int, mods: int): bool { return page.paper.keyPressed({ key: key, text: "", modifiers: mods }) }
    function paperLinks(text: string): string { return page.linkCitations(text) }
    function openLink(link: string): void { page.openCitation(link) }
    // Words kept as a mark as `m` / `q` keep a selection (for scenes with
    // many marks; the keys' own path is checked with a real drag).
    function pdfMarkText(pageIndex: int, text: string, kind: string): bool { return page.pdfItem.markText(pageIndex, text, null, kind) }
    // A click on a PDF's page (from 0), at a point in points, through the window.
    function pdfClick(pageIndex: int, x: real, y: real): bool {
      var p = page.pdfItem, s = p.view.renderScale, h = p.view.sheet(pageIndex)
      if (!h) return false
      pointer.mouseClick(h, x * s, y * s, Qt.LeftButton)
      return true
    }
    // A drag across a PDF's page (from 0), from one point to another in
    // points, through the window: what a hand does. QtTest sends it from
    // the session's main pointer, on a laptop its touchpad — the device a
    // drag on a PDF once selected nothing from.
    function pdfDrag(pageIndex: int, x0: real, y0: real, x1: real, y1: real): bool {
      var p = page.pdfItem, s = p.view.renderScale, paper = p.view.sheet(pageIndex)
      if (!paper) return false
      pointer.mousePress(paper, x0 * s, y0 * s, Qt.LeftButton)
      for (var k = 1; k <= 12; k++)
        pointer.mouseMove(paper, (x0 + (x1 - x0) * k / 12) * s, (y0 + (y1 - y0) * k / 12) * s, 5, Qt.LeftButton)
      pointer.mouseRelease(paper, x1 * s, y1 * s, Qt.LeftButton)
      return true
    }
    // Where a PDF page is and at what size, to wait until it holds still:
    // the sidebar opening slides the middle and refits the paper, and a
    // drag made meanwhile lands somewhere else (2026-11-26, Windows CI).
    function pdfGeom(pageIndex: int): string {
      var p = page.pdfItem, paper = p.view.sheet(pageIndex)
      if (!paper) return ""
      var at = paper.mapToItem(null, 0, 0)
      return [p.view.renderScale.toFixed(4), Math.round(at.x), Math.round(at.y), Math.round(paper.width)].join(" ")
    }
    function keysToSidebar(): void { if (!page.sidebarOpen) page.toggleSidebar(); page.sidebarSpace = "time"; page.focusSidebar() }
    // Acronyms (plan.md item 18): what the paper's are, the one hovered and
    // its tip, the back key's place, the list.
    function pdfAcronyms(): string {
      var p = page.pdfItem
      return JSON.stringify({ list: p.acro.list.map(function (x) { return x.short + "=" + (x.long || "?") }),
        spots: [p.acroOn(0), p.acroOn(1), p.acroOn(2)], hover: p.hoverAcro ? p.hoverAcro.a : "", tip: p.tipOn,
        mark: p.hoverMark, says: p.tipSays,
        back: p.jumpBack !== null, flash: p.flashBoxes.length, listing: p.acroListing,
        choices: p.acroChoices.map(function (x) { return x.short }), page: p.current })
    }
    // The pointer resting on a page at (x, y) in its points, no button down.
    function pdfHover(pageIndex: int, x: real, y: real): bool {
      var p = page.pdfItem, s = p.view.renderScale, h = p.view.sheet(pageIndex)
      if (!h) return false
      pointer.mouseMove(h, x * s, y * s)
      return true
    }
    // The pointer following the selection, or not: it moves the pointer off
    // a word hovered on purpose.
    function setPointer(mode: string): void { page.setPointer(mode) }
    // Its citation key in the foot (2026-12-09, agent/pdfkeys.py).
    function pdfCite(): string {
      var p = page.pdfItem
      if (!p) return "null"
      return JSON.stringify({ word: p.keyWord, key: p.keyOf, looking: p.keyLooking, asking: p.keyAsking,
                              focus: p.keyFieldRef.activeFocus, tip: p.keyTip })
    }
    function pdfCiteClick(right: bool): void { page.pdfItem.keyClicked(right) }
    // Its reading in Zotero, said in the foot (2026-12-09, agent/zoteronotes.py).
    function pdfSent(): string {
      var p = page.pdfItem
      if (!p) return "null"
      return JSON.stringify({ word: p.sentWord, tip: p.sentTip, state: p.sentOf ? p.sentOf.state : "", sending: p.sending, on: page.zoteroWriteOn })
    }
    function pdfSentClick(right: bool): void { page.pdfItem.sentClicked(right) }
    function pdfCiteGive(text: string): void { page.pdfItem.keyFieldRef.text = text; page.pdfItem.keyGive() }
    function pdfAcroType(text: string): void { page.pdfItem.acroFieldRef.text = text }
    function pdfAcroEnter(): void { page.pdfItem.acroPick() }
    function pdfWriteNote(text: string): void { page.pdfItem.noteRef.text = text; page.pdfItem.saveNote() }
    // Export as a PDF (ExportSheet.qml): the sheet as its keys see it.
    function exportState(): string {
      return JSON.stringify({ open: page.exportOpen, busy: page.exportBusy, error: page.exportError, title: page.exportTitle,
        look: page.exportLook, to: page.exportTo, head: page.exportKind.head, words: page.exportWords, focus: page.exportFocus, here: page.here,
        from: page.exportData ? page.exportData.from || null : null,
        listing: page.exportListing, writing: page.exportWriting, missing: page.exportMissing, canWrite: page.exportCanWrite,
        target: page.exportTarget, replaces: page.exportReplaces, author: page.exportData ? page.exportData.author : "",
        note: page.noteLabel, gen: page.exportGen,
        rows: page.exportRows.map(function (r) { return { text: r.text.split("\n")[0], show: r.show, in: page.exportPicked(r), why: r.why, lost: r.lost || [] } }) })
    }
    function exportAuthor(s: string): void { page.setExportAuthor(s) }
    // Getting PDFs from Zotero (2026-12-08): each paper's state, and what its row says.
    function zoteroGets(): string { return JSON.stringify(page.zoteroGets) }
    function rowSaid(item: string): string { var q = page.zoteroPaperOf(item); return q ? page.zoteroRowSaid(q) : "" }
    // Settings → Notes → Zotero: what its row says (2026-12-06).
    function zoteroSaid(): string { return page.sayZotero() }
    function exportPath(): string { return page.pathHere() }
    function exportKey(key: int, mods: int): bool { return page.exportKey({ key: key, text: "", modifiers: mods }) }
    function exportTitle(s: string): void { page.exportTitle = s }
    function pdfFind(text: string): void { page.pdfItem.findRef.text = text }
    // Ctrl+F (2026-11-17): what it found, the one shown, what the bar says,
    // which page is across the view's middle, where the back key goes.
    function pdfFound(): string {
      var p = page.pdfItem
      return JSON.stringify({ finding: p.finding, text: p.findRef.text, for: p.findFor, total: p.findTotal, at: p.findAt,
        hits: p.findHits.map(function (h) { return h.page + ":" + h.match }), cased: p.findCased,
        count: p.findBarRef.count, says: p.findBarRef.says, said: p.findSaid, busy: p.findBusy,
        page: p.current, back: p.jumpBack, here: p.here(), focus: p.findRef.activeFocus })
    }
    function pdfFindKey(key: int, mods: int): bool {
      var ev = { key: key, text: "", modifiers: mods, accepted: false }
      // The field's own keys, as it hears them.
      return page.pdfItem.findKey(ev)
    }
    // The read view (docs/files.md): what each line is drawn as.
    function rowKinds(): string { return JSON.stringify(page.editorItem.rows.map(function (r) { return r.kind })) }
    function imageShown(i: int): string {
      var it = page.editorItem.rowItem(i)
      return JSON.stringify(it ? { src: it.imgSource, natural: it.natural, width: it.imgWidth, reveal: it.reveal } : null)
    }
    function horizon(): string { return JSON.stringify({ data: page.horizonData, before: page.beforeHorizon, agentOn: page.agentOn }) }
    function linkCitations(text: string): string { return page.linkCitations(text) }
    function openCitation(link: string): void { page.openCitation(link) }
    function dive(): void { page.diveIn(true) }
    // The one chat (2026-12-01): Ctrl+Enter's block as a chip, a note's,
    // the sittings, the horizon's switch.
    function askBlock(): void { page.sendCurrent() }
    function openReply(): void { page.openBlockReply() }
    function sittings(): string { return JSON.stringify({ starts: page.sittingStarts, pending: page.sittingPending, newest: page.sittingNewest }) }
    function setSittingClock(ms: real): void { page.sittingClock = ms }
    function horizonAttach(): bool { return page.horizonAttach }
    function setHorizonAttach(on: bool): void { page.setHorizonAttach(on) }
    function noteAskable(): bool { return page.noteAskable }
    function back(): void { page.backToNote() }
    function dayShown(): bool { return page.dayShown }
    // Whether the agent still runs for a pane ("day", "margin", "talk"):
    // its answer is drawn once written, a moment before its process ends.
    function agentBusy(where: string): bool { return page.agentBusy(where) }
    // The runner's process, still up or not (a run answered may still be ending).
    function runnerRunning(): bool { return page.running }
    // The planner's process, still up or not.
    function planRunning(): bool { return page.planning }
    // Today's note still being written (a save on its way, or changes not yet sent).
    function noteSaving(): bool { return page.noteService.saving || page.noteService.pending }
    function daySend(text: string): void { page.sendDay(text) }
    function dayKey(key: int, mods: int): bool { return page.dayKey({ key: key, text: "", modifiers: mods }) }
    function dayTurns(): string { return JSON.stringify(page.dayTurns.map(function (t) { return t.role + ": " + t.text })) }
    function dayBlockText(): string { return page.dayBlockText }
    function dayChips(): string { return JSON.stringify(page.dayChips) }
    // The chips by keys and the lines that graduate (Page.chipKey, footKeys).
    function dayCursor(n: int): void { page.dayFieldItem().cursorPosition = n }
    function dayText(): string { return page.dayFieldItem().text }
    function dayFoot(): string { return page.dayPaneItem.dayFootRef.text }
    function marginFoot(): string { return page.marginItem.footRef.text }
    function chipMarked(): string { return page.chipMarked }
    function learn(id: string, n: int): void { var t = page.taught[id] || {}; t.keys = n; page.taught[id] = t; page.taughtTick++ }
    function dayRefs(): string { return JSON.stringify(page.dayRefs) }
    // The agent's pane as the middle moves (2026-11-22): open or not, the
    // middle's own chat or the day's, what it is about, where the keys are.
    function pane(): string {
      return JSON.stringify({ open: page.dayOpen, shown: page.dayShown, room: page.noteRoom, paperRoom: page.paper.room,
        about: page.noteRoom ? page.roomRel : "", fits: page.paneFits, follows: page.paneFollows, here: page.here,
        pdf: page.pdfRel, note: page.noteRel, back: page.backStack.length, words: page.dayFieldItem().text })
    }
    function answerPassage(pane: string, passage: string, at: string): void { page.addReply(pane, passage, at) }
    function replies(pane: string): string { return JSON.stringify(page.repliesOf(pane)) }
    function replying(pane: string): string { return JSON.stringify(page.replyingOf(pane)) }
    function editReply(pane: string, i: int): void { page.editReply(pane, i) }
    function marksOf(pane: string, at: string): string { return JSON.stringify(page.passageMarks(pane, at)) }
    // Selects `words` in an answer of the day's pane, as a drag would.
    // Says what it found: "selected", or how many answer texts it saw.
    function selectInAnswer(words: string): string {
      var seen = 0
      function walk(it, depth) {
        if (!it || depth > 60) return null
        if (it.persistentSelection !== undefined && it.positionToRectangle !== undefined && it.getText !== undefined) {
          seen++
          var plain = it.getText(0, it.length), i = plain.indexOf(words)
          if (i >= 0 && it.readOnly && it.parent && it.parent.answerable === true) { it.select(i, i + words.length); return it }
        }
        var kids = it.children || []
        for (var k = 0; k < kids.length; k++) { var f = walk(kids[k], depth + 1); if (f) return f }
        if (it.contentItem && kids.indexOf(it.contentItem) < 0) return walk(it.contentItem, depth + 1)
        return null
      }
      return walk(page.dayPaneItem, 0) ? "selected" : "none of " + seen
    }
    function lastAnswerParts(): string {
      var t = page.dayTurns
      for (var i = t.length - 1; i >= 0; i--) if (t[i].role === "agent") return JSON.stringify(page.answerParts("day", t[i]))
      return "null"
    }
    function hoverOn(quote: string): void { page.hoverQuote = quote === "" ? null : { pane: "day", quote: quote } }
    function lastAgentAt(): string { var t = page.dayTurns; for (var i = t.length - 1; i >= 0; i--) if (t[i].role === "agent" && t[i].at) return t[i].at; return "" }
    function partsOf(text: string): string { return JSON.stringify(page.passageParts(text)) }
    function followPassage(pane: string, quote: string): void { page.showPassage(pane, quote) }
    function litPassage(): string { return page.litPassage }
    function refreshProjects(): void { page.refreshProjects() }
    function lastUndo(): string { var h = page.tickHistory; return JSON.stringify(h.length ? h[h.length - 1] : null) }
    function leftOutSample(): string {
      return page.sayLeftOut(["do-date · no such box", "drop · deadline #999", "deadline · made up",
                              "move deadline #7 to 2030-01-02 · not an open deadline, or not a day it can move to"])
    }
    function rowClosedOf(kind: string, state: string): bool {
      return page.rowClosed(kind === "deadline" ? { kind: "deadline", deadline: { status: state } }
                                                : { kind: "task", task: { done: state === "done", cancelled: state === "cancelled" } })
    }
    function moveSaid(under: string): string {
      return Say.sayAsk({ kind: "move", deadline: 61, title: "Finish the Themenvorschlag", date: "2030-01-04" }, under === "under")
    }
    function dayOpenings(): string { return JSON.stringify([0, 1, 2, 3].map(function (i) { return page.openingBefore(i).map(function (o) { return o.text }) })) }
    function convoRows(): string { return JSON.stringify(page.convoRows.map(function (r) { return { key: r.key, head: r.day ? r.day.label : page.sayFold(r.group) } })) }
    function dayFoldKey(): string { return page.dayFoldKey }
    function historyRows(): string {
      return JSON.stringify(page.historyRows.map(function (r) {
        return r.kind === "day" ? { kind: "day", label: r.label, date: r.date }
          : r.kind === "sitting" ? { kind: "sitting", label: r.label }
          : r.kind === "fold" ? { kind: "fold", key: r.key, head: page.sayFold(r.g) }
          : { kind: "turn", role: r.t.role, text: r.t.text, at: r.t.at, chips: (r.t.refs || []).map(function (x) { return page.sayChip(x) }) }
      }))
    }
    function historyShown(): int { return page.historyShown }
    function moreHistory(): bool { return page.moreHistory() }
    function todayLabel(): string { return page.todayLabel }
    function loadConvo(): void { page.loadConvoView() }
    function dayView(): string { return JSON.stringify(page.dayFieldItem() ? dayPaneOf().viewState() : {}) }
    function dayPaneOf() { var it = page.dayFieldItem(); while (it && !it.viewState) it = it.parent; return it }
    function elsewhere(): string { return JSON.stringify({ want: page.elsewhereWant, turns: page.elsewhereTurns, chip: page.aboutChip }) }
    function dayType(text: string): void { var f = page.dayFieldItem(); f.text = text; f.cursorPosition = text.length }
    function dayFieldText(): string { return page.dayFieldItem().text }
    function dayFieldCursor(): int { return page.dayFieldItem().cursorPosition }
    function dayInsert(text: string): void { var f = page.dayFieldItem(); f.insert(f.cursorPosition, text) }
    function dayCursorAt(i: int): void { page.dayFieldItem().cursorPosition = i }
    // Backspace as the box takes it: a name first, else one letter.
    function dayBackspace(): void {
      var f = page.dayFieldItem(), c = f.cursorPosition
      if (!f._backspace({ key: Qt.Key_Backspace, modifiers: Qt.NoModifier }) && c > 0) f.remove(c - 1, c)
    }
    function dayNames(): string { return JSON.stringify(page.dayFieldItem().liveMentions.map(function (m) { var t = page.dayFieldItem().text; return t.substr(m.start, m.len) })) }
    function dayDrawn(): string { return page.dayFieldItem()._drawn }
    function dayChipDrop(i: int): void { page.dropDayChipAt(i) }
    function dayReadOnly(): bool { return page.dayFieldItem().readOnly }
    function dayMention(): string { return JSON.stringify(page.dayMention ? page.dayMention.items.map(function (m) { return m.head }) : []) }
    function dayCardFocus(): int { return page.dayCardFocus }
    function dayCardAt(i: int): void { page.dayCardFocus = i }
    function dayOpenCardKinds(): string { return JSON.stringify(page.dayOpenCards.map(function (c) { return c.kind })) }
    function noteDate(): string { return page.noteService.noteDate }
    function dayCards(): string {
      var out = []
      page.dayTurns.forEach(function (t) { (t.proposals || []).forEach(function (c) { out.push({ kind: c.kind, state: page.dayCardState(c, t.at) }) }) })
      return JSON.stringify(out)
    }
    function sidebarOpen(): bool { return page.sidebarOpen }
    function surfaces(): string { return JSON.stringify(page.surfaces()) }
    function marginOpen(on: bool): void { page.marginOpen = on }
    function calDay(y: int, m: int, d: int): void { page.calFocus = new Date(y, m - 1, d) }
    function calAt(): string { return Qt.formatDate(page.calFocus, "yyyy-MM-dd") }
    // A key as the sidebar's own handler gets it: the calendar, the day's
    // deadlines, the projects. Where it stands in them: -1 is not in it.
    function sideKey(key: int, mods: int): bool {
      var sb = page.contentItem.children.filter(function (k) { return k.sidebarKeysRef !== undefined })[0]
      return sb.keyPressed({ key: key, text: "", modifiers: mods })
    }
    function sideFocus(): string { return JSON.stringify({ due: page.dueFocus, proj: page.projFocus }) }
    function focusDueCount(): int { return page.focusDue.length }
    // Reaching a project (plan.md item 19): letters typed into the sidebar
    // as keys give them (after `#`), where the walk stands, the project
    // open, the switcher.
    function sideType(s: string): void {
      var sb = page.contentItem.children.filter(function (k) { return k.sidebarKeysRef !== undefined })[0]
      for (var i = 0; i < s.length; i++) {
        var c = s.charAt(i)
        sb.keyPressed({ key: c === "#" ? Qt.Key_NumberSign : c.toUpperCase().charCodeAt(0), text: c, modifiers: c === "#" ? Qt.ShiftModifier : 0 })
      }
    }
    function sideWalk(): string {
      return JSON.stringify({ list: page.sideList, at: page.sideAt(), typing: page.sideTyping,
                              open: page.projectOpen ? page.projectTag : "", order: page.projects.map(function (p) { return p.tag }) })
    }
    function switcher(): string {
      return JSON.stringify({ open: page.switcherOpen, here: page.here, pick: page.switcherPick,
                              matches: page.switcherMatches.map(function (p) { return p.tag }) })
    }
    function switcherType(s: string): void { page.switcherField.text = s }
    // The switcher pass (2026-11-28): its rows, what it says, its search.
    function switcherState(): string {
      return JSON.stringify({ open: page.switcherOpen, here: page.here, pick: page.switcherPick, text: page.switcherText,
                              from: page.switcherFrom, status: page.switcherStatus, finding: page.switcherFinding,
                              hitsFor: page.switcherHitsFor, error: page.switcherFindError, total: page.switcherFindTotal,
                              rows: page.switcherMatches.map(function (m) {
                                return { kind: m.kind || "project", id: m.id || "", tag: m.tag || "", path: m.path || "",
                                         date: m.date || "", line: m.line || 0, title: m.title || "" } }) })
    }
    function switcherPickAt(i: int): void { page.switcherPick = i }
    function selection(): string {
      var e = page.editorItem, s = e.selected()
      return s ? e.text.slice(s.a, s.b) : ""
    }
    function switcherKey(key: int, mods: int): bool { return page.switcherKey({ key: key, text: "", modifiers: mods }) }
    function goFirstDue(): void { page.goToDeadline(page.focusDue[0]) }
    // The day's deadline list as the keyboard drives it: focus a row, a key.
    function dueKey(i: int, key: int, mods: int): bool { page.dueFocus = i; return page.dueKey({ key: key, text: "", modifiers: mods }) }
    function tasks(): void { page.toggleTasks() }
    function dayFocusMention(i: int): void { page.dayMentionFocus = i }
    // The ids of the boxes with these words, as the page last read the list.
    function taskTids(words: string): string { return JSON.stringify(page.tasks.filter(function (t) { return Say.taskTitle(t) === words }).map(function (t) { return t.tid || "" })) }
    function openTaskNames(): string { return JSON.stringify(page.tasks.filter(function (t) { return t.key && !t.private && t.date }).map(function (t) { return page.taskName(t) })) }
    function rows(): string { return JSON.stringify(page.taskRows.map(function (r) { return r.kind + ":" + (r.deadline ? r.deadline.title : (r.date || "")) })) }
    function focusRow(i: int): void { page.taskFocus = i }
    function activate(): void { page.activateTask() }
    function tickRow(): void { page.tickFocused() }
    function acceptAt(i: int): void { page.acceptProposal(i) }
    // A block's cards from the one list (2026-11-15): Del on one, and how
    // each reads — open while the list has it, else as the page settled it.
    function declineAt(i: int): void { page.settleListedCard(page.currentProposals[i], "decline") }
    function marginListed(): string {
      return JSON.stringify(page.currentProposals.filter(function (c) { return !!c.ledger }).map(function (c) {
        return { kind: c.kind, live: !!page.dayCardLive({ id: c.ledger }), state: page.dayCardSettled[c.ledger] || "" }
      }))
    }
    // What omarchy-shell's own applyTheme does when a theme is set.
    function applyTheme(colorsB64: string, shellB64: string): string { Commons.Color.loadColors(Qt.atob(colorsB64)); Commons.Color.loadShell(Qt.atob(shellB64)); return "ok" }
    function palette(): string { var p = page.palette; return "keys=" + Object.keys(p.keys).length + " accent=" + p.accent + " dim=" + p.dim + " faint=" + p.faint + " h=" + p.headings.join(",") + " eh=" + page.editorItem.headingColors + " bullet=" + page.editorItem.bulletColor + " fg=" + page.foreground + " bg=" + page.background }
    function search(q: string): void { page.openSearch(); page.searchInput.text = q }
    function selectSpan(a: int, b: int): void { page.editorItem.selectSpan(a, b) }
    // Inside one line, the way a drag selects: the field's own selection.
    function selectInLine(a: int, b: int): void { page.editorItem.select(a, b) }
    function projects(): string { return JSON.stringify(page.projects.map(function (p) { return p.tag + "|" + page.sessionLabel(p.next) })) }
    // Archived projects (2026-12-06): the list as the sidebar has it, the
    // question Del asks, the fold, the keys' row, the quiet ones.
    function archiveState(): string {
      var on = page.projectAt(page.projFocus)
      return JSON.stringify({ current: page.projects.map(function (p) { return p.tag }),
                              archived: page.archivedProjects.map(function (p) { return p.tag + "|" + p.archived }),
                              open: page.archiveOpen, asking: page.archiveAsking, fold: page.foldRow, focus: page.projFocus,
                              at: on ? on.tag : "", undo: page.archiveUndoShown, cost: page.archiveAskCost,
                              quiet: page.projects.filter(function (p) { return page.quietHere(p) }).map(function (p) { return p.tag }),
                              matches: page.sideMatches.map(function (p) { return p.tag }), sidebar: page.sidebarOpen })
    }
    function sidePut(i: int): void { page.sidePut("proj", i) }
    function archiveSet(tag: string, day: string): void { page.setArchived(page.allProjects.find(function (p) { return p.tag === tag }), day) }
    // The mouse on the sidebar's archive rows (2026-12-06): a row by its
    // objectName ("proj:thesis", "fold", "away:msc1"), the pointer on its
    // right end, where its action shows; a click on its action, or on a
    // button in it by its words.
    function named(root: Item, name: string): Item {
      if (!root) return null
      if (root.objectName === name && root.visible) return root
      var kids = root.children
      for (var i = 0; i < kids.length; i++) { var f = named(kids[i], name); if (f) return f }
      return null
    }
    function buttonIn(root: Item, words: string): Item {
      if (!root || !root.visible) return null
      if (root.text === words && typeof root.clicked === "function" && root.primary !== undefined) return root
      var kids = root.children
      for (var i = 0; i < kids.length; i++) { var f = buttonIn(kids[i], words); if (f) return f }
      return null
    }
    function sideHover(name: string): bool {
      var r = named(page.contentItem, name)
      if (!r) return false
      page.handOn = true
      pointer.mouseMove(r, r.width - page.sp(12), r.height / 2)
      return true
    }
    function sideHoverOff(): void { pointer.mouseMove(page.contentItem, page.contentItem.width - 4, page.contentItem.height - 4) }
    function sideAction(name: string): bool {
      var r = named(page.contentItem, name), a = r ? named(r, "rowAction") : null
      if (!a) return false
      pointer.mouseClick(a, a.width / 2, a.height / 2, Qt.LeftButton)
      return true
    }
    function sideButton(name: string, words: string): bool {
      var r = name === "" ? page.contentItem : named(page.contentItem, name), b = r ? buttonIn(r, words) : null
      if (!b) return false
      pointer.mouseClick(b, b.width / 2, b.height / 2, Qt.LeftButton)
      return true
    }
    function sideClick(name: string): bool {
      var r = named(page.contentItem, name)
      if (!r) return false
      pointer.mouseClick(r, page.sp(30), r.height / 2, Qt.LeftButton)
      return true
    }
    function dashTitles(): string { return JSON.stringify(page.taskRows.filter(function (r) { return r.kind === "task" }).map(function (r) { return r.task.title })) }
    function switcherOpen(text: string): void { page.openSwitcher(text) }
    function startClass(i: int): void { page.startClass(page.projects[i]) }
    function openProject(i: int): void { page.openProject(page.projects[i]) }
    function pickProjectRow(key: string): void { page.pickProjectRow(key) }
    // The project's view as one list (ProjectView.js): its rows, the one
    // picked, a step, Enter.
    function projectRows(): string { return JSON.stringify({ rows: page.projectRows.map(function (r) { return r.kind + "|" + r.key }), focus: page.projectFocusKey }) }
    function projectStep(d: int): void { page.moveSectionFocus(d) }
    function projectPick(key: string): void { page.pickProjectRow(key) }
    function projectOpenRow(): void { page.openInProject() }
    function sections(): string { return JSON.stringify(page.sections.map(function (s) { return s.date + "|" + s.title + "|" + Say.sectionUnder(s) })) }
    function openSection(i: int): void { page.sectionFocus = i; page.openSection(page.sections[i]) }
    // One project's part of the day (Focus.js): its tag, and the lines drawn.
    function sectionFocus(): int { return page.sectionFocus }
    function sectionCounts(): string { return JSON.stringify(page.sections.map(function (s) { return Say.sectionCounts(s) })) }
    function focusTag(): string { return page.editorItem.focusTag }
    function shownLines(): string {
      var ed = page.editorItem
      return JSON.stringify(ed.rows.filter(function (r, i) { return ed.isShown(i) }).map(function (r) { return r.raw }))
    }
    function toggleFocus(): void { page.toggleFocus() }
    function unfocus(): void { page.unfocus() }
    function projectDocs(): string { return JSON.stringify(page.projectDocs()) }
    function docFocus(): int { return page.docFocus }
    function moveSectionFocus(d: int): void { page.moveSectionFocus(d) }
    function leaveProject(): void { page.leaveProject() }
    // The projects list as the keyboard drives it: focus a row, then Enter.
    function projectEnter(i: int, ctrl: bool, shift: bool): void {
      page.projFocus = i
      page.projectsKey({ key: Qt.Key_Return, text: "\r", modifiers: (ctrl ? Qt.ControlModifier : 0) | (shift ? Qt.ShiftModifier : 0) })
    }
    // A key on a row of the projects list, as its own handler gets it.
    function projectKey(i: int, key: int, mods: int): bool {
      page.projFocus = i
      return page.projectsKey({ key: key, text: "", modifiers: mods })
    }
    function panel(): string { return JSON.stringify({ project: page.projectOpen, tasks: page.tasksOpen, margin: page.marginOpen, focus: page.sectionFocus }) }
    // The conversation as the margin draws it, and whether the box has the
    // keyboard — which is where Ctrl+Enter on an answered block must land.
    function chat(): string { return JSON.stringify(page.chatTurns.map(function (t) { return t.role + ": " + (t.error ? "could not answer: " + page.sayPlanError(t.error) : t.text) })) }
    function answering(): bool { return page.answering }
    function heldTurn(): string { return JSON.stringify(page.pendingChat) }
    function chatFocused(): bool { return page.marginFocus === page.currentProposals.length }
    function sendChat(text: string): void { page.pendingChat = { hash: page.currentRec, mark: page.currentHash, text: text, subject: page.marginSubject }; page.requestChat(page.currentRec, text, page.currentHash) }
    // A key in the margin's chat box, through its own handler (Esc: 0x01000000).
    function chatBoxKey(key: int): void { page.marginItem.chatFieldRef.keyPressed({ key: key, modifiers: 0, text: "", accepted: false }) }
    function chatBoxText(): string { return page.marginItem.chatFieldRef.text }
    function chatBoxType(text: string): void { var f = page.marginItem.chatFieldRef; f.text = text; f.cursorPosition = text.length }
    function marginMention(): string { return JSON.stringify(page.dayMention && page.dayMention.margin ? page.dayMention.items.map(function (m) { return m.head }) : []) }
    function marginRefs(): string { return JSON.stringify(page.marginRefs) }
    function talkStream(): string { return JSON.stringify(page.talkStream.map(function (t) { return { elsewhere: !!t.elsewhere, text: t.text || "", place: t.place || "" } })) }
    function checkin(): string { return JSON.stringify({ due: page.checkinDue, view: page.settingsOpen ? page.settingsView : "", answers: page.checkinAnswers, center: page.centerView }) }
    function checkinKey(key: int): bool { return page.checkinKey({ key: key, modifiers: 0, text: "" }) }
    function checkinFocus(i: int): void { page.checkinFocus = i }
    function chatBoxClear(): void { page.marginItem.chatFieldRef.text = "" }
    function chatBoxCaret(at: int): void { page.marginItem.chatFieldRef.cursorPosition = at }
    function clickStop(): void { page.marginItem.chatFieldRef.stop() }
    function stopShown(): string { var f = page.marginItem.chatFieldRef; return JSON.stringify({ square: f.busy, placeholder: f.placeholderText }) }
    function thinkingSays(): string { return page.marginItem.thinkingText }
    function reply(): string { var r = page.currentRecord; return r && r.reply ? r.reply : "" }
    function askWord(): string { return Queue.answered(page.currentRecord) ? "reply" : "ask" }
    function insertTag(i: int): void { page.insertTag(page.projects[i]) }
    // The keys sheet, and a key as the page's own filter would get it.
    function keys(): void { page.toggleKeys() }
    function keysOpen(): bool { return page.keysOpen }
    function keysFind(s: string): void { page.keysFilter = s; page.keysFocus = page.nextKeyRow(-1, 1) }
    function keysFocus(): string { return JSON.stringify(page.keyRows[page.keysFocus] || null) }
    function keysFieldSet(s: string, pos: int): void { var f = page.paneItem("center").keysFieldRef; f.text = s; f.cursorPosition = pos }
    function keysClick(i: int, shift: bool): void { page.selectKeyRow(i, page.keyRows[i], shift) }
    function keysKey(key: int, mods: int): bool { return page.keysKey({ key: key, text: "", modifiers: mods }) }
    function keysNote(): string { return page.keysNote }
    function keyRows(): string { return JSON.stringify(page.keyRows) }
    function keysOf(id: string): string { page.keysVersion; return JSON.stringify(Sc.keysOf(id).map(Sc.show)) }
    // Hyprland's six, as hyprkeys.py last answered, and whether it is busy.
    function hyprKeys(): string { return JSON.stringify(page.hyprKeys) }
    function keysListening(): bool { return !!page.keysListen }
    // A hover's hint for an action, as the mouse would see it.
    function tip(id: string): string { return page.tip("does", id) }
    function pageKey(key: int, mods: int): bool { return page.pageKey({ key: key, text: "", modifiers: mods }) }
    function moveLines(d: int): void { page.editorItem.moveLines(d) }

    // The dashboard
    function editQueue(): string { return JSON.stringify(page.editQueueState) }
    function checkState(): string { return JSON.stringify({ wanted: page.checkWanted, checking: page.checking, hint: page.hint }) }
    // Talking with the planner about a proposal, beside the dashboard.
    function talk(): string {
      var m = page.marginItem, d = page.dashItem
      return JSON.stringify({ open: page.talkOpen, id: page.talkId, thread: page.talkThread, settled: page.talkSettled,
        item: !page.talkItem ? "" : page.talkItem.kind === "question" ? page.talkItem.question : Say.sayAsk(page.talkItem, false), talking: page.talking, visible: !!(m && m.visible),
        turns: page.talkTurns.map(function (t) { return t.role + ": " + t.text }),
        marginX: m ? m.x : 0, marginWidth: m ? m.width : 0, dashX: d ? d.x : 0, dashWidth: d ? d.width : 0, chatFocus: !!(m && m.chatFieldRef.activeFocus) })
    }
    function sayDate(d: string): string { return Say.sayDate(d) }
    function noteTurns(): string { return JSON.stringify(page.noteTurns.map(function (t) { return (t.who === "planner" ? "planner " : "") + t.role + ": " + t.text })) }
    function talkSend(text: string): void { page.marginItem.chatFieldRef.text = text; page.sendTalk() }
    // A task's card (TaskCard.qml): whether it is open, where its window and
    // its chat are, what its fields say, where the keys are.
    function card(): string {
      var c = page.taskCardItem, m = page.marginItem, t = page.cardTask
      return JSON.stringify({ open: page.cardOpen, field: page.cardField, keys: !!(c && c.keysRef.activeFocus), fieldFocus: !!(c && c.fieldRef.activeFocus),
        editing: !!page.dashWhenFor, kind: page.dashWhenFor ? page.dashFieldKind : "", error: page.dashWhenError,
        title: t ? Say.taskTitle(t) : "", anchor: t ? t.anchor : 0, date: t ? t.date : "",
        rows: c ? c.rows.map(function (r) { return { id: r.id, value: r.value } }) : [],
        chat: m ? { x: m.x, y: m.y, w: m.width, h: m.height, z: m.z } : { x: 0, y: 0, w: 0, h: 0, z: 0 },
        rect: c ? { x: c.chatRect.x, y: c.chatRect.y, w: c.chatRect.width, h: c.chatRect.height } : { x: 0, y: 0, w: 0, h: 0 },
        width: c ? c.width : 0, height: c ? c.height : 0, chatFocus: !!(m && m.chatFieldRef.activeFocus), dayShown: page.dayShown })
    }
    function cardKey(key: int, mods: int): bool { return page.cardKey({ key: key, text: "", modifiers: mods }) }
    // The card's head while its words are rewritten (2026-12-07): the field
    // in the title's place and size, nothing lit, the line under it below it.
    function cardHead(): string {
      var c = page.taskCardItem, f = c.fieldRef, ti = c.titleRef, cr = c.crumbRef
      var fy = f.mapToItem(c, 0, 0).y, cy = cr.mapToItem(c, 0, 0).y, tx = ti.mapToItem(c, 0, 0).x
      return JSON.stringify({ kind: page.dashWhenFor ? page.dashFieldKind : "", titleVisible: ti.visible,
        fieldX: f.mapToItem(c, 0, 0).x, titleX: tx, fieldSize: f.font.pixelSize, titleSize: ti.font.pixelSize,
        fieldBottom: fy + f.height, crumbTop: cy, selected: f.selectedText, cursor: f.cursorPosition, text: f.text })
    }
    function cardKeys(): void { page.taskCardItem.keysRef.forceActiveFocus() }
    function cardType(text: string): void { page.taskCardItem.fieldRef.text = text; page.commitDashWhen() }
    function cardFieldText(text: string): void { page.taskCardItem.fieldRef.text = text }
    function cardShelf(): string {
      var c = page.taskCardItem, d = page.cardDoc
      return JSON.stringify({ field: page.cardField, fields: page.cardFields.length,
        rows: c.sideRows.map(function (r) { return r.head ? "# " + r.head : r.item.kind + ": " + r.item.say + (r.item.from ? " (" + r.item.from + ")" : "") }),
        doc: d ? { title: d.title, n: d.n, versions: d.versions.map(function (v) { return v.n }), text: d.text } : null,
        picking: page.cardPicking, matches: c.linkMatches.map(function (f) { return f.name || f.rel }), marginShown: page.marginItem.opacity > 0 })
    }
    // A document open in the card: the file it draws (its name in the
    // head, its words by the note's editor), what is selected in them, the
    // clipboard, and its versions at the side.
    function cardDoc(): string {
      var c = page.taskCardItem, ed = c.docEd
      if (!ed || !page.cardDoc) return "null"
      var s = ed.selectedSpan()
      return JSON.stringify({ head: c.titleRef.text, keys: c.docKeys, cardKeys: c.keysRef.activeFocus, readOnly: ed.readOnly, text: ed.text,
        kinds: ed.rows.map(function (r) { return r.kind }), selected: s ? ed.text.slice(s.a, s.b) : "", clip: ed.pasteText(),
        versions: c.docVersions.map(function (v) { return v.n }), now: c.docNow, series: !!c.docEntry && c.docEntry.scope === "series", hint: page.hint })
    }
    function cardDocSelect(a: int, b: int): void { page.taskCardItem.docEd.selectSpan(a, b) }
    function cardDocCursor(at: int): void { page.taskCardItem.docEd.setCursor(at, true) }
    // A key pressed with the cursor in its words.
    function cardDocTextKey(key: int, mods: int): bool {
      var ed = page.taskCardItem.docEd
      var item = ed ? ed.rowItem(ed.focusedRow) : null
      if (!item) return false
      var e = { key: key, modifiers: mods, text: "", isAutoRepeat: false, accepted: false }
      ed.key(e, item)
      return e.accepted
    }
    function dayCardTask(): string { return page.dayCardTask ? Say.taskTitle(page.dayCardTask) : "" }
    function dayToCard(text: string): void { page.dayPaneItem.dayFieldRef.text = text; page.dayKey({ key: Qt.Key_Return, text: "", modifiers: Qt.ControlModifier }) }
    function talkKey(key: int, mods: int): bool { return page.talkKey({ key: key, text: "", modifiers: mods }) }
    function dash(): void { page.toggleDash() }
    function setOrder(o: string): void { page.setOrder(o) }
    // The task's card as it is drawn this frame (TaskCard.qml): its box,
    // and each step under it, by the page's one state (rowShut).
    function taskCard(): string {
      var c = page.taskCardItem
      var t = c.t
      return JSON.stringify({ open: page.cardOpen, task: t ? Say.taskTitle(t) : "", shut: c.shut, dropped: c.dropped,
        steps: c.details.map(function (l) { var b = Task.parse(l); return b ? { text: Say.taskTitle(b), shut: page.rowShut(page.boxRow(b, t ? t.date : "")) } : null })
                             .filter(function (x) { return x !== null }) })
    }
    // A row as the dashboard draws it this frame (rowShut), not as the list read it.
    function dashShut(i: int): bool { return page.rowShut(page.taskRows[i]) }
    function talkDetails(): string { return JSON.stringify(page.talkData && page.talkData.details ? page.talkData.details : []) }
    // The week and the board (2026-12-01): each day's rows, as the arrows go;
    // on the board, the days shown.
    function weekCols(): string {
      var b = page.dashItem.weekBoardRef
      var after = b.days.filter(function (d) { return d.band.id === "later" }).length
      return JSON.stringify({ cols: page.weekColumns(), first: b.first, shown: b.nCols, days: b.days.length - after,
                              after: after > 0, rail: b.rail.length, order: page.dashOrder })
    }
    function bandText(id: string): string {
      var rows = page.taskRows
      for (var i = 0; i < rows.length; i++) if (rows[i].kind === "band" && String(rows[i].id) === id) return rows[i].text
      return ""
    }
    // The board as drawn (2026-12-02): each day's cards, a copy of what a
    // card of the day's chat would move marked "~lit " or "~on "; the rail,
    // or its tab beside a pane.
    function boardDrawn(): string {
      var b = page.dashItem.weekBoardRef
      function said(x) { return (x.row.kind === "task" && x.row.task.ghost ? "~" + x.row.task.ghost + " " : "") + b.title(x.row) }
      var asks = {}
      b.groups.forEach(function (g) { g.items.forEach(function (x) {
        if (x.asks) asks[b.title(x.row)] = x.asks.map(function (a) { return b.title(a.row) })
      }) })
      return JSON.stringify({ rail: b.hasRail, tab: b.hasTab, named: b.railNamed, asks: asks,
                              days: b.days.map(function (d) { return d.items.map(said) }),
                              railItems: [].concat.apply([], b.rail.map(function (g) { return g.items.map(said) })) })
    }
    function dayFieldFocus(): void { page.dayFieldItem().forceActiveFocus() }
    // Anything drawn under a scroll bar's line (2026-12-02: the board's
    // cards and the day chat's ran their right border under it). Every
    // ScrollMark showing on the page, every visible thing drawn in its list:
    // a box with a fill or a border, a text's letters, a picture. What
    // reaches into the lane the line is drawn in (at its widest, under the
    // hand) is listed as "Where · what", what being the nearest words.
    function barOverlaps(): string {
      var found = []
      var named = function (it) {
        for (var a = it; a; a = a.parent) {
          var n = String(a).split("(")[0].replace(/_QMLTYPE_\d+|_QML_\d+/, "")
          if (n.indexOf("QQuick") !== 0 && n !== "QObject") return n
        }
        return "?"
      }
      var words = function (it) {
        if (it.text !== undefined && String(it.text).trim()) return String(it.text).replace(/<[^>]*>/g, "").trim().slice(0, 40)
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) { var w = words(kids[i]); if (w) return w }
        return ""
      }
      var shown = function (it) { return it.visible && it.opacity > 0.01 }
      var drawnEdge = function (it, upright) {
        // How far it draws, along the bar's cross axis, in its own frame.
        var isText = it.contentWidth !== undefined && it.font !== undefined && it.text !== undefined
        if (isText) {
          if (!String(it.text).trim()) return -1
          if (!upright) return Math.min(it.height, it.contentHeight)
          var al = it.effectiveHorizontalAlignment !== undefined ? it.effectiveHorizontalAlignment : it.horizontalAlignment
          return al === Text.AlignRight || al === Text.AlignHCenter ? it.width - (al === Text.AlignHCenter ? (it.width - Math.min(it.width, it.contentWidth)) / 2 : 0)
                                                                    : Math.min(it.width, it.contentWidth)
        }
        var isBox = it.border !== undefined && it.radius !== undefined && it.color !== undefined
        if (isBox && (it.color.a > 0.01 || it.border.width > 0 && it.border.color.a > 0.01)) return upright ? it.width : it.height
        var isPicture = it.sourceSize !== undefined && it.status !== undefined && it.paintedWidth !== undefined
        if (isPicture && it.status === Image.Ready) return upright ? it.width : it.height
        var isShape = it.containsMode !== undefined && it.preferredRendererType !== undefined
        if (isShape) return upright ? it.width : it.height
        return -1
      }
      var visit = function (bar, it, line, upright) {
        if (!shown(it)) return
        if (it === bar) return
        var edge = drawnEdge(it, upright)
        if (edge > 0) {
          var p = it.mapToItem(bar, upright ? edge : 0, upright ? 0 : edge)
          var q = it.mapToItem(bar, 0, 0)
          var inView = upright ? (q.y < bar.height && q.y + it.height > 0) : (q.x < bar.width && q.x + it.width > 0)
          var into = (upright ? p.x : p.y) - line
          if (inView && into > 0.5) found.push(named(bar.parent) + " · " + (words(it) || String(it).split("(")[0]) + " · " + Math.round(into) + "px")
        }
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) visit(bar, kids[i], line, upright)
      }
      var bars = []
      var find = function (it) {
        if (!it || !shown(it)) return
        if (it.upright !== undefined && it.page !== undefined && it.size !== undefined && it.orientation !== undefined) bars.push(it)
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) find(kids[i])
      }
      find(page.contentItem)
      for (var b = 0; b < bars.length; b++) {
        var bar = bars[b]
        if (!(bar.size < 1) || (bar.upright ? bar.height : bar.width) <= 0) continue
        var flick = bar.parent
        if (!flick || !flick.contentItem) continue
        // A PDF sized past its width runs on under its sideways bar, as the
        // paper goes on both ways; its upright bar is beside the pages.
        if (named(flick) === "PdfPages") continue
        var line = (bar.upright ? bar.width - bar.rightPadding : bar.height - bar.bottomPadding) - page.sp(6)
        visit(bar, flick.contentItem, line, bar.upright)
      }
      return JSON.stringify({ bars: bars.filter(function (x) { return x.size < 1 }).map(function (x) { return named(x.parent) }), over: found })
    }
    function dashOpen(): bool { return page.dashOpen }
    function dashFocused(): bool { return !!(page.dashItem && page.dashItem.dashKeysRef.activeFocus) }
    function dashFocus(i: int): void { page.taskFocus = i }
    function focusedDashRow(): string { var r = page.taskRows[page.taskFocus]; return r ? r.kind + "/" + (r.item ? r.item.kind : (r.task ? Say.taskTitle(r.task) : "")) : "" }
    function acceptRow(rowKind: string, ask: string): bool {
      for (var i = 0; i < page.taskRows.length; i++) {
        var r = page.taskRows[i]
        if (r.kind === rowKind && r.item && r.item.kind === ask) { page.acceptPlanned(r); return true }
      }
      return false
    }
    // Find the row and press the key in one step, so a list read again in
    // between cannot move the key onto another row.
    function dashKeyOn(rowKind: string, ask: string, key: int, mods: int): bool {
      for (var i = 0; i < page.taskRows.length; i++) {
        var r = page.taskRows[i]
        if (r.kind === rowKind && r.item && r.item.kind === ask) { page.taskFocus = i; return page.dashKey({ key: key, text: "", modifiers: mods }) }
      }
      return false
    }
    function dashAt(): int { return page.taskFocus }
    function dashAgent(): string { return JSON.stringify(page.dashAgent) }
    function dashStatus(): string { return page.dashStatus }
    function clickAgentChip(): string { page.clickAgentChip(); return String(page.taskFocus) }
    function newSince(): string { return page.newAfterId + " | " + page.proposals.map(function (x) { return x.id }).join(",") }
    function ticksHeard(): int { return page.ticksHeard }
    function plan(force: bool): void { page.runPlan(force) }
    function refreshProposals(): void { page.refreshProposals() }
    function setAutonomy(kind: string, level: string): void { page.setAutonomy(kind, level) }
    function autonomyKey(key: int, mods: int): bool { return page.autonomyKey({ key: key, text: "", modifiers: mods }) }
    function autonomyKinds(): string { return JSON.stringify(page.autonomyData ? page.autonomyData.kinds.map(function (k) { return k.kind + "=" + k.level }) : []) }
    function autonomyFocus(i: int): void { page.autonomyFocus = i }
    function sayReads(rec: string): string { return page.sayReads(JSON.parse(rec)) }
    function rate(value: string): void { page.rateReply(value) }
    // Who made it
    function markAgent(line: int): void { page.markAuthor(line, "agent") }
    function markAuthor(line: int, author: string): void { page.markAuthor(line, author) }
    function authorOf(line: int): string { return page.shownAuthors[line] || "" }
    function authorsStore(): string { return JSON.stringify(page.authorsStore) }
    function rowAuthor(i: int): string { return page.rowAuthor(page.taskRows[i]) }
    function tickSoundToggle(): void { page.toggleTickSound() }
    // The panes (docs/navigation.md): which are open, what each shows,
    // where the focus frame is drawn.
    function panes(): string {
      return JSON.stringify({ panes: page.panes, here: page.here, center: page.centerView, right: page.rightView,
                              pointer: page.pointerMode })
    }
    // Where the note and the panes beside it are drawn (Layout.js).
    function sides(): string {
      var c = page.contentItem
      var sb = c.children.filter(function (k) { return k.sidebarKeysRef !== undefined })[0]
      var dp = c.children.filter(function (k) { return k.dayFieldRef !== undefined })[0]
      return JSON.stringify({ x: page.sheetX, w: page.sheetWidth, gap: page.marginGap, width: c.width, edge: page.edge,
                              left: sb && sb.visible ? sb.x : null, leftEnd: sb && sb.visible ? sb.x + sb.width : null,
                              right: dp && dp.visible ? dp.x : null, rightEnd: dp && dp.visible ? dp.x + dp.width : null })
    }
    function focusPane(p: string): void { page.focusPane(p) }
    function noteRel(): string { return page.noteRel }
    function closePanes(): void { if (page.sidebarOpen) page.toggleSidebar(); page.closeRight(); if (page.dashOpen) page.toggleDash() }
    // As the dashboard's own handler does: the global keys first.
    // The board's columns (2026-12-10, carrying cards): each column's id
    // ("none", a day, "later") and its tasks' words, as the page counts them.
    function boardCols(): string {
      var rows = page.taskRows
      return JSON.stringify(page.boardCols().map(function (c) {
        return { id: c.id, titles: c.rows.map(function (i) { var r = rows[i]; return r.kind === "deadline" ? r.deadline.title : Say.taskTitle(r.task) }) }
      }))
    }
    // A card carried by a real pointer, through the window: pressed on the
    // card with these words, moved over a column (`col`: "none", a day,
    // "later"), before its `before`th card (-1: below the last), and let go
    // unless `hold`.
    function boardPress(words: string): bool {
      var c = fakeShell.boardCard(words)
      if (!c) return false
      fakeShell.held = c
      pointer.mousePress(c, c.width / 2, page.sp(8), Qt.LeftButton)
      return true
    }
    function boardMove(col: string, before: int): bool {
      var b = page.dashItem.weekBoardRef, c = fakeShell.held
      if (!c) return false
      var list = b.cardsOf(col).filter(function (x) { return x !== c })
      var x = -1, y = page.sp(20)
      if (col === "none") { var rf = b.railFlickRef; x = rf.x + rf.width / 2 }
      for (var i = 0; i < b.dayRepRef.count; i++) {
        var it = b.dayRepRef.itemAt(i)
        if (it && it.colId === col) x = it.x + it.width / 2
      }
      if (x < 0) return false
      if (list.length > 0) {
        var t = before >= 0 && before < list.length ? list[before] : list[list.length - 1]
        var top = t.parent.mapToItem(b, 0, t.y).y + t.dragShift
        y = before >= 0 && before < list.length ? top + page.sp(3) : top + t.height + page.sp(6)
      } else {
        y = b.dayRepRef.count > 0 ? b.dayRepRef.itemAt(0).flick.mapToItem(b, 0, 0).y + page.sp(10) : page.sp(40)
      }
      var from = c.mapToItem(b, c.width / 2, page.sp(8))
      for (var k = 1; k <= 10; k++) {
        var p = b.mapToItem(c, from.x + (x - from.x) * k / 10, from.y + (y - from.y) * k / 10)
        pointer.mouseMove(c, p.x, p.y, 5, Qt.LeftButton)
      }
      return true
    }
    function boardRelease(): bool {
      var b = page.dashItem.weekBoardRef, c = fakeShell.held
      if (!c) return false
      var p = b.mapToItem(c, b.dragX, b.dragY)
      pointer.mouseRelease(c, p.x, p.y, Qt.LeftButton)
      fakeShell.held = null
      return true
    }
    function boardDrag(words: string, col: string, before: int): bool {
      return boardPress(words) && boardMove(col, before) && boardRelease()
    }
    // What the agent asks, on the board (2026-12-16): its card or line by
    // the ask's id; its peek, and the words it says.
    function askOnBoard(id: int): var {
      function walk(it) {
        if (!it) return null
        if (it.peekIndex !== undefined && it.row && it.row.item && it.row.item.id === id && it.visible) return it
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) { var f = walk(kids[i]); if (f) return f }
        return null
      }
      return walk(page.dashItem.weekBoardRef)
    }
    function boardAsk(id: int): string {
      var a = askOnBoard(id)
      return a ? JSON.stringify({ h: Math.round(a.height), at: a.peekIndex }) : "null"
    }
    function taskKey(t: string): string {
      var r = page.taskRows.find(function (r) { return r.kind === "task" && Say.taskTitle(r.task) === t })
      return r ? r.task.key : ""
    }
    function cardOpen(): bool { return page.cardOpen }
    function dashKeysLine(): string { return page.dashItem.dashHintRef.text }
    function boardAskWords(id: int): string {
      var a = askOnBoard(id)
      return a ? textsIn(a, []).join(" | ") : ""
    }
    function boardAskClick(id: int): bool {
      var a = askOnBoard(id)
      if (!a) return false
      pointer.mouseClick(a, Math.min(a.width / 2, page.sp(40)), page.sp(6), Qt.LeftButton)
      return true
    }
    function textsIn(it, out) {
      if (!it || !it.visible) return out
      if (it.text !== undefined && typeof it.text === "string" && it.text !== "") out.push(it.text)
      var kids = it.children || []
      for (var i = 0; i < kids.length; i++) textsIn(kids[i], out)
      return out
    }
    function askPeekState(): string {
      var b = page.dashItem.weekBoardRef, c = b.askPeekRef
      return JSON.stringify({ open: page.askPeek, shown: c.visible, id: b.peekFrom ? b.peekFrom.row.item.id : -1,
                              words: c.visible ? textsIn(c, []).join(" | ") : "" })
    }
    function cardAskState(): string {
      return JSON.stringify(page.cardAsks.map(function (x) { return { id: x.id, question: x.question || "", recommended: x.recommended || "" } }))
    }
    // Where the card's keys are, and what its first ask box says (its keys too).
    function cardAskKeys(): string {
      function walk(it) {
        if (!it || !it.visible) return null
        if (it.objectName === "cardAskBox") return it
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) { var f = walk(kids[i]); if (f) return f }
        return null
      }
      var box = walk(page.contentItem)
      return JSON.stringify({ on: page.cardAskOn, field: page.cardField, away: page.cardKeysAway,
                              words: box ? textsIn(box, []).join(" | ") : "" })
    }
    // A word of the card's "the agent asks", clicked for real.
    function cardAskClick(words: string): bool {
      function walk(it) {
        if (!it || !it.visible) return null
        if (it.text === words && it.cardAskAreaRef !== undefined) return it
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) { var f = walk(kids[i]); if (f) return f }
        return null
      }
      var w = walk(page.contentItem)
      if (!w) return false
      var a = w.cardAskAreaRef
      pointer.mouseClick(a, a.width / 2, a.height / 2, Qt.LeftButton)
      return true
    }
    function boardState(): string {
      var b = page.dashItem.weekBoardRef, d = b.drag, words = {}
      for (var i = 0; i < b.dayRepRef.count; i++) {
        var it = b.dayRepRef.itemAt(i)
        if (it) words[it.colId] = it.dropWordRef.visible ? it.dropWordRef.text : ""
      }
      return JSON.stringify({ over: d ? d.over : null, at: d ? d.at : null, from: d ? d.from : null,
                              slotCol: b.slotCol, slotAt: b.slotAt, lifted: !!b.lift, hiding: b.hiding, words: words,
                              order: page.dayOrder, carrying: page.carrying })
    }
    function dashKey(key: int, mods: int): bool { var e = { key: key, text: "", modifiers: mods }; return page.anywhereKey(e) || page.dashKey(e) }
    function dashType(ch: string): bool { return page.dashKey({ key: ch.toUpperCase().charCodeAt(0), text: ch, modifiers: 0 }) }
    function strip(): string {
      return JSON.stringify({ at: page.stripAt, open: page.stripOpen, pick: page.stripPick, lens: page.dashLens, query: page.dashQuery,
                              order: page.dashOrder, chips: page.stripChips.map(function (c) { return c.label }),
                              shown: page.dashCourses.shown, total: page.dashCourses.total })
    }
    // The orders drawn as the strip's cursor (filled): one at most, and
    // none while the cursor is in the list.
    function orderLit(): string {
      var kids = page.dashItem.orderRowRef.children, lit = []
      for (var i = 0; i < kids.length; i++) if (kids[i].cur === true) lit.push(kids[i].label)
      return JSON.stringify(lit)
    }
    function dashWhen(phrase: string): void { page.dashWhenText = phrase; page.commitDashWhen() }
    function dashWhenStart(): void { page.startDashWhen() }
    function dashWhenField(): string { var f = page.dashItem.dashWhenFieldRef; return JSON.stringify({ focus: f.focus, text: f.text }) }
    // The rows as drawn: each shown one's words, in the order on screen,
    // and how many drawn rows were made anew since the last call (a mark
    // left on each one seen) — typing into ⌕ makes none (2026-11-13).
    function dashDrawn(): string {
      page.dashItem.dashColumnRef.forceLayout()
      var kids = page.dashItem.dashColumnRef.children, shown = [], fresh = 0
      var rows = kids.filter(function (k) { return k.rowId !== undefined })
      rows.sort(function (a, b) { return a.y - b.y })
      for (var i = 0; i < rows.length; i++) {
        var k = rows[i]
        if (fakeShell.seenRows.indexOf(k) < 0) { fresh++; fakeShell.seenRows.push(k) }
        if (!k.visible) continue
        var d = k.modelData
        shown.push(d.kind === "task" ? d.task.text : d.kind === "deadline" ? d.deadline.title : d.kind + ":" + (d.text || d.id || ""))
      }
      return JSON.stringify({ shown: shown, fresh: fresh })
    }
    // ⌕'s line of text (2026-11-13): whether it has the keys, what it
    // holds and where its caret is; and words put into it as typing does.
    function dashSearchField(): string {
      var f = page.dashItem.searchFieldRef
      return JSON.stringify({ focus: f.activeFocus, text: f.text, cursor: f.cursorPosition, query: page.dashQuery, pending: page.dashSearchPending })
    }
    function dashQuerySet(s: string): void { page.dashQuery = s }
    function dashSearchInsert(s: string): void { var f = page.dashItem.searchFieldRef; f.insert(f.cursorPosition, s) }
    function dashSearchCursor(pos: int): void { page.dashItem.searchFieldRef.cursorPosition = pos }
    function dashSearchKey(key: int, mods: int): bool {
      return page.dashSearchKey({ key: key, text: "", modifiers: mods }, page.dashItem.searchFieldRef)
    }
    function dashRows(): string {
      return JSON.stringify(page.taskRows.map(function (r) {
        return r.kind === "head" ? { kind: "head", text: r.text, tag: r.tag || "" }
          : r.kind === "month" ? { kind: "month", text: r.text }
          : r.kind === "band" ? { kind: "band", id: r.id, text: r.text, count: r.count, open: r.open }
          : r.kind === "raised" ? { kind: "raised", text: r.item.text }
          : r.kind === "proposal" || r.kind === "told" ? { kind: r.kind, id: r.item.id, date: r.item.date, why: r.item.why,
                                      under: r.task ? Say.taskTitle(r.task) : "", file: r.item.kind === "file" ? r.item.name : "",
                                      ask: r.item.kind, say: Say.sayAsk(r.item, !!r.nested), nested: !!r.nested,
                                      fresh: page.isNewAsk(r.item) }
          : r.kind === "question" ? { kind: "question", id: r.item.id, text: r.item.question, recommended: r.item.recommended,
                                      fresh: page.isNewAsk(r.item) }
          : r.kind === "deadline" ? { kind: "deadline", text: r.deadline.title, due: r.deadline.due, status: r.deadline.status,
                                      where: page.deadlineWhere(r.deadline), grade: r.deadline.grade,
                                      mark: Say.taskMark(page.taskOfAnchor(r.deadline.id)),
                                      pills: page.pillsFor(r).map(function (x) { return x.text }),
                                      chat: page.chatState(r), last: page.chatOf(r) ? page.chatOf(r).text : "" }
          : { kind: "task", text: Say.taskTitle(r.task), where: Say.taskWhere(r.task, undefined, page.projects),
              date: r.task.date, prio: r.task.priority, when: r.task.when, away: r.task.away || "", done: !!r.task.done,
              cancelled: !!r.task.cancelled, pills: page.pillsFor(r).map(function (x) { return x.text }),
              priv: !!r.task["private"], chat: page.chatState(r), last: page.chatOf(r) ? page.chatOf(r).text : "" }
      }))
    }

    // Settings
    function settings(): void { page.toggleSettings() }
    function settingsOpen(): bool { return page.settingsOpen }
    function settingsSave(url: string): void { page.addCalendar(url) }
    function settingsFocus(i: int): void { page.settingsFocus = i }
    // A row of the settings list by its kind ("notebook", "sound", …), as ↑↓ would pick it.
    function settingsPick(kind: string): void { page.settingsFocus = page.settingsAt(kind) }
    function settingsPicked(): string { return page.settingsPicked() }
    function settingsAsking(): int { return page.settingsAsking }
    function settingsField(): string { return JSON.stringify({ kind: page.settingsFieldKind, text: page.settingsSheetItem.settingsFieldRef.text }) }
    function checkinAsking(): bool { return page.checkinAsking }
    function settingsType(t: string): void { page.settingsSheetItem.settingsFieldRef.text = t }
    function tickSoundOn(): bool { return page.settingsData.tickSound !== false }
    function pointerMode(): string { return page.pointerMode }
    function settingsKey(key: int, mods: int): bool { return page.settingsKey({ key: key, text: "", modifiers: mods }) }
    function settingsLines(): string { return JSON.stringify(page.settingsLines().map(function (l) { return l.text })) }
    function settingsNote(): string { return page.settingsNote }
    function settingsView(): string { return page.settingsView }
    // Settings in sections, with a find box (2026-11-30, the settings page).
    function settingsSection(): string { return page.settingsSection }
    function settingsFind(t: string): void { page.settingsSheetItem.findFieldRef.text = t }
    function settingsFinding(): bool { return page.settingsFinding }
    function settingsFindKey(key: int, mods: int): bool { return page.settingsFindKey({ key: key, text: "", modifiers: mods }) }
    function settingsShown(kind: string): bool { return page.settingsShown(kind, -1) }
    function settingsGo(sec: string): void { page.settingsGo(sec) }
    function settingsJson(): string { return JSON.stringify(page.settingsData) }
    function firstDow(): int { return page.firstDow }
    function leftShown(): bool { return page.leftShown }
    function settingsAuthorType(t: string): void { page.settingsSheetItem.authorFieldRef.text = t }
    // The font lists (2026-12-05): one row a family, "System" first.
    function fonts(): string {
      return JSON.stringify({ picking: page.fontPicking, focus: page.fontFocus,
                              rows: page.fontList.slice(0, 12).map(function (r) { return { label: r.label, face: r.face, more: r.more } }),
                              family: page.fontFamily, code: page.codeFamily, shown: page.fontShown, codeShown: page.codeFontShown,
                              system: page.systemFace, systemCode: page.systemCodeFace, systemName: page.systemFaceName })
    }
    function fontQuery(t: string): void { page.settingsSheetItem.fontFieldRef.text = t }
    // The theme, off Omarchy (2026-11-29): its list, each one shown as it is reached.
    function themesHere(): bool { return page.themesHere }
    function themesListed(): int { return page.themeList.length }
    function themeKey(key: int, mods: int): bool { return page.themeKey({ key: key, text: "", modifiers: mods }) }
    function themeState(): string {
      return JSON.stringify({ view: page.settingsView, shown: page.themeShown, kept: page.themeKept, focus: page.themeFocus,
                              drawn: page.themesHere ? String(Commons.Color.theme) : drawnOnOmarchy(), saved: page.readSettings().theme || "" })
    }
    // On Omarchy (2026-12-05): the theme whose file the page is drawn from,
    // by that file; "omarchy" when it follows Omarchy's.
    function drawnOnOmarchy(): string {
      var f = page.palette.file
      if (f === "") return "omarchy"
      var l = page.themeList
      for (var i = 0; i < l.length; i++) if (l[i].files && (l[i].files.light === f || l[i].files.dark === f)) return l[i].id
      return "?" + f
    }
    // The note beside the list (2026-12-01): drawn, its paper, and which mode.
    function themeSample(): string {
      var n = page.themeSheetItem.sampleRef
      return JSON.stringify({ shown: n.visible && n.width > 0, paper: String(n.color), page: String(page.background),
                              dark: page.themeSampleDark, shownDark: page.themeShownDark, both: page.themeBoth,
                              h1: String(n.pal.headings[0]), foot: String(page.themeSheetItem.footRef.text) })
    }
    function themeKeep(id: string): string { page.openTheme(); page.keepTheme(page.themeAt(id)); return page.themeKept }
    // Your own theme's colours, edited in Settings (2026-12-09).
    function themeTry(id: string): void { page.tryTheme(page.themeAt(id)) }
    function themeEditKey(key: int, mods: int, text: string): bool { return page.themeKey({ key: key, text: text, modifiers: mods }) }
    function themeEditFieldKey(key: int, mods: int): bool {
      return page.themeEditFieldKey({ key: key, text: "", modifiers: mods }, page.themeSheetItem.themeFieldRef.text)
    }
    function themeEditType(text: string): void { page.themeSheetItem.themeFieldRef.text = text; page.themeEditTyped(text) }
    function themeEditDrag(part: int, value: real): void { page.themeEditFresh = true; page.themeEditToPart(part); page.themeEditSetPart(part, value) }
    function themeEditClick(row: int): void { page.themeEditRow === row && page.themeEditOpen ? page.themeEditCloseRow() : page.themeEditOpenRow(row) }
    function themeEditState(): string {
      var t = page.themeSheetItem
      var role = page.themeEditRoles[page.themeEditRow] || { key: "" }
      return JSON.stringify({ editing: page.themeEditing, id: page.themeEditId, name: page.themeEditName, row: page.themeEditRow,
                              key: role.key, open: page.themeEditOpen, part: page.themeEditPart, dark: page.themeEditDark,
                              both: page.themeEditBoth, hsl: page.themeEditHsl, keys: page.themeEditKeys,
                              shown: role.key ? page.themeEditShown(role.key) : "", says: role.key ? page.themeEditSays(role.key) : "",
                              rows: page.themeEditRoles.length, field: t ? String(t.themeFieldRef.text) : "",
                              fieldFocus: t ? t.themeFieldRef.activeFocus : false, panel: t ? t.editPanelRef.visible : false,
                              pageAccent: String(page.palette.accent), pageBg: String(page.background),
                              sampleBg: t ? String(t.sampleRef.color) : "", sampleH1: t ? String(t.sampleRef.pal.headings[0]) : "",
                              foot: t ? String(t.footRef.keys) : "", pending: Object.keys(page.themeEditPending).length,
                              kept: page.themeKept, shownTheme: page.themeShown, view: page.settingsView })
    }
    function notebookKey(key: int, mods: int): bool { return page.notebookKey({ key: key, text: "", modifiers: mods }) }
    function notebookRows(): string { return JSON.stringify(page.notebookList) }
    function notebookFocus(i: int): void { page.notebookFocus = i }
    function notebookPicked(): int { return page.notebookFocus }
    function notebookNote(): string { return page.notebookNote }
    function notebookCorrecting(): bool { return page.notebookCorrecting }
    function notebookAsking(): bool { return page.notebookAsking }
    function notebookType(t: string): void { page.notebookSheetItem.notebookFieldRef.text = t }

    // What's new and the update (Updates.qml, UpdateLine.qml, WhatsNewSheet.qml).
    function updates(): string {
      var u = page.updates
      return JSON.stringify({ status: u.status, version: u.version, newer: u.newer, notice: u.notice, looked: u.looked,
                              looking: u.looking, updating: u.updating, failed: u.failed, startError: u.startError,
                              steps: !!(page.whatsNewItem && page.whatsNewItem.stepsShown), here: page.here, settings: page.settingsOpen,
                              line: page.updateLineItem.visible, lineMode: page.updateLineItem.mode,
                              card: page.whatsNewOpen, mode: page.whatsNewMode, cardShown: !!(page.whatsNewItem && page.whatsNewItem.visible),
                              headline: page.whatsNewItem ? page.whatsNewItem.headline : "", standing: page.whatsNewItem ? page.whatsNewItem.standing : "",
                              notes: page.whatsNewItem ? page.whatsNewItem.notes.map(function (n) { return n.text }) : [],
                              acts: page.whatsNewItem ? page.whatsNewItem.acts.map(function (a) { return a.act || a.key }) : [],
                              all: page.whatsNewItem ? page.whatsNewItem.all : false,
                              highlights: page.whatsNewItem ? page.whatsNewItem.laid.highlights.length : 0,
                              shown: page.whatsNewItem && page.whatsNewItem.shown ? page.whatsNewItem.shown.tag : "",
                              step: page.updates.status && page.updates.status.progress ? page.updates.status.progress.step : "",
                              inShell: page.inShell, updateMode: page.updateMode, isReady: u.isReady, preparing: u.preparing, prepareError: u.prepareError,
                              lineWords: page.updateLineItem.words,
                              actWords: page.whatsNewItem ? page.whatsNewItem.acts.map(function (a) { return a.words }) : [],
                              url: page.whatsNewUrl(),
                              fits: !page.whatsNewItem || !page.whatsNewItem.parent
                                || page.whatsNewItem.y + page.whatsNewItem.height <= page.whatsNewItem.parent.height + 0.5 })
    }
    function updatesBegun(said: string): void { page.updates.begun(JSON.parse(said)) }
    function updatesRefresh(): void { page.updates.refresh() }
    function updatesWorking(on: bool): void { page.updates.updating = on }
    function updatesDue(): void { page.updates.due() }
    function whatsNew(mode: string): void { page.showWhatsNew(mode) }
    function whatsNewKey(key: int, mods: int): bool { return page.whatsNewKey({ key: key, text: "", modifiers: mods }) }
    function updateLineDo(act: string): void { page.updateLineDo(act) }
    function updatesPutOffYesterday(): void { page.updates.notNowOn = "2000-01-01" }   // as if the day had turned

    // The measure
    function zoom(z: real): void { page.setZoom(z) }
    function layout(): string {
      var b = page.noteBarItem
      return JSON.stringify({ chars: page.editorItem.width / page.chWidth, x: page.sheetX, w: page.sheetWidth,
                              bar: { x: b.x, w: b.width, shown: b.parent.visible }, room: page.contentItemRef.width - page.rightSpace - page.edge })
    }
  }
}
