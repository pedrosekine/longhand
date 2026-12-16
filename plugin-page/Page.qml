import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls as QC
import QtQuick.Shapes
import Qt.labs.folderlistmodel
import qs.Commons
// Qt 6.12's QtQuick has a `Color` of its own that shadows the shell's
// (2026-10-18): the shell's palette is named through the module.
import qs.Commons as Commons
import qs.Ui
import "Blocks.js" as Blocks
import "Bound.js" as Bound
import "Queue.js" as Queue
import "Next.js" as Next
import "Dates.js" as Dates
import "Days.js" as Days
import "Task.js" as Task
import "Authorship.js" as Authorship
import "Threads.js" as Threads
import "Tags.js" as Tags
import "Faces.js" as Faces
import "Switch.js" as Switch
import "Where.js" as Where
import "Shortcuts.js" as Sc
import "Say.js" as Say
import "Focus.js" as Focus
import "Layout.js" as Layout
import "Links.js" as Links
import "Cites.js" as Cites
import "Mention.js" as Mention
import "Outside.js" as Outside
import "Find.js" as Find
import "ProjectView.js" as PV
import "Theme.js" as Theme

// The page: today's note as a blank sheet in the shell, with the agent in
// the margin. Two shapes of the same sheet, not two equals: the overlay
// is quick capture (a layer over everything, Esc leaves), the window is
// where the work stays (a normal window you tile or Snap next to slides or
// a PDF; Esc does nothing there). F11 or the overlay's "window" keeps the
// sheet as a window; in the window F11 fills the screen and back, as it
// does in every other program (2026-11-27, the shape pass).
//
// Where the keys are, and how they move between the sidebar, the middle and
// the agent's pane, is docs/navigation.md (and "panes", below).
//
// The two live side by side. With the window open somewhere else (another
// workspace, another monitor), SUPER+ALT+= still brings the overlay up
// where you are; the sheet moves into it (one sheet, one editor, nothing
// to keep in sync) and the window says where it went. Esc or the same key
// again puts it back in the window. With the window in front, holding the
// keys, the overlay does not come over it: the window stays. The shell's
// toggle asks `opened`, so `opened` means the overlay, never the window.
//
// No file tree, no chrome. A themed sheet, the date, the text. Every keystroke
// is saved (coalesced over a few hundred milliseconds, flushed on Enter and
// on close) so the file on disk is always what you see. Escape closes.
//
// The note is drawn, never shown as markdown (NoteEditor): headings set
// large, checkboxes as boxes (click or Ctrl+L), private callouts marked as
// such, and more space between blocks than between the lines of one block.
// Underneath it stays plain markdown, changed only where you typed. Enter
// continues a list item (checkboxes reset to unticked), Enter on an empty
// item leaves the list, Tab nests. Ctrl+Up/Down walk the blocks — the
// same block splitting the agent uses, so the navigation unit and the reply
// unit are one thing; Alt+Up/Down move a line.
//
// The page is also the trigger, but never by accident. A block reaches the
// agent only when it carries a sign for it — a checkbox, an `@`, a `?` —
// and the student says so — by pressing Ctrl+Enter or the header's "ask",
// which both send the block the cursor is in (a run of list items counts as
// one submission). Writing is never interrupted to offer it: the prompt
// that used to ask went on 2026-10-15, answered no 41 times against yes
// once, and nothing is held in between or marked as sendable, because every
// block is. A block without a sign never goes. Opening the page runs one automatic pass so answers are
// waiting when you come back.
//
// The agent's answers are painted, never inserted, and only in the
// gutter — the student's words are always drawn at full strength (a veil
// over seen blocks was tried and made the note hard to read): a block with
// a reply carries a filled mark, accent until you have looked at it. Nothing else is on
// screen until asked: Ctrl+Enter on an answered block opens its margin —
// the reply, its proposals (Enter accepts one; local code runs the CLI, the
// model never does), and the chat about that block; Esc closes it again,
// the cursor back where it was. Ctrl+2 opens the dashboard: every open checkbox
// across the daily notes, carried while it is alive (a box goes quiet after
// 7 days of silence, a task after 30 — agent/lifespan.py — and waits under
// "set aside"; it is never rewritten, the page being the one program that
// edits notes) and, below, what the agent has raised — suggestions with
// their evidence, observations from open passes — where Enter waves one off
// and the runner remembers that.
//
// Ctrl+F finds in today's note, as you type, in the words you see (not
// the markdown under them). Enter goes to the next match, Shift+Enter to
// the previous, both wrapping; Ctrl+Enter puts the cursor on the match with
// it selected and closes the search; Esc closes it on the match, Shift+Esc
// back where the cursor was.
//
// Ctrl+[ opens the sidebar: a month calendar of the daily notes. It is
// never there unless asked — the page still opens blank on today. A day's
// number is full where a note exists and faded where none does; a dot marks
// today, an outline the day in the sheet. Arrows move a day (left/right) or
// a week (up/down), Ctrl+Left/Right or PageUp/PageDown a month, Home goes
// to today; Enter (or a click) opens the day in the same sheet, editable
// like today. A day without a note opens empty and gets its file only when
// something is written. Alt+Left goes back into the sidebar, Alt+Right to
// the note with the sidebar left open, Esc or Ctrl+[ closes it. A note whose file name is not in
// the vault's own date format (older notes) is edited plainly: the runner
// cannot read it, so the agent signs do nothing there.
//
// Under the calendar, the projects that exist (the agent's
// knowledge/projects/, via `longhand-agent projects`), soonest session
// first: the tags to use, so no new ones get invented. Enter starts a
// class — `# Course #tag` on a new line at the end of today's note, the
// cursor under it; Ctrl+Enter puts just the tag at the cursor.
//
// Deadlines live in the store (`pomo deadline`); a checkbox line can stand
// for one (Bound.js). Write a checkbox that ends in a date — "due fri
// 17:00", "by monday", "📅 tomorrow" — and the date lights up as it is
// typed, its pill shown in the accent (Dates.js reads it, at once, in the
// page); leaving the line makes it the deadline, no question asked, as
// Todoist does. Backspace right as it lights up, Ctrl+D on the line, or
// Ctrl+Z after it is bound keep the date as words. Ctrl+D on a line not
// being written binds it on purpose, reschedules a bound line, or (date
// cleared) unbinds it. A list leaves for the agent only once its dates are
// bound, so the agent sees them as deadlines. A bound line
// shows its date at its end. Ticking it marks the deadline done, editing
// its words renames it, a #tag moves its project; deleting the line asks
// whether the deadline goes too — hidden, kept in history (a cut does not
// ask: it is moving). Changes made in the popup or the CLI reach the line
// when the page opens the note:
// the store wins.
Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  // On Windows and macOS the host stands in for the shell: what the page
  // says of the system, it says in that system's words there.
  readonly property bool onWindows: Sc.onWindows
  readonly property bool onMac: Sc.onMac
  // Linux without Omarchy's shell (the PySide6 host, 2026-11-29): GNOME,
  // KDE or Sway keep the keys from anywhere, and the colours are the
  // desktop's. The host says which desktop; Omarchy's shell says nothing.
  readonly property string linuxDesktop: !onWindows && !onMac ? (Quickshell.env("LONGHAND_DESKTOP") || "") : ""
  readonly property bool onLinuxDesktop: linuxDesktop !== ""
  onLinuxDesktopChanged: Sc.useDesktop(root.linuxDesktop)
  // The colours the export's other look takes: the theme shown, off
  // Omarchy (2026-11-29), or the system's under "System".
  readonly property string themeName: (root.themesHere && root.themeShown !== "system") || pal.file !== "" ? root.themeNameOf(root.themeShown) + " theme"
    : onWindows ? "Windows colours" : onMac ? "macOS colours"
    : onLinuxDesktop ? "desktop's colours" : "Omarchy theme"
  property var shell: null
  property var manifest: null

  property string windowTitle: "Page — today's note"

  // Handles for a test harness driving the page over IPC.
  readonly property alias editorItem: editor
  readonly property var setupItem: setupSheet   // the first run (tests/page)
  readonly property var modelItem: modelSheet   // the model, from Settings (tests/page)
  readonly property var notesItem: notesSheet   // the notes' folder, from Settings (tests/page)
  readonly property alias updateLineItem: updateLine   // the line under the date (tests/page)
  readonly property var whatsNewItem: whatsNewCard   // what's new (tests/page)
  readonly property alias noteBarItem: noteBar        // the note's scroll bar (tests/page)
  readonly property alias contentItemRef: content
  readonly property alias padPanel: panel           // the pad's layer (tests/page: padBox)
  // Lazy sheet/pane handles (built on first open by their Loaders below).
  readonly property var dash: dashLoader.item
  readonly property var settingsSheet: settingsSheetLoader.item
  readonly property var notebookSheet: notebookSheetLoader.item
  readonly property var autonomySheet: autonomySheetLoader.item
  readonly property var modelSheet: modelSheetLoader.item
  readonly property var notesSheet: notesSheetLoader.item
  readonly property var fallbackSheet: fallbackSheetLoader.item
  readonly property var checkinSheet: checkinSheetLoader.item
  readonly property var searchSheet: searchSheetLoader.item
  readonly property var themeSheet: themeSheetLoader.item
  readonly property var keysSheet: keysSheetLoader.item
  readonly property var switcherBox: switcherLoader.item
  readonly property var whatsNewCard: whatsNewLoader.item
  readonly property var taskCard: taskCardLoader.item
  readonly property var setupSheet: setupSheetLoader.item
  readonly property var exportSheet: exportSheetLoader.item
  readonly property var pdfPane: pdfPaneLoader.item
  readonly property var sidebar: sidebarLoader.item
  readonly property var margin: marginLoader.item
  readonly property var dayPane: dayPaneLoader.item
  // A loaded sheet's own function, asked for a moment later, only if the
  // sheet is still there then: one closed before is gone, and since Qt 6.10
  // Qt.callLater on a function of what was destroyed dies on Windows and
  // macOS (Later.qml, 2026-12-07). These are the page's, which stays.
  function focusSettingsSheet() { if (root.settingsSheet) root.settingsSheet.focusActive() }
  function focusSetupKeys(which) { var s = root[which]; if (s && s.setupRef) s.setupRef.focusKeys() }
  function releaseSetupHold() { if (!root.setupSheet || !root.setupSheet.shown) root.setupHeld = false }
  property bool setupHeld: false
  // The first run's sheet is up: with no config yet, and still once it is
  // written while the keys' question is asked or `setup write` runs. The
  // header's doors, the update line and the held Ctrl's strip wait for it
  // (2026-12-09: they went by needsSetup alone, and showed around the
  // sheet, clickable, for its last question).
  readonly property bool inSetup: svc.needsSetup || (!!root.setupSheet && root.setupSheet.shown)
  property bool sidebarLoaded: false
  property bool marginLoaded: false
  property bool dayPaneLoaded: false
  property bool pdfPaneLoaded: false
  property bool modelSheetSeen: false
  property bool notesSheetSeen: false
  property bool fallbackSheetSeen: false
  readonly property bool modelChosen: svc.agentModel  // a model chosen: not "none" (Settings' model row)

  // The vault's notes and pictures, as paths (Links.js): read when a note
  // first needs them — a picture or a link in it — and read again on a
  // fresh open. One `find`, a few thousand short strings; dropped on close.
  property var vaultIndex: null
  property int vaultIndexVersion: 0
  property double vaultIndexAt: 0     // when it was read (ms): the switcher reads it again when it is old
  readonly property bool vaultIndexReading: indexProc.running
  property var missedNames: ({})      // names not found, each read again once
  Timer { id: reindexTimer; interval: 1200; onTriggered: { root.vaultIndex = null; root.needIndex() } }
  readonly property string pageFsPy: Links.fromFileUrl(Qt.resolvedUrl("page_fs.py").toString())
  function needIndex() {
    if (root.vaultIndex !== null || indexProc.running || !svc.configured) return
    indexProc.command = ["python3", root.pageFsPy, "index", svc.config.vault]
    indexProc.running = true
  }
  // The names again when those read are older than a few seconds: a note
  // made or filed since the page opened is found by Ctrl+O. The old ones
  // stand until the new are read, so nothing empties under the keys.
  function freshIndex() {
    if (root.vaultIndex === null) { root.needIndex(); return }
    if (indexProc.running || !svc.configured || Date.now() - root.vaultIndexAt < 5000) return
    indexProc.command = ["python3", root.pageFsPy, "index", svc.config.vault]
    indexProc.running = true
  }
  // Following links (docs/files.md, 2026-10-27). Where it leads: a day's
  // note opens as a day, a note of the agent's to read, any other note in
  // the sheet; a file that is not a note opens in its own application, a
  // web address in the browser. Every jump is remembered, so the way back
  // (and on again) returns to the place, the cursor where it was.
  property var backStack: []
  property var foreStack: []
  property var pendingLink: null       // { heading, block }: where to land once the note is read
  function linkKnown(l) {
    if (l.kind === "cite") return l.keys.every(function (k) { return root.citeKnown(k.key) })
    if (l.url || l.target === "") return true
    if (root.vaultIndex === null) { root.needIndex(); return true }
    return Links.resolve(root.vaultIndex, l.target, root.noteRel, l.kind !== "md") !== ""
  }
  // A place in a note is its line, by its words (2026-11-28, the
  // navigation pass): a count of characters, kept until then, landed on
  // another line once anything was written above it. With it, where the
  // view was scrolled and the project the day was narrowed to.
  function placeNow() {
    var shown = svc.ready && root.pdfRel === ""
    var i = shown ? root.lineIndexAt(editor.cursorPosition) : -1
    var r = i >= 0 ? editor.rows[i] : null
    return { stem: svc.noteDate, file: svc.filePath, readOnly: svc.readOnly, at: editor.cursorPosition, pdf: root.pdfRel,
             dash: root.dashOpen, line: r ? i : -1, words: r ? r.raw : "", col: r ? editor.cursorPosition - r.start : 0,
             y: shown ? flick.contentY : 0, focus: shown ? editor.focusTag : "" }
  }
  // One note, other lines, are two places: a jump inside a note (a
  // heading's link, a task of the day's) is gone back from too.
  function samePlace(a, b) {
    if (a.beside || b.beside) return !!a.beside && !!b.beside && a.beside.rel === b.beside.rel
    return a.stem === b.stem && a.file === b.file && (a.pdf || "") === (b.pdf || "") && !!a.dash === !!b.dash
      && (a.pdf || a.dash || a.line === b.line)
  }
  // A line by its words: where it was, else the nearest one holding them.
  function lineByWords(raw, hint) {
    var rows = editor.rows
    if (hint >= 0 && hint < rows.length && rows[hint].raw === raw) return rows[hint]
    for (var d = 1; d < rows.length; d++) {
      if (hint - d >= 0 && hint - d < rows.length && rows[hint - d].raw === raw) return rows[hint - d]
      if (hint + d >= 0 && hint + d < rows.length && rows[hint + d].raw === raw) return rows[hint + d]
    }
    return null
  }
  // A file or paper of the vault that is not among its names: moved or
  // deleted since it was a place (a day is always a place, written or not).
  function placeGone(place) {
    var rel = place.beside ? place.beside.rel : place.pdf || (place.stem === "" ? place.file : "")
    if (!rel || root.vaultIndex === null || Links.isAbs(rel) || !/\.(md|pdf)$/i.test(rel)) return false
    return !root.vaultIndex.all[rel]
  }
  // A step in the middle's history (docs/keys-proposal.md slice 4,
  // 2026-10-28): where the middle was is remembered before it moves, from
  // whichever way it moves (openNote, openFile, openPdf, toggleDash, a
  // link). One step per thing done: a move made of several (the dashboard
  // closing to go to a line on another day) is remembered once, as it was
  // before the first. Never while going back or on, nor before a note is
  // shown.
  property bool travelling: false
  property bool stepNoted: false
  function remember() {
    if (root.travelling || root.stepNoted || (!svc.ready && root.pdfRel === "")) return
    var here = root.placeNow()
    var last = root.backStack[root.backStack.length - 1]
    if (!last || !root.samePlace(last, here)) root.backStack = root.backStack.concat([here]).slice(-50)
    root.foreStack = []
    // The first few jumps of a run say the way back under the page (3A).
    if (root.backHints < 3) {
      root.backHints++
      var said = root.placeLabel(here)
      Qt.callLater(function () { root.showHint(root.keyName("linkBack") + " goes back to " + said) })
    }
    root.stepNoted = true
    Qt.callLater(function () { root.stepNoted = false })
  }
  function goTo(place) {
    // A sheet closed beside (its tab): opened again where it was, the
    // keys in it; the middle stays as it is.
    if (place.beside) {
      var b = place.beside
      root.openBeside({ kind: b.kind === "pdf" ? "paper" : "note", rel: b.rel, name: b.name, page: b.page || 0, heading: b.heading || "" })
      Qt.callLater(function () { if (root.besideSheetRef) root.besideSheetRef.takeKeys() })
      return
    }
    root.travelling = true
    if (place.pdf) { root.openPdf(place.pdf); root.travelling = false; return }
    // Off a paper onto the note under it opens nothing, yet the middle moved.
    if (root.pdfRel !== "" || place.stem !== svc.noteDate || place.file !== svc.filePath) root.middleMoves()
    if (pdfPane) pdfPane.keep()
    root.pdfRel = ""
    root.pendingLink = { at: place.at, line: place.line, words: place.words, col: place.col, y: place.y, focus: place.focus || "" }
    if (place.stem !== "") { if (place.stem === svc.noteDate) root.landOnLink(); else root.openNote(place.stem) }
    else if (place.file === svc.filePath) root.landOnLink()
    else root.openFile(place.file, place.readOnly)
    if (place.dash) { if (!root.dashOpen) root.toggleDash() }
    else root.showNote()
    root.travelling = false
  }
  // A dashboard row's line, its first link followed (Alt+Enter, as in the
  // note): a task that links its paper opens it where it was left (plan.md
  // item 15, step 3).
  // The links in a dashboard row's line (its task's, or the line a
  // deadline stands for).
  function rowLinks(row) {
    var t = !row ? null : row.task ? row.task : row.deadline ? root.taskOfAnchor(row.deadline.id) : null
    return t && t.text ? Links.inLine(t.text).filter(function (l) { return l.url !== "" || l.target !== "" }) : []
  }
  function followRowLink() {
    var row = root.taskRows[root.taskFocus]
    var t = !row ? null : row.task ? row.task : row.deadline ? root.taskOfAnchor(row.deadline.id) : null
    var links = root.rowLinks(row)
    if (links.length === 0) { root.showHint("no link in its line"); return }
    var daily = svc.configured ? String(svc.config.daily.dir).replace(/^\/+|\/+$/g, "") : ""
    root.pdfFromTagNext = t.project || ""
    root.followLink(links[0], t.date && daily !== "" ? daily + "/" + t.date + ".md" : "")
  }
  property var followAgain: null        // { link, from }: waiting for the vault's names, read again
  function followLink(l, from, retried) {
    if (l.kind === "cite") { root.followCite(l, l.col); return }
    root.used("link", l.url ? "web" : l.kind)
    if (l.url) { Qt.openUrlExternally(l.url); return }
    // In this note ([[#Heading]], [[#^block]]): a step back is kept to here.
    if (l.target === "") {
      root.remember()
      var own = l.heading.charAt(0) === "^"
      root.pendingLink = { heading: own ? "" : l.heading, block: own ? l.heading.substring(1) : "" }
      root.landOnLink()
      return
    }
    // Followed once the names are read (indexProc), not dropped.
    if (root.vaultIndex === null) { root.followAgain = { link: l, from: from || "" }; root.needIndex(); root.showHint("reading the vault's names…"); return }
    var rel = Links.resolve(root.vaultIndex, l.target, from || root.noteRel, l.kind !== "md")
    if (rel === "" && !retried) {
      root.followAgain = { link: l, from: from || "" }
      root.vaultIndex = null
      root.needIndex()
      return
    }
    if (rel === "") { root.showHint("no note “" + l.target + "” in the vault"); return }
    if (/\.pdf$/i.test(rel)) {
      // [[paper.pdf#page=12|p. 12]], as every mark in a reading note links
      // its page: opened there (2026-11-27: the page was left out), in its
      // tab when it has one.
      var pm = /^page=(\d+)$/.exec(l.heading)
      root.openPdf(rel, pm ? { page: parseInt(pm[1]) } : null)
      return
    }
    if (!/\.md$/i.test(rel)) { Qt.openUrlExternally(Links.fileUrl(svc.config.vault + "/" + rel)); return }
    var heading = l.heading.charAt(0) === "^" ? "" : l.heading
    var block = l.heading.charAt(0) === "^" ? l.heading.substring(1) : ""
    if (root.toTab(rel, { heading: heading, block: block })) return
    root.remember()
    var daily = String(svc.config.daily.dir).replace(/^\/+|\/+$/g, "")
    var stem = rel.replace(/^.*\//, "").replace(/\.md$/i, "")
    root.pendingLink = { heading: heading, block: block }
    if (rel === daily + "/" + stem + ".md" && Days.parse(stem, svc.dailyFormat())) {
      if (stem === svc.noteDate) root.landOnLink(); else root.openNote(stem)
    } else if (rel === svc.filePath) root.landOnLink()
    else root.openFile(rel, svc.agentRoot !== "" && rel.indexOf(svc.agentRoot + "/") === 0)
    root.showNote()
  }
  property int goAgain: 0              // -1 or 1: a step waiting for the vault's names, read again
  function goBack(d, retried) {
    var from = d < 0 ? root.backStack : root.foreStack
    if (from.length === 0) { root.showHint(d < 0 ? "nowhere to go back to" : "nowhere on to go"); return }
    var place = from[from.length - 1]
    // A note or paper gone from the vault is passed over, said, rather than
    // opened onto "cannot read" — once the names are read again, in case
    // it was only made since they were.
    if (root.placeGone(place)) {
      if (!retried) { root.goAgain = d; root.vaultIndex = null; root.needIndex(); return }
      if (d < 0) root.backStack = from.slice(0, -1); else root.foreStack = from.slice(0, -1)
      root.showHint("“" + Links.baseOf(place.beside ? place.beside.rel : place.pdf || place.file) + "” is no longer in the vault: passed over")
      if (from.length > 1) root.goBack(d, true)
      return
    }
    // Back to a sheet closed beside reopens its tab: the middle did not
    // move, so there is nothing on to go to.
    if (place.beside) { if (d < 0) root.backStack = from.slice(0, -1); else root.foreStack = from.slice(0, -1) }
    else if (d < 0) { root.backStack = from.slice(0, -1); root.foreStack = root.foreStack.concat([root.placeNow()]) }
    else { root.foreStack = from.slice(0, -1); root.backStack = root.backStack.concat([root.placeNow()]) }
    root.used("link", d < 0 ? "back" : "forward")
    root.goTo(place)
  }
  // The note read: to the heading, the block or the place the link meant.
  function landOnLink() {
    var p = root.pendingLink
    if (!p || !svc.ready) return
    root.pendingLink = null
    var rows = editor.rows
    if (p.at !== undefined) {
      // Back to a place: the project the day was narrowed to, the line by
      // its words, and the view as it was when that line is where it was.
      if (p.focus !== undefined && editor.focusTag !== p.focus) { editor.focusTag = p.focus; root.scheduleRepaint() }
      var back = p.words !== undefined && p.line >= 0 ? root.lineByWords(p.words, p.line) : null
      editor.setCursor(back ? back.start + Math.min(p.col, back.raw.length) : Math.min(p.at, editor.length), true)
      if (back && back === editor.rows[p.line] && p.y !== undefined) {
        var y = p.y
        Qt.callLater(function () { flick.contentY = Math.max(0, Math.min(y, flick.contentHeight - flick.height)); flick.keepCursor() })
      }
      return
    }
    var r = Links.headingRow(rows, p.heading || "")
    if (!r && p.block) {
      var re = new RegExp("\\s\\^" + p.block.replace(/[^\w-]/g, "") + "\\s*$")
      for (var i = 0; i < rows.length && !r; i++) if (re.test(rows[i].raw)) r = rows[i]
    }
    if (r) {
      editor.setCursor(r.start + r.prefixLen, true)
      // What a link leads to is read from its top: the heading near the
      // view's top, not wherever keeping the cursor in view left it.
      var at = r.start
      Qt.callLater(function () {
        var rect = editor.rectAt(at)
        if (rect) flick.contentY = Math.max(0, Math.min(rect.y - flick.height * 0.15, flick.contentHeight - flick.height))
      })
      return
    }
    if (p.heading || p.block) root.showHint("“" + (p.heading || "^" + p.block) + "” is not in this note")
  }

  // A picture's own size, from its file's header (`file`, one call for the
  // pictures a note shows, batched), so its room is kept before it loads and
  // it is decoded no larger than it is drawn: Qt's own reading of a size is
  // the size it decoded at, not the picture's.
  property var imageSizes: ({})        // file url -> { w, h }, or { none: true } when `file` cannot tell
  property int imageSizesVersion: 0
  property var sizeQueue: []
  property var sizeAsked: ({})
  function imageSize(src) {
    var s = root.imageSizes[src]
    if (s) return s.none ? null : s
    if (!root.sizeAsked[src] && root.sizeQueue.indexOf(src) < 0) { root.sizeQueue = root.sizeQueue.concat([src]); sizeTimer.restart() }
    return null
  }
  function sizeUnknown(src) { var s = root.imageSizes[src]; return !!s && !!s.none }
  function probeSizes() {
    if (sizeProc.running || root.sizeQueue.length === 0) return
    var batch = root.sizeQueue.slice(0, 200)
    root.sizeQueue = root.sizeQueue.slice(200)
    for (var i = 0; i < batch.length; i++) root.sizeAsked[batch[i]] = true
    sizeProc.batch = batch
    sizeProc.command = ["python3", root.pageFsPy, "sizes"].concat(batch.map(Links.fromFileUrl))
    sizeProc.running = true
  }
  Process {
    id: sizeProc
    property var batch: []
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = String(text).split("\n")
        var sizes = {}
        for (var k in root.imageSizes) sizes[k] = root.imageSizes[k]
        for (var i = 0; i < sizeProc.batch.length; i++) {
          // The last "W x H" on the line: a JPEG's "density 1x1" comes first.
          var all = (lines[i] || "").match(/(\d+)\s*x\s*(\d+)/g)
          var m = all ? all[all.length - 1].match(/(\d+)\s*x\s*(\d+)/) : null
          sizes[sizeProc.batch[i]] = m && +m[1] > 0 && +m[2] > 0 ? { w: +m[1], h: +m[2] } : { none: true }
        }
        root.imageSizes = sizes
        root.imageSizesVersion++
        if (root.sizeQueue.length > 0) Qt.callLater(root.probeSizes)
      }
    }
  }

  // A picture's file url, "" when the vault has none such, "?" while the
  // index is still being read.
  function resolveImage(target, wiki) {
    if (!svc.configured) return ""
    if (root.vaultIndex === null) { root.needIndex(); return "?" }
    var rel = Links.resolve(root.vaultIndex, target, root.noteRel, wiki)
    // Not among the names read: they are read again, a moment later (a
    // picture added since the page opened) — once for each name missed, so
    // a name that is truly missing does not keep the vault being read.
    if (rel === "") {
      if (!root.missedNames[target]) { var m = root.missedNames; m[target] = true; root.missedNames = m; reindexTimer.restart() }
      return ""
    }
    return Links.fileUrl(svc.config.vault + "/" + rel)
  }
  readonly property var sidebarItem: sidebar
  readonly property var pdfItem: pdfPane
  readonly property alias contentItem: content    // what is drawn, for tests to photograph
  readonly property alias noteService: svc
  readonly property alias whenInput: whenField
  readonly property alias projectNameInput: nameField
  readonly property alias searchInput: searchField
  readonly property alias palette: pal
  // For the sheets that live in files of their own (tools/extract_sheet.py).
  readonly property alias sheetItem: sheet
  readonly property alias agentState: agent
  readonly property alias sectionsProcess: sectionsProc
  readonly property var notebookSheetItem: notebookSheet
  readonly property var settingsSheetItem: settingsSheet
  readonly property var themeSheetItem: themeSheet   // its sample note (tests/page)
  readonly property var dashItem: dash
  readonly property var marginItem: margin
  readonly property var dayPaneItem: dayPane
  readonly property alias paper: paperPart
  readonly property alias readToday: readTodayPart
  property bool overlayOpen: false
  property bool windowOpen: false
  // The overlay is a pad (2026-12-10, Pedro: "a notepad that sits by the
  // side of your desk"): tall and narrow in the screen's bottom-right
  // corner, sliding in from the edge, nothing dimmed, so the paper or page
  // beside it stays readable. At most 760 px tall: on a laptop it is
  // nearly the screen's height, on a 27" monitor still a pad and not a
  // strip (sketches in the project's notepad/ folder, version A2). It
  // holds the note and nothing else: what opens anything more (the
  // sidebar, the chat, the dashboard, settings, a paper, a tab) moves the
  // sheet to the window first (padElsewhere).
  readonly property bool pad: overlayOpen
  readonly property int padGap: Style.space(10)
  readonly property int padWidth: Style.space(430)
  readonly property int padHeight: {
    var h = panel.screen ? panel.screen.height : 0
    var cap = Style.space(760)
    return h > 0 ? Math.max(Style.space(320), Math.min(cap, h - Style.space(56))) : cap
  }
  // Off Hyprland, where a program may not place its windows (GNOME, KDE,
  // Sway), the overlay still covers the screen (shim PanelWindow): the pad
  // is drawn in its corner, the rest lightly dimmed.
  readonly property bool padInScreen: root.overlayOpen && panel.width > root.padWidth + root.padGap * 2 + 1
  // Put away, it slides back out before it goes (close); `opened` is
  // false meanwhile, so the key pressed again brings it back.
  property bool padLeaving: false
  property real padShift: 0
  readonly property bool opened: overlayOpen && !padLeaving   // what the shell's toggle asks
  // What is more than the note: shown, it is the window's, not the pad's.
  // The tabs beside the note are kept, only not shown in the pad (besideOn).
  readonly property bool beyondNote: root.sidebarOpen || root.marginOpen || root.dayOpen || root.dashOpen
    || root.settingsOpen || root.keysOpen || root.pdfShown || root.exportOpen || root.addOpen
    || root.switcherOpen || root.whatsNewOpen || root.peek !== null
  // Asked for in the pad (its key, a click on a link, the header's word),
  // the sheet goes to the window first, as F11 takes it, and what was
  // asked for opens there, the keys where they went (togglePin).
  function padElsewhere() {
    if (!root.overlayOpen || root.pinning || !root.beyondNote) return
    root.togglePin()
  }
  onBeyondNoteChanged: if (root.beyondNote && root.overlayOpen) Qt.callLater(root.padElsewhere)
  readonly property bool showing: overlayOpen || windowOpen
  // The window in full screen (a Mac's Window menu says Exit, not Enter).
  readonly property bool windowFullScreen: windowOpen && win.visibility === Window.FullScreen
  readonly property bool alongside: !overlayOpen      // where the sheet is drawn
  // The window in front, with the keys (read through the content's
  // attached Window, as `content` does: Quickshell's FloatingWindow has no
  // `active` of its own).
  readonly property bool windowActive: windowOpen && !overlayOpen && content.Window.active

  // The shell's palette, or, on Omarchy with a theme kept for Longhand
  // alone (pal.own, 2026-12-05), that theme's: the page's own ground, ink,
  // hairline, scrim and fills, so nothing on the page is Omarchy's colour.
  readonly property color background: pal.own ? pal.background : Commons.Color.menu.background
  // Text at the contrast the theme chose. It was softened a fifth of the way
  // back toward the background on 2026-10-15, to fight a heaviness that
  // turned out to be the font *cut*, not the contrast (see `fontStyle`);
  // against a genuine Regular the softening only cost legibility.
  readonly property color foreground: pal.own ? pal.foreground : Commons.Color.menu.text
  readonly property color border: pal.own ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16) : Commons.Color.menu.border
  readonly property color scrim: pal.own ? Qt.rgba(root.background.r, root.background.g, root.background.b, 0.5) : Commons.Color.menu.scrim
  // A row picked and a row under the pointer: the shell's fills, worked out
  // from the page's own ink when the page has a theme of its own (the
  // shell's are made from Omarchy's ink, and vanish on another paper).
  readonly property color selectedFill: !pal.own ? Style.selectedFill
    : typeof Style.selectedFillFor === "function" ? Style.selectedFillFor(root.foreground, pal.accent, pal.red)
    : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.18)
  readonly property color hoverFill: !pal.own ? Style.hoverFill
    : typeof Style.hoverFillFor === "function" ? Style.hoverFillFor(root.foreground, pal.accent, pal.red)
    : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
  // The Omarchy theme's palette, by role (ThemeColors.qml): secondary and faint
  // text in the theme's own tuned greys, headings and marks in its colours.
  readonly property color accent: pal.accentText
  readonly property color dim: pal.dim
  readonly property color faint: pal.faint
  readonly property color urgent: pal.redText
  readonly property color magenta: pal.magentaText   // private things' lock
  // The overlay's cards (the sheet, the side panes, the lists): a quiet
  // hairline, none in the window. The theme's border, on all three at once,
  // left the focus frame (frameSpec) hard to tell from the rest; now only
  // the pane with the keys is lit (2026-11-27, the shape pass).
  readonly property var cardSpec: root.alongside ? Border.none()
    : Border.flat(Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16), 1)
  // The page's one face: the note, the chrome, the chat. The page drew in
  // the shell's monospace until 2026-10-15, then in iA Writer Quattro S, a
  // face for writing; since 2026-11-19 in a face for reading, Adwaita Sans
  // (Inter's design, shipped with GNOME): proportional, a tall x-height, the
  // kind of face Claude's and Obsidian's interfaces read in. Quattro's
  // near-even widths gave the chat pane 44 characters a line. `font` in the
  // config names another; otherwise the first of these the machine has.
  // Fenced code and frontmatter keep a monospace, where columns mean
  // something — the editor already draws those rows apart.
  //
  // Adwaita Sans comes with the page (fonts/, 2026-11-27), so the page reads
  // the same on every machine: Windows drew it in Segoe UI Variable, which
  // has no italic of its own. A machine that has the face installed (GNOME,
  // Omarchy) uses its own; the page's is loaded only where there is none.
  // The page's are fixed cuts, made from GNOME's variable files
  // (tools/font-cuts.py): Windows' font engine names a variable font's cuts
  // "Text Bold" and the like, and a heading asking for "Bold" by name got
  // the Regular.
  //
  // Loaded as the face is first asked for, before anything is laid out in
  // it: loaded after, every text the page had drawn changed face under its
  // own layout (binding loops in the fields' heights).
  readonly property bool bundledFace: Qt.fontFamilies().indexOf("Adwaita Sans") < 0
  function loadOwnFace() {
    if (!root.bundledFace || Qt.fontFamilies().indexOf("Adwaita Sans") >= 0) return
    var cuts = ["Regular", "Italic", "SemiBold", "SemiBoldItalic", "Bold", "BoldItalic"]
    // A FontLoader reads a local file there and then; kept, as the page's.
    for (var i = 0; i < cuts.length; i++)
      Qt.createQmlObject("import QtQuick; FontLoader { source: \"" + Qt.resolvedUrl("fonts/AdwaitaSans-" + cuts[i] + ".ttf") + "\" }", root)
  }
  // "System" (2026-12-05, Settings' font lists): the face the desktop draws
  // in, followed as it changes, for whoever wants the page to match it. On
  // Omarchy that is the one font `omarchy font set` chooses: it rewrites
  // fontconfig's `monospace`, which the shell draws in, and restarts the
  // shell (and the page with it). On a Mac, San Francisco, which no list of
  // families names; Segoe UI Variable on Windows, which has no setting for
  // it; another Linux desktop's own (Qt's application font, from GNOME's
  // or KDE's settings). For code, the shell's monospace: SF Mono or Menlo,
  // Cascadia Mono or Consolas, fontconfig's `monospace` on other desktops.
  readonly property string systemFace: root.inShell ? Style.font.family
    : root.onWindows ? (Qt.fontFamilies().indexOf("Segoe UI Variable Text") >= 0 ? "Segoe UI Variable Text" : "Segoe UI")
    : Qt.application.font.family
  readonly property string systemCodeFace: root.onLinuxDesktop ? "monospace" : Style.font.family
  // What they draw in, by name, for the settings to say: an alias
  // ("monospace") or a hidden face (".AppleSystemUIFont") is no name.
  Text { id: systemProbe; visible: false; text: "a"; font.family: root.systemFace }
  Text { id: systemCodeProbe; visible: false; text: "a"; font.family: root.systemCodeFace }
  function faceName(face, probe) {
    if (root.inShell && face === Style.font.family && Style.font.resolvedFamily && Style.font.resolvedFamily !== face) return Style.font.resolvedFamily
    var drawn = String(probe.fontInfo.family || face)
    return /^\./.test(drawn) || /^\./.test(face) ? "San Francisco" : drawn
  }
  readonly property string systemFaceName: root.faceName(root.systemFace, systemProbe)
  readonly property string systemCodeFaceName: root.faceName(root.systemCodeFace, systemCodeProbe)
  // A face as chosen: "system" is whatever the desktop's is now.
  function chosenFace(face, system) { return face === Faces.SYSTEM ? system : face }
  // The face chosen in Settings (settings.json), then config.json's.
  readonly property var proseChoices: [String(root.settingsData.font || ""), svc.pageFont, "Adwaita Sans", "Inter", "Noto Sans", "Segoe UI Variable Text", "Segoe UI", "iA Writer Quattro S", Style.font.family]
  readonly property string fontFamily: {
    root.loadOwnFace()
    var have = Qt.fontFamilies()
    for (var i = 0; i < root.proseChoices.length; i++) {
      if (root.proseChoices[i] === Faces.SYSTEM) return root.systemFace
      if (root.proseChoices[i] !== "" && have.indexOf(root.proseChoices[i]) >= 0) return root.proseChoices[i]
    }
    return Style.font.family
  }
  // The cut of the prose face. The iA Writer families ship with every style
  // declaring the same weight, so asking for a normal weight hands back the
  // Bold file: the page came out uniformly heavy, and `**bold**` had nowhere
  // heavier to go. Naming the style picks the real Regular. Only for them
  // (2026-11-27): a face named "Regular" keeps to that one cut, so `*a*`
  // and `**a**` in Adwaita Sans were the Regular slanted and thickened by
  // Qt, not its own Italic and Bold (seen on Windows and on Linux).
  readonly property string fontStyle: /^iA Writer/.test(root.fontFamily) ? "Regular" : ""

  readonly property string codeFamily: {
    var have = Qt.fontFamilies()
    var chosen = String(root.settingsData.codeFont || "")
    if (chosen === Faces.SYSTEM) return root.systemCodeFace
    if (chosen !== "" && have.indexOf(chosen) >= 0) return chosen
    if (svc.pageCodeFont === Faces.SYSTEM) return root.systemCodeFace
    if (svc.pageCodeFont !== "" && have.indexOf(svc.pageCodeFont) >= 0) return svc.pageCodeFont
    return root.systemCodeFace
  }
  // One size for the whole page, like a browser's zoom: text, spacing,
  // margins, the panel. The base is the shell's own type scale (which
  // follows the theme's font base-size), so the page sits with the rest of
  // the desktop; Ctrl+= / Ctrl+- / Ctrl+0 step it and the step is kept in
  // ~/.local/state/longhand/page.json.
  readonly property var zoomSteps: [0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2]
  property real zoom: 1
  function sp(n) { return Math.max(1, Math.round(Style.spaceReal(n) * root.zoom)) }
  function fs(n) { return Math.max(1, Math.round(n * root.zoom)) }
  readonly property int textSize: root.fs(Style.font.title)

  // The conversations' rhythm (2026-11-19, chat readability,
  // docs/explorations/chat-readability/): a little smaller than the note,
  // so a 620 px pane holds about 60 characters a line, at 1.6 leading with
  // a paragraph's space between paragraphs — what Claude's chat reads at.
  // Qt's markdown gave 1.2 and no space between paragraphs at all (Chat.js).
  // The page's leading, in ems: the note's prose (NoteEditor.leading) and
  // the chat's (2026-11-19). 1.5 and 1.6 were rendered on a class note:
  // a face with Adwaita's tall x-height, light on a dark ground, at a
  // measure in the 70s wants the top of the usual 1.5–1.6, and one number
  // for the whole page keeps the note and its chat in one rhythm.
  readonly property real leading: 1.6
  readonly property int chatSize: Math.round(root.textSize * 0.9)
  // Qt's rich-text line-height is a share of the font's own line, not of
  // its size: the leading in ems is asked for in the face's terms.
  FontMetrics { id: chatMetrics; font.family: root.fontFamily; font.pixelSize: root.chatSize }
  readonly property int chatLeading: chatMetrics.height > 0 ? Math.round(100 * root.leading * root.chatSize / chatMetrics.height) : 130
  readonly property int chatGap: Math.round(root.chatSize * 0.7)          // after a paragraph
  readonly property int chatTurnGap: Math.round(root.chatSize * 1.8)      // between turns

  // The measure: a line of text holds at most `measureChars` characters.
  // 72 until 2026-11-30, the top of the reading length books settle on
  // (45–75); 80 since, as notes are lists more than prose: a bullet's
  // indent spends the line, and beside Obsidian's and Notion's (about 85,
  // in 16 px type) the page read as narrow. It is counted in the
  // page's own type, so it follows the zoom and the font: zoomed in, the
  // column widens with the letters and still holds 80; zoomed out, the
  // space beside it grows, never the lines. A window narrower than the
  // measure just wraps. The same in the window and on the overlay.
  readonly property int measureChars: 80
  FontMetrics { id: bodyMetrics; font.family: root.fontFamily; font.styleName: root.fontStyle; font.pixelSize: root.textSize }
  // One character of this face, as prose spends them: measured on ordinary
  // sentences, spaces and punctuation and capitals included, because that
  // is what "80 characters a line" counts. Until 2026-11-19 it was the
  // lowercase alphabet: right for a monospace, and near enough for Quattro,
  // but in a proportional sans a line of real prose then held about 80 —
  // past the 45–75 the eye likes. English and German, the languages the
  // notes are written in most; for a monospace this is still exactly the
  // advance. Qt's own averageCharacterWidth over-counts, weighing capitals
  // the same as letters nobody types as often.
  readonly property string measureSample: "The point that stuck was that neither is more valid on its own: it depends on "
    + "the claim you want to make. Die Daten sind reich, aber die Route war fest, also wählten die Fahrer nie, wohin sie fuhren."
  readonly property real chWidth: {
    // Reading the metrics' own font first is what makes this a binding:
    // advanceWidth is a method call, so without it QML sees no dependency
    // and the measure would stop following the zoom and the face.
    var px = bodyMetrics.font.pixelSize, fam = bodyMetrics.font.family
    return px > 0 && fam !== "" ? bodyMetrics.advanceWidth(root.measureSample) / root.measureSample.length : 1
  }
  readonly property int measure: Math.round(root.chWidth * root.measureChars)
  // The overlay's sheet has a border, inside which the padding starts:
  // without it the overlay held 71½ characters, and a line of 72 wrapped
  // there and not in the window (found by run.py --overlay, 2026-10-25).
  readonly property int sheetFor: root.measure + 2 * root.sheetPadding
    + Math.ceil(Border.left(root.cardSpec) + Border.right(root.cardSpec))
  // Where the note sits: one rule for both shapes, both sides and every
  // view in the middle (Layout.js, 2026-11-25). The note is centred in the
  // room the panes leave, as the dashboard and the lists already were. From
  // 2026-10-24 it was centred in the window instead, so with the agent's
  // pane open it sat beside the chat with an empty strip on its other side.
  // A pane opening slides it (`sheet`'s x).
  readonly property int sheetMargin: root.sp(28)
  // The focus frame's border: Hyprland's active border as the theme gives
  // it, at the width of Hyprland's (2 px, or the shell's spacing).
  readonly property var frameSpec: {
    var g = Border.resolvedGradient(pal.activeBorder, root.accent, 1)
    var spec = Border.flat(g.colors.length > 0 ? g.colors[0] : root.accent, Math.max(2, Style.space(2)))
    if (g.enabled) spec.gradient = g
    return spec
  }
  // What is kept clear at the window's edges: nothing in the window, the
  // overlay's margin on the overlay. The side panes stand against it.
  readonly property int edge: root.alongside || root.pad ? 0 : root.sheetMargin
  // One at a time (Layout.paneRange), the middle keeps its own width: the
  // chat is drawn over it, or waits in a strip at the window's edge.
  readonly property int rightSpace: !((root.marginOpen && !root.wideOpen) || root.dayBesideNote) ? 0
    : root.paneAlone ? (root.paneTucked ? root.paneStrip : 0) : root.marginWidth + root.marginGap
  // A PDF is not prose: its lines are its own, so it is given more than the
  // note's measure (2026-11-15: in the note's column a paper's text was
  // too small to read), up to the room the window has.
  readonly property int pdfFor: Math.round(root.sheetFor * 1.8)
  // With a sheet beside it (2A), the note and it are centred together.
  readonly property var notePlace: root.besidePlace && !root.besidePlace.alone ? { x: root.besidePlace.noteX, width: root.besidePlace.noteW }
    : Layout.note(content.width, root.pdfShown ? root.pdfFor : root.sheetFor, root.edge, root.sideSpace, root.rightSpace)
  readonly property int sheetWidth: root.notePlace.width
  readonly property int sheetX: root.notePlace.x
  // The dashboard and the keys sheet are lists, so they take the width the
  // sheet does not use — but never the sidebar's, drawn beside them.
  readonly property bool wideOpen: root.dashOpen || root.keysOpen || root.settingsOpen
  readonly property int wideX: root.sideSpace + (root.alongside ? 0 : root.sheetMargin)
  readonly property int wideWidth: (root.alongside ? content.width : content.width - root.sheetMargin * 2) - root.sideSpace
  readonly property int sheetPadding: alongside || pad ? root.sp(28) : root.sp(44)
  readonly property int marginGap: root.sp(18)
  readonly property int gutter: root.sp(18)
  // The right pane beside the note: takes the room the note leaves, up to
  // 440 px, never dropping the note below 340 px (returns 0 on ultra-narrow
  // windows so the "too narrow" guard works instead of crushing the editor).
  // Below ~970 px (when both side panes would squeeze the note under 420 px),
  // side panes are mutually exclusive via `ensureRoomFor`.
  readonly property bool canBothPanes: Layout.bothFit(content.width, root.edge, root.sidebarWidth + root.marginGap, root.sp(300) + root.marginGap, root.sp(420))
  // The sidebar widening for a project's view can leave no room for both
  // panes with the window's width unchanged: the pane not in use makes
  // room, as when the window narrows (2026-11-28).
  onCanBothPanesChanged: if (!root.canBothPanes && root.sidebarOpen && root.rightView !== "") root.ensureRoomFor(root.here === "left" ? "left" : "right")
  // Today's width, before any is remembered: what the note leaves, 300 to
  // 440 px (Layout.rightPane).
  readonly property int paneReading: Layout.rightPane(content.width, root.edge, root.sheetFor,
    root.canBothPanes ? root.sideSpace : 0, root.marginGap, root.sp(300), root.sp(440), root.sp(340))

  // ------------------------------------------------ the agent's pane, sized by hand
  // (docs/explorations/chat-width, 2026-11-22.) Three ways, all kept: drag
  // its edge, nudge it (Alt+Shift+←/→), flip between two remembered splits
  // (Alt+Z): *reading*, the middle wide, and *discussing*, the chat wide.
  // A drag or a nudge moves the split you are in. Each screen width keeps
  // its own two splits, beside a paper apart from beside a note
  // (pane-widths.json). Nothing changes place: only the edge moves.
  readonly property string paneKind: root.pdfShown ? "paper" : "note"
  // The overlay keeps its own, apart from the window's: a split made over a
  // whole screen does not suit a window tiled beside slides (2026-11-27).
  readonly property string paneScreen: (root.alongside ? "" : "overlay ") + String(Math.round(panel.screen ? panel.screen.width : content.width))
  property var paneWidths: ({})         // screen width → kind → { at, reading, discussing }
  readonly property var paneSaved: {
    var s = root.paneWidths[root.paneScreen]
    return s && s[root.paneKind] ? s[root.paneKind] : ({})
  }
  readonly property string paneSplit: root.paneSaved.at === "discussing" ? "discussing" : "reading"
  // The chat's measure: an answer's line, about 70 characters of its type.
  readonly property int chatMeasure: root.sp(580)
  readonly property int railGap: root.sp(28)
  readonly property int railWidth: root.sp(240)
  readonly property int paneStrip: root.sp(30)
  // A paper's floor: the column where its body text is still about 11 px
  // (Layout.paperFloor, from the words' usual height), the sheet's padding
  // with it. A note's: the least it narrows to beside both panes.
  readonly property int paperFloor: Layout.paperFloor(pdfPane && pdfPane.read ? pdfPane.read.span : null, 612, root.fs(11), 2 * root.sheetPadding)
  readonly property var paneOpts: ({
    room: content.width - 2 * root.edge - (root.canBothPanes ? root.sideSpace : 0) - root.marginGap,
    min: root.sp(300),
    // The most the chat can use: its measure and its padding, and beside a
    // paper the rail of the words it quotes.
    ceiling: root.chatMeasure + 2 * root.sp(24) + (root.paneKind === "paper" ? root.railGap + root.railWidth : 0),
    // A note's least is today's (Layout.rightPane's 340): prose rewraps.
    floor: root.paneKind === "paper" ? root.paperFloor : root.sp(340),
    hardFloor: root.paneKind === "paper" ? root.sp(360) : root.sp(340),
    reading: root.paneReading
  })
  // The middle's floor and the pane's least do not fit side by side: the
  // two show one at a time, Alt+Z between them.
  readonly property bool paneAlone: Layout.paneRange(root.paneOpts).alone
  property bool paneTucked: false       // one at a time, the middle shown
  property int paneSeen: 0              // the day's turns when the chat was tucked away
  onPaneTuckedChanged: if (root.paneTucked) root.paneSeen = root.dayTurns.length
  property int paneLive: 0              // while the edge is dragged
  readonly property int marginWidth: root.paneAlone ? Math.max(0, root.paneOpts.room - root.paneStrip)
    : root.paneLive > 0 ? root.paneLive
    : Layout.paneWidth(root.paneOpts, root.paneSplit, root.paneSaved[root.paneSplit] || 0)
  // The split's word pointed at (PaneSplit.qml): the page draws where the
  // other split would put the edge (splitPreview), at the width it keeps.
  property bool splitPeek: false
  readonly property alias splitPreviewItem: splitPreview   // for the tests
  // The header's line and its seal, for the dashboard's head to match
  // exactly: the seal never moves between the two (Dashboard.qml).
  readonly property real headLineH: header.height
  readonly property real sealSize: header.sealItem.width
  readonly property Item sealItem: header.sealItem         // for the tests (NoteHeader.qml)
  readonly property string paneOther: root.paneSplit === "reading" ? "discussing" : "reading"
  readonly property int paneOtherWidth: Layout.paneWidth(root.paneOpts, root.paneOther, root.paneSaved[root.paneOther] || 0)
  // A pane over the dashboard keeps its own width (talkWidth).
  readonly property bool paneSizable: root.rightView === "day" ? !root.dayBesideDash : root.rightView === "margin"

  function paneKeep(at, width) {
    var all = JSON.parse(JSON.stringify(root.paneWidths))
    var scr = all[root.paneScreen] = all[root.paneScreen] || {}
    var k = scr[root.paneKind] = scr[root.paneKind] || {}
    k.at = at
    if (width > 0) k[at] = Math.round(width)
    root.paneWidths = all
    paneWidthsFile.setText(JSON.stringify(all, null, 1) + "\n")
  }
  // Alt+Z, or a click on the split's word: reading ↔ discussing. One at a
  // time, the middle ↔ the chat.
  function flipPane() {
    if (root.rightView === "" || !root.paneSizable) { root.showHint("the agent's pane is not open"); return }
    root.used("pane", "flip")
    // One at a time, the side shown follows the keys (onHereChanged), and
    // there is no split: Alt+Z is the split's alone (2026-12-06, Pedro: "why
    // would we have Alt+Z and Ctrl+3 for essentially the same thing?").
    if (root.paneAlone) {
      root.showHint(root.keyName("paneLeft") + " the middle · " + root.keyName("pane3") + " the chat")
      return
    }
    root.paneKeep(root.paneSplit === "reading" ? "discussing" : "reading", 0)
  }
  // Alt+Shift+←/→: the edge by about 100 px (Omarchy's Super+−/= for a
  // window). Wider stops at the middle's floor; a drag goes further.
  function nudgePane(by) {
    if (root.rightView === "" || !root.paneSizable || root.paneAlone) return
    root.used("pane", "nudge")
    // sp() never goes under 1: the step is scaled, then given its way.
    root.paneKeep(root.paneSplit, Layout.nudge(root.paneOpts, root.marginWidth, (by < 0 ? -1 : 1) * root.sp(Math.abs(by))))
  }
  // The edge dragged to `x` in the window: the pane from there to the
  // window's edge, as far as it may go; kept when let go.
  function dragPane(x) {
    if (root.paneAlone) return
    root.paneLive = Layout.drag(root.paneOpts, content.width - root.edge - x)
  }
  function endPaneDrag() {
    if (root.paneLive <= 0) return
    root.used("pane", "drag")
    var w = root.paneLive
    root.paneKeep(root.paneSplit, w)
    root.paneLive = 0
    // Under its floor a paper's text is small: allowed by hand, and said.
    if (root.paneKind === "paper" && root.paneOpts.room - w < root.paneOpts.floor)
      root.showHint("small text · " + root.keyName("paneFlip"))
  }
  // A double click on the edge: the split back to where it starts.
  function resetPane() {
    var all = JSON.parse(JSON.stringify(root.paneWidths))
    var k = all[root.paneScreen] && all[root.paneScreen][root.paneKind]
    if (!k) return
    delete k[root.paneSplit]
    root.paneWidths = all
    paneWidthsFile.setText(JSON.stringify(all, null, 1) + "\n")
  }
  // What the split's word says on hover: its three ways.
  readonly property string paneTip: root.paneAlone
    ? root.tips([["Show the middle: the chat waits in a strip", "paneLeft"]])
    : root.tips([[root.paneSplit === "reading" ? "To discussing: the chat wide, the middle at its least" : "Back to reading: the middle wide", "paneFlip"],
                 ["Nudge the edge", "paneWider"],
                 ["Drag the edge: any width, " + root.paneSplit + " remembers it", ""]])
  // One at a time, what shows is where the keys are: the chat while they
  // are in it, the middle (the chat in its strip) otherwise.
  onPaneAloneChanged: root.paneTucked = root.paneAlone && root.here !== "right"
  function ensureRoomFor(side) {
    if (root.canBothPanes) return
    if (side === "right" && root.sidebarOpen) root.sidebarOpen = false
    else if (side === "left" && root.rightView !== "") {
      root.marginOpen = false
      root.marginFocus = -1
      root.dayOpen = false
      root.noteRoom = false
      root.closeTalk(false)
    }
  }

  // The margin beside the dashboard, while a proposal is talked about: the
  // dashboard gives up the room, since a list has more width than it needs.
  readonly property int talkWidth: Math.max(0, Math.min(root.sp(440), Math.round(root.wideWidth * 0.42)))
  readonly property int dashWidth: root.wideWidth - ((root.talkOpen && !root.cardOpen) || root.dayBesideDash ? root.talkWidth + root.marginGap : 0)

  readonly property string dateLabel: svc.noteDate !== "" && svc.configured
    ? Days.longLabel(svc.noteDate, svc.dailyFormat()) : ""
  // A day in the sheet, or a file of the notes (docs/files.md). Everything
  // a day has that a file does not — its deadlines bound to lines, who made
  // each line, the agent's records and runs, the check — asks this first.
  readonly property bool dayNote: svc.noteDate !== ""
  // Whether the note's last save is still on its way to the disk (the check
  // waits for it; the tests ask).
  readonly property bool noteSaving: svc.saving
  // A PDF in the middle, in the note's place (PdfPane.qml, step 5): the note
  // stays loaded under it, and Esc goes back to it.
  property string pdfRel: ""
  readonly property bool pdfShown: root.pdfRel !== ""
  readonly property real barLane: root.sp(10)   // a scroll bar's width beside the note (ScrollMark)

  // How private looks (docs/files.md, B · Paper, chosen 2026-10-27): what
  // the agent may not see is sunk into a darker paper — a private block as
  // an inset of it with a lock in the gutter, the agent's lane; a private
  // day, or a day before the horizon, as the whole sheet. An answer keeps
  // its solid bar in the gutter, so private and answered never share a look.
  readonly property color sunk: pal.sunk
  readonly property bool sheetSunk: svc.ready && !root.pdfShown && (svc.notePrivate || root.beforeHorizon)
  readonly property color sheetColor: root.sheetSunk ? root.sunk : root.background
  // The corners of what floats over the page: the card in the overlay
  // shape and its sheets, the switcher, a hover tip. A shell with a radius
  // of its own for those (Windows: 8, its windows' and flyouts', against
  // 4 for controls) says it as `overlayRadius`; omarchy-shell has one
  // radius for both, Hyprland's rounding, and that stands.
  readonly property int overlayRadius: Style.overlayRadius !== undefined ? Style.overlayRadius : Style.cornerRadius
  property var privatePaint: []         // [{ y, h }]: the private blocks, in editor coordinates
  // `at`: where in it ({ page (from 1), flash: { page, words }, mark }),
  // here or in its tab when it has one (toTab). True when it opened here.
  function openPdf(rel, at) {
    if (rel === "") return false
    // A paper Zotero keeps whose PDF is not on this computer (read on the
    // other laptop: longhand-read names it zotero:KEY): Zotero shows it.
    if (rel.indexOf("zotero:") === 0) {
      Qt.openUrlExternally("zotero://select/library/items/" + rel.substring(7))
      root.showHint("its PDF is not on this computer: shown in Zotero")
      return false
    }
    if (root.toTab(rel, at)) return false
    // The paper already in the middle (back to it from the dashboard, a
    // link to it): no step, and the agent's pane is left as it is.
    if (rel !== root.pdfRel) { root.remember(); root.middleMoves() }
    if (root.searchOpen) root.closeSearch("back")
    root.leftLine(root.lastLine)
    root.flush()
    root.used("pdf", "open")
    // The export gives way with its runs (it set exportOpen alone, and a
    // run still going could open its PDF over this one).
    if (root.exportOpen) { root.exportFromDash = false; root.dropExport() }
    root.pdfToDash = false
    root.marginOpen = false
    root.closeTalk(false)
    root.dashOpen = false
    root.marginFocus = -1
    if (pdfPane) pdfPane.keep()
    root.pdfFromTag = root.pdfFromTagNext
    root.pdfFromTagNext = ""
    if (root.refFiles.length === 0) root.loadRefFiles()   // the names its chat's quotes are said by
    root.pdfRel = rel
    root.showNote()
    // Kept until it is open and fitted (PdfPane.showPending).
    if (at && pdfPane) {
      if (at.page > 0) pdfPane.pageAfter = { page: at.page - 1, y: 0 }
      if (at.flash) pdfPane.flashAfter = at.flash
      if (at.mark) pdfPane.showAfter = at.mark
    }
    return true
  }
  // The project a paper belongs to (plan.md item 15, step 1), guessed when
  // it is plain: the project of the line its link was followed from, else
  // the project whose documents hold it, else one whose tag is a folder on
  // its way. "" when none is plain: then it is asked, once.
  property string pdfFromTagNext: ""   // the line a link is being followed from
  property string pdfFromTag: ""       // …for the PDF open now
  function paperProject(rel) {
    // Archived ones too: a paper of the old thesis is the old thesis's.
    var all = root.allProjects
    var known = function (t) { return all.some(function (p) { return p.tag === t }) }
    if (root.pdfFromTag !== "" && known(root.pdfFromTag)) return root.pdfFromTag
    // A paper Zotero keeps: the one project its collections feed.
    var z = pdfPane && pdfPane.rel === rel && pdfPane.read.zotero ? pdfPane.read.zotero.projects || [] : []
    if (z.length === 1 && known(z[0])) return z[0]
    var abs = svc.configured ? svc.config.vault + "/" + rel : ""
    for (var i = 0; i < all.length; i++)
      if ((all[i].docs || []).some(function (d) { return d.path === abs })) return all[i].tag
    var parts = rel.toLowerCase().split("/").slice(0, -1)
    for (var k = 0; k < all.length; k++)
      if (parts.indexOf(String(all[k].tag).toLowerCase()) >= 0) return all[k].tag
    return ""
  }
  // A document the agent proposes to file, looked at before it is
  // answered (2026-12-10: it opened in another program, "a weird
  // experience", and the card alone did not say what it was): in the
  // page's own reader, read-only, Esc back to the dashboard on its row,
  // and the reader's foot says the two answers with their keys. Not kept
  // among the recent files: it is about to move. One already filed (told)
  // opens the same way, from where it went, with nothing to answer.
  property var pdfAsk: null
  // The board's peek at what the agent asks (2026-12-16, Pedro's pick F on
  // the canvas, docs/explorations/agent-asks.md): its card or line stays as
  // it is while the keys or the mouse pass over it; Alt+Enter or a click
  // shows it whole beside it, until Esc, an answer, or the keys move on.
  property bool askPeek: false
  function isAsk(row) { return !!row && (row.kind === "proposal" || row.kind === "question" || row.kind === "told") }
  // An answer to what the agent asks, from its row or from a task's card:
  // "accept" (a question: its recommended answer; told: let it stand) or
  // "decline" (told: undo it). `task`, the box it is about, if known.
  function answerAsk(item, how, task) {
    var kind = Say.askKind(item)
    if (how === "accept") {
      if (item.kind !== "file") root.rememberSettled(item, kind === "told" ? "let stand" : kind === "question" ? "answered" : "accepted")
      root.acceptPlanned({ kind: kind, item: item, task: task || null })
      return
    }
    if (kind === "told") { root.rememberSettled(item, "undone"); root.undoProposal(item); return }
    root.rememberSettled(item, "declined")
    root.resolveProposal(item, "decline", "")
    root.showHint("declined")
  }
  function peekDocument(row) {
    var it = row.item, path = it.filed || it.src
    root.used("document", "open")
    root.pdfAsk = row.kind === "proposal" ? it : null
    if (!root.openPdf(path)) { root.pdfAsk = null; return }
    root.pdfToDash = true
  }
  // E or D in it: filed or declined as on the dashboard, and back there.
  function answerPeek(how) {
    var it = root.pdfAsk
    if (!it || root.pdfRel !== it.src) return false
    // Closed first: the reader lets go of the file before it is moved.
    root.closePdf()
    if (how === "accept") root.acceptPlanned({ kind: "proposal", item: it })
    else {
      root.rememberSettled(it, "declined")
      root.resolveProposal(it, "decline", "")
      root.showHint("declined “" + String(it.name || "").replace(/\.pdf$/i, "") + "”")
    }
    return true
  }
  // What the dashboard's foot says of the row the keys are on.
  function placeOf(row) {
    return !row ? "" : row.kind === "task" ? Say.taskWhere(row.task, row.under, root.allProjects)
      : row.kind === "deadline" ? root.deadlineWhere(row.deadline)
      : (row.kind === "proposal" || row.kind === "told") && row.item.kind === "file" ? Say.fileFrom(row.item) : ""
  }

  function closePdf() {
    if (!root.pdfShown) return
    var dash = root.pdfToDash
    root.pdfToDash = false
    root.pdfAsk = null
    root.middleMoves()
    if (pdfPane) pdfPane.keep()
    root.pdfRel = ""
    // A deadline's PDF, written from the dashboard: back to the deadline.
    if (dash) root.showDash()
    else root.showNote()
  }

  // The agent's pane when the middle moves (the student's rule,
  // 2026-11-22). It never opens by itself: closed, it stays closed. Open,
  // it follows what is in the middle: beside a paper, the paper's chat
  // (its "about this", docs/agent.md "One conversation"); beside anything
  // else, the one chat (a note from Files had its own until 2026-12-01). A
  // paper or note the
  // agent may not be given (private, a PDF with no words) has the day's
  // chat beside it, never its own. Words typed in the box and not sent
  // keep the pane where it is: nothing is switched under the hand. The
  // follow never takes the keys: they go where the move puts them, and
  // stay in the pane only when they were in it as it turns.
  // What the middle is decides it only once it is known (the paper read,
  // the note loaded): until then the pane is left as it was.
  readonly property string paneFits: root.pdfShown
    ? (!pdfPane || pdfPane.read.pdf !== root.pdfRel ? "" : !root.paper.shown ? "day" : root.paper.paneAskable(pdfPane) ? "room" : "day")
    : root.dayNote ? "day" : !svc.ready || root.noteRel === "" ? "" : "day"      // a note has no chat of its own (2026-12-01)
  property bool paneFollows: false      // the middle moved with the pane open: it follows once paneFits is known
  // A paper's or note's chat with words in its box, the middle moved
  // away: the chat it was, held (its path), until the middle comes back
  // to it, the pane is closed or the middle moves again with the box empty.
  property string paneHeld: ""
  onNoteRoomChanged: if (!root.noteRoom) root.paneHeld = ""
  readonly property string middleRel: root.paper.shown ? root.pdfRel : root.noteRel
  onMiddleRelChanged: if (root.paneHeld !== "" && root.middleRel === root.paneHeld) root.paneHeld = ""
  // Words in the box are what is held — and so are replies attached, the
  // chips `@` added and a paper's marks (2026-11-28: three replies to a
  // paper's answer went when the note was glanced at, the box empty).
  function paneWords() {
    var f = dayPane ? dayPane.dayFieldRef : null
    return (!!f && String(f.text).trim() !== "") || root.dayReplies.length > 0 || !!root.dayReplying
      || (root.noteRoom && root.dayRefs.length > 0) || (root.paper.room && root.paper.marks.length > 0)
  }
  function middleMoves() {
    root.peek = null
    var words = root.paneWords()
    if (root.dayOpen && words && root.noteRoom && root.paneHeld === "") root.paneHeld = root.roomRel
    root.paneFollows = root.dayOpen && !words
    if (root.paneFollows) Qt.callLater(root.followMiddle)
  }
  onPaneFitsChanged: if (root.paneFollows) Qt.callLater(root.followMiddle)
  // Run after the move, never in the middle of it (a move is made of
  // several steps, each changing what fits).
  function followMiddle() {
    if (root.paneFollows && (!root.dayOpen || root.paneWords())) root.paneFollows = false
    if (!root.paneFollows || root.paneFits === "") return
    root.paneFollows = false
    var keys = root.here === "right"
    var held = root.paneHeld
    root.paneHeld = ""
    if (held !== "") root.paneSubject = held
    root.paneTo(root.paneFits === "room")
    // The keys in the pane as it turns: in it still (its box, or a paper's list).
    if (keys) root.dayKeysItem().forceActiveFocus()
  }
  // The pane to the day's chat or the middle's own, as openRoom does it,
  // without taking the keys. What the box held for the other subject goes.
  property string paneSubject: ""       // what the pane's own chat was about, when it was one
  function paneTo(room) {
    var subject = room ? root.roomRel : ""
    if (room !== root.noteRoom || subject !== root.paneSubject) {
      root.dayPending = null
      root.dayRefs = []
      root.dayAutoHeld = null
      root.paper.marks = []
      root.clearReplies("day")
    }
    root.noteRoom = room
    root.paneSubject = subject
    if (room) root.loadRefFiles()
  }

  // Export as a PDF (ExportSheet.qml; docs/plan.md item 13, slice 2): in
  // the note's place, the section the cursor is in — or the blocks a
  // selection touches — each block in or out. The runner lists them and
  // writes the PDF (`longhand-agent export`); it reads the note from disk,
  // so the note is saved first. Written, the PDF opens where the note was.
  //
  // The export pass (2026-11-28): listing and writing are two states, and
  // while the PDF is written nothing in the sheet changes what is being
  // written. A run answers only the export that started it (`exportGen`).
  // A block is picked by its line and its words (START:HASH), so two alike
  // ("---", "## Notes") are two. What was written for a section — the
  // picks, the title, the look — is there again when it is exported again
  // this session, for the write, look, change one thing, write loop.
  property bool exportOpen: false
  property var exportData: null         // `export --list`: title, author, course, date, look, pdf, note, blocks
  property var exportPicks: ({})        // START:HASH → true: the blocks in
  property int exportFocus: 0
  property string exportTitle: ""
  property string exportLook: "minimal"
  property string exportError: ""
  property string exportTo: "pdf"       // pdf, docx for Word (2026-12-06), or overleaf: a .zip (2026-12-08)
  // The kinds of file, in the order the format key steps through them, and
  // what the sheet calls each.
  readonly property var exportKinds: ["pdf", "docx", "overleaf"]
  readonly property var exportKindWords: ({
    pdf: { head: "EXPORT", file: "file: PDF", a: "A PDF", the: "the PDF", ext: "pdf",
           write: "write the PDF", tip: "Write the PDF and open it" },
    docx: { head: "EXPORT FOR WORD", file: "file: Word", a: "A Word file", the: "the Word file", ext: "docx",
            write: "write the Word file", tip: "Write the Word file and open it" },
    overleaf: { head: "EXPORT FOR OVERLEAF", file: "file: Overleaf .zip", a: "An Overleaf .zip", the: "the Overleaf .zip", ext: "zip",
                write: "write the Overleaf .zip", tip: "Write main.tex and references.bib as a .zip, and open Overleaf to upload it" }
  })
  readonly property var exportKind: root.exportKindWords[root.exportTo] || root.exportKindWords.pdf
  function exportNextTo() {
    var i = root.exportKinds.indexOf(root.exportTo)
    return root.exportKinds[(i + 1) % root.exportKinds.length]
  }
  // What the first file of this kind fetches (`export --list`'s `fetch`,
  // agent/engines.py: Typst and pandoc, pinned, 2026-12-06): said while it
  // is written. Nothing is asked of PATH for a PDF any more.
  readonly property var exportFetch: root.exportData && root.exportData.fetch ? (root.exportData.fetch[root.exportTo] || []) : []
  readonly property string exportFetchSaid: {
    var f = root.exportFetch
    if (f.length === 0) return ""
    var mb = Math.round(f.reduce(function (n, e) { return n + (e.bytes || 0) }, 0) / 1048576)
    return "getting " + f.map(function (e) { return e.name === "typst" ? "Typst" : e.name }).join(" and ") + " (" + mb + " MB), the first time only…"
  }
  // An engine not made for this computer: said, and nothing to write.
  readonly property string exportMissing: {
    var gone = root.exportFetch.filter(function (e) { return e.made === false })
    return gone.length === 0 ? "" : root.exportKind.a + " needs "
      + gone.map(function (e) { return e.name + " " + e.version }).join(" and ") + ", which is not made for this computer"
  }
  // The citations the section makes (cites.py), as the sheet's foot says
  // them: "· 3 citations, 2 papers, APA Style 7th edition · not found: x".
  // Counted from the blocks in (each row's `cites`, `citesUnknown`), so
  // they follow as blocks go in and out.
  readonly property string exportCitesSaid: {
    var c = root.exportData && root.exportData.cites
    if (!c || !c.style) return ""
    var keys = [], papers = [], unknown = [], of = c.paperOf || {}
    root.exportRows.forEach(function (r) {
      if (!root.exportPicked(r)) return
      var got = r.cites || [], gone = r.citesUnknown || []
      got.forEach(function (k) {
        if (keys.indexOf(k) < 0) keys.push(k)
        if (papers.indexOf(of[k] || k) < 0) papers.push(of[k] || k)
      })
      gone.forEach(function (k) { if (unknown.indexOf(k) < 0) unknown.push(k) })
    })
    if (!keys.length && !unknown.length) return ""
    var s = "   ·   " + keys.length + (keys.length === 1 ? " citation" : " citations")
      + (papers.length ? ", " + papers.length + (papers.length === 1 ? " paper" : " papers") : "") + ", "
      // Overleaf's LaTeX sets them in a BibTeX style, the nearest to it.
      + (root.exportTo === "overleaf" && c.bst ? c.bst + " (BibTeX, nearest to " + c.style + ")" : c.style)
    if (unknown.length) s += "   ·   not found: " + unknown.join(", ")
    return s
  }
  // The writing runner's last `status:` line (a first export's engines
  // coming, "getting Typst · 4 of 17 MB…"); "" until it says one.
  property string exportPhase: ""
  property bool exportListing: false
  property bool exportWriting: false
  readonly property bool exportBusy: root.exportListing || root.exportWriting
  property int exportGen: 0             // the export open now; a run for an earlier one is dropped
  property bool exportAfterSave: false
  property var exportArgs: []           // the note and where in it, for both runs
  property string exportFor: ""         // the note it was opened on
  property bool exportFromDash: false   // a deadline's: Esc goes back to the dashboard
  property var exportMemory: ({})       // a section's last written picks, title and look (this session)
  property bool pdfToDash: false        // the PDF a deadline's export wrote: Esc goes back to the dashboard
  // The title row is the title field, not a block to pick.
  readonly property var exportRows: root.exportData && root.exportData.blocks
    ? root.exportData.blocks.filter(function (b) { return b.why !== "the title" }) : []
  function exportKeyOf(r) { return r ? r.start + ":" + r.hash : "" }
  function exportPicked(r) { return !!r && !!root.exportPicks[root.exportKeyOf(r)] }
  readonly property int exportPickedCount: {
    var n = 0, p = root.exportPicks
    root.exportRows.forEach(function (r) { if (p[root.exportKeyOf(r)]) n++ })
    return n
  }
  readonly property int exportWords: {
    var n = 0, p = root.exportPicks
    root.exportRows.forEach(function (r) { if (p[root.exportKeyOf(r)]) n += r.words || 0 })
    return n
  }
  readonly property bool exportCanWrite: !root.exportBusy && !!root.exportData && root.exportMissing === ""
    && root.exportPickedCount > 0
  // A path as the page says it: the home folder as ~, either separator.
  function homeShort(p) {
    var s = String(p || ""), h = Quickshell.env("HOME") || Quickshell.env("USERPROFILE") || ""
    if (h !== "" && s.length > h.length && s.indexOf(h) === 0 && /[\\\/]/.test(s.charAt(h.length))) return "~" + s.slice(h.length)
    return s
  }
  // Where the PDF goes, as the title now is: the title as a file name
  // (export.file_name), " (2)" while a file no export made is in the way,
  // replacing one an export made (export.place) — from the folder's PDFs
  // the runner listed. A runner before them: its name for the title it
  // listed.
  function exportFileName(title, ext) {
    return (String(title).replace(/[\/\\:*?"<>|\x00-\x1f]+/g, " ").replace(/^[ .]+|[ .]+$/g, "").replace(/\s+/g, " ").slice(0, 120) || "Export") + "." + (ext || "pdf")
  }
  readonly property var exportPlace: {
    var d = root.exportData
    if (!d || !d.pdf) return { path: "", replaces: false }
    var pdf = String(d.pdf)
    var dir = pdf.replace(/[\\\/][^\\\/]*$/, "")
    var sep = pdf.charAt(dir.length) || "/"
    var title = root.exportTitle.trim() || d.title
    var ext = root.exportKind.ext
    var name, replaces
    if (d.taken && d.ours) {
      var base = root.exportFileName(title, ext), stem = base.slice(0, -(ext.length + 1))
      name = base
      for (var n = 2; d.taken.indexOf(name) >= 0 && d.ours.indexOf(name) < 0; n++) name = stem + " (" + n + ")." + ext
      replaces = d.taken.indexOf(name) >= 0
    } else {
      name = title === d.title && ext === "pdf" ? pdf.slice(dir.length + 1) : root.exportFileName(title, ext)
      replaces = title === d.title && ext === "pdf" && !!d.replaces
    }
    return { path: root.homeShort(dir) + sep + name, replaces: replaces }
  }
  readonly property string exportTarget: root.exportPlace.path
  readonly property bool exportReplaces: root.exportPlace.replaces
  onPdfRelChanged: {
    if (root.pdfAsk && root.pdfRel !== root.pdfAsk.src) root.pdfAsk = null
    if (!root.pdfAsk) root.noteRecent(root.pdfRel)
  }
  onNoteRelChanged: {
    root.noteRecent(root.noteRel)
    if (root.exportOpen && root.noteRel !== root.exportFor) root.closeExport()
    root.noteRelMoved()
  }

  // The export's runs and what drives them (Exporter.qml); these are
  // what the sheet, the keys and the tests call.
  Exporter { id: exporter; page: root }
  function openExport() { return exporter.openExport() }
  function exportFocused() { return exporter.exportFocused() }
  function listExport() { return exporter.listExport() }
  function dropExport() { return exporter.dropExport() }
  function closeExport() { return exporter.closeExport() }
  function exportSection(dir) { return exporter.exportSection(dir) }
  function exportToggle(i) { return exporter.exportToggle(i) }
  function exportSetLook(look) { return exporter.exportSetLook(look) }
  function exportSetTo(to) { return exporter.exportSetTo(to) }
  function exportOpenFolder() { return exporter.exportOpenFolder() }
  function exportEditTitle() { return exporter.exportEditTitle() }
  function exportKey(event) { return exporter.exportKey(event) }
  function writeExport() { return exporter.writeExport() }
  function setExportAuthor(name) { return exporter.setExportAuthor(name) }
  // The header's name for what is in the sheet: the day, a paper's name
  // ("Moser et al. 2023", agent/names.py), or a note's file name (where it
  // is, the Files tree shows).
  readonly property string noteLabel: root.pdfShown ? ((pdfPane && pdfPane.read.name) || root.fileName(root.pdfRel))
    : root.exportOpen && root.exportData && root.exportData.from && svc.configured
      ? Days.longLabel(root.exportData.from.date, svc.dailyFormat())      // the day a deadline's section is from
    : root.dayNote ? root.dateLabel
    : svc.filePath === "" ? "" : svc.filePath.replace(/^.*\//, "").replace(/\.md$/i, "")

  // Which day is in the sheet, and whether the agent can work on it: the
  // runner reads only names in the vault's own format.
  readonly property bool agentDay: {
    if (svc.noteDate === "" || !svc.configured || !svc.agentModel) return false
    var p = Days.parse(svc.noteDate, svc.dailyFormat())
    return !!p && p.configured
  }
  // What every run and every offer is gated on. A note the student marked
  // private is simply not a day the agent has: no pass on opening it, no
  // send, nothing to click. `longhand-agent` refuses such a note too — this
  // is the page not even asking.
  readonly property bool agentOn: root.agentDay && !svc.notePrivate && !root.beforeHorizon

  // The agent's horizon (docs/files.md, 2026-10-26): a daily note from
  // before it is private, whatever its frontmatter says, so years of
  // journaling are not the agent's. The runner holds the rule and refuses
  // such a day; this is the page not offering. Moved in Settings → what the
  // agent may search, kept as `horizon` in settings.json.
  property var horizonData: null       // `longhand-agent horizon`
  readonly property bool beforeHorizon: {
    if (!root.horizonData || svc.noteDate === "" || !svc.configured) return false
    var p = Days.parse(svc.noteDate, svc.dailyFormat())
    return !!p && Days.format(p.date, "YYYY-MM-DD") < root.horizonData.horizon
  }

  function loadHorizon() {
    if (!svc.configured) return
    if (horizonProc.running) { horizonProc.again = true; return }   // read again once it ends: what changed meanwhile counts
    horizonProc.command = [svc.runner, "horizon"]
    horizonProc.running = true
  }
  Process {
    id: horizonProc
    // Asked while it ran (2026-11-26: a setting changed during a read was
    // never read, on a slow machine): once more when it ends.
    property bool again: false
    onExited: if (horizonProc.again) { horizonProc.again = false; Qt.callLater(function () { horizonProc.running = true }) }
    stdout: StdioCollector { onStreamFinished: { try { root.horizonData = JSON.parse(text); root.readFailed("horizon", false) } catch (e) { root.readFailed("horizon", true) } } }
  }

  // A date ("YYYY-MM-DD"), or "" for the default: the first day the agent
  // kept. Never later than today.
  function setHorizon(iso) {
    if (root.horizonData && (iso === "" ? !root.horizonData.set : iso === root.horizonData.horizon && root.horizonData.set)) return   // already so
    var cur = root.readSettings()
    if (iso === "") delete cur.horizon
    else cur.horizon = iso
    root.used("horizon", iso === "" ? "default" : iso)
    root.showHint(iso === "" ? "the horizon is back to the first day the agent kept"
      : "the agent sees daily notes from " + root.sayHorizon(iso) + " on")
    var d = JSON.parse(JSON.stringify(root.horizonData || {}))
    d.horizon = iso === "" ? d["default"] : iso
    d.set = iso !== ""
    d.before = -1                     // counted again by the runner; the old count beside the new day was wrong
    root.horizonData = d
    root.saveSettings(cur, root.loadHorizon)
  }

  // Whether a day before the horizon may be attached to a message on
  // purpose, as a chip (2026-12-01, the student: "add on the settings a
  // toggle so new users can decide"): on by default, kept as
  // `horizonAttach: false` in settings.json when off. Never the chip that
  // follows the cursor, never search; the runner holds the rule.
  function setHorizonAttach(on) {
    if (!root.horizonData || root.horizonAttach === on) return
    var cur = root.readSettings()
    if (on) delete cur.horizonAttach
    else cur.horizonAttach = false
    root.used("horizon-attach", on ? "on" : "off")
    root.showHint(on ? "a day before the horizon may be attached to a message on purpose"
                     : "a day before the horizon is never attached, as a private note")
    var d = JSON.parse(JSON.stringify(root.horizonData))
    d.attach = on
    root.horizonData = d
    root.saveSettings(cur, root.loadHorizon)
  }

  function moveHorizon(months) {
    if (!root.horizonData) return
    var p = Days.parse(root.horizonData.horizon, "YYYY-MM-DD")
    if (!p) return
    var d = Days.addMonths(p.date, months)
    var today = new Date()
    if (d > today) d = new Date(today.getFullYear(), today.getMonth(), today.getDate())
    var iso = Days.format(d, "YYYY-MM-DD")
    if (iso === root.horizonData.horizon) return      // at today already: nothing written, nothing said
    root.setHorizon(iso)
  }
  // The horizon is today: later is not a way it can go.
  readonly property bool horizonAtToday: !!root.horizonData && root.horizonData.horizon >= Qt.formatDate(new Date(), "yyyy-MM-dd")

  function sayHorizon(iso) {
    var p = Days.parse(String(iso || ""), "YYYY-MM-DD")
    return p ? Qt.formatDate(p.date, "d MMMM yyyy") : ""
  }

  // Ctrl+Shift+P, and the header's own word. Writes `agent: false` into the
  // note's frontmatter, which is what the runner reads; taking it off puts
  // the day back as it was.
  function togglePrivate() {
    if (!svc.ready) return
    // Said, not silently refused (2026-11-26, the header pass): the header
    // offers no "private" where the key would change nothing true.
    if (!root.dayNote) { root.showHint("a note from Files is private already: the agent sees it only in its chat"); return }
    var on = !svc.notePrivate
    svc.setPrivate(on)
    root.flush()
    // The block's chat cannot send once the note is private: it closes,
    // its words kept in its box.
    if (on && root.marginOpen) { root.backToNote(); if (root.here === "right") editor.focusNote() }
    root.used("private", on ? "on" : "off")
    // Before the horizon the rule holds either way, and the hint says so
    // rather than promise what the agent will not do.
    root.showHint(root.beforeHorizon ? (on ? "private — and before the horizon, the agent sees nothing of it either way"
                                          : "not private, but before the horizon: the agent still sees nothing")
      : on ? "private — the agent sees nothing in this note" : "the agent can be asked about this note again")
  }
  // Ctrl+P: the block the cursor is in — or every block a selection spans —
  // made private, wrapped in a `> [!private]` callout; on a private block,
  // unwrapped. Only the markers are written, never a word, and one undo
  // takes it back. A quote already is one: it only gains the line that
  // names it. A callout touching it is kept apart by a blank line, so the
  // two never run together.
  function togglePrivateBlock() {
    if (!svc.ready || svc.readOnly) return
    var text = editor.text
    var lines = text.split("\n")
    var lineOf = function (pos) { return text.substring(0, pos).split("\n").length - 1 }
    var blocks = Blocks.split(text).filter(function (b) { return b.kind !== "frontmatter" })
    var cur = editor.cursorPosition
    var la = lineOf(editor.spanning ? editor.selStart : cur)
    var lb = lineOf(editor.spanning ? editor.selEnd : cur)
    var first = -1, last = -1
    for (var k = 0; k < blocks.length; k++)
      if (blocks[k].end > la && blocks[k].start <= lb) { if (first < 0) first = k; last = k }
    if (first < 0) { root.showHint("no block here to make private"); return }
    var start = blocks[first].start, end = blocks[last].end
    var curLine = lineOf(cur)
    var curCol = cur - (text.lastIndexOf("\n", cur - 1) + 1)
    var unwrap = first === last && blocks[first].private && blocks[first].kind === "callout"
    var out = [], at = -1, shift = 0
    if (unwrap) {
      for (var i = start; i < end; i++) {
        // An indented one (in a list item) keeps its indent (2026-12-09).
        var m = lines[i].match(i === start ? /^([ \t]*)>[ \t]?\[!private\][+-]?[ \t]?/i : /^([ \t]*)>[ \t]?/)
        var lead = m ? m[1].length : 0
        var cut = m ? m[0].length - lead : 0
        var rest = lines[i].substring(0, lead) + lines[i].substring(lead + cut)
        if (i === start && rest.trim() === "") { if (curLine === i) { at = out.length; shift = -curCol } continue }
        if (curLine === i) { at = out.length; shift = -Math.max(0, Math.min(cut, curCol - lead)) }
        out.push(rest)
      }
    } else {
      var quoted = true
      for (var q = start; q < end; q++) if (lines[q].trim() !== "" && !/^>/.test(lines[q])) quoted = false
      out.push("> [!private]")
      for (var j = start; j < end; j++) {
        var pre = quoted ? "" : lines[j].trim() === "" ? ">" : "> "
        if (curLine === j) { at = out.length; shift = pre.length }
        out.push(pre + lines[j])
      }
      if (start > 0 && /^>/.test(lines[start - 1])) { out.unshift(""); if (at >= 0) at++ }
      if (end < lines.length && /^>/.test(lines[end])) out.push("")
    }
    var from = 0
    for (var s = 0; s < start; s++) from += lines[s].length + 1
    var to = from + lines.slice(start, end).join("\n").length
    var pos = from
    if (at >= 0) {
      for (var o = 0; o < at; o++) pos += out[o].length + 1
      pos += Math.max(0, Math.min(out[at].length, curCol + shift))
    }
    editor.clearSelection()
    editor.snapshot(true)
    editor.replace(from, to, out.join("\n"))
    editor.setCursor(pos, true)
    root.flush()
    root.used("private-block", unwrap ? "off" : "on")
    // A box that is already a deadline stays one: the deadline list keeps
    // its title and date, which the agent reads. Said, not undone.
    var bound = false
    for (var bl = start; bl < end; bl++) if (/\s\^d\d+\s*$/.test(lines[bl])) bound = true
    root.showHint(unwrap ? "not private: the agent can be asked about it again"
      : bound ? "private, but its deadline stays a deadline: the agent still sees that"
      : "private: this block is never sent")
  }
  property string pendingStamp: ""   // a day to open once the save in flight lands
  property var pendingFile: null     // or a file: { rel, readOnly }

  // The sidebar: a month calendar.
  property bool sidebarOpen: false
  // Its spaces (docs/files.md, 2026-10-26), after Zen's workspaces: "time"
  // (the calendar, the day's deadlines, the projects) and "files" (the
  // notes as folders). A page opened from nothing lands on time.
  readonly property var spaces: ["time", "files"]
  property string sidebarSpace: "time"
  property int spaceStep: 0            // the way the last switch went, for the slide

  // To the space before or after, wrapping around; the sidebar opens (and
  // takes the keys) if it was closed.
  function switchSpace(d) {
    var i = (root.spaces.indexOf(root.sidebarSpace) + d + root.spaces.length) % root.spaces.length
    root.setSpace(root.spaces[i], d)
  }
  function setSpace(name, d) {
    if (root.settingsOpen) root.leaveSettings()
    if (!root.sidebarOpen) root.toggleSidebar()
    else if (root.here !== "left") root.focusPane("left")
    if (name === root.sidebarSpace) return
    root.spaceStep = d || (root.spaces.indexOf(name) > root.spaces.indexOf(root.sidebarSpace) ? 1 : -1)
    // A project being named is let go with its space; the keys go to what
    // the new space shows (2026-11-28: a field left behind, hidden, kept
    // them, and the filter's did when Time came back).
    root.addingProject = false
    root.sidebarSpace = name
    root.used("space", name)
    root.focusPane("left")
  }
  property var dayStems: []
  property var calFocus: new Date()   // the day the calendar's cursor is on
  readonly property var dayIndex: svc.configured ? Days.index(root.dayStems, svc.dailyFormat()) : ({})
  // First column of the calendar: `weekStart` set in Settings
  // (settings.json) or config.json ("monday", "sunday", "saturday"), else
  // the locale's.
  readonly property int firstDow: {
    var w = String(root.settingsData.weekStart || (svc.config && svc.config.weekStart) || "").toLowerCase()
    var named = { sunday: 0, monday: 1, saturday: 6 }
    return w in named ? named[w] : Qt.locale().firstDayOfWeek % 7
  }
  readonly property var calCells: Days.grid(root.calFocus.getFullYear(), root.calFocus.getMonth(), root.firstDow)
  readonly property string openKey: {
    var p = svc.configured && svc.noteDate !== "" ? Days.parse(svc.noteDate, svc.dailyFormat()) : null
    return p ? Days.key(p.date) : ""
  }
  // A project's sections want more room than a month grid, but only where
  // the note can still have its full measure beside them.
  // Its edge dragged, the width the hand left, kept for this screen
  // (pane-widths.json, "sidebar"; 2026-12-09, the review): a project's
  // sections still widen it to 320 where there is room. A double click on
  // the edge gives back the widths it starts at.
  readonly property int sidebarWidth: {
    var own = root.sidebarLive > 0 ? root.sidebarLive : root.sidebarKept
    var base = own > 0 ? Math.max(root.sp(200), Math.min(own, Math.max(root.sp(236), Math.round(content.width * 0.4)))) : root.sp(236)
    if (root.sidebarLive > 0) return base
    return root.projectOpen && root.sidebarSpace === "time" && base < root.sp(320)
      && content.width - root.sp(320) - root.marginGap >= root.sheetFor ? root.sp(320) : base
  }
  property int sidebarLive: 0
  readonly property int sidebarKept: {
    var s = root.paneWidths[root.paneScreen]
    return s && s.sidebar > 0 ? s.sidebar : 0
  }
  function dragSidebar(x) { root.sidebarLive = Math.max(1, Math.round(x - root.edge)) }
  function endSidebarDrag() {
    if (root.sidebarLive <= 0) return
    root.used("sidebar", "drag")
    var w = root.sidebarWidth
    root.sidebarLive = 0
    root.keepSidebar(w)
  }
  function keepSidebar(w) {
    var all = JSON.parse(JSON.stringify(root.paneWidths))
    var scr = all[root.paneScreen] = all[root.paneScreen] || {}
    if (w > 0) scr.sidebar = Math.round(w)
    else delete scr.sidebar
    root.paneWidths = all
    paneWidthsFile.setText(JSON.stringify(all, null, 1) + "\n")
  }

  // Deadlines by the day they fall on, for the calendar (hidden ones too:
  // the calendar is history), each day's in due order.
  readonly property var dueByDay: {
    var m = {}
    var items = dl.items
    for (var i = 0; i < items.length; i++) {
      var k = Days.key(new Date(items[i].due * 1000))
      if (!m[k]) m[k] = []
      m[k].push(items[i])
    }
    for (var key in m) m[key].sort(function (a, b) { return a.due - b.due })
    return m
  }
  readonly property var focusDue: root.dueByDay[Days.key(root.calFocus)] || []
  // The tasks the open note's day is for, written on any day (2026-11-14):
  // a box given a due day (📅) or a do-day (⏳) is shown on that day's
  // page too, not only on the page it was written on. `longhand-agent
  // dated`, read when a note opens or is saved and after the dashboard's
  // list is read again: { "2026-11-16": [rows] }, rows open first.
  property var dated: ({})
  readonly property string noteIso: {
    var p = svc.configured && svc.noteDate !== "" ? Days.parse(svc.noteDate, svc.dailyFormat()) : null
    return p ? Days.format(p.date, "YYYY-MM-DD") : ""
  }
  readonly property var dayTasks: root.noteIso !== "" ? (root.dated[root.noteIso] || []) : []
  readonly property int dayTasksDone: root.dayTasks.filter(function (t) { return t.done }).length
  property bool dayTasksOpen: false
  // The band's row the keys are on (2026-11-28): -1 in the note. Ctrl+Shift+T
  // opens the list onto its first row; ↑ ↓ move, Enter goes to the line,
  // Esc (or any other key, which is the note's) leaves the list open.
  property int dayTaskAt: -1
  readonly property bool dayBandShown: root.dayTasks.length > 0 && editor.focusTag === "" && root.problem === ""
    && !root.pdfShown && !root.exportOpen
  onDayTasksChanged: if (root.dayTaskAt >= root.dayTasks.length) root.dayTaskAt = root.dayTasks.length - 1
  onDayTasksOpenChanged: if (!root.dayTasksOpen) root.dayTaskAt = -1
  function dayTasksKey() {
    if (root.dayTasks.length === 0) { root.showHint("no task is for this day"); return }
    if (root.dayTasksOpen && root.dayTaskAt >= 0 && root.dayBandShown) { root.dayTasksOpen = false; return }
    root.unfocus()                     // the band is the whole day's
    root.dayTasksOpen = true
    root.dayTaskAt = 0
  }
  function dayListKey(event) {
    if (root.dayTaskAt < 0) return false
    if (!root.dayTasksOpen || !root.dayBandShown) { root.dayTaskAt = -1; return false }
    if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_AltGr].indexOf(event.key) >= 0) return false
    if (Sc.hit(event, "dayTaskUp")) { root.dayTaskAt = Math.max(0, root.dayTaskAt - 1); return true }
    if (Sc.hit(event, "dayTaskDown")) { root.dayTaskAt = Math.min(root.dayTasks.length - 1, root.dayTaskAt + 1); return true }
    if (Sc.hit(event, "dayTaskGo")) { var t = root.dayTasks[root.dayTaskAt]; root.dayTaskAt = -1; root.goToTask(t); return true }
    if (Sc.hit(event, "dayTaskBack")) { root.dayTaskAt = -1; return true }
    if (Sc.hit(event, "dayTasks")) return false
    root.dayTaskAt = -1
    return false
  }
  property int dueFocus: -1          // in the list under the calendar (-1: the grid has the keys)
  property int projFocus: -1         // in the projects list (-1: not there)
  property var projects: []          // [{ tag, name, next: { at, room } }], the current ones, the most used first (orderProjects)
  property var projectsListed: []    // as the runner lists them: soonest session first, archived ones too
  // Archived projects (2026-12-06, docs/explorations/archive): out of the
  // list, `#`, `@` and the agent's day, waiting in one fold at the end of
  // the list. Every list of names (a task's project, a deadline's course)
  // still goes by allProjects, so an archived tag keeps its name.
  property var archivedProjects: []  // Tags.archived: the most recently put away first
  readonly property var allProjects: root.projectsListed
  readonly property var archivedTags: Tags.archivedSet(root.projectsListed)
  readonly property var archivedTagList: root.archivedProjects.map(function (p) { return p.tag })
  property bool archiveOpen: false   // the fold "Archived · n" under the list
  property string archiveAsking: ""  // the project Del (or "archive") asked about, until Enter or Esc
  property string archiveUndoHint: "" // the hint saying it was archived: while it shows, "undo" beside the fold
  // The dashboard's boxes, an archived project's undated ones left out.
  readonly property var dashTasks: Next.leaveArchived(root.withMoves(root.tasks), root.archivedTags)
  property int pendingGoto: 0        // a deadline whose line to land on once its note is open
  property var pendingTask: null     // { text, line }: a task's line to land on, the same way
  // Settings takes the whole window (2026-11-30, the settings page): the
  // sidebar steps aside while it is open, and is back as it was after.
  readonly property int sideSpace: root.sidebarOpen && root.problem === "" && !root.settingsOpen ? root.sidebarWidth + root.marginGap : 0
  property bool applying: false

  // Runner plumbing: one process at a time, the last request wins.
  property var queued: []      // runner commands waiting, oldest first
  property bool running: false
  property string runningHash: ""
  // The running run's answer is in: the turn it was asked for is written
  // and drawn, and the run is only ending (its process still closing, for
  // most of a second on Windows). It thinks no more, and Esc there is no
  // stop: it closes, as it would a moment later (2026-11-25: Esc right as
  // an answer landed stopped a run that had finished, and put the message
  // back in the box under its own answer).
  property bool runAnswered: false
  property string runnerPhase: ""
  property string talkPhase: ""
  property string planPhase: ""
  // The blocks the student has asked about that have not come back yet.
  // Marked from the moment of the ask, not from when the process starts:
  // a send waits for dates to bind (`whenWritten`) and for the note to be
  // written, and "did that go?" is exactly what the mark answers.
  property var sending: []
  // The turn the student has just sent, held here until the runner writes
  // it into the day's state. The chat shows it at once: a message that
  // vanishes for the length of a pass reads as a message that did not send.
  property var pendingChat: null   // { hash, text }
  // Something is away: queued, waiting for the note to be written, or in
  // the runner. What the header's "agent" says, and what the gutter marks.
  readonly property bool working: root.running || root.sending.length > 0
  property bool openPassPending: false
  property int tickedCount: 0

  // What is painted and what the margin shows.
  property var paint: []
  property string barHover: ""   // the answered block whose gutter bar is under the hand
  property bool marginOpen: false
  property int marginFocus: -1   // -1 note; 0..n-1 proposal rows; n = chat field
  property bool dashOpen: false
  // Whose turn (2026-10-23): what the agent proposed since the dashboard was
  // last left is new until it is left again. By the ledger's ids, which
  // only grow — not by `at`, which is when a plan began, so a plan that
  // ends after the dashboard was left would never be new.
  property int dashSeenId: 0         // the highest id on the list when the dashboard was last left
  property int newAfterId: 0         // …as it was when this visit began
  onDashOpenChanged: {
    root.askPeek = false
    if (root.dashOpen) {
      root.newAfterId = root.dashSeenId; root.dashNow = Date.now()
      if (root.dashOrder === "board") Qt.callLater(root.settleBoardFocus)
      return
    }
    var top = root.dashSeenId
    for (var i = 0; i < root.proposals.length; i++) top = Math.max(top, Number(root.proposals[i].id) || 0)
    root.dashSeenId = top
    root.savePageState()
  }
  function isNewAsk(x) { return !!x && (Number(x.id) || 0) > root.newAfterId }

  // A row's chat, in brief (docs/keys-proposal.md slice 2, 2026-10-28):
  // `longhand-agent next` gives each task its chat's size and last turn; a
  // deadline's is its box's. What the gutter bar says, as the note's does:
  // "thinking" while the agent answers it, "unread" while its last word is
  // the agent's and newer than the last time the chat was open (or, from
  // the margin, read there), "read", or nothing for a box never talked
  // about. The last opening per chat is kept in page.json.
  property var chatSeen: ({})          // a chat's thread key -> the last turn's `at` seen
  function chatOf(row) {
    if (!row) return null
    var t = row.kind === "task" ? row.task : row.kind === "deadline" ? root.taskOfAnchor(row.deadline.id) : null
    return t && !t.private && t.chat ? t.chat : null
  }
  // The rows a chat's last word is said under: the first of the rows that
  // share it (2026-11-18, the UX evaluation's F5: three ticked boxes under
  // one box each repeated its chat's line). Every row keeps its gutter bar.
  readonly property var chatLeads: {
    var out = {}, seen = {}, rows = root.taskRows
    for (var i = 0; i < rows.length; i++) {
      var c = root.chatOf(rows[i])
      // A row done or dropped says nothing more of its chat: its last line
      // was about it being open (the re-run of the UX evaluation, F5).
      if (!c || seen[c.thread] || root.rowClosed(rows[i])) continue
      seen[c.thread] = true
      out[root.dashRowIds[i] || ""] = true
    }
    return out
  }
  function rowClosed(row) {
    if (!row) return false
    if (row.kind === "deadline") return !!row.deadline && row.deadline.status !== "open"
    if (row.kind === "task") return !!row.task && (row.task.done || row.task.cancelled)
    return false
  }
  // A chat's words as a row says them: a deadline the agent named by its
  // number (#61) by its words instead, and the row's own as "its" / "this".
  function sayChat(text, row) {
    var own = row && row.kind === "deadline" ? row.deadline.id
      : row && row.kind === "task" && row.task.anchor > 0 ? row.task.anchor : -1
    return String(text || "").replace(/#(\d+)(['’]s)?(?![\w-])/g, function (m, n, poss) {
      var id = parseInt(n, 10)
      if (id === own) return poss ? "its" : "this one"
      var d = dl.items.filter(function (x) { return x.id === id })[0]
      return d ? "“" + d.title + "”" + (poss || "") : m
    })
  }
  function chatState(row) {
    var c = root.chatOf(row)
    if (!c) return ""
    if ((c.hash && (root.runningHash === c.hash || root.queued.some(function (q) { return q.hash === c.hash })))
        || (root.talking && root.talkData && root.talkData.thread === c.thread)) return "thinking"
    if (c.role !== "agent" || (c.who === "margin" && c.read)) return "read"
    var seen = Date.parse(root.chatSeen[c.thread] || "")
    return isNaN(seen) || Date.parse(c.at) > seen ? "unread" : "read"
  }
  function markChatSeen(d) {
    var turns = d && d.turns ? d.turns : []
    var at = ""
    for (var i = 0; i < turns.length; i++) if (turns[i].at && (at === "" || Date.parse(turns[i].at) > Date.parse(at))) at = turns[i].at
    if (!d || !d.thread || at === "" || root.chatSeen[d.thread] === at) return
    var m = JSON.parse(JSON.stringify(root.chatSeen))   // a new object, so the rows hear it
    m[d.thread] = at
    root.chatSeen = m
    root.savePageState()
  }
  property bool projectOpen: false   // the sidebar is showing one project's view
  property var sections: []          // [{ date, line, heading, title, sub, preview, open, done }]
  property string projectTag: ""
  property string projectFolder: ""   // its folder in the vault (`projects/thesis_itu`), "" when none
  property string projectName: ""
  property int sectionFocus: 0
  // The project's filed documents above its sections (docs/agent.md, slice
  // 4): -1 while the keys are on the sections, else the document picked.
  property int docFocus: -1
  // The open project's papers (plan.md item 5's first part, 2026-11-16):
  // every reading note carrying its tag (`longhand-read papers`), between
  // its documents and its sections; -1 when the keys are not on them.
  property var projectPapers: []
  property int projectPaperFocus: -1
  // The project's view as one list (ProjectView.js, 2026-11-16): its page,
  // what is open, then this week's page and its writing and reading, the
  // days before folded (2026-11-21), then the shelf and the files folded.
  // The selection is a row's key, so it holds when the list is read again.
  // The day is read when the list is: the sections are read again often
  // enough that a week turning over at midnight shows by morning.
  property string projectRowKey: ""
  property var projectFolds: ({ shelf: false, files: false, open: false, earlier: false, get: false, refs: false, tidy: false, added: true })
  readonly property var projectRows: PV.rows(root.sections, root.projectPapers, root.projectOpen ? root.projectDocs() : [],
    { shelf: root.projectFolds.shelf, files: root.projectFolds.files, open: root.projectFolds.open, get: root.projectFolds.get, refs: root.projectFolds.refs, tidy: root.projectFolds.tidy, added: root.projectFolds.added,
      earlier: root.projectFolds.earlier, iso: root.sectionIso, name: root.projectName, zotero: root.projectHasZotero,
      today: Qt.formatDate(new Date(root.sideNow), "yyyy-MM-dd") })
  readonly property var projectRow: PV.find(root.projectRows, root.projectRowKey)
  readonly property var projectPaperCounts: PV.paperCounts(root.projectPapers)
  // Nothing in it but its two pages; and while its lists are being read.
  readonly property bool projectBare: root.projectRows.every(function (r) { return r.kind === "page" || r.kind === "cap" })
  readonly property bool projectReading: sectionsProc.running || projectPapersProc.running
  readonly property string projectFocusKey: root.projectRow ? root.projectRow.key : ""
  function sectionIso(s) {
    var p = svc.configured ? Days.parse(s.date, svc.dailyFormat()) : null
    return p ? Qt.formatDate(p.date, "yyyy-MM-dd") : String(s.date)
  }
  // A day given as YYYY-MM-DD, said as a section's day is.
  function isoWhen(iso) {
    var d = new Date(iso + "T12:00:00")
    if (isNaN(d.getTime())) return iso
    return root.dayWhen(d)
  }
  // "Thu 26 Nov · yesterday", by the sidebar's minute, so a list left open
  // past midnight says it again.
  function dayWhen(d) {
    var now = new Date(root.sideNow)
    var age = Math.round((new Date(now.toDateString()) - new Date(d.toDateString())) / 86400000)
    return Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "ddd d MMM" : "ddd d MMM yyyy")
      + (age === 0 ? " · today" : age === 1 ? " · yesterday" : "")
  }
  // The row picked, by its key; the older foci follow it (the live tests
  // and the sections' refresh read them).
  function pickProjectRow(key) {
    root.projectRowKey = key
    var r = PV.find(root.projectRows, key)
    root.docFocus = -1
    root.projectPaperFocus = -1
    if (r && (r.kind === "section" || r.kind === "box")) root.sectionFocus = r.index
  }
  property bool projectHasZotero: false
  function refreshProjectPapers() {
    if (!root.projectOpen || root.projectTag === "") { root.projectPapers = []; root.projectHasZotero = false; return }
    if (projectPapersProc.running) { projectPapersAgain.restart(); return }
    projectPapersProc.tag = root.projectTag
    // With the project's folder, its PDFs too, marked or not (2026-11-16).
    projectPapersProc.command = [svc.readBin, "papers", "--tag", root.projectTag]
      .concat(root.projectFolder !== "" ? ["--dir", root.projectFolder] : [])
    projectPapersProc.running = true
  }
  Timer { id: projectPapersAgain; interval: 300; onTriggered: root.refreshProjectPapers() }
  Process {
    id: projectPapersProc
    property string tag: ""
    stdout: StdioCollector {
      id: projectPapersOut
      onStreamFinished: {
        if (projectPapersProc.tag !== root.projectTag) return
        // All of them: ProjectView sorts papers from the folder's own
        // documents, and leaves out a note whose PDF is gone.
        try {
          var gotPapers = JSON.parse(projectPapersOut.text)
          root.projectPapers = gotPapers.papers || []
          root.projectHasZotero = !!gotPapers.hasZotero       // its Zotero collection, empty or not
        } catch (e) { /* kept as they were */ }
        // Its PDFs not looked at yet are given their keys (agent/pdfkeys.py).
        root.lookupPdfKeys(root.projectPapers.filter(function (r) { return r.pdf && r.key && (r.key.state === "new" || r.key.state === "due") })
                                              .map(function (r) { return r.pdf }))
      }
    }
  }

  // Your reading written back into Zotero (2026-12-09, Pedro: "writing
  // notes and tags back into Zotero, let's go for this one";
  // agent/zoteronotes.py): a Zotero PDF's marks, a moment after each
  // change, become one note on its paper, its projects the paper's tags.
  // On unless turned off in Settings (Notes, "Your reading in Zotero").
  readonly property bool zoteroWriteOn: root.settingsData.zoteroWrite !== undefined ? root.settingsData.zoteroWrite !== false
    : !(svc.config && svc.config.zotero && svc.config.zotero.write === false)
  function toggleZoteroWrite() {
    var cur = root.readSettings()
    cur.zoteroWrite = !root.zoteroWriteOn
    root.saveSettings(cur)
    root.used("zotero-write", cur.zoteroWrite ? "on" : "off")
  }
  property var zoteroSendQueue: []      // [{pdf, force}]
  signal zoteroSent(var got)
  function sendToZotero(rel, force) {
    if (rel === "" || (!root.zoteroWriteOn && !force)) return
    if (root.zoteroSendQueue.some(function (j) { return j.pdf === rel && (j.force || !force) })) return
    root.zoteroSendQueue = root.zoteroSendQueue.filter(function (j) { return j.pdf !== rel }).concat([{ pdf: rel, force: !!force }])
    if (force) zoteroSendSoon.stop()
    if (force) root.nextZoteroSend(); else zoteroSendSoon.restart()
  }
  function zoteroSending(rel) {
    return (zoteroSendProc.running && zoteroSendProc.job.pdf === rel) || root.zoteroSendQueue.some(function (j) { return j.pdf === rel })
  }
  // A few seconds after the last mark: several marks in a row, one write.
  Timer { id: zoteroSendSoon; interval: 2500; onTriggered: root.nextZoteroSend() }
  function nextZoteroSend() {
    if (zoteroSendProc.running || root.zoteroSendQueue.length === 0 || !svc.configured) return
    zoteroSendProc.job = root.zoteroSendQueue[0]
    root.zoteroSendQueue = root.zoteroSendQueue.slice(1)
    zoteroSendProc.command = [svc.readBin, "zotero-send", "--pdf", zoteroSendProc.job.pdf].concat(zoteroSendProc.job.force ? ["--force"] : [])
    zoteroSendProc.running = true
  }
  Process {
    id: zoteroSendProc
    property var job: ({ pdf: "", force: false })
    stdout: StdioCollector {
      id: zoteroSendOut
      onStreamFinished: {
        var got = null
        try { got = JSON.parse(zoteroSendOut.text) } catch (e) { got = null }
        if (got) root.zoteroSent(got)
        zoteroSendNext.restart()
      }
    }
    // Its output may end before it does: the next is started once it has
    // (2026-12-09 review: the queue stalled when `running` was still true).
    onRunningChanged: if (!running) zoteroSendNext.restart()
  }
  Timer { id: zoteroSendNext; interval: 0; onTriggered: root.nextZoteroSend() }

  // Citation keys for the vault's own PDFs (2026-12-09, Pedro: "go ahead
  // with the two"; agent/pdfkeys.py): a PDF in no Zotero library and no
  // .bib is looked up by the DOI it names, in the background, as it opens
  // or as its project lists it; once a run each. A DOI the person pastes
  // (the PDF's foot) goes first. After each, the project's papers and the
  // cite list are read again, and the PDF's foot is told (pdfKeysGot).
  property var pdfKeysAsked: ({})
  property var pdfKeysQueue: []
  signal pdfKeysGot(var papers, bool given)
  function lookupPdfKeys(rels) {
    var fresh = []
    for (var i = 0; i < rels.length; i++) if (!root.pdfKeysAsked[rels[i]] && fresh.indexOf(rels[i]) < 0) fresh.push(rels[i])
    if (fresh.length === 0) return
    var asked = Object.assign({}, root.pdfKeysAsked)
    fresh.forEach(function (r) { asked[r] = true })
    root.pdfKeysAsked = asked
    root.pdfKeysQueue = root.pdfKeysQueue.concat([{ rels: fresh, doi: "" }])
    root.nextPdfKeys()
  }
  function givePdfDoi(rel, doi) {
    if (rel === "" || doi.trim() === "") return
    root.used("pdf", "pdf-key-doi")
    root.pdfKeysQueue = [{ rels: [rel], doi: doi.trim() }].concat(root.pdfKeysQueue)
    root.nextPdfKeys()
  }
  function pdfKeyBusy(rel) {
    return (pdfKeysProc.running && pdfKeysProc.job.rels.indexOf(rel) >= 0)
      || root.pdfKeysQueue.some(function (j) { return j.rels.indexOf(rel) >= 0 })
  }
  function nextPdfKeys() {
    if (pdfKeysProc.running || root.pdfKeysQueue.length === 0 || !svc.configured) return
    pdfKeysProc.job = root.pdfKeysQueue[0]
    root.pdfKeysQueue = root.pdfKeysQueue.slice(1)
    pdfKeysProc.command = [svc.readBin, "pdf-keys", "--pdfs", pdfKeysProc.job.rels.join("\n")]
      .concat(pdfKeysProc.job.doi !== "" ? ["--doi=" + pdfKeysProc.job.doi] : [])
    pdfKeysProc.running = true
  }
  Process {
    id: pdfKeysProc
    property var job: ({ rels: [], doi: "" })
    stdout: StdioCollector {
      id: pdfKeysOut
      onStreamFinished: {
        var lines = pdfKeysOut.text.split("\n").filter(function (l) { return l.trim() !== "" })
        var got = null
        try { got = JSON.parse(lines[lines.length - 1]) } catch (e) { got = null }
        if (got && got.papers) {
          root.pdfKeysGot(got.papers, pdfKeysProc.job.doi !== "")
          if (got.papers.some(function (p) { return p.citekey })) root.loadCites(true)
          if (root.projectOpen) root.refreshProjectPapers()
        }
        pdfKeysNext.restart()
      }
    }
    onRunningChanged: if (!running) pdfKeysNext.restart()      // as zoteroSendProc's
  }
  Timer { id: pdfKeysNext; interval: 0; onTriggered: root.nextPdfKeys() }
  property var pendingSection: null  // a heading to land on once its note is open
  property var tasks: []
  onTasksChanged: {
    if (root.cardOpen) cardRefetch.restart()
    if (root.dayMention) root.updateDayMention(!!root.dayMention.margin)
    root.movesRead()
  }
  property var raised: []
  // What the dashboard changed, newest last, for Ctrl+Z: a tick, a drop, a
  // priority, a day, words, a grade, a box set aside, a document filed —
  // each with the words that say it (`say`), so taking it back says what
  // came back. Until 2026-11-27 only ticks, drops and filing were kept,
  // and Ctrl+Z after anything else silently took back an older tick.
  property var tickHistory: []
  function rememberUndo(entry) { root.carrying = ""; root.tickHistory = root.tickHistory.concat([entry]).slice(-100) }
  property bool showShelf: false      // the "set aside" band unfolded
  // A tick from the dashboard is drawn at once, before the note is written
  // and the list read again (rowKey → true), and the row that was just
  // ticked plays the tick; the list waits for it (holdTasksUntil).
  // What the agent proposes or asks, open (`longhand-agent proposals`), and
  // the do-dates it proposed that were accepted lately (key -> date), whose
  // pills carry its tint. docs/agent.md, slice 2.
  property var proposals: []
  property var agentDates: ({})

  // The day conversation (docs/agent.md, "The day conversation",
  // 2026-10-21): the student talks to the day, not to a line, in the right
  // pane — from anywhere (Ctrl+J), from a block pointing at it
  // (Ctrl+Shift+Enter), or by the seal. The day is the pane's home: a
  // block's or a task's conversation is a room stepped into on purpose, and
  // leaving it comes back here. The open note's day is shown (a past day's,
  // read-only); only today's is talked in.
  property bool dayOpen: false
  // What the next message points at (docs/agent.md, "One conversation",
  // slice 2, 2026-11-18): the chips above the box, each seen before it is
  // sent and removable. `dayRefs` are the ones put there (`@`, or a block
  // pointed at): { date, hash | line, head, kind }, a block of the open
  // note or a task from another day's; or { file, head, kind }, a note or
  // a paper. Before them, dimmer, what the student is looking at (`dayAuto`):
  // the selected task beside the dashboard, the block under the cursor in
  // the note. It follows the selection until typing starts, is then fixed
  // for that message, and can be let go like any other.
  property var dayRefs: []
  function refKey(r) { return !r ? "" : r.file ? "f:" + r.file : (r.date || "") + ":" + (r.hash || ("L" + r.line)) }
  function refToday(r) { return !!r && !!r.hash && (!r.date || r.date === root.todayStamp) }
  readonly property string dayBlock: { for (var i = 0; i < root.dayRefs.length; i++) if (root.refToday(root.dayRefs[i])) return root.dayRefs[i].hash; return "" }
  readonly property string dayBlockText: { for (var i = 0; i < root.dayRefs.length; i++) if (root.refToday(root.dayRefs[i])) return root.dayRefs[i].head; return "" }
  property bool dayAutoOff: false       // the automatic chip was let go, until the selection moves
  property var dayAutoHeld: null        // …or fixed, since typing started
  readonly property var dayAutoNow: {
    if (!root.dayShown || root.noteRoom || root.paper.room || !root.dayCanSend) return null
    if (root.dashOpen) {
      var row = root.taskRows[root.taskFocus]
      var t = !row ? null : row.kind === "task" ? row.task : row.kind === "deadline" ? root.taskOfAnchor(row.deadline.id) : null
      return t && t.key && !t.private && t.date ? { date: t.date, line: t.line, head: root.taskName(t), kind: "task", auto: true } : null
    }
    // A note from Files the agent may see: the note itself (2026-12-01: it
    // has no chat of its own any more).
    if (root.centerView === "note" && !root.dayNote && !root.pdfShown && root.noteShared)
      return { file: root.noteRel, kind: "note", head: root.fileName(root.noteRel), auto: true }
    if (root.centerView !== "note" || !root.dayNote || root.currentHash === "" || !root.agentOn) return null
    // The block under the cursor, whatever it is (the student's call,
    // 2026-11-18: a paragraph too, not only a box) — never an empty one, a
    // private one, or the frontmatter.
    var b = root.blockBounds(root.currentHash)
    if (!b || b.private || b.kind === "frontmatter" || b.text.trim() === "") return null
    return { date: svc.noteDate, hash: root.currentHash, head: root.blockHead(root.currentHash),
             kind: /^\s*[-*+] \[.\] /.test(b.text.split("\n")[0]) ? "task" : "block", auto: true }
  }
  readonly property string dayAutoKey: root.refKey(root.dayAutoNow)
  onDayAutoKeyChanged: root.dayAutoOff = false
  readonly property var dayAuto: root.dayAutoHeld ? root.dayAutoHeld : root.dayAutoOff ? null : root.dayAutoNow
  readonly property var dayChips: {
    var a = root.dayAuto, k = root.refKey(a)
    var own = root.dayRefs
    return (a && !own.some(function (r) { return root.refKey(r) === k || (r.hash && r.hash === a.hash) }) ? [a] : []).concat(own)
  }
  function addDayRef(r) {
    var k = root.refKey(r)
    if (root.dayRefs.some(function (x) { return root.refKey(x) === k })) return
    // A note's own chat points at one block of it (`note --block`), and at
    // other notes and papers (`note --refs`, 2026-11-19) and tasks of any
    // day (2026-12-03) besides. Its own blocks carry no date.
    root.dayRefs = !root.noteRoom ? root.dayRefs.concat([r]).slice(-6)
      : r.file || r.date ? root.dayRefs.concat([r]).slice(-6)
      : root.dayRefs.filter(function (x) { return !!x.file || !!x.date }).concat([r])
  }
  // The chips the day's box shows: a note's own chat shows only what was
  // pointed at, never the automatic one (DayPane's Chips).
  readonly property var dayChipsShown: root.noteRoom ? root.dayRefs : root.dayChips
  // The chips by keys (2026-11-30, "how can we unselect a block without
  // clicking the pill?"). Backspace at the start of the box: in an empty
  // box it lets go of the last chip at once (as since 2026-11-18); with
  // words after the cursor the first press marks the chip and the second
  // lets it go, so a stray Backspace never loses one unseen (Gmail's and
  // Slack's recipient chips). Any other key takes the mark back.
  property string chipMarked: ""        // "day" or "margin": that box's last chip is marked
  function chipKey(pane, event, field, count, drop) {
    if (event.key !== Qt.Key_Backspace || (event.modifiers || 0) !== Qt.NoModifier || count === 0) return false
    if (field.readOnly || field.cursorPosition !== 0 || field.selectedText !== "") return false
    if (field.text !== "" && root.chipMarked !== pane) { root.chipMarked = pane; return true }
    root.chipMarked = ""
    drop()
    root.learnt("chipDrop")
    return true
  }
  function unmarkChip(pane, event) {
    var k = event.key
    if (root.chipMarked !== pane || k === Qt.Key_Backspace || k === Qt.Key_Shift || k === Qt.Key_Control
        || k === Qt.Key_Alt || k === Qt.Key_Meta) return
    root.chipMarked = ""
  }
  // A click on a chip: it goes, and its name from the sentence (ChatField).
  function dropDayChipAt(i) {
    var r = (root.noteRoom ? root.dayRefs : root.dayChips)[i]
    if (r) dayPane.dayFieldRef.dropMention(root.refKey(r))
    if (root.noteRoom) root.dayRefs = root.dayRefs.filter(function (x, k) { return k !== i })
    else root.dropDayChip(i)
  }
  function dropDayChip(i) {
    var c = root.dayChips[i]
    if (!c) return false
    if (c.auto) { root.dayAutoHeld = null; root.dayAutoOff = true; root.used("chip", "auto-removed") }
    else { var k = root.refKey(c); root.dayRefs = root.dayRefs.filter(function (r) { return root.refKey(r) !== k }); root.used("chip", "removed") }
    return true
  }
  // Typing fixes the automatic chip: what was being looked at when the
  // message began is what it is about, wherever the selection goes next.
  function dayTyped(text) {
    if (String(text) === "") { root.dayAutoHeld = null; return }
    if (!root.dayAutoHeld && !root.dayAutoOff && root.dayAutoNow) root.dayAutoHeld = root.dayAutoNow
  }
  // The pane's two views (the same design). "Everything" is the day's
  // chat grown: above its turns, the earlier days folded to a line each
  // (unfolded: that day's places, a line each); among them, in the order
  // said, today's other places — a task's chat, a paper's — folded to
  // their last words. A line opens what it is about ("about this": a
  // task's chat beside the dashboard, a paper's, a note's). From
  // `longhand-agent conversation --view`, read when the pane shows and
  // after each answer.
  property var convoView: null
  property string dayFoldKey: ""        // the folded line the keys are on; "": the box
  readonly property bool convoShown: root.dayShown && !root.noteRoom && !root.paper.room && svc.configured
  onConvoShownChanged: {
    root.dayFoldKey = ""
    root.historyShown = root.historyStep
    if (root.convoShown) { root.loadConvoView(); root.loadRefFiles() }
  }
  // The notes and papers `@` may point at in the day's chat: those the
  // agent may see anyway (`conversation --files`), read each time the pane
  // shows. A private note is talked about in its own chat only.
  property var refFiles: []
  // Each one's name as it is shown everywhere (agent/names.py, 2026-11-19):
  // "Moser et al. 2023", a note's heading. A quote of another paper and a
  // file the agent read are said by it; the file's name until it is read.
  readonly property var refNames: {
    var out = {}
    for (var i = 0; i < root.refFiles.length; i++) out[root.refFiles[i].rel] = root.refFiles[i].name
    return out
  }
  function fileName(rel) {
    var p = String(rel || "")
    // Either separator: an export's whole path on Windows has "\" (the
    // header said "C:\Users\…\Downloads\Diary 1" for "Diary 1").
    return root.refNames[p] || p.replace(/^.*[\\\/]/, "").replace(/\.(md|pdf)$/i, "")
  }
  // One `@` row: its kind, its name, a paper's title where there is room.
  function refItem(f) {
    return { file: f.rel, kind: f.kind, name: f.name, head: f.kind + " · " + f.name + (f.title ? " · " + f.title : "") }
  }
  function refMatches(f, q) {
    return q === "" || [f.name, f.title || "", f.rel].some(function (x) { return String(x).toLowerCase().indexOf(q) >= 0 })
  }
  onRefFilesChanged: if (root.dayMention) Qt.callLater(function () { root.updateDayMention(!!root.dayMention && !!root.dayMention.margin) })
  function loadRefFiles() {
    if (refFilesProc.running) { refFilesAgain.restart(); return }
    refFilesProc.command = [svc.runner, "conversation", "--files"]
    refFilesProc.running = true
  }
  Process {
    id: refFilesProc
    stdout: StdioCollector {
      onStreamFinished: { try { root.refFiles = JSON.parse(text).files || []; root.refFilesFor = root.refFilesWant } catch (e) {} }
    }
  }
  Timer { id: refFilesAgain; interval: 400; onTriggered: root.loadRefFiles() }
  onWorkingChanged: if (!root.working && root.convoShown) root.loadConvoView()
  function loadConvoView() {
    if (convoViewProc.running) return
    convoViewProc.command = [svc.runner, "conversation", "--view"]
    convoViewProc.running = true
  }
  Process {
    id: convoViewProc
    stdout: StdioCollector {
      onStreamFinished: { try { root.convoView = JSON.parse(text) } catch (e) {} }
    }
  }
  readonly property var convoDays: root.convoShown && root.convoView ? (root.convoView.days || []) : []
  // One chat that scrolls up into the days before (2026-11-21, the
  // grilling's "one conversation, continuous, with a divider between
  // days"; it had become fourteen folded lines of counts above today). The
  // last few days are drawn whole above today's turns, a rule between
  // days; scrolling to the top brings HISTORY_STEP more, up to the days
  // the runner gives. Display only: today's session starts fresh, and the
  // agent looks back itself (`recall`) when a message points at them.
  readonly property int historyStep: 3
  property int historyShown: historyStep
  readonly property var historyDays: root.convoDays.slice(Math.max(0, root.convoDays.length - root.historyShown))
  readonly property bool historyMore: root.historyShown < root.convoDays.length
  function moreHistory() {
    if (!root.historyMore) return false
    root.historyShown = Math.min(root.convoDays.length, root.historyShown + root.historyStep)
    root.used("view", "history-more")
    return true
  }
  // What the history draws, in order: a rule for each day, then its own
  // chat's turns and its other places (a line each), as they were said.
  readonly property var historyRows: {
    var out = []
    root.historyDays.forEach(function (d) {
      out.push({ kind: "day", label: d.label, date: d.date })
      var rows = []
      ;(d.said || []).forEach(function (t, i) { rows.push({ at: String(t.at || ""), n: i, row: { kind: "turn", t: t } }) })
      ;(d.groups || []).forEach(function (g, i) {
        rows.push({ at: String(g.at || ""), n: 1000 + i, row: { kind: "fold", g: g, key: "g:" + d.date + ":" + g.thread } })
      })
      rows.sort(function (a, b) { return a.at < b.at ? -1 : a.at > b.at ? 1 : a.n - b.n })
      var last = 0
      rows.forEach(function (x) {
        var ms = root.sittingMs(x.at)
        if (last > 0 && ms - last > root.sittingGapMs) out.push({ kind: "sitting", label: root.sittingLabel(ms) })
        if (ms > last) last = ms
        out.push(x.row)
      })
    })
    return out
  }
  readonly property var historyTurns: root.historyRows.filter(function (r) { return r.kind === "turn" }).map(function (r) { return r.t })
  readonly property string todayLabel: "Today · " + Qt.formatDate(new Date(), "ddd d MMM")
  readonly property var convoToday: root.convoShown && root.convoView ? (root.convoView.groups || []) : []
  // Today's other places said before the day's turn `i` (after the one
  // before it); `i` past the last: those said since.
  function convoBefore(i) {
    var turns = root.dayTurns, gs = root.convoToday
    if (gs.length === 0) return []
    var lower = i > 0 && turns[i - 1] ? String(turns[i - 1].at || "") : ""
    var upper = i < turns.length ? String(turns[i].at || "9") : "9"
    // A turn with no time yet (sent, not written): nothing is before it
    // that is not before the end.
    if (i < turns.length && !turns[i].at) return []
    if (i >= turns.length) for (var j = turns.length - 1; j >= 0 && lower === ""; j--) lower = String(turns[j].at || "")
    return gs.filter(function (g) { return String(g.at) > lower && String(g.at) <= upper })
  }
  // The folded lines the keys go up through from the box: the shown days'
  // other places, then today's.
  readonly property var convoRows: {
    var out = []
    root.historyRows.forEach(function (r) { if (r.kind === "fold") out.push({ key: r.key, group: r.g }) })
    root.convoToday.forEach(function (g) { out.push({ key: "g::" + g.thread, group: g }) })
    return out
  }
  function sayFold(g) {
    if (g.kind === "proposals") return "proposals · " + g.name + " · " + g.turns + " waiting"
    return (g.kind ? g.kind + " · " : "") + (g.name || "…") + " · " + g.turns + (g.turns === 1 ? " turn" : " turns")
  }
  function sayFoldLast(g) { return g.text ? (g.role === "agent" ? "◇ " : "you: ") + g.text : "" }
  function convoAct(key) {
    var row = null
    for (var i = 0; i < root.convoRows.length; i++) if (root.convoRows[i].key === key) row = root.convoRows[i]
    if (!row) return
    root.openConvo(row.group.open)
  }
  // "About this": what a folded line is about, opened where it is talked
  // about — a task's chat beside the dashboard, a paper's or a note's
  // room, a day's note.
  function openConvo(o) {
    if (!o || !o.kind) { root.showHint("nothing to open for this"); return }
    root.used("view", "about-" + o.kind)
    root.dayFoldKey = ""
    // What planning proposed: settled where it is listed, the dashboard.
    if (o.kind === "asks") {
      if (!root.dashOpen) root.toggleDash()
      root.clickAgentChip()
      return
    }
    if (o.kind === "task") {
      var t = null
      for (var i = 0; i < root.tasks.length && !t; i++) if (root.tasks[i].key === o.key) t = root.tasks[i]
      if (t && !t.private) {
        if (!root.dashOpen) root.toggleDash()
        root.openTaskTalk(t)
      } else if (o.date) { root.openNote(o.date); root.showHint("that task is closed: this is its note") }
      else root.showHint("that task is closed")
      return
    }
    if (o.kind === "file") { if (/\.pdf$/i.test(o.rel)) root.openPdf(o.rel); else root.openFile(o.rel, false); return }
    if (o.date) root.openNote(o.date)
  }

  // What was said elsewhere about the task or block a chat is about (the
  // same design: "about this" is every turn that mentions the thing, not
  // only this place's): the day's chat pointing at it, another day's
  // margin for the same task. `longhand-agent conversation --elsewhere`.
  property var elsewhere: null
  readonly property string elsewhereWant: {
    if (root.talkOpen) {
      var d = root.talkData
      if (!d || !d.thread || "?~#".indexOf(String(d.thread).charAt(0)) >= 0) return ""
      return d.thread + "|" + (d.chat ? d.chat.date + "|" + d.chat.hash : "|")
    }
    if (root.marginOpen && root.dayNote && (root.currentRec !== "" || root.currentHash !== ""))
      return "|" + svc.noteDate + "|" + (root.currentRec !== "" ? root.currentRec : root.currentHash)
    return ""
  }
  property string elsewhereFor: ""
  onElsewhereWantChanged: root.loadElsewhere()

  // The margin's box is one box for every block and task, so what is
  // written in it is kept per thing (2026-11-28, the agent pane pass): the
  // cursor moved to another block took the draft along, a reply half
  // written was dropped and its words left in the next block's box. Moving
  // away keeps the words, the chips and the replies with what they were
  // about; coming back gives them back. A block whose words are edited is
  // still the same block: its draft stays in the box. Kept while the page
  // is open, as the box's words always were.
  readonly property string marginSubject: root.talkOpen ? (root.talkThread !== "" ? "talk:" + root.talkThread : "")
    : root.marginOpen && root.currentHash !== "" ? "block:" + svc.noteDate + ":" + root.currentHash : ""
  property var marginDrafts: ({})
  property string marginDraftFor: ""
  onMarginSubjectChanged: root.swapMarginDraft()
  function marginDraftNow() {
    var f = margin.chatFieldRef
    var d = { text: String(f.text), mentions: f.liveMentions.slice(), refs: root.marginRefs.slice(), replies: root.marginReplies.slice(),
              replying: root.marginReplying, stash: root.marginStash }
    return d.text.trim() !== "" || d.refs.length > 0 || d.replies.length > 0 || d.replying ? d : null
  }
  function swapMarginDraft() {
    var now = root.marginSubject, was = root.marginDraftFor
    if (now === was) return
    root.marginDraftFor = now
    // The same block, its words edited (its hash is its words): the box
    // stays as it is.
    if (was.indexOf("block:") === 0 && now.indexOf("block:") === 0) {
      var wasHash = was.slice(was.lastIndexOf(":") + 1)
      if (was.split(":")[1] === now.split(":")[1] && root.blockBounds(wasHash) === null) return
    }
    var all = {}
    for (var k in root.marginDrafts) all[k] = root.marginDrafts[k]
    if (was !== "") { var d = root.marginDraftNow(); if (d) all[was] = d; else delete all[was] }
    var back = now !== "" ? all[now] : null
    if (back) delete all[now]
    root.marginDrafts = all
    var f = margin.chatFieldRef
    f.mentions = []
    f.text = back ? back.text : ""
    f.cursorPosition = f.text.length
    if (back && back.mentions.length > 0) f.mentions = back.mentions
    root.marginRefs = back ? back.refs : []
    root.setReplies("margin", back ? back.replies : [])
    root.setReplying("margin", back ? back.replying : null, back ? back.stash : "")
  }
  // A message that failed while the margin was on something else: kept
  // with what it was about, before whatever was written there since.
  function keepMarginDraft(subject, p) {
    if (!subject || !p) return
    var all = {}
    for (var k in root.marginDrafts) all[k] = root.marginDrafts[k]
    var old = all[subject] || { text: "", mentions: [], refs: [], replies: [], replying: null, stash: "" }
    var text = p.raw !== undefined ? p.raw : p.text
    all[subject] = { text: old.text.trim() === "" ? text : text + "\n" + old.text,
                     mentions: old.text.trim() === "" ? (p.mentions || []) : [],
                     refs: (p.savedRefs || []).concat(old.refs), replies: (p.replies || []).concat(old.replies),
                     replying: old.replying, stash: old.stash }
    root.marginDrafts = all
  }
  function loadElsewhere() {
    var w = root.elsewhereWant
    if (w === root.elsewhereFor && root.elsewhere) return
    if (w.split("|")[0] !== root.elsewhereFor.split("|")[0] || w === "") root.elsewhere = null
    if (w === "" || !svc.configured) { root.elsewhereFor = ""; return }
    var parts = w.split("|")
    var cmd = [svc.runner, "conversation", "--elsewhere"]
    if (parts[0] !== "") cmd = cmd.concat(["--task", parts[0]])
    if (parts[1] !== "" && parts[2] !== "") cmd = cmd.concat(["--date", parts[1], "--hash", parts[2]])
    elsewhereProc.wanted = w
    if (elsewhereProc.running) return
    elsewhereProc.asked = w
    elsewhereProc.command = cmd
    elsewhereProc.running = true
  }
  Process {
    id: elsewhereProc
    property string asked: ""
    property string wanted: ""
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          root.elsewhere = d
          root.elsewhereFor = elsewhereProc.asked
        } catch (e) {}
      }
    }
    onExited: function (code, status) { if (elsewhereProc.wanted !== elsewhereProc.asked) Qt.callLater(root.loadElsewhere) }
  }
  readonly property var elsewhereTurns: root.elsewhere && root.elsewhereFor === root.elsewhereWant ? (root.elsewhere.turns || []) : []
  // "About this", one stream: a task's or a block's own turns, and those
  // said about it anywhere else (from the log), in the order said. A turn
  // with no time keeps its place after the one before it.
  function streamed(own, wrap) {
    var rows = [], last = ""
    own.forEach(function (r, i) {
      var at = r.turn ? String(r.turn.at || "") : r.at !== undefined ? String(r.at || "") : ""
      last = at || last
      rows.push({ at: last, n: i, row: r })
    })
    root.elsewhereTurns.forEach(function (e, i) {
      rows.push({ at: String(e.at || ""), n: -1000 + i, row: wrap(Object.assign({ elsewhere: true }, e)) })
    })
    rows.sort(function (a, b) { return a.at < b.at ? -1 : a.at > b.at ? 1 : a.n - b.n })
    return rows.map(function (x) { return x.row })
  }
  readonly property var talkStream: root.talkOpen ? root.streamed(root.talkTurns, function (e) { return e }) : []
  readonly property var marginStream: root.marginOpen ? root.streamed(root.marginRows, function (e) { return { turn: e } }) : root.marginRows

  // What a task's or a block's chat is about, as its one chip; letting it
  // go leaves for the day's chat with what was typed.
  readonly property var aboutChip: {
    if (root.talkOpen) {
      if (!root.talkData) return null
      return { kind: root.talkItem ? (root.talkItem.kind === "question" ? "question" : "proposal") : "task", head: root.talkData.title || "", auto: true }
    }
    if (root.marginOpen && root.dayNote && root.currentHash !== "") {
      var b = root.blockBounds(root.currentHash)
      return { kind: b && /^\s*[-*+] \[.\] /.test(b.text.split("\n")[0]) ? "task" : "block", head: root.blockHead(root.currentHash), auto: true }
    }
    return null
  }
  // What was written goes with it, after what the day's box held — and
  // the chips and replies too (2026-11-28: the day's own draft was written
  // over, and the rest dropped).
  // `block`: a block's reply open in the margin, whose box sends into the
  // one chat with the block attached (2026-12-01: a block has no chat of
  // its own); `send`: and sends what was written there.
  function aboutToDay(block, send) {
    if (root.marginReplying) root.cancelReply("margin")
    if (send && root.dayThinking) {
      root.showHint("the agent is still answering · " + root.keyName("marginBack") + " stops it")
      return
    }
    var text = String(margin.chatFieldRef.text || "")
    var mentions = margin.chatFieldRef.liveMentions.slice()
    var refs = root.marginRefs.slice(), replies = root.marginReplies.slice()
    var hadText = String(dayPane.dayFieldRef.text || "")
    var hadMentions = dayPane.dayFieldRef.liveMentions.slice()
    var hadRefs = root.dayRefs.slice()
    var hadReplies = root.dayReplies.slice()
    margin.chatFieldRef.text = ""
    root.marginRefs = []
    root.setReplies("margin", [])
    root.used("chip", block ? "about-to-chat" : "about-removed")
    root.openDay(block || "")
    Qt.callLater(function () {
      root.dayAutoHeld = null
      root.dayAutoOff = true
      var f = dayPane.dayFieldRef
      if (send) {
        // Send only what was written in the margin, keeping any unsent draft in today's box untouched.
        var blockChips = root.dayRefs.filter(function (r) { return block && r.hash === block })
        root.dayRefs = blockChips
        if (refs.length > 0) root.giveBackSent("day", { raw: "", savedRefs: refs })
        root.setReplies("day", replies)
        f.mentions = mentions
        if (root.sendDay(text)) {
          f.text = hadText
          f.mentions = hadMentions
          f.cursorPosition = hadText.length
          root.dayRefs = hadRefs
          root.setReplies("day", hadReplies)
          dayPane.toFoot()
          return
        }
        f.text = hadText
        f.mentions = hadMentions
        root.dayRefs = hadRefs
        root.setReplies("day", hadReplies)
      }
      if (text.trim() !== "") {
        var had = String(f.text)
        var sep = had.trim() === "" ? "" : (/\s$/.test(had) ? "" : " ")
        var shift = had.trim() === "" ? 0 : had.length + sep.length
        var curMentions = f.liveMentions.slice()
        f.text = had.trim() === "" ? text : had + sep + text
        if (mentions.length > 0) {
          f.mentions = curMentions.concat(mentions.map(function (m) {
            return { start: m.start + shift, len: m.len, query: m.query, key: m.key }
          }))
        }
        f.cursorPosition = f.text.length
      }
      if (refs.length > 0) root.giveBackSent("day", { raw: "", savedRefs: refs })
      if (replies.length > 0) root.setReplies("day", root.dayReplies.concat(replies))
    })
  }

  // Replying to passages of the agent's (2026-11-18; design A, chosen the
  // same evening after the first try lost a reply and had two boxes that
  // looked alike). Words picked in one of its answers make the pane's one
  // box a reply to them: a bar inside it says so, the passage stays lit and
  // numbered in the answer, and the box's keys change — Enter attaches,
  // Esc cancels. An attached reply is a pill over the box (click: edit it
  // again; ×: let it go) and the passage keeps its number; what the box
  // held before is set aside meanwhile and comes back. Enter with no reply
  // open sends the box's words with every reply attached, each under its
  // passage (`> …`). Per pane: the day's (with a note's and a paper's) and
  // the margin's (a block's, a task's). Kept by replacing the lists, never
  // in a copy (the first try's reply vanished so).
  property var dayReplies: []          // attached: [{ quote, text, at }]
  property var marginReplies: []
  property var dayReplying: null       // the reply the box is: { quote, at }
  property var marginReplying: null
  property string dayStash: ""         // what the box held before it was a reply
  property string marginStash: ""
  function repliesOf(pane) { return pane === "margin" ? root.marginReplies : root.dayReplies }
  function replyingOf(pane) { return pane === "margin" ? root.marginReplying : root.dayReplying }
  function replyField(pane) { return pane === "margin" ? margin.chatFieldRef : dayPane.dayFieldRef }
  function setReplies(pane, list) { if (pane === "margin") root.marginReplies = list; else root.dayReplies = list }
  function setReplying(pane, r, stash) {
    if (pane === "margin") { root.marginReplying = r; if (stash !== undefined) root.marginStash = stash }
    else { root.dayReplying = r; if (stash !== undefined) root.dayStash = stash }
  }
  function stashOf(pane) { return pane === "margin" ? root.marginStash : root.dayStash }
  // The number the reply being written will have: its place among them —
  // its own, while one attached is written again.
  function replyNumber(pane) {
    var r = root.replyingOf(pane)
    return r && r.was ? r.was.index + 1 : root.repliesOf(pane).length + 1
  }
  // "REPLY 2", or "REPLY 1 OF 3" while an earlier one is changed ("REPLY 2
  // OF 2" said nothing the first word did not).
  function replyLabel(pane) {
    var n = root.replyNumber(pane), all = root.repliesOf(pane).length + 1
    return "REPLY " + n + (n < all ? " OF " + all : "")
  }
  function addReply(pane, passage, at) {
    var q = String(passage || "").replace(/\s+/g, " ").trim()
    if (q === "") return
    if (q.length > 400) q = q.slice(0, 400).replace(/\s+\S*$/, "") + " …"
    var f = root.replyField(pane)
    var open = root.replyingOf(pane)
    if (open && String(f.text).trim() !== "" && !root.attachReply(pane)) return
    open = root.replyingOf(pane)
    // One being changed, left empty for another: back where it was.
    if (open && open.was) {
      var back = root.repliesOf(pane).slice()
      back.splice(Math.min(open.was.index, back.length), 0, { quote: open.quote, text: open.was.text, at: open.at })
      root.setReplies(pane, back)
      root.setReplying(pane, { quote: open.quote, at: open.at, was: null })
    }
    var stash = open ? root.stashOf(pane) : String(f.text)
    // A passage already answered: its reply back in the box, to change.
    var list = root.repliesOf(pane), had = -1
    for (var i = 0; i < list.length; i++) if (list[i].quote === q) had = i
    var text = had >= 0 ? list[had].text : ""
    if (had >= 0) root.setReplies(pane, list.filter(function (r, k) { return k !== had }))
    // An attached one taken back to change keeps its place: Esc puts it
    // back as it was, Enter where it was (2026-11-28: Esc lost it, Enter
    // moved it last and renumbered the others).
    root.setReplying(pane, { quote: q, at: String(at || (had >= 0 ? list[had].at : "")),
                             was: had >= 0 ? { index: had, text: list[had].text } : null }, stash)
    f.text = text
    f.cursorPosition = text.length
    Qt.callLater(function () { root.replyField(pane).forceActiveFocus() })
    root.used("reply", had >= 0 ? "edit" : pane)
  }
  // Enter while the box is a reply: attached, the box given back.
  function attachReply(pane) {
    var r = root.replyingOf(pane), f = root.replyField(pane)
    if (!r) return false
    var text = String(f.text).trim()
    if (text === "") { root.showHint("write your reply first · " + root.keyName("marginBack") + " cancels it"); return false }
    var list = root.repliesOf(pane).slice(), one = { quote: r.quote, text: text, at: r.at }
    if (r.was) list.splice(Math.min(r.was.index, list.length), 0, one)
    else list.push(one)
    root.setReplies(pane, list)
    var stash = root.stashOf(pane)
    root.setReplying(pane, null, "")
    f.text = stash
    f.cursorPosition = stash.length
    root.showHint("reply attached · " + root.keyName("chatSend") + " sends")
    root.used("reply", "attached")
    return true
  }
  function cancelReply(pane) {
    var r = root.replyingOf(pane)
    if (!r) return false
    if (r.was) {
      var list = root.repliesOf(pane).slice()
      list.splice(Math.min(r.was.index, list.length), 0, { quote: r.quote, text: r.was.text, at: r.at })
      root.setReplies(pane, list)
    }
    var f = root.replyField(pane), stash = root.stashOf(pane)
    root.setReplying(pane, null, "")
    f.text = stash
    f.cursorPosition = stash.length
    return true
  }
  function editReply(pane, i) {
    var r = root.repliesOf(pane)[i]
    if (r) root.addReply(pane, r.quote, r.at)
  }
  function dropReply(pane, i) {
    root.setReplies(pane, root.repliesOf(pane).filter(function (r, k) { return k !== i }))
    root.used("reply", "removed")
  }
  // The message, as sent and as kept: the box's words first (under no
  // quote, so never read as part of a reply), then each reply under its
  // passage. A reply still open in the box is attached first.
  function composed(pane, text) {
    var bits = root.repliesOf(pane).map(function (r) { return "> " + r.quote + "\n" + String(r.text).trim() })
    var main = String(text || "").trim()
    if (main !== "") bits.unshift(main)
    return bits.join("\n\n")
  }
  function clearReplies(pane) {
    root.setReplies(pane, [])
    root.setReplying(pane, null, "")
  }
  // The pane's box keys while it is a reply: Enter attaches, Esc cancels.
  function replyKey(pane, event) {
    if (!root.replyingOf(pane)) return false
    if (Sc.hit(event, "chatSend")) { root.attachReply(pane); return true }
    if (Sc.hit(event, "marginBack")) { root.cancelReply(pane); return true }
    return false
  }
  // The passages of one answer the student is replying to, or has: lit
  // while written, numbered once attached, and once sent, numbered as the
  // message numbered them — for its words to be marked in the answer.
  function passageMarks(pane, at) {
    if (!at) return []
    var out = []
    root.repliesOf(pane).forEach(function (r, i) { if (r.at === at) out.push({ quote: r.quote, n: i + 1, state: "attached" }) })
    var open = root.replyingOf(pane)
    if (open && open.at === at) out.push({ quote: open.quote, n: root.replyNumber(pane), state: "open" })
    var sent = (pane === "margin" ? root.marginSent : root.daySent)[at] || []
    var hov = root.hoverQuote && root.hoverQuote.pane === pane ? root.hoverQuote.quote : null
    sent.forEach(function (s) {
      if (!out.some(function (o) { return o.quote === s.quote })) out.push({ quote: s.quote, n: s.n, state: s.quote === hov ? "hover" : "sent" })
    })
    return out
  }
  // Passages answered in sent messages, by the answer they came from (the
  // nearest before the message whose words hold them).
  function sentOf(turns) {
    var map = {}
    for (var i = 0; i < turns.length; i++) {
      var t = turns[i]
      if (!t || t.role === "agent" || !/(^|\n)> \S/.test(t.text || "")) continue
      var n = 0
      root.passageParts(t.text).forEach(function (p) {
        if (p.quote === "") return
        n++
        var want = root.plainWords(p.quote).replace(/ …$/, "")
        for (var k = i - 1; k >= 0; k--) {
          var a = turns[k]
          if (a && a.role === "agent" && a.at && root.plainWords(a.text).indexOf(want) >= 0) {
            (map[a.at] = map[a.at] || []).push({ quote: p.quote, n: n })
            break
          }
        }
      })
    }
    return map
  }
  // An answer to several replies, in its parts (2026-11-18, design A2):
  // the agent begins each with the passage's first words quoted (`> …`,
  // the runner's PASSAGES); each part is matched to the reply it answers —
  // the student's message just before, by the passage's words, else in
  // order — and drawn under a small bubble of the student's words. Null
  // when the answer has no such parts.
  function turnsOf(pane) {
    return pane === "margin" ? (root.talkOpen ? root.talkStream : root.marginStream.map(function (r) { return r.turn || {} }))
      : root.historyTurns.length > 0 ? root.historyTurns.concat(root.dayTurns) : root.dayTurns
  }
  function answerParts(pane, t) {
    if (!t || t.role !== "agent" || !/(^|\n)> \S/.test(t.text || "")) return null
    var turns = root.turnsOf(pane), at = -1
    for (var i = turns.length - 1; i >= 0; i--)
      if (turns[i] && turns[i].role === "agent" && turns[i].at === t.at && turns[i].text === t.text) { at = i; break }
    var asked = null
    for (var k = at - 1; k >= 0 && !asked; k--) if (turns[k] && turns[k].role !== "agent") asked = turns[k]
    var replies = asked ? root.passageParts(asked.text).filter(function (x) { return x.quote !== "" }) : []
    if (replies.length === 0) return null
    // The answer, cut at its quote lines.
    var intro = [], parts = [], cur = null
    String(t.text).split("\n").forEach(function (line) {
      var m = /^> ?(.*)$/.exec(line)
      if (m) {
        if (!cur || cur.text.trim() !== "") { cur = { quote: "", text: "" }; parts.push(cur) }
        cur.quote = (cur.quote ? cur.quote + " " : "") + m[1].trim()
      } else if (cur) cur.text = cur.text === "" ? line : cur.text + "\n" + line
      else intro.push(line)
    })
    if (parts.length === 0) return null
    var used = {}
    parts.forEach(function (p, i) {
      var want = root.plainWords(p.quote).replace(/[ .,;:…]+$/, "")
      var hit = -1
      for (var r = 0; r < replies.length && hit < 0; r++) {
        var q = root.plainWords(replies[r].quote)
        if (!used[r] && want !== "" && (q.indexOf(want) === 0 || q.indexOf(want) >= 0 || want.indexOf(q) >= 0)) hit = r
      }
      for (var r2 = 0; r2 < replies.length && hit < 0; r2++) if (!used[r2]) hit = r2
      if (hit >= 0) { used[hit] = true; p.n = hit + 1; p.reply = replies[hit].text; p.passage = replies[hit].quote }
      else { p.n = 0; p.reply = ""; p.passage = p.quote }
      p.text = p.text.trim()
    })
    return { intro: intro.join("\n").trim(), parts: parts }
  }
  // A part's bubble under the pointer: the passage it answers lit in the
  // answer it came from, nothing scrolled, nothing moved.
  property var hoverQuote: null        // { pane, quote }
  // The earlier days' answers too: a reply to yesterday's lost its number
  // there once sent.
  readonly property var daySent: root.sentOf(root.turnsOf("day"))
  readonly property var marginSent: root.sentOf(root.talkOpen ? root.talkStream : root.marginStream.map(function (r) { return r.turn || {} }))
  // A sent message read back as its parts: { quote, text } each.
  function passageParts(text) {
    var parts = [], cur = null
    String(text || "").split("\n").forEach(function (line) {
      var m = /^> ?(.*)$/.exec(line)
      if (m) {
        if (!cur || cur.text !== "") { cur = { quote: "", text: "" }; parts.push(cur) }
        cur.quote = (cur.quote ? cur.quote + " " : "") + m[1].trim()
      } else {
        if (!cur) { cur = { quote: "", text: "" }; parts.push(cur) }
        cur.text = cur.text === "" ? line : cur.text + "\n" + line
      }
    })
    parts.forEach(function (x) { x.text = x.text.trim() })
    return parts.filter(function (x) { return x.quote !== "" || x.text !== "" })
  }
  // A quote followed back: the agent's answer it came from, lit a moment
  // and shown (Turn.qml), found by its words.
  property string litPassage: ""
  Timer { id: litPassageTimer; interval: 2600; onTriggered: root.litPassage = "" }
  function plainWords(s) {
    return String(s || "").replace(/\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/[*_`#>]/g, "").replace(/\s+/g, " ").trim().toLowerCase()
  }
  property string litQuote: ""          // the words followed back, for the part of a split answer that has them
  function showPassage(pane, quote) {
    var turns = root.turnsOf(pane)
    var want = root.plainWords(quote).replace(/ …$/, "")
    for (var i = turns.length - 1; i >= 0; i--) {
      var t = turns[i]
      if (t && t.role === "agent" && t.at && root.plainWords(t.text).indexOf(want) >= 0) {
        // In an earlier session folded away: unfolded first, so it can be
        // shown. Followed again while still lit: shown again.
        var inDay = pane === "day" ? i - (root.historyTurns.length > 0 ? root.historyTurns.length : 0) : -1
        var unfold = inDay >= 0 && dayPane.folded && inDay < dayPane.earlier
        if (unfold) dayPane.earlierOpen = true
        var lit = t.at + "|" + pane
        root.litPassage = ""
        root.litQuote = want
        var show = function () { root.litPassage = lit; litPassageTimer.restart() }
        if (unfold) Qt.callLater(show); else show()
        root.used("answer", "followed")
        return
      }
    }
    root.showHint("that answer is not in this chat")
  }
  // Ctrl+R in a box: answer the words selected in one of the agent's answers.
  function answerSelected(event) {
    if (!Sc.hit(event, "chatAnswer")) return false
    var s = root.chatSelection
    // Words left selected in a chat since closed or turned away from are
    // not what Ctrl+R means (2026-11-28: it attached a reply in the hidden
    // pane and took the keys into it).
    if (!s || !s.visible || s.selectedText === "" || !s.parent || !s.parent.answerSelection) return false
    return s.parent.answerSelection()
  }
  // The same two keys from the panes beside a chat that hold the keys
  // themselves — the PDF, a paper's marks (2026-11-19): words dragged over
  // in an answer leave the keys where they were, so Ctrl+R and Ctrl+C on
  // them did nothing there. `hasOwn`: that pane has words of its own
  // selected, which Ctrl+C leaves alone.
  function chatSelectionKey(event, hasOwn) {
    if (!hasOwn && root.copyChatSelection(event, null)) return true
    return root.answerSelected(event)
  }

  function taskName(t) { return String((t && (t.title || t.text)) || "").replace(/\s+/g, " ").trim() }
  // What was left out of an answer, as the student would say it: the
  // runner keeps it in its own words for the agent ("do-date · no such
  // box", "move deadline #7 …"); here, what it would have done.
  function sayLeftOut(list) {
    var words = { "do-date": "a day for", "drop": "dropping", "deadline": "a deadline for", "priority": "a priority for",
                  "steps": "steps for", "done": "ticking", "task": "adding", "project": "the project", "undone": "reopening" }
    return (list || []).map(function (s) {
      s = String(s)
      if (/^move deadline/.test(s)) return "moving a deadline that is not open, or to a day it cannot have"
      if (/^not filed: /.test(s)) return s
      var m = /^([\w-]+) · (.*)$/.exec(s)
      if (!m) return s
      var what = m[2]
      if (/^deadline #\d+$/.test(what)) return (words[m[1]] || m[1]) + " a deadline that is not open"
      if (/^no such box$/.test(what)) return (words[m[1]] || m[1]) + " a box that is not on the list"
      return (words[m[1]] || m[1]) + " “" + what + "”"
    }).join("; ")
  }
  // A citation as it reads, a link as its words (2026-12-06: the chip
  // showed the raw [@key]).
  function sayChip(r) { return (r.kind || "block") + " · " + (r.head ? root.peekPlain(r.head) : "a block") }
  property var dayPending: null         // { text, block }: sent, its turn not written yet
  // A note's own conversation (docs/files.md, "Talking about a note",
  // 2026-10-27): the same pane and view, another room. What the agent does
  // not otherwise see — a file, a day before the horizon, a day marked
  // private — it may be asked about, and asking is the consent. The runner
  // keeps it in the agent's folder by the md5 of the note's path; the page
  // only reads it, and the note is never written.
  property bool noteRoom: false
  readonly property string noteRel: svc.filePath !== "" ? svc.filePath
    : svc.noteDate !== "" && svc.configured ? String(svc.config.daily.dir).replace(/^\/+|\/+$/g, "") + "/" + svc.noteDate + ".md" : ""
  // Since 2026-12-01 a note has no chat of its own: it is a chip in the
  // one chat, attached on purpose — any note from Files (asking is the
  // consent, as its own chat was), a day before the horizon when Settings
  // allows it; a private note never ("no agentic access").
  readonly property bool noteAskable: root.paper.shown ? root.paper.paneAskable(pdfPane)
    : svc.ready && root.noteRel !== "" && !root.pageOutside && !svc.notePrivate
      && (!root.dayNote || (root.beforeHorizon && root.horizonAttach))
  // …and the chip that follows the cursor only for a note the agent may see
  // anyway (`conversation --files` lists it).
  readonly property bool noteShared: !root.dayNote && root.noteAskable && root.refFilesFor === root.noteRel
    && root.refNames[root.noteRel] !== undefined
  // The list is read again when a note from Files opens: a note made since
  // it was read is not in it.
  property string refFilesWant: ""
  property string refFilesFor: ""
  function noteRelMoved() { if (!root.dayNote && root.noteRel !== "" && svc.configured) { root.refFilesWant = root.noteRel; root.loadRefFiles() } }
  readonly property bool horizonAttach: !root.horizonData || root.horizonData.attach !== false
  // A note written outside the vault (a project's page): read, never asked
  // about or exported — it is gathered from notes that are.
  readonly property bool pageOutside: Links.isAbs(svc.filePath)
  // What the room talks about: the PDF open in the vault (plan.md item 15,
  // step 2), else the note.
  readonly property string roomRel: root.paneHeld !== "" ? root.paneHeld : root.paper.shown ? root.pdfRel : root.noteRel
  // The room's name in the pane: the middle's, or the one held there.
  readonly property string roomLabel: root.paneHeld === "" ? root.noteLabel
    : (root.besides.filter(function (b) { return b.rel === root.paneHeld })[0] || { name: root.paneHeld.replace(/^.*\//, "").replace(/\.(md|pdf)$/i, "") }).name
  // What the room's chat is kept as: its path, or a Zotero PDF's
  // `zotero:<key>`, the same on every computer (2026-12-08).
  readonly property string roomTalk: root.roomRel !== "" && root.roomRel === root.paper.rel ? root.paper.talk : root.roomRel
  readonly property string noteTalkPath: svc.agentDir !== "" && root.roomTalk !== ""
    ? svc.agentDir + "/notes/" + Qt.md5(root.roomTalk).slice(0, 16) + ".json" : ""
  property var noteTalk: null
  onNoteTalkPathChanged: if (root.noteTalkPath === "") root.noteTalk = null
  readonly property int noteTalkTurns: root.noteTalk && root.noteTalk.turns ? root.noteTalk.turns.length : 0

  // Read through the function, never the binding, from a handler of the
  // state (AgentState.qml): there the binding is still the state before.
  // The one chat is today's, whatever the middle shows (docs/agent.md, "One
  // chat, a paper's room, and sittings", 2026-12-01): another day's note,
  // a note from Files and the dashboard have no chat of their own.
  readonly property string todayStamp: agent.stamp
  readonly property bool oneStateShared: svc.isToday && root.dayNote
  function oneStateNow() { return root.oneStateShared ? agent.state : todayAgent.state }
  function dayStateNow() {
    if (root.noteRoom) return root.noteTalk
    var st = root.oneStateNow()
    return st && st.day ? st.day : null
  }
  readonly property var dayState: root.dayStateNow()
  readonly property var dayTurns: {
    var t = root.dayState && root.dayState.turns ? root.dayState.turns.slice() : []
    // Only in the chat it was sent in: switching from one note's chat to
    // another's drew it in both.
    var p = root.dayPending
    if (p && p.room === root.roomHash)
      t.push({ role: "student", text: p.text, block: p.block, marks: p.marks, refs: p.refs })
    return t
  }
  // The morning's observation is the conversation's opening line, waiting.
  readonly property var dayOpening: {
    if (root.noteRoom) return []
    var st = root.oneStateNow()
    var obs = st && st.observations ? st.observations : []
    return obs.filter(function (o) { return o && o.text && o.trigger === "open" }).map(function (o) { return { text: o.text, at: String(o.at || "") } })
  }
  // Sittings (docs/agent.md, "One chat, a paper's room, and sittings",
  // 2026-12-01; the student: the chat opened "crowded from a previous
  // session"): where an hour passes between two turns of the one chat, a
  // new sitting begins under a rule with its time, and the pane opens at
  // the newest, the earlier ones above it, reached by scrolling up —
  // nothing hidden or folded. Only the screen starts fresh: the model's
  // session stays one a day. The clock is read when the pane shows or the
  // window comes back, so a sitting begins when the student does.
  readonly property int sittingGapMs: 60 * 60 * 1000
  property double sittingClock: Date.now()
  function seeSittingClock() { root.sittingClock = Date.now() }
  Timer { interval: 60000; repeat: true; running: root.dayShown && root.showing; onTriggered: root.seeSittingClock() }
  Connections {
    target: root
    function onDayShownChanged() { if (root.dayShown) root.seeSittingClock() }
    function onWindowActiveChanged() { if (root.windowActive) root.seeSittingClock() }
    function onOverlayOpenChanged() { if (root.overlayOpen) root.seeSittingClock() }
  }
  function sittingMs(at) {
    var m = String(at || "").match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?/)
    return m ? new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] || 0)).getTime() : 0
  }
  function sittingLabel(ms) { return Qt.formatTime(new Date(ms), "HH:mm") }
  // Today's items in the order drawn: each opening line before the turn it
  // precedes, then the turn. A turn not written yet is now.
  readonly property var sittingItems: {
    if (root.noteRoom) return []
    var turns = root.dayTurns, out = []
    for (var i = 0; i <= turns.length; i++) {
      root.openingBefore(i).forEach(function (o) { out.push({ key: "o:" + o.at, ms: root.sittingMs(o.at) }) })
      if (i < turns.length) out.push({ key: "t:" + i, ms: turns[i].at ? root.sittingMs(turns[i].at) : root.sittingClock })
    }
    return out.filter(function (x) { return x.ms > 0 })
  }
  // { key: "HH:mm" } where a sitting begins; the first of the day has
  // today's rule.
  readonly property var sittingStarts: {
    var out = {}, last = 0
    root.sittingItems.forEach(function (x) {
      if (last > 0 && x.ms - last > root.sittingGapMs) out[x.key] = root.sittingLabel(x.ms)
      last = Math.max(last, x.ms)
    })
    return out
  }
  // A sitting not begun yet: the last word is more than an hour old.
  readonly property string sittingPending: {
    var items = root.sittingItems
    var last = items.length > 0 ? items[items.length - 1].ms : 0
    return last > 0 && root.sittingClock - last > root.sittingGapMs ? root.sittingLabel(root.sittingClock) : ""
  }
  // The rule the pane opens at: the pending one, else the last begun.
  readonly property string sittingNewest: {
    if (root.sittingPending !== "") return "pending"
    var keys = root.sittingItems.map(function (x) { return x.key }).filter(function (k) { return root.sittingStarts[k] !== undefined })
    return keys.length > 0 ? keys[keys.length - 1] : ""
  }

  // What the agent said unasked on opening the page, in its place among
  // the day's turns (slice 3 of "One conversation": one voice, every word of
  // it a turn to answer): before turn `i`, after the one before it; `i`
  // past the last, those said since.
  function openingBefore(i) {
    var turns = root.dayTurns
    // Each goes before the first turn said after it (a turn not yet
    // written, no time: after everything), so each is shown once.
    return root.dayOpening.filter(function (o) {
      var at = turns.length
      for (var k = 0; k < turns.length; k++) if (String(turns[k].at || "9") > o.at) { at = k; break }
      return at === i
    })
  }

  readonly property string roomHash: root.noteRoom ? "note:" + root.roomRel : "day"
  readonly property bool dayThinking: (root.runningHash === root.roomHash && !root.runAnswered)
    || root.queued.some(function (q) { return q.hash === root.roomHash })
  readonly property bool dayCanSend: !svc.agentModel || !svc.configured ? false : root.noteRoom ? root.paneHeld !== "" || root.noteAskable : root.todayStamp !== ""
  readonly property bool dayShown: root.dayOpen && !root.marginOpen && (!root.talkOpen || root.cardOpen) && !root.keysOpen && !root.settingsOpen
  readonly property bool dayBesideNote: root.dayShown && !root.dashOpen
  readonly property bool dayBesideDash: root.dayShown && root.dashOpen

  function toggleDay(block) {
    if (root.dayShown && block === "") { root.closeDay(); return }
    root.openDay(block)
  }

  // The one chat, whatever the middle shows; only a paper has a chat of
  // its own beside it (2026-12-01).
  function openDay(block) {
    root.openRoom(block, root.paper.shown && root.paper.paneAskable(pdfPane))
  }
  // A note in the one chat, as its chip: a note from Files, or a day before
  // the horizon whole (the header's "chat about this note").
  function chatAboutNote() {
    if (root.pdfShown) return
    if (svc.notePrivate) { root.showHint("private: the agent sees nothing of this note"); return }
    if (root.dayNote && root.beforeHorizon && !root.horizonAttach) { root.showHint("before the horizon · Settings says it is never attached"); return }
    if (!root.noteAskable) { root.showHint(root.pageOutside ? "a page outside the vault is never given to the agent" : "the agent may not see this note"); return }
    root.openRoom("", false)
    if (root.rightView === "day") root.addDayRef({ file: root.noteRel, kind: "note", head: root.fileName(root.noteRel) || root.noteLabel })
  }
  // The block under the cursor in the one chat, as its chip (2026-12-01:
  // a block's chat is a chip now). Nothing is sent until the student
  // writes. A day before the horizon only when Settings allows it.
  function chatAboutBlock() {
    if (root.pdfShown) return
    if (!root.dayNote) { root.chatAboutNote(); return }
    if (root.currentHash === "") { root.showHint("no block under the cursor"); return }
    if (svc.notePrivate) { root.showHint("private: the agent sees nothing of this note"); return }
    if (root.blockPrivate(root.currentHash)) { root.showHint("private: the agent sees nothing of this block"); return }
    if (root.beforeHorizon && !root.horizonAttach) { root.showHint("before the horizon · Settings says it is never attached"); return }
    if (!svc.agentModel) { root.showHint(root.agentOffWhy("note")); return }
    root.used("chat", "chip")
    root.openRoom(root.currentHash, false)
  }
  // Whether the block at the cursor can be talked about: what Ctrl+Enter
  // (sendCurrent) and the two above refuse, asked before offering it (the
  // Hold-Ctrl badge, the right click's menu).
  function blockChatOpen() {
    if (root.pdfShown || svc.notePrivate || !svc.agentModel) return false
    if (!root.dayNote) return root.noteAskable
    if (root.currentHash === "" || root.blockPrivate(root.currentHash)) return false
    return !root.beforeHorizon || root.horizonAttach
  }

  // "ask about this note" in the header, and the agent's pane on a file.
  function openRoom(block, note) {
    note = !!note
    if (note && !root.noteAskable) return
    if (!root.dashOpen && root.marginWidth <= 0) { root.showHint("the window is too narrow for the agent's pane"); return }
    root.ensureRoomFor("right")
    if (root.here !== "right") root.noteFrom("right", root.keysOpen || root.settingsOpen ? "center" : root.here)
    if (root.keysOpen) root.toggleKeys()
    if (root.settingsOpen) root.toggleSettings()
    root.marginOpen = false
    root.marginFocus = -1
    root.closeTalk(false)
    if (note !== root.noteRoom) { root.dayPending = null; root.dayRefs = []; root.dayAutoHeld = null; root.paper.marks = []; root.clearReplies("day") }
    root.noteRoom = !!note
    root.paneHeld = ""
    root.paneSubject = note ? root.roomRel : ""
    root.paneFollows = false                     // chosen: nothing left to follow
    if (note) root.loadRefFiles()                // what `@` offers there: other notes and papers
    root.dayOpen = true
    if (block) {
      var b = root.blockBounds(block)
      if (b) root.addDayRef({ date: root.noteRoom ? "" : svc.noteDate, hash: block, head: root.blockHead(block),
                              kind: /^\s*[-*+] \[.\] /.test(b.text.split("\n")[0]) ? "task" : "block" })
    }
    root.used(note ? (root.paper.shown ? "paper-talk" : "note-talk") : "day", block ? "block" : "")
    if (root.paper.room && root.paper.listing) Qt.callLater(function () { dayPane.paperKeysRef.forceActiveFocus() })
    else Qt.callLater(function () { dayPane.dayFieldRef.forceActiveFocus() })
  }

  function dayFieldItem() { return dayPane.dayFieldRef }
  // Where the keys go in the day's pane: the box, or the paper's list.
  function dayKeysItem() { return root.paper.room && root.paper.listing ? dayPane.paperKeysRef : dayPane.dayFieldRef }

  // A block's first words, for the "↳" a message carries; "a block" when
  // the note no longer has it as it was.
  function blockHead(hash) {
    var b = root.blockBounds(hash)
    // Its words, without the facts on its line (dates, priority, a
    // deadline's mark).
    return b ? b.text.split("\n")[0].replace(/^\s*([-*+] (\[.\] )?|#+ )/, "")
      .replace(/\s*(📅|⏳|✅|➕|❌)\s*\d{4}-\d{2}-\d{2}( \d{1,2}:\d{2})?/g, "").replace(/\s*(⏫|🔼|🔽|⏬)/g, "")
      .replace(/\s*\^d\d+\b/g, "").replace(/\s*\^t[a-z0-9]{6}\b/g, "").replace(/\s+/g, " ").trim().slice(0, 80) : "a block"
  }

  function closeDay() {
    var was = root.here
    root.dayOpen = false
    root.noteRoom = false
    root.dayRefs = []
    root.dayAutoHeld = null
    root.giveBack("right", was, "right")
  }

  // Stopping the agent mid-answer (2026-11-18, plan item 22's "stop"):
  // Esc while it thinks, or a click on "thinking". The run ends (the runner
  // takes SIGTERM as a stop: the model's process ended, the run logged as
  // stopped, no turn written), or a message still queued is taken out; what
  // was sent goes back in the box, to change and send again. `where`: the
  // pane — "day" (the day's, a note's or a paper's chat), "margin" (a
  // block's), "talk" (a task's or a proposal's, beside the dashboard).
  property bool runnerStopAsked: false
  property bool talkStopAsked: false
  function agentBusy(where) {
    if (where === "talk") return talkProc.running
    var ids = where === "day" ? [root.roomHash] : [root.currentHash, root.currentRec]
    ids = ids.filter(function (x) { return x !== "" })
    var hit = function (h) { return String(h || "").split(",").some(function (x) { return ids.indexOf(x) >= 0 }) }
    return (root.running && !root.runAnswered && hit(root.runningHash)) || root.queued.some(function (q) { return hit(q.hash) })
  }
  function stopAgent(where) {
    if (!root.agentBusy(where)) return false
    var pending = null
    if (where === "talk") {
      pending = root.pendingTalk
      root.pendingTalk = null
      root.talkStopAsked = true
      talkProc.signal(15)
    } else {
      var ids = where === "day" ? [root.roomHash] : [root.currentHash, root.currentRec]
      var hit = function (h) { return String(h || "").split(",").some(function (x) { return x !== "" && ids.indexOf(x) >= 0 }) }
      root.queued = root.queued.filter(function (q) { return !hit(q.hash) })
      if (root.running && hit(root.runningHash)) { root.runnerStopAsked = true; runner.signal(15) }
      if (where === "day") { pending = root.dayPending; root.dayPending = null }
      else {
        pending = root.pendingChat
        root.pendingChat = null
        root.sending = root.sending.filter(function (h) { return ids.indexOf(h) < 0 })
        root.scheduleRepaint()
      }
    }
    root.thinkHeld = ""
    var back = root.giveBackSent(where, pending)
    root.showHint(back ? "stopped — what you wrote is back in the box" : "stopped")
    root.used("stop", where)
    return true
  }
  // What was sent and never answered — stopped, or the run failed — back
  // in its box: the words (before what was typed since, never in place of
  // it), the replies, the chips, a paper's marks, the names `@` put in the
  // words. One way back for every way a message can fail to land
  // (2026-11-28, the agent pane pass: a failed run used to lose them).
  // True when anything came back.
  function giveBackSent(where, pending) {
    if (!pending) return false
    var field = where === "day" ? dayPane.dayFieldRef : margin.chatFieldRef
    var pane = where === "day" ? "day" : "margin"
    var text = pending.raw !== undefined ? pending.raw : pending.text
    var back = false
    if (text !== "" && field) {
      var had = String(field.text)
      if (had.trim() === "") { field.text = text; field.cursorPosition = text.length }
      else field.insert(0, text + "\n")
      if (pending.mentions && pending.mentions.length > 0) field.mentions = field.mentions.concat(pending.mentions)
      back = true
    }
    if (pending.replies && pending.replies.length > 0) {
      root.setReplies(pane, pending.replies.concat(root.repliesOf(pane)))
      back = true
    }
    var merged = function (a, b) {
      var seen = {}, out = []
      a.concat(b).forEach(function (r) { var k = root.refKey(r); if (!seen[k]) { seen[k] = true; out.push(r) } })
      return out
    }
    if (pending.savedRefs && pending.savedRefs.length > 0) {
      if (where === "day") root.dayRefs = merged(pending.savedRefs, root.dayRefs)
      else root.marginRefs = merged(pending.savedRefs, root.marginRefs)
      back = true
    }
    if (where === "day" && root.paper.room && pending.marks && pending.marks.length > 0) {
      root.paper.marks = pending.marks.concat(root.paper.marks.filter(function (m) { return pending.marks.indexOf(m) < 0 }))
      back = true
    }
    return back
  }
  // A turn that could not be answered (2026-12-09): its message sent again
  // as it was ("try again"), or put back in the box to change first. The
  // words only: what it pointed at went with the first sending.
  function askedBack(pane, text) {
    var field = pane === "day" ? dayPane.dayFieldRef : margin.chatFieldRef
    if (!field || String(text || "").trim() === "") return
    if (String(field.text).trim() === String(text).trim()) { field.forceActiveFocus(); return }
    root.giveBackSent(pane === "day" ? "day" : "margin", { raw: String(text) })
    field.forceActiveFocus()
    root.showHint("back in the box · " + root.keyName("chatSend") + " sends it")
    root.used("failed-turn", "back")
  }
  function retryAsked(pane, text) {
    var field = pane === "day" ? dayPane.dayFieldRef : margin.chatFieldRef
    var t = String(text || "")
    if (!field || t.trim() === "") return
    var had = String(field.text)
    // Words of the person's own in the box: never sent in passing, never
    // lost; the message goes in above them, to be sent with them or not.
    if (had.trim() !== "" && had.trim() !== t.trim()) { root.askedBack(pane, t); return }
    field.text = t
    root.used("failed-turn", "retry")
    if (pane === "day") { if (root.sendDay(field.text)) { field.text = ""; dayPane.toFoot() } }
    else if (root.talkOpen) root.sendTalk()
    else root.sendChat()
    field.forceActiveFocus()
  }
  // The last answer of a chat onto the clipboard, as it was written
  // (markdown), from the box's key (chatCopyLast) or a turn's "copy".
  function copyLastAnswer(turns) {
    var ts = turns || []
    for (var i = ts.length - 1; i >= 0; i--) {
      var t = ts[i] && ts[i].turn ? ts[i].turn : ts[i]
      if (t && t.role === "agent" && !t.error && String(t.text || "").trim() !== "") {
        root.copyPlain(String(t.text), "the last answer")
        root.used("copy-answer", "key")
        return
      }
    }
    root.showHint("no answer here to copy yet")
  }
  // "thinking" is seen for a moment at least, however soon a run ends: a
  // message that failed in a second once looked as if it never went.
  property string thinkHeld: ""
  Timer { id: thinkHoldTimer; interval: 700; onTriggered: root.thinkHeld = "" }
  function holdThinking(where) { root.thinkHeld = where; thinkHoldTimer.restart() }

  // A chip as `--refs` carries it: a note or a paper, a block, a task.
  function refSent(r) {
    var o = r.file ? { file: r.file } : r.hash ? { date: r.date, hash: r.hash } : { date: r.date, line: r.line }
    if (r.auto) o.auto = true                      // the chip that followed the cursor: the agent is told
    return o
  }
  function sendDay(text) {
    // One message at a time (2026-11-28): a second, sent while the first
    // was answered, took its place on screen and Esc stopped both.
    if (root.dayThinking && String(text || "").trim() !== "") {
      root.showHint("the agent is still answering · " + root.keyName("marginBack") + " stops it")
      return false
    }
    var msg = root.composed("day", text)
    if (msg === "" || !root.dayCanSend) return false
    root.seeSittingClock()
    var mentions = dayPane.dayFieldRef.liveMentions.slice()
    var savedReplies = root.dayReplies.slice()
    var savedRefs = root.dayRefs.slice()
    root.clearReplies("day")
    var cmd = root.noteRoom ? [svc.runner, "note", "--file", root.roomTalk, "--message=" + msg] : [svc.runner, "day", "--message=" + msg]
    var chips = root.noteRoom ? savedRefs : root.dayChips.slice()
    if (root.noteRoom) {
      if (root.dayBlock !== "") cmd = cmd.concat(["--block", root.dayBlock])
      var others = chips.filter(function (r) { return !!r.file || !!r.date })
      if (others.length > 0) cmd = cmd.concat(["--refs", JSON.stringify(others.map(root.refSent))])
    }
    else if (chips.length > 0)
      cmd = cmd.concat(["--refs", JSON.stringify(chips.map(root.refSent))])
    var marks = root.paper.room ? root.paper.marks.slice() : []
    if (marks.length > 0) cmd = cmd.concat(["--marks", marks.join(",")])
    root.paper.marks = []
    var turnsNow = root.dayStateNow()
    root.dayPending = { text: msg, raw: String(text || ""), replies: savedReplies, savedRefs: savedRefs, mentions: mentions,
                        block: root.dayBlock, marks: marks, room: root.roomHash,
                        base: turnsNow && turnsNow.turns ? turnsNow.turns.length : 0,
                        refs: chips.map(function (r) { return { date: r.date || "", hash: r.hash || "", line: r.line || 0, file: r.file || "", kind: r.kind, head: r.head } }) }
    if (chips.length > 0) root.used("chip", "sent-" + chips.length + (chips[0].auto ? "-auto" : ""))
    root.dayRefs = []
    root.dayAutoHeld = null
    root.flush()
    root.enqueue(cmd, root.roomHash)
    root.holdThinking("day")
    root.used(root.noteRoom ? "note-talk" : "day", "send")
    return true
  }

  // The runner has written the turn the page was holding. Called from the
  // state's own change, so it reads the state now, not `dayState`: that
  // binding still held the state before, the turn was not found, and the
  // held message stayed drawn under its answer (2026-11-19, the runner
  // writing the question and the answer in one save).
  function settleDay() {
    var p = root.dayPending
    var st = root.dayStateNow()
    if (!p || !st) return
    if (p.room !== root.roomHash) return
    var turns = st.turns || []
    // Only among the turns written since it was sent: an earlier "yes"
    // read again mid-run was taken for it, and "thinking" went away.
    for (var i = turns.length - 1; i >= Math.min(p.base || 0, turns.length); i--)
      if (turns[i].role === "student" && turns[i].text === p.text) {
        root.dayPending = null
        if (root.running && root.runningHash === root.roomHash && turns[i + 1]) root.runAnswered = true
        root.openFromTurn(turns[i + 1])
        return
      }
  }

  // What the agent opened for the student (slice 4 of "One conversation":
  // done at once): a note, a paper, a day, a task — when the answer that
  // says so arrives, never again on a later read. The pane stays; going
  // back is the history's, as after any opening.
  function openFromTurn(turn) {
    var o = turn && turn.role === "agent" && turn.open && turn.open[0]
    if (!o) return
    root.used("open", o.kind)
    if (o.kind === "file") { if (/\.pdf$/i.test(o.rel)) root.openPdf(o.rel); else root.openFile(o.rel, false) }
    else if (o.kind === "day") { if (!root.toTab(root.dayRel(o.date))) root.openNote(o.date) }
    else if (o.kind === "task") {
      var t = root.taskOfKey(o.key)
      if (t && t.date) root.openNote(t.date)
    }
    root.showHint("opened " + (o.name || o.rel || o.date || ""))
  }

  // `@` in the day's box points at a block of the open note, as `@` in the
  // note calls a project: the list narrows as you type, newest writing
  // first, never a private block; Enter or Tab makes it the "↳" the next
  // message carries.
  property var dayMention: null         // { start, query, items: [{ hash, head }], margin }
  property int dayMentionFocus: 0
  // What a task's or a block's chat points at besides its own thing (its
  // chips after the fixed one): `@` adds tasks, notes and papers there too
  // (slice 2 of "One conversation").
  property var marginRefs: []
  readonly property bool marginCanPoint: root.marginOpen || (root.talkOpen && !root.talkToPlanner)
  // `@` and words nothing is called (2026-11-28): Enter sent "@typo" to the
  // agent, the list gone without a word. The first Enter closes the list
  // and says so; the next sends what is written, as written.
  function mentionNothing(event) {
    var m = root.dayMention
    if (!m || m.items.length > 0) return false
    if (Sc.hit(event, "mentionClose")) { root.dayMention = null; return true }
    if (!Sc.hit(event, "chatSend")) return false
    root.dayMention = null
    root.showHint("nothing here is called “" + (m.sigil || "@") + m.query + "” · " + root.keyName("chatSend") + " again sends it as written")
    return true
  }
  // The open tasks `@` offers, as items: those whose words hold `q`, at
  // most `cap`; `notToday`: not today's note's (offered as its blocks).
  function mentionTasks(q, cap, notToday) {
    var seen = {}
    return root.tasks.filter(function (t) {
      var name = root.taskName(t)
      if (!t.key || t.private || !t.date || t.done || t.cancelled || root.rowShut({ kind: "task", task: t }) || (notToday && t.date === svc.noteDate) || seen[t.key] || name === "") return false
      if (q !== "" && name.toLowerCase().indexOf(q) < 0 && (!t.project || String(t.project).toLowerCase().indexOf(q) < 0)) return false
      seen[t.key] = true
      return true
    }).slice(0, Math.max(0, cap)).map(function (t) {
      var name = root.taskName(t).slice(0, 80)
      return { task: t, name: name, head: "task · " + name }
    })
  }
  function updateMarginMention() { root.updateDayMention(true) }
  function updateDayMention(inMargin) {
    inMargin = inMargin === true
    var f = inMargin ? margin.chatFieldRef : dayPane.dayFieldRef
    if (!inMargin && root.paper.room) { root.paper.updateMention(); return }
    var m = f.text.substring(0, f.cursorPosition).match(/(^|\s)@([^\s@]*)$/)
    if (!m || (inMargin ? !root.marginCanPoint : !root.dayCanSend)) { root.dayMention = null; return }
    if (!root.dayMention && !root.tasksRead) root.refreshTasks()
    var q = m[2].toLowerCase()
    // Beside the dashboard the note in the sheet is not what is talked
    // about: its blocks are offered only from the note.
    // Only a day's note's blocks (a note from Files goes whole, as a file),
    // never a private note's, a day before the horizon's only while
    // Settings allows it (2026-12-01).
    var noteBlocks = (!inMargin || (root.marginOpen && root.centerView === "note")) && (root.dayNote || root.noteRoom)
      && !svc.notePrivate && (!root.beforeHorizon || root.horizonAttach)
    var blockCap = q === "" ? (root.noteRoom ? 5 : 4) : (root.noteRoom ? 8 : 5)
    var items = (noteBlocks ? Blocks.split(editor.text) : []).filter(function (b) {
      return !b.private && b.kind !== "frontmatter" && b.text.trim() !== "" && (q === "" || b.text.toLowerCase().indexOf(q) >= 0)
    }).reverse().slice(0, blockCap).map(function (b) {
      return { hash: b.hash, head: root.blockHead(b.hash), kind: /^\s*[-*+] \[.\] /.test(b.text.split("\n")[0]) ? "task" : "block" }
    })
    // …and the open tasks (slice 2 of "One conversation"): a task is
    // talked about from anywhere. Beside today's note, today's are its
    // blocks already; in a note's chat every day's (2026-12-03).
    var taskCap = q === "" ? Math.max(0, 6 - items.length) : Math.max(0, 8 - items.length)
    items = items.concat(root.mentionTasks(q, taskCap, inMargin || !root.noteRoom))
    // …and the notes and papers it may see (shown on bare `@` too so papers
    // and notes are discoverable without already knowing their filenames).
    if (items.length < 8)
      items = items.concat(root.refFiles.filter(function (f) {
        return (inMargin || !root.noteRoom || f.rel !== root.roomRel) && (q === "" || root.refMatches(f, q))
      }).slice(0, 8 - items.length).map(root.refItem))
    root.dayMention = { start: f.cursorPosition - m[2].length - 1, query: m[2], items: items, margin: inMargin }
    if (root.dayMentionFocus > items.length - 1) root.dayMentionFocus = Math.max(0, items.length - 1)
  }
  function addMarginRef(r) {
    var k = root.refKey(r)
    if (root.marginRefs.some(function (x) { return root.refKey(x) === k })) return
    root.marginRefs = root.marginRefs.concat([r]).slice(-5)
  }
  function pickDayMention(i) {
    var m = root.dayMention
    var it = m && m.items[i]
    if (!it) return
    root.learnt(it.mark ? "paperMark" : "mention")
    if (it.mark && !m.margin) {
      dayPane.dayFieldRef.remove(m.start, dayPane.dayFieldRef.cursorPosition)
      root.paper.attach(it.mark)
      root.dayMention = null
      root.used("paper-talk", "caret")
      return
    }
    var f = m.margin ? margin.chatFieldRef : dayPane.dayFieldRef
    var add = m.margin ? root.addMarginRef : root.addDayRef
    // A paper or a note keeps its name in the sentence, tied to its chip
    // (ChatField); a block or a task, whose head is a passage, the chip only.
    if (it.file) {
      var r = { file: it.file, head: it.name, kind: it.kind }
      add(r)
      f.pickMention(m.start, f.cursorPosition, it.name, root.refKey(r), m.query)
      root.dayMention = null
      root.used("day", "at-" + it.kind)
      return
    }
    f.remove(m.start, f.cursorPosition)
    if (it.task) add({ date: it.task.date, line: it.task.line, head: it.name, kind: "task" })
    else add({ date: root.noteRoom ? "" : svc.noteDate, hash: it.hash, head: it.head, kind: it.kind || "block" })
    root.dayMention = null
    root.used("day", it.task ? "at-task" : "at")
  }

  // The cards under the day's answers (slice 3): what it proposed, the
  // same items as the dashboard's rows, checked and recorded by the runner.
  // A card is open while the dashboard still has its item; once settled —
  // here, on its row, or by a plan since — it stays, faint, saying how.
  property var dayCardSettled: ({})     // id -> "accepted" | "declined" | "undone" | "kept"
  property var cardUndoMap: ({})        // id -> proposal snapshot (with prior `was`) for inline + Ctrl+Z undo
  property var cardUndoStack: []        // newest-last list of undoable accepted proposal ids
  property var declinedBlockCards: ({}) // "hash:index" -> true for non-ledger block cards declined in Margin
  property int dayCardFocus: -1         // which open card the keys act on; -1: the box

  function cardCanUndo(id) { return !!id && !!root.cardUndoMap[id] }
  function cardUndoIsLast(id) {
    return !!id && root.cardUndoStack.length > 0 && root.cardUndoStack[root.cardUndoStack.length - 1] === id
  }
  function blockCardDeclined(hash, idx) { return !!root.declinedBlockCards[String(hash || "") + ":" + String(idx)] }
  function dropCardUndo(id) {
    if (!root.cardUndoMap[id]) return
    var m = {}
    for (var k in root.cardUndoMap) if (String(k) !== String(id)) m[k] = root.cardUndoMap[k]
    root.cardUndoMap = m
    root.cardUndoStack = root.cardUndoStack.filter(function (x) { return x !== id })
  }
  function undoSettledCard(id) {
    var snap = root.cardUndoMap[id]
    if (!snap) return false
    root.undoProposal(snap)
    var s = {}
    for (var k in root.dayCardSettled) s[k] = root.dayCardSettled[k]
    s[id] = "undone"
    root.dayCardSettled = s
    root.dropCardUndo(id)
    root.used("card", "undo")
    root.showHint("undone: " + root.dayCardKind(snap))
    return true
  }
  function undoLastCard() {
    if (root.cardUndoStack.length === 0) return false
    var last = root.cardUndoStack[root.cardUndoStack.length - 1]
    // Accepted together, undone together.
    var g = root.cardUndoGroups[last]
    if (!g) return root.undoSettledCard(last)
    var ids = root.cardUndoStack.filter(function (x) { return root.cardUndoGroups[x] === g })
    for (var i = ids.length - 1; i >= 0; i--) root.undoSettledCard(ids[i])
    root.showHint("undone: all " + ids.length + " of them")
    return true
  }
  // Every card of one answer still open, at once (2026-12-02: "bring all
  // of the ÖH tasks … for today" is twenty cards, and a key each was no
  // bulk change). `id`: any card of the answer. What the agent did by
  // itself and told is not among them: that is kept or undone one by one.
  property var cardUndoGroups: ({})     // id -> the stamp of the accept-all it was one of
  function dayTurnCards(id) {
    var turns = root.dayTurns
    for (var t = 0; t < turns.length; t++) {
      var cards = turns[t].proposals || []
      if (!cards.some(function (c) { return c.id === id })) continue
      var out = []
      for (var c = 0; c < cards.length; c++) {
        var live = root.dayCardLive(cards[c])
        if (live && !live.told) out.push(live)
      }
      return out
    }
    return []
  }
  function settleDayCards(id, how) {
    var cards = root.dayTurnCards(id)
    if (cards.length === 0) return false
    var done = [], kept = 0
    for (var i = 0; i < cards.length; i++) {
      if (root.settleCard(cards[i], how)) done.push(cards[i].id)
      else kept++
    }
    if (how === "accept" && done.length > 1) {
      var g = {}, stamp = String(Date.now())
      for (var k in root.cardUndoGroups) g[k] = root.cardUndoGroups[k]
      for (var d = 0; d < done.length; d++) g[done[d]] = stamp
      root.cardUndoGroups = g
    }
    root.used("day", "cards-" + how)
    root.showHint(how === "accept"
      ? done.length + " accepted" + (kept > 0 ? " · " + kept + " could not be: their boxes are not on the list any more" : "")
        + (done.length > 0 ? " · " + root.keyName("undo") + (done.length === 1 ? " takes it back" : " takes them all back") : "")
      : done.length + " declined")
    Qt.callLater(function () {
      var n = root.dayOpenCards.length
      root.dayCardFocus = n === 0 ? -1 : Math.min(root.dayCardFocus, n - 1)
    })
    return true
  }
  function dayCardLive(c) {
    for (var i = 0; i < root.proposals.length; i++) if (root.proposals[i].id === c.id) return root.proposals[i]
    return null
  }

  // What a day's card would do, on the board before it is done (2026-12-02,
  // the ÖH afternoon: twenty boxes with no day, accepted one by one from
  // the chat, each landing in Today out of sight until it did). While the
  // keys are on a card, or the mouse is, the board shows each box of that
  // answer that would get a day as a dashed copy where it would stand —
  // the card's own lit, the others faint; on "accept all", all lit. Accept,
  // and the copy is the box: nothing moves.
  property string dayCardHoverId: ""    // a card of the day's chat under the mouse
  property bool dayCardHoverAll: false  // its answer's "accept all" under the mouse
  function hoverDayCard(id, all, on) {
    if (on) { root.dayCardHoverId = id; root.dayCardHoverAll = !!all }
    else if (root.dayCardHoverId === id && root.dayCardHoverAll === !!all) { root.dayCardHoverId = ""; root.dayCardHoverAll = false }
  }
  // Every box an open card of the day's chat would give a day, by its key:
  // marked where the box is now ("◇ do today"), the card or not in view.
  readonly property var dayCardDays: {
    var out = {}, cards = root.dayOpenCards
    for (var i = 0; i < cards.length; i++) {
      var c = cards[i]
      if (c.kind === "do-date" && !c.told && c.key && c.date) out[c.key] = String(c.date).slice(0, 10)
    }
    return out
  }
  readonly property var boardPreview: {
    if (!root.dashOpen || root.dashOrder !== "board" || !root.dayShown) return null
    // The mouse's card first, while it is open; else the keys'.
    var id = "", all = false
    if (root.handOn && root.dayCardHoverId !== "" && root.dayCardLive({ id: root.dayCardHoverId })) {
      id = root.dayCardHoverId; all = root.dayCardHoverAll
    } else if (root.dayCardFocus >= 0 && dayPane.dayFieldRef.activeFocus && root.dayOpenCards[root.dayCardFocus])
      id = root.dayOpenCards[root.dayCardFocus].id
    if (id === "") return null
    var cards = root.dayTurnCards(id), ghosts = {}, lit = "", n = 0
    for (var i = 0; i < cards.length; i++) {
      var c = cards[i]
      if (c.kind !== "do-date" || !c.key || !c.date) continue
      var on = all || c.id === id
      ghosts[c.key] = { date: String(c.date).slice(0, 10), lit: on }
      if (c.id === id) lit = c.key
      n++
    }
    return n === 0 ? null : { ghosts: ghosts, lit: lit, all: all, id: id }
  }
  // The rows the board draws: the dashboard's, and while a card is shown
  // on it, each box it would move once more, as a copy on its new day. The
  // copy follows its box in the list, so it stands among the day's boxes
  // where the box will (Next.js keeps ties in the order written).
  readonly property var boardRows: {
    var pv = root.boardPreview
    if (!pv) return root.taskRows
    var tasks = []
    var moved = root.withMoves(root.tasks)
    for (var i = 0; i < moved.length; i++) {
      var t = moved[i]
      tasks.push(t)
      var g = pv.ghosts[t.key]
      if (!g || t.done || t.cancelled || String(t.when || "").slice(0, 10) === g.date) continue
      tasks.push(Object.assign({}, t, { when: g.date, anchor: 0, ghost: g.lit ? "lit" : "on" }))
    }
    return Next.rows({ deadlines: dl.items, tasks: Next.leaveArchived(tasks, root.archivedTags), projects: root.allProjects, raised: root.raised,
                       proposals: root.proposals, showShelf: root.showShelf, showGrading: root.showGrading,
                       lens: root.dashLens, query: root.dashQuery, order: root.dashOrder,
                       folds: root.dashFolds, weekStart: root.firstDow, now: new Date(root.dashNow), dayOrder: root.dayOrder })
  }

  // The board's column of what has no day (Unplanned) folds to its
  // heading, from the small pane icon in it, or U (2026-12-02, the folds
  // study: beside a pane only until then). Two folds, each kept: beside a
  // pane it starts folded, giving its room to the days; with none, open.
  property bool railBeside: false
  property bool railFolded: false
  function toggleRail(quiet) {
    var beside = dash.paneBeside
    if (beside) root.railBeside = !root.railBeside
    else root.railFolded = !root.railFolded
    var shown = beside ? root.railBeside : !root.railFolded
    root.savePageState()
    root.used("dash", shown ? "rail-shown" : "rail-folded")
    if (quiet) return
    root.showHint(shown ? "unplanned: shown · " + root.keyName("dashRail") + " goes into it"
                        : "unplanned: folded · " + root.keyName("dashRail") + " opens it")
  }
  // U to what has no day, A to what is past the week (2026-12-02: N and L
  // were asked for, but N is the agent's next and L the day after); the
  // same key again, back to the row the keys came from. In the week, the
  // band; on the board, the column, and beside a pane U shows the rail
  // first and hides it again on the way back.
  property string bandJumpFrom: ""
  property bool railOpenedByJump: false
  function jumpBand(id) {
    if (root.dashOrder !== "week" && root.dashOrder !== "board") return false
    var board = root.dashOrder === "board"
    var rows = root.taskRows, items = [], cur = ""
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (r.kind === "band") { cur = String(r.id); continue }
      if (r.kind === "head") { cur = ""; continue }
      if (cur !== id || !root.rowActs(r)) continue
      if (board && r.kind !== "task" && r.kind !== "deadline" && r.kind !== "proposal" && r.kind !== "question" && r.kind !== "told") continue
      items.push(i)
    }
    if (items.indexOf(root.taskFocus) >= 0) {
      // Back where the keys were; else to today's first.
      var back = -1
      for (var b = 0; root.bandJumpFrom !== "" && b < rows.length; b++)
        if (root.rowKey(rows[b]) === root.bandJumpFrom) { back = b; break }
      root.bandJumpFrom = ""
      // Folded again, if it was folded on the way in.
      if (root.railOpenedByJump && dash.boardRail) root.toggleRail(true)
      root.railOpenedByJump = false
      if (back >= 0) root.taskFocus = back
      else { root.taskFocus = 0; root.moveTaskFocus(0) }
      return true
    }
    if (items.length === 0) {
      root.showHint(id === "none" ? "every task has a day" : "nothing after this week")
      return true
    }
    root.bandJumpFrom = root.rowKey(rows[root.taskFocus]) || ""
    root.railOpenedByJump = id === "none" && board && !dash.boardRail
    if (root.railOpenedByJump) root.toggleRail(true)
    root.taskFocus = items[0]
    root.used("dash", id === "none" ? "to-unplanned" : "to-after")
    return true
  }
  function dayCardState(c, at) {
    var live = root.dayCardLive(c)
    if (live) return live.told ? "done by itself" : "open"
    if (root.dayCardSettled[c.id]) return root.dayCardSettled[c.id]
    // Made after the list on screen was read: not settled, just not seen yet.
    return at && String(at) >= root.proposalsReadAt ? "arriving" : "settled"
  }
  readonly property var dayOpenCards: {
    var out = [], seen = {}
    var turns = root.dayTurns
    for (var t = 0; t < turns.length; t++) {
      var cards = turns[t].proposals || []
      for (var c = 0; c < cards.length; c++) {
        var live = root.dayCardLive(cards[c])
        if (live && !seen[live.id]) { seen[live.id] = true; out.push(live) }
      }
    }
    return out
  }
  function dayCardKind(x) {
    return ({ "do-date": "a day for it", "deadline": "a deadline", "priority": "priority", "steps": "first steps",
              "drop": "drop it", "done": x.auto || x.told ? "ticked" : "looks done", "project": "a new project",
              "task": "a new task", "move": "move the deadline", "undone": "reopened" })[x.kind] || x.kind
  }
  // What a card says beside its pill: the box, and what changes in it.
  function dayCardFacts(x) {
    if (x.kind === "priority") return (x.priority === 2 ? "▲ high" : x.priority === 1 ? "medium" : "▽ low") + " · " + (x.title || "")
    if (x.kind === "steps") return (x.title || "") + (x.steps || []).map(function (s, i) { return "\n" + (i + 1) + ". " + s }).join("")
    if (x.kind === "project") return (x.title || "") + " #" + x.project
    if (x.kind === "task") return (x.title || "") + (x.project ? " #" + x.project : "") + " · in today's note"
    if (x.kind === "move") return (x.title || "its deadline") + (x.was ? " · was " + Say.sayDate(x.was.slice(0, 10)) : "")
    return x.title || ""
  }
  function dayCardPill(x) {
    return x.kind === "do-date" && x.date ? "do " + Say.sayDate(x.date)
      : (x.kind === "deadline" || x.kind === "move") && x.date ? "📅 " + Say.sayDate(x.date) : ""
  }
  // One of the list's items, settled from a card — in the day's
  // conversation or a block's (2026-11-15) — as from its row: false when
  // it could not be (its box is not on the list any more).
  function settleCard(p, how) {
    var s = {}
    for (var k in root.dayCardSettled) s[k] = root.dayCardSettled[k]
    if (how === "accept" && p.told) {
      root.resolveProposal(p, "accept", "")              // what it did on its own: let it stand
      s[p.id] = "kept"
      root.dropCardUndo(p.id)
    } else if (how === "accept") {
      // Written by the page, the one writer of notes, as from its row; a
      // box no longer on the list leaves the card open, and says so.
      var t = p.key ? root.taskOfKey(p.key) : null
      var snap = Object.assign({}, p)
      if (p.kind === "do-date" && t && snap.was === undefined) snap.was = t.when || ""
      else if (p.kind === "priority" && t && snap.was === undefined) snap.was = t.priority || 0
      if (!root.applyProposal(p, t)) return false
      root.resolveProposal(p, "accept", "")
      s[p.id] = "accepted"
      if (p.kind !== "project") {
        var um = {}
        for (var u in root.cardUndoMap) um[u] = root.cardUndoMap[u]
        um[p.id] = snap
        root.cardUndoMap = um
        root.cardUndoStack = root.cardUndoStack.filter(function (x) { return x !== p.id }).concat([p.id])
      }
    } else if (p.told) {
      root.undoProposal(p)
      s[p.id] = "undone"
      root.dropCardUndo(p.id)
    } else {
      root.resolveProposal(p, "decline", "")
      s[p.id] = "declined"
      root.dropCardUndo(p.id)
    }
    root.dayCardSettled = s
    return true
  }
  function settleDayCardById(id, how) {
    var p = root.dayCardLive({ id: id })
    if (!p || !root.settleCard(p, how)) return
    root.used("day", "card-" + how)
    Qt.callLater(function () {
      var n = root.dayOpenCards.length
      root.dayCardFocus = n === 0 ? -1 : Math.min(root.dayCardFocus, n - 1)
    })
  }
  function settleDayCard(i, how) {
    var p = root.dayOpenCards[i]
    if (!p || !root.settleCard(p, how)) return
    root.used("day", "card-" + how)
    Qt.callLater(function () {
      var n = root.dayOpenCards.length
      root.dayCardFocus = n === 0 ? -1 : Math.min(root.dayCardFocus, n - 1)
    })
  }

  // The student's word on an answer in the day's conversation, as on a
  // reply in the margin: shown at once, kept on the turn by the runner with
  // the prompt and model that made it, read by the weekly review.
  // The day's answers and a note's (its room) are rated alike: the word
  // shows at once, and the runner keeps it on the turn.
  property var dayRatingNow: ({})       // "<note date>#<turn>" or "note:<path>#<turn>" -> "up" | "down" | "none", until the state says so
  function ratingKey(i) { return (root.noteRoom ? "note:" + root.roomRel : root.todayStamp) + "#" + i }
  function dayRatingOf(i) {
    var now = root.dayRatingNow[root.ratingKey(i)]
    if (now !== undefined) return now === "none" ? "" : now
    var t = root.dayState && root.dayState.turns ? root.dayState.turns[i] : null
    return t && t.rating ? t.rating.value : ""
  }
  function rateDay(i, value) {
    if (root.noteRoom && root.roomRel === "") return
    var turns = root.dayState && root.dayState.turns ? root.dayState.turns : []
    if (i < 0) for (var k = turns.length - 1; k >= 0 && i < 0; k--) if (turns[k].role === "agent" && !turns[k].error) i = k
    if (i < 0 || !turns[i] || turns[i].role !== "agent" || turns[i].error) return
    var v = root.dayRatingOf(i) === value ? "none" : value
    var m = {}
    for (var j in root.dayRatingNow) m[j] = root.dayRatingNow[j]
    m[root.ratingKey(i)] = v
    root.dayRatingNow = m
    if (root.noteRoom) root.runInTurn(rateProc, [svc.runner, "rate", v, "--note", root.roomTalk, "--turn", String(i)])
    else root.runInTurn(rateProc, [svc.runner, "rate", v, "--day", String(i), "--date", root.todayStamp])
    root.used("rate", (root.noteRoom ? "note-" : "day-") + v)
  }

  // The words last selected in a conversation (ChatTurn): one selection
  // across the panes at a time, copied with Ctrl+C from wherever the keys
  // are in the pane — the turns never take them — unless the box has a
  // selection of its own.
  property Item chatSelection: null
  function chatSelected(edit) {
    if (root.chatSelection && root.chatSelection !== edit) root.chatSelection.deselect()
    root.chatSelection = edit
  }
  // A press anywhere in the page, at its place in the window: a box asking
  // something ("when?", "name?", the dashboard's, the PDF's) closes when the
  // press is outside it, as Esc does, the keys left where the click puts
  // them (2026-11-25, the mouse pass). Only what was open at the press, and
  // after the click is done, so a click that opens one does not close it.
  signal pressedAt(point at)
  onPressedAt: function (at) {
    var out = function (item) {
      if (!item || !item.visible) return true
      var q = item.mapFromItem(null, at.x, at.y)
      return q.x < 0 || q.y < 0 || q.x > item.width || q.y > item.height
    }
    // The `@` lists too, outside the list and the box typed in, and the
    // sidebar's "new project" (the second pass, 2026-11-25).
    var dm = root.dayMention
    var dmBox = dm ? (dm.margin ? (margin ? margin.chatFieldRef : null) : (dayPane ? dayPane.dayFieldRef : null)) : null
    var dmList = dm ? (dm.margin ? (margin ? margin.mentionListRef : null) : (dayPane ? dayPane.mentionListRef : null)) : null
    var dashBox = root.cardOpen ? (taskCard ? taskCard.fieldRef : null) : (dash ? dash.dashWhenRowRef : null)
    var dashOut = out(dashBox) && (!root.cardPicking || out(taskCard ? taskCard.linkListRef : null)) && out(editMenu)
    var was = { when: root.whenFor && out(whenBox) ? root.whenFor : null,
                name: root.newProject && out(nameBox) ? root.newProject : null,
                dash: root.dashWhenFor && dashOut ? root.dashWhenFor : null,
                dashKind: root.dashFieldKind,
                mention: root.mention && out(mentionBox) && out(editor) ? root.mention : null,
                dayMention: dm && out(dmBox) && out(dmList) ? dm : null,
                project: root.addingProject && sidebar && out(sidebar.projectAskRef),
                strip: root.stripOpen && dash && out(dash.unfoldedRef) }
    Qt.callLater(function () {
      if (was.when && root.whenFor === was.when) root.whenFor = null
      if (was.name && root.newProject === was.name) root.newProject = null
      if (was.dash && root.dashWhenFor === was.dash && root.dashFieldKind === was.dashKind) { root.dashWhenFor = null; root.dashWhenText = "" }
      if (was.mention && root.mention === was.mention) root.mention = null
      if (was.dayMention && root.dayMention === was.dayMention) root.dayMention = null
      if (was.project && root.addingProject) root.addingProject = false
      if (was.strip) root.foldStrip()
    })
  }

  // The mouse's menu on words, for the chats' turns (ChatTurn.qml).
  function editMenuAt(over, x, y, list) { editMenu.openAt(over, x, y, list) }
  // A dashboard row's (2026-11-25, the second pass): what its keys do, so
  // rename, priority, set aside and the rest, keys only until then, are a
  // right click away too, each named with its key. The row comes under the
  // keys first, as a click puts it there.
  function dashMenu(index, over, x, y) {
    var row = root.taskRows[index]
    if (!row || row.kind === "head" || row.kind === "month") return
    dash.dashKeysRef.forceActiveFocus()
    dash.pointAt(index)
    root.used("edit-menu", "dash")
    var act = function (id, text, fn, on) {
      return { text: text, key: root.keyName(id), enabled: on !== false, run: function () { root.taskFocus = index; fn() } }
    }
    // What each row offers is what its keys do on it, named as they act
    // there (2026-11-27: a deadline's menu lacked rename, priority and the
    // rest its keys did; one not in a note offered to go to a line it does
    // not have; a box set aside offered to set it aside).
    var k = row.kind, list = []
    var noChat = root.noChatWhy(row) !== ""
    if (k === "task") {
      var t = row.task, shut = !!t.done || !!t.cancelled
      list = (noChat ? [act("dashOpen", "Go to its line", root.activateTask)]
        : [act("dashOpen", "Open task space", root.openFocused),
           act("dashLine", "Go to its line", root.activateTask)])
        .concat([
              act("dashDone", t.cancelled ? "Bring it back" : t.done ? "Not done after all" : "Done", root.tickFocused),
              act("dashWhen", t.when ? "Another day to work on it" : "A day to work on it", root.startDashWhen, !shut),
              act("dashNoDate", "Take its day off", root.noDateFocused, !shut && !!t.when),
              act("dashPriority", "Change its priority", root.cyclePriorityFocused, !shut), act("dashRename", "Rename", root.startDashRename),
              act("dashFollow", "Follow its link", root.followRowLink, root.rowLinks(row).length > 0),
              act("dashExport", "Export its section", root.exportFocused, !!t.project)])
      if (t.life > 0 && !shut)
        list = list.concat([act("dashShelve", t.away ? "Bring it back" : "Set it aside", root.shelveFocused),
                            act("dashKeep", "Renew: its clock starts again", root.keepFocused)])
      list = list.concat([act("dashDrop", "Drop it", root.dropFocused, !t.cancelled)])
    } else if (k === "deadline") {
      var d = row.deadline, open = d.status === "open", line = root.taskOfAnchor(d.id)
      var unwritten = !Bound.parseLink(d.link)
      list = (unwritten ? [act("dashOpen", "Write it into today's note", root.activateTask)]
        : noChat ? [act("dashOpen", "Go to its line", root.activateTask)]
        : [act("dashOpen", "Open task space", root.openFocused),
           act("dashLine", "Go to its line", root.activateTask)])
        .concat([act("dashDone", d.status === "cancelled" ? "Open it again" : open ? "Done" : "Not done after all", root.tickFocused)])
      if (d.status !== "cancelled")
        list = list.concat([act("dashWhen", line && line.when ? "Another day to work on it" : "A day to work on it", root.startDashWhen, open && !!line),
                            act("dashNoDate", "Take its day off", root.noDateFocused, open && !!line && !!line.when),
                            act("dashPriority", "Change its priority", root.cyclePriorityFocused, open && !!line),
                            act("dashRename", "Rename", root.startDashRename),
                            act("dashGrade", d.grade !== "" ? "Change its grade" : "Grade it", root.startDashGrade),
                            act("dashFollow", "Follow its link", root.followRowLink, root.rowLinks(row).length > 0),
                            act("dashExport", "Export its section", root.exportFocused, !!d.project),
                            act("dashDrop", "Cancel it", root.dropFocused)])
    } else if ((k === "proposal" || k === "told") && row.item.kind === "file") {
      list = [act("dashDone", k === "told" ? "Keep it" : "File it", root.tickFocused),
              act("dashOpen", "Open it", root.activateTask),
              act("dashDrop", k === "told" ? "Put it back" : "Decline", root.dropFocused)]
    } else if (k === "proposal" || k === "question") {
      list = [act("dashDone", k === "question" ? "Accept the recommended answer" : "Accept", root.tickFocused),
              act("dashOpen", "Chat about it", root.activateTask), act("dashDrop", "Decline", root.dropFocused)]
    } else if (k === "told") {
      list = [act("dashDone", "Keep it", root.tickFocused), act("dashOpen", "Chat about it", root.activateTask),
              act("dashDrop", "Undo it", root.dropFocused)]
    } else if (k === "raised") {
      list = [act("dashOpen", "Dismiss it", root.activateTask)]
    } else if (k === "band") {
      if (row.count === 0 || row.fixed) return
      list = [act("dashOpen", row.open ? "Fold it" : "Open it", root.activateTask, !row.forced)]
      if (!row.aside && root.dashOrder === "date")
        list = list.concat([act("dashFoldAll", "Collapse every band", function () { root.foldAll(false) }),
                            act("dashUnfoldAll", "Expand every band", function () { root.foldAll(true) })])
    } else return
    // On the board, what the agent asks can be seen whole (its peek).
    if (root.isAsk(row) && root.dashOrder === "board")
      list = [act("dashFollow", "See it whole", function () { root.askPeek = true })].concat(list)
    editMenu.openAt(over, x, y, list)
  }

  // The menu from the keys (Shift+F10 or the Menu key, 2026-11-25): the
  // same one, on the cursor or under the row, its first entry picked so
  // Enter does it at once.
  function menuKey() {
    // In the agent's pane, on words selected in an answer: their menu.
    var cs = root.chatSelection
    if (root.here === "right" && cs && cs.visible && cs.selectedText !== "" && cs.parent && cs.parent.menuOnSelection) {
      cs.parent.menuOnSelection()
    } else if (root.centerView === "dash") {
      if (root.dashOrder === "board") {
        var card = dash.weekBoardRef.cardItem(root.taskFocus)
        if (card) root.dashMenu(root.taskFocus, card, root.sp(16), card.height)
      } else {
        var kids = dash.dashColumnRef.children
        for (var i = 0; i < kids.length; i++) {
          var row = kids[i]
          if (row.index === undefined || row.index !== root.taskFocus) continue
          root.dashMenu(root.taskFocus, row, root.sp(24), row.height)
          break
        }
      }
    } else if (root.centerView === "note") {
      var c = editor.cursorRect
      root.noteMenu(c.x + c.width, c.y + c.height)
    }
    if (editMenu.opened) {
      for (var e = 0; e < editMenu.entries.length; e++)
        if (editMenu.entries[e].enabled !== false) { editMenu.current = e; break }
    }
  }

  // The note's, at (x, y) in the editor: its edits as their keys do them.
  // Only what applies where it was clicked (2026-12-09): on words
  // selected, the clipboard and their formatting; on a line, its box, its
  // date, private and undo. Each says its key, so the menu teaches them.
  function noteMenu(x, y) {
    root.used("edit-menu", "note")
    var sel = editor.hasSelection(), ro = editor.readOnly
    var i = root.lineIndexAt(editor.cursorPosition), r = editor.rows[i]
    var act = function (text, id, run) { return { text: text, key: root.keyName(id), run: run } }
    var list = []
    if (sel) list.push({ text: "Cut", key: Sc.show("Ctrl+X"), enabled: !ro, run: function () { editor.editAct(Qt.Key_X) } },
                       { text: "Copy", key: Sc.show("Ctrl+C"), run: function () { editor.editAct(Qt.Key_C) } })
    if (!ro) list.push({ text: "Paste", key: Sc.show("Ctrl+V"), enabled: editor.pasteText() !== "", run: function () { editor.editAct(Qt.Key_V) } })
    if (sel && !ro) list.push(act("Bold", "bold", function () { editor.emphasise("**") }),
                              act("Italic", "italic", function () { editor.emphasise("*") }),
                              act("Code", "code", function () { editor.emphasise("`") }),
                              act("Link", "link", function () { if (!editor.makeLink()) root.showHint("a link is one line's words: select them in one line") }))
    if (!sel && !ro && r && !r.blank) root.lineMenu(list, i, r)
    if (!ro && r && !r.blank && !root.pdfShown)
      list.push(act(r.priv ? "Not private" : sel ? "Make them private" : "Make it private", "privateBlock", root.togglePrivateBlock))
    if (!ro && editor.undoStack.length > 0) list.push(act("Undo", "undo", editor.undo))
    list.push({ text: "Select more", key: Sc.show("Ctrl+A"), run: function () { editor.editAct(Qt.Key_A) } })
    // The mouse's way to Ctrl+Enter since the header's "chat" went
    // (2026-12-02): the block the click put the cursor in.
    if (root.blockChatOpen()) list.push(act("Chat about this block", "ask", root.sendCurrent))
    editMenu.openAt(editor, x, y, list)
  }
  // A line's box and its date, for its menu: tick or untick, make it a
  // box, a date for it or another.
  function lineMenu(list, i, r) {
    var act = function (text, id, run) { return { text: text, key: id ? root.keyName(id) : "", run: run } }
    if (r.kind === "task") list.push(act(r.cancelled ? "Bring it back" : r.checked ? "Untick it" : "Tick it", "checkbox", function () { editor.toggleCheckbox(i) }))
    else if (r.kind === "bullet" || r.kind === "plain") list.push(act("Make it a box", "checkbox", function () { editor.toggleCheckbox(i) }))
    if (!root.dayNote || r.priv || (r.kind !== "task" && r.kind !== "bullet" && r.kind !== "plain")) return
    list.push(act(r.deadline > 0 ? "Change its date" : "A date for it", "deadline", function () { editor.setCursor(r.start + r.prefixLen + r.body.length, true); root.deadlineKey() }))
    if (r.deadline > 0) list.push(act("Clear its date", "", function () { root.clearDate(i, "deadline") }))
  }
  // A right click on a line's box or its date (NoteEditor.rowMenuAsked).
  function rowMenu(i, what, x, y) {
    var r = editor.rows[i]
    if (!r) return
    root.used("edit-menu", what)
    var list = []
    if (what === "pill" && r.deadline <= 0 && r.doDay !== "") {
      list.push({ text: "Another day to work on it", key: "", run: function () { root.openDoOn(r) } },
                { text: "Take its day off", key: "", run: function () { root.clearDate(i, "do") } })
      list.push({ text: r.checked ? "Untick it" : "Tick it", key: root.keyName("checkbox"), run: function () { editor.toggleCheckbox(i) } })
    } else root.lineMenu(list, i, r)
    if (root.blockChatOpen()) list.push({ text: "Chat about this block", key: root.keyName("ask"), run: root.sendCurrent })
    editMenu.openAt(editor, x, y, list)
  }
  // A line's date gone, as an emptied "when?" takes it (submitWhen): the
  // deadline's, asked about as a deleted line's is, or the day to work on it.
  function clearDate(i, which) {
    var r = editor.rows[i]
    if (!r) return
    if (which === "deadline" && r.deadline > 0) root.whenFor = { raw: r.raw, id: r.deadline, head: "" }
    else if (which === "do" && r.doDay !== "") root.whenFor = { raw: r.raw, id: 0, doOn: true }
    else return
    whenField.text = ""
    root.submitWhen()
  }
  function copyChatSelection(event, box) {
    if (event.key !== Qt.Key_C || (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier)) !== Qt.ControlModifier) return false
    if (box && box.selectedText !== "") return false
    var s = root.chatSelection
    if (!s || !s.visible || s.selectedText === "") return false
    s.copy()
    return true
  }

  function dayKey(event) {
    root.keysSeen(event)
    root.unmarkChip("day", event)
    if (Sc.hit(event, "dayToCard")) { root.dayToCard(); return true }
    if (root.copyChatSelection(event, dayPane.dayFieldRef)) return true
    if (root.answerSelected(event)) return true
    if (Sc.hit(event, "dayHelpful")) { root.rateDay(-1, "up"); return true }
    if (Sc.hit(event, "dayNotHelpful")) { root.rateDay(-1, "down"); return true }
    if (Sc.hit(event, "chatPrevQuestion")) { dayPane.jumpQuestion(-1); return true }
    if (Sc.hit(event, "chatNextQuestion")) { dayPane.jumpQuestion(1); return true }
    if (root.pageFlick(dayPane.flickRef, event)) return true
    if (Sc.hit(event, "menu") && root.chatSelection && root.chatSelection.visible && root.chatSelection.selectedText !== "") { root.menuKey(); return true }
    // On the cards: ↑↓ between them, Enter or Space does what one says, Del
    // declines it (a thing done by itself: undoes it), Esc or ↓ past the
    // last goes back to the box; typing goes back too.
    // On the folded lines of "everything" (earlier days, today's other
    // places): ↑↓ between them, Enter or Space unfolds a day or opens what
    // a line is about, Esc or ↓ past the last goes back to the box.
    if (root.dayFoldKey !== "") {
      if (Sc.lone[event.key]) return false
      var rows = root.convoRows, at = -1
      for (var r = 0; r < rows.length; r++) if (rows[r].key === root.dayFoldKey) at = r
      if (at < 0) root.dayFoldKey = ""
      else {
        if (Sc.hit(event, "marginUp")) { root.dayFoldKey = rows[Math.max(0, at - 1)].key; return true }
        if (Sc.hit(event, "marginDown")) {
          if (at < rows.length - 1) root.dayFoldKey = rows[at + 1].key
          else { root.dayFoldKey = ""; if (root.dayOpenCards.length > 0) root.dayCardFocus = 0 }
          return true
        }
        if (Sc.hit(event, "marginAccept")) { root.convoAct(root.dayFoldKey); return true }
        if (Sc.hit(event, "marginBack")) { root.dayFoldKey = ""; return true }
        root.dayFoldKey = ""
      }
    }
    if (root.dayCardFocus >= 0) {
      if (Sc.lone[event.key]) return false
      var n = root.dayOpenCards.length
      if (n === 0) root.dayCardFocus = -1
      else {
        if (Sc.hit(event, "marginUp") && root.dayCardFocus === 0 && root.convoRows.length > 0) {
          root.dayCardFocus = -1; root.dayFoldKey = root.convoRows[root.convoRows.length - 1].key; return true
        }
        if (Sc.hit(event, "marginUp")) { root.dayCardFocus = Math.max(0, root.dayCardFocus - 1); return true }
        if (Sc.hit(event, "marginDown")) { root.dayCardFocus = root.dayCardFocus >= n - 1 ? -1 : root.dayCardFocus + 1; return true }
        if (Sc.hit(event, "dayAcceptAll")) { root.settleDayCards(root.dayOpenCards[root.dayCardFocus].id, "accept"); return true }
        if (Sc.hit(event, "dayDeclineAll")) { root.settleDayCards(root.dayOpenCards[root.dayCardFocus].id, "decline"); return true }
        if (Sc.hit(event, "marginAccept")) { root.settleDayCard(root.dayCardFocus, "accept"); return true }
        if (Sc.hit(event, "marginDecline")) { root.settleDayCard(root.dayCardFocus, "decline"); return true }
        if (Sc.hit(event, "undo") && root.undoLastCard()) return true
        if (Sc.hit(event, "dashRail") && root.dashOpen && root.dashOrder === "board") { root.toggleRail(); return true }
        if (Sc.hit(event, "marginBack")) { root.dayCardFocus = -1; return true }
        root.dayCardFocus = -1
      }
    } else if (Sc.hit(event, "undo") && dayPane.dayFieldRef.text === "" && root.undoLastCard()) {
      return true
    } else if (Sc.hit(event, "marginUp") && dayPane.dayFieldRef.text === "" && !root.dayMention && root.dayOpenCards.length > 0) {
      root.dayCardFocus = root.dayOpenCards.length - 1
      return true
    } else if (Sc.hit(event, "marginUp") && dayPane.dayFieldRef.text === "" && !root.dayMention && root.convoRows.length > 0) {
      root.dayFoldKey = root.convoRows[root.convoRows.length - 1].key
      return true
    }
    if (root.dayMention && root.dayMention.items.length > 0) {
      if (Sc.hit(event, "mentionUp")) { root.dayMentionFocus = Math.max(0, root.dayMentionFocus - 1); return true }
      if (Sc.hit(event, "mentionDown")) { root.dayMentionFocus = Math.min(root.dayMention.items.length - 1, root.dayMentionFocus + 1); return true }
      if (Sc.hit(event, "mentionPick") || Sc.hit(event, "mentionClass")) { root.pickDayMention(root.dayMentionFocus); return true }
      if (Sc.hit(event, "mentionClose")) { root.dayMention = null; return true }
    }
    if (root.mentionNothing(event)) return true
    if (root.replyKey("day", event)) return true
    if (root.anywhereKey(event)) return true
    if (Sc.hit(event, "marginBack") && root.stopAgent("day")) return true
    // A paper's chat: its marks, then Esc there closes, two at most.
    if (root.paper.room && Sc.hit(event, "marginBack")) { root.paper.showList(); return true }
    if (Sc.hit(event, "marginBack")) { root.closeDay(); return true }
    // No model: Enter is the way to one, as the box says (2026-12-09).
    if (root.agentOffNow && Sc.hit(event, "chatSend")) { root.openSettingsAt("model"); return true }
    if (Sc.hit(event, "chatSend")) { if (root.sendDay(dayPane.dayFieldRef.text)) { dayPane.dayFieldRef.text = ""; dayPane.toFoot() } return true }
    if (Sc.hit(event, "chatLatest")) { dayPane.toFoot(); return true }
    if (Sc.hit(event, "chatCopyLast")) { root.copyLastAnswer(root.dayTurns); return true }
    // Backspace at the box's start lets go of the last chip shown (chipKey),
    // then in a paper's room the last mark attached above it.
    if (root.chipKey("day", event, dayPane.dayFieldRef, root.dayChipsShown.length,
                     function () { root.dropDayChipAt(root.dayChipsShown.length - 1) })) return true
    if (root.paper.room && root.chipKey("day", event, dayPane.dayFieldRef, root.paper.marks.length,
                     function () { root.paper.marks = root.paper.marks.slice(0, -1) })) return true
    return false
  }

  // Talking with the agent about a task, or with the planner about one of
  // its proposals (2026-10-20): the margin opens beside the dashboard. Each
  // box has one conversation — what was said in the margin of its note and
  // what was said with the planner, merged by time (`talkData`, from
  // `longhand-agent thread`) — shared by the boxes under it. `threads` is
  // every box's conversation with the planner (thread key -> turns), for
  // the note's margin to show beside its own.
  property var threads: ({})
  property int talkId: -1             // the proposal talked about; follows a revision
  property string talkTask: ""        // or the task's key, summoned on its row (Alt+→)
  property string talkThread: ""
  property var talkData: null         // { thread, title, chat: { date, hash } | null, turns }
  property bool talkFetchAgain: false
  property var pendingTalk: null      // { thread, text }: sent, its answer not back yet
  property string talkSettled: ""     // "accepted" / "declined": how the conversation ended it
  property int acceptAfterRefresh: -1 // agreed in the conversation: accepted once its row is read again
  readonly property var talkItem: {
    for (var i = 0; i < root.proposals.length; i++) if (root.proposals[i].id === root.talkId) return root.proposals[i]
    return null
  }
  readonly property bool talkOpen: root.dashOpen && root.talkThread !== "" && !root.keysOpen && !root.settingsOpen
  // A task's card (2026-12-01, docs/explorations/task-card): a task's own
  // talk is one window over the darkened page, always in the same place,
  // not the right pane, which stays today's chat. What the planner
  // proposed, asked or did still opens its talk in the pane.
  readonly property bool cardOpen: root.talkOpen && root.talkId < 0 && root.talkTask !== ""
  readonly property var cardTask: !root.cardOpen ? null
    : root.taskOfKey(root.talkData ? root.talkData.thread : "") || root.taskOfKey(root.talkTask)
  property bool cardToChat: false     // opened with C: the keys start in its chat, not on its fields
  // What the agent asks or proposes about the task in the card, said whole
  // at the top of its conversation (2026-12-16, Pedro: "I wanted to see
  // what the agent 'message' was about": the card showed none of it).
  readonly property var cardAsks: {
    var t = root.cardTask
    if (!t || root.talkItem) return []
    var keys = t.keys && t.keys.length > 0 ? t.keys : (t.key ? [t.key] : [])
    return (root.proposals || []).filter(function (x) { return x.kind !== "file" && keys.indexOf(x.key) >= 0 })
  }
  property int cardField: 0           // the field the keys are on (TaskCard.fields); below 0, an ask of cardAsks (counted from its end)
  // The ask the card's keys are on (its index in cardAsks), or -1
  // (2026-12-16, Pedro: in the card "what should I do to accept the
  // agent? … I cannot find it gracefully": its answers were clicks only).
  readonly property int cardAskOn: root.cardOpen && root.cardField < 0 && taskCard.keysRef.activeFocus
    ? root.cardAsks.length + root.cardField : -1
  readonly property bool cardKeysAway: root.cardOpen && !taskCard.keysRef.activeFocus
  readonly property var taskCardItem: taskCard
  readonly property var talkTurns: {
    var t = root.talkData ? root.talkData.turns.slice() : []
    if (root.pendingTalk && root.pendingTalk.thread === root.talkThread) t.push({ role: "student", text: root.pendingTalk.text, refs: root.pendingTalk.refs })
    return t
  }
  // Where a message goes: to the planner while the conversation is about
  // one of its proposals not yet settled — also in the moment after a
  // revision, before the list is read again; else to the margin, about the
  // task's block.
  readonly property bool talkToPlanner: root.talkId >= 0 && root.talkSettled === ""
  // The cards the margin agent made in the task's chat and the person has
  // not settled (2026-11-03), in the order drawn: the keys go through them
  // as through the note margin's, ↑ from the empty box onto the last.
  readonly property var talkCards: {
    var out = [], turns = root.talkTurns
    for (var t = 0; t < turns.length; t++)
      for (var c = 0; c < (turns[t].cards || []).length; c++) {
        var card = turns[t].cards[c]
        if (card.ledger ? !!root.dayCardLive({ id: card.ledger }) : (!card.accepted && !card.superseded && !card.declined)) out.push(card)
      }
    return out
  }
  property int talkCardFocus: -1      // which of talkCards the keys are on; -1: none
  readonly property bool talkCanSend: root.talkToPlanner || !!(root.talkData && root.talkData.chat)

  // The note's margin shows the box's one conversation too: its own turns
  // and, merged by time, what was said about the box with the planner.
  readonly property var noteTurns: {
    var own = root.chatTurns
    var b = root.blockBounds(root.currentHash)
    var key = b ? root.rootKeyOf(svc.noteDate, b.text.split("\n")[0]) : ""
    var planned = key !== "" ? (root.threads[key] || []) : []
    if (planned.length === 0) return own
    var rows = [], last = ""
    for (var i = 0; i < own.length; i++) { last = own[i].at || last; rows.push({ at: last, p: 0, i: i, t: own[i] }) }
    last = ""
    for (var j = 0; j < planned.length; j++) {
      last = planned[j].at || last
      rows.push({ at: last, p: 1, i: j, t: Object.assign({ who: "planner" }, planned[j]) })
    }
    // A turn not yet answered (no time) stays last, where it was typed.
    rows.sort(function (x, y) {
      var xa = x.at || "9999", ya = y.at || "9999"
      return xa < ya ? -1 : xa > ya ? 1 : x.p !== y.p ? x.p - y.p : x.i - y.i
    })
    return rows.map(function (r) { return r.t })
  }

  // The key of the box a line is (found by its words, as the page finds
  // a task: the note's lines and the editor's are not numbered alike), all
  // the way up to the box it is under in its note (the runner's
  // plan.root_key): whose conversation it shares.
  function rootKeyOf(date, line) {
    var byLine = {}, t = null
    for (var i = 0; i < root.tasks.length; i++) {
      var x = root.tasks[i]
      if (x.date !== date) continue
      byLine[x.line] = x
      if (!t && Task.sameWords(line, x.text)) t = x
    }
    var guard = 0
    while (t && t.parent >= 0 && byLine[t.parent] && guard++ < 50) t = byLine[t.parent]
    return t && t.key ? t.key : ""
  }
  readonly property bool talking: talkProc.running
  property bool planning: false
  property var proposalQueue: []      // answers waiting for the runner, in order
  property var doneNow: ({})
  property string justTicked: ""
  property real holdTasksUntil: 0
  property var afterTick: []          // what waits for the tick to be seen: a deadline's store write
  property bool showGrading: false    // the "waiting for a grade" band unfolded
  property var dashWhenFor: null     // what the dashboard's field is for: a task, or { deadline }
  property string dashWhenText: ""
  property string dashFieldKind: "when"   // "when" (t), "rename" (Ctrl+E) or "grade" (g)
  property string dashFieldStart: ""      // the words a rename starts from
  property string dashWhenError: ""       // why Enter did not take what is typed, said beside it
  onDashWhenTextChanged: root.dashWhenError = ""
  onDashWhenForChanged: { root.dashWhenError = ""; if (!root.dashWhenFor) root.dashWhenOffer = false }
  property int taskFocus: 0
  property string currentHash: ""
  property string currentTrigger: ""   // the sign on the block under the cursor, for the header's "ask"
  property var mention: null           // { start, query, items } while an `@` is being written
  property int mentionFocus: 0
  property bool searchOpen: false
  property bool replaceOpen: false     // find's second box, what a match becomes (Ctrl+Alt+F)
  // The keys sheet (Ctrl+/). `keysVersion` moves whenever a key does, so
  // every hint that names one is redrawn.
  property bool keysOpen: false
  property int keysVersion: 0
  property string keysFilter: ""
  property int keysFocus: -1
  property var keysListen: null      // { id, add, hypr } while waiting for the new key
  property string keysTake: ""       // a key another action has, pressed once
  property string keysNote: ""       // what just happened, or why not
  property string keysLoadError: ""  // keys.json read/parse error, if any
  property bool keysHyprLoading: false
  property var keysUndo: []          // [{ kind, snap | id, prev }] for Ctrl+Z in the sheet

  // Settings (Ctrl+, or "settings" at the sidebar's foot): what the page lets you
  // set without editing a file — the timetable's address, for now. Written
  // to settings.json beside config.json (the page's own, as keys.json is);
  // the runner reads the keys it allows from it over the config.
  property bool settingsOpen: false
  // Settings shows one view at a time: its sections, or what the agent knows.
  property string settingsView: "main"
  property var settingsState: null     // `longhand-agent timetable`, as JSON
  property bool settingsBusy: false    // the runner is asking the university
  property string settingsNote: ""     // what just happened, or why not
  property int settingsWrites: 0       // writes of settings.json asked for
  property int settingsSaves: 0        // …and done (settingsFile.onSaved)
  property var settingsAfter: []       // [{ n, then }]: what runs once write n is on disk
  property var timetableAgain: null    // { flags, index } asked for while the runner was busy
  property int settingsFocus: 0        // the row ↑↓ picks: a calendar, then settingsKinds
  property int settingsBusyIndex: -1   // the calendar being fetched; -1 all
  property string settingsFieldKind: "add"   // the field adds a calendar, or renames the picked one
  property var settingsData: ({})      // settings.json as last read or written

  // What's new, and the update (2026-11-29; Updates.qml, UpdateLine.qml,
  // WhatsNewSheet.qml, tools/updates.py). The card is over the middle as
  // the switcher is; "release" is a newer Longhand's notes, "installed" the
  // version here (and, once after an update, by itself). The update is
  // `longhand update`, started in a process of its own: on macOS, Windows
  // and other Linux desktops Longhand quits for it and opens again; under
  // Omarchy's shell nothing quits, and the page reloads by itself when the
  // plugins are copied (the same as `longhand update` in a terminal), so
  // it is offered there too.
  readonly property alias updates: updater
  readonly property bool inShell: !root.onWindows && !root.onMac && !root.onLinuxDesktop
  property bool whatsNewOpen: false
  property string whatsNewMode: "installed"
  property string whatsNewFrom: "center"
  // The card was opened (or asked) to look now: when the look finds a
  // newer one, the card becomes that release's (2026-11-30: it stayed on
  // the version installed, its notes under "v0.2.2 is out", and read as
  // what the update brings).
  property bool whatsNewLooking: false
  // The update card (2026-12-05): the version shown when it is not a
  // release's ("" this one; ←→ step through the rest), every change shown
  // or only the highlights (Tab), and opened by itself after an update.
  property string whatsNewTag: ""
  property bool whatsNewAll: false
  property bool whatsNewUpdated: false
  function showWhatsNew(mode, tag) {
    if (!root.whatsNewOpen) root.whatsNewFrom = root.here
    if (root.switcherOpen) root.switcherDone()
    root.whatsNewTag = tag || ""
    root.whatsNewAll = false
    root.whatsNewUpdated = false
    root.whatsNewMode = mode === "release" && updater.newer ? "release" : "installed"
    root.whatsNewOpen = true
    root.used("whats-new", root.whatsNewMode)
    // The installed version's words are its own; seen, they are not shown again.
    if (root.whatsNewMode === "installed" && updater.status && updater.status.whatsNew) updater.seen(updater.status.whatsNew.version)
    Qt.callLater(function () { if (root.whatsNewCard) root.whatsNewCard.keysRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
  }
  function toggleWhatsNew() {
    if (root.whatsNewOpen) root.closeWhatsNew()
    else root.showWhatsNew(updater.newer ? "release" : "installed")
  }
  function closeWhatsNew() {
    if (!root.whatsNewOpen) return
    root.whatsNewOpen = false
    root.whatsNewLooking = false
    updater.startError = ""               // said once: closed, it is not the card's next time
    if (!root.focusPane(root.whatsNewFrom)) root.focusCenter()
  }
  // The menu's Check for Updates… and Settings' look now: the card, saying what it found.
  function lookForUpdate() {
    updater.lookNow()
    if (!root.whatsNewOpen) root.showWhatsNew("installed")
    root.whatsNewLooking = true
  }
  function startUpdate() {
    if (!updater.newer) return
    root.flush()                          // what is typed is on the disk before anything quits
    root.used("update", root.inShell ? "shell" : "host")
    updater.startUpdate()
    // The card says each step as it goes (WhatsNewSheet.qml): opened for
    // it when the update came from the line under the date or Settings.
    if (!root.whatsNewOpen) root.showWhatsNew("release")
  }
  // ← older, → newer: the versions the card steps through (tools/updates.py, history).
  function whatsNewStep(d) {
    var card = whatsNewCard
    if (!card || card.release || card.working || card.histAt < 0) return
    var i = card.histAt + d
    if (i < 0 || i >= card.hist.length) return
    root.whatsNewTag = card.hist[i].tag
    root.whatsNewAll = false
    root.whatsNewUpdated = false
  }
  // GitHub's page for the version the card shows: an earlier one's own, not the newest's.
  function whatsNewUrl() {
    var shown = whatsNewCard ? whatsNewCard.shown : null
    if (shown && shown.url) return String(shown.url)
    return updater.newer && updater.status.url ? String(updater.status.url) : "https://github.com/pedrosekine/longhand/releases"
  }
  function whatsNewDo(act) {
    if (act === "whatsNewUpdate") root.startUpdate()
    else if (act === "whatsNewRelease") Qt.openUrlExternally(root.whatsNewUrl())
    else if (act === "whatsNewHide") { updater.dismiss(); root.closeWhatsNew() }
    else if (act === "whatsNewLook") root.lookForUpdate()
    else if (act === "whatsNewAll") {
      root.whatsNewAll = !root.whatsNewAll
    }
    else if (act === "whatsNewOlder") root.whatsNewStep(1)
    else if (act === "whatsNewNewer") root.whatsNewStep(-1)
    else if (act === "whatsNewLog") { if (updater.lastUpdate && updater.lastUpdate.log) Qt.openUrlExternally(Links.fileUrl(String(updater.lastUpdate.log))) }
    else root.closeWhatsNew()
  }
  function whatsNewKey(event) {
    if (Sc.hit(event, "whatsNew")) { root.closeWhatsNew(); return true }
    // A key that takes the keys elsewhere, or opens something over the
    // middle, closes the card first: Ctrl+1, Ctrl+2 and Ctrl+, moved them
    // behind it, the card still over them (2026-12-09). Zoom, save and the
    // like act with it open.
    var pressed = Sc.fromEvent(event)
    var away = ["keys", "settings", "pane1", "sideSpace", "pane2", "dashGo", "pane3", "roomSwap", "sidebar", "dayChat", "tabNext",
                "tabPrev", "linkBack", "linkForward", "day", "paneLeft", "paneRight", "paneFlip", "today", "switcher", "findAll", "projectKey"]
    for (var a = 0; a < away.length && pressed !== ""; a++)
      if (Sc.keysOf(away[a]).indexOf(pressed) >= 0) { root.closeWhatsNew(); root.anywhereKey(event); return true }
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    if (seq === "Esc") { root.closeWhatsNew(); return true }
    if (Sc.hit(event, "keysHere")) { root.closeWhatsNew(); root.toggleKeys(); return true }
    if (Sc.hit(event, "whatsNewUpdate")) { if (updater.newer && !updater.updating) root.whatsNewDo("whatsNewUpdate"); return true }
    if (Sc.hit(event, "whatsNewRelease")) { root.whatsNewDo("whatsNewRelease"); return true }
    if (Sc.hit(event, "whatsNewHide")) { if (root.whatsNewMode === "release" && updater.notice) root.whatsNewDo("whatsNewHide"); return true }
    if (Sc.hit(event, "whatsNewLook")) { root.whatsNewDo("whatsNewLook"); return true }
    if (Sc.hit(event, "whatsNewAll")) { root.whatsNewDo("whatsNewAll"); return true }
    if (Sc.hit(event, "whatsNewOlder")) { root.whatsNewDo("whatsNewOlder"); return true }
    if (Sc.hit(event, "whatsNewNewer")) { root.whatsNewDo("whatsNewNewer"); return true }
    if (Sc.hit(event, "whatsNewLog")) { if (updater.failed) root.whatsNewDo("whatsNewLog"); return true }
    if (seq === "Down" || seq === "J") { whatsNewCard.scrollNotes(1, false); return true }
    if (seq === "Up" || seq === "K") { whatsNewCard.scrollNotes(-1, false); return true }
    if (seq === "PgDn") { whatsNewCard.scrollNotes(1, true); return true }
    if (seq === "PgUp") { whatsNewCard.scrollNotes(-1, true); return true }
    if (seq === "Home") { whatsNewCard.scrollNotes(-9999, true); return true }
    if (seq === "End") { whatsNewCard.scrollNotes(9999, true); return true }
    return seq !== ""                     // the card keeps the keys: none goes to the note under it
  }
  // The line under the date's words (UpdateLine.qml).
  function updateLineDo(act) {
    if (act === "whatsNew") root.showWhatsNew("release")
    else if (act === "update") root.startUpdate()
    else if (act === "hide") updater.putOff()      // until tomorrow or the next start; the card's Del skips the version
    else if (act === "log") Qt.openUrlExternally(Links.fileUrl(String(updater.lastUpdate.log)))
    else if (act === "ack") updater.ack()
  }
  // Once after an update (tools/updates.py, whats_new): the version's
  // words, when the page is there to show them; else the next time it opens.
  function updatesRead() {
    if (root.whatsNewOpen && root.whatsNewLooking && !updater.looking) {
      root.whatsNewLooking = false
      if (updater.newer && root.whatsNewMode !== "release") root.whatsNewMode = "release"
    }
    var s = updater.status
    // Not in the pad, which holds the note alone: the next time the window opens.
    if (!s || !s.whatsNew || root.whatsNewOpen || !root.showing || root.pad || svc.needsSetup || !svc.configured) return
    root.showWhatsNew("installed")
    root.whatsNewUpdated = true           // "You're on v…" rather than the notes alone
  }
  // Settings → Updates: how it updates (2026-12-09; `updateMode` in
  // settings.json, tools/updates.py MODES): tell me, get it ready, install
  // on quit. Saved, the state is read again so a newer one seen is got
  // ready at once (Updates.qml, prepareIfDue).
  readonly property var updateModes: ["tell", "ready", "quit"]
  readonly property string updateMode: root.updateModes.indexOf(root.settingsData.updateMode) >= 0 ? root.settingsData.updateMode : "tell"
  function setUpdateMode(m) {
    if (root.updateModes.indexOf(m) < 0) return
    var cur = root.readSettings()
    if ((cur.updateMode || "tell") === m) return
    cur.updateMode = m
    root.used("update-mode", m)
    root.saveSettings(cur, function () { updater.prepareTried = ({}); updater.refresh() })
  }
  function stepUpdateMode(d, wrap) {
    var l = root.updateModes, i = l.indexOf(root.updateMode)
    var j = wrap ? (i + d + l.length) % l.length : Math.max(0, Math.min(l.length - 1, i + d))
    root.setUpdateMode(l[j])
  }
  // On Omarchy nothing quits: "install on quit" installs when the page is
  // put away. It waits a moment (what was typed reaches the disk; a page
  // opened again meanwhile keeps it waiting), then the update reloads the
  // page out of sight, and what's new shows when it is opened.
  function updateOnClose() {
    if (!root.inShell || updater.mode !== "quit" || !updater.isReady || updater.updating || updater.failed) return
    root.flush()
    closeUpdate.restart()
  }
  Timer {
    id: closeUpdate
    interval: 2000
    onTriggered: {
      if (root.showing || updater.updating || !updater.isReady) return
      root.used("update", "on-close")
      updater.startUpdate()
    }
  }
  // Settings → Updates: the daily look on or off (`updateCheck` in settings.json).
  function toggleUpdateCheck() {
    var cur = root.readSettings()
    cur.updateCheck = cur.updateCheck === false
    root.used("update-check", cur.updateCheck ? "on" : "off")
    root.saveSettings(cur, function () { if (cur.updateCheck) updater.due(); else updater.refresh() })
  }

  // The sound of a tick (2026-10-17), kept mindful: short and soft
  // (tick.wav, made by tools/make_tick.py), only for a tick the person makes
  // — never an untick, never a line the page or the check writes itself —
  // one at a time, never while notifications are silenced (Omarchy's Do
  // Not Disturb), and off in Settings if wanted.
  readonly property bool tickSoundOn: root.settingsData.tickSound !== false
  property int ticksHeard: 0           // ticks that asked for the sound (tests read this)
  readonly property string tickFile: String(Qt.resolvedUrl("tick.wav")).replace(/^file:\/\//, "")
  function tickSound() {
    if (!root.tickSoundOn) return
    root.ticksHeard++
    root.playTick(false)
  }
  // `force`: asked for in Settings ("hear it"), so Do Not Disturb does not
  // apply.
  function playTick(force) {
    // A test run may count the ticks and play none (LONGHAND_SILENT set).
    // Unset, Quickshell hands back null, not "": compared with "", that
    // read as set, and the page never played a tick (2026-10-17 to -19).
    if (tickSoundProc.running || !!Quickshell.env("LONGHAND_SILENT")) return
    var play = 'if command -v pw-play >/dev/null; then exec pw-play --volume=0.6 "$0"; else exec paplay "$0"; fi'
    tickSoundProc.command = ["sh", "-c", force ? play
      : '[ "$(omarchy-shell notifications isDnd 2>/dev/null)" = on ] && exit 0; ' + play, root.tickFile]
    tickSoundProc.running = true
  }
  Process { id: tickSoundProc }
  property var hyprKeys: null        // Hyprland's keys for the page: hyprkeys.py's state
  property bool keysAdopt: false     // Enter pressed once on "let the page keep these keys"
  readonly property var keyRows: { root.keysVersion; return Sc.rows(root.keysFilter, root.hyprKeys) }
  property var matches: []       // [{ start, end }] text offsets, in note order
  property int matchIndex: -1
  property int searchFrom: 0     // the cursor when the search opened
  // A block's conversation is filed under the hash of its text when it was
  // asked, and found again by its words: ticking the box, binding a date,
  // setting a priority or cancelling it leaves the conversation where it
  // was (2026-10-17). Changing the words still makes it another block.
  // `currentRec` is the hash the cursor's block's record lives under — the
  // block's own, or the one it had when it was answered.
  readonly property var recordKeys: {
    var idx = {}
    var b = agent.blocks
    for (var h in b) {
      var r = b[h]
      if (!Queue.answered(r)) continue
      // Records from before the key was kept: their first line(s) stand in.
      var ks = r.key ? [r.key]
        : r.head ? (r.group ? r.head.split(" / ") : [r.head]).map(function (t) { return Blocks.fnv1a(Task.identity(t)) })
        : []
      if (r.tid) ks = ks.concat(["^t" + r.tid])
      for (var i = 0; i < ks.length; i++)
        if (!idx[ks[i]] || String(r.at) > String(b[idx[ks[i]]].at)) idx[ks[i]] = h
    }
    return idx
  }
  // A block's conversation: under its own hash; else found by its words
  // (a tick, a date, a priority leave them); else the one its lines carry
  // through an edit of its words (Threads.js).
  function recordHash(hash, text, block) {
    if (hash === "" || Queue.answered(agent.record(hash))) return hash
    var words = root.blockWords(text)
    var byWords = root.recordKeys[words.key]
    if (byWords) return byWords
    // A task with an id (docs/tasks.md): its record, whatever its words became.
    if (words.tid && root.recordKeys["^t" + words.tid]) return root.recordKeys["^t" + words.tid]
    var carried = Threads.find(root.threadMap, block)
    return carried !== "" && Queue.answered(agent.record(carried)) ? carried : hash
  }
  property string currentRec: ""
  function refreshRec() {
    var b = root.blockBounds(root.currentHash)
    root.currentRec = root.recordHash(root.currentHash, b ? b.text : "", b)
  }
  onRecordKeysChanged: { root.refreshRec(); Qt.callLater(root.pinThreads) }
  onThreadMapChanged: root.refreshRec()
  readonly property var currentRecord: agent.record(currentRec)
  // The conversation as the margin shows it: what the runner has written,
  // plus the turn that has not landed yet.
  readonly property var chatTurns: {
    var rec = root.currentRecord
    var turns = rec && rec.chat ? rec.chat.slice() : []
    if (root.pendingChat && root.pendingChat.hash === root.currentRec)
      turns.push({ role: "student", text: root.pendingChat.text, refs: root.pendingChat.refs })
    return turns
  }
  // This block is away: asked and not back. `runningHash` can name a whole
  // list submission.
  readonly property bool answering: root.currentHash !== ""
    && ((!root.runAnswered && (root.runningHash.split(",").indexOf(root.currentHash) >= 0
                               || root.runningHash.split(",").indexOf(root.currentRec) >= 0))
        || root.sending.indexOf(root.currentHash) >= 0)
  // "read: The Seven Deadly Myths… (p. 1, 4)": what the agent read for the
  // reply under the cursor; nothing when it read nothing.
  function sayReads(rec) {
    var ds = rec && rec.documents ? rec.documents.filter(function (d) { return d.found }) : []
    if (ds.length === 0) return ""
    return "read: " + ds.map(function (d) {
      return d.document + (d.words === "" ? (d.whole === false ? " (its beginning)" : " (whole)")
        : d.pages && d.pages.length ? " (p. " + d.pages.join(", ") + ")" : "")
    }).join(" · ")
  }

  readonly property var currentProposals: (currentRecord && currentRecord.proposals) ? currentRecord.proposals : []
  // The margin's conversation as it is drawn (2026-10-23): each proposal
  // as a card right under the answer that made it — the turn says which
  // (`proposals`, indexes into the block's) — so it reads as part of the
  // conversation; the first answer's own, and any from before turns said
  // so, under the first answer. `{ card: i }` or `{ turn: t }`, in order,
  // which is also the order the keys go through the cards.
  readonly property var marginRows: {
    var props = root.currentProposals, turns = root.noteTurns, claimed = {}, rows = []
    for (var a = 0; a < turns.length; a++)
      if (turns[a].role === "agent" && turns[a].who !== "planner") (turns[a].proposals || []).forEach(function (i) { claimed[i] = true })
    for (var i = 0; i < props.length; i++) if (!claimed[i]) rows.push({ card: i })
    for (var t = 0; t < turns.length; t++) {
      rows.push({ turn: turns[t] })
      if (turns[t].role !== "agent" || turns[t].who === "planner") continue
      var mine = turns[t].proposals || []
      for (var k = 0; k < mine.length; k++) if (mine[k] < props.length) rows.push({ card: mine[k] })
    }
    return rows
  }
  // A card's words: a new deadline, or one already there moved.
  function marginCardFacts(p) {
    var m = p.moves
    // A new one beside others that read the same says so: it is not a
    // move (2026-11-15: "do this by wed" added a third AI Literacy course).
    var alike = !m && p.alike && p.alike.length ? "\nbeside " + p.alike.map(function (d) {
      return "#" + d.id + " (" + Qt.formatDate(new Date(d.due * 1000), "d MMM") + ")" }).join(", ") : ""
    return (m ? m.title : p.title) + ((p.project || p.subject) && !m ? " · " + (p.project || p.subject) : "") + alike
  }
  // The day as the page says days ("Fri 20 Nov", "tomorrow"); words the
  // agent wrote that are not a date ("friday") as written.
  function marginCardPill(p) {
    var when = /^\d{4}-\d{2}-\d{2}( \d{1,2}:\d{2})?$/.test(p.when || "") ? Say.sayDate(p.when) : p.when
    return p.moves ? Qt.formatDate(new Date(p.moves.due * 1000), "ddd d MMM") + " → " + when : "📅 " + when
  }
  // What's next: the dashboard's rows, in the order they ask something of
  // you (Next.js).
  readonly property var taskRows: Next.rows({ deadlines: dl.items, tasks: root.dashTasks, projects: root.allProjects, raised: root.raised,
                                              proposals: root.proposals, showShelf: root.showShelf, showGrading: root.showGrading,
                                              lens: root.dashLens, query: root.dashQuery, order: root.dashOrder,
                                              folds: root.dashFolds, weekStart: root.firstDow, now: new Date(root.dashNow), dayOrder: root.dayOrder })

  // The dashboard's minute (2026-11-27, as the note's since the editor
  // pass): what the clock changes — a deadline's hour passing, so its row
  // and pill turn late; midnight, so today's bands, "done today" and
  // "tomorrow" move on — is drawn without waiting for something else to
  // change. Read as the dashboard opens, then each minute while it is.
  property double dashNow: Date.now()
  Timer {
    interval: 60000
    running: root.dashOpen
    repeat: true
    onTriggered: root.dashNow = Date.now()
  }

  // The course strip above the dashboard's list (2026-11-03): a chip for
  // each course with something open, the ⌕ before them to type into, the
  // order after. Moving along it shows each course at once; Space adds
  // one; Enter unfolds it into every course with what it holds. The
  // courses picked and the order are kept (page.json); what is typed is
  // not.
  property var dashLens: []           // the courses shown; [] every one, "" no project
  property string dashQuery: ""       // what is typed into ⌕
  // By date since 2026-11-03: the order the student kept it in.
  // "week" (a band a day), "board" (a column a day), "course" (2026-12-01,
  // docs/explorations/dashboard-week); "date" and "ask" are still drawn for
  // a page.json that asks for them, never offered.
  property string dashOrder: "week"
  // By date, the bands folded or unfolded (Next.bandOpen): a band's id to
  // open or not, "*" for all at once. Kept in page.json.
  property var dashFolds: ({})
  // As drawn on the title row, by day first (2026-11-15); O goes round
  // them in this order.
  readonly property var dashOrders: ["week", "board", "course"]
  property int stripAt: -1            // the strip's cursor: 0 ⌕, 1 All, the chips, then the order; -1 the list
  property bool stripOpen: false      // unfolded
  property int stripPick: 0           // unfolded: 0 ⌕, then a row per chip, then the orders
  // Space kept a course: moving along the strip no longer shows each one,
  // and Space on another adds it. Until then the strip shows where its
  // cursor is, so Space could never add (found writing its test).
  property bool stripPinned: false
  readonly property var dashCourses: Next.courses({ deadlines: dl.items, tasks: root.dashTasks, projects: root.projects,
                                                    proposals: root.proposals, raised: root.raised,
                                                    lens: root.dashLens, query: root.dashQuery })
  readonly property var stripChips: root.dashCourses.chips
  readonly property var stripChipTags: root.stripChips.map(function (c) { return c.tag })
  readonly property int stripEnd: root.stripChips.length + 2      // the order, last
  readonly property bool dashNarrowed: root.dashLens.length > 0 || root.dashQuery.trim() !== ""
  // The dashboard's cursor stays on the same row when the list is drawn
  // again — rows added above it (a plan, the agent's steps) must not move
  // the next key onto another row. Only when its row is gone does the
  // cursor keep its place in the list.
  property string taskFocusKey: ""
  onTaskFocusChanged: {
    root.taskFocusKey = root.rowKey(root.taskRows[root.taskFocus])
    root.askPeek = false
    if (root.dashOrder === "board") Qt.callLater(root.settleBoardFocus)
  }
  onDashOrderChanged: if (root.dashOrder === "board") Qt.callLater(root.settleBoardFocus)
  // On the board the cursor is always on a card it draws (2026-12-02: left
  // on the agent's own question, which the board does not draw, it was lit
  // nowhere, and the board stayed scrolled to Friday, today off its edge).
  // Off a card, to today's first, else the first card there is.
  function settleBoardFocus() {
    if (root.dashOrder !== "board" || !root.dashOpen) return
    var cols = root.weekColumns()
    for (var c = 0; c < cols.length; c++) if (cols[c].indexOf(root.taskFocus) >= 0) return
    var hasRail = dash && dash.boardRail && root.taskRows.some(function (r) { return r.kind === "band" && String(r.id) === "none" })
    var days = hasRail ? cols.slice(1) : cols
    var at = days.concat(cols).filter(function (x) { return x.length > 0 })[0]
    if (at && root.taskFocus !== at[0]) root.taskFocus = at[0]
  }
  // The list as the dashboard draws it (2026-11-13): a model of keys, kept
  // in step with `taskRows` by key, so a row that is still there keeps its
  // drawn row. Drawn straight from `taskRows`, every letter typed into ⌕ —
  // or every course passed on the strip — threw every row away and drew
  // the list anew, about 1.6 ms a row: a quarter of a second a key for a
  // term's work. Now what the words leave out is only hidden, and comes
  // back as it was when they let it in again; the rows themselves are
  // compared as they are, so a row whose facts did not change is not
  // drawn again either. What is hidden is let go once nothing narrows the
  // list.
  ListModel { id: dashModelObj }
  property alias dashModel: dashModelObj
  property var dashEntries: ({})      // key -> { row, i }: the row, and where it is in taskRows
  property var dashSeen: ({})         // key -> { js, row }: each row drawn, hidden ones too, to keep one that did not change
  property var dashKeys: []           // the model's keys, in its order
  property var dashRowIds: []         // taskRows' keys, in its order
  readonly property string dashFocusId: root.dashRowIds[root.taskFocus] || ""
  function dashKeyOf(row) {
    var k = root.rowKey(row)
    if (k !== "") return k
    var it = row.item || {}
    return row.kind + "|" + (row.text || "") + "|" + (row.tag || "") + "|" + (it.id !== undefined ? it.id : (it.text || ""))
  }
  function syncDash() {
    var rows = root.taskRows
    var keys = [], count = {}
    var entries = {}
    var seen = root.dashSeen
    for (var i = 0; i < rows.length; i++) {
      var base = root.dashKeyOf(rows[i])
      var n = count[base] = (count[base] || 0) + 1
      var k = n > 1 ? base + "#" + n : base
      keys.push(k)
      var js = ""
      try { js = JSON.stringify(rows[i]) } catch (e) { js = "" }
      var was = seen[k]
      var row = was && js !== "" && was.js === js ? was.row : rows[i]
      seen[k] = { js: js, row: row }
      var old = root.dashEntries[k]
      var afterBand = i > 0 && rows[i - 1].kind === "band"
      entries[k] = old && old.row === row && old.i === i && old.afterBand === afterBand ? old : { row: row, i: i, afterBand: afterBand }
    }
    root.dashRowIds = keys
    root.dashEntries = entries
    // The model: every key in taskRows, in its order; keys it no longer
    // has stay (hidden) where they were, while the list is narrowed.
    var mk = root.dashKeys.slice()
    var pos = 0
    for (var j = 0; j < keys.length; j++) {
      var key = keys[j]
      var at = mk.indexOf(key, pos)
      if (at >= 0) { pos = at + 1; continue }
      var before = mk.indexOf(key)
      if (before >= 0) {
        dashModelObj.move(before, pos - 1, 1)
        mk.splice(before, 1)
        mk.splice(pos - 1, 0, key)
        continue
      }
      dashModelObj.insert(pos, { rowId: key })
      mk.splice(pos, 0, key)
      pos++
    }
    // Read from the lens and the words themselves: `dashNarrowed` may not
    // have caught up yet while taskRows tells of a letter just typed.
    var narrowedNow = root.dashLens.length > 0 || root.dashQuery.trim() !== ""
    if (!narrowedNow || mk.length > keys.length + 400) {
      for (var r = mk.length - 1; r >= 0; r--)
        if (!entries[mk[r]]) { dashModelObj.remove(r, 1); delete seen[mk[r]]; mk.splice(r, 1) }
    }
    root.dashKeys = mk
  }
  Component.onCompleted: {
    Sc.useDesktop(root.linuxDesktop); root.syncDash(); root.loadOmarchyThemes()
    // A box that takes typing has the keys (Shortcuts.js, chordDigit).
    Sc.useBox(function () { var f = root.Window.activeFocusItem; return !!f && f.cursorPosition !== undefined && !f.readOnly })
  }
  onDashNarrowedChanged: if (!root.dashNarrowed) Qt.callLater(root.syncDash)
  onTaskRowsChanged: {
    root.syncDash()
    if (root.dashOrder === "board") Qt.callLater(root.settleBoardFocus)
    var rows = root.taskRows
    if (root.taskFocusKey !== "") {
      for (var i = 0; i < rows.length; i++) {
        if (root.rowKey(rows[i]) !== root.taskFocusKey) continue
        // A row just closed from here moves to where done things go: the
        // cursor stays where it was, on the next thing to do, rather than
        // following it (ticking down a list is tick, tick, tick). On the
        // board a box with no day, done from the rail, goes up into Today,
        // earlier in the list than the rail (2026-12-02: the cursor followed
        // it there, a column away): so not by where it went, but by the
        // row that came after it (closedNext).
        // A row the list already had closed when it was ticked (read a step
        // behind its line: Space after Ctrl+Z took a drop back) may close
        // where it stands; it has gone on all the same (2026-12-07).
        if (root.justClosed === root.taskFocusKey && root.rowClosed(rows[i]) && (i !== root.taskFocus || root.closedStale)) {
          var after = -1
          for (var n = 0; root.closedNext !== "" && n < rows.length; n++)
            if (root.rowKey(rows[n]) === root.closedNext) { after = n; break }
          if (after >= 0) { root.justClosed = ""; root.taskFocus = after; root.taskFocusKey = root.closedNext; return }
          if (i > root.taskFocus) break
        }
        if (i !== root.taskFocus) root.taskFocus = i
        return
      }
      if (i < rows.length) { root.justClosed = ""; root.settleTaskFocus(); root.taskFocusKey = root.rowKey(rows[root.taskFocus]); return }
      // Gone from the list as drawn, though not from the notes: a day given
      // that puts it in a band folded, say. Where it went is said, so it
      // does not seem to have vanished (2026-11-27).
      root.sayWhereItWent(root.taskFocusKey)
    }
    root.settleTaskFocus()
  }
  // A row the cursor can be on: not a heading or a month, nor a band with
  // nothing to fold.
  function rowActs(row) {
    return !!row && row.kind !== "head" && row.kind !== "month"
      && !(row.kind === "band" && (row.count === 0 || row.fixed || row.day))
  }

  // The week and the board (2026-12-01): the rows of each day, in order —
  // on the board the rail of what has no day first and what is past the
  // week last, as they are drawn; on the board only the boxes, which are
  // its cards.
  function weekColumns() {
    var rows = root.taskRows, groups = [], cur = null
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (r.kind === "band") { cur = { id: String(r.id), items: [] }; groups.push(cur); continue }
      if (r.kind === "head") {                               // as the board draws it (WeekBoard.groups)
        cur = r.text === "FROM THE AGENT" ? { id: "agent", items: [] } : null
        if (cur) groups.push(cur)
        continue
      }
      if (!cur || !root.rowActs(r)) continue
      if (root.dashOrder === "board" && r.kind !== "task" && r.kind !== "deadline" && r.kind !== "proposal" && r.kind !== "question" && r.kind !== "told") continue
      cur.items.push(i)
    }
    var days = groups.filter(function (g) { return g.id.charAt(0) === "d" || g.id.indexOf("free") === 0 })
    var none = groups.filter(function (g) { return g.id === "none" })
    var after = groups.filter(function (g) { return g.id === "later" })
    if (root.dashOrder !== "board") return days.concat(none, after).map(function (g) { return g.items })
    // The rail one column: Unplanned, then what the agent asks about no day.
    var rail = groups.filter(function (g) { return g.id === "none" || g.id === "agent" })
      .reduce(function (a, g) { return a.concat(g.items) }, [])
    return (dash && dash.boardRail && rail.length > 0 ? [rail] : []).concat(days.concat(after).map(function (g) { return g.items }))
  }
  // ← → to the day before or after (its first row in the week; on the
  // board, the row as far down); ↑ ↓ on the board stay in the day.
  function weekKey(e) {
    if (root.dashOrder !== "week" && root.dashOrder !== "board") return false
    var board = root.dashOrder === "board"
    var dx = Sc.hit(e, "dashFold") ? -1 : Sc.hit(e, "dashUnfold") ? 1 : 0
    var dy = board && Sc.hit(e, "dashUp") ? -1 : board && Sc.hit(e, "dashDown") ? 1 : 0
    if (dx === 0 && dy === 0) return false
    var cols = root.weekColumns()
    var c = -1, at = 0
    for (var k = 0; k < cols.length && c < 0; k++) {
      var j = cols[k].indexOf(root.taskFocus)
      if (j >= 0) { c = k; at = j }
    }
    if (c < 0) {
      // In the week view, rows outside the day bands (Set aside, Waiting for
      // a grade, From the agent) keep their normal band fold/unfold keys.
      if (!board) return false
      var first = cols.filter(function (x) { return x.length > 0 })[0]
      if (first) root.taskFocus = first[0]
      return true
    }
    if (dy !== 0) {
      // Up from the top card of any board column climbs straight onto the strip.
      if (dy < 0 && at === 0) { root.enterStrip(root.lensChip()); return true }
      root.taskFocus = cols[c][Math.max(0, Math.min(cols[c].length - 1, at + dy))]
      return true
    }
    for (var n = c + dx; n >= 0 && n < cols.length; n += dx) {
      if (cols[n].length === 0) continue
      root.taskFocus = cols[n][board ? Math.min(at, cols[n].length - 1) : 0]
      return true
    }
    return true
  }
  // The cursor where a row can be: in the list, on a row that acts —
  // nearest below, else above (2026-11-27: the last proposal declined took
  // its band's heading with it, and the cursor was left past the end, lit
  // nowhere, where ↑ climbed onto the strip; a band unfolded left it on
  // the heading that took the band's place).
  function settleTaskFocus() {
    var rows = root.taskRows
    if (rows.length === 0) { if (root.taskFocus !== 0) root.taskFocus = 0; return }
    var at = Math.max(0, Math.min(root.taskFocus, rows.length - 1))
    if (!root.rowActs(rows[at])) {
      var down = at, up = at
      while (down < rows.length && !root.rowActs(rows[down])) down++
      while (up >= 0 && !root.rowActs(rows[up])) up--
      at = down < rows.length ? down : up >= 0 ? up : at
    }
    if (at !== root.taskFocus) root.taskFocus = at
    else root.taskFocusKey = root.rowKey(rows[at])
  }
  // A box the cursor was on, now in a band folded (or set aside): its
  // band named, in passing.
  function sayWhereItWent(key) {
    if (key.charAt(0) !== "t" && key.charAt(0) !== "d") return
    var all = Next.rows({ deadlines: dl.items, tasks: root.dashTasks, projects: root.allProjects, raised: [], proposals: [],
                          showShelf: true, showGrading: true, lens: root.dashLens, query: root.dashQuery,
                          order: root.dashOrder, folds: { "*": true }, weekStart: root.firstDow, now: new Date(root.dashNow) })
    var band = null
    for (var i = 0; i < all.length; i++) {
      if (all[i].kind === "band") band = all[i]
      if (root.rowKey(all[i]) === key) {
        // Done today needs no word: the tick said it.
        if (band && !band.fixed && band.id !== "done") root.showHint("now under " + band.text.toLowerCase() + ", folded · " + root.keyName("dashOpen") + " on it opens it")
        return
      }
    }
  }
  readonly property bool replyWaiting: root.hasUnreadInNote()

  // The first run wrote the config (SetupSheet.qml): once it is read —
  // which can be before or after the sheet says it is done — the page opens
  // as it does from nothing, on today's note.
  property bool setupPending: false
  onSetupPendingChanged: root.afterSetup()
  function afterSetup() {
    if (!root.setupPending || !svc.configured) return
    root.setupPending = false
    root.refreshProjects()
    root.loadHorizon()
    agent.reload()
    svc.openToday()
    Qt.callLater(editor.focusNote)
    // What a newcomer needs goes in the empty note itself, as its welcome
    // (below), the held Ctrl's keys too: said in the status line, it was
    // cut off in the window and pushed the date out, and gone after 6 s
    // (2026-11-29, the sheet looked at). The keys that open the page from
    // anywhere are read as the keys sheet reads them: Hyprland's, Windows'
    // or macOS's.
    root.welcome = true
    root.savePageState()
    root.hypr(["state"])
  }

  // Another notes folder, chosen in Settings (Service.notesMoved,
  // 2026-12-09): the page was set up already, so afterSetup never ran, and
  // what was typed went on into the old folder's note while the projects,
  // the tasks and the files stayed the old folder's until a restart. What
  // was typed is written first, to the note it was typed in (its file is
  // the old folder's still); the sheets beside, the way back and a paper
  // in the middle were the old folder's, and go; then all that is read
  // from the folder is read again, and today's note opened in the new one
  // (once the write in flight has landed, as openNote waits).
  function notesMoved() {
    if (root.setupPending || !svc.configured) return
    root.flush()
    while (root.dropBeside()) {}
    root.backStack = []
    root.foreStack = []
    if (pdfPane) pdfPane.keep()
    root.pdfRel = ""
    if (root.projectOpen) { root.projectOpen = false; root.sections = [] }
    root.refreshProjects()
    root.loadHorizon()
    agent.reload()
    root.refreshTasks()
    root.pendingFile = null
    if (svc.saving) root.pendingStamp = svc.todayStamp()
    else { root.pendingStamp = ""; svc.openToday() }
  }

  // The first note's welcome (2026-11-29, the first five minutes): faint
  // words where the empty note is, on today's note after the first run,
  // until the first thing is typed (kept in page.json, so it outlasts a
  // restart but never comes back). Not in the status line: that is one
  // line in the accent that goes after 6 s, and two or three of them in
  // turn would be a tour; in the note the words wait to be read, cover
  // nothing, and go with the first key, so they never stand in the way of
  // the hand (docs/hints.md: help for the hand that is moving). Never in
  // the note's text, so never written to the file.
  property bool welcome: false
  readonly property bool welcomeShown: root.welcome && !svc.needsSetup && svc.ready && svc.isToday && root.dayNote
    && !svc.readOnly && !root.pdfShown && editor.text.trim() === ""
  readonly property string welcomeWrite: "Write anything. It is saved as you type."
  // The four marks a line can start with, in as few words as they take
  // (2026-12-09). Still gone with the first key, as decided on 2026-11-29
  // (docs/install.md, "a first-day guide that stays": looked at and left).
  readonly property string welcomeMarks: "# a heading · [] a to-do, every one gathered in the dashboard ("
    + root.keyName("pane2") + ") · @ a project · [@ a paper from your library"
  // With a model: how to ask, that the agent knows Longhand itself
  // (agent/manual.md goes with a block that asks how), and what asking
  // sends. Without one: that it is off, and where it is turned on.
  readonly property string welcomeAsk: !svc.agentModel ? "The agent is off; Settings → The agent → Model turns it on."
    : root.keyName("ask") + " asks the agent about a line; a question or a to-do gets its answer beside the note. "
      + "Ask it how anything in Longhand works."
  readonly property string welcomePrivate: !svc.agentModel ? ""
    : "Asking, and opening the page, sends today's note (not its private parts); what it learns about you is in Settings → The agent → What it knows."
  // The keyboard's own help (KeyBadge.qml), once, where it waits to be read.
  readonly property string welcomeHold: "Hold " + (root.onMac ? "Cmd" : "Ctrl") + " to see the keys on everything; "
    + root.keyName("keys") + " lists them all."
  // The keys that open the page from anywhere, as the system has them; on
  // Omarchy without them, where they are given. On Windows, where the
  // tray hides its icons.
  readonly property string welcomeKeys: {
    var st = root.hyprKeys, acts = st && st.actions ? st.actions : []
    var keyOf = function (id) {
      var a = acts.filter(function (x) { return x.id === id })[0]
      return a && a.keys && a.keys.length ? Sc.show(a.keys[0]) : ""
    }
    var p = keyOf("page"), w = keyOf("alongside")
    var out = p !== "" ? p + " opens Longhand from anywhere" + (w !== "" ? ", " + w + " as a window" : "") + "."
      : root.onLinuxDesktop ? "Your desktop's keyboard settings can open Longhand from anywhere: bind `longhand toggle` there."
      : !root.onMac && !root.onWindows && st ? "The keys sheet's last row (" + root.keyName("keys") + ") gives Longhand keys to open it from anywhere."
      : ""
    if (root.onWindows) out += (out !== "" ? " " : "") + "Longhand's icons in the taskbar may be under its ^ arrow."
    return out
  }
  function welcomeSeen() {
    if (!root.welcome) return
    root.welcome = false
    root.savePageState()
  }
  // While the first run asks (SetupSheet.qml), only the window's keys reach
  // the page: no pane opens over a page with no notes yet (2026-11-29:
  // Ctrl+1, Ctrl+, and the rest did), and the header's seal and date are
  // no doors.
  function setupKey(event) {
    if (root.editMenuKey(event)) return true
    root.keysTook(event)
    if (Sc.hit(event, "closeWindow")) { root.putAway(); return true }
    if (Sc.hit(event, "quit")) { root.quitApp(); return true }
    if (root.onMac && Sc.fromEvent(event) === "Ctrl+M") { root.minimizeWindow(); return true }
    if (Sc.hit(event, "zoomIn")) { root.zoomBy(1); return true }
    if (Sc.hit(event, "zoomOut")) { root.zoomBy(-1); return true }
    if (Sc.hit(event, "zoomReset")) { root.setZoom(1); return true }
    if (Sc.hit(event, "pin")) { root.togglePin(); return true }
    return false
  }
  // No model chosen (the first run's "not now"): not a private note, which
  // is what the page said of it until 2026-11-29.
  readonly property bool agentOffNow: svc.configured && !svc.agentModel
  function agentOffWhy(what) {
    if (root.agentOffNow)
      return "the agent is off: no model chosen yet · Settings (" + root.keyName("settings") + ") → the model"
    return "private: the agent sees nothing of this " + (what || "note")
  }
  // No config yet is not a problem: the setup sheet asks instead.
  readonly property string problem: svc.needsSetup ? "" : svc.configError || svc.error

  // `{"shape":"alongside"}` asks for the window: it takes the sheet back
  // from the overlay if that is up. Anything else brings the overlay up,
  // over the window if there is one. Only coming from nothing counts as
  // opening the page, and runs the automatic pass.
  //
  // `{"goto":"[[2026.10.09#^d6]]"}` (the deadlines popup's `o`) opens on the
  // line that stands for deadline #6, in the window if that is where the
  // page already is.
  //
  // `{"view":"dashboard"}` opens on the dashboard: the deadlines popup's
  // "+N more", the bar glyph's right button, the tray's line for what the
  // agent asks (all three said "in the dashboard" and opened the note).
  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }
    var goto = payload.goto ? Bound.parseLink(payload.goto) : null
    var toDash = payload.view === "dashboard"
    // `{"open": path}`: a file given to the page (openGiven).
    var given = payload.open ? String(payload.open) : ""
    var fresh = !root.showing
    // The pad holds the note alone: the dashboard, a file given, the
    // first run's questions or a problem to fix open in the window, and
    // so does the window already showing more than its note.
    var padFits = !toDash && given === "" && !svc.needsSetup && root.problem === "" && !(root.windowOpen && root.beyondNote)
    if (payload.shape === "alongside" || ((goto || toDash || given) && root.windowOpen && !root.overlayOpen) || (!padFits && !root.overlayOpen)) {
      // Already a window (maybe on another workspace): bring it here. The
      // app launcher waits for a window to appear or take focus, and says
      // "Launching…" over the page until one does.
      if (root.windowOpen && !root.overlayOpen) root.raiseWindow()
      root.windowOpen = true
      // The sheet straight to the window, as F11 takes it: no slide.
      if (root.overlayOpen) { root.pinning = true; root.dismiss(); root.pinning = false }
    } else if (root.windowActive) {
      // The window is in front with the keys: the overlay over it would
      // show the same sheet a little larger and leave the window empty
      // behind it ("on the overlay"). The window stays, and says what
      // fills the screen instead.
      if (toDash) { root.showDash(); return }
      root.showHint("already open here · " + root.keyName("pin") + " for full screen")
      return
    } else {
      var arriving = !root.overlayOpen || root.padLeaving
      root.overlayOpen = true
      if (arriving) root.padArrive()
    }
    if (fresh) {
      if (pdfPane) pdfPane.keep()
      root.pdfRel = ""
      root.sidebarOpen = false
      root.sidebarSpace = "time"
      root.vaultIndex = null
      // The margin is on-demand only, so a page opened from nothing shows
      // the note alone — not the panel the last session left open.
      root.marginOpen = false
      root.dashOpen = false
      root.projectOpen = false
      root.marginFocus = -1
      root.projectOpen = false
      // The pad holds the note alone: what the window was left showing
      // waits for the window (2026-12-10).
      if (root.overlayOpen) {
        if (root.keysOpen) root.toggleKeys()
        if (root.settingsOpen) root.toggleSettings()
        root.dayOpen = false
        root.peek = null
      }
      // `@` can call a project without the sidebar ever being opened.
      root.refreshProjects()
      root.loadHorizon()
      // The day's plan, at most once a day (the runner decides) — after the
      // calendars the opening fetches, so it plans around today's copy.
      root.afterFetch(function () { root.runPlan(false) })
      // The agent's weekly review, when a week has passed since the last.
      if (!reviewProc.running && svc.agentModel) {
        reviewProc.command = [svc.runner, "review", "--if-due"]
        reviewProc.running = true
      }
      // A newer Longhand, when a day has passed since the last look (and
      // the look is on); what is new in this one, once (Updates.qml).
      updater.due()
      agent.reload()
      // A write still on its way (one the system refused, tried again):
      // the day goes in once it lands, never over its words (openPending).
      var stem = goto && svc.configured && goto.stem !== svc.todayStamp() ? goto.stem : svc.configured ? svc.todayStamp() : ""
      if (svc.saving && stem !== "" && stem !== svc.noteDate) { root.pendingStamp = stem; root.pendingFile = null; root.setAside() }
      if (goto && svc.configured && goto.stem !== svc.todayStamp()) {
        if (!svc.saving) svc.openDate(goto.stem)
      } else {
        root.openPassPending = true
        if (!svc.saving || svc.noteDate === stem) svc.openToday()
        if (svc.ready && root.pendingStamp === "") root.openPass()
      }
    }
    if (goto) {
      root.pendingGoto = goto.id
      if (svc.ready && svc.noteDate === goto.stem) root.landOnGoto()
      else if (!fresh) root.openNote(goto.stem)
    }
    Qt.callLater(editor.focusNote)
    if (root.overlayOpen && root.beyondNote) Qt.callLater(root.padElsewhere)
    if (toDash) Qt.callLater(root.showDash)
    if (given !== "") {
      // Opened from nothing, the day's note is on its way first: the file
      // once it is there (svc's onLoaded), or in a moment if it was there.
      if (fresh) { root.pendingOpen = given; pendingOpenTimer.restart() }
      else Qt.callLater(function () { root.openGiven(given) })
    }
  }
  // The weekly review of the agent (docs/agent.md, the improvement loop):
  // written when the page opens and a week has passed, said once.
  Process {
    id: reviewProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var r = JSON.parse(text)
          if (r.written) root.showHint("this week's review of the agent is ready — Settings → The agent")
        } catch (e) {}
      }
    }
  }

  // A file given to the page from outside it: dropped on the page or its
  // window, and on a Mac dropped on the Dock's icon or opened with "Open
  // With" (longhand_host.py, a FileOpen event); anywhere, `longhand summon
  // '{"open": path}'`, as the shell's summon takes it. A PDF opens in the
  // middle and a Markdown note as the note, as the Files pane opens them:
  // one in the vault as any of its files, one outside it as it is (a PDF
  // unmarked, a note read only, as a project's page from outside is).
  property string pendingOpen: ""
  Timer { id: pendingOpenTimer; interval: 1500; onTriggered: root.takePendingOpen() }
  function takePendingOpen() {
    pendingOpenTimer.stop()
    if (root.pendingOpen === "") return
    var p = root.pendingOpen
    root.pendingOpen = ""
    root.openGiven(p)
  }
  function givenKind(path) {
    var p = String(path || "")
    return /\.pdf$/i.test(p) ? "pdf" : /\.(md|markdown)$/i.test(p) ? "note" : ""
  }
  function openGiven(path) {
    var p = String(path || "").replace(/\\/g, "/")
    if (p === "") return false
    var kind = root.givenKind(p)
    if (kind === "") { root.showHint("“" + Links.baseOf(p) + "” is not a PDF or a note: only those open here"); return false }
    if (!svc.configured) { root.showHint("no vault set yet: Settings first"); return false }
    var v = String(svc.config.vault || "").replace(/\\/g, "/").replace(/\/+$/, "")
    var inVault = v !== "" && p.indexOf(v + "/") === 0
    var rel = inVault ? p.slice(v.length + 1) : p
    root.used("given", kind)
    if (kind === "pdf") root.openPdf(rel)
    else root.openFile(rel, !inVault)
    return true
  }

  // A picture pasted (Ctrl+V with no words on the clipboard: a screenshot)
  // or dropped on the note (2026-12-09): kept in the vault where Obsidian
  // would keep it (page_fs.py attach: the vault's attachment folder, else
  // `attachments` beside the note) and written into the note on a line of
  // its own, `![](attachments/Pasted image ….png)`, where the page draws it.
  // `path` is the dropped file; "" is the clipboard's.
  function pictureFits() {
    return svc.ready && svc.configured && !svc.readOnly && !editor.readOnly && root.centerView === "note" && !root.pdfShown
  }
  function attachPicture(path) {
    if (!root.pictureFits()) return false
    if (attachProc.running) { root.showHint("still keeping the last picture"); return true }
    attachProc.how = path === "" ? "paste" : "drop"
    attachProc.note = svc.notePath
    attachProc.command = ["python3", root.pageFsPy, "attach", svc.config.vault, svc.notePath,
                          path === "" ? "--clipboard" : path, Qt.formatDateTime(new Date(), "yyyyMMddHHmmss")]
    attachProc.running = true
    return true
  }
  Process {
    id: attachProc
    property string how: ""
    property string note: ""
    stdout: StdioCollector {
      onStreamFinished: {
        var parts = String(text).trim().split("\t")
        if (parts[0] !== "ok") {
          // A paste with nothing on the clipboard says nothing: it was no picture.
          if (attachProc.how === "drop" || parts[1] !== "no picture on the clipboard")
            root.showHint("the picture was not kept: " + (parts[1] || "no answer"))
          return
        }
        if (svc.notePath !== attachProc.note || !root.pictureFits()) return
        root.putPicture(parts[1])
        root.used("picture", attachProc.how)
      }
    }
  }
  // `![](link)` on the cursor's line when it is empty, else on a line of
  // its own after it; one step to undo.
  function putPicture(link) {
    var md = "![](" + link + ")"
    var r = editor.rows[root.lineIndexAt(editor.cursorPosition)]
    editor.snapshot(true)
    if (r && r.raw.trim() === "") {
      editor.replace(r.start, r.start + r.raw.length, md)
      editor.setCursor(r.start + md.length, true)
    } else {
      var end = r ? r.start + r.raw.length : editor.text.length
      editor.insert(end, "\n" + md)
      editor.setCursor(end + 1 + md.length, true)
    }
  }

  // ------------------------------------------------------------ usage

  // What the page is used for, for judging it after a stretch of real use
  // (`longhand-agent stats`): event names and numbers only, never a word of
  // the notes. Appended to the state folder — not the vault, never in a
  // payload — a few lines at a time.
  readonly property string usagePath: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/usage.tsv"
  property var usageBuf: []
  property double openedAt: 0

  function used(event, detail) {
    root.usageBuf = root.usageBuf.concat([Math.floor(Date.now() / 1000) + "\t" + event + "\t" + (detail === undefined ? "" : detail)])
  }

  function flushUsage() {
    if (root.usageBuf.length === 0 || usageProc.running) return
    usageProc.command = ["python3", root.pageFsPy, "append", root.usagePath, root.usageBuf.join("\n")]
    root.usageBuf = []
    usageProc.running = true
  }
  Process { id: usageProc; onExited: root.flushUsage() }

  onShowingChanged: {
    if (root.showing) {
      root.openedAt = Date.now()
      root.used("open", root.overlayOpen ? "overlay" : "window")
    } else if (root.openedAt > 0) {
      root.used("close", Math.round((Date.now() - root.openedAt) / 1000))
      root.openedAt = 0
      root.ctrlLetGo()
      root.flushUsage()
      if (root.countKeys()) root.writeTaught()
      root.updateOnClose()
    }
    // Put away, the paper in the middle is let go of: its place kept, its
    // document and its pages' pictures unloaded (PdfPane's loader), not
    // held until the page opens again — which starts on the note anyway
    // (open, `fresh`). 2026-11-29: a PDF put away with the page kept
    // Longhand at its PDF-open size.
    if (!root.showing && root.pdfRel !== "") {
      if (pdfPane) pdfPane.keep()
      root.pdfRel = ""
    }
  }

  function zoomBy(dir) {
    var steps = root.zoomSteps
    var i = 0
    for (var k = 0; k < steps.length; k++) if (Math.abs(steps[k] - root.zoom) < Math.abs(steps[i] - root.zoom)) i = k
    root.setZoom(steps[Math.max(0, Math.min(steps.length - 1, i + dir))])
  }

  function setZoom(z) {
    if (z === root.zoom) { zoomHint.restart(); return }
    root.zoom = z
    root.used("zoom", z)
    zoomHint.restart()
    root.savePageState()
    root.scheduleRepaint()
  }

  function savePageState() {
    zoomFile.setText(JSON.stringify({ zoom: root.zoom, dashSeen: root.dashSeenId, chatSeen: root.chatSeen,
                                      dashLens: root.dashLens, dashOrder: root.dashOrder, dashFolds: root.dashFolds, dashViews: 1,
                                      railBeside: root.railBeside ? true : undefined,
                                      railFolded: root.railFolded ? true : undefined,
                                      dayOrder: root.keptDayOrder(),
                                      recent: root.recentRels.length > 0 ? root.recentRels : undefined,
                                      welcome: root.welcome ? true : undefined }) + "\n")
  }

  // The global keys: the page itself and where you are in it, wherever the
  // keyboard is — every place's handler asks this first, a box you type in
  // too. Every key the page answers to is named in Shortcuts.js, where the
  // student can move it (the keys sheet, below); the ones read here are
  // its "any" place.
  // The mouse's menu open: its keys first (EditMenu.key), for whatever runs
  // its own keys before the page's.
  function editMenuKey(event) { return editMenu.opened && editMenu.key(event) }
  function anywhereKey(event) {
    if (root.editMenuKey(event)) return true
    root.keysTook(event)   // every pane's keys come through here first
    if (Sc.hit(event, "closeWindow")) { root.closeWindowKey(); return true }
    if (Sc.hit(event, "quit")) { root.quitApp(); return true }
    if (root.onMac && Sc.fromEvent(event) === "Ctrl+M") { root.minimizeWindow(); return true }
    if (Sc.hit(event, "zoomIn")) { root.zoomBy(1); return true }
    if (Sc.hit(event, "zoomOut")) { root.zoomBy(-1); return true }
    if (Sc.hit(event, "zoomReset")) { root.setZoom(1); return true }
    if (Sc.hit(event, "keys")) { root.toggleKeys(); return true }
    if (Sc.hit(event, "settings")) { root.toggleSettings(); return true }
    // A task's card is over everything (2026-12-01): a key that takes the
    // keys elsewhere, or opens something over the middle, leaves it first.
    // Until then the keys went to rows under the dark, where Space ticked
    // one unseen.
    if (root.cardOpen) {
      var pressed = Sc.fromEvent(event)
      var away = ["whatsNew", "pane1", "sideSpace", "pane2", "dashGo", "pane3", "roomSwap", "sidebar", "dayChat", "tabNext", "tabPrev", "linkBack", "linkForward", "day",
                  "paneLeft", "paneRight", "paneFlip", "today", "switcher", "findAll", "projectKey"]
      for (var a = 0; a < away.length && pressed !== ""; a++) {
        if (Sc.keysOf(away[a]).indexOf(pressed) < 0) continue
        root.closeTalk(true)
        // The middle is where leaving a card puts the keys: the keys that
        // ask for it are answered (again, Ctrl+2 would flip to the note).
        // Alt+Left with no sidebar open stops at the dashboard instead of
        // flashing "nothing to the left".
        if (away[a] === "pane2" || away[a] === "dashGo" || (away[a] === "paneLeft" && !root.leftShown)) return true
        // The other chat, from a card: the day's (its chat was the card's).
        if (away[a] === "roomSwap") { root.openDay(""); return true }
        break
      }
    }
    if (Sc.hit(event, "whatsNew")) { root.toggleWhatsNew(); return true }
    if (Sc.hit(event, "pane1")) { root.paneKey("left"); return true }
    if (Sc.hit(event, "sideSpace")) { root.switchSpace(1); return true }
    if (Sc.hit(event, "pane2")) { root.paneKey("center"); return true }
    if (Sc.hit(event, "dashGo")) { root.showDash(); return true }
    if (Sc.hit(event, "pane3")) { root.paneKey("right"); return true }
    if (Sc.hit(event, "roomSwap")) { root.roomSwap(); return true }
    if (Sc.hit(event, "sidebar")) { root.toggleSidebar(); return true }
    if (Sc.hit(event, "dayChat")) { root.openDay(""); return true }
    if (Sc.hit(event, "tabNext")) { root.cycleTab(1); return true }
    if (Sc.hit(event, "tabPrev")) { root.cycleTab(-1); return true }
    if (Sc.hit(event, "linkBack")) { root.goBack(-1); return true }
    if (Sc.hit(event, "linkForward")) { root.goBack(1); return true }
    if (Sc.hit(event, "day")) { root.toggleRight(); return true }
    if (Sc.hit(event, "paneLeft")) { root.movePane(-1); return true }
    if (Sc.hit(event, "paneRight")) { root.movePane(1); return true }
    if (Sc.hit(event, "paneFlip")) { root.flipPane(); return true }
    if (Sc.hit(event, "paneWider")) { root.nudgePane(100); return true }
    if (Sc.hit(event, "paneNarrower")) { root.nudgePane(-100); return true }
    if (Sc.hit(event, "today")) { root.goToday(); return true }
    if (Sc.hit(event, "pin")) { root.togglePin(); return true }
    if (Sc.hit(event, "copyPath")) { root.copyPath(); return true }
    if (Sc.hit(event, "save")) { root.saveNow(); return true }
    if (Sc.hit(event, "switcher")) { root.toggleSwitcher(); return true }
    if (Sc.hit(event, "findAll")) { root.findAll(); return true }
    if (Sc.hit(event, "projectKey")) { root.projectByKey(event); return true }
    return false
  }

  // Ctrl+Shift+C: the path of what you are on, for an agent outside the
  // page (Where.js). A row of Files, the PDF open, a task on the dashboard
  // (its note and line), else the note, at the cursor's line or the lines
  // selected. The keys and settings are no file.
  function pathHere() {
    var vault = svc.config ? svc.config.vault : ""
    if (root.here === "left" && root.sidebarSpace === "files") {
      var fp = sidebar.filesPaneRef
      var r = fp.shown[fp.pick]
      return r && !r.none && vault !== "" ? vault + "/" + r.rel.replace(/\/$/, "") : ""
    }
    // The sheet beside the note, its tab's: what is read there.
    if (root.here === "beside" && root.beside) {
      var br = root.beside.rel
      return Links.isAbs(br) ? br : vault !== "" ? vault + "/" + br : ""
    }
    if (root.cardOpen) {
      if (root.cardDoc && root.cardDoc.rel) return vault !== "" ? vault + "/" + root.cardDoc.rel : root.cardDoc.rel
      if (root.cardTask && root.cardTask.file) return root.cardTask.file + ":" + (root.cardTask.line + 1)
    }
    if (root.centerView === "dash") {
      var row = root.taskRows[root.taskFocus]
      var dt = !row ? null : row.kind === "task" ? row.task : row.kind === "deadline" ? root.taskOfAnchor(row.deadline.id) : null
      return dt && dt.file ? dt.file + ":" + (dt.line + 1) : ""
    }
    if (root.centerView !== "note") return ""
    // The export: the note it reads, at the picked block's line (a
    // deadline's section may be another day's than the note behind it).
    if (root.exportOpen) {
      var er = root.exportRows[root.exportFocus]
      return root.exportData && root.exportData.note ? root.exportData.note + (er ? ":" + (er.start + 1) : "") : ""
    }
    if (root.pdfShown) return Links.isAbs(root.pdfRel) ? root.pdfRel : vault !== "" ? vault + "/" + root.pdfRel : ""
    if (svc.notePath === "" || !svc.ready) return ""
    var body = editor.text
    var whole = svc.joinHeader(body)
    var before = whole.substring(0, whole.length - body.length)
    return editor.spanning ? Where.at(svc.notePath, before, body, editor.selStart, editor.selEnd)
      : Where.at(svc.notePath, before, body, editor.cursorPosition)
  }

  // Ctrl+S: what is written is on disk already, or is now; said either way.
  function saveNow() {
    var dirty = saveTimer.running
    root.flush()
    // Short: a hint is one line (2026-11-26, on the ThinkPad the longer
    // words were cut off).
    root.showHint(!svc.ready || root.centerView !== "note" ? "saved as you write" : dirty ? "saved" : "already saved")
    root.used("save", dirty ? "dirty" : "clean")
  }

  function copyPath() {
    var p = root.pathHere()
    if (p === "") { root.showHint("no file here to copy"); return }
    editor.copyText(p)
    root.showHint("copied " + p.replace(Quickshell.env("HOME") + "/", "~/"))
    root.used("copy-path", root.here)
  }

  // ------------------------------------------------------------ panes
  //
  // docs/navigation.md. The page is at most three panes side by side: the
  // sidebar ("left"); the middle ("center": the note, or the dashboard,
  // the keys or settings in its place); and the agent's pane ("right": a
  // block's conversation beside the note, a task's beside the dashboard,
  // the day's beside either). The keyboard is in exactly one, `here`, and
  // the focus frame says which. Each pane keeps where its keys were (the
  // note its cursor, a list its row), so coming back lands there; a pane
  // closing gives the keys back to the pane they came from (`openedFrom`).
  // Moving between panes never closes one, and opens one only: Alt+→ in
  // the note with nothing to its right, the block's conversation.
  readonly property string centerView: root.keysOpen ? "keys" : root.settingsOpen ? "settings" : root.dashOpen ? "dash" : "note"
  readonly property string rightView: margin && margin.visible ? (root.talkOpen ? "talk" : "margin") : dayPane && dayPane.visible ? "day" : ""
  readonly property bool leftShown: !!(sidebar && sidebar.visible)
  readonly property var panes: (root.leftShown ? ["left"] : []).concat(["center"], root.besideOn ? ["beside"] : [], root.rightView !== "" ? ["right"] : [])
  readonly property bool cardInChat: root.cardOpen && !root.cardDoc && !!margin && (margin.chatFieldRef.activeFocus || margin.marginKeysRef.activeFocus)
  readonly property string here: sidebar && (sidebar.sidebarKeysRef.activeFocus || sidebar.projectFieldRef.activeFocus || sidebar.filesFilterRef.activeFocus) ? "left"
    : root.besideKeys ? "beside"
    : (margin && (margin.marginKeysRef.activeFocus || margin.chatFieldRef.activeFocus))
      || (dayPane && (dayPane.dayFieldRef.activeFocus || dayPane.paperKeysRef.activeFocus))
      || (taskCard && (taskCard.keysRef.activeFocus || taskCard.fieldRef.activeFocus || taskCard.docKeys)) ? "right"
    : "center"
  // Where the keys were when a pane ("left", "right") or a view of the
  // middle ("dash", "keys", "settings") opened.
  property var openedFrom: ({})

  function noteFrom(what, from) {
    var m = root.openedFrom
    m[what] = from !== undefined ? from : root.here
    root.openedFrom = m
  }

  // The keys into a pane, where they were in it. False when it is closed.
  function focusPane(p) {
    if (p === "left") {
      if (!root.leftShown) return false
      // Back to a filter with words in it: the words, so typing goes on.
      if (root.sidebarSpace === "files" && sidebar.filesPaneRef.query !== "") sidebar.filesFilterRef.forceActiveFocus()
      else if (root.addingProject && root.sidebarSpace === "time") sidebar.projectFieldRef.forceActiveFocus()
      else sidebar.sidebarKeysRef.forceActiveFocus()
      return true
    }
    if (p === "right") {
      var v = root.rightView
      if (v === "") return false
      if (v === "day") root.dayKeysItem().forceActiveFocus()
      else if (v === "talk") {
        if (root.cardOpen && root.dashWhenFor) taskCard.fieldRef.forceActiveFocus()
        else if (root.cardOpen && (root.cardDoc || root.marginFocus !== 1)) taskCard.keysRef.forceActiveFocus()
        else if (root.marginFocus === 0 && root.talkItem) margin.marginKeysRef.forceActiveFocus()
        else { root.marginFocus = 1; margin.chatFieldRef.forceActiveFocus() }
      } else {
        var n = root.currentProposals.length
        if (root.marginFocus < 0 || root.marginFocus > n) root.marginFocus = n
        if (root.marginFocus === n) margin.chatFieldRef.forceActiveFocus()
        else margin.marginKeysRef.forceActiveFocus()
      }
      return true
    }
    if (p === "beside") {
      if (!root.besideOn || !root.besideSheetRef) return false
      root.besideSheetRef.takeKeys()
      return true
    }
    root.focusCenter()
    return true
  }

  // The middle, with whatever box was open in it: find, "when?", a name.
  function focusCenter() {
    var v = root.centerView
    if (v === "keys") keysSheet.keysFieldRef.forceActiveFocus()
    else if (v === "settings") {
      var sv = root.settingsView
      if (sv === "model") modelSheet.setupRef.focusKeys()
      else if (sv === "fallback") fallbackSheet.setupRef.focusKeys()
      else if (sv === "notes") notesSheet.setupRef.focusKeys()
      else if (sv === "notebook") (root.notebookCorrecting ? notebookSheet.notebookFieldRef : notebookSheet.notebookKeysRef).forceActiveFocus()
      else if (sv === "autonomy") autonomySheet.autonomyKeysRef.forceActiveFocus()
      else if (sv === "search") searchSheet.searchKeysRef.forceActiveFocus()
      else if (sv === "checkin") checkinSheet.checkinKeysRef.forceActiveFocus()
      else if (sv === "theme") root.themeEditFocus()
      else settingsSheet.focusActive()
    } else if (v === "dash") (root.dashWhenFor ? dash.dashWhenFieldRef : dash.dashKeysRef).forceActiveFocus()
    else if (root.searchOpen) searchField.forceActiveFocus()
    else if (root.whenFor) whenField.forceActiveFocus()
    else if (root.newProject) nameField.forceActiveFocus()
    else if (root.exportOpen) exportSheet.keysRef.forceActiveFocus()
    else if (root.pdfShown) (pdfPane.finding ? pdfPane.findRef : pdfPane.keysRef).forceActiveFocus()
    else editor.focusNote()
  }

  // A pane or view closing: if the keys were in it (`was`, read before it
  // closed), they go back where they came from — the pane, and in it the
  // place, the student left (the note's cursor is where it was).
  function giveBack(what, was, pane) {
    if (was !== pane) return
    var from = root.openedFrom[what] || "center"
    if (!root.focusPane(from)) root.focusCenter()
  }

  // A pane's own key (the brackets): there, opening it; in it, closing it.
  // The middle has nothing to close, so there it flips the note and the
  // dashboard (a sheet in its place closes instead).
  // Ctrl+1/2/3 (docs/keys-proposal.md, 2026-10-27): a pane's number takes
  // the keys there, opening it if it is closed; in it, the pane switches
  // between its two things. The sidebar: Time and Files. The middle: the
  // note and the dashboard (a keys or settings sheet in its place closes
  // instead). The agent's pane: the day's chat, its home, and this block's
  // chat beside the note or the selected task's beside the dashboard.
  function paneKey(p) {
    if (p === "left") {
      if (root.settingsOpen) { root.leaveSettings(); if (root.sidebarOpen) { root.focusPane("left"); return } }
      if (!root.sidebarOpen) root.toggleSidebar()
      else if (root.here !== "left") root.focusPane("left")
      else root.toggleSidebar()
      return
    }
    if (p === "right") {
      if (root.rightView === "") root.openRight()
      else if (root.here !== "right") root.focusPane("right")
      else root.closeRight()
      return
    }
    if (root.here !== "center") root.focusCenter()
    else if (root.keysOpen) root.toggleKeys()
    else if (root.settingsOpen) root.toggleSettings()
    else root.toggleDash()
  }

  // Ctrl+Alt+3: what the agent's pane shows, the other way (2026-12-05;
  // Ctrl+3 pressed in it did this until then, and now closes it): the
  // day's chat ↔ the paper's room, or the chat of what the middle has
  // selected. Closed, it opens on that chat.
  function roomSwap() {
    if (root.rightView === "day") { if (root.paper.room) root.openRoom("", false); else root.openThisChat() }
    else if (root.rightView === "") root.openThisChat()
    else root.openDay("")
  }

  // Ctrl+Alt+2: the dashboard, wherever the keys are. It only shows: the
  // keys or settings over the middle close, and pressed on the dashboard it
  // stays, so it can be pressed without looking (Ctrl+2 flips). Opening it
  // is a step in the history, through toggleDash.
  function showDash() {
    if (!root.dashOpen) { root.toggleDash(); return }
    if (root.keysOpen) root.toggleKeys()
    if (root.settingsOpen) root.toggleSettings()
    if (root.here !== "center") root.focusCenter()
  }

  // Ctrl+|: the agent's pane, opened on the day's chat (its home), or
  // closed, wherever the keys are. Ctrl+\ is the sidebar's (toggleSidebar).
  function toggleRight() {
    if (root.rightView !== "") root.closeRight()
    else root.openRight()
  }
  function openRight() {
    root.openDay("")
    if (root.rightView === "") root.showHint("the window is too narrow for the agent's pane")
  }

  // In the agent's pane on the day's chat, its number again: the chat of
  // what is selected in the middle, the block under the cursor beside the
  // note, the row beside the dashboard.
  function openThisChat() {
    if (root.centerView === "dash") {
      var row = root.taskRows[root.taskFocus]
      if (row && ["task", "deadline", "proposal", "question", "told"].indexOf(row.kind) >= 0) root.talkFocused()
      else root.showHint("this row has no chat")
    } else if (root.paper.shown) {
      if (!root.paper.paneAskable(pdfPane)) root.showHint(root.paper.unaskableOf(pdfPane))
      else root.openRoom("", true)
    } else if (root.beside && root.beside.kind === "pdf" && root.chatSide === "beside") {
      // The paper beside, its own chat (on its marks), as the paper in the middle.
      var pb = root.besideSheetRef ? root.besideSheetRef.pdfItem : null
      if (!root.paper.paneAskable(pb)) root.showHint(root.paper.unaskableOf(pb))
      else { root.openPaperChat(root.beside.rel); root.paper.listing = true; Qt.callLater(function () { root.dayKeysItem().forceActiveFocus() }) }
    } else if (root.centerView === "note" && !root.pdfShown) root.chatAboutBlock()
    else root.showHint("nothing here has a chat of its own")
  }

  // Alt+←/→: the next open pane that way, as Hyprland moves between
  // windows. At the edge, nothing — a hint says what would open there.
  function movePane(d) {
    // As tabs, from the chat Alt+← goes back into the tab shown.
    if (d < 0 && root.tabsOn && root.here === "right") { if (root.tabsFront === "beside") root.focusPane("beside"); else root.focusCenter(); return }
    // From one sheet's tab to the next, before the chat or the note.
    if (root.here === "beside" && root.beside && root.besides.length > 1) {
      var bi = -1
      for (var k = 0; k < root.besides.length; k++) if (root.besides[k].rel === root.beside.rel) bi = k
      if (bi + d >= 0 && bi + d < root.besides.length) { root.showBeside(root.besides[bi + d].rel, true); return }
    }
    var i = root.panes.indexOf(root.here) + d
    if (i >= 0 && i < root.panes.length) { root.focusPane(root.panes[i]); return }
    // The one opening: at the right edge, in the note, Alt+→ steps into the
    // one chat with the block attached (it stepped into the block's own
    // conversation until 2026-12-01; the student missed it, 2026-10-25).
    // Nothing is sent: it is asked in your own words.
    if (d > 0 && root.here === "center" && root.centerView === "note"
        && root.currentHash !== "" && root.marginWidth > 0 && !root.pdfShown) { root.chatAboutBlock(); return }
    // Beside a paper, Alt+→ opens its room, as a block's chat beside a note.
    if (d > 0 && root.here === "center" && root.paper.shown && root.paper.paneAskable(pdfPane) && root.marginWidth > 0) { root.openRoom("", true); return }
    root.showHint(d < 0 ? "nothing to the left · " + root.keyName("pane1") + " opens the sidebar"
                        : "nothing to the right · " + root.keyName("pane3") + " opens the agent's pane")
  }

  // ------------------------------------------------------------ the pointer
  //
  // The pointer follows the keys, as Hyprland's does between windows
  // (2026-10-23): when the keys change pane it lands in the pane, on what
  // is selected there (the note: beside its cursor); with "every", also on
  // each row the keys move to. So where the pointer is, is where the keys
  // are, and a click never lands somewhere unexpected. Never while the
  // student's own hand is on the mouse (moved in the last moment), never
  // while typing in the note, and only while the page's window is the
  // active one. `pointer` in settings.json: "panes" (the default), "every",
  // "off".
  // Off by default on Windows (2026-11-25, the mouse pass): Windows shows
  // the pointer while the keys move, where Hyprland hides it on a key
  // (cursor:hide_on_key_press), so a warp there was seen as the pointer
  // jumping by itself. Settings → The pointer still turns it on.
  readonly property string pointerMode: ["panes", "every", "off"].indexOf(root.settingsData.pointer) >= 0 ? root.settingsData.pointer
    : (root.onWindows || root.onMac) ? "off" : "panes"
  property var marks: ({})          // pane -> the item selected in it, as rows say (`selected`)
  property real handMovedAt: 0      // the student's own pointer, last moved
  property real warpedAt: 0

  // Hints follow the hand (2026-10-30, docs/hints.md): a hover's hint shows
  // only while the hand is on the mouse. Any key but a modifier alone puts
  // them away until the hand moves the pointer again, as Hyprland hides the
  // pointer itself (cursor:hide_on_key_press). So typing never brings one
  // up: not a box the note's new lines slide under a still pointer, nor
  // the row a warp lands on. A modifier alone keeps them, for Ctrl-click.
  // The marks the mouse paints follow it too (2026-10-30): a row's faint
  // fill, a word's accent, a box's edge. While the keys move, only the
  // keys' own fill shows.
  property bool handOn: false
  property point handAt: Qt.point(-1, -1)
  function keysTook(event) {
    var k = event.key
    if (k === Qt.Key_Control && !event.isAutoRepeat) { if (!root.ctrlShown) ctrlWait.restart(); return }
    root.ctrlLetGo()
    if (k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt || k === Qt.Key_Meta
        || k === Qt.Key_AltGr || k === Qt.Key_Super_L || k === Qt.Key_Super_R) return
    root.handOn = false
    root.tipWarm = false
    // A key puts the mouse's menu away, as it does the hints: the keys
    // went on typing while it stayed open (2026-11-25, on the ThinkPad).
    if (editMenu.opened) editMenu.close()
  }

  // For a pane whose own keys come before the page's (the note's lists,
  // the chats, a PDF's back): the hand's marks and Ctrl's keys go as the
  // key comes, not only when it reaches anywhereKey (2026-11-25). The
  // mouse's menu, open, still hears its keys first there.
  function keysSeen(event) { if (!editMenu.opened) root.keysTook(event) }

  // Hold Ctrl (2026-10-30, docs/hints.md F; the canvas's direction 5): Ctrl
  // held alone for a moment puts its keys on the things they act on
  // (KeyBadge.qml), and the rest in a strip at the foot of the middle. Any
  // other key, letting go, or the hand on the mouse puts them away; a quick
  // Ctrl+S never shows them. The keyboard's own hint, as hover is the
  // mouse's.
  property bool ctrlShown: false
  property var caretAt: null        // where the note's cursor was when they showed
  function ctrlLetGo() { ctrlWait.stop(); root.ctrlShown = false }
  function ctrlShow() {
    if (root.inSetup) return
    root.caretAt = null
    // Only where Ctrl+Enter would chat (2026-12-09): not in a private note
    // or block, nor with no model chosen.
    if (root.centerView === "note" && editor.focusedRow >= 0 && root.blockChatOpen()) {
      var r = editor.cursorRect
      root.caretAt = editor.mapToItem(content, editor.width, r.y + r.height / 2)
    }
    root.ctrlShown = true
  }
  // An action's key after Ctrl ("" when none of its keys holds Ctrl).
  function ctrlKey(id) {
    root.keysVersion
    var ks = Sc.keysOf(id)
    for (var i = 0; i < ks.length; i++) if (ks[i].indexOf("Ctrl+") === 0) {
      // The rest after Ctrl (Cmd on a Mac), in the system's words: with
      // modifiers of its own, shown as they are (Ctrl+Cmd+F leaves Ctrl+F);
      // a key alone, as it shows after the modifier (L, +).
      var rest = ks[i].substring(5)
      if (rest.split("+").length > 1 && rest.indexOf("Plus") < 0) return Sc.show(rest)
      var shown = Sc.show(ks[i])
      return shown.substring(shown.indexOf("+") + 1)
    }
    return ""
  }
  // What Ctrl does here that no badge shows, most used first.
  readonly property var ctrlStripItems: {
    if (!root.ctrlShown) return []
    var v = root.centerView
    // Ctrl+L on a line that is not a box yet makes it one (2026-12-09): said
    // here, since its badge stands on a box and there is none to stand on.
    var cr = v === "note" ? editor.rows[root.lineIndexAt(editor.cursorPosition)] : null
    var boxes = !!cr && /^(plain|blank|bullet|ordered|quote)$/.test(cr.kind) ? [["checkbox", "checkbox"]] : []
    var rest = v === "note" ? [["pane2", "dashboard"], ["bold", "bold"], ["italic", "italic"], ["link", "link"]].concat(boxes, [["deadline", "a date"], ["privateBlock", "private"], ["find", "find"], ["undo", "undo"]])
      : v === "dash" ? [["pane2", "note"], ["dashPlan", "plan now"], ["dashUndo", "undo"]]
      : []
    return rest.concat([["switcher", "find anything"], ["linkBack", "back"], ["keys", "every key"]])
      .map(function (a) { return { key: root.ctrlKey(a[0]), words: a[1] } })
      .filter(function (a) { return a.key !== "" })
  }

  // Warm hints (Tip.qml): once one has opened, the next opens at once,
  // until 300 ms have passed with none open (Radix's skip window).
  property bool tipWarm: false
  property int tipsOpen: 0

  // The key after the click (2026-10-30, docs/hints.md C): when the mouse
  // does what a key also does, the status line names the key, once a day
  // for each action, and never again once that key has been used three
  // times. Only keys that work from where the student is (the page's own
  // and the note's), never a list's Enter. In the state folder,
  // taught.json: action → { keys: times it came by key, said: the day it
  // was last named }.
  property var taught: ({})
  property double hintAt: 0
  function mouseDid(id) { Qt.callLater(root.nameKey, id) }   // after the click's own hint
  function nameKey(id) {
    var a = Sc.byId[id]
    if (!a || (a.places.indexOf("any") < 0 && a.places.indexOf("note") < 0)) return
    var k = Sc.label(id)
    if (k === "—") return
    var counted = root.countKeys()
    var t = root.taught[id] || {}
    var day = Qt.formatDate(new Date(), "yyyy-MM-dd")
    if ((t.keys || 0) >= 3 || t.said === day) { if (counted) root.writeTaught(); return }
    var say = "next time: " + k
    root.showHint(root.hint !== "" && Date.now() - root.hintAt < 200 ? root.hint + " · " + say : say)
    t.said = day
    root.taught[id] = t
    root.used("taught", id)
    root.writeTaught()
  }
  // What came by key since last asked, into `taught`; true when anything did.
  function countKeys() {
    var u = Sc.takeUses(), any = false
    for (var id in u) {
      var t = root.taught[id] || {}
      t.keys = (t.keys || 0) + u[id]
      root.taught[id] = t
      any = true
    }
    if (any) root.taughtTick++
    return any
  }

  // Key lines that graduate (2026-11-30, docs/hints.md G; the student: "so
  // much text in there that I don't read anything"). A line under a box
  // names each key until it has been used three times, the count C uses,
  // then drops it: someone new reads what the box can do, someone who
  // knows it reads nothing but the way to every key (`keys`, always
  // there). Words that are not a key (how many replies) always stay.
  property int taughtTick: 0            // `taught` changed inside: a line reads it again
  // A use that is no action's key (an @ picked, a chip let go): counted
  // as a key is.
  function learnt(id) {
    var t = root.taught[id] || {}
    t.keys = (t.keys || 0) + 1
    root.taught[id] = t
    root.taughtTick++
    root.writeTaught()
  }
  function knows(id) {
    root.taughtTick
    var t = root.taught[id]
    return !!t && (t.keys || 0) >= 3
  }
  // [[words, id], …] → the words still worth saying, joined: an id of ""
  // is not a key (always said), "keys" is the door (always said).
  function footKeys(items) {
    return items.filter(function (it) { return it && it[0] !== "" && (!it[1] || it[1] === "keys" || !root.knows(it[1])) })
      .map(function (it) { return it[0] }).join(" · ")
  }
  function foldKeys() { if (root.countKeys()) root.writeTaught() }
  // What came by key, folded in while the page shows, so a line drops a
  // key soon after it is learnt (not only after a click, as C needs).
  Timer { interval: 15000; running: root.showing; repeat: true; onTriggered: root.foldKeys() }
  function writeTaught() { taughtFile.setText(JSON.stringify(root.taught) + "\n") }
  function tipOpened() { root.tipsOpen++; root.tipWarm = true; tipCool.stop() }
  function tipClosed() {
    root.tipsOpen = Math.max(0, root.tipsOpen - 1)
    if (root.tipsOpen === 0) tipCool.restart()
  }

  // A row the keys come to says so (`on`), and again when they leave it;
  // the pointer goes to it while its pane has the keys.
  // An item of a pane's conversation brought into view, as little as it
  // takes (2026-11-28: ↑↓ walked to cards and folded lines out of sight).
  function revealIn(flick, item) {
    if (!flick || !item || !item.visible) return
    var y = item.mapToItem(flick.contentItem, 0, 0).y, h = item.height, pad = root.sp(12)
    var top = Math.max(0, flick.contentHeight - flick.height)
    if (y - pad < flick.contentY) flick.contentY = Math.max(0, y - pad)
    else if (y + h + pad > flick.contentY + flick.height) flick.contentY = Math.min(top, Math.min(y - pad, y + h + pad - flick.height))
  }
  // PgUp / PgDn from a pane's box: a screen of its conversation.
  function pageFlick(flick, event) {
    var d = Sc.hit(event, "chatPageUp") ? -1 : Sc.hit(event, "chatPageDown") ? 1 : 0
    if (!flick || d === 0) return false
    flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), flick.contentY + d * flick.height * 0.85))
    return true
  }

  function selected(item, pane, on) {
    if (on) root.marks[pane] = item
    else if (root.marks[pane] === item) delete root.marks[pane]
    else return
    if (root.pointerMode === "every" && pane === root.here) warpTimer.restart()
  }

  onHereChanged: {
    root.dayTaskAt = -1                // the band's row is the note's keys
    if (root.here === "beside") root.readingSide = "beside"
    else if (root.here === "center") root.readingSide = "middle"
    if (root.paneAlone) root.paneTucked = root.here !== "right"
    if (root.pointerMode !== "off") warpTimer.restart()
  }
  onCenterViewChanged: if (root.pointerMode !== "off") warpTimer.restart()
  onRightViewChanged: if (root.pointerMode !== "off" && root.here === "right") warpTimer.restart()

  // Keep warp targets inside the page's own window so Hyprland follow_mouse
  // never steals focus to an adjacent window when an item sits off-screen.
  function clampTarget(t) {
    if (!t || content.width <= 0 || content.height <= 0) return t
    var pad = Math.min(8, Math.floor(Math.min(content.width, content.height) / 4))
    return {
      x: Math.max(pad, Math.min(content.width - pad, t.x)),
      y: Math.max(pad, Math.min(content.height - pad, t.y)),
      w: t.w,
      h: t.h
    }
  }

  // What the pointer goes to in the pane with the keys: the row selected,
  // the note's cursor, the box typed in; at worst the pane itself.
  function pointerTarget() {
    var pane = root.here
    if (pane === "center" && root.centerView === "note" && !root.searchOpen && !root.whenFor && !root.newProject) {
      var r = editor.cursorRect
      var at = editor.mapToItem(content, r.x + root.sp(14), r.y + r.height / 2)
      return root.clampTarget({ x: at.x, y: at.y, w: root.sp(28), h: r.height })
    }
    var it = root.marks[pane]
    var ok = false
    try { ok = !!it && it.visible && it.width > 0 && root.paneOf(it) === pane } catch (e) { ok = false }
    // No row: the box being typed in, else the pane itself (its middle,
    // as Hyprland's warp goes to a window's).
    if (!ok) it = root.boxes().filter(function (b) { return b.activeFocus })[0] || root.paneItem(pane)
    if (!it) return null
    var c = it.mapToItem(content, Math.min(it.width / 2, root.sp(160)), it.height / 2)
    return root.clampTarget({ x: c.x, y: c.y, w: Math.min(it.width, root.sp(320)), h: it.height })
  }

  function boxes() {
    var list = [searchField, replaceField, whenField, nameField]
    if (sidebar) list.push(sidebar.projectFieldRef)
    if (margin) list.push(margin.chatFieldRef)
    if (dayPane) list.push(dayPane.dayFieldRef)
    if (keysSheet) list.push(keysSheet.keysFieldRef)
    if (settingsSheet) list.push(settingsSheet.settingsFieldRef)
    if (notebookSheet) list.push(notebookSheet.notebookFieldRef)
    if (dash) list.push(dash.dashWhenFieldRef)
    return list
  }

  // Which pane an item is drawn in.
  function paneOf(item) {
    for (var p = item; p; p = p.parent) {
      if (p === sidebar) return "left"
      if (p === margin || p === dayPane) return "right"
      if (p === content) return "center"
    }
    return ""
  }

  function paneItem(pane) {
    if (pane === "left") return root.leftShown ? sidebar : null
    if (pane === "right") return root.rightView === "day" ? dayPane : root.rightView !== "" ? margin : null
    var v = root.centerView
    if (v === "dash") return dash
    if (v === "keys") return keysSheet
    if (v === "settings") return root.settingsView === "model" ? modelSheet : root.settingsView === "fallback" ? fallbackSheet : root.settingsView === "notes" ? notesSheet : root.settingsView === "notebook" ? notebookSheet : root.settingsView === "autonomy" ? autonomySheet
      : root.settingsView === "search" ? searchSheet : root.settingsView === "checkin" ? checkinSheet
      : root.settingsView === "theme" ? themeSheet : settingsSheet
    return sheet
  }

  // Whether a point of the overlay is within the span of its cards — the
  // sidebar, the middle, the agent's pane — and not the screen around them.
  function amongCards(x, y) {
    var lo = Infinity, hi = -Infinity
    var cards = [root.paneItem("left"), root.paneItem("center"), root.paneItem("right")]
    for (var i = 0; i < cards.length; i++) {
      var c = cards[i]
      if (!c || !c.visible) continue
      lo = Math.min(lo, c.x)
      hi = Math.max(hi, c.x + c.width)
    }
    return x >= lo && x <= hi && y >= root.sheetMargin && y <= content.height - root.sheetMargin
  }

  function warpNow() {
    if (!root.showing || root.pointerMode === "off") return
    if (Date.now() - root.handMovedAt < 700) return
    // The window not the active one: the compositor would not move the
    // pointer, so its motion must not be taken for a warp's either — the
    // hand's real motion was ignored for a moment after a warp that never
    // happened (2026-11-25, the mouse pass).
    if (!root.overlayOpen && !content.Window.active) return
    var t = root.pointerTarget()
    if (!t) return
    // Already there: nothing to move.
    if (handHover.hovered) {
      var h = handHover.point.position
      if (Math.abs(h.x - t.x) <= t.w / 2 && Math.abs(h.y - t.y) <= t.h / 2) return
    }
    var x = Math.round(t.x), y = Math.round(t.y)
    var lua = root.overlayOpen
      ? 'local m = hl.get_monitor("' + String(panel.screen ? panel.screen.name : "").replace(/[^A-Za-z0-9_.-]/g, "") + '"); '
        + 'if m then hl.dispatch(hl.dsp.cursor.move({ x = m.position.x + ' + x + ', y = m.position.y + ' + y + ' })) end'
      : 'local w = hl.get_window("title:^' + root.windowTitle + '$"); '
        + 'if w and w.active then hl.dispatch(hl.dsp.cursor.move({ x = w.at.x + ' + x + ', y = w.at.y + ' + y + ' })) end'
    root.warpedAt = Date.now()
    warpProc.running = false
    warpProc.command = ["hyprctl", "eval", lua]
    warpProc.running = true
  }
  Process { id: warpProc }

  readonly property var pointerModes: ["panes", "every", "off"]
  function cyclePointer() {
    var order = root.pointerModes
    root.setPointer(order[(order.indexOf(root.pointerMode) + 1) % order.length])
  }
  // ← and → on the pointer's row: the one beside, stopping at the ends.
  function stepPointer(d) {
    var order = root.pointerModes
    var i = Math.max(0, Math.min(order.length - 1, order.indexOf(root.pointerMode) + d))
    if (order[i] !== root.pointerMode) root.setPointer(order[i])
  }

  function setPointer(mode) {
    var cur = root.readSettings()
    cur.pointer = mode
    root.saveSettings(cur)
    root.used("pointer", cur.pointer)
  }

  // The theme, off Omarchy (Settings → Theme, 2026-11-29; themes/README.md).
  // On a Mac, Windows or another Linux desktop the host's palette
  // (shim/qs/Commons/Color.qml) draws the theme it is told: the one kept
  // (`theme` in settings.json; config.json's, by hand; else Longhand's
  // own), or, while Settings' list is walked, the one the list is on, so
  // each is seen on the page itself before it is kept. Enter or a click
  // keeps it; Esc, or leaving the list any other way, goes back to the one
  // kept. Omarchy's shell has no `useTheme`: there the page is Omarchy's
  // theme, and Settings only says so.
  //
  // On Omarchy (2026-12-05) the same list, worked out by page_themes.py
  // instead of the host: Omarchy's theme followed (the default), Longhand's
  // own, each of Omarchy's themes, and the person's. One picked there is
  // the page's alone (pal.file); the shell, the bar and the desktop stay
  // Omarchy's. Each is shown as the list reaches it, as off Omarchy.
  readonly property bool themesHere: typeof Commons.Color.useTheme === "function"
  readonly property bool themesOmarchy: !root.themesHere
  property var omarchyThemes: []       // page_themes.py's list
  property string omarchyNow: ""       // the name of Omarchy's theme now, where the list knows it
  property var omarchyNowKeys: ({})    // its colours, for the follow row's marks
  property string themesOwnDir: ""     // where a person's own themes go
  readonly property var themeList: root.themesHere ? Commons.Color.themes
    : [{ id: "omarchy", name: "Follow Omarchy", follow: true, own: false,
         light: !root.omarchyDark, dark: root.omarchyDark, files: {}, keys: {} }].concat(root.omarchyThemes)
  readonly property string themeDefault: root.themesHere ? "longhand" : "omarchy"
  // Whether Omarchy's theme now is a dark one: Longhand's own theme, and
  // any with both, are drawn in the same mode as it. Dark below 0.1791,
  // where black and white read alike (page_themes.CROSSOVER), not 0.5.
  readonly property bool omarchyDark: root.themesOmarchy && pal.luminance(Commons.Color.menu.background) < 0.1791
  readonly property bool systemDark: root.themesHere ? !!Commons.Color.dark : root.omarchyDark
  // The colors.toml the page is drawn from on Omarchy for theme `id`: ""
  // to follow Omarchy (and for one not in the list).
  function themeFileOf(id) {
    var i = root.themeAt(id)
    if (i < 0) return ""
    var t = root.themeList[i]
    if (t.follow || !t.files) return ""
    var dark = t.light && t.dark ? root.omarchyDark : !!t.dark
    return String(t.files[dark ? "dark" : "light"] || t.files.light || t.files.dark || "")
  }
  // A theme's colours in the mode asked (the system's, else), for the list's
  // marks and the note beside it: the host's, or page_themes.py's.
  function themeSample(id, dark) {
    if (root.themesHere) return dark === undefined ? Commons.Color.sample(id) : Commons.Color.sample(id, dark)
    var i = root.themeAt(id)
    if (i < 0) return ({})
    var t = root.themeList[i]
    if (t.follow) return root.omarchyNowKeys
    var d = dark === undefined ? (t.light && t.dark ? root.omarchyDark : !!t.dark) : !!dark
    return (t.keys && (t.keys[d ? "dark" : "light"] || t.keys.light || t.keys.dark)) || ({})
  }
  readonly property string pageThemesPy: Links.fromFileUrl(Qt.resolvedUrl("page_themes.py").toString())
  function loadOmarchyThemes() {
    if (!root.themesOmarchy || omarchyThemesProc.running) return
    omarchyThemesProc.running = true
  }
  Process {
    id: omarchyThemesProc
    command: ["python3", root.pageThemesPy, "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var got = JSON.parse(text)
          root.omarchyThemes = got.themes || []
          root.omarchyNow = String(got.now || "")
          root.omarchyNowKeys = got.nowKeys || ({})
          root.themesOwnDir = String(got.own || "")
        } catch (e) {}
        if (root.themeMade) root.madeTheme()
      }
    }
  }
  // Omarchy's colors.toml, where one is on this machine: it wins (Settings says so).
  readonly property string themeFile: root.themesHere ? String(Commons.Color.themeFile || "") : ""
  function themeAt(id) {
    for (var i = 0; i < root.themeList.length; i++) if (root.themeList[i].id === id) return i
    return -1
  }
  readonly property string themeKept: {
    var t = root.settingsData.theme || (svc.config && svc.config.theme) || ""
    return root.themeAt(t) >= 0 ? t : root.themeDefault
  }
  property string themeTrying: ""      // the theme the list is on, shown and not kept
  readonly property string themeShown: root.themeTrying !== "" ? root.themeTrying : root.themeKept
  onThemeShownChanged: if (root.themesHere) Commons.Color.useTheme(root.themeShown)
  property int themeFocus: 0
  // The note beside the list (ThemeSheet.qml, 2026-12-01) is drawn in the
  // mode the page is in; Tab shows it in the theme's other one, for a theme
  // that has both, so its light is seen without changing the system's.
  property bool themeFlip: false
  readonly property var themeAtFocus: root.themeFocus >= 0 && root.themeFocus < root.themeList.length ? root.themeList[root.themeFocus] : null
  readonly property bool themeBoth: !!(root.themeAtFocus && root.themeAtFocus.light && root.themeAtFocus.dark)
  // Dark as the page draws it: as the system is, or the one mode a theme has.
  readonly property bool themeShownDark: !root.themeAtFocus || root.themeBoth ? root.systemDark : !!root.themeAtFocus.dark
  readonly property bool themeSampleDark: root.themeFlip && root.themeBoth ? !root.themeShownDark : root.themeShownDark
  readonly property bool themeSampleFlipped: root.themeSampleDark !== root.themeShownDark
  // The page's own roles (ThemeColors.qml), for the sample in the page's mode.
  property alias themePal: pal
  function themeNameOf(id) {
    var i = root.themeAt(id)
    if (i < 0) return root.themesHere ? "Longhand" : "Omarchy's"
    var t = root.themeList[i]
    return t.follow ? (root.omarchyNow !== "" ? "Omarchy's · " + root.omarchyNow : "Omarchy's") : t.name
  }
  // What a theme does with the system's light and dark, in the system's word for it.
  function sayModes(t) {
    if (!t) return ""
    var sys = root.onMac ? "macOS" : root.onWindows ? "Windows" : "your desktop"
    if (t.id === "system") return sys + "'s own colours and accent, light or dark as it is"
    if (t.follow) return "Omarchy's theme, whichever is set: change it there and the page changes with it"
    if (root.themesOmarchy) {
      var mode = t.light && t.dark ? "light or dark as Omarchy's theme is" : t.dark ? "dark" : "light"
      return (t.source === "omarchy" ? "an Omarchy theme, " : "") + mode + ", for Longhand alone" + (t.own ? " · yours" : "")
    }
    var how = t.light && t.dark ? "light and dark, as " + sys + " is" : t.dark ? "dark only" : "light only"
    return t.own ? how + " · yours" : how
  }
  function openTheme() {
    if (root.themesHere) Commons.Color.reloadThemes()
    else root.loadOmarchyThemes()
    root.settingsView = "theme"
    root.themeTrying = ""
    root.themeFlip = false
    root.themeFocus = Math.max(0, root.themeAt(root.themeKept))
    root.used("theme")
    Qt.callLater(function () { if (root.themeSheet) root.themeSheet.themeKeysRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
  }
  function tryTheme(i) {
    if (i < 0 || i >= root.themeList.length) return
    root.themeFocus = i
    var id = root.themeList[i].id
    root.themeTrying = id === root.themeKept ? "" : id
  }
  function keepTheme(i) {
    if (i !== undefined) root.tryTheme(i)
    var id = root.themeShown
    if (id !== root.themeKept || root.readSettings().theme !== id) {
      var cur = root.readSettings()
      cur.theme = id
      root.saveSettings(cur)
      root.used("theme", id)
    }
    root.themeTrying = ""
    root.closeTheme()
  }
  function closeTheme() {
    root.themeTrying = ""
    root.closeNotebook()               // to Settings' list
  }
  // Your own theme (2026-12-05; page_themes.py make): Ctrl+E on a theme in
  // the list copies its colours, in each mode it has, into a new folder in
  // your themes folder, keeps the copy and opens its colours to edit here
  // (2026-12-09, below; until then its file, in your editor). On one of
  // your own already, Ctrl+E opens its colours.
  property var themeMade: null         // {id, files}: made, waiting for the list to have it
  function themeEditFile(files) {
    if (!files) return ""
    return String(files[root.systemDark ? "dark" : "light"] || files.light || files.dark || "")
  }
  function makeTheme() {
    var t = root.themeAtFocus
    if (!t || makeThemeProc.running) return
    if (root.themeMine(t)) { root.editTheme(t.id); return }
    var modes = {}
    if (t.light) modes.light = root.themeSample(t.id, false)
    if (t.dark) modes.dark = root.themeSample(t.id, true)
    var base = t.follow ? (root.omarchyNow || "Omarchy") : t.name
    var baseId = t.follow ? base.toLowerCase() : t.id
    makeThemeProc.command = ["python3", root.pageThemesPy, "make", baseId, base, JSON.stringify(modes)]
    makeThemeProc.running = true
  }
  Process {
    id: makeThemeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var got = null
        try { got = JSON.parse(text) } catch (e) {}
        if (!got || got.error || !got.id) {
          root.showHint("no theme made" + (got && got.error ? ": " + got.error : ""))
          return
        }
        root.themeMade = got
        if (root.themesHere) { Commons.Color.reloadThemes(); root.madeTheme() }
        else root.loadOmarchyThemes()
      }
    }
  }
  function madeTheme() {
    var got = root.themeMade
    var i = root.themeAt(got.id)
    if (i < 0) return                  // not listed yet
    root.themeMade = null
    root.themeTrying = ""
    root.themeFocus = i
    var cur = root.readSettings()
    cur.theme = got.id
    root.saveSettings(cur)
    root.used("theme-make", got.id)
    root.showHint("made " + got.name + ": its colours are yours to change")
    root.editTheme(got.id)
  }

  // Your own theme named anew (F2) or deleted (Del, asked first), by
  // page_themes.py rename / delete (2026-12-09, the review). Deleted, its
  // folder goes to themes-deleted beside your themes, never removed; one
  // in use leaves the page on the first of the list.
  property bool themeRenaming: false
  property bool themeDeleting: false
  function renameTheme() {
    var t = root.themeAtFocus
    if (!root.themeMine(t)) { root.showHint("only a theme of your own is renamed here"); return }
    root.themeTrying = ""
    root.themeRenaming = true
  }
  function themeRenameDone(name) {
    var t = root.themeAtFocus
    root.themeRenaming = false
    if (root.themeSheet) root.themeSheet.themeKeysRef.forceActiveFocus()
    name = String(name || "").trim()
    if (!t || name === "" || name === t.name || themeFileProc.running) return
    themeFileProc.said = "renamed to " + name
    themeFileProc.command = ["python3", root.pageThemesPy, "rename", t.id, name]
    themeFileProc.running = true
  }
  function deleteTheme() {
    var t = root.themeAtFocus
    if (!root.themeMine(t)) { root.showHint("only a theme of your own is deleted here"); return }
    root.themeDeleting = true
  }
  function themeDeleteKey(seq) {
    var t = root.themeAtFocus
    root.themeDeleting = false
    if (seq !== "Enter" || !t || themeFileProc.running) return
    if (t.id === root.themeKept || t.id === root.themeTrying) {
      root.themeTrying = ""
      var cur = root.readSettings()
      cur.theme = root.themeDefault
      root.saveSettings(cur)
    }
    themeFileProc.said = t.name + " deleted: its folder is in themes-deleted, beside your themes"
    themeFileProc.command = ["python3", root.pageThemesPy, "delete", t.id]
    themeFileProc.running = true
  }
  Process {
    id: themeFileProc
    property string said: ""
    stdout: StdioCollector {
      onStreamFinished: {
        var got = null
        try { got = JSON.parse(text) } catch (e) {}
        root.showHint(!got || got.error ? "not done" + (got && got.error ? ": " + got.error : "") : themeFileProc.said)
        if (root.themesHere) Commons.Color.reloadThemes()
        else root.loadOmarchyThemes()
        root.themeFocus = Math.max(0, Math.min(root.themeFocus, root.themeList.length - 1))
      }
    }
  }

  // Your own theme's colours, edited here (2026-12-09; themes/README.md,
  // Your own): Ctrl+E or "edit its colours" on one of your own, or one just
  // made, turns the list into the theme's colours, each named for what the
  // page does with it. ↑↓ pick one; Enter, → or a click opens it: its hue,
  // saturation and lightness as three sliders and its hex, ↑↓ between
  // them, ←→ moving the one picked (Shift: by ten), # typing the hex. Each
  // change is drawn at once in the note beside, and written to the theme's
  // file a moment later (page_themes.py set), where the page itself picks
  // it up: on Omarchy by the file's watch, off it by the shell's palette
  // asked again. Tab edits the theme's other mode; Del gives a colour back
  // to the page (its key taken out of the file); Ctrl+Z takes back the last
  // colour changed; Esc steps out, a colour, then the editor.
  property bool themeEditing: false
  property string themeEditId: ""
  property string themeEditName: ""
  property bool themeEditDark: false
  property bool themeEditBoth: false
  property var themeEditAll: ({})        // {light: {...}, dark: {...}}: its colours as edited, each mode it has
  readonly property var themeEditKeys: root.themeEditAll[root.themeEditDark ? "dark" : "light"] || ({})
  readonly property var themeEditRoles: Theme.roles
  property int themeEditRow: 0
  property bool themeEditOpen: false      // the picked colour's sliders shown
  property int themeEditPart: 0          // 0 hue, 1 saturation, 2 lightness, 3 its hex
  property var themeEditHsl: [0, 0, 0]
  property var themeEditUndo: []         // [{id, dark, key, was}], the last on top
  property bool themeEditFresh: true     // the next change starts a new step of undo
  property var themeEditPending: ({})    // {"<id>|<mode>": {key: hex or null}}: not yet written
  // Colours still to be written: the host waits for them as it quits (windows/Main.qml, leaving).
  readonly property bool themeEditSaving: themeEditProc.running || themeEditSaveTimer.running || Object.keys(root.themeEditPending).length > 0
  property int themeRev: 0               // a theme's file written: the list's marks are read again
  property alias themeEditPal: editPal
  ThemeColors {
    id: editPal
    given: true
    keys: root.themeEditing ? root.themeEditKeys : ({})
  }
  // One of your own Longhand themes, which the editor may write: not an
  // Omarchy one of yours (Omarchy's own, kept where Omarchy keeps them).
  function themeMine(t) { return !!(t && t.own && t.source !== "omarchy") }
  function editTheme(id) {
    var i = root.themeAt(id)
    if (i < 0) return
    var t = root.themeList[i]
    if (!root.themeMine(t)) return
    root.themeFocus = i
    root.themeTrying = id === root.themeKept ? "" : id
    root.themeFlip = false
    var all = {}
    if (t.light) all.light = Object.assign({}, root.themeSample(id, false))
    if (t.dark) all.dark = Object.assign({}, root.themeSample(id, true))
    root.themeEditId = id
    root.themeEditName = t.name
    root.themeEditAll = all
    root.themeEditBoth = !!(t.light && t.dark)
    root.themeEditDark = root.themeEditBoth ? root.themeShownDark : !!t.dark
    root.themeEditRow = 0
    root.themeEditOpen = false
    root.themeEditPart = 0
    root.themeEditUndo = []
    root.themeEditFresh = true
    root.themeEditing = true
    root.used("theme-edit", id)
    Qt.callLater(root.themeEditFocus)
  }
  function closeThemeEdit() {
    if (!root.themeEditing) return
    root.themeEditOpen = false
    root.themeEditing = false
    themeEditSaveTimer.stop()
    root.themeEditFlush()
    if (themeSheet) Qt.callLater(function () { if (root.themeSheet) root.themeSheet.themeKeysRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
  }
  function themeEditFocus() {
    if (!themeSheet) return
    if (root.themeEditing && root.themeEditOpen && root.themeEditPart === 3) themeSheet.themeFieldRef.forceActiveFocus()
    else themeSheet.themeKeysRef.forceActiveFocus()
  }
  // A colour as "#rrggbb", whatever Qt says it as.
  function themeHex(c) {
    var s = String(c)
    return s.length === 9 ? "#" + s.slice(3) : s.toLowerCase()
  }
  // The colour a key stands for in the theme edited: the file's, or, where
  // the file has none, the one the page works out in its place.
  function themeEditShown(key) {
    var v = root.themeEditKeys[key]
    if (v) return String(v).toLowerCase()
    var p = editPal
    var by = { background: p.background, foreground: p.foreground, accent: p.accent, dark_background: p.sunk,
               dark_foreground: p.faint, muted: p.faint, light_foreground: p.dim, selection: p.selection,
               red: p.red, yellow: p.yellow, orange: p.orange, green: p.green, blue: p.blue, magenta: p.magenta,
               cyan: p.headings[0] }
    return root.themeHex(by[key] !== undefined ? by[key] : p.accent)
  }
  // What the page makes of the colour, under it: how it reads where the
  // page puts it, and what the page does instead when it does not.
  function themeEditSays(key) {
    var p = editPal
    var c = Qt.color(root.themeEditShown(key))
    var same = function (a, b) { return root.themeHex(a) === root.themeHex(b) }
    var r = function (x) { return (Math.floor(x * 10) / 10).toFixed(1) + ":1" }
    var out = ""
    if (key === "background") out = "the ink reads " + r(p.contrast(p.foreground, c)) + " on it"
    else if (key === "foreground") {
      var on = p.contrast(c, p.background)
      out = r(on) + " on the paper" + (on < 4.5 ? ": too faint to read well" : on < 7 ? "" : ", easy to read")
    } else if (key === "dark_background")
      out = same(p.sunk, c) ? "the ink reads " + r(p.contrast(p.foreground, c)) + " on it"
        : "not a shade darker than the paper: the page darkens the paper instead"
    else if (key === "dark_foreground" || key === "muted") {
      var mc = p.minContrast(c)
      out = same(p.faint, c) ? r(mc) + ": the faint words"
        : mc < p.faintTarget ? r(mc) + ": under " + p.faintTarget.toFixed(1) + ":1, so the page fades the ink instead"
        : r(mc) + ": the other grey is used first"
    } else if (key === "light_foreground")
      out = same(p.dim, c) ? r(p.minContrast(c)) + ": the quiet words"
        : r(p.minContrast(c)) + ": not a step between faint and the ink, so the page uses a grey of its own"
    else if (key === "selection") out = "selected words read " + r(p.contrast(p.foreground, c))
    else if (key === "yellow") out = "words over a match read " + r(p.contrast(p.foreground, p.mix(p.background, c, 0.3)))
    else if (key === "orange") out = "words over it read " + r(p.contrast(p.foreground, p.mix(p.background, c, 0.55)))
    else if (key === "cyan") out = "used for the first heading only when the accent is a grey"
    else {
      var m = p.minContrast(c)
      out = r(m) + " on the paper" + (m < 4.5 ? ": as words, the page takes it to 4.5:1" : "")
    }
    return (root.themeEditKeys[key] ? "" : "the page's own, not in the file · ") + out
  }
  function themeEditPick(i) {
    if (i < 0 || i >= root.themeEditRoles.length) return
    if (i !== root.themeEditRow) root.themeEditFresh = true
    root.themeEditRow = i
  }
  function themeEditOpenRow(i, part) {
    root.themeEditPick(i)
    root.themeEditHsl = Theme.hsl(root.themeEditShown(root.themeEditRoles[root.themeEditRow].key))
    root.themeEditPart = part === undefined ? 0 : part
    root.themeEditOpen = true
    root.themeEditFresh = true
    if (themeSheet) themeSheet.themeFieldRef.text = root.themeEditShown(root.themeEditRoles[root.themeEditRow].key)
    Qt.callLater(root.themeEditFocus)
  }
  function themeEditCloseRow() {
    root.themeEditOpen = false
    root.themeEditFresh = true
    Qt.callLater(root.themeEditFocus)
  }
  function themeEditToPart(part) {
    root.themeEditPart = Math.max(0, Math.min(3, part))
    if (root.themeEditPart === 3 && themeSheet) {
      themeSheet.themeFieldRef.text = root.themeEditShown(root.themeEditRoles[root.themeEditRow].key)
      themeSheet.themeFieldRef.selectAll()
    }
    Qt.callLater(root.themeEditFocus)
  }
  // The picked colour from its three numbers, as the sliders and ←→ move them.
  function themeEditSetHsl(hsl3) {
    root.themeEditHsl = hsl3
    root.themeEditSet(root.themeEditRoles[root.themeEditRow].key, Theme.hexOf(hsl3))
  }
  function themeEditSetPart(part, value) {
    var h = root.themeEditHsl.slice()
    // The hue held at its ends as the others are (dragged to the right
    // end it is 360°, red as 0° is, and the knob stays where the hand is).
    h[part] = Math.max(0, Math.min(part === 0 ? 360 : 100, value))
    root.themeEditSetHsl(h)
  }
  // Typed in its hex box: taken as soon as it is six digits; three
  // (#36c) only on Enter (`done`), being the start of six as often.
  function themeEditTyped(text, done) {
    var hex = Theme.cleanHex(text)
    if (hex === "" || (!done && String(text).trim().replace(/^#/, "").length !== 6)) return false
    root.themeEditHsl = Theme.hsl(hex)
    root.themeEditSet(root.themeEditRoles[root.themeEditRow].key, hex)
    return true
  }
  // A key set (hex) or given back to the page (""), with a step of undo.
  function themeEditSet(key, hex) {
    var was = root.themeEditKeys[key] ? String(root.themeEditKeys[key]).toLowerCase() : ""
    if ((hex || "") === was) return
    var top = root.themeEditUndo.length > 0 ? root.themeEditUndo[root.themeEditUndo.length - 1] : null
    if (root.themeEditFresh || !top || top.key !== key || top.dark !== root.themeEditDark || top.id !== root.themeEditId)
      root.themeEditUndo = root.themeEditUndo.concat([{ id: root.themeEditId, dark: root.themeEditDark, key: key, was: was }])
    root.themeEditFresh = false
    root.themeEditPut(root.themeEditDark, key, hex || "")
  }
  function themeEditPut(dark, key, hex) {
    var mode = dark ? "dark" : "light"
    var all = Object.assign({}, root.themeEditAll)
    var keys = Object.assign({}, all[mode] || {})
    if (hex) keys[key] = hex
    else delete keys[key]
    all[mode] = keys
    root.themeEditAll = all
    var slot = root.themeEditId + "|" + mode
    var pend = Object.assign({}, root.themeEditPending)
    var mine = Object.assign({}, pend[slot] || {})
    mine[key] = hex ? hex : null
    pend[slot] = mine
    root.themeEditPending = pend
    themeEditSaveTimer.restart()
  }
  function themeEditUndoLast() {
    var u = root.themeEditUndo
    if (u.length === 0) { root.showHint("nothing to take back"); return }
    var top = u[u.length - 1]
    root.themeEditUndo = u.slice(0, u.length - 1)
    if (top.id !== root.themeEditId) return
    if (top.dark !== root.themeEditDark) root.themeEditDark = top.dark
    root.themeEditPut(top.dark, top.key, top.was)
    for (var i = 0; i < root.themeEditRoles.length; i++) if (root.themeEditRoles[i].key === top.key) root.themeEditRow = i
    root.themeEditFresh = true
    root.themeEditHsl = Theme.hsl(root.themeEditShown(top.key))
    if (themeSheet) themeSheet.themeFieldRef.text = root.themeEditShown(top.key)
  }
  function themeEditFlip() {
    if (!root.themeEditBoth) return
    root.themeEditDark = !root.themeEditDark
    root.themeEditFresh = true
    if (root.themeEditOpen) {
      root.themeEditHsl = Theme.hsl(root.themeEditShown(root.themeEditRoles[root.themeEditRow].key))
      if (themeSheet) themeSheet.themeFieldRef.text = root.themeEditShown(root.themeEditRoles[root.themeEditRow].key)
    }
  }
  function themeEditOpenFile() {
    var t = root.themeList[root.themeAt(root.themeEditId)]
    var f = t && t.files ? String(t.files[root.themeEditDark ? "dark" : "light"] || t.files.light || t.files.dark || "") : ""
    if (f === "") return
    themeEditSaveTimer.stop()
    root.themeEditFlush()
    root.used("theme-file", root.themeEditId)
    Qt.openUrlExternally(Links.fileUrl(f))
  }
  Timer { id: themeEditSaveTimer; interval: 250; onTriggered: root.themeEditFlush() }
  function themeEditFlush() {
    if (themeEditProc.running) { themeEditSaveTimer.restart(); return }
    var pend = root.themeEditPending
    var slots = Object.keys(pend)
    if (slots.length === 0) {
      if (!root.themeEditing && root.themesOmarchy) root.loadOmarchyThemes()
      return
    }
    var slot = slots[0], at = slot.lastIndexOf("|")
    var rest = Object.assign({}, pend)
    delete rest[slot]
    root.themeEditPending = rest
    themeEditProc.command = ["python3", root.pageThemesPy, "set", slot.slice(0, at), slot.slice(at + 1), JSON.stringify(pend[slot])]
    themeEditProc.running = true
  }
  Process {
    id: themeEditProc
    stdout: StdioCollector {
      onStreamFinished: {
        var got = null
        try { got = JSON.parse(text) } catch (e) {}
        if (!got || got.error) root.showHint("the colours were not saved" + (got && got.error ? ": " + got.error : ""))
        root.themeRev++
        if (root.themesHere && typeof Commons.Color.reloadTheme === "function") Commons.Color.reloadTheme()
        pal.reread()
        root.themeEditFlush()
      }
    }
  }
  function themeEditKey(event) {
    var seq = Sc.fromEvent(event)
    if (Sc.hit(event, "themeEditUndo")) { root.themeEditUndoLast(); return true }
    if (Sc.hit(event, "themeEditFile")) { root.themeEditOpenFile(); return true }
    if (Sc.hit(event, "themeFlip")) { root.themeEditFlip(); return true }
    if (Sc.hit(event, "themeEditHex")) {
      if (!root.themeEditOpen) root.themeEditOpenRow(root.themeEditRow, 3)
      else root.themeEditToPart(3)
      return true
    }
    if (Sc.hit(event, "themeEditClear")) {
      // The paper stays: the page tells a theme's light from its dark by
      // it, and a theme of one colors.toml without one left the list.
      if (root.themeEditRoles[root.themeEditRow].key === "background") { root.showHint("the paper stays: change it instead"); return true }
      root.themeEditFresh = true
      root.themeEditSet(root.themeEditRoles[root.themeEditRow].key, "")
      root.themeEditFresh = true
      if (root.themeEditOpen) root.themeEditHsl = Theme.hsl(root.themeEditShown(root.themeEditRoles[root.themeEditRow].key))
      return true
    }
    if (root.themeEditOpen) {
      if (seq === "Esc" || seq === "Enter" || seq === "Space") { root.themeEditCloseRow(); return true }
      var p = root.listStep(seq, root.themeEditPart, 0, 3, null, 0)
      if (p !== -2) { root.themeEditToPart(p); return true }
      var by = seq === "Left" ? -1 : seq === "Right" ? 1 : seq === "Shift+Left" ? -10 : seq === "Shift+Right" ? 10 : 0
      if (by !== 0 && root.themeEditPart < 3) { root.themeEditSetHsl(Theme.nudge(root.themeEditHsl, root.themeEditPart, by)); return true }
      if (Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
      return false
    }
    if (seq === "Esc") { root.closeThemeEdit(); return true }
    var to = root.listStep(seq, root.themeEditRow, 0, root.themeEditRoles.length - 1, null, 4)
    if (to !== -2) { root.themeEditPick(to); return true }
    if (seq === "Enter" || seq === "Space" || seq === "Right") { root.themeEditOpenRow(root.themeEditRow); return true }
    if (Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
    return false
  }
  // In the hex box: Enter takes it and closes the colour (what is not a
  // colour is said, and stays to be put right), Esc closes it as it was
  // last taken, ↑ goes back to the sliders. The page's own keys first, as
  // in every box.
  function themeEditFieldKey(event, text) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    if (Sc.hit(event, "themeEditUndo")) { root.themeEditUndoLast(); return true }
    if (seq === "Enter") {
      if (!root.themeEditTyped(text, true) && String(text).trim() !== "") {
        root.showHint("not a colour: " + String(text).trim() + " (six hex digits, #a1b2c3)")
        if (themeSheet) themeSheet.themeFieldRef.selectAll()
        return true
      }
      root.themeEditCloseRow()
      return true
    }
    if (seq === "Esc") { root.themeEditCloseRow(); return true }
    if (seq === "Up") { root.themeEditToPart(2); return true }
    if (seq === "Tab" && root.themeEditBoth) { root.themeEditFlip(); return true }
    return false
  }
  function themeKey(event) {
    if (root.anywhereKey(event)) return true
    if (root.themeEditing) return root.themeEditKey(event)
    var seq = Sc.fromEvent(event)
    if (root.themeDeleting) { if (seq !== "") root.themeDeleteKey(seq); return true }
    if (seq === "Esc") { root.closeTheme(); return true }
    if (Sc.hit(event, "themeRename")) { root.renameTheme(); return true }
    if (Sc.hit(event, "themeDelete")) { root.deleteTheme(); return true }
    if (Sc.hit(event, "themeFlip")) { if (root.themeBoth) root.themeFlip = !root.themeFlip; return true }
    if (Sc.hit(event, "themeMake")) { root.makeTheme(); return true }
    var to = root.listStep(seq, root.themeFocus, 0, Math.max(0, root.themeList.length - 1), null, 4)
    if (to !== -2) { root.tryTheme(to); return true }
    if (Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
    if (seq === "Enter" || seq === "Space") { root.keepTheme(); return true }
    return false
  }
  // Settings closed, or another of its views opened, with a theme only
  // tried: the one kept again.
  onSettingsOpenChanged: if (!root.settingsOpen) { root.closeThemeEdit(); root.themeTrying = ""; root.modelSheetSeen = false; root.notesSheetSeen = false; root.fallbackSheetSeen = false }

  // The agent's pane, all of it: the room it was in and the day's.
  function closeRight() {
    var was = root.here
    root.marginOpen = false
    root.marginFocus = -1
    root.closeTalk(false)
    root.dayOpen = false
    root.noteRoom = false
    root.dayRefs = []
    root.dayAutoHeld = null
    root.giveBack("right", was, "right")
  }

  // What reads the calendars waits for the fetch the same opening started
  // (refreshProjects, at most hourly), so the first pass of the day does not
  // read the copy from before it — but not for ever: a fetch that hangs
  // (no network) lets them go after 20 seconds, with the copy there is.
  property var waitingForFetch: []
  function afterFetch(fn) {
    if (!projectsProc.running) { fn(); return }
    root.waitingForFetch = root.waitingForFetch.concat([fn])
    fetchPatience.restart()
  }
  function fetched() {
    var w = root.waitingForFetch
    root.waitingForFetch = []
    fetchPatience.stop()
    for (var i = 0; i < w.length; i++) w[i]()
  }
  Timer { id: fetchPatience; interval: 20000; onTriggered: root.fetched() }

  function openPass() {
    if (!root.openPassPending) return
    if (projectsProc.running) { root.afterFetch(root.openPass); return }
    root.openPassPending = false
    root.requestRun("open", "")
  }

  // What the shell calls to hide the page: the overlay goes, the window
  // (if open) stays and gets the sheet back.
  function close() {
    // The pad slides back out first, what was typed saved at once
    // (closeNow when it is out). Moved to the window it goes at once.
    if (root.overlayOpen && !root.pinning && panel.visible && Style.duration(140) > 0) {
      if (!root.padLeaving) {
        root.leftLine(root.lastLine)
        root.flush()
        root.padLeaving = true
        padIn.stop()
        padOut.restart()
      }
      return
    }
    root.closeNow()
  }
  NumberAnimation {
    id: padIn
    target: root; property: "padShift"; to: 0
    duration: Style.duration(180); easing.type: Easing.OutCubic
  }
  NumberAnimation {
    id: padOut
    target: root; property: "padShift"; to: root.padWidth + root.padGap * 2
    duration: Style.duration(140); easing.type: Easing.InCubic
    onFinished: if (root.padLeaving) root.closeNow()
  }
  // The pad comes in from the edge each time it opens, or back while it
  // was on its way out.
  function padArrive() {
    padOut.stop()
    root.padLeaving = false
    if (Style.duration(180) <= 0) { root.padShift = 0; return }
    if (!padIn.running && root.padShift === 0) root.padShift = root.padWidth + root.padGap * 2
    padIn.restart()
  }
  function closeNow() {
    padOut.stop()
    root.padLeaving = false
    root.padShift = 0
    // Kept as a window, the sheet is the same sheet in the other shape: the
    // keys or settings open in it stay open, and the keys stay where they
    // were (togglePin puts them back). On Windows the shell's hide calls
    // this again, so `pinning` is read here, not only in dismiss.
    if (!root.pinning) {
      if (root.keysOpen) root.toggleKeys()
      if (root.settingsOpen) root.toggleSettings()
    }
    if (root.switcherOpen) root.switcherDone()
    root.whatsNewOpen = false
    root.leftLine(root.lastLine)
    root.flush()
    if (pdfPane) pdfPane.keep()
    root.overlayOpen = false
    if (root.windowOpen && !root.pinning) Qt.callLater(editor.focusNote)
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "longhand.page")
  }

  // Cmd+W on a Mac (Shortcuts.js closeWindow): the overlay goes, or the
  // window does, as its close button closes it; Longhand stays running.
  // Put away as close() puts the overlay away: the line left (a deadline
  // typed on it is taken), the note and the paper's place kept, and the
  // window's own place (FloatingWindow.keep). Full screen, it comes out of
  // full screen first: a full-screen window hidden left its Space behind,
  // black (2026-11-29).
  // Quit Longhand (Ctrl+Q, Settings → Quit Longhand; Shortcuts.js
  // hostActions): where it is a program of its own, the host's leave,
  // which lets the last save land first (windows/Main.qml). Under
  // Omarchy's shell there is no such program: nothing is offered.
  readonly property bool canQuit: !!root.shell && typeof root.shell.quit === "function"
  function quitApp() {
    if (!root.canQuit) return
    root.used("quit")
    root.flush()
    root.shell.quit()
  }
  // Cmd+W itself (2026-12-09, the review: it hid the window from inside
  // a tab): as a browser's, it closes a tab while one is open beside the
  // note, the one the keys are in or else the one shown, and puts the page
  // away only once none is.
  function closeWindowKey() {
    if (root.besideOn && root.besides.length > 0 && root.beside) { root.closeBeside(""); return }
    root.putAway()
  }
  function putAway() {
    if (root.overlayOpen) { root.dismiss(); return }
    if (!root.windowOpen) return
    root.stopListening()
    root.leftLine(root.lastLine)
    root.flush()
    if (pdfPane) pdfPane.keep()
    if (win.visibility === Window.FullScreen) {
      win.visibility = Window.Windowed
      awayAfterFullScreen.restart()
      return
    }
    if (typeof win.keep === "function") win.keep()
    root.windowOpen = false
  }
  // macOS takes most of a second to leave full screen (its animation).
  Timer {
    id: awayAfterFullScreen
    interval: 800
    onTriggered: if (root.windowOpen && !root.overlayOpen) { if (typeof win.keep === "function") win.keep(); root.windowOpen = false }
  }
  // Cmd+M on a Mac: the window to the Dock, as every Mac app's Window menu
  // has it (Longhand has no such menu: the page answers it here).
  // A Mac's Window → Zoom: the window to the screen's room and back, as
  // its title bar's double click does.
  function zoomWindow() {
    if (root.overlayOpen || !root.windowOpen || win.visibility === Window.FullScreen) return
    win.visibility = win.visibility === Window.Maximized ? Window.Windowed : Window.Maximized
  }
  function minimizeWindow() {
    if (root.overlayOpen || !root.windowOpen || win.visibility === Window.FullScreen) return
    win.showMinimized()
  }

  function raiseWindow() {
    raiseProc.running = false
    raiseProc.command = ["hyprctl", "eval",
      'hl.dispatch(hl.dsp.focus({ window = "title:^' + root.windowTitle + '$" }))']
    raiseProc.running = true
  }
  Process { id: raiseProc }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  // F11, Ctrl+Alt+P, or the overlay's "window" (2026-11-27, the shape
  // pass). On the overlay: the same sheet, kept as a window, and the
  // overlay closes. In the window: the window fills the screen, and back —
  // the compositor's own full screen (Hyprland's; Windows' through
  // windows/compositor.py), so the tile, Snap, the taskbar and Alt+Tab keep
  // it. Until then F11 in the window closed it and brought the overlay
  // back, which lost the window's tile and its Snap, and the header's
  // "pin" was lit in the window and dim over everything: the opposite of
  // what pin means everywhere else. The id stays "pin", for the keys.json
  // files that moved it.
  // The keys stay in the pane they were in (2026-11-25, the keyboard
  // pass): F11 from the dashboard, a PDF or the sidebar sent them to the
  // note, hidden or not.
  property string pinFrom: "center"
  property bool pinning: false
  function togglePin() {
    if (!root.overlayOpen) { root.fillScreen(); return }
    root.used("pin", "to-window")
    root.pinFrom = root.here
    root.flush()
    root.windowOpen = true
    root.pinning = true
    root.dismiss()
    root.pinning = false
    // The window takes the keys, on Hyprland and on Windows alike — also
    // when it was open already, behind the overlay or on another
    // workspace.
    Qt.callLater(root.raiseWindow)
    Qt.callLater(root.focusPinned)
  }
  function fillScreen() {
    if (!root.windowOpen) return
    root.used("pin", "full-screen")
    fullProc.running = false
    fullProc.command = ["hyprctl", "eval",
      'hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle", window = "title:^' + root.windowTitle + '$" }))']
    fullProc.running = true
  }
  Process { id: fullProc }
  function focusPinned() {
    var p = root.pinFrom
    root.pinFrom = "center"
    if (!root.focusPane(p)) root.focusCenter()
  }

  // Disk → editor. Guarded so the resulting textChanged does not look like
  // typing and schedule a write of what was just read.
  function applyText(t, keepCursor) {
    var at = editor.cursorPosition
    root.applying = true
    editor.load(t, svc.notePath)     // its undo kept, for coming back to it (NoteEditor.load)
    root.applying = false
    // A bare @key is a citation only once the library is read (Cites.knowKeys).
    if (t.indexOf("@") >= 0) root.loadCites()
    // Line indices belong to the text they were taken from.
    root.lastLine = -1
    if (keepCursor) editor.setCursor(Math.min(at, editor.length), editor.holdsFocus())
    root.tickedCount = Queue.countTicked(t)
    root.scheduleRepaint()
  }

  // The note changed on disk while open (Obsidian, Syncthing from the other
  // machine; Outside.js, 2026-11-28): only what changed there is laid into
  // the text, as one undo step, the cursor carried as by an edit — beside
  // words typed here and not yet saved, over them only where both wrote
  // the same place (and then Ctrl+Z gives them back). It used to load the
  // disk's text over everything: undo started over, the cursor went back to
  // a count of characters, and words typed in the last moment were lost.
  function takeOutside(before) {
    var t = Outside.take(before, editor.text, svc.body)
    if (t.edit) {
      root.applying = true
      editor.takeOutside(t.edit.a, t.edit.b, t.edit.s)
      root.applying = false
      root.lastLine = -1
      root.tickedCount = Queue.countTicked(editor.text)
      root.scheduleRepaint()
    }
    if (t.kept) { svc.markPending(editor.text); saveTimer.restart() }
    if (t.clash) root.showHint("changed outside the page where you were writing: its words are shown · " + root.keyName("undo") + " brings yours back")
    else if (t.kept) root.showHint("changed outside the page as you wrote: both kept")
    else if (t.edit) root.showHint("changed outside the page: read again")
  }

  function flush() {
    saveTimer.stop()
    if (svc.ready) svc.save(editor.text)
  }

  // ------------------------------------------------------------ triggers

  function hashOfLine(lineIndex) {
    var blocks = Blocks.split(editor.text)
    var k = Blocks.blockAt(blocks, lineIndex)
    return k < 0 ? "" : blocks[k].hash
  }

  // For the margin: the block under the cursor, or the nearest one above.
  function hashNearLine(lineIndex) { return Queue.hashNear(root.blocksNow(), lineIndex) }

  // The note's blocks, split once for each version of its text
  // (2026-12-09): a keystroke asked for them four or five times (the
  // cursor's block, the repaint, the block's bounds and its trigger), each
  // a split of the whole note and a hash of every block. Every caller gets
  // the same objects, to read and never to change. `words`: what
  // `recordHash` reads off a block's text (its words' key, its task id),
  // kept for the texts of the last version that asked (two keys between
  // repaints ask nothing in between).
  readonly property var splitMemo: ({ text: null, blocks: [], words: Object.create(null), wordsWas: Object.create(null), n: 0 })
  function blocksNow() {
    var t = editor.text, m = root.splitMemo
    if (m.text !== t) {
      m.blocks = Blocks.split(t)
      m.text = t
      if (m.n > 0) {
        m.wordsWas = m.words
        m.words = Object.create(null)
        m.n = 0
      }
    }
    return m.blocks
  }
  function blockWords(text) {
    var m = root.splitMemo
    var w = m.words[text]
    if (w !== undefined) return w
    w = m.wordsWas[text]
    if (w === undefined) {
      var box = Task.parse(String(text || "").split("\n")[0])
      w = { key: Blocks.fnv1a(Task.identity(text)), tid: box && box.tid ? box.tid : "" }
    }
    m.words[text] = w
    m.n++
    return w
  }

  function requestRun(trigger, hash) {
    if (!root.agentOn) return
    root.flush()
    var cmd = [svc.runner, "run", "--trigger", trigger, "--date", svc.noteDate]
    if (hash) cmd.push("--hash", hash)
    root.enqueue(cmd, hash)
  }

  property string hint: ""   // a passing word (a date that did not read, what a check did, …)
  // What the page says in passing, in the header's status line. It used to
  // float under the cursor and print over the line below it (2026-10-17);
  // up there it covers nothing, so it can stay long enough to be read.
  readonly property string status: root.hint
  function showHint(t) { root.hint = t; root.hintAt = Date.now(); hintTimer.restart() }
  // Ctrl+Enter, and the header's "chat": this block's chat. A block with a
  // sign for the agent (a checkbox, a closing ?, a tick) is sent, and the
  // agent speaks first; any other block opens its chat with the box ready,
  // and you do (2026-10-27: a block without a sign used to be refused, while
  // Alt+→ opened the same chat). One answered already is not asked again.
  // Ctrl+Enter in the note (2026-12-01): a block with a sign for the agent
  // (a box, a date, a question) is sent as before, the agent answering
  // first, its reply in the margin and its gutter bar; any other block, or
  // one answered already, goes to the one chat as a chip (a block has no
  // chat of its own any more). The gutter bar opens a reply
  // (`openBlockReply`).
  function sendCurrent() {
    if (!root.dayNote) { root.chatAboutNote(); return }
    if (root.currentHash === "") { root.showHint("no block under the cursor"); return }
    if (!root.agentOn || Queue.answered(root.currentRecord) || root.currentTrigger === "") { root.chatAboutBlock(); return }
    if (root.blockPrivate(root.currentHash)) { root.showHint("private: the agent sees nothing of this block"); return }
    // A dated item may still be binding. The agent has to see its dates as
    // deadlines, never as words to propose a second time (2026-10-13), so
    // the send waits for the queue — as the prompt used to before it went.
    root.markSending([root.currentHash])
    root.whenWritten(function () {
      var h = root.hashNearLine(root.lineIndexAt(editor.cursorPosition))
      if (h === "") { root.doneSending(); return }
      var trigger = root.triggerForBlock(h)
      if (trigger === "") { root.doneSending(); root.chatAboutBlock(); return }
      // A list of boxes is one submission however it is sent.
      root.send(trigger, trigger === "checkbox" || trigger === "tick" ? Queue.listAround(Blocks.split(editor.text), h) : [h], h)
    })
  }
  function openBlockReply() {
    if (root.currentHash === "" || !Queue.answered(root.currentRecord)) { root.chatAboutBlock(); return }
    if (root.marginWidth <= 0) { root.showHint("the window is too narrow for the chat"); return }
    root.used("reopen", "reply")
    root.diveIn(true)
  }

  // `hashes` is the submission — a run of list items goes as one — but only
  // `focus`, the line the student asked from, is marked while it is away.
  // The mark answers "did that register?", and that is one place; lighting
  // up every item of the list to say so reads as the whole page leaving.
  // The reply, when it comes, does land on all of them: that is the group,
  // and by then it is information rather than noise.
  function send(trigger, hashes, focus) {
    root.used("send", trigger)
    root.markSending([focus || hashes[0]])
    root.requestRun(trigger, hashes.join(","))
  }

  // A note made private lets go of the chips of its blocks, and of itself
  // (2026-12-01: "no agentic access").
  Connections {
    target: svc
    function onNotePrivateChanged() {
      if (!svc.notePrivate) return
      var rel = root.noteRel, day = svc.noteDate
      root.dayRefs = root.dayRefs.filter(function (r) { return !(r.file && r.file === rel) && !(r.hash && (r.date || "") === day) })
      root.dayAutoHeld = null
    }
  }

  // The header's "a reply": the first block whose answer is unread, its
  // chat opened as a click on its gutter bar opens it.
  function openUnread() {
    var p = root.paint
    for (var i = 0; i < p.length; i++) {
      if (!p[i].unread) continue
      var r = editor.rows[p[i].line]
      if (!r) return
      editor.setCursor(r.start + r.prefixLen, true)
      root.openBlockReply()
      return
    }
  }

  function blockPrivate(hash) {
    var blocks = Blocks.split(editor.text)
    for (var i = 0; i < blocks.length; i++) if (blocks[i].hash === hash) return !!blocks[i].private
    return false
  }

  function blockBounds(hash) {
    var blocks = root.blocksNow()
    for (var i = 0; i < blocks.length; i++) if (blocks[i].hash === hash) return blocks[i]
    return null
  }

  // Ctrl+Up / Ctrl+Down: to the start (end) of the block, and pressed
  // again on to the block before (after) — the way Word and Docs walk
  // paragraphs, and the way Ctrl+Shift+Up/Down already select.
  function walkBlocks(direction) {
    var blocks = Blocks.split(editor.text)
    var t = editor.text
    var pos = editor.cursorPosition
    var to = -1
    for (var i = 0; i < blocks.length; i++) {
      if (!editor.isShown(blocks[i].start)) continue      // folded away (Focus.js)
      var edge
      if (direction < 0) {
        edge = root.positionOfLine(blocks[i].start)
        if (edge < pos && edge > to) to = edge
      } else {
        var last = root.positionOfLine(blocks[i].end - 1)
        var nl = t.indexOf("\n", last)
        edge = nl < 0 ? t.length : nl
        if (edge > pos && (to < 0 || edge < to)) to = edge
      }
    }
    if (to >= 0) editor.setCursor(to)
  }

  function triggerForBlock(hash) { return Queue.triggerOf(root.blocksNow(), hash) }

  function markSending(hashes) {
    root.sending = Queue.away(root.sending, Blocks.split(editor.text), hashes)
    root.scheduleRepaint()
  }

  // `ran`: what the failed run was for (its hash, or a list's). Only the
  // message it carried is let go — another waiting for its own run stays —
  // and what was written comes back to its box: in it, if the pane is
  // still on what it was about; else kept for when it is (the margin's
  // drafts), or said to be lost (2026-11-28: every failure lost it).
  function runnerFailed(ran) {
    var first = Queue.failure(runner.said)
    runner.said = ""
    var hit = function (h) { return !ran || (!!h && String(ran).split(",").indexOf(h) >= 0) }
    var back = false, elsewhere = false
    var p = root.pendingChat
    if (p && (hit(p.mark) || hit(p.hash))) {
      root.pendingChat = null      // it never reached the agent; do not pretend it did
      if (p.subject === root.marginSubject) back = root.giveBackSent("margin", p)
      else { root.keepMarginDraft(p.subject, p); elsewhere = true }
    }
    var d = root.dayPending
    if (d && hit(d.room)) {
      root.dayPending = null
      if (d.room === root.roomHash) back = root.giveBackSent("day", d) || back
      else elsewhere = true
    }
    // In plain words, with where to fix it (sayPlanError); the raw line is
    // in the log, and a block's ask keeps it in its conversation (the
    // runner records "could not answer" there, as a chat's failure does).
    root.showHint((first === "" ? "the agent could not run" : "the agent could not answer: " + root.sayPlanError(first))
      + (back ? " · what you wrote is back in the box" : elsewhere ? " · what you wrote waits in its chat's box" : ""))
  }

  function doneSending() {
    if (root.sending.length === 0) return
    root.sending = []
    root.scheduleRepaint()
  }

  // `hash` is the record's, `mark` the block's as the note has it now (they
  // differ once a box answered has been ticked): the record is asked, the
  // block is the one drawn as away.
  function requestChat(hash, message, mark, refs) {
    if (!root.agentOn) return
    root.markSending([mark || hash])
    root.flush()
    root.enqueue([svc.runner, "chat", "--hash", hash, "--message=" + message, "--date", svc.noteDate]
                 .concat(refs && refs.length > 0 ? ["--refs", JSON.stringify(refs)] : []), mark || hash)
    root.holdThinking("margin")
  }

  // In order, each once (Queue.added).
  function enqueue(cmd, hash) {
    var q = Queue.added(root.queued, cmd, hash)
    if (q === root.queued) return
    root.queued = q
    if (!svc.saving) root.launchQueued()
  }

  function launchQueued() {
    if (root.queued.length === 0 || root.running || svc.saving) return
    var q = root.queued[0]
    root.queued = root.queued.slice(1)
    root.running = true
    root.runningHash = q.hash
    root.runAnswered = false
    runner.command = q.cmd
    runner.running = true
  }

  // ------------------------------------------------------------ painting

  function lineBounds(pos) {
    var t = editor.text
    var start = t.lastIndexOf("\n", pos - 1) + 1
    var end = t.indexOf("\n", pos)
    if (end < 0) end = t.length
    return { start: start, end: end, text: t.substring(start, end) }
  }

  function lineIndexAt(pos) {
    var n = 0
    var t = editor.text
    for (var i = 0; i < pos && i < t.length; i++) if (t.charCodeAt(i) === 10) n++
    return n
  }

  function positionOfLine(lineIndex) {
    var t = editor.text
    var pos = 0
    for (var k = 0; k < lineIndex; k++) {
      var nl = t.indexOf("\n", pos)
      if (nl < 0) return t.length
      pos = nl + 1
    }
    return pos
  }

  function scheduleRepaint() { Qt.callLater(root.repaint) }

  // Geometry for every block the agent knows about, in editor coordinates.
  function repaint() {
    var out = []
    var blocks = root.blocksNow()
    for (var i = 0; i < blocks.length; i++) {
      var b = blocks[i]
      var rec = agent.record(root.recordHash(b.hash, b.text, b))
      var flying = root.sending.indexOf(b.hash) >= 0
      if (!rec && !flying) continue
      var r = editor.blockRect(b.start, b.end)
      if (!r) continue
      out.push({ hash: b.hash, line: b.start, y: r.y, h: r.h, sending: flying,
                 reply: !!rec && rec.state === "reply",
                 unread: !!rec && rec.state === "reply" && !rec.read,
                 failed: Queue.failed(rec) })
    }
    root.paint = out
    // Private blocks one after another, only blank lines between, are one
    // sheet of paper with one lock (2026-11-13) — unless the cursor stands
    // on a blank line between them: what is written there is not private,
    // so it is never drawn on the paper. The lock stands by the first line
    // of words, where a reader starts, not by the `> [!private]` line,
    // which is only the paper's top edge.
    var priv = []
    var run = null
    for (var k = 0; k < blocks.length; k++) {
      if (!blocks[k].private || blocks[k].kind !== "callout") { run = null; continue }
      var pr = editor.blockRect(blocks[k].start, blocks[k].end)
      if (!pr) { run = null; continue }
      var cursorBetween = run && editor.focusedRow >= run.end && editor.focusedRow < blocks[k].start
      if (run && !cursorBetween && root.onlyBlank(run.end, blocks[k].start)) {
        run.h = pr.y + pr.h - run.y
        run.end = blocks[k].end
        continue
      }
      var first = blocks[k].start
      var head = editor.rowItem(first)
      if (head && head.sunkHead && first + 1 < blocks[k].end) first++
      var it = editor.rowItem(first)
      run = { y: pr.y, h: pr.h, end: blocks[k].end,
              lockY: it ? it.y + it.gapTop + it.firstLine / 2 : pr.y + pr.h / 2 }
      priv.push(run)
    }
    root.privatePaint = priv
    root.currentHash = root.hashNearLine(root.lineIndexAt(editor.cursorPosition))
  }

  // Lines [a, b) of the note are all blank, and drawn (none folded away).
  function onlyBlank(a, b) {
    var rows = editor.rows
    for (var i = a; i < b; i++) if (!rows[i] || !rows[i].blank || !editor.isShown(i)) return false
    return true
  }

  function hasUnreadInNote() {
    var p = root.paint
    for (var i = 0; i < p.length; i++) if (p[i].unread) return true
    return false
  }

  // The editor carries list markers over Enter itself. The page used to
  // ask "send to agent?" here; it asks nothing now (2026-10-15 — the
  // prompt was answered no 41 times against yes once, and the agent has
  // the header's "ask" and Ctrl+Enter instead). Writing a line is never
  // interrupted by the agent again.
  function lineFinished(lineIndex, lineText) {
    Qt.callLater(root.flush)
  }

  // Enter on an empty item left the list. Its dated items bind as each is
  // left; nothing is asked. A list is still one submission when it is sent
  // — `Queue.listAround` works that out from the cursor.
  function listLeft(lineIndex) {
    Qt.callLater(root.flush)
  }

  property var afterWrites: []
  function whenWritten(fn) {
    if (!dl.busy) fn()
    else root.afterWrites = root.afterWrites.concat([fn])
  }

  // ------------------------------------------------- calling a project

  // `@` in the note calls a project, the way the sidebar's list does with a
  // click — one vocabulary for "this is about that course", wherever you
  // are (2026-10-15). It is only a way of *writing*: what lands in the note
  // is the project's own `#tag`, which is what the store, the payload and
  // the sidebar have always read.
  // `#` does the same for any tag (2026-10-18, Tags.js): the tags that
  // exist, so a new tag is a choice and not a typo — once a letter follows
  // it, so starting a heading never flashes a list, and never once what is
  // written is a tag already.
  // A citation just written in the text (`@key`, Shift+Enter): its box is
  // not opened on it again until its letters change (2026-12-09: the box
  // came back on `@gero1996`, and Enter made it `[@gero1996]`).
  property var mentionSettled: null   // { start, query }
  function updateMention() {
    if (!svc.ready || !root.showing) { root.mention = null; return }
    var pos = editor.cursorPosition
    var text = editor.text
    var before = text.substring(text.lastIndexOf("\n", pos - 1) + 1, pos)
    var typed = root.citeTyped
    if (root.updateCiteMention(text, pos)) return
    // `@` past a space (Mention.typed) only while its box is open: a space
    // after a call the box has closed on is the sentence going on.
    var typedNow = Mention.typed(before)
    if (!typedNow) { root.mention = null; return }
    var m = [null, typedNow.lead, typedNow.sign, typedNow.query]
    var several = typedNow.several
    if (several && !(root.mention && !root.mention.cite && root.mention.start === pos - m[3].length - 1)) { root.mention = null; return }
    if (m[2] === "@") {
      var settled = root.mentionSettled
      if (settled && settled.start === pos - m[3].length - 1 && settled.query === m[3]) { root.mention = null; return }
      // A paper's key already written, walked into: what it names, not a list.
      if (!typed && m[3] !== "" && Object.prototype.hasOwnProperty.call(root.citeIndex, m[3])) { root.mention = null; return }
    }
    var q = m[3].toLowerCase()
    var items = []
    // Making a project (2026-10-22): when nothing matches, a tag nothing
    // goes by yet may become one. Under `@`, a call, Enter makes it; under
    // `#` only for a tag written nowhere yet — the moment a new tag is a
    // choice — and it waits for ↓: Enter stays a new line.
    var make = Tags.canMake(m[3]) && !Tags.isProject(root.allProjects, m[3]) ? { make: true, tag: m[3] } : null
    if (m[2] === "#") {
      // The note's tags, without the one being written (it would count as
      // written already, and close the list on its own first letter).
      var rest = text.substring(0, pos - m[3].length - 1) + text.substring(pos)
      var known = Tags.known(root.projects, root.tasks, rest, root.archivedTagList)
      items = Tags.suggest(known, q)
      if (make && items.length === 0 && !known.some(function (t) { return t.tag.toLowerCase() === q })) items = [make]
      if (items.length === 0) { root.mention = null; return }
    } else {
      // One `@` for everything (2026-12-06, Pedro: "@, [@ and [[ … isn't
      // that a really bad experience?"; "I would have @ for everything but
      // we need a very good way of … finding the right thing at the right
      // time"): projects, papers (written [@key]) and notes (written
      // [[note]]) in one list, ranked by Mention.js. The file keeps them
      // apart; the hand types one key.
      items = root.mentionRanked(m[3], 8)
      // Past a space only what matches every word well: a space closes the
      // box once nothing does, rather than letters scattered in a title.
      if (several) items = items.filter(function (x) { return !x.loose })
      // With nothing typed, after what this moment points at, the projects
      // as the sidebar orders them (what `@` always offered).
      if (q === "") {
        for (var i = 0; i < root.projects.length && items.length < 8; i++) {
          var pr = root.projects[i]
          if (!items.some(function (x) { return !x.paper && !x.note && x.tag === pr.tag })) items.push(pr)
        }
      }
      // A new project is offered last, so Enter on a paper's name cites it;
      // first when nothing has more than its letters in order (2026-12-07:
      // "@thes" on a real library listed eight loose papers above "+thes").
      if (make && !items.some(function (x) { return !x.paper && !x.note })) {
        if (items.every(function (x) { return x.loose })) items = [make].concat(items.slice(0, 7))
        else items.push(make)
      }
      if (items.length === 0) { root.mention = null; return }
    }
    var start = pos - m[3].length - 1
    var fresh = !root.mention || root.mention.start !== start
    var waits = m[2] === "#" && items.length === 1 && !!items[0].make
    root.mention = { start: start, query: m[3], items: items, sign: m[2],
                     atLineStart: m[1] === "" && m[2] === "@" }
    if (fresh) root.mentionFocus = waits ? -1 : 0
    else if (root.mentionFocus > items.length - 1) root.mentionFocus = waits ? Math.min(root.mentionFocus, 0) : Math.max(0, items.length - 1)
  }

  // `@`'s candidates and what this moment points at (Mention.js): this
  // note's tags, citations and links; when each was last picked.
  property var mentionUses: ({})     // mentions-used.json: { "@key" | note rel: ms }
  function mentionUsed(id) {
    var now = Date.now(), next = {}
    for (var k in root.mentionUses) if (now - root.mentionUses[k] < 28 * 86400000) next[k] = root.mentionUses[k]
    next[id] = now
    root.mentionUses = next
    mentionUsesFile.setText(JSON.stringify(next) + "\n")
  }
  function mentionContext() {
    var text = editor.text
    var here = {}, tags = root.noteTags()
    tags.forEach(function (t) { here["#" + t] = true })
    var lines = text.split("\n")
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].indexOf("@") < 0) continue
      var cs = Cites.inLine(lines[i])
      for (var c = 0; c < cs.length; c++) for (var k = 0; k < cs[c].keys.length; k++) {
        var p = root.citePaper(cs[c].keys[k].key)
        here["@" + (p && p.key ? p.key : cs[c].keys[k].key)] = true
      }
    }
    if (root.vaultIndex) {
      var re = /\[\[([^\]|#\n]+)/g, w
      while ((w = re.exec(text)) !== null) {
        var rel = Links.resolve(root.vaultIndex, w[1].trim(), root.noteRel, true)
        if (rel) here[rel] = true
      }
    }
    var used = {}
    for (var u in root.mentionUses) used[u] = root.mentionUses[u]
    for (var tag in root.projectUses) {
      var at = root.projectUses[tag]
      var last = Array.isArray(at) ? Math.max.apply(null, at.concat([0])) : Number(at) || 0
      if (last > 0) used["#" + tag.toLowerCase()] = last * 1000
    }
    return { here: here, tags: tags, used: used, folder: Links.folderOf(root.noteRel), now: Date.now() }
  }
  // The candidates made from each source (their names folded, Mention.js)
  // once per version of it, not on every keystroke: a vault's every note
  // was folded again for each letter typed after `@`. Mutated, not
  // reassigned: a cache tells no binding.
  property var mentionMade: ({})
  function mentionCands(kind, src, make) {
    var c = root.mentionMade[kind]
    if (!c || c.src !== src) { c = { src: src, list: src.map(make) }; root.mentionMade[kind] = c }
    return c.list
  }
  function mentionRanked(query, max, kind) {
    if (root.cites === null || Date.now() - root.citesAt > 60000) root.loadCites()
    root.freshIndex()   // a note made since the names were read is found
    var cands = (kind ? [] : root.mentionCands("projects", root.allProjects, Mention.project))
      .concat(root.cites ? root.mentionCands("papers", root.cites, Mention.paper) : [])
    var notes = root.vaultIndex && !kind
      ? root.mentionCands("notes", root.vaultIndex.paths, function (rel) { return /\.md$/i.test(rel) ? Mention.note(rel) : null }) : []
    var agent = svc.agentRoot
    // A paper's reading notes are offered as the paper (2026-12-06, Pedro:
    // "I am mentioning notes, not the paper"): picking it cites it.
    var read = {}
    ;(root.cites || []).forEach(function (p) { if (p.note) read[p.note] = true })
    for (var i = 0; i < notes.length; i++) {
      var n = notes[i]
      if (!n || n.rel === root.noteRel || read[n.rel]) continue
      if (agent !== "" && (n.rel === agent || n.rel.indexOf(agent + "/") === 0)) continue
      cands.push(n)
    }
    return Mention.rank(cands, query, root.mentionContext(), max).map(function (r) {
      var c = r.item
      var loose = r.m >= 3          // only its letters, in order
      if (c.kind === "paper") return { paper: c.paper, mine: r.why !== "", why: r.why, loose: loose }
      if (c.kind === "note") return { note: true, rel: c.rel, name: c.name, why: r.why, loose: loose }
      return Object.assign({}, c.project, { why: r.why, loose: loose })
    })
  }
  // A note as a link names it: its name, else its path when two notes
  // share the name (as the card's L writes it).
  function noteLink(rel) {
    var base = Links.baseOf(rel).toLowerCase()
    var twins = root.vaultIndex ? (root.vaultIndex.byName[base] || []).length : 1
    return "[[" + (twins > 1 ? rel : Links.baseOf(rel)).replace(/\.md$/i, "") + "]]"
  }

  // ------------------------------------------------- citing a paper
  //
  // `[@` offers the library's papers (docs/zotero.md, "Citing", 2026-12-06):
  // every paper `longhand-read cites` lists, the note's projects' first,
  // narrowing as the key, the authors, the year or the title is typed.
  // Enter writes `[@key]`, Tab writes `[@key, p. ]` and stands at the page.
  // A citation is drawn in its own colour (Cites.js, Emph.citeHtml), a key
  // no paper has faint; Alt+Enter on one opens its PDF here, at the page it
  // names, else shows the paper in Zotero.
  property var cites: null              // [paper] from `longhand-read cites`, null until read
  property var citeIndex: ({})          // {key: paper}, old keys too
  property string citesState: ""
  property bool citeTyped: false        // the note's words changed since the list was last looked for
  property double citesAt: 0
  function loadCites(force) {
    if (citesProc.running || !svc.configured) return
    if (!force && root.cites !== null && Date.now() - root.citesAt < 60000) return
    citesProc.command = [svc.readBin, "cites"]
    citesProc.running = true
  }
  Process {
    id: citesProc
    stdout: StdioCollector {
      id: citesOut
      onStreamFinished: {
        try {
          var got = JSON.parse(citesOut.text)
          root.cites = got.papers || []
          root.citesState = got.state || ""
          root.citeIndex = Cites.index(root.cites)
          // A bare @key in the text is a citation once the library has it.
          Cites.knowKeys(function (k) { return !!root.citeIndex[k] })
          root.citesAt = Date.now()
          root.vaultIndexVersion++          // the citations drawn again, known or not
          if (root.mention) root.updateMention()   // `[@`'s list, or `@`'s papers
        } catch (e) { /* kept as it was */ }
      }
    }
  }
  // Whether the library has the paper a key names; until the library is
  // read, every key is taken to be known (nothing flashes faint).
  function citeKnown(key) {
    if (root.cites === null) { Qt.callLater(root.loadCites); return true }
    return !!root.citeIndex[key]
  }
  // The paper a key names, for a citation to read as it will print;
  // until the library is read, the key itself (nothing flashes faint).
  // A note link to a paper's reading notes or its PDF reads as the paper
  // (2026-12-07, the review: [[moser2026identifying]] beside "(Moser et al.
  // 2026)" named one paper two ways). "" for any other link.
  readonly property var papersByRel: {
    var out = {}
    var cs = root.cites || []
    for (var i = 0; i < cs.length; i++) {
      var p = cs[i]
      if (p.note) out[p.note] = p
      if (p.path && !Links.isAbs(p.path)) out[p.path] = p
    }
    return out
  }
  function linkLabel(l) {
    if (l.kind !== "wiki" || l.heading !== "" || l.target === "" || root.cites === null || root.vaultIndex === null) return ""
    var rel = Links.resolve(root.vaultIndex, l.target, root.noteRel, true)
    var p = rel !== "" ? root.papersByRel[rel] : null
    return p ? (p.label || p.key) : ""
  }
  function citePaper(key) {
    if (root.cites === null) { Qt.callLater(root.loadCites); return { label: key, year: "" } }
    return root.citeIndex[key] || null
  }
  // The note's projects, by the tags written in it: their papers come first.
  function noteTags() {
    var out = [], re = /(^|\s)#([A-Za-z][\w\/-]*)/g, m
    var t = editor.text
    while ((m = re.exec(t)) !== null) if (out.indexOf(m[2].toLowerCase()) < 0) out.push(m[2].toLowerCase())
    return out
  }
  function updateCiteMention(text, pos) {
    var ls = text.lastIndexOf("\n", pos - 1) + 1
    var le = text.indexOf("\n", pos)
    var line = text.substring(ls, le < 0 ? text.length : le)
    var q = Cites.queryAt(line, pos - ls)
    var typed = root.citeTyped
    root.citeTyped = false
    if (!q) return false
    // Only typing opens the list: the cursor walking into a citation shows
    // what it names (citeHere), and the list waits for a letter.
    if (!typed && !(root.mention && root.mention.cite)) { root.mention = null; return true }
    if (root.cites === null || Date.now() - root.citesAt > 60000) root.loadCites()
    // Ranked as `@` ranks (Mention.js), papers only; with nothing typed,
    // the rest of the library after what this moment points at.
    var items = root.mentionRanked(q.query, 8, "paper")
    if (q.query === "") {
      var more = Cites.match(root.cites || [], "", root.noteTags(), 8)
      for (var i = 0; i < more.length && items.length < 8; i++)
        if (!items.some(function (x) { return x.paper.key === more[i].paper.key })) items.push({ paper: more[i].paper, mine: more[i].mine, why: "" })
    }
    var fresh = !root.mention || !root.mention.cite || root.mention.start !== ls + q.mark
    root.mention = { cite: true, start: ls + q.mark, end: ls + q.end, closed: q.closed, query: q.query, items: items,
                     loading: root.cites === null, sign: "@" }
    if (fresh || root.mentionFocus > items.length - 1) root.mentionFocus = 0
    return true
  }
  function citeKey(event) {
    var m = root.mention
    if (Sc.hit(event, "citeClose")) { root.mention = null; return true }
    if (m.items.length === 0) return false
    if (Sc.hit(event, "citeUp")) { root.mentionFocus = Math.max(0, root.mentionFocus - 1); return true }
    if (Sc.hit(event, "citeDown")) { root.mentionFocus = Math.min(m.items.length - 1, root.mentionFocus + 1); return true }
    if (Sc.hit(event, "citePick")) { root.acceptCite(false); return true }
    if (Sc.hit(event, "citePage")) { root.acceptCite(true); return true }
    if (Sc.hit(event, "citeInText")) { root.acceptCite(false, true); return true }
    return false
  }
  // The key written where `@…` was (the year-only dash kept), the bracket
  // closed when it was left open; with `page`, ", p. " after it and the
  // cursor there.
  function acceptCite(page, inText) {
    var m = root.mention
    var pick = m && m.items[root.mentionFocus]
    if (!pick) return
    root.mention = null
    var text = editor.text
    // In the text (2026-12-09): a bracket opened for this key alone becomes
    // `@key`, read "Gero (1996)"; in a bracket of several it stays in it.
    if (inText) {
      var open = text.charAt(m.start - 1) === "[" ? m.start - 1 : text.substring(m.start - 2, m.start) === "[-" ? m.start - 2 : -1
      var shut = m.closed ? (text.charAt(m.end) === "]" ? m.end + 1 : -1) : m.end
      if (open >= 0 && shut >= 0) {
        editor.snapshot(true)
        editor.replace(open, shut, "@" + pick.paper.key)
        root.mentionSettled = { start: open, query: pick.paper.key }
        editor.setCursor(open + 1 + pick.paper.key.length, true)
        root.used("cite", "text")
        root.mentionUsed("@" + pick.paper.key)
        return
      }
    }
    var dash = text.charAt(m.start) === "-" ? "-" : ""
    var at = m.start + dash.length + 1
    var after = text.substring(m.end)
    var locator = page && !/^\s*,/.test(after) ? ", p. " : ""
    var close = m.closed ? "" : "]"
    editor.snapshot(true)
    editor.replace(at, m.end, pick.paper.key + locator + close)
    var to = at + pick.paper.key.length + locator.length + (page || m.closed ? 0 : close.length)
    if (page && /^\s*,/.test(after)) to = at + pick.paper.key.length
    // Its page to be written: the cursor may stand in it until it leaves.
    if (page) editor.openCite = editor.text.lastIndexOf("[", at)
    editor.setCursor(to, true)
    root.used("cite", page ? "page" : "key")
    root.mentionUsed("@" + pick.paper.key)
  }
  // A citation followed (Alt+Enter, or a click): the key the cursor or the
  // click is on, its PDF opened here at the page the citation names, else
  // the paper shown in Zotero.
  // A citation's paper from where no line is under the cursor (the note
  // beside, BesideSheet.follow; 2026-12-09): its PDF, else its notes, else
  // Zotero, as followCite.
  function followCiteKey(key) {
    if (root.cites === null) { root.loadCites(); root.showHint("reading the library…"); return }
    var p = root.citeIndex[key]
    if (!p) { root.showHint("no paper has the key “" + key + "”"); return }
    if (p.state === "here" && p.path) { root.used("cite", "open"); root.openPdf(p.path, null); return }
    if (!p.select) {
      if (p.note) { root.openFile(p.note, false); return }
      root.showHint((p.label || p.key) + " · " + (p.say || "no PDF here"))
      return
    }
    Qt.openUrlExternally(p.select)
    root.showHint((p.label || p.key) + " · " + (p.say || "shown in Zotero") + " · shown in Zotero")
    root.used("cite", "zotero")
  }
  function followCite(l, col) {
    var r = editor.rows[root.lineIndexAt(editor.cursorPosition)]
    var c = col !== undefined ? col : r ? editor.cursorPosition - r.start - r.prefixLen : -1
    var k = Cites.keyAt(l, c)
    if (root.cites === null) { root.loadCites(); root.showHint("reading the library…"); return }
    var p = root.citeIndex[k.key]
    if (!p) { root.showHint("no paper has the key “" + k.key + "” · type [@ to pick one"); return }
    var page = r ? Cites.pageOf(r.body, l, k) : 0
    if (p.state === "here" && p.path) {
      root.used("cite", "open")
      root.openPdf(p.path, page > 0 ? { page: page } : null)
      return
    }
    // A bibliography's paper with no PDF here (no Zotero item): its
    // reading notes if it has some, else only said.
    if (!p.select) {
      if (p.note) { root.openFile(p.note, false); return }
      root.showHint((p.label || p.key) + " · " + (p.say || "no PDF here"))
      return
    }
    Qt.openUrlExternally(p.select)
    root.showHint((p.label || p.key) + " · " + (p.say || "shown in Zotero") + " · shown in Zotero")
    root.used("cite", "zotero")
  }
  // ------------------------------------------------- peek and beside
  //
  // Pedro's pick on the canvas (2026-12-06, 1A + 2A + 3A;
  // docs/explorations/peek-beside): a click or Alt+Enter on a citation or a
  // link opens a card under its line, the peek, saying what it is. From it
  // Enter opens it here, in the note's place (as a click did until then,
  // Back returns), Shift+Enter beside the note, a second sheet in the
  // middle. Alt+Enter twice, or Ctrl and a click, opens it here straight
  // away; Alt+Shift+Enter beside straight away. A web address and a
  // heading of this note open as before, with no card.
  property var peek: null              // { kind: "paper"|"note"|"pdf", link, line, at, paper, rel, page, name, heading }
  property real peekScroll: 0
  property string peekText: ""         // a note's first lines, for its card
  property var peekMarks: []           // a paper's marks from its reading notes, [{ page, text }]
  property var peekTags: []            // the #tags a note is under
  // What a link leads to, for a card or the sheet beside; null when it is
  // nothing to show (a web address, this note's heading, a missing note:
  // following it says why).
  // `col` and `line`: where a click landed, the key it hit (2026-12-09: a
  // click on @b in `[@a; @b]` peeked @a, the cursor never inside a citation).
  function linkTarget(l, col, line) {
    if (l.kind === "cite") {
      var r = editor.rows[line !== undefined ? line : root.lineIndexAt(editor.cursorPosition)]
      var c = col !== undefined ? col : r ? editor.cursorPosition - r.start - r.prefixLen : -1
      var k = Cites.keyAt(l, c)
      if (root.cites === null) { root.loadCites(); root.showHint("reading the library…"); return { wait: true } }
      var p = root.citeIndex[k.key]
      if (!p) { root.showHint("no paper has the key “" + k.key + "” · type [@ to pick one"); return { wait: true } }
      return { kind: "paper", paper: p, key: p.key, rel: p.state === "here" && p.path ? p.path : "",
               page: r ? Cites.pageOf(r.body, l, k) : 0, name: p.label || p.key }
    }
    if (l.url || l.target === "" || root.vaultIndex === null) return null
    var rel = Links.resolve(root.vaultIndex, l.target, root.noteRel, l.kind !== "md")
    if (rel === "") return null
    // A paper's PDF or its reading notes peek as the paper (2026-12-06,
    // Pedro, a [[reading note]] peeked as its raw marks).
    var pp = root.paperOfRel(rel)
    if (/\.pdf$/i.test(rel)) {
      var pm = /^page=(\d+)$/.exec(l.heading)
      if (pp) return { kind: "paper", paper: pp, key: pp.key, rel: rel, page: pm ? parseInt(pm[1]) : 0, name: pp.label || pp.key }
      return { kind: "pdf", rel: rel, page: pm ? parseInt(pm[1]) : 0, name: Links.baseOf(rel).replace(/\.pdf$/i, "") }
    }
    if (/\.md$/i.test(rel)) {
      if (pp) return { kind: "paper", paper: pp, key: pp.key, rel: pp.state === "here" && pp.path ? pp.path : "", page: 0,
                       name: pp.label || pp.key, note: rel }
      return { kind: "note", rel: rel, heading: l.heading || "", name: Links.baseOf(rel).replace(/\.md$/i, "") }
    }
    return null
  }
  // The paper whose PDF (here, in the vault) or reading note this is.
  function paperOfRel(rel) {
    if (root.cites === null) { root.loadCites(); return null }
    for (var i = 0; i < root.cites.length; i++) {
      var p = root.cites[i]
      if ((p.note && p.note === rel) || (p.path && p.path === rel)) return p
    }
    return null
  }
  function absPath(rel) { return !rel ? "" : Links.isAbs(rel) || !svc.configured ? rel : svc.config.vault + "/" + rel }
  function sameLink(a, b) { return !!a && !!b && a.at === b.at && a.end === b.end && a.kind === b.kind }
  // A click (`how`: where it landed, Ctrl held) or Alt+Enter on a link.
  function peekOrFollow(l, how) {
    how = how || {}
    var line = root.lineIndexAt(editor.cursorPosition)
    if (how.ctrl) {
      root.peek = null
      // Ctrl+click, as in a browser: straight to a tab, a note's as a
      // paper's (2026-12-07); a web address or a heading here followed.
      var ct = root.linkTarget(l, l.col, how.pos !== undefined ? root.lineIndexAt(how.pos) : undefined)
      if (ct && ct.wait) return
      if (ct && ct.rel && !root.shownHere(ct.rel)) { ct.link = l; root.used("tab", "ctrl-click"); root.openBeside(ct); return }
      root.followLink(l)
      return
    }
    // The card already open on it: again opens it here.
    if (root.peek && root.peek.line === line && root.sameLink(root.peek.link, l)) { root.peekGo(false); return }
    var t = root.linkTarget(l, l.col)
    if (t && t.wait) return
    if (!t) { root.peek = null; root.followLink(l); return }
    t.link = l
    t.line = line
    t.at = editor.cursorPosition
    root.peekText = ""
    root.peekMarks = []
    root.peekTags = []
    root.peekScroll = 0
    root.peek = t
    root.used("peek", t.kind)
  }
  // Alt+Shift+Enter: beside, with no card first.
  function followBeside() {
    var l = editor.linkAtCursor()
    if (!l) { root.showHint("no link here"); return }
    var t = root.linkTarget(l)
    if (t && t.wait) return
    if (!t) { root.showHint(l.url ? "a web address opens in the browser, not beside" : "nothing to open beside"); return }
    t.link = l
    root.openBeside(t)
  }
  function peekGo(beside) {
    var t = root.peek
    if (!t) return
    root.peek = null
    // A paper with its PDF here opens as a tab, always (2026-12-06, Pedro:
    // "open here seems unnecessary").
    if (t.kind === "paper" && t.rel !== "") beside = true
    root.used("peek", beside ? "beside" : "here")
    if (beside) root.openBeside(t)
    else {
      if (t.kind === "paper" && t.rel !== "") root.openPdf(t.rel, t.page > 0 ? { page: t.page } : null)
      else root.followLink(t.link)
    }
  }
  // The card's own keys, ahead of the note's: anything else closes it and
  // goes on to the note (typing on closes it as it types).
  // From a citation's card, F2 or its word: the citation written out to edit.
  function peekEditCite() {
    var t = root.peek
    root.peek = null
    if (t && t.link) editor.editCite(t.line, t.link.at)
  }
  // A citation switched between its two forms (2026-12-09): "(Gero 1996)",
  // `[@key]`, and "Gero (1996)" in the text, `@key`; its page kept, as
  // `[@key, p. 3]` and `@key [p. 3]`. Only one of a single paper with no
  // words around it ("see") can be read in the text.
  function citeForm(line, l) {
    var r = editor.rows[line]
    if (!r || !l || l.kind !== "cite") { root.showHint("no citation here"); return false }
    var base = r.start + r.prefixLen, body = r.body, key = l.keys[0].key, put = ""
    if (l.narrative) put = "[@" + key + (l.locator ? ", " + l.locator : "") + "]"
    else {
      if (l.keys.length > 1) { root.showHint("a citation of several papers stays in brackets"); return false }
      var before = body.substring(l.at + 1, l.keys[0].mark).trim()
      var after = body.substring(l.keys[0].end, l.end - 1).replace(/^\s*,\s*/, "").trim()
      if (before !== "" && before !== "-") { root.showHint("“" + before + "” before it: it stays in brackets"); return false }
      // In the text a key is a citation only if the library has it: an
      // unknown one would become a word, and stay one.
      if (root.cites === null) { root.loadCites(); root.showHint("reading the library…"); return false }
      if (!root.citeIndex[key]) { root.showHint("no paper has " + key + ": it stays in brackets"); return false }
      put = "@" + key + (after !== "" ? " [" + after + "]" : "")
      // Against a word ("foo[@key]") it would be an address: a space first.
      if (new RegExp("[" + Cites.WORD + "@\\\\\\[\\-]").test(body.charAt(l.at - 1))) put = " " + put
    }
    editor.snapshot(true)
    editor.replace(base + l.at, base + l.end, put)
    editor.setCursor(base + l.at + put.length, true)
    root.used("cite", l.narrative ? "form-brackets" : "form-text")
    root.showHint(l.narrative ? "in brackets now" : "in the text now")
    return true
  }
  function citeFormAtCursor() {
    var l = editor.linkAtCursor()
    if (!l || l.kind !== "cite") { root.showHint("no citation here"); return }
    root.citeForm(root.lineIndexAt(editor.cursorPosition), l)
  }
  function peekCiteForm() {
    var t = root.peek
    root.peek = null
    if (t && t.link) root.citeForm(t.line, t.link)
  }
  function peekKey(event) {
    if (!root.peek) return false
    if (Sc.hit(event, "citeForm") && root.peek.link && root.peek.link.kind === "cite") { root.peekCiteForm(); return true }
    if (Sc.hit(event, "peekBeside")) { root.peekGo(true); return true }
    if (Sc.hit(event, "peekHere")) { root.peekGo(false); return true }
    if (Sc.hit(event, "peekUp")) { root.peekScroll = Math.max(0, root.peekScroll - root.sp(40)); return true }
    if (Sc.hit(event, "peekDown")) { root.peekScroll = Math.min(peekCard.scrollMax, root.peekScroll + root.sp(40)); return true }
    if (Sc.hit(event, "peekClose")) { root.peek = null; return true }
    if (Sc.hit(event, "citeEdit") && root.peek.link && root.peek.link.kind === "cite") { root.peekEditCite(); return true }
    var mod = event.key === Qt.Key_Shift || event.key === Qt.Key_Control || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta
    if (!mod) root.peek = null
    return false
  }
  // How often the note cites a paper, said on its card.
  function citedHere(key) {
    if (!key) return 0
    var re = new RegExp("@" + key.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "(?=[\\],;\\s]|$)", "g")
    return (editor.text.match(re) || []).length
  }
  FileView {
    id: peekFile
    // A note's own words; a paper's, its reading notes' marks.
    path: !root.peek || !svc.configured ? ""
      : root.peek.kind === "note" ? svc.config.vault + "/" + root.peek.rel
      : root.peek.kind === "paper" && (root.peek.note || root.peek.paper.note) ? svc.config.vault + "/" + (root.peek.note || root.peek.paper.note) : ""
    printErrors: false
    onLoaded: {
      var v = root.peekRead(text())
      root.peekText = v.text
      root.peekMarks = v.marks
      root.peekTags = v.tags
    }
  }
  // A note as its card shows it (1A): its marks, "p. 5 · ten acoustic
  // stressors…", when it holds a paper's (a quote and where it is from,
  // `> words — [[paper.pdf#page=5|p. 5]]`); any other lines as words, a
  // heading a bold line at the card's size. Its first heading and a line
  // of #tags alone go: the card's head and its facts say them.
  function peekRead(t) {
    var s = String(t || "").replace(/^---\n[\s\S]*?\n---\n/, "")
    var blocks = s.split(/\n[ \t]*\n/)
    var marks = [], rest = [], tags = []
    for (var i = 0; i < blocks.length && rest.length < 24; i++) {
      var b = blocks[i].replace(/^\n+|\s+$/g, "")
      if (b === "") continue
      if (rest.length === 0 && marks.length === 0) {
        var h = /^#\s+(.+)\n*/.exec(b)
        if (h) { b = b.substring(h[0].length); if (b === "") continue }
      }
      if (/^(#[\w\/-]+[ \t]*)+$/.test(b)) { b.split(/\s+/).forEach(function (x) { if (x) tags.push(x.substring(1)) }); continue }
      var lines = b.split("\n")
      if (lines.every(function (x) { return /^>/.test(x) })) {
        var q = lines.map(function (x) { return x.replace(/^>\s?/, "") }).join(" ")
        var src = /^(.*)\s[\u2014\u2013-]\s+(\[\[[^\]\n]*\]\].*)$/.exec(q)
        if (src) {
          var pg = /\|\s*(p\.\s*\d+)\s*\]\]/.exec(src[2]) || /#page=(\d+)/.exec(src[2])
          marks.push({ page: !pg ? "" : /^p/.test(pg[1]) ? pg[1] : "p. " + pg[1], text: root.peekPlain(src[1]).trim() })
          continue
        }
      }
      rest.push(lines.map(function (x) {
        var hm = /^#{1,6}\s+(.+?)\s*#*$/.exec(x)
        return hm ? "**" + root.peekPlain(hm[1]) + "**" : root.peekPlain(x)
      }).join("  \n"))
    }
    return { marks: marks, tags: tags, text: rest.join("\n\n") }
  }
  // A line's words: peekClean's, a web link as its words, a citation as
  // it reads.
  function peekPlain(line) {
    return root.peekClean(String(line))
      .replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1")
      .replace(/\[([^\[\]\n]*@[^\[\]\n]*)\]/g, function (m, x) {
        return "(" + x.replace(/-?@([\w:.#$%&+?<>~\/-]*\w)/g, function (m2, k) { var p = root.citeIndex[k]; return p ? p.label : k }) + ")"
      })
  }
  // A note's words as the card shows them (2026-12-06, Pedro: the card
  // showed raw [[path|p. 5]] links and ^ids): a link as its words, an
  // embed and a block's id left out.
  function peekClean(t) {
    return t.replace(/!\[\[[^\]\n]*\]\]/g, "")
            .replace(/\[\[([^\]|\n]*)\|([^\]\n]*)\]\]/g, "$2")
            .replace(/\[\[([^\]#\n]*)(#[^\]\n]*)?\]\]/g, function (m, a) { return Links.baseOf(a.trim()).replace(/\.md$/i, "") })
            .replace(/[ \t]+\^[A-Za-z0-9-]+[ \t]*$/gm, "")
  }
  // A note's words without its front matter, the first `n` lines.
  function firstLines(t, n) {
    var s = String(t || "").replace(/^---\n[\s\S]*?\n---\n/, "")
    return s.split("\n").slice(0, n).join("\n")
  }

  // The sheet beside the note (2A): a paper or a note in a second sheet in
  // the middle, the note kept where it is. A fourth pane that is there only
  // while open: sidebar · note · beside · agent; Alt+←/→ move into it and
  // out, Esc in it closes it, the keys back in the note. Opening and
  // closing it is not a step for Back, as a side pane's is not.
  property var beside: null            // { kind: "pdf"|"note", rel, name, page, heading }
  property string besideText: ""
  readonly property bool besideOn: root.beside !== null && root.centerView === "note" && !root.pdfShown && !root.exportOpen && !root.pad
  readonly property int besideGap: root.alongside ? 0 : root.sp(14)
  readonly property var besidePlace: {
    if (!root.besideOn) return null
    // As tabs (below): the sheet in the shared pane, at its own width.
    if (root.tabsPane) {
      var tp = root.tabsPane, tw = Math.min(tp.width, root.beside.kind === "pdf" ? root.pdfFor : root.sheetFor)
      return { alone: true, tabs: true, x: tp.x + Math.round((tp.width - tw) / 2), width: tw }
    }
    var left = root.edge + root.sideSpace, right = content.width - root.edge - root.rightSpace
    var room = right - left, gap = root.besideGap
    var want = root.beside.kind === "pdf" ? root.pdfFor : root.sheetFor
    var noteW = root.sheetFor, bw = want
    if (room < noteW + gap + bw) {
      noteW = Math.min(root.sheetFor, Math.max(root.sp(380), Math.round(room * 0.46)))
      bw = room - noteW - gap
    }
    // Too narrow for both: one at a time, the one with the keys shown.
    if (bw < root.sp(320)) {
      var w = Math.min(room, root.beside.kind === "pdf" ? root.pdfFor : root.sheetFor)
      return { alone: true, x: left + Math.round((room - w) / 2), width: w }
    }
    // The edge between them dragged (2026-12-07, the review): the two
    // fill the room, the note as wide as the hand left it.
    var hand = root.besideLive > 0 ? root.besideLive : root.besideKept
    if (hand > 0) {
      noteW = Math.round(Math.max(root.sp(380), Math.min(hand, room - gap - root.sp(400))))
      return { alone: false, noteX: left, noteW: noteW, x: left + noteW + gap, width: room - noteW - gap, dragged: true }
    }
    var x0 = left + Math.round((room - noteW - gap - bw) / 2)
    return { alone: false, noteX: x0, noteW: noteW, x: x0 + noteW + gap, width: bw }
  }
  // The note's width beside a sheet, by hand: while dragged, and as kept
  // for this screen (pane-widths.json, "beside").
  property int besideLive: 0
  readonly property int besideKept: {
    var s = root.paneWidths[root.paneScreen]
    return s && s.beside && s.beside.note > 0 ? s.beside.note : 0
  }
  function dragBeside(x) {
    var bp = root.besidePlace
    if (!bp || bp.alone) return
    root.besideLive = Math.max(1, Math.round(x - (root.edge + root.sideSpace)))
  }
  function endBesideDrag() {
    if (root.besideLive <= 0) return
    root.used("beside", "drag")
    var w = root.besidePlace ? root.besidePlace.noteW : root.besideLive
    root.keepBeside(w)
    root.besideLive = 0
  }
  function keepBeside(w) {
    var all = JSON.parse(JSON.stringify(root.paneWidths))
    var scr = all[root.paneScreen] = all[root.paneScreen] || {}
    if (w > 0) scr.beside = { note: Math.round(w) }
    else delete scr.beside
    root.paneWidths = all
    paneWidthsFile.setText(JSON.stringify(all, null, 1) + "\n")
  }

  // ------------------------------------------------------------ tabs
  //
  // (2026-12-06, Pedro: "something like a tab system whenever I want to
  // have the chat open"; 2026-12-07, after the review, always.) Each sheet
  // beside the note is a tab, the note's the first. Where the note, the
  // sheet and the chat fit side by side at reading widths (a big screen)
  // the tabs stand over them side by side; where they do not (the laptop)
  // the note and the sheets share one pane and one tab is shown. Which of
  // the two is decided as if the chat were open, so opening or closing it
  // (Ctrl+3) never rearranges the middle. Alt+←/→ go note → sheet → chat;
  // the keys' tab is the one shown, and it stays shown while the keys are
  // in the chat.
  readonly property bool tabsOn: {
    if (!root.besideOn || root.wideOpen) return false
    if (root.paneAlone) return true
    var left = root.edge + root.sideSpace, view = content.width - root.edge - left
    var room = view - root.marginWidth - root.marginGap, gap = root.besideGap
    var want = root.beside.kind === "pdf" ? root.pdfFor : root.sheetFor
    var noteW = root.sheetFor, bw = want
    if (room < noteW + gap + bw) {
      noteW = Math.min(root.sheetFor, Math.max(root.sp(380), Math.round(room * 0.46)))
      bw = room - noteW - gap
    }
    // A note's reading width, and a paper's (its text still about 11 px).
    return noteW < root.sp(520) || bw < root.sp(root.beside.kind === "pdf" ? 600 : 520)
  }
  readonly property bool tabsBar: root.besideOn && !root.wideOpen
  readonly property int tabsH: root.tabsBar ? root.sp(34) : 0
  // The middle of the note's head, for the heads beside it to sit on.
  readonly property real headMid: sheet.y + sheet.contentTopInset + header.height / 2
  // Where the tab bar stands: over the shared pane, or over the note and
  // the sheet side by side.
  readonly property var tabsSpan: {
    if (root.tabsPane) return root.tabsPane
    var bp = root.besidePlace
    if (!root.tabsBar || !bp || bp.alone) return null
    return { x: bp.noteX, width: bp.x + bp.width - bp.noteX }
  }
  // The pane the note and the sheets share, left of the chat.
  readonly property var tabsPane: {
    if (!root.tabsOn) return null
    var left = root.edge + root.sideSpace
    return { x: left, width: content.width - root.edge - root.rightSpace - left }
  }
  readonly property string tabsFront: root.tabsOn && besideSheet.front ? "beside" : "middle"
  // The tabs, in order: the note, then each sheet beside.
  readonly property var tabsList: {
    var out = [{ id: "middle", name: root.noteLabel }]
    for (var i = 0; i < root.besides.length; i++) out.push({ id: root.besides[i].rel, name: root.besides[i].name, sheet: true })
    return out
  }
  function tabShown(t) {
    if (!t.sheet) return !root.tabsOn || root.tabsFront === "middle"
    return !!root.beside && root.beside.rel === t.id && (!root.tabsOn || root.tabsFront === "beside")
  }

  // The chat follows the tab (2026-12-06, Pedro: "now we can make the
  // chat change modes if we are between note and paper"): on a paper's tab
  // the paper's own chat (as the paper in the middle has), on the note's
  // the one chat. Each keeps what was being written in it.
  // Side by side (a big screen) the same (2026-12-07, the review: the same
  // Alt+→ gave a different chat on each screen): the one of the sheet the
  // keys were last in.
  property string readingSide: "middle"
  readonly property string chatSide: root.tabsOn ? root.tabsFront : root.besideOn ? root.readingSide : "middle"
  // What is being written in each chat stays with it (2026-12-07: a
  // question typed in a paper's chat showed in the day's after Ctrl+|):
  // whichever way the chat changes, its box is swapped once it settles.
  property var chatDrafts: ({})
  readonly property string chatKey: root.noteRoom ? "room:" + root.roomRel : "day"
  property string chatKeyWas: "day"
  onChatKeyChanged: Qt.callLater(root.swapDraft)
  function swapDraft() {
    if (root.chatKey === root.chatKeyWas) return
    if (!dayPane) { root.chatKeyWas = root.chatKey; return }
    var f = dayPane.dayFieldRef
    var d = Object.assign({}, root.chatDrafts)
    d[root.chatKeyWas] = f.text
    f.text = d[root.chatKey] || ""
    f.cursorPosition = f.text.length
    root.chatDrafts = d
    root.chatKeyWas = root.chatKey
    if (root.chatKey !== "day" && f.text !== "" && root.paper.besideOn) root.paper.listing = false
  }
  function chatFollowTab() {
    if (!root.besideOn && root.readingSide === "beside") root.readingSide = "middle"
    if (!root.dayOpen || !dayPane) return
    var b = root.beside
    var paperTab = root.chatSide === "beside" && !!b && b.kind === "pdf"
    var ours = root.besides.some(function (x) { return x.rel === root.paneHeld })
    var want = paperTab ? b.rel : ""
    var now = root.noteRoom && ours ? root.paneHeld : root.noteRoom ? null : ""
    if (now === null || now === want) return          // a chat chosen otherwise: left as it is
    if (now !== "" && root.paper.besideOn) root.paper.stash()
    if (paperTab) {
      root.paneTo(true)
      root.paneHeld = want
      root.paneSubject = want
    } else {
      root.paneTo(false)
    }
    // A paper's tab opens its chat on its marks the first time (2026-12-06,
    // Pedro's pick: "Marks list in the paper's chat"), then where it was
    // left (Paper.qml, seen); on the words left in its box when there are
    // some (swapDraft).
    if (root.here === "right") Qt.callLater(function () { root.dayKeysItem().forceActiveFocus() })
  }
  // The chat of a paper on its tab, from the paper itself (a question
  // marked, Enter on a mark): the pane opened and held to it.
  function openPaperChat(rel) {
    if (root.paper.besideOn && root.paneHeld === rel) return
    if (!root.dayOpen || root.rightView !== "day") root.openRoom("", false)
    root.paneHeld = rel
    root.paneTo(true)
    root.paneSubject = rel
  }
  onTabsFrontChanged: Qt.callLater(root.chatFollowTab)
  onChatSideChanged: Qt.callLater(root.chatFollowTab)
  onBesideChanged: Qt.callLater(root.chatFollowTab)
  onTabsOnChanged: Qt.callLater(root.chatFollowTab)
  onDayOpenChanged: Qt.callLater(root.chatFollowTab)

  readonly property bool besideKeys: !!besideSheetRef && besideSheetRef.hasKeys
  readonly property Item besideSheetRef: besideSheet
  function openBeside(t) {
    if (t.kind === "paper" && t.rel === "") {
      // Only in Zotero: there is nothing here to put beside.
      root.followLink(t.link)
      root.showHint((t.name || "the paper") + " has no PDF here · shown in Zotero instead")
      return
    }
    var kind = t.kind === "note" ? "note" : "pdf"
    // Each sheet opened beside is a tab (2026-12-06, Pedro: "I tried to open
    // a second paper and nothing happens"): a new one is added and shown,
    // one already open shown again, where it was.
    root.keepBesidePage()
    var have = root.besides.filter(function (x) { return x.rel === t.rel })[0]
    var b = have ? (t.page ? Object.assign({}, have, { page: t.page }) : have)
      : { kind: kind, rel: t.rel, name: t.name, page: t.page || 0, heading: t.heading || "" }
    if (have) root.besides = root.besides.map(function (x) { return x.rel === b.rel ? b : x })
    else root.besides = root.besides.concat([b])
    // The same note shown again keeps its words: its file is not read
    // again (the same path), so they would stay "…".
    if (!root.beside || root.beside.rel !== b.rel) root.besideText = ""
    root.beside = b
    root.used("beside", kind)
    // As tabs the note's tab hides it: the keys go to it, so it shows.
    if (root.tabsOn) Qt.callLater(function () { if (root.besideSheetRef) root.besideSheetRef.takeKeys() })
    else root.showHint(b.name + " in a tab · " + root.keyName("paneRight") + " moves in")
  }
  property var besides: []             // the sheets opened beside, as tabs: [{ kind, rel, name, page, heading }]
  // The page the shown sheet is at, kept in its tab for when it is shown again.
  function keepBesidePage() {
    var b = root.beside
    if (!b || b.kind !== "pdf" || !root.besideSheetRef) return
    var pg = root.besideSheetRef.currentPage()
    if (pg <= 0) return
    root.besides = root.besides.map(function (x) { return x.rel === b.rel ? Object.assign({}, x, { page: pg }) : x })
  }
  // Ctrl+Tab / Ctrl+Shift+Tab: the next tab or the one before, round, the
  // keys in it. From the chat or the sidebar, on from the tab shown.
  function cycleTab(d) {
    var list = root.tabsList
    if (list.length < 2) { root.showHint("one tab open · " + root.keyName("paneRight") + " moves between panes"); return }
    // The tabs are the note's: over the dashboard, a PDF or a sheet they
    // are hidden, and the keys would go into a sheet not shown.
    if (!root.besideOn) { root.showHint("the tabs show with the note"); return }
    var cur = root.here === "beside" && root.beside ? root.beside.rel
      : root.here === "center" ? "middle"
      : root.chatSide === "beside" && root.beside ? root.beside.rel : "middle"
    var i = 0
    for (var k = 0; k < list.length; k++) if (list[k].id === cur) i = k
    var to = list[(i + d + list.length) % list.length]
    root.used("tab", d > 0 ? "next" : "prev")
    if (to.id === "middle") root.focusCenter()
    else root.showBeside(to.id, true)
  }
  // Show one of the tabs beside (its keys with it when `keys`).
  function showBeside(rel, keys) {
    var b = root.besides.filter(function (x) { return x.rel === rel })[0]
    if (!b) return
    if (!root.beside || root.beside.rel !== rel) {
      root.keepBesidePage()
      b = root.besides.filter(function (x) { return x.rel === rel })[0]
      root.besideText = ""
      root.beside = b
    }
    if (keys) Qt.callLater(function () { if (root.besideSheetRef) root.besideSheetRef.takeKeys() })
  }
  // The shown tab gone from the list: the one after it shown, else before.
  function dropBeside() {
    var b = root.beside
    if (!b) return null
    var i = -1
    for (var k = 0; k < root.besides.length; k++) if (root.besides[k].rel === b.rel) i = k
    var rest = root.besides.filter(function (x) { return x.rel !== b.rel })
    root.letGoTab(b.rel)
    root.besides = rest
    var next = rest.length === 0 ? null : rest[Math.min(Math.max(i, 0), rest.length - 1)]
    root.besideText = ""
    root.beside = next
    return next
  }
  // A paper's tab closed with its chat in the pane: the pane back to the
  // day's, so it follows the tabs again (held to a tab gone, chatFollowTab
  // took it for a chat chosen by hand and stopped following).
  function letGoTab(rel) {
    if (root.paneHeld === "" || root.paneHeld !== rel) return
    if (root.paper.besideOn) root.paper.stash()
    root.paneHeld = ""
    if (root.noteRoom) root.paneTo(false)
  }
  // A tab closed is a step in Back's history (2026-12-07, the review: Esc
  // closed a tab and nothing brought it back): Back opens it again, at its
  // page.
  function closeBeside(rel) {
    if (rel && (!root.beside || root.beside.rel !== rel)) {
      var other = root.besides.filter(function (x) { return x.rel === rel })[0]
      if (!other) return
      root.noteClosed(other)
      root.letGoTab(rel)
      root.besides = root.besides.filter(function (x) { return x.rel !== rel })
      root.used("beside", "close")
      return
    }
    if (!root.beside) return
    var had = root.besideKeys
    root.keepBesidePage()
    root.noteClosed(root.besides.filter(function (x) { return x.rel === root.beside.rel })[0] || root.beside)
    var next = root.dropBeside()
    root.used("beside", "close")
    if (had && next) Qt.callLater(function () { if (root.besideSheetRef) root.besideSheetRef.takeKeys() })
    else if (had) Qt.callLater(root.focusCenter)
    if (root.closeHints < 3) {
      root.closeHints++
      Qt.callLater(function () { root.showHint(root.keyName("linkBack") + " opens it again") })
    }
  }
  function noteClosed(b) {
    var step = { beside: { kind: b.kind, rel: b.rel, name: b.name, page: b.page || 0, heading: b.heading || "" } }
    var last = root.backStack[root.backStack.length - 1]
    if (!last || !root.samePlace(last, step)) root.backStack = root.backStack.concat([step]).slice(-50)
    root.foreStack = []
  }
  // Esc in a sheet beside: out one level, to the note (its tab shown); the
  // sheet stays open as its tab. Closing is the tab's ×, or Ctrl+W.
  function besideOut() {
    root.used("beside", "out")
    root.focusCenter()
  }

  // ------------------------------------------------- in a tab, from anywhere
  //
  // One rule for every list and link (2026-12-07, Pedro, of the sidebar's
  // project: "there is no way to open in a different tab"): Enter or a
  // click opens it here, in the note's place (Back returns); Alt+Enter,
  // Ctrl+click or a middle click opens it in a tab, the note kept. In the
  // note Alt+Enter on a link shows its card first, and again opens the tab.
  // A note in a tab is written in once Enter (or a double click) swaps it
  // with the note: the note goes to its tab, so every tab can be written in.
  readonly property string dailyDir: svc.configured ? String(svc.config.daily.dir).replace(/^\/+|\/+$/g, "") : ""
  // The day a vault path is the note of, else "".
  function dayOfRel(rel) {
    var stem = String(rel || "").replace(/^.*\//, "").replace(/\.md$/i, "")
    return root.dailyDir !== "" && rel === root.dailyDir + "/" + stem + ".md" && Days.parse(stem, svc.dailyFormat()) ? stem : ""
  }
  function dayRel(stem) { return stem && root.dailyDir !== "" ? root.dailyDir + "/" + stem + ".md" : "" }
  // What a tab of this path is: a paper (at `pageNo`, from 1) or a note (at
  // `heading`); null for anything else.
  function tabOf(rel, heading, pageNo) {
    if (!rel) return null
    if (/\.pdf$/i.test(rel)) {
      var p = root.cites ? root.paperOfRel(rel) : null
      return { kind: "paper", rel: rel, name: p && p.label ? p.label : root.fileName(rel), page: pageNo || 0 }
    }
    if (!/\.md$/i.test(rel)) return null
    var day = root.dayOfRel(rel)
    return { kind: "note", rel: rel, name: day !== "" ? Days.longLabel(day, svc.dailyFormat()) : root.fileName(rel), heading: heading || "" }
  }
  // Whether this path is what the note's own tab shows.
  function shownHere(rel) {
    return root.pdfRel !== "" ? rel === root.pdfRel : !root.dashOpen && rel === root.noteRel
  }
  // Said under the page the first few times a list's row opens here, once
  // Back's own hints are said, until a row has been opened in a tab.
  property int tabHints: 0
  property bool tabTried: false
  function teachTab() {
    if (root.tabTried || root.tabHints >= 3 || root.backHints < 3) return
    root.tabHints++
    Qt.callLater(function () { root.showHint(root.keyName("openTab") + " or " + Sc.ctrlClick() + " opens it in a tab, the note kept") })
  }
  // A path opened here that is already open in a tab (Pedro, 2026-12-09:
  // "switch to the tab"): that tab shown, the keys in it, not a second copy
  // in the note's place, and at the place asked for (`at`: a paper's
  // { page (from 1), flash, mark }, a note's { heading, block, line, words };
  // what the note's place was set to land on for it goes to the tab too).
  // Not on the way Back (it puts the note's place back as it was). Over a
  // PDF in the middle a paper opens there, as ever (the tabs do not show);
  // a note leaves the PDF for the note under it and its tab, a step back.
  function toTab(rel, at) {
    if (!rel || root.travelling) return false
    var paper = /\.pdf$/i.test(rel)
    if (paper && root.pdfRel !== "") return false
    var b = root.besides.filter(function (x) { return x.rel === rel })[0]
    // Also in the note's place (a day stepped to): landed on there.
    if (!b || root.shownHere(rel)) return false
    var want = Object.assign({}, at || {})
    if (!paper) {
      var pl = root.pendingLink
      if (pl && pl.at === undefined && !want.heading && !want.block) { want.heading = pl.heading || ""; want.block = pl.block || "" }
      if (want.line === undefined && root.pendingLine > 0) { want.line = root.pendingLine; want.words = root.pendingWords }
      root.pendingLink = null
      root.pendingLine = -1
      root.pendingWords = ""
    }
    if (root.pdfRel !== "") { root.remember(); root.middleMoves(); if (pdfPane) pdfPane.keep(); root.pdfRel = "" }
    root.used("tab", "again")
    root.showNote()
    var upd = paper ? (want.page > 0 ? { page: want.page } : null) : want.heading ? { heading: want.heading } : null
    if (upd) {
      root.keepBesidePage()
      b = Object.assign({}, root.besides.filter(function (x) { return x.rel === rel })[0], upd)
      root.besides = root.besides.map(function (x) { return x.rel === rel ? b : x })
      if (root.beside && root.beside.rel === rel) root.beside = b
    }
    root.showBeside(rel, true)
    if (root.besideSheetRef) root.besideSheetRef.landAt(rel, want)
    root.showHint(b.name + " is open in a tab")
    return true
  }
  function openInTab(rel, heading, pageNo) {
    if (rel && rel.indexOf("zotero:") === 0) return root.openPdf(rel)
    var t = root.tabOf(rel, heading, pageNo)
    if (!t) { root.showHint("this opens here only · " + root.keyName("listOpen")); return false }
    root.used("tab", t.kind)
    root.tabTried = true
    // Already the note's own tab: that tab shown, not the same twice.
    if (root.shownHere(rel)) {
      root.focusCenter()
      root.showHint(t.name + " is open here already")
      return true
    }
    root.openBeside(t)
    return true
  }
  // A path opened here, in the note's place: a paper, a day, a note (the
  // landing, as a link's, at `heading`).
  function openRelHere(rel, heading) {
    if (/\.pdf$/i.test(rel)) { root.openPdf(rel); return }
    if (root.toTab(rel, { heading: heading || "" })) return
    var stem = root.dayOfRel(rel)
    root.pendingLink = { heading: heading || "", block: "" }
    if (stem !== "") { if (stem === svc.noteDate && root.pdfRel === "") root.landOnLink(); else root.openNote(stem) }
    else if (rel === svc.filePath && root.pdfRel === "") root.landOnLink()
    else root.openFile(rel, svc.agentRoot !== "" && rel.indexOf(svc.agentRoot + "/") === 0)
    root.showNote()
  }
  // Enter in a note's tab: it swaps places with the note, to be written in;
  // what the note's tab had (a note, a day, a paper) takes its tab, where
  // it was. No step in Back's history: nothing was left, both are open.
  function besideWrite() {
    var b = root.beside
    if (!b || b.kind !== "note") return
    var was = root.pdfRel !== "" ? root.tabOf(root.pdfRel, "", pdfPane ? pdfPane.current + 1 : 0)
      : !root.dashOpen && root.noteRel !== "" ? root.tabOf(root.noteRel) : null
    var entry = !was ? null : { kind: was.kind === "paper" ? "pdf" : "note", rel: was.rel, name: was.name, page: was.page || 0, heading: "" }
    root.keepBesidePage()
    // The note's words as written, not as last saved (the save waits a
    // moment; a day not written in yet has no file): saved now, and shown
    // in its tab from the editor while its file is read.
    var words = entry && entry.kind === "note" ? root.firstLines(svc.joinHeader(editor.text), 100000) : ""
    if (entry && entry.kind === "note") root.flush()
    if (entry && !root.besides.some(function (x) { return x.rel === entry.rel })) {
      root.besides = root.besides.map(function (x) { return x.rel === b.rel ? entry : x })
      root.besideText = words
      root.besideOwn = words !== "" ? entry.rel : ""
      root.beside = entry
    } else root.dropBeside()
    root.used("tab", "write")
    root.travelling = true
    if (root.dashOpen) root.toggleDash()
    root.openRelHere(b.rel, b.heading || "")
    root.travelling = false
    Qt.callLater(root.focusCenter)
    root.showHint(b.name + " to write in" + (entry ? " · " + entry.name + " in its tab" : ""))
  }
  FileView {
    id: besideFile
    path: root.beside && root.beside.kind === "note" && svc.configured ? svc.config.vault + "/" + root.beside.rel : ""
    printErrors: false
    onLoaded: {
      // Given from the editor (besideWrite): the file may not hold them yet.
      var own = root.besideOwn !== "" && !!root.beside && root.besideOwn === root.beside.rel && root.besideText !== ""
      root.besideOwn = ""
      if (!own) root.besideText = root.firstLines(text(), 100000)
    }
  }
  property string besideOwn: ""

  // The way back, said (3A): where Back goes, by name, for the header's
  // chip and its list.
  function placeLabel(place) {
    if (!place) return ""
    if (place.beside) return place.beside.name
    if (place.dash) return "the dashboard"
    if (place.pdf) {
      var hit = (root.cites || []).filter(function (p) { return p.path === place.pdf })[0]
      return hit ? hit.label : Links.baseOf(place.pdf).replace(/\.pdf$/i, "")
    }
    if (place.stem !== "") return Days.parse(place.stem, svc.dailyFormat()) ? Days.longLabel(place.stem, svc.dailyFormat()) : place.stem
    return String(place.file || "").replace(/^.*\//, "").replace(/\.md$/i, "")
  }
  readonly property string backLabel: root.backStack.length > 0 ? root.placeLabel(root.backStack[root.backStack.length - 1]) : ""
  // Back goes to today's note: the header's "today" would say it twice.
  readonly property bool backIsToday: {
    var t = root.backStack.length > 0 ? root.backStack[root.backStack.length - 1] : null
    return !!t && !t.beside && !t.dash && !t.pdf && !t.file && t.stem !== "" && t.stem === svc.today
  }
  property int closeHints: 0           // this run: "Back opens it again", the first few tabs closed
  property int backHints: 0            // this run: the hint under the page after a jump, the first few times

  // What the cursor's citation is, said under its line: the paper, or that
  // no paper has the key.
  readonly property var citeHere: {
    var at = editor.cursorPosition, rows = editor.rows, focused = editor.focusedRow, idx = root.citeIndex   // what it reads, named
    if (!svc.ready || root.mention || root.peek || root.pdfRel !== "") return null
    var l = editor.linkAtCursor()
    if (!l || l.kind !== "cite") return null
    var r = editor.rows[root.lineIndexAt(editor.cursorPosition)]
    var k = Cites.keyAt(l, r ? editor.cursorPosition - r.start - r.prefixLen : -1)
    var p = root.citeIndex[k.key] || null
    // Its paper on the strip beside already: nothing to say under the line.
    if (p && p.path && root.beside && root.beside.rel === p.path) return null
    return { key: k.key, paper: p, loading: root.cites === null }
  }

  // Enter puts the project's tag where the `@` was. Shift+Enter starts the
  // class instead — only where the `@` opened the line, since a heading in
  // the middle of a sentence is not what anyone meant.
  function acceptMention(shift, page) {
    var m = root.mention
    if (!m || m.items.length === 0) return
    if (m.cite) { root.acceptCite(!!page, !!shift); return }
    var pr = m.items[root.mentionFocus]
    if (!pr) return
    var to = editor.cursorPosition
    root.mention = null
    if (pr.paper || pr.note) {
      editor.snapshot(true)
      // In the text (Shift+Enter, 2026-12-09): `@key`, read "Gero (1996)".
      var inText = pr.paper && shift
      var put = pr.paper ? (inText ? "@" + pr.paper.key : "[@" + pr.paper.key + (page ? ", p. " : "") + "]") : root.noteLink(pr.rel)
      editor.replace(m.start, to, put)
      if (inText) root.mentionSettled = { start: m.start, query: pr.paper.key }
      if (pr.paper && page && !inText) editor.openCite = m.start
      editor.setCursor(m.start + put.length - (pr.paper && page && !inText ? 1 : 0), true)
      root.used("mention", pr.paper ? (inText ? "cite-text" : page ? "cite-page" : "cite") : "note")
      root.mentionUsed(pr.paper ? "@" + pr.paper.key : pr.rel)
      return
    }
    if (pr.make) {
      root.askProjectName({ start: m.start, end: to, tag: pr.tag, heading: shift && m.atLineStart })
      return
    }
    // A step of its own (2026-11-27): Ctrl+Z gives back what was typed,
    // `@wor`, not the line as it was before it.
    editor.snapshot(true)
    if (shift && m.atLineStart) {
      editor.replace(m.start, to, "# " + (pr.name || pr.tag) + " #" + pr.tag)
      root.used("mention", "class")
    } else {
      editor.replace(m.start, to, "#" + pr.tag + " ")
      root.used(m.sign === "#" ? "tag-suggested" : "mention", "tag")
    }
  }

  function mentionKey(event) {
    if (root.mention && root.mention.cite) return root.citeKey(event)
    if (!root.mention || root.mention.items.length === 0) return false
    // The one row offering a new `#tag` as a project, not yet chosen: ↓
    // chooses it, Esc closes it, and every other key is the note's.
    if (root.mentionFocus < 0) {
      if (Sc.hit(event, "mentionDown")) { root.mentionFocus = 0; return true }
      if (Sc.hit(event, "mentionClose")) { root.mention = null; return true }
      return false
    }
    if (Sc.hit(event, "mentionUp") && root.mention.sign === "#" && root.mention.items.length === 1 && root.mention.items[0].make) {
      root.mentionFocus = -1
      return true
    }
    if (Sc.hit(event, "mentionUp")) { root.mentionFocus = Math.max(0, root.mentionFocus - 1); return true }
    if (Sc.hit(event, "mentionDown")) { root.mentionFocus = Math.min(root.mention.items.length - 1, root.mentionFocus + 1); return true }
    var focused = root.mention.items[root.mentionFocus]
    if (focused && focused.paper && Sc.hit(event, "citePage")) { root.acceptMention(false, true); return true }
    if (Sc.hit(event, "mentionClass") && focused && !focused.note) { root.acceptMention(true); return true }
    if (Sc.hit(event, "mentionPick")) { root.acceptMention(false); return true }
    if (Sc.hit(event, "mentionClose")) { root.mention = null; return true }
    return false
  }

  // Keys the page owns, ahead of editing. True when taken.
  function pageKey(event) {
    if (root.peekKey(event)) return true
    if (root.mentionKey(event)) return true
    if (root.dayListKey(event)) return true
    if (root.anywhereKey(event)) return true
    if (Sc.hit(event, "cueAccept") && root.acceptCue()) return true
    if (Sc.hit(event, "menu")) { root.menuKey(); return true }
    if (Sc.hit(event, "close")) {
      // Find still open after a click into the note (to write at a match):
      // Esc closes find first, the cursor left where the click put it.
      if (root.searchOpen) root.closeSearch("here")
      else if (editor.focusTag !== "") root.unfocus()
      else if (!root.alongside) root.dismiss()
      // The window stays (it is tiled beside your work), so Esc there
      // closes the sidebar left open by what was opened from it
      // (2026-12-05): the keys came to the note and Esc did nothing.
      else if (root.sidebarOpen) root.toggleSidebar()
      return true
    }
    if (Sc.hit(event, "focusSection")) { root.toggleFocus(); return true }
    if (Sc.hit(event, "dayTasks")) { root.dayTasksKey(); return true }
    if (Sc.hit(event, "private")) { root.togglePrivate(); return true }
    if (Sc.hit(event, "privateBlock")) { root.togglePrivateBlock(); return true }
    if (Sc.hit(event, "exportPdf")) { root.openExport(); return true }
    if (Sc.hit(event, "ask")) { root.sendCurrent(); return true }
    if (Sc.hit(event, "openReply")) { if (root.replyWaiting) root.openUnread(); else root.showHint("no reply waiting in this note"); return true }
    // Selecting to the same edges is the editor's (selectToBlockEdge).
    if (Sc.hit(event, "blockStart")) { root.walkBlocks(-1); return true }
    if (Sc.hit(event, "blockEnd")) { root.walkBlocks(1); return true }
    if (Sc.hit(event, "dayPrev")) { root.stepDay(-1); return true }
    if (Sc.hit(event, "dayNext")) { root.stepDay(1); return true }
    if (Sc.hit(event, "find")) { root.openSearch(); return true }
    if (Sc.hit(event, "replace")) { if (editor.readOnly) root.showHint("read only: nothing here is replaced"); else root.openReplace(); return true }
    if (Sc.hit(event, "followLink")) {
      var l = editor.linkAtCursor()
      if (!l) { root.showHint("no link here"); return true }
      root.pdfFromTagNext = Focus.tagAt(editor.text, root.lineIndexAt(editor.cursorPosition))
      root.peekOrFollow(l)
      return true
    }
    if (Sc.hit(event, "followBeside")) { root.followBeside(); return true }
    if (Sc.hit(event, "citeEdit")) { if (!editor.editCiteAtCursor()) root.showHint("no citation here"); return true }
    if (Sc.hit(event, "citeForm")) { root.citeFormAtCursor(); return true }
    // Emphasis, where every editor puts it. The sidebar moved to the
    // shifted pair on 2026-10-15 so that Ctrl+B could be bold.
    if (Sc.hit(event, "bold")) { editor.emphasise("**"); return true }
    if (Sc.hit(event, "italic")) { editor.emphasise("*"); return true }
    if (Sc.hit(event, "code")) { editor.emphasise("`"); return true }
    if (Sc.hit(event, "strike")) { editor.emphasise("~~"); return true }
    if (Sc.hit(event, "link")) { if (!editor.makeLink()) root.showHint("a link is one line's words: select them in one line"); return true }
    if (Sc.hit(event, "deadline")) {
      var dr = editor.rows[root.lineIndexAt(editor.cursorPosition)]
      if (dr && dr.priv) root.showHint("private: a box here never becomes a deadline")
      else if (root.dayNote) root.deadlineKey()
      else root.showHint("deadlines live in the day's notes · " + root.keyName("today") + " goes to today's")
      return true
    }
    return false
  }

  // `toChat`: land in the box with the cursor in it, whatever else is
  // there — the way in when the answer already exists and the next thing
  // to do is reply to it.
  function diveIn(toChat) {
    root.used("margin")
    if (root.marginWidth <= 0 || root.currentHash === "") return
    root.ensureRoomFor("right")
    if (root.here !== "right") root.noteFrom("right")
    root.marginOpen = true
    if (root.refFiles.length === 0) root.loadRefFiles()   // what `@` offers here too: notes and papers
    if (root.marginLiveCards.length > 0 && toChat !== true) {
      root.marginFocus = root.marginLiveCards[0]
      margin.marginKeysRef.forceActiveFocus()
    } else {
      root.marginFocus = root.currentProposals.length
      margin.chatFieldRef.forceActiveFocus()
    }
  }

  // To the note, from wherever the keys are: what stands in the middle in
  // its place closes (the dashboard, the keys, settings), and the keys go
  // to the note — going to a line, a day or a section ends here. The
  // block's margin closes too with `toNote`, the cursor being on its way
  // to another block.
  function showNote() {
    // The export stands in the note's place: going to the note (a day, a
    // section, a line) lets it go, as Esc does. It kept standing, and the
    // keys went to the note hidden under it (2026-11-28, the export pass).
    if (root.exportOpen) { root.exportFromDash = false; root.dropExport() }
    if (root.keysOpen) root.toggleKeys()
    if (root.settingsOpen) root.toggleSettings()
    if (root.dashOpen) root.toggleDash()
    if (root.pdfShown) Qt.callLater(function () { pdfPane.keysRef.forceActiveFocus() })
    else editor.focusNote()
  }

  function toNote() {
    root.marginFocus = -1
    root.marginOpen = false
    root.showNote()
  }

  // Esc in a block's conversation. The day is the pane's home: out of a
  // block's room, back to the day; with no day open, the pane closes and
  // the keys go back where they were (the note's cursor where it was).
  function backToNote() {
    var was = root.here
    root.marginFocus = -1
    root.marginOpen = false
    if (was === "right" && root.rightView === "day") root.dayKeysItem().forceActiveFocus()
    else root.giveBack("right", was, "right")
  }

  // The margin's cards the keys walk: the open ones, in the order they are
  // drawn (2026-11-28: ↑↓ went by index through every card, those accepted,
  // declined or replaced too, as the day's and a task's never did).
  function marginCardLive(i) {
    var p = root.currentProposals[i]
    if (!p) return false
    if (p.ledger) return !!root.dayCardLive({ id: p.ledger })
    return !p.accepted && !p.superseded && !p.declined && !root.blockCardDeclined(root.currentRec, i)
  }
  readonly property var marginLiveCards: root.marginRows.filter(function (r) { return r.card !== undefined && root.marginCardLive(r.card) })
    .map(function (r) { return r.card })
  function moveMarginFocus(d) {
    var live = root.marginLiveCards, n = root.currentProposals.length
    var at = live.indexOf(root.marginFocus)
    var k = at < 0 ? (d < 0 ? live.length - 1 : live.length) : Math.max(0, at + d)
    if (k >= live.length) {
      root.marginFocus = n
      margin.chatFieldRef.forceActiveFocus()
      return
    }
    root.marginFocus = live[k]
    margin.marginKeysRef.forceActiveFocus()
  }

  // A card in the one list (a day for a box, or dropping one): settled as
  // the day's cards are, the item read from the list as it is now.
  function settleListedCard(c, how) {
    var live = c && c.ledger ? root.dayCardLive({ id: c.ledger }) : null
    if (!live) return false
    if (root.settleCard(live, how)) root.used("margin", "card-" + how)
    return true
  }

  function declineProposal(i) {
    var p = root.currentProposals[i]
    if (!p) return
    if (p.ledger) { root.settleListedCard(p, "decline"); return }
    if (p.accepted || p.superseded || p.declined || root.currentRec === "") return
    var m = {}
    for (var k in root.declinedBlockCards) m[k] = root.declinedBlockCards[k]
    m[root.currentRec + ":" + String(i)] = true
    root.declinedBlockCards = m
    root.saveDecline(root.currentRec, i, svc.noteDate)
    root.used("margin", "card-decline")
  }
  // A decline is kept on the card by the runner, as an accept is (`accept
  // --decline`): the page's own list above only draws it at once, and was
  // all there was until 2026-11-20, so a restart offered the card again.
  property var declinesWaiting: []
  function saveDecline(hash, index, date) {
    root.declinesWaiting = root.declinesWaiting.concat([[svc.runner, "accept", "--hash", String(hash), "--index", String(index), "--date", String(date), "--decline"]])
    root.nextDecline()
  }
  function nextDecline() {
    if (declineProc.running || root.declinesWaiting.length === 0) return
    declineProc.command = root.declinesWaiting[0]
    root.declinesWaiting = root.declinesWaiting.slice(1)
    declineProc.running = true
  }
  Process {
    id: declineProc
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("longhand.page decline: " + text.trim()) }
    onExited: function (code, status) {
      agent.reload()
      if (root.talkThread !== "") root.fetchTalk()
      root.nextDecline()
    }
  }

  function acceptProposal(i) {
    var p = root.currentProposals[i]
    if (p && p.ledger) { root.settleListedCard(p, "accept"); return }
    if (!p || p.accepted || p.superseded || p.declined || root.blockCardDeclined(root.currentRec, i) || root.currentRec === "" || acceptProc.running) return
    root.pendingAccept = { hash: root.currentRec, index: i }
    acceptProc.command = [svc.runner, "accept", "--hash", root.currentRec, "--index", String(i), "--date", svc.noteDate]
    acceptProc.running = true
  }

  // ------------------------------------------------------------ keys

  // The keys sheet: every key the page answers to, where it works, and the
  // way to move it. Drawn from Shortcuts.js, which every handler reads, so
  // the list cannot drift from what the keys do. It takes the sheet's place
  // like the dashboard. What the student moves goes to keys.json beside
  // config.json. Hyprland's six keys for the page, the timer and the
  // deadlines are listed too; once the student lets the page keep them
  // (one row, Enter twice), they move like the rest, through hyprkeys.py.
  // Over Settings it is drawn above them, as over the dashboard, and Esc
  // comes back to the setting it was asked from (2026-11-28, the settings
  // pass: ? closed Settings, and with them a check-in half answered).
  function keysStartGroup() {
    if (root.settingsOpen) return "settings"
    if (root.here === "right") {
      if (root.paper.room) return "paper"
      return root.rightView === "day" ? "agent" : "margin"
    }
    if (root.here === "left") {
      if (root.sidebarSpace === "files") return "files"
      return (root.sideList !== "" || root.projectOpen) ? "lists" : "calendar"
    }
    if (root.dashOpen) return "dash"
    if (root.exportOpen) return "export"
    if (root.pdfShown) return "pdf"
    if (root.searchOpen) return "find"
    return "page"
  }
  function firstKeyInGroup(group) {
    var rows = root.keyRows
    for (var i = 0; i < rows.length; i++) if (rows[i].kind !== "head" && rows[i].group === group) return i
    return root.nextKeyRow(-1, 1)
  }

  function toggleKeys() {
    var was = root.here
    var startGroup = root.keysOpen ? "" : root.keysStartGroup()
    if (!root.keysOpen) root.noteFrom("keys", was)
    root.keysOpen = !root.keysOpen
    root.stopListening()
    root.keysAdopt = false
    root.keysUndo = []
    if (root.keysOpen) {
      root.used("keys")
      keysSheet.keysFieldRef.text = ""
      root.keysFilter = ""
      root.keysNote = root.keysLoadError
      root.keysFocus = root.firstKeyInGroup(startGroup)
      root.keysHyprLoading = root.hyprKeys === null
      root.hypr(["state"])
      Qt.callLater(function () { if (root.keysSheet) root.keysSheet.keysFieldRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
    } else {
      root.keysNote = ""
      root.keysHyprLoading = false
      root.giveBack("keys", was, "center")
    }
  }

  // Settings: one sheet, one section so far. Opening it reads the
  // timetable's state (no fetch); Enter in the field saves an address and
  // fetches at once, so whether it worked is seen, not hoped for.
  // Zotero, as `longhand-read zotero` finds it (agent/zotero.py,
  // 2026-12-06): read each time Settings opens, and again by Enter on its
  // row. Nothing in Zotero is changed from here.
  property var zoteroState: null
  function readZotero() {
    if (zoteroProc.running || !svc.configured) return
    zoteroProc.command = [svc.readBin, "zotero"]
    zoteroProc.running = true
  }
  // What its row says: whether Zotero answers, what it holds, which
  // collection feeds which project.
  function sayZotero() {
    var z = root.zoteroState
    if (zoteroProc.running && !z) return "Looking for Zotero…"
    if (!z) return "Not looked for yet."
    if (z.state === "off") return "Turned off (\"zotero\": {\"enabled\": false} in config.json)."
    var linked = (z.collections || []).filter(function (c) { return c.projects.length > 0 })
    var held = z.items + (z.items === 1 ? " item, " : " items, ") + z.pdfs + (z.pdfs === 1 ? " PDF" : " PDFs")
      + (z.here !== undefined && z.here < z.pdfs ? " (" + z.here + " on this computer: Zotero downloads the rest when you open them there)" : "")
    var feeds = linked.length === 0 ? " No collection feeds a project yet: add a line “- Zotero: <collection>” to a project's file, or name a collection as the project."
      : " " + linked.map(function (c) { return c.name + " → " + c.projects.map(function (t) { return "#" + t }).join(", ") }).join(" · ") + "."
    if (z.state === "on") return "Read from Zotero: " + held + "." + feeds
    var kept = z.items > 0 ? " Its papers as last read: " + held + "." + feeds : ""
    if (z.state === "closed") return "Zotero is not running." + kept
    if (z.state === "api-off") return "Zotero runs, but lets no app read it: in Zotero, Settings → Advanced, allow other applications on this computer to communicate with Zotero." + kept
    return "Zotero could not be read (" + z.state + ")." + kept
  }
  Process {
    id: zoteroProc
    stdout: StdioCollector {
      id: zoteroOut
      onStreamFinished: { try { root.zoteroState = JSON.parse(zoteroOut.text) } catch (e) { /* kept as it was */ } }
    }
  }
  function toggleSettings(quiet) {
    // Under the keys sheet: shown again, not closed unseen.
    if (root.settingsOpen && root.keysOpen) { root.toggleKeys(); return }
    var was = root.here
    if (!root.settingsOpen) root.noteFrom("settings", root.keysOpen ? root.openedFrom.keys : was)
    if (!root.settingsOpen && root.keysOpen) root.toggleKeys()
    if (root.settingsOpen) root.keepTyped(root.settingsPicked())
    root.settingsOpen = !root.settingsOpen
    root.settingsNote = ""
    root.settingsFieldKind = "add"
    root.settingsAsking = -1
    root.settingsRenaming = -1
    root.settingsDraft = ""
    root.settingsView = "main"
    root.notebookCorrecting = false
    root.checkinAsking = false
    root.fontPicking = ""
    root.settingsFinding = false
    root.settingsAgentRead = false
    root.settingsQuiet = !!quiet
    root.settingsWant = -1
    if (settingsSheet && settingsSheet.findFieldRef.text !== "") settingsSheet.findFieldRef.text = ""
    if (root.settingsOpen) {
      root.used("settings")
      settingsSheet.settingsFieldRef.text = ""
      root.fillTyped()
      // Where it was left: the section last looked at, its first row.
      var first = root.settingsFirst(root.settingsLastSection)
      root.settingsFocus = first >= 0 ? first : root.settingsFirst("")
      root.settingsWasKind = root.settingsPicked()
      // Opened for the check-in alone (the dashboard's F): only that is read.
      if (quiet) return
      // The calendars are read at once (their rows come first, so their
      // count places every other row); the agent's state once its section
      // is looked at (settingsReadAgent).
      root.runTimetable([])
      root.settingsReadAgent()
      root.readZotero()
      Qt.callLater(root.focusSettingsSheet)
    } else {
      root.giveBack("settings", was, "center")
    }
  }
  // Settings closed, from under the keys sheet too.
  function leaveSettings() {
    if (root.settingsOpen && root.keysOpen) root.toggleKeys()
    if (root.settingsOpen) root.toggleSettings()
  }
  // Settings opened on one setting (`kind`, settingsMeta's), its section
  // shown: a pointer that names a place in Settings takes you there
  // (2026-12-09: "Settings → the model" opened on General).
  function openSettingsAt(kind) {
    if (!root.settingsOpen) root.toggleSettings()
    else if (root.keysOpen) root.toggleKeys()
    root.settingsToMain()
    if (root.settingsFilter !== "") settingsSheet.findFieldRef.text = ""
    root.settingsFinding = false
    root.settingsFocus = root.settingsAt(kind)
    root.used("settings-at", kind)
    Qt.callLater(root.focusSettingsSheet)
  }

  // Settings as a list (2026-10-28, docs/keys-proposal.md): ↑↓ walk every
  // setting in the order the sheet draws them, and Space or Enter changes
  // the picked one or opens it — the sound, the pointer and the agent's
  // three sheets each had a Ctrl letter of their own until then. The field
  // that adds a calendar is a row too: keys type into it while it is
  // picked, and typing from any row picks it.
  // The week's review is a row too, once there is one (2026-11-28: a link
  // ↑↓ passed over, which the page's own hint sent the student to).
  readonly property bool hasReview: !!root.agentChecks && (root.agentChecks.latest_review || "") !== ""

  // Settings as a page of its own (2026-11-30, the settings page): it takes
  // the whole window (the sidebar steps aside while it is open), its
  // settings in sections a rail on the left picks, each setting a row of
  // its name, a line on it and its control; a find box over the rail looks
  // through all of them at once. ↑↓ still walk every setting in order, so
  // the section shown follows the keys: past a section's last row is the
  // next one's first. Tab and Shift+Tab go a section at a time; Ctrl+F or
  // / finds. Every kind is always in the list, so a row's index never
  // moves; one that does not apply now (no review yet, no effort for an
  // opencode model) is skipped and not drawn.
  readonly property var settingsSections: [
    { id: "general", title: "General", about: "How the page sounds and moves." },
    // How it looks (2026-12-05): the theme, and the text's size and faces.
    { id: "appearance", title: "Appearance", about: "How the page looks: its theme, the text's size and its faces." },
    { id: "notes", title: "Notes", about: "Where your notes live, and what goes in and out of them: papers filed from a folder, your Zotero library, PDFs exported." },
    { id: "calendars", title: "Calendars", about: "Classes are matched to your projects by their course code, for the sidebar's next session. Each calendar is fetched when the page or the sidebar opens, at most once an hour; the addresses stay on this machine." },
    { id: "agent", title: "The agent", about: "Who answers when you ask, and what it knows, may do and may search. Nothing here is done for you unasked." },
    { id: "keys", title: "Keys", about: "Every key the page answers to, each one yours to move." },
    { id: "updates", title: "Updates", about: "Which Longhand this is, and the daily look for a newer one." },
    { id: "advanced", title: "Advanced", about: "Rarer settings, and the files behind all of these." }
  ]
  readonly property var settingsMeta: ({
    calendar: { sec: "calendars", label: "Calendar", words: "calendar timetable classes ical" },
    theme: { sec: "appearance", label: "Theme", words: "theme colours colors dark light appearance look" },
    sound: { sec: "general", label: "Tick sound", words: "sound tick audio click checkbox noise" },
    pointer: { sec: "general", label: "The pointer follows the keys", words: "mouse cursor pointer follow" },
    weekStart: { sec: "general", label: "Weeks start on", words: "calendar week monday sunday saturday first day" },
    zoom: { sec: "appearance", label: "Text size", words: "zoom size scale bigger smaller larger" },
    font: { sec: "appearance", label: "Writing font", words: "font face typeface type prose writing" },
    codeFont: { sec: "appearance", label: "Code font", words: "font face typeface monospace code frontmatter" },
    notes: { sec: "notes", label: "Notes folder", words: "vault folder obsidian daily notes path where" },
    inbox: { sec: "notes", label: "File papers from a folder", words: "inbox downloads papers pdf file filing documents" },
    inboxDir: { sec: "notes", label: "Papers' folder", words: "inbox downloads papers pdf folder filing" },
    zotero: { sec: "notes", label: "Zotero", words: "zotero library references papers citations collections bibliography" },
    zoteroWrite: { sec: "notes", label: "Your reading in Zotero", words: "zotero write back notes tags highlights sync annotations" },
    exportAuthor: { sec: "notes", label: "Your name on exports", words: "export pdf author name byline" },
    exportLook: { sec: "notes", label: "Exports look", words: "export pdf look theme style minimal colours colors" },
    exportDir: { sec: "notes", label: "Exports go to", words: "export pdf folder downloads save" },
    field: { sec: "calendars", label: "Add a calendar", words: "calendar add address url ical webcal timetable paste" },
    model: { sec: "agent", label: "Model", words: "model ai llm claude codex opencode antigravity agent off" },
    effort: { sec: "agent", label: "Effort", words: "effort reasoning thinking variant speed" },
    fallback: { sec: "agent", label: "Fallback model", words: "fallback backup model limit second" },
    notebook: { sec: "agent", label: "What it knows", words: "notebook memory knows notes forget correct" },
    autonomy: { sec: "agent", label: "What it may do", words: "autonomy permissions actions ask allow never" },
    search: { sec: "agent", label: "What it may search", words: "search folders horizon privacy private" },
    checkin: { sec: "agent", label: "Weekly check-in", words: "checkin check-in feedback week feel" },
    review: { sec: "agent", label: "Weekly review", words: "review week evals improvement" },
    version: { sec: "updates", label: "This Longhand", words: "version update release new what's whats new about" },
    updateMode: { sec: "updates", label: "How it updates", words: "update mode automatic background download install quit restart ready tell" },
    updateCheck: { sec: "updates", label: "Look for a new version daily", words: "update check daily github new version automatic" },
    history: { sec: "updates", label: "Recent versions", words: "versions history changelog release notes earlier older" },
    keys: { sec: "keys", label: "Every key", words: "keys shortcuts keyboard bindings remap change hotkey cheat sheet hyprland" },
    languages: { sec: "advanced", label: "Languages you write in", words: "languages language english german stats detection" },
    shareProposals: { sec: "advanced", label: "Proposals on every machine", words: "proposals sync share machines vault" },
    files: { sec: "advanced", label: "The files behind these", words: "config json settings file edit advanced folder" },
    quit: { sec: "advanced", label: "Quit Longhand", words: "quit exit close stop leave tray background running" }
  })
  readonly property var settingsKinds: ["sound", "pointer", "weekStart", "theme", "zoom", "font", "codeFont",
    "notes", "inbox", "inboxDir", "zotero", "zoteroWrite", "exportAuthor", "exportLook", "exportDir", "field",
    "model", "effort", "fallback", "notebook", "autonomy", "search", "checkin", "review", "keys",
    "version", "updateMode", "updateCheck", "history", "languages", "shareProposals", "files", "quit"]
  // The rows that type: the keys go to their field while one is picked.
  readonly property var settingsTextKinds: ["field", "exportAuthor", "languages"]
  readonly property int calendarCount: root.settingsState && root.settingsState.configured ? root.settingsState.calendars.length : 0
  // The rows in the order they are drawn: the calendars just before the
  // field that adds one.
  readonly property var settingsOrder: {
    var out = [], k = root.settingsKinds
    for (var i = 0; i < k.length; i++) {
      if (k[i] === "field") for (var c = 0; c < root.calendarCount; c++) out.push(c)
      out.push(root.calendarCount + i)
    }
    return out
  }
  property string settingsFilter: ""     // the find box's words
  property bool settingsFinding: false   // the keys are in the find box
  property string settingsLastSection: "general"   // where Settings opens again
  property int settingsWant: -1          // a calendar to pick once the runner has it (one just added)
  property string settingsWasKind: ""    // the row picked before, to keep what was typed in it
  property bool settingsAgentRead: false // the agent's state read since Settings opened
  property bool settingsQuiet: false     // opened for the check-in alone
  readonly property var modelEfforts: {
    var m = svc.config && svc.config.model !== undefined ? String(svc.config.model) : ""
    if (m.indexOf("#") >= 0) return []
    if (m.indexOf("claude-code/") === 0 || m.indexOf("codex/") === 0) return ["low", "medium", "high", "xhigh", "max"]
    if (m.indexOf("antigravity/") === 0) return ["low", "medium", "high", "xhigh"]
    return []
  }
  function settingsKindAt(i) {
    if (i < root.calendarCount) return "calendar"
    return root.settingsKinds[i - root.calendarCount] || "field"
  }
  // Whether a row applies now, whatever is typed in the find box.
  function settingsAvailable(kind) {
    if (kind === "review") return root.hasReview
    if (kind === "effort") return svc.agentModel && root.modelEfforts.length > 0
    if (kind === "fallback") return svc.agentModel
    if (kind === "inboxDir") return root.inboxFolder !== ""
    if (kind === "quit") return root.canQuit
    return true
  }
  function settingsSectionTitle(sec) {
    for (var i = 0; i < root.settingsSections.length; i++) if (root.settingsSections[i].id === sec) return root.settingsSections[i].title
    return ""
  }
  // Every word typed is in the row's name, its words or its section's, in
  // any order; a calendar is found by its name and address too.
  function settingsMatches(kind, cal) {
    var words = root.settingsFilter.toLowerCase().split(/\s+/).filter(function (w) { return w !== "" })
    if (words.length === 0) return true
    var m = root.settingsMeta[kind] || {}
    var hay = ((m.label || "") + " " + (m.words || "") + " " + root.settingsSectionTitle(m.sec)
      + (cal ? " " + cal.name + " " + cal.address : "")).toLowerCase()
    return words.every(function (w) { return hay.indexOf(w) >= 0 })
  }
  function settingsCal(i) {
    return root.settingsState && root.settingsState.configured && i < root.calendarCount ? root.settingsState.calendars[i] : null
  }
  // A row ↑↓ can land on: it applies, and the find box (if any) finds it.
  function settingsLive(i) {
    var k = root.settingsKindAt(i)
    return root.settingsAvailable(k) && root.settingsMatches(k, k === "calendar" ? root.settingsCal(i) : null)
  }
  // A row drawn: live, and in the section shown (with words in the find
  // box, every section is shown).
  function settingsShown(kind, i) {
    if (!root.settingsAvailable(kind)) return false
    var m = root.settingsMeta[kind]
    if (!root.settingsMatches(kind, kind === "calendar" ? root.settingsCal(i) : null)) return false
    return root.settingsFilter.trim() !== "" || (!!m && m.sec === root.settingsSection)
  }
  function settingsSectionHits(sec) {
    var n = 0, o = root.settingsOrder
    for (var q = 0; q < o.length; q++) {
      var k = root.settingsKindAt(o[q])
      if (root.settingsMeta[k].sec === sec && root.settingsLive(o[q])) n++
    }
    return n
  }
  // The section shown: the picked row's, or the open sheet's.
  readonly property string settingsSection: {
    var v = root.settingsView
    if (v === "notes") return "notes"
    if (v === "theme") return "appearance"
    if (v !== "main") return "agent"
    var m = root.settingsMeta[root.settingsPicked()]
    return m ? m.sec : "general"
  }
  // The next row ↑↓ land on, in the order drawn; `from` when there is none.
  function settingsStep(from, d) {
    var o = root.settingsOrder, p = o.indexOf(from)
    if (p < 0) p = d > 0 ? -1 : o.length
    for (var q = p + d; q >= 0 && q < o.length; q += d) if (root.settingsLive(o[q])) return o[q]
    return from
  }
  // The first live row of a section ("" any); -1 when none is.
  function settingsFirst(sec) {
    var o = root.settingsOrder
    for (var q = 0; q < o.length; q++)
      if ((sec === "" || root.settingsMeta[root.settingsKindAt(o[q])].sec === sec) && root.settingsLive(o[q])) return o[q]
    return -1
  }
  // A section from the rail, or Tab: back from a sheet of its own, the
  // find box emptied, its first row picked.
  function settingsGo(sec) {
    root.settingsToMain()
    root.settingsFinding = false
    if (root.settingsFilter !== "") settingsSheet.findFieldRef.text = ""
    var i = root.settingsFirst(sec)
    if (i >= 0) root.settingsFocus = i
    root.used("settings-section", sec)
    Qt.callLater(root.focusSettingsSheet)
  }
  function settingsSectionStep(d) {
    var ids = root.settingsSections.map(function (s) { return s.id })
    var i = ids.indexOf(root.settingsSection)
    root.settingsGo(ids[(i + d + ids.length) % ids.length])
  }
  // From the model's, the notebook's or another sheet of its own back to
  // the list, as its own Esc would.
  function settingsToMain() {
    var v = root.settingsView
    if (v === "main") return
    if (v === "checkin") { root.checkinFromDash = false; root.checkinAsking = false }
    root.closeNotebook()
  }
  onSettingsFilterChanged: {
    if (root.settingsFilter !== "") root.settingsReadAgent()
    if (!root.settingsLive(root.settingsFocus)) { var f = root.settingsFirst(""); if (f >= 0) root.settingsFocus = f }
  }
  onSettingsSectionChanged: {
    if (root.settingsOpen) root.settingsLastSection = root.settingsSection
    root.settingsReadAgent()
  }
  onSettingsViewChanged: {
    if (root.settingsView !== "theme") { root.closeThemeEdit(); root.themeTrying = "" }
    root.settingsReadAgent()
  }
  // What the agent's rows say, read once its section (or the find box, or
  // Advanced, which says how its evals went) is first looked at: opening
  // Settings on General asks the runner nothing but the calendars.
  function settingsReadAgent() {
    if (!root.settingsOpen || root.settingsAgentRead) return
    if (root.settingsQuiet && root.settingsView !== "main") return
    var s = root.settingsSection
    if (s !== "agent" && s !== "advanced" && root.settingsFilter === "") return
    root.settingsAgentRead = true
    root.loadNotebook()
    root.loadAutonomy()
    root.loadSearchFolders()
    root.loadHorizon()
    root.loadCheckin()
    if (!agentChecksProc.running) {
      agentChecksProc.command = [svc.runner, "eval", "status", "--json"]
      agentChecksProc.running = true
    }
  }
  Process {
    id: agentChecksProc
    stdout: StdioCollector { onStreamFinished: { try { root.agentChecks = JSON.parse(text) } catch (e) { root.agentChecks = null } } }
  }
  property int settingsAsking: -1      // the calendar Del asked about, until Enter or Esc
  property int settingsRenaming: -1    // the calendar the field renames, while it does
  property string settingsDraft: ""    // an address typed before a rename took the field, given back after
  // A row with a box to type in (the name on exports, the languages, a
  // calendar's address) is walked past like any other: its box takes the
  // keys only once Enter (or a click in it) says so (2026-12-09, the
  // review: j walked onto the name, the next j was typed into it, and
  // walking on kept it).
  property bool settingsTyping: false
  // A question or a rename is about one calendar: picking another, by key
  // or click, lets it go. Enter on the next row removed or renamed the
  // first one (2026-11-28, the settings pass). A name or languages typed
  // and left are kept, as Enter would.
  onSettingsFocusChanged: {
    root.settingsTyping = false
    if (root.settingsAsking >= 0 && root.settingsAsking !== root.settingsFocus) root.settingsAsking = -1
    if (root.settingsFieldKind === "rename" && root.settingsRenaming !== root.settingsFocus) root.endRename()
    var was = root.settingsWasKind
    root.settingsWasKind = root.settingsPicked()
    if (was !== root.settingsWasKind && root.settingsOpen) root.keepTyped(was)
    if (root.fontPicking !== "" && root.fontPicking !== root.settingsWasKind) root.fontPicking = ""
  }
  function settingsAt(kind) { return root.calendarCount + root.settingsKinds.indexOf(kind) }
  function settingsPicked() {
    if (root.settingsFocus < root.calendarCount) return "calendar"
    return root.settingsKinds[root.settingsFocus - root.calendarCount] || "field"
  }

  function changeSetting(kind) {
    root.used("setting", kind)        // by key: a click goes straight to its own
    if (kind === "calendar") root.fetchCalendar(root.settingsFocus)
    else if (kind === "model") root.openModel()
    else if (kind === "fallback") root.openFallback()
    else if (kind === "notes") root.openNotes()
    else if (kind === "notebook") root.openNotebook()
    else if (kind === "autonomy") root.openAutonomy()
    else if (kind === "search") root.openSearchFolders()
    else if (kind === "checkin") root.openCheckin(false)
    else if (kind === "review") root.openReview()
    else if (kind === "theme") root.openTheme()
    else if (kind === "sound") root.toggleTickSound()
    else if (kind === "pointer") root.cyclePointer()
    else if (kind === "version") root.showWhatsNew(updater.newer ? "release" : "installed")
    else if (kind === "updateCheck") root.toggleUpdateCheck()
    else if (kind === "updateMode") root.stepUpdateMode(1, true)
    else if (kind === "history") root.showWhatsNew("installed")
    else if (kind === "weekStart") root.stepWeekStart(1, true)
    else if (kind === "zoom") root.setZoom(1)
    else if (kind === "font" || kind === "codeFont") root.openFontPick(kind)
    else if (kind === "inbox") root.toggleInbox()
    else if (kind === "zotero") root.readZotero()
    else if (kind === "inboxDir" || kind === "exportDir") root.pickFolder(kind)
    else if (kind === "exportLook") root.stepExportLook(1, true)
    else if (kind === "effort") root.stepEffort(1, true)
    else if (kind === "keys") root.toggleKeys()
    else if (kind === "shareProposals") root.toggleShareProposals()
    else if (kind === "zoteroWrite") root.toggleZoteroWrite()
    else if (kind === "files") root.openSettingsFolder()
    else if (kind === "quit") root.quitApp()
    else if (root.settingsTextKinds.indexOf(kind) >= 0) root.startSettingsTyping(false)
  }

  // ←→ on a row with a few choices: the one before or after.
  function stepSetting(kind, d) {
    if (kind === "pointer") root.stepPointer(d)
    else if (kind === "weekStart") root.stepWeekStart(d, false)
    else if (kind === "zoom") root.zoomBy(d)
    else if (kind === "exportLook") root.stepExportLook(d, false)
    else if (kind === "effort") root.stepEffort(d, false)
    else if (kind === "updateMode") root.stepUpdateMode(d, false)
    else return false
    return true
  }

  // ---- the settings added on 2026-11-30 (the settings page)

  // The week's first day: the calendar's first column (settings.json, over
  // config.json's `weekStart`, over the locale's).
  readonly property var weekStarts: ["monday", "sunday", "saturday"]
  readonly property string weekStartName: ["sunday", "monday", "", "", "", "", "saturday"][root.firstDow] || "monday"
  function setWeekStart(w) {
    var cur = root.readSettings()
    if (cur.weekStart === w) return
    cur.weekStart = w
    root.saveSettings(cur)
    root.used("week-start", w)
  }
  function stepWeekStart(d, wrap) {
    var l = root.weekStarts, i = l.indexOf(root.weekStartName)
    var j = wrap ? (i + d + l.length) % l.length : Math.max(0, Math.min(l.length - 1, i + d))
    root.setWeekStart(l[j])
  }

  // The writing and code faces (settings.json's `font` and `codeFont`, over
  // config.json's): picked from the faces installed, in a list that opens
  // under the row, each name drawn in its own face.
  property string fontPicking: ""      // "font" or "codeFont" while its list is open
  property string fontQuery: ""
  property int fontFocus: 0
  readonly property string chosenFont: String(root.settingsData.font || svc.pageFont || "")
  readonly property string chosenCodeFont: String(root.settingsData.codeFont || svc.pageCodeFont || "")
  // The faces installed, a row a family: asked of Qt and grouped once, as
  // the list opens, not again at each letter typed to find one.
  property var fontFams: []
  // One row a family, "System" first (Faces.js).
  readonly property var fontList: {
    if (root.fontPicking === "") return []
    var code = root.fontPicking === "codeFont"
    return Faces.rowsOf(root.fontFams, {
      query: root.fontQuery,
      inUse: root.fontInUse(root.fontPicking),
      // The code font's own is the system's monospace, unless config.json names one.
      own: !code || svc.pageCodeFont !== "",
      mono: code ? /mono|code|courier|consol|menlo|hack|iosevka|fixed|terminal|typewriter/i : null
    })
  }
  // The face in use as settings.json has it: "system", "" (the page's own),
  // or a face. An unchosen code font is the system's, unless config.json
  // names one.
  function fontInUse(kind) {
    var v = String((kind === "font" ? root.settingsData.font : root.settingsData.codeFont) || "")
    return v === "" && kind === "codeFont" && svc.pageCodeFont === "" ? Faces.SYSTEM : v
  }
  // Settings' row: the face, or "System · <the face it is now>".
  readonly property string fontShown: root.fontInUse("font") === Faces.SYSTEM ? "System · " + root.systemFaceName : root.fontFamily
  readonly property string codeFontShown: root.fontInUse("codeFont") === Faces.SYSTEM ? "System · " + root.systemCodeFaceName : root.codeFamily
  function openFontPick(kind) {
    root.fontFams = Faces.families(Qt.fontFamilies().filter(function (f) {
      return f && f.charAt(0) !== "." && !/emoji|symbols?\b|icons?\b|awesome|dingbat|webdings|wingdings|math|braille/i.test(f)
    }))
    root.fontPicking = kind
    root.fontQuery = ""
    settingsSheet.fontFieldRef.text = ""
    root.fontFocus = Math.max(0, Faces.indexOf(root.fontList, root.fontInUse(kind)))
    root.used("font-pick", kind)
    Qt.callLater(root.focusSettingsSheet)
  }
  function closeFontPick() {
    root.fontPicking = ""
    root.fontFams = []
    Qt.callLater(root.focusSettingsSheet)
  }
  function setFont(kind, family) {
    var cur = root.readSettings()
    if (family === "") delete cur[kind]
    else cur[kind] = family
    root.saveSettings(cur)
    root.used(kind, family === "" ? "default" : family === Faces.SYSTEM ? "system" : "chosen")
    root.fontPicking = ""
    root.fontFams = []
    root.scheduleRepaint()
    Qt.callLater(root.focusSettingsSheet)
  }
  function fontKey(event) {
    // From its find box (FontPick.qml), the page's own keys first, as in
    // every box; Settings' keys (settingsKey) have asked them already.
    var fromBox = !!(settingsSheet && settingsSheet.fontFieldRef && settingsSheet.fontFieldRef.activeFocus)
    if (fromBox && root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    var n = root.fontList.length
    if (seq === "Esc") { root.closeFontPick(); return true }
    if (seq === "Up" || seq === "Down" || seq === "PgUp" || seq === "PgDn") {
      var by = seq === "Up" ? -1 : seq === "Down" ? 1 : seq === "PgUp" ? -6 : 6
      root.fontFocus = Math.max(0, Math.min(n - 1, root.fontFocus + by))
      return true
    }
    if (seq === "Enter") {
      if (n > 0) root.setFont(root.fontPicking, root.fontList[Math.max(0, Math.min(n - 1, root.fontFocus))].face)
      return true
    }
    return false
  }

  // Papers filed from a folder (the runner's `inbox`, in settings.json):
  // off until chosen, as the first run leaves it (2026-11-29). On, it is
  // the folder last chosen, else Downloads.
  readonly property string inboxFolder: {
    var s = root.settingsData
    if (s.inbox !== undefined) return String(s.inbox || "")
    return String((svc.config && svc.config.inbox) || "")
  }
  function toggleInbox() {
    var cur = root.readSettings()
    var on = root.inboxFolder !== ""
    if (on) cur.inboxWas = root.inboxFolder
    cur.inbox = on ? "" : String(cur.inboxWas || "~/Downloads")
    root.saveSettings(cur)
    root.used("inbox", on ? "off" : "on")
  }

  // The export's look and folder (settings.json's `export`, joined over
  // config.json's, key by key).
  readonly property var exportLooks: ["minimal", "omarchy"]
  function exportOpt(k, fallback) {
    var s = root.settingsData.export
    if (s && typeof s === "object" && s[k] !== undefined && s[k] !== "") return String(s[k])
    var c = svc.config && svc.config.export
    return c && c[k] ? String(c[k]) : fallback
  }
  function setExportOpt(k, v) {
    var cur = root.readSettings()
    var e = cur.export && typeof cur.export === "object" ? Object.assign({}, cur.export) : {}
    if (e[k] === v) return
    e[k] = v
    cur.export = e
    root.saveSettings(cur)
    root.used("export", k)
  }
  function stepExportLook(d, wrap) {
    var l = root.exportLooks, i = Math.max(0, l.indexOf(root.exportOpt("look", "minimal")))
    var j = wrap ? (i + d + l.length) % l.length : Math.max(0, Math.min(l.length - 1, i + d))
    root.setExportOpt("look", l[j])
  }

  // A folder from the system's picker (`setup pick`): the papers' or the
  // exports'.
  function pickFolder(kind) {
    if (folderPickProc.running) return
    folderPickProc.kind = kind
    folderPickProc.command = [svc.runner, "setup", "pick"]
    folderPickProc.running = true
    root.settingsNote = "choose the folder in the window that opened"
  }
  // A folder from the system's picker, for the papers or the exports.
  Process {
    id: folderPickProc
    property string kind: ""
    stdout: StdioCollector {
      onStreamFinished: {
        var path = ""
        try { path = String(JSON.parse(text).path || "") } catch (e) { path = "" }
        root.folderPicked(folderPickProc.kind, path)
      }
    }
  }
  function folderPicked(kind, path) {
    root.settingsNote = ""
    if (path === "") return
    if (kind === "exportDir") { root.setExportOpt("dir", path); return }
    var cur = root.readSettings()
    cur.inbox = path
    cur.inboxWas = path
    root.saveSettings(cur)
    root.used("inbox", "folder")
  }
  function openFolder(path) {
    var p = String(path || "")
    if (p === "") return
    if (p.indexOf("~") === 0) p = (Quickshell.env("HOME") || "") + p.slice(1)
    Qt.openUrlExternally(Links.fileUrl(p))
  }

  // The model's effort and its fallback: in config.json beside the model
  // (`setup set`, a copy kept first), so they stay with it.
  readonly property string effortNow: String((svc.config && svc.config.variant) || "")
  function stepEffort(d, wrap) {
    var l = root.modelEfforts
    if (l.length === 0) return
    var i = l.indexOf(root.effortNow)
    if (i < 0) i = l.indexOf("high")
    var j = wrap ? (i + d + l.length) % l.length : Math.max(0, Math.min(l.length - 1, i + d))
    if (l[j] !== root.effortNow) root.setConfigKey("variant", l[j])
  }
  function setConfigKey(key, value) {
    if (configSetProc.running) return
    configSetProc.command = [svc.runner, "setup", "set", "--key", key, "--value", value]
    configSetProc.running = true
    root.used("config", key)
  }
  // The effort or the fallback written to config.json (`setup set`): read
  // again once written, or why not said.
  Process {
    id: configSetProc
    stderr: StdioCollector { id: configSetErr }
    onExited: function (code) {
      if (code === 0) { svc.reloadConfig(); return }
      var said = configSetErr.text.trim().split("\n").filter(function (l) { return l.indexOf("longhand-agent:") === 0 })
      root.settingsNote = said.length ? said[said.length - 1].replace(/^longhand-agent:\s*/, "") : "config.json could not be changed"
    }
  }
  readonly property string fallbackNow: String((svc.config && svc.config.fallbackModel) || "")
  function sayFallback() {
    return root.fallbackNow === "" ? "None: a pass the model cannot answer waits for it" : root.fallbackNow
  }
  function openFallback() {
    root.settingsView = "fallback"
    root.used("fallback-model")
    Qt.callLater(root.focusSetupKeys, "fallbackSheet")
  }

  // The languages written in (settings.json's `languages`, over
  // config.json's), and whether the agent's proposals are kept in the
  // vault for the other machines.
  readonly property var languagesNow: {
    var l = root.settingsData.languages
    if (!Array.isArray(l)) l = svc.config && Array.isArray(svc.config.languages) ? svc.config.languages : []
    return l
  }
  function setLanguages(text) {
    var l = String(text || "").split(/[,;]/).map(function (s) { return s.trim() }).filter(function (s) { return s !== "" })
    var cur = root.readSettings()
    if (JSON.stringify(l) === JSON.stringify(root.languagesNow)) return
    if (l.length === 0) delete cur.languages
    else cur.languages = l
    root.saveSettings(cur)
    root.used("languages", String(l.length))
  }
  readonly property bool shareProposalsOn: root.settingsData.shareProposals !== undefined ? root.settingsData.shareProposals !== false
    : !(svc.config && svc.config.shareProposals === false)
  function toggleShareProposals() {
    var cur = root.readSettings()
    cur.shareProposals = !root.shareProposalsOn
    root.saveSettings(cur)
    root.used("share-proposals", cur.shareProposals ? "on" : "off")
  }
  readonly property string configFolder: svc.configPath.replace(/\/[^\/]*$/, "")
  function openSettingsFolder() { root.used("settings-files"); Qt.openUrlExternally(Links.fileUrl(root.configFolder)) }
  function openSettingsFile(name) { root.used("settings-files", name); Qt.openUrlExternally(Links.fileUrl(root.configFolder + "/" + name)) }

  // Into a row's box (Enter on it, or a paste): the cursor at the end of
  // its words, or what was copied put in.
  function startSettingsTyping(paste) {
    root.settingsTyping = true
    Qt.callLater(function () {
      if (!settingsSheet) return
      var f = settingsSheet.activeInput()
      if (!f || f.cursorPosition === undefined) return
      f.forceActiveFocus()
      f.cursorPosition = f.text.length
      if (paste) f.paste()
    })
  }
  // What was typed in a row that types, kept when the row is left or
  // Enter pressed: the name on exports, the languages.
  function keepTyped(kind) {
    if (kind === "exportAuthor") {
      var a = settingsSheet.authorFieldRef.text.trim()
      if (a !== root.exportOpt("author", "")) root.setExportAuthor(a)
    } else if (kind === "languages") root.setLanguages(settingsSheet.languagesFieldRef.text)
  }
  // The typing rows' words as they are kept: on opening, and after a write.
  function fillTyped() {
    settingsSheet.authorFieldRef.text = root.exportOpt("author", "")
    settingsSheet.languagesFieldRef.text = root.languagesNow.join(", ")
  }

  // Del asks first, as a removal should: the calendar's address is gone
  // with it, and it was a paste away from a sign-in.
  function askRemoveCalendar(i) {
    if (i < 0 || i >= root.calendarCount) return
    if (root.settingsFieldKind === "rename") root.endRename()
    root.settingsFocus = i
    root.settingsAsking = i
    root.settingsNote = ""
  }

  // The keys every list shares (2026-11-25, the keyboard pass; the fixed
  // row "In every list" in Shortcuts.js): ↑↓ and j k a row, Home and End
  // the first and last. The row the key goes to, kept between `first` and
  // `last`; -2 when it is none of them. `step(at, dir)` walks past rows
  // that are not picked (a heading), when a list has them. PgUp and PgDn
  // go `page` rows at a time where a list is given one (Settings' long
  // lists, 2026-11-28), as they go a screenful in the switcher and export.
  function listStep(seq, at, first, last, step, page) {
    var by = step || function (i, d) { return Math.max(first, Math.min(last, i + d)) }
    if (seq === "Up" || seq === "K") return by(at, -1)
    if (seq === "Down" || seq === "J") return by(at, 1)
    if (seq === "Home") return step ? step(first - 1, 1) : first
    if (seq === "End") return step ? step(last + 1, -1) : last
    if (page > 0 && (seq === "PgUp" || seq === "PgDn")) {
      var d = seq === "PgUp" ? -1 : 1
      var to = at
      for (var n = 0; n < page; n++) {
        var next = by(to, d)
        if (next === to) break
        to = next
      }
      return to
    }
    return -2
  }


  function settingsKey(event) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    // While Del asks: Enter removes, ↑↓ keep it and move, any other key
    // keeps it and does nothing more (Space fetched it, R renamed it).
    if (root.settingsAsking >= 0 && seq !== "") {
      var asked = root.settingsAsking
      root.settingsAsking = -1
      if (seq === "Enter") { root.removeCalendar(asked); return true }
      if (seq !== "Up" && seq !== "Down" && seq !== "K" && seq !== "J") return true
    }
    if (root.fontPicking !== "" && root.fontKey(event)) return true      // the faces' list, open under its row
    var kind = root.settingsPicked()
    var typeRow = root.settingsTextKinds.indexOf(kind) >= 0
    if (seq === "Esc") {
      if (root.settingsFieldKind === "rename") root.endRename()
      // Typing in a row's box: out of it, the words as they were kept.
      else if (typeRow && root.settingsTyping) { root.settingsTyping = false; if (kind !== "field") root.fillTyped() }
      else if (root.settingsFilter !== "") root.clearSettingsFind()
      else root.toggleSettings()
      return true
    }
    if (root.settingsFieldKind === "rename") {
      if (seq === "Enter") { root.renameCalendar(settingsSheet.settingsFieldRef.text); return true }
      return false
    }
    // A row with a box, walked onto: Enter (or Space) goes into its box,
    // the words kept there; a paste goes in with what was copied.
    if (typeRow && !root.settingsTyping && root.settingsLive(root.settingsFocus)
        && (Sc.hit(event, "settingsChange") || (event.matches && event.matches(StandardKey.Paste)))) {
      root.startSettingsTyping(!!(event.matches && event.matches(StandardKey.Paste)))
      return true
    }
    var typing = typeRow && root.settingsTyping
    // A section at a time, and the find box, from any row.
    if (Sc.hit(event, "settingsSection")) { root.settingsSectionStep(1); return true }
    if (Sc.hit(event, "settingsSectionBack")) { root.settingsSectionStep(-1); return true }
    if (Sc.hit(event, "settingsFind") && !(typing && seq === "/")) { root.startSettingsFind(); return true }
    // The rows that type: only the arrows leave them (the letters, Home
    // and End are the field's own). The `k` and `j` here never matched: a
    // key is written as its capital (2026-11-25).
    var to = typing ? (seq === "Up" || seq === "Down" ? root.settingsMove(seq) : -2) : root.settingsMove(seq)
    if (to !== -2) { root.settingsFocus = to; return true }
    if (!typing && Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
    if (!root.settingsLive(root.settingsFocus)) return false
    if (typing) {
      if (seq !== "Enter") return false
      if (kind === "field") root.addCalendar(settingsSheet.settingsFieldRef.text)
      else { root.keepTyped(kind); root.settingsNote = kind === "languages" ? "kept: " + (root.languagesNow.join(", ") || "the config's") : "kept" }
      // Kept: the keys back on the list, j and k walking again.
      root.settingsTyping = false
      return true
    }
    if (Sc.hit(event, "settingsOpenFolder")) {
      if (kind === "notes") { root.openNotesFolder(); return true }
      if (kind === "inboxDir") { root.openFolder(root.inboxFolder); return true }
      if (kind === "exportDir") { root.openFolder(root.exportOpt("dir", "~/Downloads")); return true }
    }
    if (kind === "calendar") {
      if (Sc.hit(event, "settingsFetch")) { root.fetchCalendar(root.settingsFocus); return true }
      if (Sc.hit(event, "settingsForget")) { root.askRemoveCalendar(root.settingsFocus); return true }
      if (Sc.hit(event, "settingsShare")) { root.toggleShare(root.settingsFocus); return true }
      if (Sc.hit(event, "settingsRename")) { root.startRename(root.settingsFocus); return true }
    }
    // A row of a few choices (the pointer, the week, the size, the look,
    // the effort), as a level is picked in what it may do.
    if ((seq === "Left" || seq === "Right") && root.stepSetting(kind, seq === "Left" ? -1 : 1)) return true
    // Backspace on a face: back to the page's own.
    if ((kind === "font" || kind === "codeFont") && Sc.hit(event, "settingsForget")) { root.setFont(kind, ""); return true }
    if ((kind === "version" || kind === "updateMode" || kind === "updateCheck" || kind === "history") && Sc.hit(event, "settingsFetch")) { root.lookForUpdate(); return true }
    if (Sc.hit(event, "settingsChange")) { root.changeSetting(kind); return true }
    return false
  }
  // ↑↓ (j k), Home and End, PgUp and PgDn over the rows drawn or reachable,
  // in the order drawn; -2 for any other key.
  function settingsMove(seq) {
    var at = root.settingsFocus
    if (seq === "Up" || seq === "K") return root.settingsStep(at, -1)
    if (seq === "Down" || seq === "J") return root.settingsStep(at, 1)
    if (seq === "Home") { var f = root.settingsFirst(""); return f >= 0 ? f : at }
    if (seq === "End") { var e = root.settingsStep(-1, -1); return e >= 0 ? e : at }
    if (seq === "PgUp" || seq === "PgDn") {
      var to = at
      for (var n = 0; n < 4; n++) to = root.settingsStep(to, seq === "PgUp" ? -1 : 1)
      return to
    }
    return -2
  }

  // The find box over the rail: what is typed narrows every section's rows
  // at once; ↑↓ walk what it found, Enter changes or opens the picked one,
  // Tab goes down to the list, Esc empties it.
  function startSettingsFind() {
    root.settingsToMain()
    root.settingsFinding = true
    root.used("settings-find")
    Qt.callLater(root.focusSettingsSheet)
  }
  function clearSettingsFind() {
    settingsSheet.findFieldRef.text = ""
    root.settingsFinding = false
    Qt.callLater(root.focusSettingsSheet)
  }
  function settingsFindKey(event) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    if (seq === "Esc") {
      if (root.settingsFilter !== "") root.clearSettingsFind()
      else { root.settingsFinding = false; Qt.callLater(root.focusSettingsSheet) }
      return true
    }
    if (seq === "Tab" || seq === "Shift+Tab") {
      if (root.settingsFirst("") < 0) return true
      root.settingsFinding = false; Qt.callLater(root.focusSettingsSheet); return true
    }
    if (seq === "Up" || seq === "Down" || seq === "PgUp" || seq === "PgDn") {
      var to = root.settingsMove(seq)
      if (to !== -2) root.settingsFocus = to
      return true
    }
    if (seq === "Enter") {
      if (!root.settingsLive(root.settingsFocus)) return true
      root.settingsFinding = false
      var kind = root.settingsPicked()
      if (root.settingsTextKinds.indexOf(kind) < 0) root.changeSetting(kind)
      else root.settingsTyping = true            // found to be typed in: into its box
      if (root.settingsView === "main" && !root.whatsNewOpen && !root.keysOpen) Qt.callLater(root.focusSettingsSheet)
      return true
    }
    return false
  }

  // What the agent may do (Settings → The agent, picked and Enter; docs/agent.md,
  // "Actions, and how far each may go"): each kind at ask me, do it and
  // tell me, or never — the person's to set, kept in settings.json — with
  // its record, and past 9 of the last 10 accepted, the suggestion that it
  // could do more. Nothing is ever raised but by the person.
  property var autonomyData: null          // `longhand-agent autonomy`
  property int autonomyFocus: 0
  readonly property var autonomyLevels: ["ask", "do", "never"]

  function loadAutonomy() {
    if (!svc.configured) return
    if (autonomyProc.running) { autonomyProc.again = true; return }   // read again once it ends: what changed meanwhile counts
    autonomyProc.command = [svc.runner, "autonomy"]
    autonomyProc.running = true
  }

  // How Longhand feels, once a week (2026-11-18, the UX evaluation's F7;
  // agent/checkin.py, CheckinSheet.qml): never a pop-up — the dashboard
  // says it is due, and F or a click opens it; Settings has it too.
  property var checkinData: null            // `longhand-agent checkin`
  property var checkinAnswers: [0, 0, 0, 0, 0, 0, 0, 0]
  property int checkinFocus: 0
  property bool checkinFromDash: false
  readonly property int checkinLeft: root.checkinAnswers.filter(function (a) { return !a }).length
  readonly property bool checkinDue: !!root.checkinData && root.checkinData.due
  readonly property var checkinWeeks: root.checkinData ? root.checkinData.weeks.slice().reverse() : []
  function loadCheckin() {
    if (checkinProc.running) { checkinProc.again = true; return }   // read again once it ends: what changed meanwhile counts
    checkinProc.command = [svc.runner, "checkin"]
    checkinProc.running = true
  }
  Process {
    id: checkinProc
    // Asked while it ran (2026-11-26: a setting changed during a read was
    // never read, on a slow machine): once more when it ends.
    property bool again: false
    onExited: if (checkinProc.again) { checkinProc.again = false; Qt.callLater(function () { checkinProc.running = true }) }
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.checkinData = JSON.parse(text); root.readFailed("checkin", false) } catch (e) { root.readFailed("checkin", true) }
        // Read after the sheet opened: this week's answers, if kept and
        // nothing is answered yet.
        if (root.settingsOpen && root.settingsView === "checkin" && !root.checkinTouched) {
          root.fillCheckin()
          root.checkinFocus = Math.max(0, root.checkinAnswers.indexOf(0))
        }
      }
    }
  }
  // This week's answers, once kept: opened again, the sheet shows them to
  // change, not eight empty lines over a week already answered.
  function checkinKept() {
    var d = root.checkinData
    if (!d || d.due) return null
    var w = d.weeks.filter(function (x) { return x.week === d.week })[0]
    return w || null
  }
  function fillCheckin() {
    var w = root.checkinKept()
    root.checkinAnswers = w && w.answers ? w.answers.slice() : [0, 0, 0, 0, 0, 0, 0, 0]
  }
  property bool checkinAsking: false        // Del asked whether to skip the week, until Enter or Esc
  readonly property bool checkinTouched: root.checkinAnswers.some(function (a) { return a > 0 })
  function openCheckin(fromDash) {
    // From the dashboard only the check-in is read, not all of Settings.
    if (!root.settingsOpen) root.toggleSettings(!!fromDash)
    root.checkinFromDash = !!fromDash
    root.settingsView = "checkin"
    root.checkinAsking = false
    root.fillCheckin()
    root.checkinFocus = Math.max(0, root.checkinAnswers.indexOf(0))
    root.used("checkin", fromDash ? "dash" : "settings")
    root.loadCheckin()
    Qt.callLater(function () { if (root.checkinSheet) root.checkinSheet.checkinKeysRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
  }
  function closeCheckin() {
    root.checkinAsking = false
    if (root.checkinFromDash) { root.checkinFromDash = false; root.toggleSettings() }   // back where it came from
    else root.closeNotebook()                                                           // to Settings' list
  }
  function setCheckin(i, step, advance) {
    var a = root.checkinAnswers.slice()
    a[i] = step
    root.checkinAnswers = a
    if (advance && i < a.length - 1) root.checkinFocus = i + 1
  }
  function checkinKey(event) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    var f = root.checkinFocus, n = root.checkinAnswers.length
    // Skipping asks first once anything is answered, or the week was kept:
    // Del wiped seven answers, or a kept week, at a touch (2026-11-28).
    if (root.checkinAsking && seq !== "") {
      root.checkinAsking = false
      if (seq === "Enter") { root.skipCheckin(); return true }
      return true
    }
    if (seq === "Esc") { root.closeCheckin(); return true }
    var to = root.listStep(seq, f, 0, n - 1)
    if (to !== -2) { root.checkinFocus = to; return true }
    if (Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
    var less = Sc.hit(event, "checkinLess")
    if (less || Sc.hit(event, "checkinMore")) {
      // An empty line's first ← or → lands on the middle, "neither": it
      // jumped past it to 3 or 5, so the middle took two keys.
      var cur = root.checkinAnswers[f]
      root.setCheckin(f, cur ? Math.max(1, Math.min(7, cur + (less ? -1 : 1))) : 4, false)
      return true
    }
    if (/^[1-7]$/.test(seq)) { root.setCheckin(f, parseInt(seq, 10), true); return true }
    if (Sc.hit(event, "checkinKeep")) { root.keepCheckin(); return true }
    // Backspace clears the line; Del (or Shift+Backspace) skips the week.
    if (Sc.hit(event, "checkinClear")) { root.setCheckin(f, 0, false); return true }
    if (Sc.hit(event, "checkinSkip")) { root.askSkipCheckin(); return true }
    return false
  }
  function askSkipCheckin() {
    if (checkinSaveProc.running) return
    var kept = root.checkinKept()
    if (root.checkinTouched || (kept && !kept.skipped)) root.checkinAsking = true
    else root.skipCheckin()
  }
  function keepCheckin() {
    if (checkinSaveProc.running) return                 // one save at a time: Enter twice kept the week twice
    if (root.checkinLeft > 0) {
      root.checkinFocus = root.checkinAnswers.indexOf(0)
      root.showHint(root.checkinLeft + (root.checkinLeft === 1 ? " line" : " lines") + " to go")
      return
    }
    checkinSaveProc.command = [svc.runner, "checkin", "--answers", root.checkinAnswers.join(",")]
    checkinSaveProc.kept = true
    checkinSaveProc.running = true
  }
  function skipCheckin() {
    root.checkinAsking = false
    if (checkinSaveProc.running) return
    checkinSaveProc.command = [svc.runner, "checkin", "--skip"]
    checkinSaveProc.kept = false
    checkinSaveProc.running = true
  }
  Process {
    id: checkinSaveProc
    property bool kept: false
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") root.showHint("not kept — " + Queue.failure(text)) }
    onExited: function (code, status) {
      if (code !== 0) return
      root.showHint(checkinSaveProc.kept ? "kept — thank you; next week's is due Monday" : "skipped this week")
      root.loadCheckin()
      root.closeCheckin()
    }
  }
  function signed(x) { return (x > 0 ? "+" : x < 0 ? "−" : "±") + Math.abs(x).toFixed(1) }
  function sayCheckinWeek(w) {
    var a = w.acted || {}
    var agent = a.made > 0 ? "the agent: " + a.acted + " of " + a.made + " acted on (" + Math.round(a.share * 100) + "%)" : "the agent proposed nothing"
    return w.week.replace("-W", " week ") + "    "
      + (w.skipped ? "skipped" : "practical " + root.signed(w.pragmatic) + " · pleasant " + root.signed(w.hedonic))
      + "    ·  " + agent
  }
  function sayCheckin() {
    var d = root.checkinData
    if (!d) return root.sayUnread("checkin")
    var last = d.weeks.length > 0 ? d.weeks[d.weeks.length - 1] : null
    return d.due ? "This week: not answered yet" + (last && !last.skipped ? " · last: practical " + root.signed(last.pragmatic) + ", pleasant " + root.signed(last.hedonic) : "")
      : !last ? "This week: not due yet"   // not due, and no week kept yet: nothing to read (was a TypeError on every redraw)
      : last.skipped ? "This week: skipped" : "This week: practical " + root.signed(last.pragmatic) + " · pleasant " + root.signed(last.hedonic)
  }

  // Which model answers (Settings → The agent, 2026-11-29): the first
  // run's model question again (ModelSheet.qml), so a "not now" is undone,
  // or the model changed, without editing config.json.
  function openModel() {
    root.settingsView = "model"
    root.used("model")
    Qt.callLater(root.focusSetupKeys, "modelSheet")
  }
  function closeModel() {
    root.settingsView = "main"
    Qt.callLater(root.focusSettingsSheet)
  }
  // Where the notes are (Settings → Your notes, 2026-11-29): the first
  // run's folder question again (ModelSheet.qml, view "notes"), so a wrong
  // folder on the first day is undone without editing config.json; and the
  // folder itself, opened in the system's file manager.
  function openNotes() {
    root.settingsView = "notes"
    root.used("notes-folder")
    Qt.callLater(root.focusSetupKeys, "notesSheet")
  }
  function closeNotes() { root.closeModel() }
  // The notes folder not there (a moved or renamed folder, the problem's
  // card): the same question, in Settings, from the card's button or key.
  function chooseNotes() {
    if (!root.settingsOpen) root.toggleSettings()
    root.openNotes()
  }
  function openNotesFolder() {
    if (!svc.config || !svc.config.vault) return
    root.used("notes-folder", "open")
    Qt.openUrlExternally(Links.fileUrl(String(svc.config.vault)))
  }
  function sayNotes() {
    var c = svc.config
    if (!c || !c.vault) return ""
    var home = (Quickshell.env("HOME") || "").replace(/[\\/]+$/, "")
    var v = String(c.vault), shown = home !== "" && v.indexOf(home + "/") === 0 ? "~" + v.slice(home.length) : v
    var d = c.daily && c.daily.dir ? c.daily.dir : ""
    return shown + (d !== "" ? " · each day's note in " + d + "/" : "")
  }
  function sayModel() {
    var m = svc.config && svc.config.model !== undefined ? String(svc.config.model) : ""
    if (m === "none") return "No model: the agent is off"
    var by = m.indexOf("claude-code/") === 0 ? "Claude Code" : m.indexOf("codex/") === 0 ? "Codex"
      : m.indexOf("antigravity/") === 0 ? "Antigravity" : "opencode"
    return "Answering through " + by + (m !== "" ? " (" + m + ")" : "")
  }

  function openAutonomy() {
    root.settingsView = "autonomy"
    root.used("autonomy")
    root.loadAutonomy()
    Qt.callLater(function () { if (root.autonomySheet) root.autonomySheet.autonomyKeysRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
  }

  function sayLevel(level) { return level === "do" ? "do it and tell me" : level === "never" ? "never" : "ask me" }

  function sayRecord(k) {
    if (!k || k.answered === 0) return k && k.ask_only ? "a question only: ticking is yours" : "nothing answered yet"
    var r = "you accepted " + k.accepted + " of the last " + k.answered
    if (k.suggest && k.level === "ask") r += " — it could do this and tell you"
    return k.ask_only ? r + " · a question only" : r
  }

  function setAutonomy(kind, level) {
    var cur = root.readSettings()
    var a = {}
    var was = cur.autonomy || {}
    for (var k in was) a[k] = was[k]
    a[kind] = level
    cur.autonomy = a
    root.used("autonomy", kind + "=" + level)
    // Shown at once; the runner's answer follows.
    var d = root.autonomyData ? JSON.parse(JSON.stringify(root.autonomyData)) : null
    if (d) d.kinds.forEach(function (x) { if (x.kind === kind) x.level = level })
    root.autonomyData = d
    if (autonomyProc.running) autonomyProc.again = true                // what it reads now is from before
    root.saveSettings(cur, root.loadAutonomy)
  }

  function stepAutonomy(d, round) {
    var ks = root.autonomyData ? root.autonomyData.kinds : []
    var k = ks[root.autonomyFocus]
    if (!k) return
    var levels = k.ask_only ? ["ask", "never"] : root.autonomyLevels
    var i = Math.max(0, levels.indexOf(k.level))
    var next = levels[round ? (i + d + levels.length) % levels.length : Math.max(0, Math.min(levels.length - 1, i + d))]
    if (next !== k.level) root.setAutonomy(k.kind, next)
  }

  // Every kind back to ask me (2026-12-09): asked twice, the second within
  // a few seconds, since nothing undoes it but setting each again.
  property double autonomyResetAsked: 0
  readonly property bool autonomyRaised: !!root.autonomyData && root.autonomyData.kinds.some(function (x) { return x.level !== "ask" })
  function resetAutonomy() {
    if (!root.autonomyRaised) { root.showHint("every kind is at ask me already"); return }
    if (Date.now() - root.autonomyResetAsked > 4000) {
      root.autonomyResetAsked = Date.now()
      root.showHint("every kind back to ask me? · " + root.keyName("autonomyReset") + " again")
      return
    }
    root.autonomyResetAsked = 0
    var cur = root.readSettings()
    var a = {}
    var d = JSON.parse(JSON.stringify(root.autonomyData))
    d.kinds.forEach(function (x) { a[x.kind] = "ask"; x.level = "ask" })
    cur.autonomy = a
    root.used("autonomy", "reset")
    root.autonomyData = d
    if (autonomyProc.running) autonomyProc.again = true
    root.saveSettings(cur, root.loadAutonomy)
    root.showHint("every kind is at ask me")
  }

  function autonomyKey(event) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    var n = root.autonomyData ? root.autonomyData.kinds.length : 0
    if (seq === "Esc") { root.closeNotebook(); return true }
    var to = root.listStep(seq, root.autonomyFocus, 0, Math.max(0, n - 1), null, 5)
    if (to !== -2) { root.autonomyFocus = to; return true }
    if (Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
    if (Sc.hit(event, "autonomyLess")) { root.stepAutonomy(-1, false); return true }
    if (Sc.hit(event, "autonomyMore")) { root.stepAutonomy(1, false); return true }
    // Space and Enter go round, as on the pointer's row: at never they
    // did nothing (2026-11-28).
    if (Sc.hit(event, "autonomyNext")) { root.stepAutonomy(1, true); return true }
    if (Sc.hit(event, "autonomyReset")) { root.resetAutonomy(); return true }
    return false
  }

  // What the agent knows (Settings → The agent): its notebook line by line,
  // each one to correct or forget, the student's answers, and their
  // corrections (docs/agent.md, slice 3). The runner does the writing and
  // keeps the record in corrections.md, which the agent reads every run
  // and never writes; the page only asks.
  property var notebookData: null           // `longhand-agent notebook`
  property int notebookFocus: -1
  property bool notebookCorrecting: false
  property string notebookNote: ""
  readonly property var notebookList: root.notebookRows(root.notebookData)

  function notebookRows(d) {
    var out = []
    if (!d) return out
    d.files.forEach(function (f) {
      out.push({ kind: "head", text: f.title, file: f.file, depth: 0 })
      f.lines.forEach(function (l) { out.push({ kind: "line", text: l.text, file: l.file, depth: l.depth }) })
    })
    if (d.answers.length > 0) {
      out.push({ kind: "head", text: "What you told it", file: "", depth: 0 })
      d.answers.forEach(function (a) { out.push({ kind: "answer", text: a.text, file: "answers.md", depth: 0 }) })
    }
    if (d.corrections.length > 0) {
      out.push({ kind: "head", text: "Your corrections", file: "", depth: 0 })
      d.corrections.forEach(function (c) {
        out.push({ kind: "correction", n: c.n, file: c.file, depth: 0,
                   text: c.how === "forget" ? "forget “" + c.text + "”" : "“" + c.text + "” → “" + c.to + "”",
                   note: c.date + " · " + c.file })
      })
    }
    return out
  }

  // What the agent may search (Settings, picked and Enter; docs/agent.md, "The day
  // conversation"): each folder of the vault, on or off, the student's to
  // set in settings.json (`searchFolders`). Private notes and blocks,
  // `_Secrets`, other types and documents of identity, money, health,
  // contracts or secrets are never searched, whatever is switched on.
  property var searchData: null         // `longhand-agent search --folders`
  property int searchFocus: 0

  function loadSearchFolders() {
    if (!svc.configured) return
    if (searchFoldersProc.running) { searchFoldersProc.again = true; return }   // read again once it ends: what changed meanwhile counts
    searchFoldersProc.command = [svc.runner, "search", "--folders"]
    searchFoldersProc.running = true
  }

  function openSearchFolders() {
    root.settingsView = "search"
    root.used("search-folders")
    root.loadSearchFolders()
    root.loadHorizon()
    if (root.searchFocus < 0 && !root.horizonData) root.searchFocus = 0
    Qt.callLater(function () { if (root.searchSheet) root.searchSheet.searchKeysRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
  }

  function saySearchFolders() {
    var d = root.searchData
    if (!d) return root.sayUnread("search")
    var on = d.folders.filter(function (f) { return f.on })
    return "It may search " + on.length + " of " + d.folders.length + " folders."
  }

  function toggleSearchFolder(i) {
    var f = root.searchData ? root.searchData.folders[i] : null
    if (!f) return
    var cur = root.readSettings()
    var s = {}
    var was = cur.searchFolders || {}
    for (var k in was) s[k] = was[k]
    s[f.folder] = !f.on
    cur.searchFolders = s
    root.used("search-folders", f.folder + "=" + (!f.on ? "on" : "off"))
    var d = JSON.parse(JSON.stringify(root.searchData))
    d.folders[i].on = !f.on
    root.searchData = d
    if (searchFoldersProc.running) searchFoldersProc.again = true      // what it reads now is from before
    root.saveSettings(cur, root.loadSearchFolders)
  }
  Process {
    id: searchFoldersProc
    // Asked while it ran (2026-11-26: a setting changed during a read was
    // never read, on a slow machine): once more when it ends.
    property bool again: false
    onExited: if (searchFoldersProc.again) { searchFoldersProc.again = false; Qt.callLater(function () { searchFoldersProc.running = true }) }
    // A read a change has overtaken (asked again while it ran) is not
    // drawn: it would put the old state back over the one just shown, and
    // the next Space would flip it the wrong way (2026-11-30).
    stdout: StdioCollector { onStreamFinished: { if (searchFoldersProc.again) return; try { root.searchData = JSON.parse(text); root.readFailed("search", false) } catch (e) { root.readFailed("search", true) } } }
  }

  function searchFoldersKey(event) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    var n = root.searchData ? root.searchData.folders.length : 0
    if (seq === "Esc") { root.closeNotebook(); return true }
    // Row -1 is the horizon, above the folders, once it is read (a row
    // not drawn held the keys).
    var to = root.listStep(seq, root.searchFocus, root.horizonData ? -1 : 0, Math.max(0, n - 1), null, 8)
    if (to !== -2) { root.searchFocus = to; return true }
    if (Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
    if (root.searchFocus < 0) {
      var months = Sc.hit(event, "horizonEarlier") ? -1 : Sc.hit(event, "horizonLater") ? 1
        : Sc.hit(event, "horizonYearEarlier") ? -12 : Sc.hit(event, "horizonYearLater") ? 12 : 0
      if (months !== 0) { root.moveHorizon(months); return true }
      if (Sc.hit(event, "horizonDefault")) { root.setHorizon(""); return true }
      if (Sc.hit(event, "foldersSwitch")) { root.setHorizonAttach(!root.horizonAttach); return true }
      return false
    }
    if (Sc.hit(event, "foldersSwitch")) { root.toggleSearchFolder(root.searchFocus); return true }
    return false
  }

  // A reply's citations — `path` line N, or p. N — made links: a daily
  // note opens at that line, any other file in its own application.
  // A link's address with its parentheses written as %28 %29: a quote's
  // "(MOS)" closed the markdown link early and spilled the rest of it
  // into the answer (2026-11-16).
  function linkPart(s) { return encodeURIComponent(s).replace(/\(/g, "%28").replace(/\)/g, "%29") }
  // Not inside a fenced block of code (2026-11-28): a path written there
  // came out as "[name](cite:…)" in the code.
  function linkCitations(text) {
    var parts = String(text || "").split(/(^\s*(?:```|~~~)[^\n]*\n[\s\S]*?(?:\n\s*(?:```|~~~)[^\n]*(?=\n|$)|(?![\s\S])))/m)
    return parts.map(function (part, i) { return i % 2 === 1 ? part : root.linkCitationsIn(part) }).join("")
  }
  function linkCitationsIn(text) {
    var t = String(text || "")
    // The agent writes the page first as often as the path first:
    // “its words” (p. 8, `path.pdf`) was left a bare link to the file, no
    // page, no words (2026-11-22, every quote with a path in the log was
    // written so). Put in the one order before reading it.
    t = t.replace(/(“[^”\n]{3,300}”\s*)\(p\.\s*(\d+),?\s*(`[^`\n]+\.pdf`)\)/g, "$1($3, p. $2)")
    // Another paper's words, “its exact words” (`path.pdf`, p. 12), in any
    // chat (2026-11-19, a paper pointed at with `@`): it opens there, the
    // words lit a moment. The paper whose room this is: its own quote,
    // shown on its page and beside the answer.
    t = t.replace(/“([^”\n]{3,300})”\s*\(`([^`\n]+\.pdf)`,?\s*p\.\s*(\d+)\)/g, function (m, words, path, n) {
      if (root.paper.room && path === root.paper.rel)
        return "[“" + words + "” (p. " + n + ")](quote:" + n + ":" + root.linkPart(words) + ")"
      return "[“" + words + "” (" + root.fileName(path) + ", p. " + n + ")](pquote:"
        + n + ":" + root.linkPart(path) + ":" + root.linkPart(words) + ")"
    })
    // In a paper's chat, “its exact words” (p. 12) shows them on the page
    // (not one made a link above: its label ends "(p. 12)]").
    if (root.paper.room)
      t = t.replace(/“([^”\n]{3,300})”\s*\(p\.\s*(\d+)\)(?!\])/g, function (m, words, n) {
        return "[“" + words + "” (p. " + n + ")](quote:" + n + ":" + root.linkPart(words) + ")"
      })
    return t.replace(/`([^`\n]+\.(?:md|txt|pdf))`(?:,?\s*(line|p\.)\s*(\d+))?/g, function (m, path, kind, n) {
      var label = (/\.txt$/i.test(path) ? path.replace(/^.*\//, "") : root.fileName(path)) + (n ? (kind === "line" ? " · line " : " · p. ") + n : "")
      return "[" + label + "](cite:" + root.linkPart(path) + (n ? "#" + n : "") + ")"
    })
  }

  property int pendingLine: -1
  // A chat's source Ctrl+clicked or middle clicked: in a tab, as in every
  // list (ChatTurn sets chatTabClick on a Ctrl press; the link comes after).
  property bool chatTabClick: false
  function openCitationTab(link) {
    var m = /^cite:([^#]+)(?:#(\d+))?$/.exec(String(link))
    var path = m ? decodeURIComponent(m[1]) : ""
    if (!m || !/\.(md|pdf)$/i.test(path)) { root.openCitation(link, true); return }
    root.used("citation", "tab")
    root.openInTab(path, "", /\.pdf$/i.test(path) && m[2] ? parseInt(m[2]) : 0)
  }
  function openCitation(link, here) {
    if (!here && root.chatTabClick) { root.chatTabClick = false; root.openCitationTab(link); return }
    var q = /^quote:(\d+):(.*)$/.exec(String(link))
    if (q) { root.used("paper-talk", "quote"); if (root.paper.item) root.paper.item.flash(parseInt(q[1]), decodeURIComponent(q[2])); return }
    var pq = /^pquote:(\d+):([^:]+):(.*)$/.exec(String(link))
    if (pq) {
      var prel = decodeURIComponent(pq[2]), ppage = parseInt(pq[1]), pwords = decodeURIComponent(pq[3])
      root.used("paper-talk", "quote-other")
      if (root.pdfShown && prel === root.pdfRel) { pdfPane.flash(ppage, pwords); return }
      if (root.paper.besideOn && prel === root.paper.rel) { root.paper.item.flash(ppage, pwords); return }
      root.openPdf(prel, { flash: { page: ppage, words: pwords } })
      return
    }
    var m = /^cite:([^#]+)(?:#(\d+))?$/.exec(String(link))
    if (!m) return
    var path = decodeURIComponent(m[1])
    var line = m[2] ? parseInt(m[2]) : -1
    var daily = svc.config && svc.config.daily ? svc.config.daily.dir : ""
    root.used("citation")
    if (daily !== "" && path.indexOf(daily + "/") === 0 && /\.md$/.test(path) && path.slice(daily.length + 1).indexOf("/") < 0) {
      var stem = path.slice(daily.length + 1).replace(/\.md$/, "")
      if (root.toTab(path, { line: line })) return
      root.pendingLine = line
      if (stem === svc.noteDate && svc.ready) root.landOnLine()
      else root.openNote(stem)
      return
    }
    if (/\.md$/i.test(path)) {
      if (root.toTab(path, { line: line })) return
      root.pendingLine = line
      var ro = svc.agentRoot !== "" && (path === svc.agentRoot || path.indexOf(svc.agentRoot + "/") === 0)
      if (path === svc.filePath && svc.ready) { root.showNote(); root.landOnLine() }
      else root.openFile(path, ro)
      return
    }
    if (/\.pdf$/i.test(path)) {
      // Kept until it is open and fitted (2026-11-27: a PDF not open yet
      // dropped the jump, its pages not read by the next moment).
      root.openPdf(path, line > 0 ? { page: line } : null)
      return
    }
    Qt.openUrlExternally(Links.fileUrl(svc.config.vault + "/" + path))
  }

  function jumpToMark(id) {
    if (id && root.paper.besideOn) root.paper.item.showMark(id)
    else if (id && root.pdfShown) pdfPane.showMark(id)
  }

  function jumpToRef(r) {
    if (!r) return
    if (r.file) {
      if (/\.pdf$/i.test(r.file)) root.openPdf(r.file)
      else root.openFile(r.file, svc.agentRoot !== "" && (r.file === svc.agentRoot || r.file.indexOf(svc.agentRoot + "/") === 0))
      return
    }
    if (r.date && r.line !== undefined && r.line >= 0) {
      root.pendingLine = r.line + 1
      if (r.date === svc.noteDate && svc.ready) {
        if (root.pdfShown) { root.remember(); pdfPane.keep(); root.pdfRel = ""; root.middleMoves() }
        root.showNote(); root.landOnLine()
      }
      else root.openNote(r.date)
      return
    }
    if (r.hash) {
      // Another day's block: that day's note, then the block once it has
      // loaded (2026-11-28: it opened at the top).
      if (r.date && r.date !== svc.noteDate) { root.pendingHash = r.hash; root.openNote(r.date); return }
      var blks = Blocks.split(editor.text)
      for (var i = 0; i < blks.length; i++) {
        if (blks[i].hash === r.hash) {
          if (root.pdfShown) { root.remember(); pdfPane.keep(); root.pdfRel = ""; root.middleMoves() }
          root.showNote()
          var row = editor.rows[blks[i].start]
          if (row) editor.setCursor(row.start, true)
          return
        }
      }
    }
  }

  property string pendingHash: ""
  function landOnLine() {
    if (root.pendingHash !== "" && svc.ready) {
      var h = root.pendingHash
      root.pendingHash = ""
      var b = root.blockBounds(h)
      var row = b ? editor.rows[b.start] : null
      if (row) { editor.setCursor(row.start, true); return }
      root.showHint("that block is no longer in this note as it was")
    }
    if (root.pendingLine < 0) root.pendingWords = ""
    if (root.pendingLine < 0 || !svc.ready) return
    var i = Math.min(root.pendingLine - 1, editor.rows.length - 1)
    root.pendingLine = -1
    var words = root.pendingWords
    root.pendingWords = ""
    var r = editor.rows[Math.max(0, i)]
    if (!r) return
    editor.setCursor(r.start, true)
    // From the switcher's `? words`: the first of them selected in the
    // line, so the eye lands on it, not somewhere in a long paragraph.
    if (words === "") return
    var end = editor.text.indexOf("\n", r.start)
    var m = Switch.firstSpan(editor.text.slice(r.start, end < 0 ? editor.text.length : end), words)
    if (m) editor.select(r.start + m.a, r.start + m.b)
  }
  property string pendingWords: ""

  // Under an answer of the day's: what it searched for and read.
  function sayFetched(t) {
    if (!t) return ""
    var bits = []
    ;(t.searched || []).forEach(function (s) { bits.push("searched “" + s.words + "”" + (s.hits && s.hits.length ? "" : " (nothing)")) })
    ;(t.files || []).forEach(function (f) { bits.push("read " + root.fileName(f.path)) })
    // What it looked back at in the conversation (2026-11-21).
    ;(t.recalled || []).forEach(function (r) {
      var when = r.day ? new Date(r.day + "T12:00:00") : null
      bits.push("looked back" + (when ? " at " + Qt.formatDate(when, "ddd d MMM") : "") + (r.words ? " for “" + r.words + "”" : "")
        + (r.turns ? "" : " (nothing)"))
    })
    // Unlisted open boxes the agent fetched itself (2026-12-10).
    ;(t.boxes || []).forEach(function (b) {
      var parts = []
      if (b.project) parts.push(b.project === "no course" ? "no-course boxes" : "#" + b.project + " boxes")
      if (b.late) parts.push("late boxes")
      if (b.words) parts.push("“" + b.words + "”")
      bits.push("checked " + (parts.length ? parts.join(" · ") : "open boxes") + (b.count ? " (" + b.count + ")" : " (none)"))
    })
    var docs = root.sayReads(t)
    if (docs !== "") bits.push(docs)
    // Documents it was asked to file: moved at once, so said, not a card.
    ;(t.filed || []).forEach(function (f) { bits.push("filed “" + f.name.replace(/\.pdf$/i, "") + "” in #" + f.project) })
    ;(t.unfiled || []).forEach(function (x) { bits.push("not filed: " + x) })
    var held = Say.sayWithheld(t.withheld)
    if (held !== "") bits.push(held)
    return bits.join(" · ")
  }

  // Said as it is (2026-11-28): "most" was said with one kind left to ask.
  function sayAutonomy() {
    var d = root.autonomyData
    if (!d) return root.sayUnread("autonomy")
    var n = d.kinds.length
    var ask = d.kinds.filter(function (k) { return k.level === "ask" }).length
    var done = d.kinds.filter(function (k) { return k.level === "do" }).length
    var never = n - ask - done
    if (ask === n) return "It asks before every action."
    var parts = []
    if (ask > 0) parts.push("it asks before " + ask + " of " + n + " kinds of action")
    if (done > 0) parts.push((ask > 0 ? "" : "it ") + "does " + done + " and tells you")
    if (never > 0) parts.push(parts.length > 0 ? "may never do " + never : "it may do none of them")
    var t = parts.join("; ")
    return t.charAt(0).toUpperCase() + t.slice(1) + "."
  }

  function sayNotebook() {
    var d = root.notebookData
    if (!d) return root.sayUnread("notebook")
    var n = 0
    d.files.forEach(function (f) { n += f.lines.length })
    var a = d.answers.length, c = d.corrections.length
    var yours = []
    if (a > 0) yours.push(a + (a === 1 ? " answer" : " answers"))
    if (c > 0) yours.push(c + (c === 1 ? " correction" : " corrections"))
    // Answers and corrections are kept too: "nothing" was said beside them.
    if (n === 0) return yours.length === 0 ? "It has written nothing down yet." : "It has written nothing down yet; it keeps " + yours.join(" and ") + " of yours."
    return "It keeps " + n + (n === 1 ? " note" : " notes") + " in " + d.files.length + (d.files.length === 1 ? " file" : " files")
      + (yours.length > 0 ? ", with " + yours.join(" and ") + " of yours" : "") + "."
  }

  function loadNotebook() {
    if (notebookProc.running) { notebookProc.again = true; return }   // read again once it ends: what changed meanwhile counts
    notebookProc.command = [svc.runner, "notebook"]
    notebookProc.running = true
  }
  Process {
    id: notebookProc
    // Asked while it ran (2026-11-26: a setting changed during a read was
    // never read, on a slow machine): once more when it ends.
    property bool again: false
    onExited: if (notebookProc.again) { notebookProc.again = false; Qt.callLater(function () { notebookProc.running = true }) }
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.notebookData = JSON.parse(text); root.readFailed("notebook", false) } catch (e) { root.readFailed("notebook", true); root.notebookNote = "the runner did not answer" }
        var rows = root.notebookList
        if (root.notebookFocus >= rows.length || (rows[root.notebookFocus] && rows[root.notebookFocus].kind === "head"))
          root.notebookFocus = root.nextNotebookRow(Math.min(root.notebookFocus, rows.length), -1)
        if (root.notebookFocus < 0 || !rows[root.notebookFocus] || rows[root.notebookFocus].kind === "head")
          root.notebookFocus = root.nextNotebookRow(-1, 1)
      }
    }
  }

  function nextNotebookRow(from, dir) {
    var rows = root.notebookList
    for (var i = from + dir; i >= 0 && i < rows.length; i += dir)
      if (rows[i].kind !== "head") return i
    return from
  }

  function openNotebook() {
    root.settingsView = "notebook"
    root.notebookNote = ""
    root.notebookCorrecting = false
    root.notebookAsking = false
    root.used("notebook")
    root.loadNotebook()
    if (root.notebookFocus < 0 || root.notebookFocus >= root.notebookList.length
        || root.notebookList[root.notebookFocus].kind === "head")
      root.notebookFocus = root.nextNotebookRow(-1, 1)
    Qt.callLater(function () { if (root.notebookSheet) root.notebookSheet.notebookKeysRef.forceActiveFocus() })   // the sheet may be gone by then (Later.qml)
  }

  function closeNotebook() {
    root.settingsView = "main"
    root.notebookCorrecting = false
    root.notebookAsking = false
    Qt.callLater(root.focusSettingsSheet)
  }

  function pickNotebook(i) {
    if (i < 0 || i >= root.notebookList.length || root.notebookList[i].kind === "head") return
    root.notebookFocus = i
    root.notebookAsking = false          // the question was about the line picked before
    root.notebookCorrecting = false
    notebookSheet.notebookKeysRef.forceActiveFocus()
  }

  function startCorrect() {
    var row = root.notebookList[root.notebookFocus]
    if (!row) return
    if (row.kind !== "line") {
      root.notebookNote = row.kind === "answer" ? "an answer is yours: forget it, and answer again when it asks"
        : "a correction is taken back, not corrected: " + root.keyName("notebookForget")
      return
    }
    root.notebookNote = ""
    root.notebookCorrecting = true
    notebookSheet.notebookFieldRef.text = row.text
    Qt.callLater(function () { var s = root.notebookSheet; if (s) { s.notebookFieldRef.forceActiveFocus(); s.notebookFieldRef.selectAll() } })
  }

  // One at a time, in the order asked: a second forget or correction while
  // the first was written was dropped (2026-11-26, Windows CI).
  function notebookAct(args, note, event) {
    notebookActProc.queue = notebookActProc.queue.concat([{ args: args, note: note }])
    root.used("notebook", event)
    root.nextNotebookAct()
  }
  function nextNotebookAct() {
    if (notebookActProc.running || notebookActProc.queue.length === 0) return
    var j = notebookActProc.queue[0]
    notebookActProc.queue = notebookActProc.queue.slice(1)
    root.notebookPendingNote = j.note
    notebookActProc.command = [svc.runner, "notebook"].concat(j.args)
    notebookActProc.running = true
  }
  Process {
    id: notebookActProc
    property var queue: []
    onExited: Qt.callLater(root.nextNotebookAct)
    stdout: StdioCollector {
      onStreamFinished: {
        if (text.trim() !== "") root.notebookNote = root.notebookPendingNote
        root.loadNotebook()
      }
    }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") root.notebookNote = text.trim().replace(/^longhand-agent: /, "") }
  }
  property string notebookPendingNote: ""

  function saveCorrection(text) {
    var row = root.notebookList[root.notebookFocus]
    var to = text.replace(/\s+/g, " ").trim()
    root.notebookCorrecting = false
    notebookSheet.notebookKeysRef.forceActiveFocus()
    if (!row || row.kind !== "line" || to === "" || to === row.text) return
    root.notebookAct(["correct", "--file", row.file, "--text=" + row.text, "--to=" + to], "corrected — it keeps your words from now on", "correct")
  }

  // Del asks first ("Forget this note? Enter / Esc"), as removing a
  // calendar does: forgotten stays forgotten.
  property bool notebookAsking: false
  // Asked about one line: another picked lets the question go (Enter on
  // the next line forgot it, 2026-11-28).
  onNotebookFocusChanged: root.notebookAsking = false
  function askForgetNote() {
    var row = root.notebookList[root.notebookFocus]
    if (!row || (row.kind !== "line" && row.kind !== "answer" && row.kind !== "correction")) return
    root.notebookNote = ""
    root.notebookAsking = true
  }

  function forgetNote() {
    root.notebookAsking = false
    var row = root.notebookList[root.notebookFocus]
    if (!row) return
    if (row.kind === "correction")
      root.notebookAct(["take-back", "--n", String(row.n)], "taken back — the agent is no longer held to it", "take-back")
    else if (row.kind === "answer")
      root.notebookAct(["forget", "--file", row.file, "--text=" + row.text], "forgotten — it may ask again", "forget-answer")
    else if (row.kind === "line")
      root.notebookAct(["forget", "--file", row.file, "--text=" + row.text], "forgotten — it stays forgotten", "forget")
  }

  function notebookKey(event) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    if (root.notebookCorrecting) {
      if (seq === "Esc") { root.notebookCorrecting = false; notebookSheet.notebookKeysRef.forceActiveFocus(); return true }
      if (seq === "Enter") { root.saveCorrection(notebookSheet.notebookFieldRef.text); return true }
      return false
    }
    // While Del asks: Enter forgets, ↑↓ keep it and move, any other key
    // keeps it and does nothing more.
    if (root.notebookAsking && seq !== "") {
      root.notebookAsking = false
      if (seq === "Enter") { root.forgetNote(); return true }
      if (seq !== "Up" && seq !== "Down" && seq !== "K" && seq !== "J") return true
    }
    if (seq === "Esc") { root.closeNotebook(); return true }
    var to = root.listStep(seq, root.notebookFocus, 0, root.notebookList.length - 1, root.nextNotebookRow, 6)
    if (to !== -2) { root.notebookFocus = to; return true }
    if (Sc.hit(event, "keysHere")) { root.toggleKeys(); return true }
    if (seq === "Enter" || Sc.hit(event, "notebookCorrect")) { root.startCorrect(); return true }
    if (Sc.hit(event, "notebookForget")) { root.askForgetNote(); return true }
    return false
  }

  // The calendars as settings.json keeps them (the addresses live only
  // there, never in what the runner reports); the first version's single
  // address reads as one calendar whose classes only the agent sees.
  function readSettings() {
    try { return JSON.parse(settingsFile.text()) || {} } catch (e) { return {} }
  }

  function calendarList() {
    var cur = root.readSettings()
    if (Array.isArray(cur.calendars)) return cur.calendars.filter(function (c) { return c && c.url })
    if (cur.timetable) return [{ name: "Timetable", url: cur.timetable, agent: "classes" }]
    return []
  }

  // settings.json, written in one place (2026-11-28, the settings pass):
  // merged by the caller, never replaced, and what reads it again (the
  // runner) is asked only once this write is on disk. The horizon, what it
  // may do and what it may search asked the runner at once, which could
  // read the file before the write and put the old setting back on the
  // screen; only the calendars waited, in a single slot a second write
  // could take.
  function saveSettings(cur, then) {
    root.settingsData = cur
    var text = JSON.stringify(cur, null, 2) + "\n"
    if (text === settingsFile.text()) { if (then) Qt.callLater(then); return }   // nothing to write: nothing to wait for
    root.settingsWrites++
    if (then) root.settingsAfter = root.settingsAfter.concat([{ n: root.settingsWrites, then: then }])
    settingsSaveGuard.restart()
    settingsFile.setText(text)
  }
  function settingsSaved(all) {
    root.settingsSaves = all ? root.settingsWrites : Math.min(root.settingsWrites, root.settingsSaves + 1)
    if (root.settingsSaves >= root.settingsWrites) settingsSaveGuard.stop()
    var done = root.settingsSaves
    var due = root.settingsAfter.filter(function (a) { return a.n <= done })
    root.settingsAfter = root.settingsAfter.filter(function (a) { return a.n > done })
    due.forEach(function (a) { a.then() })
  }

  function writeCalendars(list, then) {
    var cur = root.readSettings()
    cur.calendars = list
    delete cur.timetable
    root.saveSettings(cur, function () { root.runTimetable(then) })
  }

  function toggleTickSound() {
    var cur = root.readSettings()
    cur.tickSound = cur.tickSound === false
    root.saveSettings(cur)
    root.used("tick-sound", cur.tickSound ? "on" : "off")
    if (cur.tickSound) root.playTick(true)
  }

  // An address as calendars hand them out: https, http or webcal. A new
  // calendar starts narrow — the agent sees its classes only — and is
  // widened by choice (2026-10-17).
  function addCalendar(text) {
    var url = String(text || "").trim()
    if (url === "") { root.settingsNote = "paste a calendar's address first"; return }
    if (!/^(https?|webcal):\/\/\S+$/i.test(url)) {
      root.settingsNote = "that is not a calendar address: it starts with https:// or webcal://"
      return
    }
    var list = root.calendarList()
    for (var i = 0; i < list.length; i++)
      if (list[i].url === url) { root.settingsNote = "“" + list[i].name + "” already has that address"; root.settingsFocus = i; return }
    var host = (url.match(/^\w+:\/\/([^\/?#]+)/) || [url, url])[1]
    list.push({ name: host, url: url, agent: "classes" })
    root.settingsWant = list.length - 1
    root.settingsBusyIndex = list.length - 1
    root.writeCalendars(list, ["--fetch", "--index", String(list.length - 1)])
    settingsSheet.settingsFieldRef.text = ""
    root.settingsNote = ""
    root.used("calendar", "added")
  }

  function removeCalendar(i) {
    var list = root.calendarList()
    if (i < 0 || i >= list.length) return
    var gone = list.splice(i, 1)[0]
    // The last one gone: the field, once the runner has no calendar (settingsProc).
    if (list.length > 0) root.settingsFocus = Math.max(0, Math.min(i, list.length - 1))
    root.writeCalendars(list, [])
    root.settingsNote = "removed “" + gone.name + "”" + (list.length === 0 ? ": the sidebar goes back to the sessions in your project notes" : "")
    root.used("calendar", "removed")
  }

  function toggleShare(i) {
    var list = root.calendarList()
    if (i < 0 || i >= list.length) return
    list[i].agent = list[i].agent === "all" ? "classes" : "all"
    root.writeCalendars(list, [])
    root.settingsNote = ""
    root.used("calendar", list[i].agent)
  }

  function fetchCalendar(i) {
    var n = root.calendarList().length
    if (n === 0) { root.settingsNote = "no calendar to fetch yet"; return }
    root.settingsBusyIndex = i >= 0 && i < n ? i : -1
    root.runTimetable(["--fetch", "--index", String(root.settingsBusyIndex)])
  }

  // The field below the calendars renames the one picked: it is said
  // which (the footer), scrolled to, and an address typed in it before is
  // kept for after.
  function startRename(i) {
    var list = root.calendarList()
    if (i < 0 || i >= list.length) return
    root.settingsAsking = -1
    if (root.settingsFieldKind !== "rename") root.settingsDraft = settingsSheet.settingsFieldRef.text
    root.settingsRenaming = i
    root.settingsFocus = i
    root.settingsFieldKind = "rename"
    settingsSheet.settingsFieldRef.text = list[i].name
    settingsSheet.settingsFieldRef.forceActiveFocus()
    settingsSheet.settingsFieldRef.selectAll()
    settingsSheet.showField()
  }

  function endRename() {
    if (root.settingsFieldKind !== "rename") return
    root.settingsRenaming = -1
    root.settingsFieldKind = "add"
    root.settingsRestoring = true        // given back, not typed: the row picked stays picked
    settingsSheet.settingsFieldRef.text = root.settingsDraft
    root.settingsRestoring = false
    root.settingsDraft = ""
  }
  property bool settingsRestoring: false

  // The agent's latest weekly review, read in the sheet as the agent's
  // other files are (it opened in another application).
  function openReview() {
    if (!root.hasReview) return
    root.used("review")
    root.openFile(root.agentChecks.latest_review, true)
  }

  readonly property string renamingName: {
    var c = root.settingsState && root.settingsState.configured ? root.settingsState.calendars[root.settingsRenaming] : null
    return c ? c.name : ""
  }

  function renameCalendar(text) {
    var name = String(text || "").replace(/\s+/g, " ").trim()
    var list = root.calendarList()
    var i = root.settingsRenaming
    root.endRename()
    if (name === "" || i < 0 || i >= list.length || list[i].name === name) return
    list[i].name = name
    root.writeCalendars(list, [])
  }

  function runTimetable(flags) {
    // Asked while the state is still being read (opening settings reads
    // it): after, not instead. A calendar added at once was never fetched
    // (2026-10-25). A fetch wins over a plain read.
    if (settingsProc.running) {
      if (root.timetableAgain === null || flags.indexOf("--fetch") >= 0)
        root.timetableAgain = { flags: flags, index: root.settingsBusyIndex }
      return
    }
    root.settingsBusy = flags.indexOf("--fetch") >= 0
    settingsProc.command = [svc.runner, "timetable"].concat(flags)
    settingsProc.running = true
  }
  Process {
    id: settingsProc
    stdout: StdioCollector {
      onStreamFinished: {
        // The calendars come first in Settings' list, so a count that
        // changes moves every row after them: the row picked stays the
        // same setting, a calendar just added is picked once it is there,
        // and one removed gives way to the one before it or the field.
        var before = root.settingsPicked()
        try { root.settingsState = JSON.parse(text) } catch (e) { root.settingsNote = "the runner did not answer" }
        // (A read asked before the calendar was added can land first,
        // without it: the one wanted waits for a read that has it.)
        if (root.settingsWant >= 0 && root.settingsWant < root.calendarCount) {
          root.settingsFocus = root.settingsWant
          root.settingsWant = -1
        } else if (before !== "calendar") root.settingsFocus = root.settingsAt(before)
        else if (root.settingsFocus >= root.calendarCount) root.settingsFocus = root.calendarCount > 0 ? root.calendarCount - 1 : root.settingsAt("field")
        root.settingsBusy = false
        root.settingsBusyIndex = -1
        root.refreshProjects()
        if (root.timetableAgain !== null) {
          var again = root.timetableAgain
          root.timetableAgain = null
          root.settingsBusyIndex = again.index
          root.runTimetable(again.flags)
        }
      }
    }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("longhand.page timetable: " + text.trim()) }
  }

  // One calendar's state, in one line that answers "is it in use?" —
  // working, not working yet, or in use from an older copy — never
  // "connected" beside "failed" (2026-10-17: that read as both).
  function calendarStatus(c) {
    if (root.settingsBusy && (root.settingsBusyIndex < 0 || root.settingsBusyIndex === c.index))
      return { text: "asking…", tone: "dim" }
    var when = c.fetched > 0 ? root.sayAgo(c.fetched) : ""
    var ahead = (c.events === 1 ? "1 event" : c.events + " events") + " ahead"
      + (c.classes > 0 ? ", " + c.classes + " of them classes" : "")
    if (!c.copy) return { text: "Not working yet — nothing from it is used. " + root.sayFeedError(c.error), tone: "urgent" }
    if (c.error !== "") return { text: "In use, from the copy fetched " + when + " · " + ahead + ". The latest try did not work: " + root.sayFeedError(c.error), tone: "urgent" }
    return { text: "Working · fetched " + when + " · " + ahead, tone: "dim" }
  }

  function sayShare(c) {
    return c.agent === "all" ? "The agent sees everything in it — titles, times and places, never descriptions"
      : "The agent sees its classes only"
  }

  // Which courses the calendars know, said only when there is a calendar
  // to say it from.
  function courseLines() {
    var st = root.settingsState
    if (!st || !(st.calendars || []).some(function (c) { return c.copy })) return []
    var known = [], missing = [], nocode = []
    for (var i = 0; i < (st.courses || []).length; i++) {
      var c = st.courses[i]
      if (c.code === "") nocode.push(c.name)
      else if (c.sessions > 0) known.push(c.name + " (" + c.sessions + ")")
      else missing.push(c.name)
    }
    var out = []
    if (known.length > 0) out.push({ text: "Classes found: " + known.join(", "), tone: "dim" })
    if (missing.length > 0) out.push({ text: "No classes found for " + missing.join(", ") + " — their own session lines are used", tone: "dim" })
    if (nocode.length > 0) out.push({ text: "No course code to match by: " + nocode.join(", "), tone: "faint" })
    return out
  }

  // Everything the sheet says, as text, in order (tests/page/run.py).
  function settingsLines() {
    var st = root.settingsState
    if (!st) return []
    if (!st.configured) return [{ text: "No calendar yet. Paste a calendar's address — the .ics or webcal:// link from your university portal, or one you publish — and press Enter.", tone: "dim" }]
    var out = []
    for (var i = 0; i < st.calendars.length; i++) {
      var c = st.calendars[i]
      out.push({ text: c.name + " · " + c.address, tone: "fg" })
      out.push(root.calendarStatus(c))
      out.push({ text: root.sayShare(c), tone: "dim" })
    }
    return out.concat(root.courseLines())
  }

  // Why a fetch did not work, in words a student can act on.
  function sayFeedError(err) {
    if (err === "asks to sign in")
      return "The address answered with a sign-in page instead of a calendar, so it needs a login it cannot give. "
        + "Look for a subscribe or publish link, or a way to renew it, and paste the new one."
    if (err === "not a calendar")
      return "The address answered with a web page, not a calendar. Check that you copied the .ics or subscribe link."
    if (/^HTTP 40[13]$/.test(err)) return "It was refused (" + err + "): the link may have expired."
    if (err === "HTTP 404") return "There is nothing at that address (HTTP 404)."
    if (/^HTTP /.test(err)) return "The server had a problem (" + err + "). Try again later."
    if (err === "") return "It has not been fetched yet: " + root.keyName("settingsFetch") + " fetches it now."
    return "It could not be reached: " + err + "."
  }

  function sayAgo(epoch) {
    var s = Math.max(0, Math.round(Date.now() / 1000 - epoch))
    if (s < 60) return "just now"
    if (s < 3600) return Math.round(s / 60) + " min ago"
    if (s < 86400) return Math.round(s / 3600) + " h ago"
    return Qt.formatDate(new Date(epoch * 1000), "ddd d MMM")
  }

  // Where each surface is drawn, for tests/page/run.py to check that none
  // sits on another.
  function surfaces() {
    var out = {}
    // Settings is whichever of its five sheets is drawn: the four behind
    // the main one were never checked.
    var items = { sheet: sheet, dash: dash, keys: keysSheet, settings: root.centerView === "settings" ? root.paneItem("center") : settingsSheet,
                  sidebar: sidebar, margin: margin }
    for (var n in items) {
      var it = items[n]
      if (it && it.visible) out[n] = { x: Math.round(it.x), w: Math.round(it.width) }
    }
    return out
  }

  // An action's key as a hint names it, kept current as it moves.
  function keyName(id) { root.keysVersion; return Sc.label(id) }

  // A hover's hint: what a thing does, and the key that does the same, so
  // the mouse teaches the keyboard. `lines` is [[words, action id], …] for
  // a thing that does more than one thing; an id of "" has no key. Read
  // from Shortcuts.js, so a key moved in the sheet is the one named.
  function tip(does, id) { return root.tips([[does, id]]) }
  function tips(lines) {
    root.keysVersion
    return lines.map(function (l) {
      if (!l[1]) return l[0]
      var k = Sc.label(l[1])
      return l[0] + "   " + (k === "—" ? "no key (" + Sc.label("keys") + " gives it one)" : k)
    }).join("\n")
  }

  function nextKeyRow(from, d) {
    var rows = root.keyRows
    for (var i = from + d; i >= 0 && i < rows.length; i += d) if (rows[i].kind !== "head") return i
    return from >= 0 && from < rows.length ? from : -1
  }

  function stepKeyRow(from, count) {
    var d = count < 0 ? -1 : 1, n = Math.abs(count), at = from
    for (var i = 0; i < n; i++) {
      var next = root.nextKeyRow(at, d)
      if (next === at || next < 0) break
      at = next
    }
    return at
  }

  function lastKeyRow() {
    var rows = root.keyRows
    for (var i = rows.length - 1; i >= 0; i--) if (rows[i].kind !== "head") return i
    return -1
  }

  function keysSnap() {
    var s = Sc.save(), out = {}
    for (var id in s) out[id] = s[id].slice()
    return out
  }

  function pushKeysUndo(entry) { root.keysUndo = root.keysUndo.concat([entry]).slice(-30) }

  // Keep the cursor on the same action across a redraw (saving, adopting,
  // re-reading Hyprland/Windows keys), or the nearest row if a filter hid it.
  function keepKeyRow(wantId, wasIndex) {
    var rows = root.keyRows
    if (wantId) {
      for (var i = 0; i < rows.length; i++) if (rows[i].id === wantId) { root.keysFocus = i; return }
    }
    if (rows.length === 0) { root.keysFocus = -1; return }
    var idx = Math.max(0, Math.min(wasIndex, rows.length - 1))
    if (rows[idx].kind !== "head") { root.keysFocus = idx; return }
    var down = root.nextKeyRow(idx, 1)
    root.keysFocus = down !== idx ? down : root.nextKeyRow(idx, -1)
  }

  function moveKeyFocus(to) {
    if (to === root.keysFocus) return
    root.keysFocus = to
    root.keysAdopt = false
    root.keysNote = ""
  }

  // Click on an unselected movable row selects it (so Del resets it instead
  // of binding Del); clicking it again, or Shift-clicking, waits for the key.
  function selectKeyRow(index, row, shift) {
    if (!row || row.kind === "head") return
    var wasHot = root.keysFocus === index
    root.keysFocus = index
    if (row.kind === "offer" || row.kind === "fixed") {
      root.listenFor(row, false)
      return
    }
    if (wasHot || shift) {
      if (root.keysListen && root.keysListen.id === row.id && root.keysListen.add === !!shift) return
      root.listenFor(row, !!shift)
      return
    }
    root.stopListening()
    root.keysAdopt = false
    root.keysNote = ""
  }

  function keysFieldAtEnd() {
    var f = keysSheet.keysFieldRef
    return f.selectionStart === f.selectionEnd && f.cursorPosition === f.text.length
  }
  // The group the cursor is in (its heading's row), and Tab / Shift+Tab
  // to the next or the one before, from the sheet's rail too
  // (2026-12-09, the review: a long list had no way to jump).
  function keyGroupAt() {
    var rows = root.keyRows, at = -1
    for (var i = 0; i <= root.keysFocus && i < rows.length; i++) if (rows[i].kind === "head") at = i
    return at
  }
  function keyGroupGo(head) {
    var first = root.nextKeyRow(head, 1)
    if (first < 0 || first === head) return
    root.moveKeyFocus(first)
    Qt.callLater(function () { if (keysSheet) keysSheet.revealGroup() })
  }
  function keyGroupStep(d) {
    var rows = root.keyRows, at = root.keyGroupAt()
    for (var i = at + d; i >= 0 && i < rows.length; i += d)
      if (rows[i].kind === "head") { root.keyGroupGo(i); return }
    if (d < 0 && at > 0) return
    root.showHint(d > 0 ? "the last group" : "the first group")
  }
  // Every key of the page back to its own, asked first (2026-12-09, the
  // review): Ctrl+Shift+R, or "reset all" in the title. Ctrl+Z undoes it.
  // The system's keys (Hyprland's, Windows', macOS's) stay as they are.
  property bool keysResetAsking: false
  function askResetAllKeys() {
    root.stopListening()
    if (Object.keys(Sc.save()).length === 0) { root.keysNote = "every key of the page is its own already"; return }
    root.keysResetAsking = true
    root.keysNote = "every key of the page back to its own? Enter resets them · Esc keeps them"
  }
  function resetAllKeys() {
    root.keysResetAsking = false
    var prev = root.keysSnap()
    Sc.load({})
    root.pushKeysUndo({ kind: "page", snap: prev })
    root.keysNote = "every key of the page is its own again · " + Sc.show("Ctrl+Z") + " undoes"
    root.used("keys", "reset-all")
    root.saveKeys()
  }

  // Keys while the sheet has them. Its own keys are fixed: a sheet whose
  // way out could be moved could lock the student in.
  function keysKey(event) {
    var seq = Sc.fromEvent(event)
    if (root.keysListen) {
      if (seq === "") return true                   // a modifier alone: still waiting
      if (seq === "Esc") { root.stopListening(); root.keysNote = ""; return true }
      if (root.keysListen.hypr) root.offerHyprKey(seq)
      else root.offerKey(seq)
      return true
    }
    if (root.keysResetAsking) {
      root.keysResetAsking = false
      if (seq === "Enter") { root.resetAllKeys(); return true }
      root.keysNote = ""
      if (seq === "Esc") return true
    }
    if (root.anywhereKey(event)) return true
    var row = root.keyRows[root.keysFocus]
    var wasAdopt = root.keysAdopt
    if (seq !== "Enter") root.keysAdopt = false
    if (seq === "Esc") {
      if (wasAdopt) {
        root.keysNote = ""
      } else if (root.keysFilter !== "") {
        keysSheet.keysFieldRef.text = ""
        root.keysFilter = ""
        root.keysNote = ""
        root.keysFocus = root.nextKeyRow(-1, 1)
      } else {
        root.toggleKeys()
      }
    } else if (seq === "Up") root.moveKeyFocus(root.nextKeyRow(root.keysFocus, -1))
    else if (seq === "Down") root.moveKeyFocus(root.nextKeyRow(root.keysFocus, 1))
    else if (seq === "PgUp") root.moveKeyFocus(root.stepKeyRow(root.keysFocus, -10))
    else if (seq === "PgDn") root.moveKeyFocus(root.stepKeyRow(root.keysFocus, 10))
    else if (seq === "Home" && keysSheet.keysFieldRef.text === "") root.moveKeyFocus(root.nextKeyRow(-1, 1))
    else if (seq === "End" && keysSheet.keysFieldRef.text === "") root.moveKeyFocus(root.lastKeyRow())
    else if (seq === "Enter" || seq === "Shift+Enter") root.listenFor(row, seq === "Shift+Enter")
    else if (seq === "Tab") root.keyGroupStep(1)
    else if (seq === "Shift+Tab") root.keyGroupStep(-1)
    else if (seq === "Ctrl+Shift+R") root.askResetAllKeys()
    else if (seq === "Del" && root.keysFieldAtEnd()) root.resetKey(row)
    else if (seq === "Shift+Del" && root.keysFieldAtEnd()) root.clearKey(row)
    // A MacBook's delete key is Backspace (Del is Fn+⌫): with nothing typed
    // to find, it resets and clears as Del does. With words typed it is the
    // field's; Cmd+⌫ resets there (2026-12-09, the review: a row found
    // could not be reset from the keys), as it moves a file to the Trash
    // in Finder, and Cmd+Shift+⌫ clears.
    else if (root.onMac && seq === "Backspace" && keysSheet.keysFieldRef.text === "") root.resetKey(row)
    else if (root.onMac && seq === "Shift+Backspace" && keysSheet.keysFieldRef.text === "") root.clearKey(row)
    else if (root.onMac && seq === "Ctrl+Backspace") root.resetKey(row)
    else if (root.onMac && seq === "Ctrl+Shift+Backspace") root.clearKey(row)
    else if (seq === "Ctrl+Z" && root.keysUndo.length > 0 && (keysSheet.keysFieldRef.text === "" || !keysSheet.keysFieldRef.canUndo)) root.undoKey()
    else return false                               // typing: it finds
    return true
  }

  function listenFor(row, add) {
    root.stopListening()
    if (!row || row.kind === "head") return
    if (row.kind === "offer") { root.offerAdopt(); return }
    root.keysAdopt = false
    if (row.kind === "fixed") {
      root.keysNote = row.where === Sc.systemName
        ? (Sc.onWindows ? "Windows' key, not the page's: the row above lets the page keep it"
           : Sc.onMac ? "macOS's key, not the page's: the row above lets the page keep it"
           : "Hyprland's key, not the page's: the row above lets the page keep it, or change it in your Hyprland bindings (~/.config/hypr/bindings.lua)")
        : "The text field's own key: it stays, so writing works the same everywhere"
      return
    }
    root.keysListen = { id: row.id, add: add, hypr: row.kind === "hypr" }
    root.keysNote = ""
    if (row.kind === "hypr") root.hyprListen(true)
  }

  // Waiting for a new key ends: Esc, the key taken, the sheet closed.
  function stopListening() {
    if (root.keysListen && root.keysListen.hypr) root.hyprListen(false)
    root.keysListen = null
    root.keysTake = ""
  }

  // ------------------------------------------------------------ Hyprland's keys

  // hyprkeys.py, beside this file, keeps the six in ~/.config/hypr/longhand.lua
  // and answers every call with its state. One call at a time.
  readonly property string hyprKeysPy: Links.fromFileUrl(Qt.resolvedUrl("hyprkeys.py").toString())
  // Calls asked while another runs wait in turn (state reads are dropped,
  // since every call answers with the state).
  property var hyprQueue: []
  property var hyprBefore: null       // actions before a `set`, for Ctrl+Z
  property bool hyprUndoing: false
  function hypr(args, undoing) {
    if (hyprProc.running) {
      if (args[0] !== "state") root.hyprQueue = root.hyprQueue.concat([{ args: args, undoing: !!undoing }])
      return false
    }
    hyprProc.kind = args[0]
    root.hyprUndoing = !!undoing
    root.hyprBefore = args[0] === "set" && !undoing && root.hyprKeys && root.hyprKeys.actions
      ? root.hyprKeys.actions.map(function (a) { return { id: a.id, keys: (a.keys || []).slice() } })
      : null
    hyprProc.command = ["python3", root.hyprKeysPy].concat(args)
    hyprProc.running = true
    return true
  }

  function hyprDone(st) {
    root.keysHyprLoading = false
    var kind = hyprProc.kind
    var wasUndo = root.hyprUndoing
    var before = root.hyprBefore
    root.hyprUndoing = false
    root.hyprBefore = null
    var listening = !!root.keysListen && root.keysListen.hypr
    // The first run's keys' question asked for it (SetupSheet.qml): told
    // once the state is the page's, so the first page reads the new keys.
    var forSetup = kind === "adopt" && !!(setupSheet && setupSheet.binding)
    if (!st) {
      if (listening) root.stopListening()
      root.keysNote = "could not reach " + Sc.systemName + "'s keys"
      if (forSetup) setupSheet.keysAdopted(null)
      return
    }
    var cur = root.keyRows[root.keysFocus]
    var wantId = kind === "adopt" && st.owned ? "hypr:page" : (cur ? cur.id : "")
    var wasIdx = root.keysFocus
    root.hyprKeys = st
    root.keysVersion++
    if (st.asks && listening) {
      // The second press of the same key takes it.
      root.keysTake = st.asks.key
      root.keysNote = Sc.show(st.asks.key) + " is " + Sc.systemName + "'s “" + st.asks.does + "” — press it again to take it (it gets the key back when you move off it), Esc to leave it there"
    } else if (st.asks) {
      root.keysNote = Sc.show(st.asks.key) + " is " + Sc.systemName + "'s “" + st.asks.does + "” now — Enter, then press it twice to take it back"
    } else if (st.error) {
      root.keysTake = ""
      root.keysNote = !listening
        ? String(st.error).replace(" — pick another, Esc keeps the old one", " — Enter picks another")
        : st.error
    } else if (kind !== "state") {
      if (listening) root.stopListening()
      if (kind === "set" && !wasUndo && before && st.actions) {
        var diffs = []
        for (var i = 0; i < before.length; i++) {
          var after = st.actions.filter(function (a) { return a.id === before[i].id })[0]
          if (after && JSON.stringify(before[i].keys) !== JSON.stringify(after.keys || []))
            diffs.push({ id: before[i].id, keys: before[i].keys })
        }
        if (diffs.length > 0) root.pushKeysUndo({ kind: "hypr", sets: diffs })
      }
      if (!wasUndo) root.keysNote = st.note || ""
      if (kind === "set") root.used("keys", "hypr")
    }
    if (root.keysListen && root.keysListen.hypr) root.hyprListen(true)   // a reload ends the submap
    root.keepKeyRow(wantId, wasIdx)
    if (forSetup) setupSheet.keysAdopted(st)
  }
  Process {
    id: hyprProc
    property string kind: ""          // state, adopt or set
    stdout: StdioCollector {
      onStreamFinished: {
        var st = null
        try { st = JSON.parse(text) } catch (e) { console.warn("longhand.page hyprkeys: " + text.trim()) }
        root.hyprDone(st)
        if (root.hyprQueue.length > 0) {
          var next = root.hyprQueue[0]
          root.hyprQueue = root.hyprQueue.slice(1)
          root.hypr(next.args, next.undoing)
        }
      }
    }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("longhand.page hyprkeys: " + text.trim()) }
  }

  // Letting the page keep the six is asked once, in words, and done on a
  // second Enter: it writes into the student's Hyprland config.
  function offerAdopt() {
    if (!root.keysAdopt) {
      root.keysAdopt = true
      root.keysNote = "Enter again to let the page keep these keys: it writes them to ~/.config/hypr/longhand.lua, adds one line at the end of "
        + "~/.config/hypr/bindings.lua to load it, and comments out your own lines for them there (bindings.lua is backed up first). Esc leaves them as they are."
      return
    }
    root.keysAdopt = false
    root.keysNote = "…"
    root.hypr(["adopt"])
    root.used("keys", "adopt")
  }

  function offerHyprKey(seq) {
    var l = root.keysListen
    var aid = l.id.slice(5)
    // Ask before taking a key from another of the six, as in-page keys do.
    if (root.keysTake !== seq && root.hyprKeys && root.hyprKeys.actions) {
      var taken = []
      for (var i = 0; i < root.hyprKeys.actions.length; i++) {
        var a = root.hyprKeys.actions[i]
        if (a.id !== aid && (a.keys || []).indexOf(seq) >= 0) taken.push(a.does)
      }
      if (taken.length > 0) {
        root.keysTake = seq
        root.keysNote = Sc.show(seq) + " is “" + taken.join("”, “") + "” — press it again to move it here, Esc to leave it there"
        return
      }
    }
    var args = ["set", aid]
    if (l.add) args.push("--add")
    if (root.keysTake === seq) args.push("--take")
    root.keysNote = "…"
    root.hypr(args.concat([seq]))
  }

  // While the sheet waits for a Hyprland key, Hyprland is put in a submap
  // of its own that binds nothing the student can press, so every key —
  // Super+Alt+F, or the page's own Super+Alt+= — reaches the sheet instead
  // of doing what it does. Hyprland leaves it by itself after 30 seconds,
  // so a page that dies while waiting cannot keep the keyboard.
  function hyprListen(on) {
    hyprListenTimer.running = on
    submapProc.running = false
    submapProc.command = ["hyprctl", "eval", on
      ? 'hl.define_submap("longhand-keys", function() hl.bind("SUPER + CTRL + ALT + SHIFT + F24", hl.dsp.submap("reset")) end); '
        + 'longhand_keys_wait = (longhand_keys_wait or 0) + 1; local n = longhand_keys_wait; '
        + 'hl.timer(function() if longhand_keys_wait == n and hl.get_current_submap() == "longhand-keys" then hl.dispatch(hl.dsp.submap("reset")) end end, { timeout = 30000, type = "oneshot" }); '
        + 'hl.dispatch(hl.dsp.submap("longhand-keys"))'
      : 'if hl.get_current_submap() == "longhand-keys" then hl.dispatch(hl.dsp.submap("reset")) end']
    submapProc.running = true
  }
  Process { id: submapProc }

  function doesList(ids) { return ids.map(function (id) { return Sc.does(id) }).join("”, “") }

  function offerKey(seq) {
    var id = root.keysListen.id
    var c = Sc.check(id, seq)
    if (!c.ok) { root.keysTake = ""; root.keysNote = c.reason; return }   // still listening
    if (c.taken.length > 0 && root.keysTake !== seq) {
      root.keysTake = seq
      root.keysNote = Sc.show(seq) + " is “" + root.doesList(c.taken) + "” — press it again to move it here, Esc to leave it there"
      return
    }
    var prev = root.keysSnap()
    Sc.assign(id, seq, root.keysListen.add)
    if (JSON.stringify(prev) !== JSON.stringify(Sc.save())) root.pushKeysUndo({ kind: "page", snap: prev })
    root.keysListen = null
    root.keysTake = ""
    var bare = c.taken.filter(function (t) { return Sc.keysOf(t).length === 0 })
    root.keysNote = c.taken.length === 0 ? ""
      : Sc.show(seq) + " moved here from “" + root.doesList(c.taken) + "”"
        + (bare.length > 0 ? ", which has no key now (Del on it gives its own back)" : "")
    root.used("keys", "moved")
    root.saveKeys(id)
  }

  function resetKey(row) {
    root.stopListening()
    if (row && row.kind === "hypr") {
      if (!row.changed) { root.keysNote = "“" + row.does + "” is on its own keys already"; return }
      root.keysNote = "…"
      root.hypr(["set", row.id.slice(5)].concat(row.own))
      return
    }
    if (!row || row.kind !== "action") return
    if (!row.changed) { root.keysNote = "“" + row.does + "” is on its own keys already"; return }
    var prev = root.keysSnap()
    var from = Sc.reset(row.id)
    root.pushKeysUndo({ kind: "page", snap: prev })
    root.keysNote = from.length > 0 ? "taken back from “" + root.doesList(from) + "”" : ""
    root.used("keys", "reset")
    root.saveKeys(row.id)
  }

  function clearKey(row) {
    root.stopListening()
    if (!row) return
    if (row.kind === "hypr") {
      if (row.keys.length === 0) { root.keysNote = "“" + row.does + "” has no key already"; return }
      root.keysNote = "…"
      root.hypr(["set", row.id.slice(5)])
      return
    }
    if (row.kind !== "action") return
    if (row.keys.length === 0) { root.keysNote = "“" + row.does + "” has no key already"; return }
    var prev = root.keysSnap()
    Sc.clear(row.id)
    root.pushKeysUndo({ kind: "page", snap: prev })
    root.keysNote = "“" + row.does + "” has no key now (Del gives its own back)"
    root.used("keys", "cleared")
    root.saveKeys(row.id)
  }

  function undoKey() {
    if (root.keysUndo.length === 0) return
    root.stopListening()
    var last = root.keysUndo[root.keysUndo.length - 1]
    root.keysUndo = root.keysUndo.slice(0, -1)
    if (last.kind === "page") {
      Sc.load(last.snap)
      root.keysNote = "undone"
      root.saveKeys()
    } else if (last.kind === "hypr") {
      root.keysNote = "undone"
      for (var i = 0; i < last.sets.length; i++)
        root.hypr(["set", last.sets[i].id].concat(last.sets[i].keys), true)
    }
  }

  function saveKeys(keepId) {
    var cur = root.keyRows[root.keysFocus]
    var wantId = keepId || (cur ? cur.id : "")
    var wasIdx = root.keysFocus
    root.keysVersion++
    root.keepKeyRow(wantId, wasIdx)
    keysFile.setText(JSON.stringify(Sc.save(), null, 2) + "\n")
  }

  // ------------------------------------------------------------ tasks panel

  // Ctrl+2 (Ctrl+Alt+2 straight): the dashboard. Every open box and every deadline in one place,
  // full width, worked with keys — the pinned twin of the bar's deadline
  // popup (SUPER+ALT+D), which stays the glance. It takes the sheet's place
  // rather than sitting beside it: a list is not prose and does not want the
  // note's measure. Decided 2026-10-15, and it replaces the narrow
  // what's-next panel the margin used to hold, because two surfaces for one
  // list is part of what made the list easy to ignore.
  function toggleDash() {
    if (!root.dashOpen) root.loadCheckin()
    root.remember()
    var was = root.here
    if (!root.dashOpen) root.noteFrom("dash")
    root.dashOpen = !root.dashOpen
    // A task's chat belongs to the dashboard (docs/navigation.md): it goes
    // with it and comes back with it, as a block's does with the note
    // (`talkOpen` asks for the dashboard). Until 2026-11-27 it was closed.
    root.dashWhenFor = null
    root.dashWhenText = ""
    root.stripAt = -1
    root.stripOpen = false
    if (root.dashOpen) {
      root.used("dashboard")
      // Back on the row it was left on, when it is still there (2026-11-27:
      // Enter to look at a line and back again was row 0, twenty rows up).
      var at = -1
      for (var i = 0; root.taskFocusKey !== "" && i < root.taskRows.length; i++)
        if (root.rowKey(root.taskRows[i]) === root.taskFocusKey) { at = i; break }
      if (at >= 0) root.taskFocus = at
      else { root.taskFocus = 0; root.moveTaskFocus(0) }
      root.refreshTasks()
      root.refreshProposals()
      root.runPlan(false)
      if (root.talkThread !== "") root.fetchTalk()
      if (root.keysOpen) root.toggleKeys()
      if (root.settingsOpen) root.toggleSettings()
      dash.dashKeysRef.forceActiveFocus()
      Qt.callLater(function () { if (dash) dash.revealFocused() })
    } else {
      // What was unfolded for a look is folded again; the words typed and
      // the courses picked stay, for the way back from a line looked at.
      root.showShelf = false
      root.showGrading = false
      root.giveBack("dash", was, "center")
    }
  }

  // What the last list reads were asked in, for a test that finds a line
  // missing to say why (the newest last; plan.md item 17).
  property var tasksTrace: []
  function traceTasks(what) {
    root.tasksTrace = root.tasksTrace.slice(-11).concat([Qt.formatTime(new Date(), "hh:mm:ss.zzz") + " " + what
      + " pending=" + svc.pending + " saving=" + svc.saving + " queued=" + svc.queued + " running=" + tasksProc.running])
  }
  function refreshTasks() {
    root.traceTasks("asked")
    // Not while a tick is still being drawn: the list read again rebuilds
    // every row, which would cut the tick short.
    var wait = root.holdTasksUntil - Date.now()
    if (wait > 0) { tasksHold.interval = Math.ceil(wait); tasksHold.restart(); return }
    // The list is read from the files, so today's note is written first:
    // read before its save landed, the newest line was missing until
    // something else asked again (2026-10-25). A save that cannot happen,
    // or finds nothing to write, waits for nothing.
    if (svc.ready && svc.error === "" && svc.pending && !svc.saving) root.flush()
    if (svc.saving) { root.tasksAfterSave = true; return }
    // Asked again while a read is under way: once more when it ends, or
    // the later question is lost and the earlier answer stands.
    if (tasksProc.running) { root.tasksAgain = true; return }
    tasksProc.command = [svc.runner, "next", "--days", "7"]
    tasksProc.running = true
    root.traceTasks("read")
  }
  Process {
    id: tasksProc
    stderr: StdioCollector { id: tasksErr }
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var nx = JSON.parse(text)
          root.tasks = nx.tasks || []
          root.raised = nx.raised || []
          root.tasksError = ""
          root.tasksRead = true
        } catch (e) {
          var why = String(tasksErr.text || "").trim().split("\n").pop()
          root.tasksError = why !== "" ? why.slice(0, 160) : "its answer could not be read"
          console.warn("longhand.page next: " + root.tasksError)
        }
        root.pendingPrio = ({})
        // The list now says what was drawn ahead of it, or will soon.
        root.settleDoneNow()
        root.taskFocus = Math.min(root.taskFocus, Math.max(0, root.taskRows.length - 1))
        // Read after a box ticked, moved or put aside from the dashboard:
        // the project's list beside it counts them too, and its card the
        // note's lines under it (its steps, ticked on their own rows).
        root.notesChanged()
        if (root.talkThread !== "") root.fetchTalk()
        root.refreshDated()
        if (root.tasksAgain) { root.tasksAgain = false; Qt.callLater(root.refreshTasks) }
      }
    }
  }
  property bool tasksAfterSave: false
  property bool tasksAgain: false

  function refreshDated() {
    if (!svc.configured) return
    if (datedProc.running) { root.datedAgain = true; return }
    datedProc.command = [svc.runner, "dated"]
    datedProc.running = true
  }
  Process {
    id: datedProc
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.dated = JSON.parse(text).days || ({}) } catch (e) { }
        if (root.datedAgain) { root.datedAgain = false; Qt.callLater(root.refreshDated) }
      }
    }
  }
  property bool datedAgain: false
  // The open note's dated lines (a 📅 or a ⏳ on them), as last read: a save
  // reads the days' tasks again only when one of them changed — its box,
  // its words, its day — not after every save while writing (each read is
  // a fifth of a second of Python; 2026-11-28, the navigation pass).
  property string datedSeen: ""
  function datedLines(t) { return String(t).split("\n").filter(function (l) { return /📅|⏳/.test(l) }).join("\n") }
  function refreshDatedIfChanged() {
    var now = root.datedLines(editor.text)
    if (now === root.datedSeen) return
    root.datedSeen = now
    root.refreshDated()
  }

  Timer { id: tasksHold; onTriggered: root.refreshTasks() }

  // A row's identity across the list being read again.
  function rowKey(row) {
    if (!row) return ""
    if (row.kind === "deadline") return "d" + row.deadline.id
    if (row.kind === "proposal" || row.kind === "question" || row.kind === "told") return "p" + row.item.id
    // By its words alone, never its facts: a priority, a day or a tick
    // changed its key until 2026-11-27, and the cursor fell to the next
    // row, where the second `p` changed the wrong box.
    if (row.kind === "task") return "t" + root.taskKey(row.task.date, Task.wordsOf(row.task.text))
    if (row.kind === "band") return "b" + row.id
    return ""
  }

  property string justClosed: ""   // the row key of what was just ticked or dropped from here
  property string closedNext: ""   // …and of the open row after it then, where the cursor goes
  property bool closedStale: false // …and whether the list had it closed already (a read behind its line)
  // A row ticked or dropped from here (`key`): the cursor goes on to the
  // open row after it, or the one before it when it was the last, and not
  // with it to where done things go.
  function closeFromHere(key) {
    root.justClosed = key
    root.closedNext = ""
    var rows = root.taskRows
    root.closedStale = root.rowClosed(rows[root.taskFocus])
    if (root.rowKey(rows[root.taskFocus]) !== key) return
    var next = function (k) {
      var r = rows[k]
      return root.rowActs(r) && r.kind !== "band" && !r.nested && !root.rowClosed(r) && root.rowKey(r) !== "" ? root.rowKey(r) : ""
    }
    for (var a = root.taskFocus + 1; a < rows.length && !root.closedNext; a++) root.closedNext = next(a)
    for (var b = root.taskFocus - 1; b >= 0 && !root.closedNext; b--) root.closedNext = next(b)
  }
  function taskKey(date, words) { return date + "|" + String(words).replace(/\s+/g, " ").trim() }

  // ------------------------------------------------ one thing, one state
  // The same box is often on screen in more than one place at once: its row
  // on the dashboard or the board, its card beside them, the sidebar's
  // deadlines, a step under it in its parent's card. Each asks here — never
  // the task list, the store or `doneNow` on its own — so a key pressed on
  // any of them shows on all of them in the same frame (2026-12-02: a box
  // bound to a deadline, ticked on the dashboard, stayed open on its card
  // until the next check, minutes later). tests/test_one_state.py keeps the
  // views to it.
  //
  // A box bound to a deadline is that deadline: one thing, one key.
  function thingKey(row) {
    if (row && row.kind === "task" && row.task.anchor > 0) return "d" + row.task.anchor
    return root.rowKey(row)
  }
  // The store's word on a bound box (written at once, Deadlines.ask), else the line's.
  function rowDeadline(row) {
    if (!row) return null
    if (row.kind === "deadline") return row.deadline
    if (row.kind === "task" && row.task.anchor > 0) return dl.byId[row.task.anchor] || null
    return null
  }
  // Done or dropped: what was pressed this moment first, then the store, then the line.
  function rowShut(row) {
    if (!row) return false
    if (root.doneNow[root.rowKey(row)]) return true
    if (row.kind === "task" && row.task.anchor > 0 && root.doneNow[root.thingKey(row)]) return true
    var d = root.rowDeadline(row)
    if (d) return d.status !== "open"
    return row.kind === "task" && (!!row.task.done || !!row.task.cancelled)
  }
  // Closed but not done: drawn as the note draws `[-]`.
  function rowDropped(row) {
    var d = root.rowDeadline(row)
    if (d) return d.status === "cancelled"
    return !!row && row.kind === "task" && !!row.task.cancelled
  }
  function rowLate(row) {
    if (!row || root.rowShut(row)) return false
    if (row.kind === "deadline") return row.deadline.due * 1000 < root.dashNow
    if (row.kind === "task") return root.taskLate(row.task)
    return false
  }
  // A deadline's status as every place draws it: the store's, or done
  // while its tick is being drawn and the store not written yet.
  function deadlineState(d) {
    if (!d) return ""
    return d.status === "open" && root.doneNow["d" + d.id] ? "done" : d.status
  }
  // A step as its parent's card has it from the note (Task.parse): the
  // same box in the task list, when the list has it, so a tick on its own
  // row shows in the card at once too.
  // Found by its id, else by its words in the parent's note (`date`).
  function boxRow(box, date) {
    if (!box) return null
    var i
    if (box.tid) for (i = 0; i < root.tasks.length; i++) if (root.tasks[i].tid === box.tid) return { kind: "task", task: root.tasks[i] }
    if (date) {
      var key = root.taskKey(date, Task.wordsOf(box.text !== undefined ? box.text : box.title || ""))
      for (i = 0; i < root.tasks.length; i++)
        if (root.tasks[i].date === date && root.taskKey(date, Task.wordsOf(root.tasks[i].text)) === key) return { kind: "task", task: root.tasks[i] }
    }
    return { kind: "task", task: box }
  }

  // The tick, felt (2026-10-17, after Todoist): the row is done on screen
  // this frame, plays its tick, and stays — the list is not read again
  // until the tick has been seen.
  readonly property int tickMs: 450
  function markTicked(key) {
    root.tickSound()
    var d = {}
    for (var k in root.doneNow) d[k] = root.doneNow[k]
    d[key] = Date.now()
    // Which row, before it turns done: its delegate decides on the change
    // whether to play the tick.
    root.justTicked = key
    root.doneNow = d
    root.holdTasksUntil = Date.now() + root.tickMs
  }
  // A read of the list or the store lets go of what was drawn done only
  // once it says so too (2026-12-03): a read started before the tick was
  // written (a cold `longhand-agent` on Windows) cleared it, and the box
  // stood open again, in its row and in its card, until the next read.
  // Kept at most doneHoldMs, so a write that never lands does not hold.
  readonly property int doneHoldMs: 15000
  function settleDoneNow() {
    var keep = {}, now = Date.now()
    for (var k in root.doneNow) {
      var at = root.doneNow[k]
      if (typeof at === "number" && now - at < root.doneHoldMs && !root.sourceShut(k)) keep[k] = at
    }
    root.doneNow = keep
    root.justTicked = ""
  }
  // Whether the files say `key` is done or dropped (no overlay): gone counts.
  function sourceShut(key) {
    if (key.charAt(0) === "d") {
      var d = dl.byId[Number(key.slice(1))]
      return !d || d.status !== "open"
    }
    if (key.charAt(0) !== "t") return true
    for (var i = 0; i < root.tasks.length; i++) {
      var t = root.tasks[i]
      if ("t" + root.taskKey(t.date, Task.wordsOf(t.text)) === key) return !!t.done || !!t.cancelled
    }
    return true
  }
  // Opened again (undone, undropped, reopened): not drawn done a moment more.
  function unmarkTicked(keys) {
    var d = Object.assign({}, root.doneNow), changed = false
    for (var i = 0; i < keys.length; i++) if (d[keys[i]] !== undefined) { delete d[keys[i]]; changed = true }
    if (changed) root.doneNow = d
    if (keys.indexOf(root.justTicked) >= 0) root.justTicked = ""
  }

  Timer {
    id: tickSettle
    interval: root.tickMs
    onTriggered: {
      var todo = root.afterTick
      root.afterTick = []
      for (var i = 0; i < todo.length; i++) todo[i]()
    }
  }

  // ------------------------------------------------- a project's notes

  // Class notes found by their course instead of by the date they happened
  // on (the week of 2026-10-12 opened the calendar 31 times looking for
  // them): every section of the project's tag, newest first, opened in
  // place. The claiming rule lives in `longhand-agent sections`.
  function openProject(pr) {
    if (!pr) return
    root.used("project-notes", pr.tag)
    root.reached(pr.tag)
    root.projectTag = pr.tag
    root.projectFolder = pr.folder || ""
    root.projectName = pr.name || pr.tag
    root.sections = []
    root.sectionFocus = 0
    root.docFocus = -1
    root.projectPaperFocus = -1
    root.projectRowKey = ""
    root.projectFolds = ({ shelf: false, files: false, open: false, earlier: false, get: false, refs: false, tidy: false, added: true })
    root.projectPapers = []
    if (!root.sidebarOpen) root.ensureRoomFor("left")
    root.sidebarOpen = true
    root.projectOpen = true
    root.refreshSections()
    root.refreshProjectPapers()
    sidebar.sidebarKeysRef.forceActiveFocus()
  }

  // The project's list read again whenever a note may have changed under
  // it (2026-11-11): the page's own save, the open note changed outside,
  // a box ticked or moved from the dashboard, the sidebar shown again. It
  // was read only when the project was opened, so a heading renamed or a
  // box ticked in the note stayed as it was until the list was opened
  // again. A save comes 300 ms after the typing stops and the runner
  // answers in about a quarter second, so the list follows as you write.
  function notesChanged() {
    if (root.projectOpen) sectionsAgainTimer.restart()
  }
  Timer { id: sectionsAgainTimer; interval: 120; onTriggered: root.refreshSections() }
  property bool sectionsAgain: false
  function refreshSections() {
    if (!root.projectOpen || root.projectTag === "" || !svc.configured) return
    // Asked again while a read is under way: once more when it ends.
    if (sectionsProc.running) { root.sectionsAgain = true; return }
    sectionsProc.tag = root.projectTag
    sectionsProc.command = [svc.runner, "sections", "--tag", root.projectTag]
    sectionsProc.running = true
  }
  onSidebarOpenChanged: if (root.sidebarOpen) { root.sideNow = Date.now(); root.notesChanged(); root.refreshProjectPapers(); root.readToday.refresh() }
  // Marks made while reading show in the project's view (OPEN, THIS WEEK,
  // off the shelf) without leaving the project and coming back (2026-11-28).
  Connections { target: pdfPane; function onReadChanged() { if (root.projectOpen) projectPapersAgain.restart() } }
  // The sidebar's minute, as the dashboard's (dashNow): a deadline's hour
  // passing turns it late, midnight moves "today" and this week.
  property double sideNow: Date.now()
  Timer { interval: 60000; repeat: true; running: root.sidebarOpen && root.showing; onTriggered: root.sideNow = Date.now() }

  // The day's deadline list in the sidebar; false for a key it does not
  // use. A function, as projectsKey is, so the page can be driven without
  // a keyboard (tests/page/run.py).
  function dueKey(event) {
    if (Sc.hit(event, "listOpen")) root.goToDeadline(root.focusDue[root.dueFocus])
    else if (Sc.hit(event, "listDone")) root.sideTick(root.focusDue[root.dueFocus])
    else return false
    return true
  }

  // A deadline of the day, ticked from the sidebar: done; done, open
  // again; dropped or hidden, open again, said (it was silent, and looked
  // like a done one untick).
  function tickProjectBox(row) {
    if (!row || row.kind !== "box" || !row.section || !row.box) return
    var raw = "- [ ] " + row.box.text
    var live = root.boxRow({ text: raw, line: row.box.line }, row.section.date)
    if (live && live.task) { root.tickSpaceTask(live.task); root.notesChanged(); return }
    var parsed = Task.parse(raw)
    var t = { date: row.section.date, file: row.section.file, line: row.box.line, text: raw,
              anchor: parsed ? parsed.anchor : 0, tid: parsed ? parsed.tid : "", key: "" }
    root.tickSpaceTask(t)
    root.notesChanged()
  }

  function sideTick(d) {
    if (!d) return
    if (d.status === "open") root.tickSound()
    else if (d.status !== "done") root.showHint("“" + d.title + "” was " + (d.status === "cancelled" ? "dropped" : "hidden") + ": open again")
    root.tickDeadline(d)
  }

  // The projects list's keys, in one function so the page can be driven
  // without a keyboard. Enter (or Right) opens the project's own notes —
  // the list is there to find them. Writing into the note is a key each,
  // Todoist's: `s` a new section, `#` the tag at the cursor (2026-10-28;
  // Shift+Enter and Ctrl+Enter until then). `@` in the note is the way to
  // write one.
  function projectsKey(event) {
    // The row after the last project makes a new one; after it, the fold
    // of the archived and, open, their rows.
    var pr = root.projectAt(root.projFocus)
    if (root.projFocus === root.foldRow && root.foldRow >= 0) {
      if (Sc.hit(event, "listOpen") || Sc.hit(event, "listInto")) { root.toggleArchiveFold(); return true }
      if (Sc.lone[event.key]) return false
      if (!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) { root.projFocus = -1; return false }
      return false
    }
    if (Sc.hit(event, "listPage")) { if (pr) root.openProjectPage(pr.tag) }
    else if (Sc.hit(event, "listWeek")) { if (pr) root.openProjectWeek(pr.tag) }
    else if (Sc.hit(event, "listTag")) { if (pr) root.insertTag(pr) }
    else if (Sc.hit(event, "listClass")) { if (pr) root.startClass(pr) }
    else if (Sc.hit(event, "listOpen")) { if (pr) { root.used("reach", "walk"); root.openProject(pr) } else root.openSidebarProject() }
    else if (Sc.hit(event, "listInto")) { if (pr) { root.used("reach", "walk"); root.openProject(pr) } }
    else if (Sc.lone[event.key]) return false
    else if (!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) { root.projFocus = -1; return false }
    else return false
    return true
  }
  // The project whose view is open, as the list of projects has it.
  function projectHere() {
    var all = root.allProjects
    for (var i = 0; i < all.length; i++) if (all[i].tag === root.projectTag) return all[i]
    return root.projectTag !== "" ? { tag: root.projectTag, name: root.projectName } : null
  }

  // ------------------------------------------------ archived projects
  // (2026-12-06, docs/explorations/archive). The projects' list as rows:
  // 0…P-1 the current projects, P "+ new project", P+1 the fold
  // "Archived · n" (when any is), P+2… the archived, reached while the
  // fold is open or letters are typed.
  readonly property int foldRow: root.archivedProjects.length > 0 ? root.projects.length + 1 : -1
  function projRowCount() {
    var n = root.projects.length + 1
    if (root.archivedProjects.length > 0) n += 1 + (root.archiveOpen ? root.archivedProjects.length : 0)
    return n
  }
  function projectAt(i) {
    if (i < 0) return null
    if (i < root.projects.length) return root.projects[i]
    var j = i - root.projects.length - 2
    return j >= 0 && (root.archiveOpen || root.sideTyping) ? (root.archivedProjects[j] || null) : null
  }
  function isArchived(tag) { return !!root.archivedTags[String(tag || "").toLowerCase()] }
  function quietHere(p) {
    root.sideNow
    return Tags.isQuiet(p, dl.items, root.projectUses, Math.floor(Date.now() / 1000))
  }
  function toggleArchiveFold() {
    root.archiveOpen = !root.archiveOpen
    root.archiveAsking = ""
    if (root.projFocus > root.foldRow && root.foldRow >= 0) root.projFocus = root.foldRow
  }

  // Del (or "archive" on the row): it asks first, on the row itself, and
  // says what leaves the dashboard and what stays. Enter archives, Esc or
  // any other key keeps it. On an archived one, Del brings it back at once
  // (nothing leaves anything); either way Ctrl+Z takes it back.
  function askArchive(pr) {
    if (!pr) return
    if (pr.archived) { root.setArchived(pr, ""); return }
    root.archiveAsking = pr.tag
    // What leaves the dashboard is counted from its boxes: read them if
    // nothing has yet (the count follows when they come).
    if (!root.tasksRead) root.refreshTasks()
    root.used("archive", "ask")
  }
  readonly property var archiveAskCost: root.archiveAsking === "" ? null
    : Tags.archiveCost(root.archiveAsking, root.tasks, dl.items)
  function archiveAskKey(event) {
    var seq = Sc.fromEvent(event)
    if (seq === "") return false             // a modifier alone
    var tag = root.archiveAsking
    root.archiveAsking = ""
    if (seq === "Enter") {
      var pr = root.allProjects.find(function (p) { return p.tag === tag })
      if (pr) root.setArchived(pr, Qt.formatDate(new Date(), "yyyy-MM-dd"))
      return true
    }
    if (seq === "Esc") { root.showHint("kept #" + tag); return true }
    // ↑↓ keep it and move on; anything else keeps it and does nothing more.
    return seq !== "Up" && seq !== "Down"
  }
  // The keys on a row before the walk takes the arrows: Del, and ← on the
  // open fold (or one of its rows) closing it where it is.
  function projectsPreKey(event) {
    if (Sc.hit(event, "listArchive")) {
      var pr = root.projectAt(root.projFocus)
      if (pr) root.askArchive(pr)
      else if (root.projFocus === root.projects.length) root.showHint("archive a project: " + root.keyName("listArchive") + " on its row")
      return true
    }
    // ← alone: Ctrl+← goes on to the calendar, a month back.
    if (Sc.fromEvent(event) === "Left" && root.archiveOpen && root.foldRow >= 0 && root.projFocus >= root.foldRow) {
      root.archiveOpen = false
      root.projFocus = root.foldRow
      return true
    }
    return false
  }

  // Archive (day "YYYY-MM-DD") or bring back (""): the list changes at
  // once, the runner writes the file's line, and the list is read again.
  // `quietly`, from Ctrl+Z: no new undo for the undo.
  function setArchived(pr, day, quietly) {
    if (!pr || !pr.tag) return
    var was = pr.archived || ""
    if (was === day) return
    var listed = root.projectsListed.map(function (p) {
      return p.tag === pr.tag ? Object.assign({}, p, { archived: day }) : p
    })
    var onIt = root.projectAt(root.projFocus)
    var keysOnIt = onIt && onIt.tag === pr.tag
    var at = root.projFocus
    root.projectsListed = listed
    root.orderProjects(true)
    if (keysOnIt) {
      // Archived: the keys stay where the row was, on the next current one
      // (the numbers close up). Brought back: they follow it to its place.
      if (day !== "") root.projFocus = Math.min(at, root.projects.length > 0 ? root.projects.length - 1 : 0)
      else root.projFocus = Math.max(0, root.projects.findIndex(function (p) { return p.tag === pr.tag }))
    }
    if (root.archivedProjects.length === 0) root.archiveOpen = false
    var want = Object.assign({}, root.archiveWant)
    want[pr.tag] = day
    root.archiveWant = want
    root.archiveAsked++
    archiveQueue.push(day !== "" ? [svc.runner, "project", "--tag", pr.tag, "--archive", "--day", day]
                                 : [svc.runner, "project", "--tag", pr.tag, "--restore"])
    root.nextArchive()
    root.used("archive", day !== "" ? "archive" : "restore")
    if (!quietly) {
      root.tickHistory = root.tickHistory.concat([{ archive: pr.tag, was: was, say: (day !== "" ? "archiving #" : "bringing back #") + pr.tag }])
      var said = day !== "" ? "#" + pr.tag + " archived · " + root.keyName("dashUndo") + " puts it back"
                            : "#" + pr.tag + " is current again · " + root.keyName("dashUndo") + " archives it again"
      root.showHint(said)
      root.archiveUndoHint = said
    }
  }
  property var archiveQueue: []
  // A read of the list that began before the last write landed would put
  // back what was just changed: until a read begins after every write has,
  // what was asked is laid over what the runner says.
  property var archiveWant: ({})     // { tag: day ("" brought back) }
  property int archiveAsked: 0
  property int archiveDone: 0
  function withArchiveWant(listed, trusted) {
    if (trusted) { root.archiveWant = ({}); return listed }
    var want = root.archiveWant
    return listed.map(function (p) { return want[p.tag] !== undefined ? Object.assign({}, p, { archived: want[p.tag] }) : p })
  }
  function nextArchive() {
    if (archiveProc.running || root.archiveQueue.length === 0) return
    archiveProc.command = root.archiveQueue.shift()
    archiveProc.running = true
  }
  // The runner writes or takes out a project's `Archived:` line, one at a
  // time; the list is read again after the last.
  Process {
    id: archiveProc
    stderr: StdioCollector {
      onStreamFinished: if (text.trim() !== "") root.showHint(text.trim().replace(/^longhand-agent: /, ""))
    }
    onExited: function (code, status) {
      root.archiveDone++
      if (root.archiveQueue.length > 0) root.nextArchive()
      else root.refreshProjects()
    }
  }
  // The undo from the mouse: the fold's "undo" while the hint shows.
  readonly property bool archiveUndoShown: root.archiveUndoHint !== "" && root.hint === root.archiveUndoHint

  // ---------------------------------------- reaching a project (plan.md item 19)

  // The lists under the calendar as one walk (2026-11-17, the student: "I
  // would expect the rest to be navigated through arrows"): the arrows go
  // on from the day's deadlines into what was read and on into the
  // projects; Tab only skips a list, and Tab is still how the calendar is
  // left, its own arrows being the days. Which lists have rows, in order:
  function sideLists() {
    var l = []
    if (root.focusDue.length > 0) l.push("due")
    if (root.readToday.rows.length > 0) l.push("read")
    l.push("proj")
    return l
  }
  // How many rows a list has; the projects' last is the one that makes a new one.
  function sideRows(list) {
    return list === "due" ? root.focusDue.length : list === "read" ? root.readToday.rows.length : root.projRowCount()
  }
  // Where the keys are under the calendar ("" in the calendar itself).
  readonly property string sideList: root.dueFocus >= 0 ? "due" : root.readToday.at >= 0 ? "read" : root.projFocus >= 0 ? "proj" : ""
  function sideAt() {
    return root.sideList === "due" ? root.dueFocus : root.sideList === "read" ? root.readToday.at : root.projFocus
  }
  // The keys onto a list's row; "" is the calendar.
  function sidePut(list, row) {
    root.dueFocus = list === "due" ? row : -1
    root.readToday.at = list === "read" ? row : -1
    root.projFocus = list === "proj" ? row : -1
    if (list === "") root.sideLast = null
  }
  // The walk's keys, the same in every list; false for a key it leaves to
  // the list (Enter, done, a new section…).
  function listWalk(event) {
    var lists = root.sideLists(), here = root.sideList, i = lists.indexOf(here), at = root.sideAt()
    if (i < 0) return false
    if (Sc.hit(event, "listDown")) {
      if (at < root.sideRows(here) - 1) root.sidePut(here, at + 1)
      else if (i < lists.length - 1) root.sidePut(lists[i + 1], 0)
    } else if (Sc.hit(event, "listUp")) {
      // At the top of the first list the walk stops: the calendar is left
      // and come back to by Tab, so ↑ held down never starts moving days.
      if (at > 0) root.sidePut(here, at - 1)
      else if (i > 0) root.sidePut(lists[i - 1], root.sideRows(lists[i - 1]) - 1)
    } else if (Sc.hit(event, "listFirst")) root.sidePut(lists[0], 0)
    else if (Sc.hit(event, "listLast")) root.sidePut("proj", Math.max(0, root.projects.length - 1))
    else if (Sc.hit(event, "listNext")) root.sidePut(i < lists.length - 1 ? lists[i + 1] : "", 0)
    else if (Sc.hit(event, "listPrev")) root.sidePut(i > 0 ? lists[i - 1] : "", 0)
    else if (Sc.hit(event, "listBack")) root.sidePut("", -1)
    else return false
    return true
  }

  // The sidebar opened again comes back to the row it was left on (item
  // 19's "remembering the last list and row"): a project by its tag, a
  // deadline or a paper only while the calendar is on the same day. Backing
  // out to the calendar forgets it, so the calendar is where Esc left you.
  property var sideLast: null        // { list, key, day }
  function noteSide() {
    // From the rows themselves: inside their change handlers the sideList
    // binding may not have caught up yet.
    var l = root.dueFocus >= 0 ? "due" : root.readToday.at >= 0 ? "read" : root.projFocus >= 0 ? "proj" : ""
    if (l === "") return
    var day = Days.key(root.calFocus)
    if (l === "proj") {
      if (root.projects.length === 0 && root.archivedProjects.length === 0) return
      var pr = root.projectAt(root.projFocus)
      root.sideLast = { list: l, key: pr ? pr.tag : root.projFocus === root.foldRow ? "\u0001fold" : "+", day: day }
    } else if (l === "due") {
      var d = root.focusDue[root.dueFocus]
      if (d) root.sideLast = { list: l, key: d.id, day: day }
    } else {
      var r = root.readToday.rows[root.readToday.at]
      if (r) root.sideLast = { list: l, key: r.pdf, day: day }
    }
  }
  onProjFocusChanged: root.noteSide()
  onDueFocusChanged: root.noteSide()
  Connections { target: root.readToday; function onAtChanged() { root.noteSide() } }
  function restoreSide() {
    var s = root.sideLast
    if (!s) return
    if (s.list === "proj") {
      var i = s.key === "+" ? root.projects.length : s.key === "\u0001fold" ? root.foldRow : root.projectIndex(s.key)
      if (i >= 0) root.sidePut("proj", i)
      return
    }
    if (s.day !== Days.key(root.calFocus)) return
    if (s.list === "due") {
      var j = root.focusDue.findIndex(function (d) { return d.id === s.key })
      if (j >= 0) root.sidePut("due", j)
    } else {
      var k = root.readToday.rows.findIndex(function (r) { return r.pdf === s.key })
      if (k >= 0) root.sidePut("read", k)
    }
  }

  // The projects, the most used first (Tags.byUse); the keys stay on the
  // project they were on while the list is read again.
  property var projectUses: ({})     // projects-used.json: { tag: [epoch seconds] }
  // A project just made from the sidebar: the keys land on it.
  property string projectToFocus: ""
  // `settling`: the list changed by an archive here, the keys put by it.
  function orderProjects(settling) {
    var on = root.projectAt(root.projFocus)
    var tag = root.projectToFocus !== "" ? root.projectToFocus : root.projFocus >= 0 && on ? on.tag : ""
    // On "+ new project" before the list was read (Tab at once): the
    // first project once it is, not the new row.
    var wasNew = root.projFocus >= 0 && root.projFocus === root.projects.length && root.projects.length > 0
    var wasFold = root.projFocus >= 0 && root.projFocus === root.foldRow
    root.projects = Tags.byUse(Tags.current(root.projectsListed), root.projectUses, Math.floor(Date.now() / 1000))
    root.archivedProjects = Tags.archived(root.projectsListed)
    if (tag !== "") {
      var i = root.projectIndex(tag)
      if (i >= 0 && tag === root.projectToFocus) root.projectToFocus = ""
      // On an archived one: its fold open, so the keys are on a row that shows.
      if (i > root.foldRow && root.foldRow >= 0 && !root.sideTyping && !settling) root.archiveOpen = true
      root.projFocus = i >= 0 ? i : Math.min(root.projFocus, root.projRowCount() - 1)
    } else if (wasNew) root.projFocus = root.projects.length
    else if (wasFold && root.foldRow >= 0) root.projFocus = root.foldRow
    else root.projFocus = Math.min(root.projFocus, root.projRowCount() - 1)
  }
  // One more use of a project, whichever way it was reached. The order
  // moves the next time the list is read (the sidebar opened), never under
  // the keys.
  function reached(tag) {
    if (!tag) return
    root.projectUses = Tags.used(root.projectUses, tag, Math.floor(Date.now() / 1000))
    projectUsesFile.setText(JSON.stringify(root.projectUses) + "\n")
  }

  // To a project's notes in the sidebar from wherever the keys are, by the
  // way it was reached (logged, so the ways can be weighed: plan.md item
  // 19 measures keys pressed): "type", "key", "switcher".
  function reachProject(pr, how) {
    if (!pr) return
    root.used("reach", how)
    // From the switcher, the way back is where the keys were before it
    // (`here` is the middle while its field has them).
    var from = root.switcherOpen ? root.switcherFrom : root.here
    if (root.switcherOpen) root.switcherDone()
    root.sideTyping = false
    if (!root.sidebarOpen) root.noteFrom("left", from)
    if (root.sidebarSpace !== "time") { root.spaceStep = -1; root.sidebarSpace = "time" }
    root.openProject(pr)
  }
  // Alt+1…9: the sidebar's first, second… project, as numbered there.
  function projectByKey(event) {
    var n = Sc.digitOf(event)   // a French keyboard's too (Shortcuts.js digitRow)
    var pr = root.projects[n - 1]
    if (pr) root.reachProject(pr, "key")
    else root.showHint(root.projects.length === 0 ? "no projects yet" : "the sidebar lists " + root.projects.length + (root.projects.length === 1 ? " project" : " projects"))
  }

  // Type to go: `#` and the letters, in the calendar or its lists, with no
  // field to open (`#`, since bare letters are the lists' own keys and
  // #thesis starts with the calendar's T). The keys go to the first match
  // as each letter is typed, the rest dim; ↑↓ step through the matches,
  // Enter opens, Esc or Backspace past the # stops where it is.
  property bool sideTyping: false
  property string sideTyped: ""
  // The archived after the current, under the fold (2026-12-06).
  readonly property var sideMatchesNow: root.sideTyping ? Tags.reach(root.projects, root.sideTyped) : []
  readonly property var sideMatchesAway: root.sideTyping && root.sideTyped !== "" ? Tags.reach(root.archivedProjects, root.sideTyped) : []
  readonly property var sideMatches: root.sideMatchesNow.concat(root.sideMatchesAway)
  // By tag: a project handed to QML (a row's modelData) is a copy, never
  // the same object as the list's.
  readonly property var sideMatchTags: root.sideMatches.map(function (p) { return p.tag })
  // A project's row in the list (an archived one's under the fold, whether
  // or not it is open); -1 for none. currentIndex: its place among the
  // current ones, which Alt+digit goes by.
  function projectIndex(tag) {
    var i = root.currentIndex(tag)
    if (i >= 0) return i
    var j = root.archivedProjects.findIndex(function (p) { return p.tag === tag })
    return j >= 0 ? root.projects.length + 2 + j : -1
  }
  function currentIndex(tag) { return root.projects.findIndex(function (p) { return p.tag === tag }) }
  function sideReachStart() {
    root.sideTyping = true
    root.sideTyped = ""
    // `#` alone, on a project: the keys stay on it until a letter is typed.
    // It went to the first project, and so off the row it was on whenever
    // the order by use had moved it (plan.md item 19; the live check
    // "letters nothing has keep the row" failed so, 2026-11-17).
    if (!root.projectAt(root.projFocus)) root.sideToMatch(0)
  }
  function sideToMatch(i) {
    var m = root.sideMatches[i]
    if (m) root.sidePut("proj", root.projectIndex(m.tag))
  }
  // Typing stopped on an archived match: its fold opens, so the keys stay
  // on a row that shows.
  function archiveSeen() {
    if (root.foldRow >= 0 && root.projFocus > root.foldRow) root.archiveOpen = true
  }
  // Find by typing (2026-11-22, the student: "easier to make searches
  // while typing, instead of first having to press tab and then #"): in
  // the calendar or its lists, a letter or digit starts finding a
  // project, with no key before it. The lists' own letter keys moved off
  // letters for it (Shortcuts.js: s and t to Shift+Enter and Ctrl+Enter,
  // as Shift- and Ctrl-click; p and w to Alt+P and Alt+W; j k to the
  // arrows; the calendar's t to Home).
  function sideFindStart(event) {
    var ch = root.typedChar(event)           // a dead key's accent goes on the next letter
    if (!root.sideLetter(ch)) return false
    root.sideTyping = true
    root.sideTyped = ch
    root.sideToMatch(0)
    return true
  }
  // A letter or digit of a project's name, in any alphabet with capitals
  // (Á, ж, λ; 2026-12-09), or _ - /.
  function sideLetter(ch) {
    return ch.length === 1 && (/[A-Za-z0-9\u00C0-\u024F_\-\/]/.test(ch) || ch.toLowerCase() !== ch.toUpperCase())
  }
  function sideTypeKey(event) {
    var mods = !root.typing(event)
    var ch = root.typedChar(event)
    if (root.deadMark !== "") return true    // a dead key: its letter is next
    var on = root.projectAt(root.projFocus)
    var at = on ? root.sideMatchTags.indexOf(on.tag) : -1
    if (event.key === Qt.Key_Escape) { root.sideTyping = false; root.archiveSeen(); return true }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      var pr = at >= 0 ? root.sideMatches[at] : root.sideMatches[0]
      var typed = root.sideTyped
      root.sideTyping = false
      // Shift+Enter a new section for it, Ctrl+Enter its tag at the
      // cursor, as on a row of the list; letters nothing has: a new
      // project, its name already in.
      if (!pr) { root.sidePut("proj", root.projects.length); root.openSidebarProject(typed); return true }
      if (event.modifiers & Qt.ShiftModifier) root.startClass(pr)
      else if (event.modifiers & Qt.ControlModifier) root.insertTag(pr)
      else root.reachProject(pr, "type")
      return true
    }
    if (event.key === Qt.Key_Backspace) {
      if (root.sideTyped === "") { root.sideTyping = false; root.archiveSeen() }
      else { root.sideTyped = root.lessOne(root.sideTyped); root.sideToMatch(0) }
      return true
    }
    if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
      var n = root.sideMatches.length
      if (n > 0) root.sideToMatch(((at < 0 ? 0 : at) + (event.key === Qt.Key_Down ? 1 : n - 1)) % n)
      return true
    }
    if (!mods && (root.sideLetter(ch) || (ch === " " && root.sideTyped !== ""))) {
      root.sideTyped += ch
      root.sideToMatch(0)
      return true
    }
    if (!mods && ch === "#") return true
    // ← → Home End move in a box: here there is nothing to move through,
    // and the letters are kept rather than lost (2026-12-09, the review).
    if (root.sideTyped !== "" && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0
        && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Home, Qt.Key_End].indexOf(event.key) >= 0) return true
    if (Sc.lone[event.key]) return false
    // Anything else ends the typing and is the key it always was.
    root.sideTyping = false
    return false
  }

  // The switcher (Ctrl+O, docs/keys-proposal.md's "find anything"):
  // projects first (preserving `#th` and Alt+1..9), plus vault notes/PDFs,
  // core views/actions, and `? <words>` full-text search across all notes
  // (including private notes, local-only). Esc gives the keys back.
  property bool switcherOpen: false
  readonly property var switcherField: switcherBox ? switcherBox.fieldRef : null
  readonly property string switcherStatus: switcherBox ? switcherBox.statusText : ""   // what it says under the field (the tests read it)
  property string switcherText: ""
  property int switcherPick: 0
  property string switcherPickKey: ""     // the row picked, by what it is: kept when rows arrive above it
  property string switcherFrom: "center"
  property var switcherFindHits: []
  property string switcherHitsFor: ""     // the words switcherFindHits were found for
  property int switcherFindTotal: 0       // lines that matched in all, the hits being the best of them
  property bool switcherFinding: false    // a search for the words typed is waiting or running
  property string switcherFindError: ""
  property bool switcherGoWhenFound: false
  property string switcherLastWords: ""   // the last `?` words that found something, offered again
  // The notes and papers opened last, newest first, kept in page.json:
  // the empty switcher lists them under the projects (2026-12-09).
  property var recentRels: []
  function noteRecent(rel) {
    if (!rel || rel.indexOf("zotero:") === 0) return
    if (root.recentRels[0] === rel) return
    root.recentRels = [rel].concat(root.recentRels.filter(function (r) { return r !== rel })).slice(0, 12)
    root.savePageState()
  }
  readonly property bool switcherAsking: root.switcherText.trim().charAt(0) === "?"
  readonly property string switcherWords: root.switcherAsking ? root.switcherText.trim().slice(1).trim() : ""
  // The hits on screen were found for other words (typing goes on): Enter
  // waits for these words' own.
  readonly property bool switcherStale: root.switcherWords !== "" && root.switcherHitsFor !== root.switcherWords

  Timer {
    id: switcherFindTimer
    interval: 160
    onTriggered: root.runSwitcherFind()
  }

  // One search at a time (2026-11-28: typing fast stopped a run and read
  // its empty answer as the new words', "no note holds…"). A run for words
  // no longer typed is stopped, and the words typed are searched once it
  // has ended (switcherFound).
  Process {
    id: switcherFindProc
    property string query: ""       // the words this run was started for
    property bool stopped: false
    stdout: StdioCollector { id: switcherFindOut }
    stderr: StdioCollector { id: switcherFindErr }
    onExited: function (code) {
      var q = switcherFindProc.query
      var stopped = switcherFindProc.stopped
      switcherFindProc.stopped = false
      Qt.callLater(function () { root.switcherFound(q, stopped, code, switcherFindOut.text, switcherFindErr.text) })
    }
  }

  function switcherFound(q, stopped, code, out, err) {
    if (!root.switcherOpen) { root.switcherFinding = false; return }
    if (stopped || q !== root.switcherWords) {
      if (root.switcherWords !== "" && root.switcherStale) root.runSwitcherFind()
      else root.switcherFinding = false
      return
    }
    root.switcherFinding = false
    var parsed = null
    try { parsed = JSON.parse(out) } catch (e) {}
    root.switcherHitsFor = q
    // A run that failed says so: it is not a search that found nothing.
    if (code !== 0 || !parsed) {
      var said = String(err || "").trim().split("\n").pop().replace(/^longhand-agent: /, "")
      root.switcherFindError = said || (code !== 0 ? "the runner stopped (" + code + ")" : "the runner gave no answer")
      root.switcherFindHits = []
      root.switcherFindTotal = 0
      root.switcherGoWhenFound = false
      return
    }
    root.switcherFindError = ""
    root.switcherFindHits = (parsed.hits || []).map(function (h) {
      return {
        kind: "hit", tag: "", path: h.path, line: h.line, bodyLine: h.body_line || h.line, date: h.date || "",
        heading: h.heading || "", text: h.text || "",
        title: h.text || h.path,
        sub: (h.date || root.fileName(h.path)) + (h.heading ? " · " + h.heading : "") + " · line " + h.line,
        hint: h.date ? "day" : "note"
      }
    })
    root.switcherFindTotal = parsed.total !== undefined ? parsed.total : root.switcherFindHits.length
    if (root.switcherFindHits.length > 0) root.switcherLastWords = q
    root.switcherPick = 0
    root.switcherPickKey = ""
    if (root.switcherGoWhenFound) {
      root.switcherGoWhenFound = false
      if (root.switcherFindHits.length > 0) root.switcherGo(false)
    }
  }

  function runSwitcherFind() {
    switcherFindTimer.stop()
    var q = root.switcherOpen ? root.switcherWords : ""
    if (q === "") {
      root.switcherFindHits = []
      root.switcherHitsFor = ""
      root.switcherFindError = ""
      root.switcherFinding = false
      return
    }
    if (switcherFindProc.running) {
      if (switcherFindProc.query !== q && !switcherFindProc.stopped) { switcherFindProc.stopped = true; switcherFindProc.signal(15) }
      root.switcherFinding = true
      return
    }
    if (!root.switcherStale && root.switcherFindError === "") { root.switcherFinding = false; return }   // found already
    root.flush()   // what was typed a moment ago is in what is searched
    switcherFindProc.query = q
    root.switcherFinding = true
    switcherFindProc.command = [svc.runner, "find", "--words", q, "--limit", "12"]
    switcherFindProc.running = true
  }

  function switcherViews() {
    return [
      { kind: "view", id: "dash", tag: "", title: "the dashboard", sub: "tasks, deadlines and what the agent proposes", keywords: "dashboard tasks deadlines proposals plan", hint: root.keyName("dashGo") || root.keyName("pane2") },
      { kind: "view", id: "today", tag: "", title: "today's note", sub: "back to today", keywords: "today home daily note", hint: root.keyName("today") },
      { kind: "view", id: "settings", tag: "", title: "settings", sub: "calendars, autonomy, search, sound, the pointer", keywords: "settings preferences calendar autonomy sound pointer", hint: root.keyName("settings") },
      { kind: "view", id: "keys", tag: "", title: "keys", sub: "every key the page answers to, and moving one", keywords: "keys shortcuts bindings help", hint: root.keyName("keys") },
      { kind: "view", id: "export", tag: "", title: "export", sub: "this section, or what is selected, as PDF, Word or Overleaf; on the dashboard, the deadline's", keywords: "export pdf print hand in word docx overleaf latex zip", hint: root.keyName("exportPdf") },
      { kind: "view", id: "files", tag: "", title: "files", sub: "your notes and papers, as folders in the sidebar", keywords: "files folders vault sidebar", hint: root.keyName("sideSpace") },
      { kind: "view", id: "time", tag: "", title: "calendar and projects", sub: "the sidebar's time space", keywords: "calendar time sidebar projects", hint: root.keyName("pane1") },
      { kind: "view", id: "agent", tag: "", title: "the agent", sub: "the day's conversation (beside a note from Files, the note's)", keywords: "agent chat day conversation", hint: root.keyName("dayChat") || root.keyName("pane3") },
      { kind: "view", id: "theme", tag: "", title: "theme", sub: "the page's colours, light and dark, and your own", keywords: "theme colours colors dark light look appearance", hint: "" },
      { kind: "view", id: "newProject", tag: "", title: "new project", sub: "name it in the sidebar", keywords: "new project add course create", hint: "" },
      { kind: "view", id: "whatsNew", tag: "", title: "what's new", sub: "in this version, and the update when one is out", keywords: "whats new what's changelog update version release", hint: root.keyName("whatsNew") }
    ]
  }

  // A paper's name and title as the rest of the page says them ("Moser et
  // al. 2023"), where the agent's list of files has them.
  readonly property var switcherNames: {
    var out = {}
    for (var i = 0; i < root.refFiles.length; i++) {
      var f = root.refFiles[i]
      if (f.kind === "paper" || /\.pdf$/i.test(f.rel)) out[f.rel] = { name: f.name || "", title: f.title || "" }
    }
    return out
  }
  function switcherFileMatches(q, out) {
    var _v = root.vaultIndexVersion
    if (!root.vaultIndex || !root.vaultIndex.paths) return []
    var fmt = svc.configured ? svc.dailyFormat() : ""
    return Switch.files(root.vaultIndex.paths, q, {
      daily: svc.config && svc.config.daily ? String(svc.config.daily.dir || "").replace(/^\/+|\/+$/g, "") : "",
      agentRoot: svc.agentRoot,
      names: root.switcherNames,
      // A note in the daily folder is a day when its name is one (a README there is a note).
      isDay: function (stem) { return fmt !== "" && !!Days.parse(stem, fmt) },
      max: 6, out: out
    })
  }

  // The rows, and how many more matched than are shown ("+N more").
  readonly property var switcherResult: {
    if (!root.switcherOpen) return { list: [], more: 0 }
    var raw = root.switcherText.trim()
    // Empty query: the projects in their exact Alt+1..9 order, then the
    // notes and papers opened last (2026-12-09).
    if (raw === "") {
      var _v = root.vaultIndexVersion
      var fmt0 = svc.configured ? svc.dailyFormat() : ""
      return { more: 0, list: Tags.reach(root.projects, "").map(function (p) {
        return Object.assign({ kind: "project" }, p)
      }).concat(Switch.recent(root.recentRels, root.vaultIndex ? root.vaultIndex.paths : null, {
        daily: svc.config && svc.config.daily ? String(svc.config.daily.dir || "").replace(/^\/+|\/+$/g, "") : "",
        names: root.switcherNames, skip: root.pdfRel !== "" ? root.pdfRel : root.noteRel,
        isDay: function (stem) { return fmt0 !== "" && !!Days.parse(stem, fmt0) }, max: 5
      })) }
    }
    // Full-text search across all user notes (`? <words>`).
    if (raw.charAt(0) === "?") return { list: root.switcherFindHits, more: 0 }
    // `@`: the note's headings, to jump to one (2026-12-09).
    if (raw.charAt(0) === "@") {
      var shown = svc.ready && root.pdfRel === "" && !root.dashOpen
      return { more: 0, list: shown ? Switch.headings(editor.rows.map(function (r) { return r.raw }), raw.slice(1)) : [] }
    }
    // `#` prefix: projects only; the archived after the current (2026-12-06).
    if (raw.charAt(0) === "#") {
      return { more: 0, list: Tags.reach(root.projects, raw).concat(raw.length > 1 ? Tags.reach(root.archivedProjects, raw) : []).map(function (p) {
        return Object.assign({ kind: "project" }, p)
      }) }
    }
    var out = []
    var projs = Tags.reach(root.projects, raw).concat(Tags.reach(root.archivedProjects, raw))
    for (var i = 0; i < projs.length && i < 6; i++) out.push(Object.assign({ kind: "project" }, projs[i]))
    var views = root.switcherViews()
    var vcount = 0
    for (var j = 0; j < views.length && vcount < 4; j++) {
      if (Switch.viewMatches(views[j], raw)) { out.push(views[j]); vcount++ }
    }
    var counted = {}
    var files = root.switcherFileMatches(raw, counted)
    for (var k = 0; k < files.length; k++) out.push(files[k])
    out.push({
      kind: "search", tag: "", query: raw,
      title: "search all notes for “" + raw + "”",
      sub: "full-text across every note, including private",
      hint: "? " + raw
    })
    return { list: out, more: Math.max(0, projs.length - 6) + (counted.more || 0) }
  }
  readonly property var switcherMatches: root.switcherResult.list
  readonly property int switcherMore: root.switcherResult.more
  function switcherKeyOf(it) {
    return it ? [it.kind || "project", it.tag || it.id || it.path || "", it.line || "", it.query || ""].join("\u0001") : ""
  }
  onSwitcherPickChanged: root.switcherPickKey = root.switcherKeyOf(root.switcherMatches[root.switcherPick])
  // Rows arriving while one is picked (the names read, the papers' names):
  // the pick stays on what it was, not on the row now at its place.
  onSwitcherMatchesChanged: {
    var m = root.switcherMatches
    if (root.switcherPickKey !== "") {
      for (var i = 0; i < m.length; i++) {
        if (root.switcherKeyOf(m[i]) === root.switcherPickKey) { if (i !== root.switcherPick) root.switcherPick = i; return }
      }
    }
    if (root.switcherPick >= m.length) root.switcherPick = Math.max(0, m.length - 1)
    root.switcherPickKey = root.switcherKeyOf(m[root.switcherPick])
  }

  onSwitcherTextChanged: {
    root.switcherPick = 0
    root.switcherPickKey = ""
    root.switcherFindError = ""
    root.switcherGoWhenFound = false
    if (root.switcherOpen && root.switcherWords !== "") {
      // Searching from the first letter: never "no note holds…" before
      // the words were looked for.
      if (root.switcherStale) { root.switcherFinding = true; switcherFindTimer.restart() }
      else { switcherFindTimer.stop(); root.switcherFinding = switcherFindProc.running && switcherFindProc.query === root.switcherWords && !switcherFindProc.stopped }
    } else {
      switcherFindTimer.stop()
      root.switcherFinding = false
      if (root.switcherAsking) { root.switcherFindHits = []; root.switcherHitsFor = ""; root.switcherFindTotal = 0 }
    }
  }

  function openSwitcher(prefill) {
    // Open already (Ctrl+Shift+O over it): where the keys were stays the way back.
    if (!root.switcherOpen) root.switcherFrom = root.here
    root.used("switcher")
    root.switcherFindHits = []
    root.switcherHitsFor = ""
    root.switcherFindTotal = 0
    root.switcherFindError = ""
    root.switcherFinding = false
    root.switcherGoWhenFound = false
    root.switcherText = prefill || ""
    root.switcherPick = 0
    root.switcherPickKey = ""
    root.switcherOpen = true
    if (root.projectsListed.length === 0) root.refreshProjects()
    if (root.refFiles.length === 0) root.loadRefFiles()   // papers by their names, as the sidebar shows them
    root.freshIndex()
    switcherBox.fieldRef.text = prefill || ""
    switcherBox.fieldRef.cursorPosition = switcherBox.fieldRef.text.length
    switcherBox.fieldRef.forceActiveFocus()
  }

  function toggleSwitcher() {
    if (root.switcherOpen) { root.closeSwitcher(); return }
    root.openSwitcher("")
  }
  // Ctrl+Shift+O: the switcher on `?`. Over it on `?` already, it closes,
  // as Ctrl+O does over its own; over other letters, they become the words.
  function findAll() {
    // The last words searched come back selected: Enter finds them again,
    // a letter types over them (2026-12-09).
    if (!root.switcherOpen) {
      root.openSwitcher("? " + root.switcherLastWords)
      if (root.switcherLastWords !== "") switcherBox.fieldRef.select(2, switcherBox.fieldRef.text.length)
      return
    }
    if (root.switcherAsking) { root.closeSwitcher(); return }
    var w = root.switcherText.trim().replace(/^#/, "")
    switcherBox.fieldRef.text = "? " + w
    switcherBox.fieldRef.cursorPosition = switcherBox.fieldRef.text.length
  }
  // The switcher gone, however it goes (Esc, a pick, a click elsewhere, the
  // page closing): no search left running or waiting for it.
  function switcherDone() {
    switcherFindTimer.stop()
    if (switcherFindProc.running && !switcherFindProc.stopped) { switcherFindProc.stopped = true; switcherFindProc.signal(15) }
    root.switcherFinding = false
    root.switcherGoWhenFound = false
    root.switcherOpen = false
  }
  function closeSwitcher() {
    root.switcherDone()
    if (!root.focusPane(root.switcherFrom)) root.focusCenter()
  }

  // Where a note or a hit leads: a day as a day (the calendar's cursor
  // with it), any other note as a file, a paper in the reader; to the line
  // when there is one, the words lit. What was over the middle (the
  // dashboard, keys, settings, a paper, the export) gives way to it, and
  // a jump inside the note open is a step back too (Ctrl+[).
  function switcherLand(item, line, words) {
    if (root.exportOpen) { root.exportFromDash = false; root.closeExport() }
    if (/\.pdf$/i.test(item.path || "")) { root.openPdf(item.path); return }
    var same = svc.ready && (item.date ? item.date === svc.noteDate && root.dayNote : item.path === svc.filePath)
    // A tab reads the file whole: a hit's line there is the file's, not
    // the body's under its header.
    if (root.toTab(item.date ? root.dayRel(item.date) : item.path, { line: line > 0 && item.kind === "hit" ? item.line || line : line, words: line > 0 ? (words || "") : "" })) return
    root.pendingLine = line
    root.pendingWords = line > 0 ? (words || "") : ""
    if (same && line > 0) root.remember()
    if (item.date) {
      var d = svc.configured ? Days.parse(item.date, svc.dailyFormat()) : null
      if (d) root.calFocus = d.date
      root.openNote(item.date)
    } else root.openFile(item.path, false)
    root.showNote()
    if (same) root.landOnLine()
  }
  function switcherGo(asPage) {
    // Enter while the hits are for words typed before: these words' own, once found.
    if (root.switcherAsking && root.switcherStale) {
      root.switcherGoWhenFound = true
      root.runSwitcherFind()
      return
    }
    var item = root.switcherMatches[root.switcherPick]
    if (!item) return
    if (item.kind === "project") {
      if (asPage) {
        root.closeSwitcher()
        root.used("reach", "switcher-page")
        root.openProjectPage(item.tag)
      } else root.reachProject(item, "switcher")
      return
    }
    if (item.kind === "search") {
      switcherBox.fieldRef.text = "? " + item.query
      switcherBox.fieldRef.cursorPosition = switcherBox.fieldRef.text.length
      switcherBox.fieldRef.forceActiveFocus()
      root.runSwitcherFind()   // now, not after the typing pause too (it ran twice)
      return
    }
    if (item.kind === "view") {
      root.closeSwitcher()
      // A view is opened, never closed: picked while it is open, the keys go to it.
      if (item.id === "dash") root.showDash()
      else if (item.id === "today") root.goToday()
      else if (item.id === "settings") { if (root.centerView !== "settings") root.toggleSettings(); else root.focusCenter() }
      else if (item.id === "keys") { if (!root.keysOpen) root.toggleKeys(); else root.focusCenter() }
      else if (item.id === "export") {
        if (root.centerView === "dash") root.exportFocused()
        else { root.showNote(); root.openExport() }
      }
      else if (item.id === "files" || item.id === "time") root.setSpace(item.id)
      else if (item.id === "agent") root.openDay("")
      else if (item.id === "theme") { if (!root.settingsOpen) root.toggleSettings(); root.openTheme() }
      else if (item.id === "newProject") { root.setSpace("time"); root.sidePut("proj", root.projects.length); root.openSidebarProject("") }
      else if (item.id === "whatsNew") { if (!root.whatsNewOpen) root.toggleWhatsNew() }
      return
    }
    if (item.kind === "heading") {
      root.closeSwitcher()
      root.remember()
      root.pendingLine = item.line
      root.pendingWords = ""
      root.showNote()
      root.landOnLine()
      return
    }
    if (item.kind === "file") {
      root.closeSwitcher()
      root.switcherLand(item, -1, "")
      return
    }
    if (item.kind === "hit") {
      var words = root.switcherWords
      root.closeSwitcher()
      root.switcherLand(item, item.bodyLine || item.line || 1, words)
      return
    }
  }
  // Alt+Enter (Ctrl+click, a middle click) on a note, a day, a paper or a
  // hit in one: it in a tab, the note kept. Anything else as Enter.
  function switcherTab() {
    var item = root.switcherMatches[root.switcherPick]
    if (!item || (item.kind !== "file" && item.kind !== "hit") || (root.switcherAsking && root.switcherStale)) { root.switcherGo(false); return }
    var rel = item.path || (item.date ? root.dayRel(item.date) : "")
    var words = root.switcherWords
    root.closeSwitcher()
    // A hit keeps its line in the tab, as Enter keeps it here (2026-12-09,
    // the review); the note shown here already: to its line here.
    if (item.kind === "hit" && root.shownHere(rel)) { root.switcherLand(item, item.bodyLine || item.line || 1, words); return }
    if (root.openInTab(rel) && item.kind === "hit" && root.besideSheetRef) root.besideSheetRef.landAt(rel, { line: item.line || 1 })
  }
  // Ctrl+Shift+C over the switcher: the path of the row picked (a hit's
  // with its line), not of what is behind it.
  function switcherCopyPath() {
    var it = root.switcherMatches[root.switcherPick]
    var vault = svc.config ? String(svc.config.vault || "").replace(/[\/\\]+$/, "") : ""
    if (!it || !it.path || vault === "") return false
    var p = vault + "/" + it.path + (it.kind === "hit" ? ":" + it.line : "")
    editor.copyText(p)
    root.showHint("copied " + p.replace(Quickshell.env("HOME") + "/", "~/"))
    root.used("copy-path", "switcher")
    return true
  }
  // Keys the switcher answers before the page's: those that would act on
  // what is behind it.
  function switcherFirst(event) {
    if (Sc.hit(event, "copyPath")) return root.switcherCopyPath()
    return false
  }
  function switcherKey(event) {
    var n = root.switcherMatches.length
    if (Sc.hit(event, "switchUp")) { if (n > 0) root.switcherPick = (root.switcherPick + n - 1) % n }
    else if (Sc.hit(event, "switchDown")) { if (n > 0) root.switcherPick = (root.switcherPick + 1) % n }
    else if (Sc.hit(event, "switchScreenUp")) { if (n > 0) root.switcherPick = Math.max(0, root.switcherPick - switcherBox.screenRows()) }
    else if (Sc.hit(event, "switchScreenDown")) { if (n > 0) root.switcherPick = Math.min(n - 1, root.switcherPick + switcherBox.screenRows()) }
    else if (Sc.hit(event, "openTab")) root.switcherTab()
    else if (Sc.hit(event, "switchGo")) root.switcherGo(false)
    else if (Sc.hit(event, "switchPage")) root.switcherGo(true)
    else if (Sc.hit(event, "switchClose")) root.closeSwitcher()
    else return false
    return true
  }

  // Back out of a project to the list it came from.
  function leaveProject() {
    root.projectOpen = false
    root.docFocus = -1
    root.projectPaperFocus = -1
    root.sections = []
    var i = root.projectIndex(root.projectTag)
    if (i > root.foldRow && root.foldRow >= 0) root.archiveOpen = true
    root.projFocus = Math.max(0, i)
    sidebar.sidebarKeysRef.forceActiveFocus()
  }

  // Up and down through the project's view, one list (ProjectView.js).
  function moveSectionFocus(d) {
    var k = PV.step(root.projectRows, root.projectFocusKey, d)
    if (k !== "") root.pickProjectRow(k)
  }

  // The open project's documents, as the runner listed them with the
  // projects; opened in the PDF viewer, never in the page.
  function projectDocs() {
    var all = root.allProjects
    for (var k = 0; k < all.length; k++)
      if (all[k].tag === root.projectTag) return all[k].docs || []
    return []
  }

  // A project's page (plan.md item 5, 2026-11-16): everything of it in one
  // scroll — next session, deadlines, its folder's "Now", its papers and
  // the questions waiting in them, its working files, every section of its
  // tag in the daily notes — written by the runner (`project-page`) into the
  // state folder and shown read-only; its links go where each thing is
  // written. Written again each time it is opened.
  function openProjectPage(tag) {
    if (!tag) return
    root.used("project-page", tag)
    root.reached(tag)
    root.showHint("gathering #" + tag + "…")
    projectPageProc.what = "the project's page"
    projectPageProc.command = [svc.runner, "project-page", "--tag", tag]
    projectPageProc.running = true
  }
  // The project's week (2026-11-17): done, written, read, what is coming
  // and what to ask — gathered by the runner (`week --page`), read-only, the
  // same way as the project's page.
  function openProjectWeek(tag) {
    if (!tag) return
    root.used("project-week", tag)
    root.reached(tag)
    root.showHint("gathering #" + tag + "'s week…")
    projectPageProc.what = "the project's week"
    projectPageProc.command = [svc.runner, "week", "--tag", tag, "--page"]
    projectPageProc.running = true
  }
  Process {
    id: projectPageProc
    property string what: "the project's page"
    stdout: StdioCollector {
      id: projectPageOut
      onStreamFinished: {
        var o = null
        try { o = JSON.parse(projectPageOut.text) } catch (e) { o = null }
        if (o && o.path) { root.hint = ""; root.openFile(o.path, true) }
        else root.showHint(projectPageProc.what + " could not be made")
      }
    }
  }

  // A project's document: a PDF in the vault opens in the page's reader
  // (since the reader, 2026-11-16), anything else in its own application.
  function openDocument(d) {
    if (!d) return
    root.used("document", "open")
    var vault = svc.configured ? svc.config.vault + "/" : ""
    if (vault !== "" && String(d.path).indexOf(vault) === 0 && /\.pdf$/i.test(d.path)) {
      root.openPdf(String(d.path).slice(vault.length))
      return
    }
    Qt.openUrlExternally(Links.fileUrl(d.path))
  }

  // A Zotero paper with no PDF here, picked in the project's list with the
  // keys there: its card over the middle says what it has (2026-12-06).
  readonly property var zoteroCardPaper: root.projectOpen && root.here === "left" && !root.cardOpen && !root.whatsNewOpen && !root.addOpen
    && !root.keysOpen && !root.settingsOpen && root.projectRow && root.projectRow.away ? root.projectRow.paper : null
  // Enter's words on the card, by what Zotero has for it.
  function zoteroBest(state) {
    return state === "elsewhere" ? "Download it in Zotero"
      : state === "lost" ? "Open where it was saved from"
      : state === "doi" ? "Open at doi.org"
      : state === "page" ? "Open the saved page"
      : state === "link" ? "Open the link"
      : "Show in Zotero"
  }
  function showInZotero(p) {
    if (!p || !p.zotero) return
    root.used("project-paper", "zotero-show")
    Qt.openUrlExternally(p.zotero.select || ("zotero://select/library/items/" + p.zotero.item))
    root.showHint("shown in Zotero")
  }
  function copyPlain(t, said) {
    citeClip.text = t
    citeClip.selectAll()
    citeClip.copy()
    citeClip.text = ""
    root.showHint("copied " + said)
  }
  // Its citation, as a note cites it ([@key]; docs/zotero.md).
  function copyCite(p) {
    if (!p || !p.zotero || !p.zotero.citekey) return
    root.used("project-paper", "zotero-cite")
    root.copyPlain("[@" + p.zotero.citekey + "]", "[@" + p.zotero.citekey + "]")
  }
  // Finding it by hand, when Longhand could not get it (2026-12-06, Pedro:
  // "the title of the article can be copied, the DOI as well, I can click
  // on the DOI and go to the article"): its title, its DOI, the article's
  // page, and a search for it, each a key.
  function zoteroTitleOf(p) { return p ? String((p.cite && p.cite.title) || p.title || "") : "" }
  function copyZoteroTitle(p) {
    var t = root.zoteroTitleOf(p)
    if (t === "") return
    root.used("project-paper", "zotero-copy-title")
    root.copyPlain(t, "its title")
  }
  function copyZoteroDoi(p) {
    if (!p || !p.zotero || !p.zotero.doi) { root.showHint("Zotero has no DOI for it"); return }
    root.used("project-paper", "zotero-copy-doi")
    root.copyPlain(p.zotero.doi, "its DOI, " + p.zotero.doi)
  }
  function zoteroScholar(p) {
    var t = root.zoteroTitleOf(p)
    if (t === "") return
    root.used("project-paper", "zotero-scholar")
    Qt.openUrlExternally("https://scholar.google.com/scholar?q=" + encodeURIComponent("\"" + t + "\""))
    root.zoteroWatch(p, "searched for in your browser: download it there, and Longhand takes it from Downloads")
  }
  function zoteroWatch(p, say) {
    if (!p || !p.zotero || p.zotero.state === "elsewhere") return
    root.setZoteroGet(p.zotero.item, { state: "waiting", since: Date.now() / 1000 - 5, say: say })
    root.zoteroWaitAll()
  }

  // A paper's missing PDF, got and put into Zotero (2026-12-06, Pedro:
  // "what happens after the person downloads it?"; agent/getpdf.py). Per
  // paper (its Zotero key): { state, say, url, file, move, since }, the
  // state one of "getting", "waiting" (in the person's browser, Downloads
  // looked in every few seconds), "unsure" (a file that may be it: asked),
  // "no" / "failed" / "refused" (said, Enter tries again). Done, the PDF
  // opens at once (Pedro: "ok") and the paper is on the Shelf.
  property var zoteroGets: ({})
  property string zoteroGetting: ""
  readonly property int zoteroWaitMinutes: 20
  function zoteroGetOf(p) { return p && p.zotero ? (root.zoteroGets[p.zotero.item] || null) : null }
  function setZoteroGet(item, v) {
    var g = Object.assign({}, root.zoteroGets)
    if (v) g[item] = v
    else delete g[item]
    root.zoteroGets = g
  }
  // Enter on a Zotero paper with no PDF here.
  function zoteroAct(p) {
    if (!p || !p.zotero) return
    var z = p.zotero, g = root.zoteroGetOf(p)
    // Zotero has it on another computer: Zotero downloads it when opened,
    // and the project is read again while that happens.
    if (z.state === "elsewhere") {
      root.used("project-paper", "zotero-elsewhere")
      Qt.openUrlExternally(z.open)
      zoteroLook.left = 24
      zoteroLook.restart()
      root.showHint("opened in Zotero, which downloads its PDF: it moves to the Shelf when it is here")
      return
    }
    if (g && g.state === "getting") return
    if (g && g.state === "unsure") { root.zoteroGet(z.item, g.file, true, !!g.move); return }
    // Left by "get all" for the person: its page opens now, and Downloads is watched.
    if (g && g.state === "browser" && g.r) { root.zoteroGot(z.item, g.r); return }
    root.zoteroGet(z.item, "", false, false)
  }
  function zoteroGet(item, file, sure, move) {
    if (zoteroGetProc.running) { root.showHint("one PDF at a time: the one being got first"); return }
    if (zoteroAllProc.running) { root.showHint("getting all of To get first: this one is among them"); return }
    root.used("project-paper", file ? "zotero-file" : "zotero-get")
    root.zoteroGetting = item
    root.setZoteroGet(item, { state: "getting", file: !!file, steps: [] })
    zoteroGetProc.command = [svc.readBin, "zotero-get", "--progress", "--item", item].concat(file ? ["--file", file] : [])
      .concat(sure ? ["--sure"] : []).concat(move ? ["--move"] : [])
    zoteroGetProc.running = true
  }
  function zoteroGot(item, r) {
    // Stopped by the person (stopZoteroGet): its end says nothing.
    if (item !== "" && item === root.zoteroStopped) { root.zoteroStopped = ""; return }
    if (!r || !r.state) r = { state: "failed", say: "Longhand could not do it" }
    root.addPaperGot(item, r)
    if (r.state === "here") {
      root.setZoteroGet(item, null)
      // A paper of the project's .bib goes beside it, not into Zotero (2026-12-08).
      root.showHint(item.indexOf("bib:") === 0 ? (r.say || "saved beside its bibliography") + ", and on the Shelf" : "in Zotero now, and on the Shelf")
      if (r.pdf) {
        root.projectRowKey = "p:" + r.pdf
        root.openPdf(r.pdf)
      }
      root.refreshProjectPapers()
      return
    }
    if (r.state === "browser" || r.state === "no") {
      // Only the person can get it: their browser at its address, and
      // Downloads looked in until it comes.
      // The article's own page (its DOI) before an address that failed: a
      // person finds the PDF from there (2026-12-06: a saved Europe PMC
      // address opened as an error in the browser).
      var p = root.zoteroPaperOf(item)
      var url = r.page || (p && p.zotero.doi ? "https://doi.org/" + p.zotero.doi : r.url || (p ? p.zotero.open : ""))
      if (url !== "" && url.indexOf("zotero:") !== 0) Qt.openUrlExternally(url)
      root.setZoteroGet(item, { state: "waiting", url: url, since: Date.now() / 1000 - 5,
                                say: (r.state === "no" ? "the PDF there is another paper's" : r.say) + ". "
                                     + ({ pmc: "Its free copy's page in PubMed Central", free: "Its free copy's page", doi: "The article's page" }[r.pageKind]
                                        || (url.indexOf("https://doi.org/") === 0 ? "The article's page" : "Its address")) + " opened in your browser: download it there, and Longhand takes it from Downloads" })
      root.zoteroWaitAll()
      return
    }
    root.setZoteroGet(item, r)
  }
  function openOutside(path) { Qt.openUrlExternally(Links.fileUrl(path)) }
  function zoteroPaperOf(item) {
    for (var i = 0; i < root.projectPapers.length; i++)
      if (root.projectPapers[i].zotero && root.projectPapers[i].zotero.item === item) return root.projectPapers[i]
    return null
  }
  // Downloads, for the papers waiting: one at a time, every few seconds,
  // for zoteroWaitMinutes.
  property string zoteroWaitLast: ""      // the paper looked for last: the next one's turn now
  function zoteroWaitAll() {
    if (zoteroWaitProc.running || zoteroGetProc.running) return
    var now = Date.now() / 1000, waiting = []
    for (var k in root.zoteroGets) {
      var g = root.zoteroGets[k]
      if (g.state !== "waiting") continue
      if (now - g.since > root.zoteroWaitMinutes * 60) {
        root.setZoteroGet(k, { state: "failed", say: "no PDF of it came to Downloads; Enter tries again" })
        continue
      }
      waiting.push(k)
    }
    if (waiting.length === 0) return
    // Each waiting paper in its turn (2026-12-09 review: the first one
    // waiting was the only one looked for, the others until it timed out).
    var item = waiting[(waiting.indexOf(root.zoteroWaitLast) + 1) % waiting.length]
    root.zoteroWaitLast = item
    zoteroWaitProc.item = item
    zoteroWaitProc.command = [svc.readBin, "zotero-wait", "--item", item, "--since", String(root.zoteroGets[item].since)]
    zoteroWaitProc.running = true
  }
  Process {
    id: zoteroWaitProc
    property string item: ""
    stdout: StdioCollector {
      id: zoteroWaitOut
      onStreamFinished: {
        var r = null
        try { r = JSON.parse(zoteroWaitOut.text) } catch (e) { r = null }
        var item = zoteroWaitProc.item, g = root.zoteroGets[item]
        if (!r || !r.file || !g || g.state !== "waiting") return
        if (r.match === "yes") root.zoteroGet(item, r.file, false, true)
        else root.setZoteroGet(item, { state: "unsure", file: r.file, move: true,
                                       say: "a PDF came to Downloads (" + r.file.replace(/^.*[\\/]/, "") + "), and Longhand cannot tell from its words whether it is this paper" })
      }
    }
  }
  function stopZoteroWait(p) {
    var g = root.zoteroGetOf(p)
    if (g && g.state === "waiting") { root.setZoteroGet(p.zotero.item, null); root.showHint("stopped waiting for it") }
  }
  // The card's PDF being got, stopped: Esc in the list, or its Stop
  // (2026-12-09, the audit: a slow fetch could not be called off). Not
  // once Zotero is asked or the file is going in: never stopped halfway.
  // True when the key was this one's.
  property string zoteroStopped: ""
  function stopZoteroGet() {
    var p = root.zoteroCardPaper, g = root.zoteroGetOf(p)
    if (!g || g.state !== "getting" || !zoteroGetProc.running || root.zoteroGetting !== p.zotero.item) return false
    var seen = (g.steps || []).map(function (s) { return s.step })
    if (seen.indexOf("ask") >= 0 || seen.indexOf("add") >= 0 || seen.indexOf("open") >= 0) {
      root.showHint("it is going into Zotero now: not stopped halfway")
      return true
    }
    root.used("project-paper", "zotero-stop")
    root.zoteroStopped = p.zotero.item
    root.setZoteroGet(p.zotero.item, null)
    zoteroGetProc.running = false
    root.showHint("stopped getting it · " + root.keyName("listOpen") + " tries again")
    return true
  }
  function zoteroBrowser(p) {
    if (!p || !p.zotero) return
    var z = p.zotero, url = z.doi ? "https://doi.org/" + z.doi : z.state === "elsewhere" || z.state === "none" ? "" : z.open
    if (url === "") { root.showInZotero(p); return }
    Qt.openUrlExternally(url)
    root.zoteroWatch(p, "opened in your browser: download it there, and Longhand takes it from Downloads")
  }
  Timer {
    interval: 3000
    repeat: true
    running: Object.keys(root.zoteroGets).some(function (k) { return root.zoteroGets[k].state === "waiting" })
    onTriggered: root.zoteroWaitAll()
  }
  Timer {
    id: zoteroLook
    property int left: 0
    interval: 5000
    onTriggered: { root.refreshProjectPapers(); zoteroLook.left -= 1; if (zoteroLook.left > 0) zoteroLook.restart() }
  }
  // Each step as it starts, a line each (`--progress`), then the result.
  // Zotero's own dialog (the first time: may Longhand add files?) opens in
  // Zotero, behind the page: Zotero is brought forward to answer it
  // (2026-12-06, Pedro stared at "Getting…" not knowing it was there).
  // Every PDF of the project's To get at once (2026-12-08, Pedro: "go
  // ahead"; getpdf.get_all): each row says how it goes, the To get fold
  // counts, and at the end one line says what came and what waits for the
  // person. Nothing opens while it runs: a PDF that only the person can get
  // is left for Enter (its page, then Downloads, as for one paper).
  property var zoteroBatch: null        // { total, ended, here, browser, unsure, elsewhere, failed }
  readonly property string zoteroBatchSaid: {
    var b = root.zoteroBatch
    if (!b || !zoteroAllProc.running) return ""
    return "  ·  getting " + Math.min(b.total, b.ended + 1) + " of " + b.total + "…"
  }
  function zoteroGetAll() {
    if (!root.projectOpen) return
    if (zoteroAllProc.running) { root.showHint("already getting all of To get"); return }
    if (zoteroGetProc.running) { root.showHint("one PDF is being got: all of To get once it is in"); return }
    var keys = root.projectPapers.filter(function (p) {
      var g = p.zotero ? root.zoteroGets[p.zotero.item] : null
      return p.zotero && !p.pdf && !p.missing && p.zotero.group === "get" && !(g && g.state === "waiting")
    }).map(function (p) { return p.zotero.item })
    if (keys.length === 0) { root.showHint("nothing to get: no paper of this project is in To get"); return }
    root.used("project-paper", "zotero-get-all")
    var g = Object.assign({}, root.zoteroGets)
    keys.forEach(function (k) { g[k] = { state: "getting", steps: [], batch: true } })
    root.zoteroGets = g
    root.zoteroBatch = { total: keys.length, ended: 0, here: 0, browser: 0, unsure: 0, elsewhere: 0, failed: 0 }
    root.showHint("getting the " + keys.length + (keys.length === 1 ? " PDF" : " PDFs") + " of To get into Zotero…")
    zoteroAllProc.command = [svc.readBin, "zotero-get-all", "--progress", "--items", keys.join(",")]
    zoteroAllProc.running = true
  }
  // A paper added by its DOI or a link (2026-12-08; agent/addpaper.py),
  // in a card with a field to paste it into (2026-12-09, Pedro: "but where
  // do I paste the DOI?"; AddPaperCard.qml). The card looks it up as soon
  // as it is pasted, says what it found and where it goes, and Enter adds
  // it to the project's Zotero collection; its PDF is then got as To get's
  // are, and opened. Esc closes the card; the work goes on in the hint.
  property bool addOpen: false
  property string addFrom: "center"
  property string addTag: ""             // the project the card was opened in (zoteroAddPaper)
  // "" (nothing looked up), "looking", "found", "failed", "adding",
  // "getting" (its PDF), "needs" (only the person can get it), "done".
  property string addPhase: ""
  property string addText: ""            // what the field holds
  property string addLooked: ""          // what the shown result was looked up from
  property var addLook: null              // `zotero-add --look`'s answer
  property var addResult: null            // `zotero-add`'s answer
  property string addSay: ""
  property var addSteps: []               // the steps `zotero-add` said, as it went
  property string zoteroAdding: ""
  readonly property var addCard: addPaperLoader.item
  // A DOI, an arXiv id or an address (agent/addpaper.py, `what`).
  function addPaperLike(t) {
    t = String(t || "").trim()
    return t !== "" && t.indexOf("\n") < 0 && t.length <= 2000
      && (/10\.\d{4,9}\/\S+/.test(t) || /^(arxiv:)?\d{4}\.\d{4,5}(v\d+)?$/i.test(t) || /arxiv\.org\//i.test(t) || /^https?:\/\/\S+$/i.test(t))
  }
  function zoteroAddPaper() {
    if (!root.projectOpen || root.projectTag === "") return
    if (root.addOpen) { root.addCard.fieldRef.forceActiveFocus(); return }
    root.addFrom = root.here
    if (root.switcherOpen) root.switcherDone()
    root.used("project-paper", "zotero-add")
    root.addOpen = true
    // The project it adds to, as it was opened: one still being added
    // goes on to its own, whichever project the card opens in again.
    if (!zoteroAddProc.running && root.addPhase !== "getting") root.addTag = root.projectTag
    Qt.callLater(function () { if (root.addCard) { root.addCard.fieldRef.forceActiveFocus(); root.addCard.fieldRef.selectAll() } })
    // Still adding the last one: the card shows how that goes.
    if (zoteroAddProc.running || root.addPhase === "getting") return
    citeClip.text = ""
    citeClip.paste()
    var t = String(citeClip.text || "").trim()
    citeClip.text = ""
    root.addPhase = ""
    root.addLook = null
    root.addResult = null
    root.addSay = ""
    root.addSteps = []
    root.addText = root.addPaperLike(t) ? t : ""
    if (root.addText !== "") root.addPaperFind()
  }
  // `quietly`: the page went on elsewhere (another project, the
  // dashboard, settings; AddPaperCard.qml), the keys left where they went.
  function closeAddPaper(quietly) {
    if (!root.addOpen) return
    root.addOpen = false
    addPaperLook.stop()
    // A look still under way is called off (2026-12-09, the audit: a slow
    // one went on after Esc); it writes nothing, so nothing is left half
    // done. An add goes on, as the card says.
    if (zoteroAddProc.running && zoteroAddProc.mode === "look" && !zoteroAddProc.next) {
      zoteroAddProc.ended = true
      zoteroAddProc.running = false
      root.addPhase = ""
      root.addLook = null
    }
    if (quietly) return
    if (!root.pdfShown && !root.focusPane(root.addFrom)) root.focusCenter()
  }
  // Typed or pasted into the field: looked up once it reads as a paper's.
  function addPaperTyped(t) {
    root.addText = t
    if (["adding", "getting"].indexOf(root.addPhase) >= 0) return
    if (t.trim() === root.addLooked && root.addLook) { root.addPhase = "found"; return }
    root.addPhase = ""
    root.addLook = null
    root.addResult = null
    if (root.addPaperLike(t)) addPaperLook.restart()
    else addPaperLook.stop()
  }
  Timer { id: addPaperLook; interval: 450; onTriggered: root.addPaperFind() }
  function addPaperFind() {
    var t = root.addText.trim()
    if (t === "") { root.addPhase = "failed"; root.addSay = "paste a paper's DOI, an arXiv id or a link to the article"; return }
    if (zoteroAddProc.running) { addPaperLook.restart(); return }
    root.addPhase = "looking"
    root.addLooked = t
    root.addSteps = []
    zoteroAddProc.mode = "look"
    zoteroAddProc.command = [svc.readBin, "zotero-add", "--look", "--tag", root.projectTag, "--text=" + t]
    zoteroAddProc.running = true
  }
  // Enter, and the card's first button.
  function addPaperGo() {
    var ph = root.addPhase
    if (ph === "" || ph === "failed") { if (root.addResult && root.addResult.item) root.addPaperShow(); else root.addPaperFind(); return }
    if (ph === "looking" || ph === "adding" || ph === "getting") return
    if (ph === "found" && root.addLook.state !== "there") {
      root.addPhase = "adding"
      root.addSteps = []
      root.zoteroAdding = String(root.addLook.found && root.addLook.found.title || root.addLooked).slice(0, 60)
      // The record the look found is kept by longhand-read itself: not
      // handed back here, where a long one passed Windows' 32 KB command line.
      var cmd = [svc.readBin, "zotero-add", "--progress", "--tag", root.projectTag, "--text=" + root.addLooked]
      // The look's result line comes before its process has ended
      // (2026-12-09, Windows page test): an Enter then would start nothing,
      // the card stuck on "Adding". It starts once the look has ended.
      if (zoteroAddProc.running) { zoteroAddProc.next = cmd; return }
      zoteroAddProc.mode = "add"
      zoteroAddProc.command = cmd
      zoteroAddProc.running = true
      return
    }
    root.addPaperShow()
  }
  // The paper picked in the project's list, the card gone.
  function addPaperShow() {
    var item = root.addResult && root.addResult.item ? root.addResult.item : root.addLook ? root.addLook.item : ""
    root.closeAddPaper()
    if (item === "") return
    root.projectFolds = Object.assign({}, root.projectFolds, { added: true })
    root.projectRowKey = root.projectRows.some(function (r) { return r.key === "n:" + item }) ? "n:" + item : "z:" + item
    root.focusPane("left")
  }
  function addPaperKey(event) {
    if (root.anywhereKey(event)) return true
    var seq = Sc.fromEvent(event)
    if (seq === "Esc") { root.closeAddPaper(); return true }
    if (seq === "Enter") { root.addPaperGo(); return true }
    if (Sc.hit(event, "listAddPaper")) { root.addAnother(); return true }
    return false                           // the field takes the rest (Ctrl+V pastes)
  }
  // Another paper, from the card once one is in (2026-12-09, the audit:
  // the card stayed on the one added, with no way on but Esc and Alt+N
  // again): the field emptied for the next. Not while one is going in.
  function addAnother() {
    if (["adding", "getting"].indexOf(root.addPhase) >= 0) { root.showHint("still adding the last one: the next once it is in"); return }
    root.used("project-paper", "zotero-add-another")
    addPaperLook.stop()
    root.addPhase = ""
    root.addLook = null
    root.addResult = null
    root.addSay = ""
    root.addSteps = []
    root.addText = ""
    root.addLooked = ""
    root.addTag = root.projectTag
    if (root.addCard) root.addCard.fieldRef.forceActiveFocus()
  }
  function zoteroAddLine(r) {
    if (!r) return
    if (zoteroAddProc.mode === "look") {
      if (r.step) return
      zoteroAddProc.ended = true
      if (r.state === "new" || r.state === "elsewhere" || r.state === "there") {
        root.addLook = r
        root.addPhase = root.addText.trim() === root.addLooked ? "found" : ""
      } else {
        root.addLook = null
        root.addPhase = "failed"
        root.addSay = r.say || "Longhand could not find it"
      }
      return
    }
    if (r.step) {
      root.addSteps = root.addSteps.concat([r.step])
      if (!root.addOpen) {
        if (r.step === "ask") root.showHint("Zotero is asking whether Longhand may add papers: answer it in Zotero (Always Allow)")
        else if (r.step === "add") root.showHint("adding it to Zotero…")
      }
      return
    }
    if (!r.state) return
    zoteroAddProc.ended = true
    root.zoteroAdded(r)
  }
  function zoteroAdded(r) {
    if (!r || !r.item) {
      root.addPhase = "failed"
      root.addSay = r && r.say ? r.say : "Longhand could not add it"
      if (!root.addOpen) root.showHint(root.addSay)
      return
    }
    root.addResult = r
    var name = r.label || r.title || "it"
    if (!root.addOpen)
      root.showHint(r.state === "there" ? name + ": the project has it already"
        : r.state === "filed" ? name + ": Zotero had it already, now in the project too"
        : name + " added to Zotero, in the project")
    root.projectFolds = Object.assign({}, root.projectFolds, { added: true })
    root.projectRowKey = "n:" + r.item
    root.refreshProjectPapers()
    // Its PDF got as To get's are (one already in Zotero needs nothing).
    if (r.state === "there" || root.addLook && root.addLook.pdf) { root.addPhase = "done"; return }
    root.addPhase = "getting"
    zoteroAddGet.item = r.item
    zoteroAddGet.restart()
  }
  // How getting the added paper's PDF ended (zoteroGot): the card says it.
  function addPaperGot(item, r) {
    if (!root.addResult || root.addResult.item !== item || root.addPhase !== "getting") return
    if (r.state === "here") {
      root.addPhase = "done"
      addPaperDone.restart()
      return
    }
    root.addPhase = "needs"
    root.addSay = r.state === "browser" || r.state === "no" || r.state === "waiting"
      ? "Only you can get this one: its page opened in your browser. Download the PDF there, and Longhand takes it from Downloads."
      : (r.say ? r.say.charAt(0).toUpperCase() + r.say.slice(1) : "Longhand could not get its PDF") + ". It waits in To get: Enter on its row tries again."
  }
  // The PDF opened under the card: the card goes, its ticks seen first.
  Timer { id: addPaperDone; interval: 900; onTriggered: if (root.addPhase === "done") root.closeAddPaper() }
  Timer {
    id: zoteroAddGet
    property string item: ""
    interval: 600
    onTriggered: {
      var p = root.projectPapers.filter(function (x) { return x.zotero && x.zotero.item === zoteroAddGet.item })[0]
      if (p && p.pdf) { root.addPhase = "done"; return }
      if (zoteroGetProc.running || zoteroAllProc.running) {
        root.addPhase = "needs"
        root.addSay = "Another PDF is being got first. This one waits in the project's list: Enter on its row gets it."
        return
      }
      root.zoteroGet(zoteroAddGet.item, "", false, false)
    }
  }
  Process {
    id: zoteroAddProc
    property bool ended: false
    property string mode: "add"
    property var next: null             // an add asked for while the look was still ending
    onStarted: ended = false
    stdout: SplitParser {
      onRead: function (line) {
        var r = null
        try { r = JSON.parse(line) } catch (e) { return }
        root.zoteroAddLine(r)
      }
    }
    onExited: {
      if (zoteroAddProc.next) {
        var cmd = zoteroAddProc.next
        zoteroAddProc.next = null
        Qt.callLater(function () { zoteroAddProc.mode = "add"; zoteroAddProc.command = cmd; zoteroAddProc.running = true })
        return
      }
      if (!zoteroAddProc.ended) { root.addPhase = "failed"; root.addSay = "Longhand could not " + (zoteroAddProc.mode === "look" ? "look it up" : "add it") + " (longhand-read stopped)"; if (!root.addOpen) root.showHint(root.addSay) }
    }
  }
  function zoteroAllLine(r) {
    if (!r) return
    if (r.step && r.item) { root.zoteroStep(r.item, r); return }
    if (r.done !== undefined) { root.zoteroAllEnded(r); return }
    if (!r.item || !r.state) return
    var b = Object.assign({}, root.zoteroBatch || {})
    b.ended = (b.ended || 0) + 1
    root.zoteroBatch = b
    if (r.state === "here" || r.state === "elsewhere") root.setZoteroGet(r.item, null)
    else if (r.state === "browser" || r.state === "no")
      root.setZoteroGet(r.item, { state: "browser", r: r, say: r.state === "no" ? "the PDF at its address is another paper's" : r.say })
    else if (r.state === "unsure") root.setZoteroGet(r.item, { state: "unsure", file: r.file, say: r.say })
    else root.setZoteroGet(r.item, r)
    // On the Shelf as they come, a few at a time: each PDF Zotero takes
    // moves its library on, and each list read again read all of it.
    if (r.state === "here" && !zoteroAllShelf.running) zoteroAllShelf.start()
  }
  Timer { id: zoteroAllShelf; interval: 4000; onTriggered: root.refreshProjectPapers() }
  function zoteroAllEnded(s) {
    // Rows still "getting" (the run cut short): said, Enter tries again.
    var g = Object.assign({}, root.zoteroGets), left = 0
    for (var k in g) if (g[k].state === "getting" && g[k].batch) { g[k] = { state: "failed", say: "not got: Enter tries again" }; left++ }
    root.zoteroGets = g
    root.zoteroBatch = null
    root.refreshProjectPapers()
    if (!s || s.done === false) { root.showHint(s && s.say ? s.say : "To get could not be got"); return }
    root.showHint(Say.gotAll(s))
  }
  function zoteroRowSaid(p) {
    var g = root.zoteroGetOf(p)
    if (!g) return ""
    return { getting: "getting…  ·  ", waiting: "waiting for Downloads  ·  ", browser: "needs your browser: Enter  ·  ",
             unsure: "is it this paper? Enter  ·  ", failed: "not got  ·  ", no: "not got  ·  ", refused: "Zotero said no  ·  " }[g.state] || ""
  }
  Process {
    id: zoteroAllProc
    property bool ended: false
    onStarted: ended = false
    stdout: SplitParser {
      onRead: function (line) {
        var r = null
        try { r = JSON.parse(line) } catch (e) { return }
        if (r && r.done !== undefined) zoteroAllProc.ended = true
        root.zoteroAllLine(r)
      }
    }
    onExited: zoteroAllEnd.restart()
  }
  Timer { id: zoteroAllEnd; interval: 500; onTriggered: if (!zoteroAllProc.ended && !zoteroAllProc.running) root.zoteroAllEnded(null) }
  function zoteroStep(item, st) {
    var g = root.zoteroGets[item]
    if (!g || g.state !== "getting") return
    root.setZoteroGet(item, Object.assign({}, g, { steps: (g.steps || []).concat([st]) }))
    if (st.step === "ask") {
      Qt.openUrlExternally("zotero://select/library/items/" + item)
      root.showHint("Zotero is asking whether Longhand may add files: answer it in Zotero (Always Allow)")
    }
  }
  Process {
    id: zoteroGetProc
    property bool ended: false
    onStarted: ended = false
    stdout: SplitParser {
      onRead: function (line) {
        var r = null
        try { r = JSON.parse(line) } catch (e) { return }
        if (r && r.step) { root.zoteroStep(root.zoteroGetting, r); return }
        zoteroGetProc.ended = true
        root.zoteroGot(root.zoteroGetting, r)
      }
    }
    // Its last line may come after it ends: a moment's grace.
    onExited: zoteroGetEnd.restart()
  }
  Timer { id: zoteroGetEnd; interval: 500; onTriggered: if (!zoteroGetProc.ended && !zoteroGetProc.running) root.zoteroGot(root.zoteroGetting, null) }

  // Enter in a project, by what the row is: the project's or the week's
  // page opens; a fold opens or closes; a section or an open box goes to
  // the note; a paper opens where it was left, a waiting question opens it
  // on that mark; a file opens.
  function openInProject() {
    var r = root.projectRow
    if (!r) return
    if (r.kind === "page") {
      if (r.page === "week") root.openProjectWeek(root.projectTag)
      else if (r.page === "add") root.zoteroAddPaper()
      else root.openProjectPage(root.projectTag)
      return
    }
    if (r.kind === "fold") {
      var f = Object.assign({}, root.projectFolds)
      f[r.fold] = !f[r.fold]
      root.projectFolds = f
      return
    }
    if (r.kind === "section" || r.kind === "box") { root.sectionFocus = r.index; root.openSection(r.section, r.box || null); root.teachTab(); return }
    if (r.kind === "doc") {
      if (r.doc) root.openDocument(r.doc)
      else root.openPdf(r.pdf)
      return
    }
    // A Zotero paper with no PDF here: its PDF got and put into Zotero
    // (Zotero downloads one it has on another computer).
    if (r.paper && r.away) { root.zoteroAct(r.paper); return }
    if (r.paper) {
      root.used("project-paper")
      root.openPdf(r.paper.pdf, r.kind === "question" ? { mark: r.id } : null)
      root.teachTab()
    }
  }

  // Alt+Enter, Ctrl+click or a middle click on a project's row: the same,
  // in a tab (a section: its day, at its heading; a paper or a question:
  // the paper). A fold opens as ever; the project's and the week's pages
  // are views of the sidebar's, opened here.
  function openInProjectTab() {
    var r = root.projectRow
    if (!r) return
    if (r.kind === "fold" || r.kind === "page") { root.openInProject(); return }
    if (r.kind === "section" || r.kind === "box") {
      root.sectionFocus = r.index
      var s = r.section
      if (!s || root.dayStems.indexOf(s.date) < 0 && s.date !== svc.noteDate) { root.showHint("nothing written that day yet · " + root.keyName("listOpen") + " opens it here"); return }
      root.openInTab(root.dayRel(s.date), s.heading || s.title || "")
      return
    }
    if (r.kind === "doc") {
      var vault = svc.configured ? svc.config.vault + "/" : ""
      var dp = r.doc ? String(r.doc.path) : ""
      if (r.doc && (vault === "" || dp.indexOf(vault) !== 0)) { root.openInProject(); return }
      root.openInTab(r.doc ? dp.slice(vault.length) : r.pdf)
      return
    }
    if (r.paper && r.away) { root.zoteroAct(r.paper); return }
    if (r.paper) root.openInTab(r.paper.pdf)
  }

  // Enter: the note itself, the cursor on the section's own heading. The
  // list stays in the sidebar, as the calendar does after opening a day, so
  // the next section is one key away.
  // `box`: an open box of it (the OPEN band), landed on by its words.
  function openSection(s, box) {
    if (!s) return
    // Only the project's part of that day is drawn (Focus.js), once the
    // day is in the sheet and the cursor is on it.
    root.pendingFocus = { tag: s.tag, date: s.date }
    // Boxes of the tag written outside its sections have no heading to
    // land on: the first open one (else the first), found by its words.
    var stray = s.boxes || []
    var to = box || (stray.length > 0 ? (stray.filter(function (b) { return (b.state || " ") === " " })[0] || stray[0]) : null)
    if (to) {
      root.goToTask({ text: to.text, line: to.line, date: s.date })
      if (s.date === svc.noteDate && svc.ready) root.landOnFocus()
      return
    }
    root.pendingSection = s
    var here = s.date === svc.noteDate && svc.ready
    root.openNote(s.date)
    if (here) { root.landOnSection(); root.landOnFocus() }
    root.showNote()
  }

  // ------------------------------------------------- one project's part of the day
  //
  // The sheet drawing only the lines one project's tag claims in the day
  // (Focus.js, 2026-11-11): opened from a project's list, or with its key
  // on any line of a tagged section. The rest of the day folds to a line
  // saying how much, and the note is the whole note underneath — saved,
  // sent and synced as ever. Esc, the band's "whole day", a fold's mark or
  // a cursor sent into a folded line (a search, a link) give the whole day
  // back; another note does too.
  property var pendingFocus: null     // { tag, date }: to focus on once that day is in the sheet

  function landOnFocus() {
    var f = root.pendingFocus
    if (!f || !svc.ready || f.date !== svc.noteDate) return
    root.pendingFocus = null
    root.focusOn(f.tag)
  }

  function focusOn(tag) {
    editor.focusTag = tag
    if (editor.focusTag === "") { root.showHint("nothing under #" + tag + " in this note"); return }
    root.used("focus", "on")
    // The cursor stays where it was when that is drawn; else the first line drawn.
    var i = root.lineIndexAt(editor.cursorPosition)
    if (!editor.isShown(i)) editor.setCursor(editor.rows[editor.nearestShown(i, 1)].bodyEnd, true)
    root.scheduleRepaint()
  }

  function unfocus() {
    if (editor.focusTag === "") return
    editor.focusTag = ""
    root.scheduleRepaint()
  }

  // The key: the section the cursor is in, or the whole day again.
  function toggleFocus() {
    if (editor.focusTag !== "") { root.unfocus(); return }
    var tag = Focus.tagAt(editor.text, root.lineIndexAt(editor.cursorPosition))
    if (tag === "") { root.showHint("not in a project's section — a “# Heading #tag” starts one"); return }
    root.focusOn(tag)
  }

  readonly property string focusName: editor.focusTag === "" ? "" : Say.courseLabel(editor.focusTag, root.allProjects)

  // By its words, not its line number: the note may have been written in
  // since the list was gathered (the same reason tasks are found by words).
  // The same heading twice in a day: the one nearest the line it was on.
  function landOnSection() {
    if (!root.pendingSection || !svc.ready) return
    var want = root.pendingSection.heading, line = root.pendingSection.line || 0
    root.pendingSection = null
    var re = new RegExp("^#{1,6} +" + want.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + " *$", "gm")
    var text = editor.text, m, best = null, bestFar = Infinity
    while ((m = re.exec(text)) !== null) {
      var far = Math.abs(text.slice(0, m.index).split("\n").length - 1 - line)
      if (far < bestFar) { best = m; bestFar = far }
    }
    if (best) editor.setCursor(best.index + best[0].length, true)
  }

  // When a section was written, for its row in a project's list: the
  // day, the year too when it is not this one's.
  function sectionWhen(s) {
    var p = svc.configured ? Days.parse(s.date, svc.dailyFormat()) : null
    return p ? root.dayWhen(p.date) : s.date
  }

  // The line that stands for a deadline, as a task the edit path can find —
  // by its tag, which survives any change of words. null when no note
  // holds it.
  function lineTaskOf(d) {
    for (var i = 0; i < root.tasks.length; i++) if (root.tasks[i].anchor === d.id) return root.tasks[i]
    var l = Bound.parseLink(d.link)
    if (!l || !svc.configured) return null
    return { anchor: d.id, date: l.stem, file: svc.pathFor(l.stem), text: "", line: -1, details: 0, path: [] }
  }

  // A deadline row's second line (Say.deadlineWhere).
  function deadlineWhere(d) {
    return Say.deadlineWhere(d, root.taskOfAnchor(d.id), root.allProjects, root.origins[String(d.id)], root.dueDates[String(d.id)],
                             new Date(root.dashNow))
  }

  function taskOfAnchor(id) { return Next.taskOfAnchor(root.tasks, id) }
  function taskOfKey(key) { return Next.taskOfKey(root.tasks, key) }

  // Planning (docs/agent.md): when the page or the dashboard opens (the
  // runner plans at most once a day unless what it plans around changed),
  // and now, when asked. The arithmetic and the checks are the runner's;
  // the proposals arrive as rows.
  property bool planAgain: false     // "plan now" asked while a plan was running
  property string planError: ""      // why the last plan could not be made, in words
  function runPlan(force) {
    if (!svc.configured || !svc.agentModel) return
    // Asked for while the day's own plan is still running: runs right after
    // it, rather than being lost.
    if (planProc.running) { if (force) root.planAgain = true; return }
    root.planning = true
    planProc.command = [svc.runner, "plan"].concat(force ? ["--force"] : [])
    planProc.running = true
    if (force) root.used("plan", "asked")
  }
  Process {
    id: planProc
    onRunningChanged: if (running) root.planPhase = ""
    stdout: StdioCollector {
      onStreamFinished: {
        var r = null
        try { r = JSON.parse(text) } catch (e) {}
        root.planError = r && r.error ? root.sayPlanError(r.error) : (r && r.ran === false ? root.planError : "")
        if (root.planError !== "" && r && r.error) root.showHint("the agent could not plan: " + root.planError)
      }
    }
    stderr: SplitParser {
      onRead: function (line) {
        var ph = Queue.phase(line)
        if (ph !== "") { root.planPhase = ph; return }
        if (line.trim() !== "") console.warn("longhand.page plan: " + line)
      }
    }
    onExited: function (code, status) {
      root.planning = false
      root.planPhase = ""
      root.refreshProposals()
      if (root.planAgain) { root.planAgain = false; root.runPlan(true) }
    }
  }

  // Why a run failed — a block's ask, its chat, a plan — in words that say
  // what to do, and where, when it is the person's to fix (2026-11-29: a
  // first ask showed "Invalid API key · Please run /login" for six
  // seconds, and Codex's named a terminal command Settings does for you).
  // The model's own words stay in the run's log and the turn's record.
  function sayPlanError(err) {
    var e = String(err).replace(/^\s*(longhand-agent:\s*)?(error:\s*)?/, "")
    var fix = " · Settings (" + root.keyName("settings") + ") → the model"
    if (/^(Codex|Claude Code|Antigravity|opencode) not found/.test(e))
      return e.replace(/ not found[\s\S]*$/, "") + " is not installed here — install it, or choose another model" + fix
    if (/api_key_expired|has expired/.test(e)) return "its model key has expired — renew it or sign in again" + fix
    if (/invalid.{0,12}api.?key|incorrect api key|\/login\b|not (signed|logged) in|sign in|log ?in again|401|authenticat|unauthori|credentials/i.test(e))
      return "its model sign-in was refused — sign in again" + fix
    if (/insufficient.?quota|quota|credit|billing|payment required|402/i.test(e))
      return "the model's account is out of credit or quota — top it up, or choose another model" + fix
    if (/rate.?limit|usage limit|429|overloaded|too many requests/i.test(e)) return "the model hit its limit — try again in a moment"
    if (/model.{0,60}(not found|does not exist|not available|not supported|unknown)|unknown model|no such model|not_found_error|invalid model/i.test(e))
      return "the model named for it was not found — choose another" + fix
    if (/timed out|timeout|ETIMEDOUT/i.test(e)) return "the model timed out before answering — try again"
    if (/ENOTFOUND|EAI_AGAIN|network|connect|ECONNREFUSED|ECONNRESET|offline|getaddrinfo/i.test(e))
      return "the model could not be reached — is the machine online?"
    if (/dropped|offered tools|called a tool|auto-memory|AGENTS\.md|attached/i.test(e)) return "answer held back by privacy check: " + e.slice(0, 140)
    if (/^Claude Code refused the run: /.test(e)) return "Claude Code refused it: " + e.replace(/^Claude Code refused the run: (Error: )?/, "").slice(0, 140)
    return "the model said: " + e.slice(0, 140)
  }

  // Asked for while one is under way: once more right after it, so what
  // changed meanwhile (a document just downloaded) is not missed.
  property bool proposalsAgain: false
  // Why the Downloads inbox could not be read, the last time ("" when it could).
  property string inboxUnread: ""
  // When the list on screen was read (local time, as the runner writes
  // `at`): a day's card made after it is not known to be settled yet.
  property string proposalsAsked: ""
  property string proposalsReadAt: ""
  function refreshProposals() {
    if (!svc.configured) return
    if (proposalsProc.running) { root.proposalsAgain = true; return }
    root.proposalsAsked = Qt.formatDateTime(new Date(), "yyyy-MM-ddTHH:mm:ss")
    proposalsProc.command = [svc.runner, "proposals"]
    proposalsProc.running = true
  }
  Process {
    id: proposalsProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var p = JSON.parse(text)
          root.proposals = (p.open || []).filter(function (x) { return !x.auto }).concat(
            (p.told || []).map(function (x) { return Object.assign({ told: true }, x) }))
            .filter(function (x) { return !root.settledHere[x.id] })
          root.proposalsReadAt = root.proposalsAsked
          root.applyAuto(p.open || [])
          // The inbox could not be read (a Mac refusing Downloads): the
          // other proposals still come, and why no document does is said,
          // once each time it starts or changes.
          if ((p.inboxUnread || "") !== root.inboxUnread) {
            root.inboxUnread = p.inboxUnread || ""
            if (root.inboxUnread !== "") root.showHint(root.inboxUnread)
          }
          // What waited above the cap went quiet: said once, when it goes.
          if (p.trimmed > 0)
            root.showHint(p.trimmed + (p.trimmed === 1 ? " older proposal" : " older proposals")
                          + " set aside · the newest 3 a course wait for you")
          // Kept, not replaced: a conversation whose proposal was just
          // settled stays in the margin until it is closed.
          root.threads = p.threads || {}
          if (root.acceptAfterRefresh >= 0) {
            var agreed = root.proposals.filter(function (x) { return x.id === root.acceptAfterRefresh })[0]
            // A list read before the conversation's answer was written does
            // not have it yet: wait for the one asked for after it.
            if (agreed || !root.proposalsAgain) root.acceptAfterRefresh = -1
            if (agreed) {
              root.acceptPlanned({ kind: Say.askKind(agreed), item: agreed, task: root.taskOfKey(agreed.key) })
              root.showHint("accepted, as you agreed")
            }
          }
          if (root.proposalsAgain) { root.proposalsAgain = false; Qt.callLater(root.refreshProposals) }
          var d = {}
          for (var i = 0; i < (p.accepted || []).length; i++) d[p.accepted[i].key] = p.accepted[i].date
          root.agentDates = d
        } catch (e) {}
      }
    }
  }

  // The person's answer: the row goes at once, the runner records it in
  // order.
  // What the page settled this session: a list read already on its way
  // when the answer was given would bring the item back as open (found
  // 2026-11-15, a card declined beside another accepted). A settled item
  // never opens again, so it stays left out.
  property var settledHere: ({})
  function resolveProposal(item, how, answer) {
    root.settledHere[item.id] = true
    root.proposals = root.proposals.filter(function (x) { return x.id !== item.id })
    var args = [svc.runner, "proposal", how, "--id", String(item.id)]
    if (answer) args = args.concat(["--answer", answer])
    root.proposalQueue = root.proposalQueue.concat([args])
    root.nextProposal()
    root.used("proposal", how)
  }

  function nextProposal() {
    if (proposalProc.running || root.proposalQueue.length === 0) return
    proposalProc.command = root.proposalQueue[0]
    root.proposalQueue = root.proposalQueue.slice(1)
    proposalProc.running = true
  }
  Process {
    id: proposalProc
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("longhand.page proposal: " + text.trim()) }
    // A filed document shows in its course in the sidebar at once.
    // What was just done on its own (a box ticked because the student asked
    // it in a chat) shows as told, to let stand or undo: the list read again.
    onExited: function (code, status) {
      var applied = (proposalProc.command || []).indexOf("applied") >= 0
      root.nextProposal()
      if (root.proposalQueue.length === 0) { root.refreshProjects(); if (applied) root.refreshProposals() }
    }
  }

  // Enter on one of the planner's proposals, questions, or things it did:
  // the margin opens beside the dashboard, on the box's conversation, with
  // it pinned at the top — the way a block's conversation opens beside the
  // note.
  function openTalk(item) {
    if (!item || item.kind === "file") return
    root.talkId = item.id
    root.talkTask = ""
    root.talkThread = item.thread || ("#" + item.id)
    root.startTalk("open")
  }

  // C or Ctrl+Enter on a task's row, or the row's "chat" (2026-10-27): the
  // agent, summoned to think the task through, on the task's one chat.
  function openTaskTalk(t, toChat) {
    if (!t || !t.key) return
    root.cardToChat = !!toChat
    root.cardField = 0
    if (t.private) { root.showHint("private: the agent sees nothing of this box"); return }
    // Its conversation is its own from now on, whatever its words become
    // (docs/tasks.md, a task's lasting id): written on its line, once.
    var key = t.key
    root.cardPendingTid = ""
    // A task read before the list caught up with an id given a moment ago
    // (C, Esc, then Ctrl+Enter from today's chat, 2026-12-07) keeps that
    // id: the line has it now, or it is on its way to an older day's file.
    // A second one was never written (the line has one), so the card was
    // opened for an id no task has: no title, and nothing sent in it.
    var given = t.tid ? "" : t.date === svc.noteDate ? ((root.rowOfTask(t) || {}).tid || "")
      : (root.tidsGiven[t.date + "\n" + t.key] || "")
    if (given !== "") {
      if (t.date === svc.noteDate) key = "^t" + given
      else root.cardPendingTid = given
    } else if (!t.tid) {
      var id = Task.newTaskId()
      root.editTask(t, "tid", id)
      if (t.date === svc.noteDate) key = "^t" + id
      else { root.cardPendingTid = id; root.tidsGiven[t.date + "\n" + t.key] = id }
    }
    root.talkId = -1
    root.talkTask = key
    root.talkThread = "task:" + key
    // What the agent asks about it is where the keys start: Space accepts,
    // Del declines, Tab answers in words — the board's keys.
    if (!toChat && root.cardAsks.length > 0) root.cardField = -root.cardAsks.length
    root.startTalk("task")
  }

  // From inside a task's space: jump to its line in its note, or tick it.
  function goToSpaceTask(t) {
    if (!t) return
    root.closeTalk(false)
    root.goToTask(t)
  }
  function tickSpaceTask(t) {
    if (!t) return
    if (t.anchor > 0) {
      var d = dl.byId[t.anchor]
      if (d) {
        if (root.tickPending[d.id]) { root.cancelPendingTick(d.id); root.dropUndo(function (u) { return u.deadline === d.id }); return }
        if (d.status === "open" && !root.doneNow["d" + d.id]) {
          root.tickSound()
          root.tickDeadline(d)
        } else {
          root.unmarkTicked(["d" + d.id])
          dl.reopen(d.id)
          root.tickBoundLine(d.id, false)
        }
        return
      }
    }
    root.tickTask(t)
  }

  function startTalk(how) {
    root.talkSerial++
    if (root.cardCarry) root.returnCardCarry()      // meant for the card before this one
    root.cardDoc = null
    root.cardDocWant = null
    if (root.here !== "right") root.noteFrom("right")
    root.talkSettled = ""
    root.talkCardFocus = -1
    root.talkData = null
    root.used("talk", how)
    root.fetchTalk()
    if (root.refFiles.length === 0) root.loadRefFiles()   // what `@` offers here too: notes and papers
    root.marginFocus = (root.cardOpen && !root.cardToChat) ? -1 : 1
    Qt.callLater(function () {
      if (root.cardOpen && !root.cardToChat) taskCard.keysRef.forceActiveFocus()
      else margin.chatFieldRef.forceActiveFocus()
    })
  }

  function talkFocused(toChat) {
    var row = root.taskRows[root.taskFocus]
    if (!row) return
    // What has no chat says why, and what to do instead (2026-11-27: C did
    // nothing on these, under a key that offered it).
    var why = root.noChatWhy(row)
    if (why !== "") { root.showHint(why); return }
    if (row.kind === "proposal" || row.kind === "question" || row.kind === "told") root.openTalk(row.item)
    else if (row.kind === "task") root.openTaskTalk(row.task, toChat)
    else if (row.kind === "deadline") root.openTaskTalk(root.taskOfAnchor(row.deadline.id), toChat)
  }
  // Why a row has no chat to open, in words; "" when it has one.
  function noChatWhy(row) {
    if (!row) return " "
    if ((row.kind === "proposal" || row.kind === "told") && row.item.kind === "file")
      return "a document: " + root.keyName("dashOpen") + " opens it, " + root.keyName("dashDone") + " files it"
    var t = row.kind === "task" ? row.task : row.kind === "deadline" ? root.taskOfAnchor(row.deadline.id) : null
    if (row.kind === "deadline" && !t)
      return Bound.parseLink(row.deadline.link) ? "its line is in a note not read yet — " + root.keyName("dashOpen") + " goes to it"
        : "not in a note yet — " + root.keyName("dashOpen") + " writes it into today's note, then it can be talked about"
    if (t && t.private) return "private: the agent sees nothing of this box"
    if (row.kind !== "task" && row.kind !== "deadline" && row.kind !== "proposal" && row.kind !== "question" && row.kind !== "told") return " "
    return ""
  }

  function fetchTalk() {
    if (root.talkThread === "") return
    if (threadProc.running) { root.talkFetchAgain = true; return }
    threadProc.serial = root.talkSerial
    threadProc.command = [svc.runner, "thread"].concat(root.talkId >= 0 ? ["--id", String(root.talkId)] : ["--key", root.talkTask])
    threadProc.running = true
  }
  Process {
    id: threadProc
    property int serial: 0
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          if (root.talkThread !== "" && threadProc.serial === root.talkSerial) {
            root.talkData = d
            root.talkThread = d.thread
            if (root.talkId < 0 && d.thread) root.talkTask = d.thread
            root.markChatSeen(d)
            // A card just accepted leaves the keys on the next, or the box.
            if (root.talkCardFocus >= root.talkCards.length) {
              if (root.talkCards.length > 0) root.talkCardFocus = root.talkCards.length - 1
              else { root.talkCardFocus = -1; margin.chatFieldRef.forceActiveFocus() }
            }
            var hadPending = !root.talking && !!root.pendingTalk && root.pendingTalk.thread === d.thread
            if (!root.talking) root.pendingTalk = null
            if (hadPending && d.turns && d.turns.length > 0) {
              var lastAgent = d.turns[d.turns.length - 1]
              if (lastAgent && lastAgent.role === "agent" && lastAgent.open && lastAgent.open.length > 0) root.openFromTurn(lastAgent)
            }
            if (root.cardCarry) Qt.callLater(root.sendCardCarry)
          }
        } catch (e) {}
        if (root.talkFetchAgain) { root.talkFetchAgain = false; Qt.callLater(root.fetchTalk) }
      }
    }
  }

  // Back to the rows (Esc), or the dashboard closed with it.
  function closeTalk(focusRows) {
    if (root.talkThread === "") return
    // A card's field left open goes with the card, and the document read in it.
    if (root.cardOpen && root.dashWhenFor) { root.dashWhenFor = null; root.dashWhenText = "" }
    root.cardDoc = null
    root.cardDocWant = null
    if (root.cardCarry) root.returnCardCarry()
    root.talkSerial++
    root.talkId = -1
    root.talkTask = ""
    root.cardPendingTid = ""
    root.talkThread = ""
    root.talkData = null
    root.talkSettled = ""
    root.talkCardFocus = -1
    root.marginFocus = -1
    if (focusRows !== false) dash.dashKeysRef.forceActiveFocus()
  }

  // Esc in a task's conversation: to the day's, when it is open beside
  // the dashboard (the pane's home), else back where the keys came from.
  function leaveTalk() {
    var was = root.here
    if (root.cardOpen) { root.closeTalk(true); return }
    root.closeTalk(false)
    if (was === "right" && root.rightView === "day") root.dayKeysItem().forceActiveFocus()
    else root.giveBack("right", was, "right")
  }

  function sendTalk() {
    var raw = String(margin.chatFieldRef.text || "")
    if (root.talking && raw.trim() !== "") {
      root.showHint("the agent is still answering · " + root.keyName("marginBack") + " stops it")
      return
    }
    var msg = root.composed("margin", raw)
    if (msg === "" || root.talking || !root.talkCanSend) return
    var savedReplies = root.marginReplies.slice()
    var savedRefs = root.talkToPlanner ? [] : root.marginRefs.slice()
    var mentions = root.talkToPlanner ? [] : margin.chatFieldRef.liveMentions.slice()
    root.clearReplies("margin")
    root.pendingTalk = { thread: root.talkThread, text: msg, raw: raw, replies: savedReplies, savedRefs: savedRefs, mentions: mentions,
                         refs: savedRefs.map(function (r) { return { date: r.date || "", hash: r.hash || "", line: r.line || 0, file: r.file || "", kind: r.kind, head: r.head } }) }
    margin.chatFieldRef.text = ""
    var c = root.talkData ? root.talkData.chat : null
    var refs = root.talkToPlanner ? [] : root.takeMarginRefs()
    var cardTid = (root.cardTask && root.cardTask.tid) ? root.cardTask.tid
      : root.cardPendingTid !== "" ? root.cardPendingTid
      : (/^\^t/.test(String(root.talkTask)) ? String(root.talkTask).slice(2) : "")
    talkProc.command = root.talkToPlanner ? [svc.runner, "talk", "--id", String(root.talkId), "--message=" + msg]
      : [svc.runner, "chat", "--hash", c.hash, "--message=" + msg, "--date", c.date]
        .concat(refs.length > 0 ? ["--refs", JSON.stringify(refs)] : [])
        .concat(root.cardOpen ? (cardTid !== "" ? ["--card", cardTid] : ["--card"]) : [])   // in its card the agent may make documents (agent/shelf.py)
    talkProc.running = true
    root.holdThinking("talk")
    root.used("talk", root.talkToPlanner ? "send" : "chat")
  }

  // What the planner answered: a revision takes the proposal's place (the
  // conversation follows it); an agreement settles it — a decline is
  // recorded by the runner, an accept written by the page like any accept.
  function talkAnswered(out) {
    if (out.current !== undefined && out.current !== root.talkId && root.talkId === out.id) root.talkId = out.current
    var item = root.proposals.filter(function (x) { return x.id === out.current })[0]
    if (out.kind === "question" && out.resolved) {
      root.proposals = root.proposals.filter(function (x) { return x.id !== out.current })
      root.talkSettled = out.settle === "accept" ? "answered" : "declined"
      root.showHint(out.settle === "accept" ? "answered, as you agreed" : "set aside, as you agreed")
    } else if (item && item.told) {
      // What it did on its own: let stand by the runner, undone by the page.
      if (out.settle === "decline") { root.undoProposal(item); root.talkSettled = "undone"; root.showHint("undone, as you agreed") }
      else if (out.settle === "accept") {
        root.proposals = root.proposals.filter(function (x) { return x.id !== out.current })
        root.talkSettled = "kept"
      }
    } else if (out.settle === "decline") {
      root.proposals = root.proposals.filter(function (x) { return x.id !== out.current })
      root.talkSettled = "declined"
      root.showHint("declined, as you agreed")
    } else if (out.settle === "accept") {
      root.acceptAfterRefresh = out.current
      root.talkSettled = "accepted"
    }
    root.refreshProposals()
  }

  // Space / Ctrl+Enter in the margin, on the proposal pinned there; Del
  // declines it. The same verbs as on its row.
  function acceptTalked() {
    var p = root.talkItem
    if (!p) return
    root.acceptPlanned({ kind: Say.askKind(p), item: p, task: root.taskOfKey(p.key) })
    root.talkSettled = p.kind === "question" ? "answered" : p.told ? "kept" : "accepted"
  }

  // The keys on the pinned proposal, in one function so they can be
  // driven without a keyboard (tests/page/run.py).
  // A task's card (TaskCard.qml; docs/explorations/task-card). Its keys
  // are the dashboard's own, on the card's task whatever row the list's
  // cursor is on: the day, the priority, done, its words, its line. New
  // here: its due date (D), the fields walked with ↑↓ and Enter, and C or
  // Tab into its chat.
  readonly property var cardFields: ["due", "when", "prio", "project", "est"]
  // One field at a time: another asked for while one is open takes its
  // place (the same task set again would not say it changed).
  function cardField1(kind, start, t) {
    if (root.dashWhenFor) { root.dashWhenFor = null; root.dashWhenText = "" }
    root.dashFieldKind = kind
    root.dashFieldStart = start
    root.dashWhenText = start
    root.dashWhenFor = t
  }
  function cardAct(id) {
    var t = root.cardTask
    if (!t) return
    if (id === "due") root.startCardDue(t)
    else if (id === "when") root.startDashWhen(t)
    else if (id === "prio") root.cyclePriorityFocused(t)
    else if (id === "project") root.showHint(t.project ? "its project is the #tag on its line, or the heading over it · " + root.keyName("dashLine") + " goes there"
      : "no project: a #tag on its line gives it one · " + root.keyName("dashLine") + " goes there")
    else if (id === "est") root.showHint("how long it takes is written on its line, as [est:: 2h] · " + root.keyName("dashLine") + " goes there")
  }
  function cardChat() {
    if (!root.cardOpen) return
    root.marginFocus = 1
    margin.chatFieldRef.forceActiveFocus()
  }
  function cardKeys() {
    if (!root.cardOpen) return
    if (root.cardAsks.length > 0) root.cardField = -root.cardAsks.length   // back on what the agent asks first
    root.talkCardFocus = -1; root.marginFocus = -1; taskCard.keysRef.forceActiveFocus()
  }
  // ↑ from the start of the card's chat: the agent's last card in it, else
  // what the agent asks, else the fields.
  function cardKeysOnFields() { root.marginFocus = -1; taskCard.keysRef.forceActiveFocus() }
  function cardUpFromChat() {
    if (!root.cardOpen) return
    if (root.talkCards.length > 0) { root.focusTalkCard(root.talkCards.length - 1); return }
    if (root.cardAsks.length > 0) { root.cardOnAsk(root.cardAsks.length - 1); return }
    root.cardField = 0
    root.talkCardFocus = -1; root.marginFocus = -1; taskCard.keysRef.forceActiveFocus()
  }
  // The card's keys onto an ask of it (a click on its box).
  function cardOnAsk(i) {
    if (!root.cardOpen || i < 0 || i >= root.cardAsks.length) return
    root.cardField = i - root.cardAsks.length
    root.talkCardFocus = -1; root.marginFocus = -1; taskCard.keysRef.forceActiveFocus()
  }
  // A date on a line bound as a deadline is the store's too, and moving it
  // has rules of its own (docs/tasks.md): not from here yet.
  function startCardDue(t) {
    if (!t) return
    if (t.anchor > 0) { root.showHint("a deadline: its date is changed on its line for now · " + root.keyName("dashLine") + " goes there"); return }
    root.cardField1("due", t.due ? Qt.formatDate(new Date(Say.taskMs({ due: t.due })), "d MMM") : "", t)
  }
  function commitCardDue() {
    var t = root.dashWhenFor
    var phrase = root.dashWhenText.trim()
    if (!t || phrase === "" || phrase === root.dashFieldStart) {
      if (t && phrase === "" && t.due) root.showHint("its due date stays · " + root.keyName("cardNoDue") + " takes it off")
      root.dashWhenFor = null
      root.dashWhenText = ""
      return
    }
    var read = Dates.read(phrase, new Date())
    if (!read) { root.dashWhenError = "no date in “" + phrase + "”"; return }
    root.dashWhenFor = null
    root.dashWhenText = ""
    var parts = read.iso.split(" ")
    root.rememberUndo({ field: "due", task: t, arg: t.due || "", say: "the due date of “" + Say.taskTitle(t) + "”" })
    root.editTask(t, "due", parts[1] === "23:59" ? parts[0] : read.iso)
    root.showHint("due " + Qt.formatDate(new Date(read.ms), "ddd d MMM") + " · " + root.keyName("dashUndo") + " takes it back")
    root.used("due")
  }
  function noDueCard(t) {
    if (!t) return
    if (t.anchor > 0) { root.showHint("a deadline: its date is changed on its line for now · " + root.keyName("dashLine") + " goes there"); return }
    if (!t.due) { root.showHint("no due date: " + root.keyName("cardDue") + " gives it one"); return }
    root.rememberUndo({ field: "due", task: t, arg: t.due, say: "taking the due date off “" + Say.taskTitle(t) + "”" })
    root.editTask(t, "due", "")
    root.showHint("its due date is off · " + root.keyName("dashUndo") + " puts it back")
    root.used("due", "removed")
  }
  function cardKey(e) {
    if (!root.cardOpen) return false
    if (root.dashWhenFor) {
      // The keys came off its field (a click beside it): Esc and Enter
      // still end it, anything else goes back into it.
      if (Sc.hit(e, "marginBack")) { root.dashWhenFor = null; root.dashWhenText = ""; return true }
      if (Sc.hit(e, "cardAct")) { root.commitDashWhen(); return true }
      taskCard.fieldRef.forceActiveFocus()
      return false
    }
    if (root.cardDoc) return root.cardDocKey(e)
    if (Sc.hit(e, "marginBack") && root.stopAgent("talk")) return true
    if (Sc.hit(e, "marginBack")) { root.leaveTalk(); return true }
    if (Sc.hit(e, "keysHere")) { root.toggleKeys(); return true }
    var t = root.cardTask
    if (!t) return false
    var n = root.cardFields.length + taskCard.items.length
    var k = root.cardAsks.length
    if (root.cardField >= n || root.cardField < -k) root.cardField = k > 0 ? -k : 0
    if (Sc.hit(e, "dashLine")) { root.goToSpaceTask(t); return true }
    if (Sc.hit(e, "cardChat") || Sc.hit(e, "dashTalk")) { root.cardChat(); return true }
    // Two columns, as drawn (2026-12-16, Pedro: arrows through every part
    // of the card): on the left what the agent asks, its cards in the chat,
    // the chat box; on the right the fields and the shelf. Up and Down move
    // in a column, Left and Right between them.
    if (root.cardField < 0) {
      if (Sc.hit(e, "cardPrev")) { if (root.cardField > -k) root.cardField--; return true }
      if (Sc.hit(e, "cardNext")) {
        if (root.cardField < -1) root.cardField++
        else if (root.talkCards.length > 0) root.focusTalkCard(0)
        else root.cardChat()
        return true
      }
      if (Sc.hit(e, "cardRight")) { root.cardField = 0; return true }
    } else {
      if (Sc.hit(e, "cardNext")) { root.cardField = (root.cardField + 1) % n; return true }
      if (Sc.hit(e, "cardPrev")) { root.cardField = (root.cardField + n - 1) % n; return true }
      if (Sc.hit(e, "cardLeft")) {
        if (k > 0) root.cardField = -k
        else if (root.talkCards.length > 0) root.focusTalkCard(root.talkCards.length - 1)
        else root.cardChat()
        return true
      }
    }
    if (root.cardField < 0) {
      var ask = root.cardAsks[k + root.cardField]
      var how = Sc.hit(e, "dashDone") ? "accept" : Sc.hit(e, "cardUnlink") ? "decline" : ""
      if (how !== "") {
        root.answerAsk(ask, how, t)
        root.cardField = k > 1 ? -(k - 1) : 0
        return true
      }
      if (Sc.hit(e, "cardAct")) { root.cardChat(); return true }   // Enter: answer it in words
    }
    if (Sc.hit(e, "cardAct")) {
      if (root.cardField < root.cardFields.length) root.cardAct(root.cardFields[root.cardField])
      else root.cardOpenItem(taskCard.items[root.cardField - root.cardFields.length])
      return true
    }
    if (Sc.hit(e, "cardLink")) { root.startCardLink(t); return true }
    if (Sc.hit(e, "cardUnlink") && root.cardField >= root.cardFields.length) {
      var it = taskCard.items[root.cardField - root.cardFields.length]
      if (it && it.agent) { root.unlinkCardItem(it); return true }
      if (it && it.kind === "link") { root.showHint("your own link, in the note: " + root.keyName("dashLine") + " goes to its line"); return true }
    }
    if (Sc.hit(e, "dashDone")) { root.tickSpaceTask(t); return true }
    if (Sc.hit(e, "dashWhen")) { root.cardField = 1; root.startDashWhen(t); return true }
    if (Sc.hit(e, "dashNoDate")) { root.noDateFocused(t); return true }
    if (Sc.hit(e, "cardDue")) { root.cardField = 0; root.startCardDue(t); return true }
    if (Sc.hit(e, "cardNoDue")) { root.noDueCard(t); return true }
    if (Sc.hit(e, "dashPriority")) { root.cardField = 2; root.cyclePriorityFocused(t); return true }
    if (Sc.hit(e, "dashRename")) { root.startDashRename(t); return true }
    if (Sc.hit(e, "cardLine")) { root.startCardLine(t); return true }
    if (Sc.hit(e, "dashUndo")) { root.untickLast(); return true }
    return false
  }

  // Today's chat hands a task over to its card (2026-12-01,
  // docs/explorations/task-card): a task is talked about in its card, so
  // with one task attached to the message, Ctrl+Enter opens that card with
  // the keys in its chat and what was written sent there. Nothing opens by
  // itself. What today's chat said about the task before is in the card
  // too, merged in by time (`elsewhere`).
  function taskOfRef(r) {
    if (!r || r.kind !== "task") return null
    var ts = root.tasks, i
    if (r.line !== undefined && !r.hash) {
      for (i = 0; i < ts.length; i++) if (ts[i].date === r.date && ts[i].line === r.line) return ts[i]
      return null
    }
    var b = root.blockBounds(r.hash)
    var box = b ? Task.parse(String(b.text).split("\n")[0]) : null
    if (!box) return null
    var day = r.date || svc.noteDate
    if (box.tid) for (i = 0; i < ts.length; i++) if (ts[i].date === day && ts[i].tid === box.tid) return ts[i]
    var words = Task.wordsOf(box.text)
    for (i = 0; i < ts.length; i++) if (ts[i].date === day && Task.wordsOf(ts[i].text) === words) return ts[i]
    return null
  }
  readonly property var dayCardTask: {
    var cs = (root.noteRoom || root.paper.room ? root.dayRefs : root.dayChips).filter(function (r) { return r.kind === "task" })
    return cs.length === 1 ? root.taskOfRef(cs[0]) : null
  }
  property var cardCarry: null        // { words, refs, serial }: from the box, sent in the card opened for them, once it is read
  property string cardPendingTid: ""  // a tid just queued for an older-day task, before editFile writes it
  property var tidsGiven: ({})         // day + key of an older day's id-less task → the tid queued for it (openTaskTalk)
  property int talkSerial: 0          // one more with every talk opened or closed
  function dayToCard() {
    var t = root.dayCardTask
    if (!t) {
      var n = (root.noteRoom || root.paper.room ? root.dayRefs : root.dayChips).filter(function (r) { return r.kind === "task" }).length
      root.showHint(n > 1 ? "more than one task attached: a card is one task's" : "no task attached: @ attaches one, then " + root.keyName("dayToCard") + " opens its card")
      return
    }
    if (t.private) { root.showHint("private: the agent sees nothing of this box"); return }
    var f = dayPane.dayFieldRef
    var words = String(f.text || "").trim()
    var carryRefs = words !== "" ? root.dayRefs.filter(function (r) { return r.kind !== "task" }) : []
    f.text = ""
    root.dayRefs = words !== "" ? [] : root.dayRefs.filter(function (r) { return r.kind !== "task" })
    root.dayAutoHeld = null
    if (!root.dashOpen) root.toggleDash()
    root.openTaskTalk(t, true)
    root.cardCarry = words !== "" && root.cardOpen ? { words: words, refs: carryRefs, serial: root.talkSerial } : null
    if (words !== "" && !root.cardCarry) {
      dayPane.dayFieldRef.text = words      // no card came of it: the words stay
      if (carryRefs.length > 0) root.giveBackSent("day", { raw: "", savedRefs: carryRefs })
    }
    root.used("card", "from-day")
  }
  // Only into the card they were meant for, once it has read its
  // conversation; a card left before that gives them back to today's box.
  function sendCardCarry() {
    var c = root.cardCarry
    if (!c || !root.cardOpen || !root.talkData || c.serial !== root.talkSerial) return
    if (root.cardPendingTid !== "" && editFile.busy) return   // wait for editFile to write the new tid to disk first
    root.cardCarry = null
    if (c.refs && c.refs.length > 0) root.giveBackSent("margin", { raw: "", savedRefs: c.refs })
    margin.chatFieldRef.text = c.words
    if (root.talkCanSend && !root.talking) root.sendTalk()
  }
  function returnCardCarry() {
    var c = root.cardCarry
    root.cardCarry = null
    if (c && c.words !== "" && String(dayPane.dayFieldRef.text || "").trim() === "") dayPane.dayFieldRef.text = c.words
    if (c && c.refs && c.refs.length > 0) root.giveBackSent("day", { raw: "", savedRefs: c.refs })
  }

  // A line under the task, written from its card into its note (the
  // person's words live only in markdown, docs/tasks.md): after what the
  // box already has under it, one level in.
  function lastDetailLine(lines, at) {
    var m0 = lines[at].match(Task.QUOTED_RE)
    var quoted = (m0[2].match(/>/g) || []).length
    var indent = m0[1].length + m0[3].length - m0[3].replace(/^\s+/, "").length
    var last = at
    for (var i = at + 1; i < lines.length; i++) {
      var m = lines[i].match(Task.QUOTED_RE)
      var depth = (m[2].match(/>/g) || []).length, rest = m[3]
      if (rest.trim() === "") { if (depth === quoted || depth === 0) continue; break }
      if (depth !== quoted) break
      if (m[1].length + rest.length - rest.replace(/^\s+/, "").length <= indent || Task.HEADING_RE.test(rest.replace(/^\s+/, ""))) break
      last = i
    }
    return last
  }
  // The new line's lead: the one the box's first line of detail has (tabs,
  // four spaces: the note's own way), else the box's own and one step in,
  // a tab where the note indents with tabs.
  function underLine(lines, at, last, words) {
    for (var i = at + 1; i <= last; i++) {
      if (String(lines[i]).trim() !== "") return root.leadOf(lines[i]) + "- " + words
    }
    var tabs = lines.some(function (l) { return String(l).charAt(0) === "\t" })
    return root.leadOf(lines[at]) + (tabs ? "\t" : "  ") + "- " + words
  }
  function rowOfTask(t) {
    var tagged = t.anchor > 0 ? Bound.anchors(editor.text)[t.anchor] : null
    var byTid = t.tid ? editor.rows.filter(function (x) { return x.tid === t.tid }) : []
    return byTid.length === 1 ? byTid[0] : t.anchor > 0 ? (tagged ? editor.rows[tagged.line] : null) : root.rowByWords(t.text, t.line)
  }
  function addUnderTask(t, said) {
    var words = String(said || "").replace(/\s+/g, " ").trim()
    if (!t || words === "") return "nothing to write"
    // A box inside a quote or a callout keeps its lines inside it: not from here.
    if (t.quoted > 0) return "inside a quote: write under it in the note · " + root.keyName("dashLine") + " goes there"
    if (t.date !== svc.noteDate) { editFile.add(t, "under", words); cardRefetch.restart(); return "" }
    var r = root.rowOfTask(t)
    if (!r) {
      Qt.callLater(root.refreshTasks)
      return "“" + Say.taskTitle(t) + "” is not in the note as it was: nothing written"
    }
    if (/^\s*>/.test(r.raw)) return "inside a quote: write under it in the note · " + root.keyName("dashLine") + " goes there"
    var rows = editor.rows
    var lines = rows.map(function (x) { return x.raw })
    var at = rows.indexOf(r)
    var lastAt = root.lastDetailLine(lines, at)
    var last = rows[lastAt]
    editor.snapshot(true)
    root.quiet = true
    editor.insert(last.start + last.raw.length, "\n" + root.underLine(lines, at, lastAt, words))
    root.quiet = false
    Qt.callLater(root.flush)
    Qt.callLater(root.refreshTasks)
    cardRefetch.restart()
    return ""
  }
  // Returns "" when the line is on its way into the note, else why not.
  // What the card lists under the task is the runner's reading of the note:
  // asked again once the line is written.
  Timer { id: cardRefetch; interval: 400; onTriggered: if (root.cardOpen) root.fetchTalk() }
  function startCardLine(t) {
    if (!t) return
    root.cardField1("under", "", t)
  }
  function commitCardLine() {
    var t = root.dashWhenFor
    var words = root.dashWhenText
    if (!t || words.trim() === "") { root.dashWhenFor = null; root.dashWhenText = ""; return }
    // Not written: the words stay in the field, with why.
    var why = root.addUnderTask(t, words)
    if (why !== "") { root.dashWhenError = why; return }
    root.dashWhenFor = null
    root.dashWhenText = ""
    root.showHint("written under it, in its note · " + root.keyName("dashLine") + " goes there")
    root.used("card", "line")
  }

  // What a card holds beside its fields (TaskCard.items): the links on the
  // task's line and under it, the documents the agent made for it or for
  // its series (agent/shelf.py), and what the earlier tasks of the series
  // were given. Enter on one opens it.
  function cardOpenItem(it, retried) {
    var t = root.cardTask
    if (!it || !t) return
    if (it.kind === "doc") { root.openCardDoc(it.doc.rel, 0); return }
    if (it.kind === "link") {
      var daily = svc.configured ? String(svc.config.daily.dir).replace(/^\/+|\/+$/g, "") : ""
      var day = it.date || t.date
      var from = day && daily !== "" ? daily + "/" + day + ".md" : ""
      root.pdfFromTagNext = t.project || ""
      // A web address opens beside the card. A note or a paper is where
      // the keys go, so the card is left for it — once it is known to be
      // there (a link to nothing left the card for a passing word).
      if (it.link.url) { root.followLink(it.link, from); return }
      if (it.link.target === "") { root.showHint("a place in its own note: " + root.keyName("dashLine") + " goes to its line"); return }
      var resolved = root.vaultIndex === null ? "" : Links.resolve(root.vaultIndex, it.link.target, from || root.noteRel, it.link.kind !== "md")
      if (resolved === "" && !retried) {
        root.followAgain = { fromCard: true, item: it }
        root.vaultIndex = null
        root.needIndex()
        return
      }
      if (resolved === "") {
        var noun = /\.pdf$/i.test(it.link.target) ? "paper" : "note"
        root.showHint("no " + noun + " “" + it.link.target + "” in the vault")
        return
      }
      root.closeTalk(false)
      root.followLink(it.link, from, true)
      return
    }
    if (it.kind === "task") {
      for (var i = 0; i < root.tasks.length; i++) {
        var o = root.tasks[i]
        if (o.date === it.date && o.line === it.line) {
          if (o.private || !o.key) break
          root.openTaskTalk(o, false)
          return
        }
      }
      root.closeTalk(false)
      root.goToTask({ text: it.title, line: it.line, date: it.date })
      root.showHint("“" + it.title + "” is closed: this is its line")
    }
  }
  // A link being picked in the card: its matches take the chat's place.
  readonly property bool cardPicking: root.cardOpen && !!root.dashWhenFor && root.dashFieldKind === "link"
  // A document of the card, read in it: as it is, or as a version had it.
  property var cardDoc: null          // { rel, title, n, versions, text } (`longhand-agent shelf read`)
  property var cardDocWant: null      // { rel, n }: asked for while another was being read
  function openCardDoc(rel, n) {
    if (!rel || !root.cardOpen) return
    if (root.dashWhenFor) { root.dashWhenFor = null; root.dashWhenText = "" }
    if (shelfProc.running) { root.cardDocWant = { rel: rel, n: n || 0 }; return }
    shelfProc.command = [svc.runner, "shelf", "read", "--rel", rel].concat(n ? ["--version", String(n)] : [])
    shelfProc.running = true
  }
  function closeCardDoc() {
    root.cardDoc = null
    root.cardDocWant = null
    root.cardKeys()
  }
  function cardDocNewest() { var c = root.cardDoc; return c && c.versions.length > 0 ? c.versions[c.versions.length - 1].n : 0 }
  function stepCardDoc(d) {
    var c = root.cardDoc
    if (!c) return
    var ns = c.versions.map(function (v) { return v.n })
    if (c.hand) ns.push(0)
    var to = ns.indexOf(c.n) + d
    if (to < 0) { root.showHint("its first version"); return }
    if (to >= ns.length) { root.showHint("the document as it is now"); return }
    root.openCardDoc(c.rel, ns[to])
  }
  function shelfAct(act, extra) {
    var c = root.cardDoc
    if (!c || shelfActProc.running) return
    shelfActProc.act = act
    shelfActProc.rel = c.rel
    shelfActProc.docTitle = c.title || ""
    shelfActProc.command = [svc.runner, "shelf", act, "--rel", c.rel].concat(extra || [])
    shelfActProc.running = true
  }
  function restoreRemovedDoc(rel) {
    if (!rel || shelfActProc.running) return
    shelfActProc.act = "unremove"
    shelfActProc.rel = rel
    shelfActProc.docTitle = ""
    shelfActProc.command = [svc.runner, "shelf", "restore", "--rel", rel, "--version", "0"]
    shelfActProc.running = true
  }
  // A link the agent added, off the card's shelf (`shelf unlink`).
  function unlinkCardItem(it) {
    if (!it || !it.agent || shelfActProc.running) return
    shelfActProc.act = "unlink"
    shelfActProc.rel = it.shelf
    shelfActProc.command = [svc.runner, "shelf", "unlink", "--rel", it.shelf, "--to", it.to]
    shelfActProc.running = true
    root.used("card", "unlink")
  }
  function restoreCardDoc() {
    var c = root.cardDoc
    if (!c) return
    if (c.hand ? c.n === 0 : c.n === root.cardDocNewest()) { root.showHint("this is the document as it is now: " + root.keyName("cardDocOlder") + " shows the version before"); return }
    root.shelfAct("restore", ["--version", String(c.n)])
    root.used("card", "doc-restore")
  }
  function removeCardDoc() {
    if (!root.cardDoc) return
    root.shelfAct("remove")
    root.used("card", "doc-remove")
  }
  // Its words onto the clipboard, as markdown: the ones selected in it, or
  // (none selected, or `whole`) all of them (2026-12-02: nothing of a
  // document could be selected or copied, and a template is made to be).
  function docCopyKey(e) { return Sc.hit(e, "cardDocCopy") }
  function copyCardDoc(whole) {
    var did = taskCard.copyDoc(!!whole)
    if (did === "") return
    root.showHint(did === "all" ? "copied: the whole document, as markdown · paste it into a note" : "copied")
    root.used("card", did === "all" ? "doc-copy" : "doc-copy-some")
  }
  // The mouse's menu on its words.
  function cardDocMenu(ed, x, y) {
    root.used("edit-menu", "doc")
    editMenu.openAt(ed, x, y, [
      { text: "Copy", key: Sc.show("Ctrl+C"), enabled: ed.hasSelection(), run: function () { root.copyCardDoc(false) } },
      { text: "Copy the whole document", run: function () { root.copyCardDoc(true) } },
      { text: "Select more", key: Sc.show("Ctrl+A"), run: function () { ed.editAct(Qt.Key_A) } }
    ])
  }
  function cardDocKey(e) {
    if (Sc.hit(e, "marginBack")) { root.closeCardDoc(); return true }
    if (Sc.hit(e, "keysHere")) { root.toggleKeys(); return true }
    if (root.docCopyKey(e)) { root.copyCardDoc(false); return true }
    if (Sc.hit(e, "cardDocOlder")) { root.stepCardDoc(-1); return true }
    if (Sc.hit(e, "cardDocNewer")) { root.stepCardDoc(1); return true }
    if (Sc.hit(e, "cardDocRestore")) { root.restoreCardDoc(); return true }
    if (Sc.hit(e, "cardDocRemove")) { root.removeCardDoc(); return true }
    if (Sc.hit(e, "cardDocDown")) { taskCard.scrollDoc(1, false); return true }
    if (Sc.hit(e, "cardDocUp")) { taskCard.scrollDoc(-1, false); return true }
    if (Sc.hit(e, "chatPageDown")) { taskCard.scrollDoc(1, true); return true }
    if (Sc.hit(e, "chatPageUp")) { taskCard.scrollDoc(-1, true); return true }
    return false
  }
  Process {
    id: shelfProc
    stdout: StdioCollector {
      onStreamFinished: {
        try { var d = JSON.parse(text); if (root.cardOpen && d && d.rel) root.cardDoc = d } catch (e) {}
      }
    }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") root.showHint(text.trim().replace(/^longhand-agent: /, "")) }
    onExited: {
      var w = root.cardDocWant
      root.cardDocWant = null
      if (w && root.cardOpen) Qt.callLater(function () { root.openCardDoc(w.rel, w.n) })
      else if (root.cardDoc && root.cardOpen) root.cardKeys()
    }
  }
  Process {
    id: shelfActProc
    property string act: ""
    property string rel: ""
    property string docTitle: ""
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") root.showHint(text.trim().replace(/^longhand-agent: /, "")) }
    onExited: function (code) {
      if (shelfActProc.act === "unremove") {
        if (root.cardOpen) root.fetchTalk()
        if (code === 0) root.showHint("back on the shelf")
        return
      }
      if (!root.cardOpen) return
      root.fetchTalk()
      if (code !== 0) return
      if (shelfActProc.act === "unlink") {
        root.showHint("off the card · only the link: what it led to is where it was")
      } else if (shelfActProc.act === "remove") {
        var removedRel = shelfActProc.rel
        var removedTitle = shelfActProc.docTitle
        root.rememberUndo({ shelfRestore: removedRel, say: removedTitle !== "" ? "taking “" + removedTitle + "” off the shelf" : "taking it off the shelf" })
        root.closeCardDoc()
        root.showHint("off the shelf · " + root.keyName("dashUndo") + " brings it back (its versions are kept)")
      } else {
        root.openCardDoc(shelfActProc.rel, 0)
        root.showHint("back to that version, as a new one: nothing after it is lost")
      }
    }
  }

  // A link under the task, picked by name (L in the card): a note or a
  // paper the agent may see too, written as [[its name]] on a line under
  // the task; words that are a web address go as they are.
  function startCardLink(t) {
    if (!t) return
    root.loadRefFiles()            // the names as they are now: a note made a minute ago too
    root.cardField1("link", "", t)
  }
  function commitCardLink() {
    var t = root.dashWhenFor
    var words = root.dashWhenText.trim()
    var pick = taskCard.linkPick
    if (!t || words === "") { root.dashWhenFor = null; root.dashWhenText = ""; return }
    var line = ""
    // A web address is written as a link named by its site, so it reads
    // as one in the note and in the card.
    var web = /^[a-z][a-z0-9+.-]*:\/\/([^\/\s?#]+)\S*$/i.exec(words)
    if (web) line = "[" + web[1].replace(/^www\./, "") + "](" + words + ")"
    else if (pick) {
      // A row of `conversation --files`: its path is `rel` (it was read as
      // `file`, undefined, and Enter on a picked name threw: 2026-12-03).
      var base = Links.baseOf(pick.rel).toLowerCase()
      var twins = root.refFiles.filter(function (f) { return Links.baseOf(f.rel).toLowerCase() === base }).length
      line = "[[" + (twins > 1 ? pick.rel : Links.baseOf(pick.rel)).replace(/\.md$/i, "") + "]]"
    }
    if (line === "") { root.dashWhenError = "no note or paper named like “" + words + "”"; return }
    var why = root.addUnderTask(t, line)
    if (why !== "") { root.dashWhenError = why; return }
    root.dashWhenFor = null
    root.dashWhenText = ""
    root.showHint("linked under it, in its note · " + root.keyName("dashLine") + " goes there")
    root.used("card", "link")
  }

  function talkKey(e) {
    if (root.cardOpen && Sc.hit(e, "cardFields")) { root.cardKeys(); return true }
    if (Sc.hit(e, "marginBack") && root.stopAgent("talk")) return true
    if (Sc.hit(e, "marginBack")) {
      if (root.talkCardFocus >= 0) { root.talkCardFocus = -1; root.marginFocus = 1; margin.chatFieldRef.forceActiveFocus(); return true }
      root.leaveTalk(); return true
    }
    if (!root.talkItem && Sc.hit(e, "dashLine")) {
      var st = root.taskOfKey(root.talkData ? root.talkData.thread : "") || root.taskOfKey(root.talkTask)
      if (st) { root.goToSpaceTask(st); return true }
    }
    // The Ctrl+Z its settled cards show (2026-11-28: shown, not taken).
    if (Sc.hit(e, "undo") && root.undoLastCard()) return true
    if (root.talkCardFocus >= 0) {
      var n = root.talkCards.length
      if (Sc.hit(e, "marginAccept")) { root.acceptTalkCard(root.talkCards[root.talkCardFocus]); return true }
      if (Sc.hit(e, "marginUp")) {
        if (root.talkCardFocus > 0) root.focusTalkCard(root.talkCardFocus - 1)
        else if (root.talkItem) { root.talkCardFocus = -1; root.marginFocus = 0 }
        else if (root.cardOpen && root.cardAsks.length > 0) root.cardOnAsk(root.cardAsks.length - 1)
        return true
      }
      if (root.cardOpen && Sc.hit(e, "cardRight")) { root.talkCardFocus = -1; root.cardField = 0; root.cardKeysOnFields(); return true }
      if (Sc.hit(e, "marginDown")) {
        if (root.talkCardFocus < n - 1) root.focusTalkCard(root.talkCardFocus + 1)
        else { root.talkCardFocus = -1; root.marginFocus = 1; margin.chatFieldRef.forceActiveFocus() }
        return true
      }
      if (Sc.hit(e, "marginDecline")) { root.declineTalkCard(root.talkCards[root.talkCardFocus]); return true }
      return false
    }
    if (Sc.hit(e, "marginAccept")) { root.acceptTalked(); return true }
    if (Sc.hit(e, "marginDecline")) { root.declineTalked(); return true }
    if (Sc.hit(e, "marginDown")) {
      if (root.talkCards.length > 0) { root.focusTalkCard(0); return true }
      root.marginFocus = 1; margin.chatFieldRef.forceActiveFocus(); return true
    }
    return Sc.hit(e, "marginUp")
  }

  function focusTalkCard(i) {
    if (i < 0 || i >= root.talkCards.length) return
    root.talkCardFocus = i
    root.marginFocus = 1
    margin.marginKeysRef.forceActiveFocus()
  }

  // Space on a card in the task's chat, or a click: the runner does what it
  // says (`accept`, as from the note's margin), on the block the chat is
  // filed under; the chat is read again, and the card says what came of it.
  // The box's line is bound only from its note, where the page has it.
  function acceptTalkCard(c) {
    if (c && c.ledger) { root.settleListedCard(c, "accept"); return }
    var chat = root.talkData ? root.talkData.chat : null
    if (!c || !chat || c.accepted || c.superseded || c.declined || acceptProc.running) return
    root.pendingAccept = null
    acceptProc.command = [svc.runner, "accept", "--hash", chat.hash, "--index", String(c.index), "--date", chat.date]
    acceptProc.running = true
    root.used("talk", "card")
  }
  // …and its decline: one the dashboard lists is settled there; the
  // runner's own is kept on the card, and the chat read again.
  function declineTalkCard(c) {
    if (c && c.ledger) { root.settleListedCard(c, "decline"); return }
    var chat = root.talkData ? root.talkData.chat : null
    if (!c || !chat || c.accepted || c.superseded || c.declined) return
    root.saveDecline(chat.hash, c.index, chat.date)
    root.used("talk", "card-decline")
  }

  function declineTalked() {
    var p = root.talkItem
    if (!p) return
    if (p.told) { root.undoProposal(p); root.talkSettled = "undone"; return }
    root.resolveProposal(p, "decline", "")
    root.talkSettled = "declined"
  }

  // Space / Ctrl+Enter on a proposal: the do-date is written on the box's
  // line — by the page, the one writer of notes — and the acceptance
  // recorded. On a question: the recommended answer.
  function acceptPlanned(row) {
    var p = row.item
    if (row.kind === "question") { root.resolveProposal(p, "accept", ""); return }
    // What the agent did on its own: Space lets it stand.
    if (row.kind === "told") { root.resolveProposal(p, "accept", ""); return }
    // A document: the runner moves it into the course's folder.
    // A document: the runner moves it into the course's folder; Ctrl+Z
    // puts it back (2026-11-18: filed by a key pressed in passing, and
    // nothing could take it back).
    if (p.kind === "file") {
      root.resolveProposal(p, "accept", "")
      root.rememberUndo({ unfile: p.id, say: "filing “" + String(p.name || "").replace(/\.pdf$/i, "") + "”" })
      root.showHint("filed “" + String(p.name || "").replace(/\.pdf$/i, "") + "” in " + (p.title || p.project)
                    + " · " + root.keyName("dashUndo") + " puts it back")
      return
    }
    if (p.kind === "project") { root.resolveProposal(p, "accept", ""); root.showHint("#" + p.project + " is a project now"); return }
    if (!root.applyProposal(p, row.task)) return
    root.resolveProposal(p, "accept", "")
  }

  // The agent's actions (docs/agent.md, slices 2 and 5): what each does
  // when the person accepts it — or, at "do it and tell me", when it
  // arrives — written by the page, the one writer of notes; and how each is
  // undone. Facts on a box leave it the person's (a do-date's pill is
  // tinted); new lines — steps, a deadline's box — are the agent's (◇).
  function applyProposal(p, task) {
    var t = task || (p.key ? root.taskOfKey(p.key) : null)
    if (p.kind === "project") return true          // made by the runner, on accepting it
    // A deadline with no line (2026-11-15): cancelled in the store, as Del
    // on its row does.
    if (p.kind === "drop" && !p.key && p.deadline) {
      var d = dl.items.filter(function (x) { return x.id === p.deadline })[0]
      if (!d || d.status !== "open") { root.showHint("deadline #" + p.deadline + " is not open any more"); return false }
      root.dropDeadline(d)
      return true
    }
    // A deadline moved (slice 4 of "One conversation"): its date in the
    // store, the line catching up as with any move.
    if (p.kind === "move") {
      var dm = dl.items.filter(function (x) { return x.id === p.deadline })[0]
      if (!dm || dm.status !== "open") { root.showHint("deadline #" + p.deadline + " is not open any more"); return false }
      dl.set(p.deadline, [p.date])
      return true
    }
    // A task the student asked for: written into today's note, under its
    // course, marked as the agent's line.
    if (p.kind === "task") {
      var tl = "- [ ] " + p.title + (/^[\w\/-]+$/.test(p.project || "") ? " #" + p.project : "")
      root.addToToday(tl, p.project)
      root.markAgentLine(svc.todayStamp(), tl)
      return true
    }
    if (p.kind !== "deadline" && !t) { root.showHint("its box is not on the list any more"); return false }
    // A day already gone is not accepted (the runner settles it as moot on
    // the next list): it would put a past date on the line.
    if ((p.kind === "do-date" || p.kind === "deadline") && p.date && p.date < Qt.formatDate(new Date(), "yyyy-MM-dd")) {
      root.showHint("its day has passed, so it is not written")
      return false
    }
    if (p.kind === "do-date") {
      root.editTask(t, "when", p.date)
      var d = {}
      for (var k in root.agentDates) d[k] = root.agentDates[k]
      d[p.key] = p.date
      root.agentDates = d
    } else if (p.kind === "priority") root.editTask(t, "prio", p.priority)
    else if (p.kind === "drop") root.editTask(t, "drop", "")
    else if (p.kind === "done") {
      if (t.anchor > 0 && dl.byId[t.anchor]) {
        var dd = dl.byId[t.anchor]
        if (dd.status === "open" && !root.doneNow["d" + dd.id]) root.tickDeadline(dd)
      } else if (!t.done) root.tickTask(t)
    } else if (p.kind === "undone") {
      if (t.anchor > 0 && dl.byId[t.anchor]) {
        root.unmarkTicked(["d" + t.anchor]); dl.reopen(t.anchor); root.tickBoundLine(t.anchor, false)
      } else if (t.done) root.editTask(t, "undone", "")
    }
    else if (p.kind === "steps") {
      root.editTask(t, "steps", p.steps)
      var lead = root.leadOf(t.text)
      for (var i = 0; i < p.steps.length; i++) root.markAgentLine(t.date, lead + "  - [ ] " + p.steps[i])
    } else if (p.kind === "deadline") {
      var line = root.deadlineLine(p)
      root.addToToday(line, p.project)
      root.markAgentLine(svc.todayStamp(), line)
    } else return false
    return true
  }

  function undoProposal(p) {
    var t = p.key ? root.taskOfKey(p.key) : null
    if (p.kind === "move") dl.set(p.deadline, [p.was || ""])
    // Undoing a tick or a reopening: the box as the list has it may be a
    // read behind the note, so its state is not asked; the edit is.
    else if (p.kind === "done" && t) {
      if (t.anchor > 0 && dl.byId[t.anchor]) { root.unmarkTicked(["d" + t.anchor]); dl.reopen(t.anchor); root.tickBoundLine(t.anchor, false) }
      else root.editTask(t, "undone", "")
    } else if (p.kind === "undone" && t) {
      if (t.anchor > 0 && dl.byId[t.anchor]) root.tickDeadline(dl.byId[t.anchor], true)
      else root.editTask(t, "done", "")
    }
    else if (p.kind === "task") {
      var tl = "- [ ] " + p.title + (/^[\w\/-]+$/.test(p.project || "") ? " #" + p.project : "")
      var nt = root.tasks.filter(function (x) { return Task.sameWords(x.text, tl) })[0]
      if (nt) root.editTask(nt, "remove", "")
    } else if (p.kind === "do-date" && t) root.editTask(t, "when", p.was || "")
    else if (p.kind === "priority" && t) root.editTask(t, "prio", p.was || 0)
    else if (p.kind === "drop" && !p.key && p.deadline) dl.reopen(p.deadline)
    else if (p.kind === "drop" && t) root.editTask(t, "undrop", "")
    else if (p.kind === "steps" && t) {
      var lead = root.leadOf(t.text)
      for (var i = 0; i < p.steps.length; i++)
        root.editTask({ date: t.date, file: t.file, line: t.line + 1 + i, text: lead + "  - [ ] " + p.steps[i], anchor: 0 }, "remove", "")
    } else if (p.kind === "deadline") {
      // Its line is a deadline's now: cancelled through it, as any deadline
      // is (docs/tasks.md), so the note still says what was decided.
      var line = root.deadlineLine(p)
      var d = root.tasks.filter(function (x) { return Task.sameWords(x.text, line) })[0]
      if (d) root.editTask(d, "drop", "")
    }
    root.resolveProposal(p, "undo", "")
  }

  function leadOf(text) { var m = /^\s*/.exec(text || ""); return m ? m[0] : "" }

  // The box a deadline found in the writing becomes: its words, its tag,
  // its date (longhand-check binds it into the store).
  function deadlineLine(p) {
    return "- [ ] " + p.title + (/^[\w\/-]+$/.test(p.project || "") ? " #" + p.project : "") + " 📅 " + p.date
  }

  // Where a new box goes in today's note: at the end of its course's
  // section when today has one, else at the top (Bound.placeAt).
  function insertAt(lines, tag) {
    return Bound.placeAt(lines, tag)
  }

  // A line written into the open note where it goes, as one undo step.
  function placeLine(line, tag) {
    var lines = editor.text.split("\n")
    var at = root.insertAt(lines, tag)
    var pos = lines.slice(0, at).join("\n").length
    editor.snapshot(true)
    root.quiet = true
    editor.insert(pos, (at > 0 ? "\n" : "") + line + (at === 0 && editor.text !== "" ? "\n" : ""))
    root.quiet = false
  }

  // Today's note open but being read again (a check just rewrote it): wait
  // for it, rather than write the file under the open note, whose own
  // save would then lose the line.
  property var todayWaiting: []
  Timer {
    id: todayRetry
    interval: 150
    onTriggered: {
      var w = root.todayWaiting
      root.todayWaiting = []
      for (var i = 0; i < w.length; i++) root.addToToday(w[i].line, w[i].tag)
    }
  }

  function addToToday(line, tag) {
    if (svc.noteDate === svc.todayStamp() && !svc.ready) {
      root.todayWaiting = root.todayWaiting.concat([{ line: line, tag: tag }])
      todayRetry.restart()
      return
    }
    if (svc.isToday && svc.ready) {
      root.placeLine(line, tag)
      Qt.callLater(root.flush)
      Qt.callLater(root.refreshTasks)
      root.scheduleCheck()
      return
    }
    editFile.add({ file: svc.pathFor(svc.todayStamp()), date: svc.todayStamp(), line: -1, text: "", anchor: 0 },
                 "insert", { line: line, tag: tag })
  }

  // A line the agent wrote, kept as the agent's in the layer.
  function markAgentLine(stem, raw) {
    if (stem === svc.noteDate) {
      Qt.callLater(function () {
        for (var i = 0; i < editor.rows.length; i++)
          if (editor.rows[i].raw === raw) { root.markAuthor(i, "agent"); return }
      })
      return
    }
    var st = {}
    for (var k in root.authorsStore) st[k] = root.authorsStore[k]
    st[stem] = (st[stem] || []).concat([{ id: Authorship.key(raw), author: "agent" }])
    root.authorsStore = st
    authorsSave.restart()
  }

  // At "do it and tell me": what arrives marked for the page is done at
  // once, then told — a row the person lets stand (Space) or undoes (Del).
  property var autoApplied: ({})
  function applyAuto(list) {
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p.auto || p.status !== "open" || root.autoApplied[p.id] || p.kind === "file") continue
      var a = {}
      for (var k in root.autoApplied) a[k] = root.autoApplied[k]
      a[p.id] = true
      root.autoApplied = a
      if (!root.applyProposal(p, null)) continue
      root.proposalQueue = root.proposalQueue.concat([[svc.runner, "proposal", "applied", "--id", String(p.id)]])
      root.nextProposal()
      root.used("proposal", "auto-" + p.kind)
    }
  }

  // The dates a row carries, drawn the way the note draws them: a bordered
  // date at the line's end. The day it is owed is bare, as in the note; the
  // day I mean to work on it says so and is filled rather than outlined.
  // A deadline's row reads the rest from its line, as a task's does: the
  // day agreed to work on it and the estimate were drawn for plain boxes
  // only until 2026-10-25, and every ⏳ in use was on a dated line.
  function pillsFor(row) {
    var out = []
    if (row.kind === "deadline") {
      var d = row.deadline
      var lt = root.taskOfAnchor(d.id)
      if (lt && lt.when && d.status === "open") out.push(root.doPill(lt))
      var at = new Date(d.due * 1000)
      var timed = !(at.getHours() === 23 && at.getMinutes() === 59)
      // Closed: nothing owed, so no day to say (it said "3 days late").
      if (d.status !== "open") return []
      out.push({ text: Say.sayDue(Qt.formatDateTime(at, timed ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd"), new Date(root.dashNow)),
                 tone: d.due * 1000 < root.dashNow ? "late" : "due" })
      if (lt && lt.est) out.push({ text: lt.est, tone: "est" })
      return out
    }
    // What the agent raised is dismissed on purpose, by a word of its own
    // or Enter, never by a click on the row that only meant to look
    // (2026-11-25, the mouse pass).
    if (row.kind === "raised") return [{ text: "dismiss", tone: "act" }]
    if (row.kind !== "task") return out
    var t = row.task
    if (t.done || t.cancelled) return out
    if (t.when) out.push(root.doPill(t))
    // A box's own due date gone by is late, as a deadline's is: it stood in
    // LATE drawn as nothing owed (2026-11-27).
    if (t.due) out.push({ text: Say.sayDue(t.due, new Date(root.dashNow)), tone: root.taskLate(t) ? "late" : "due" })
    if (t.est) out.push({ text: t.est, tone: "est" })
    return out
  }

  function doPill(t) {
    return { text: Say.sayDo(t.when, new Date(root.dashNow)) + (root.agentDates[t.key] === t.when ? " ◇" : ""), tone: "do" }
  }
  // A box past the day it was due (📅): its day over, or its hour passed.
  function taskLate(t) {
    if (!t || !t.due || t.done || t.cancelled) return false
    var ms = Say.taskMs({ due: t.due })
    var hm = String(t.due).split(" ")[1]
    var end = hm ? ms + (parseInt(hm.split(":")[0], 10) * 60 + parseInt(hm.split(":")[1], 10)) * 60000 : ms + 86400000
    return end < root.dashNow
  }

  // Heads and month bands are passed over: they are not rows you act on.
  // A date band is (it folds), unless it has nothing to fold. A move of 0
  // is how the cursor lands on a real row to begin with.
  function moveTaskFocus(d) {
    if (d !== 0) root.justClosed = ""
    var rows = root.taskRows
    var step = d === 0 ? 1 : d
    var i = root.taskFocus + d
    while (i >= 0 && i < rows.length && (rows[i].kind === "head" || rows[i].kind === "month"
                                         || (rows[i].kind === "band" && (rows[i].count === 0 || rows[i].fixed || rows[i].day)))) i += step
    if (i >= 0 && i < rows.length) root.taskFocus = i
  }

  // ------------------------------------------- the date bands, folded
  // (2026-11-03): ← on a row climbs to its band, ← on a band folds it;
  // → opens a folded band, or steps into an open one; Enter toggles; fold
  // all and unfold all, by Shift and the arrows or the two words above
  // the list.
  // The band a row is in; none past a heading (what the agent raised is
  // in no band, though it comes after one).
  function bandAt(i) {
    for (var j = i; j >= 0; j--) {
      var r = root.taskRows[j]
      if (r && r.kind === "band") return j
      if (r && r.kind === "head") return -1
    }
    return -1
  }
  function setFold(id, open) {
    var f = {}
    for (var k in root.dashFolds) f[k] = root.dashFolds[k]
    f[id] = open
    root.dashFolds = f
    root.savePageState()
  }
  function foldAll(open) {
    if (root.dashOrder !== "date") return
    // The cursor stays on the band it was in.
    var b = root.taskRows[root.bandAt(root.taskFocus)]
    root.dashFolds = { "*": open }
    root.savePageState()
    root.used("dash-fold", open ? "all open" : "all shut")
    if (!b) return
    for (var i = 0; i < root.taskRows.length; i++) if (root.taskRows[i].kind === "band" && root.taskRows[i].id === b.id) root.taskFocus = i
    if (root.taskRows[root.taskFocus].fixed || root.taskRows[root.taskFocus].count === 0) root.moveTaskFocus(0)
  }
  function toggleBand(row) {
    if (row.fixed || row.count === 0) return
    // Set aside and waiting for a grade: unfolded for a look, folded again
    // when the dashboard closes; never kept with the date bands.
    if (row.id === "shelf") { root.showShelf = !row.open; return }
    if (row.id === "grading") { root.showGrading = !row.open; return }
    // Held open by what is searched: folding it would change nothing on
    // screen, and be found folded later (2026-11-27).
    if (row.forced) { root.showHint("open while the list is narrowed · " + root.keyName("dashAll") + " shows all, folded as it was"); return }
    root.setFold(row.id, !row.open)
    root.used("dash-fold", row.open ? "shut" : "open")
  }
  function foldLeft() {
    var row = root.taskRows[root.taskFocus]
    if (!row) return
    if (row.kind === "band") { if (row.open) root.toggleBand(row); return }
    var at = root.bandAt(root.taskFocus)
    if (at < 0) return
    // Late never folds: ← there stays where it is.
    if (root.taskRows[at].fixed) return
    root.taskFocus = at
  }
  function foldRight() {
    var row = root.taskRows[root.taskFocus]
    if (!row || row.kind !== "band") return
    if (!row.open) root.toggleBand(row)
    else root.moveTaskFocus(1)
  }

  // What the agent is doing, beside the dashboard's name: planning, or why
  // it could not. Until 2026-11-14 the name had a line of counts too ("5
  // open · 5 with a date to meet · 1 done today · 25 from the agent"),
  // which read like a second row of chips and disagreed with them: it
  // counted only the rows of unfolded bands, so "5 open" stood over "All
  // 40". The chips are the counts now, and the agent has a chip of its own.
  readonly property string dashStatus: root.planning ? (root.planPhase !== "" && root.planPhase !== "thinking" ? "planning · " + root.planPhase + "…" : "planning…")
    : root.planError !== "" ? "the agent could not plan: " + root.planError : ""
  // The agent's chip: what it asks or has done, of what the strip keeps,
  // and how much of that arrived since the dashboard was last left.
  readonly property var dashAgent: {
    var asks = root.dashCourses.asks || []
    return { asks: asks.length, fresh: asks.filter(root.isNewAsk).length }
  }
  // The agent's chip clicked: to the next thing it asks, as N.
  function clickAgentChip() {
    dash.dashKeysRef.forceActiveFocus()
    if (root.stripAt >= 0) root.leaveStrip()
    root.focusAsk(1)
  }

  // Enter: go to the task's line, on any day; the dashboard closes. A
  // deadline no line stands for yet is written into today's note — the
  // person's act, which is what makes its words theirs (docs/tasks.md).
  function activateTask() {
    var row = root.taskRows[root.taskFocus]
    if (!row) return
    // Enter on anything the agent offers — a proposal, a question, what it
    // did on its own — is a conversation with it (2026-10-20: writing back
    // means there is something to talk about). A document to file opens.
    if ((row.kind === "proposal" || row.kind === "told") && row.item.kind === "file") { root.peekDocument(row); return }
    if (row.kind === "proposal" || row.kind === "question" || row.kind === "told") { root.openTalk(row.item); return }
    if (row.kind === "band") { root.toggleBand(row); return }
    if (row.kind === "task") root.goToTask(row.task)
    if (row.kind === "deadline") {
      var d = row.deadline
      if (Bound.parseLink(d.link)) { root.toNote(); root.goToDeadline(d); return }
      root.writeIntoToday(d)
    }
    if (row.kind === "raised") {
      root.runInTurn(dismissProc, [svc.runner, "dismiss", "--date", row.item.date, "--kind", row.item.kind, "--index", String(row.item.index)])
    }
  }
  Process {
    id: dismissProc
    property var queue: []
    // A closure each, not Qt.callLater(root.nextInTurn, …): calls of one
    // function queued in one pass run once, with the last arguments, and
    // two queues ending together left one of them stalled.
    onExited: function (code, status) { root.refreshTasks(); agent.reload(); Qt.callLater(function () { root.nextInTurn(dismissProc) }) }
  }

  // Enter on the dashboard (2026-12-01, docs/explorations/dashboard-week):
  // a task opens its space beside the list — what it is, what its note says
  // under it, its one conversation — and its line is Shift+Enter. What has
  // no space keeps what Enter did: a private box goes to its line, a
  // deadline no note holds yet is written into today's, and what the agent
  // offers, a band and a raised row are as they were.
  function openFocused() {
    var row = root.taskRows[root.taskFocus]
    if (row && (row.kind === "task" || row.kind === "deadline") && root.noChatWhy(row) === "") root.talkFocused()
    else root.activateTask()
  }

  function focusedTask() {
    var row = root.taskRows[root.taskFocus]
    return row && row.kind === "task" ? row.task : null
  }

  // The line under the row for what a line holds (its priority, the day to
  // work on it): a task's own, or the line an open deadline stands for.
  function focusedLine() {
    var row = root.taskRows[root.taskFocus]
    if (row && row.kind === "deadline" && row.deadline.status === "open") return root.taskOfAnchor(row.deadline.id)
    return root.focusedTask()
  }

  // Delete: dropping something is an answer, and the only honest one for a
  // box that is never going to happen. The line keeps its words and becomes
  // `- [-] … ❌ <today>`, so the note still says what was decided. A
  // deadline is cancelled the same way, through its line — words are only
  // ever deleted in the note — and one with no line yet is cancelled in the
  // store.
  function dropFocused() {
    var row = root.taskRows[root.taskFocus]
    if (row && row.kind === "told") { root.rememberSettled(row.item, "undone"); root.undoProposal(row.item); return }
    if (row && (row.kind === "proposal" || row.kind === "question")) {
      root.rememberSettled(row.item, "declined")
      root.resolveProposal(row.item, "decline", "")
      root.showHint("declined")
      return
    }
    if (row && row.kind === "deadline") { root.dropDeadline(row.deadline); return }
    var t = root.focusedTask()
    if (!t) return
    // Dropped already (it stays until tomorrow): Del again does nothing,
    // and says how it comes back.
    if (t.cancelled) { root.showHint("dropped already · " + root.keyName("dashDone") + " or " + root.keyName("dashUndo") + " brings it back"); return }
    root.closeFromHere(root.rowKey({ kind: "task", task: t }))
    root.rememberUndo({ drop: t, say: "dropping “" + Say.taskTitle(t) + "”" })
    root.editTask(t, "drop", "")
    root.showHint("dropped “" + Say.taskTitle(t) + "” · " + root.keyName("dashUndo") + " brings it back")
    root.used("drop")
  }

  function dropDeadline(d) {
    if (d.status === "cancelled") { root.showHint("cancelled already · " + root.keyName("dashUndo") + " brings it back"); return }
    var t = root.lineTaskOf(d)
    var say = "cancelling “" + d.title + "”"
    root.closeFromHere("d" + d.id)
    if (t) {
      root.rememberUndo({ drop: t, say: say })
      root.editTask(t, "drop", "")
    } else {
      root.rememberUndo({ uncancel: d.id, say: say })
      dl.cancel(d.id)
    }
    root.showHint("cancelled “" + d.title + "” · " + root.keyName("dashUndo") + " brings it back")
    root.used("drop", "deadline")
  }

  // The agent's answer is the ledger's, and the runner takes none back:
  // Ctrl+Z after one says so, rather than reaching past it to an older
  // change (2026-11-27). One that wrote on a box (a day, a priority)
  // leaves the box as it is now; the box's own keys change it.
  function rememberSettled(item, how) {
    root.rememberUndo({ settled: true, say: how + " “" + Say.sayAsk(item, false) + "”" })
  }

  // `p`: none → high → low → none. One key for the whole scale, because
  // three levels are offered where five are read.
  function cyclePriorityFocused(of) {
    var t = of || root.focusedLine()
    if (!t) {
      var row = root.taskRows[root.taskFocus]
      if (row && row.kind === "deadline" && row.deadline.status === "open")
        root.showHint("not in a note yet — Enter writes it into today's note")
      return
    }
    // From what was asked last, while the list has not caught up: `p p`
    // quicker than the list is read went none → high, none → high.
    var key = root.taskKey(t.date, Task.wordsOf(t.text))
    var was = root.pendingPrio[key] !== undefined ? root.pendingPrio[key] : (t.priority || 0)
    var next = Task.nextPriority(was)
    var pp = Object.assign({}, root.pendingPrio)
    pp[key] = next
    root.pendingPrio = pp
    root.rememberUndo({ field: "prio", task: t, arg: was, say: "the priority of “" + Say.taskTitle(t) + "”" })
    root.editTask(t, "prio", next)
    root.touchBox(t, "keep")
    root.showHint(next === 2 ? "high priority" : next === -1 ? "low priority" : "no priority")
    root.used("priority")
  }
  property var pendingPrio: ({})   // a box's key -> the priority asked, until the list is read again

  // `s`: set aside. The box goes where quiet ones go, and nothing is written
  // into the note; `s` again (or `r`) brings it back. Its clock is the
  // layer's (agent/lifespan.py).
  function shelveFocused() {
    var t = root.focusedTask()
    if (!t || t.life === 0) { root.whyNoClock(); return }
    root.rememberUndo({ box: t, how: t.away ? "shelve" : "keep", say: (t.away ? "bringing back “" : "setting aside “") + Say.taskTitle(t) + "”" })
    root.touchBox(t, t.away ? "keep" : "shelve")
    root.showHint(t.away ? "back on the list" : "set aside · " + root.keyName("dashShelve") + " on it, in set aside, brings it back")
    root.used(t.away ? "keep" : "shelve")
  }

  // `r`: renewed on purpose — its clock starts again, and it is back if it was
  // away.
  function keepFocused() {
    var t = root.focusedTask()
    if (!t || t.life === 0) { root.whyNoClock(); return }
    // A clock started again cannot be set back; one brought back from
    // set aside can be put there again.
    root.rememberUndo(t.away ? { box: t, how: "shelve", say: "bringing back “" + Say.taskTitle(t) + "”" }
                             : { settled: true, say: "renewing “" + Say.taskTitle(t) + "” (its clock is not set back)" })
    root.touchBox(t, "keep")
    root.showHint(t.away ? "back on the list, its clock started again" : "renewed: its clock starts again")
    root.used("keep")
  }
  // `s` or `r` where there is no clock to set: said, not ignored.
  function whyNoClock() {
    var row = root.taskRows[root.taskFocus]
    if (!row) return
    if (row.kind === "deadline") root.showHint("a deadline is judged by its date, not set aside · " + root.keyName("dashWhen") + " gives it a day to work on it")
    else if (row.kind === "task") root.showHint("a box with a date never goes quiet: nothing to set aside or renew")
  }

  function touchBox(t, how) {
    if (!t || !t.key || t.life === 0) return
    root.runInTurn(boxProc, [svc.runner, "box", how, "--key", t.key])
  }
  // A box kept or put aside: the clock is written, then the list read again.
  Process {
    id: boxProc
    property var queue: []
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("longhand.page box: " + text.trim()) }
    onExited: function (code, status) { root.refreshTasks(); Qt.callLater(function () { root.nextInTurn(boxProc) }) }
  }

  // A write to the runner, in the order asked. Setting `running` on a
  // process already running does nothing, so a second press while the
  // first was being written was lost (2026-10-25): two boxes put aside in
  // a row kept only the first. Each process here keeps its own `queue`.
  function runInTurn(proc, args) {
    proc.queue = proc.queue.concat([args])
    root.nextInTurn(proc)
  }
  function nextInTurn(proc) {
    if (proc.running || proc.queue.length === 0) return
    proc.command = proc.queue[0]
    proc.queue = proc.queue.slice(1)
    proc.running = true
  }

  // `g`: the grade, typed on a deadline's row, as in the popup. A grade on
  // one still open hands it in (pomo); empty clears it.

  function startDashGrade() {
    var row = root.taskRows[root.taskFocus]
    if (!row || row.kind !== "deadline" || row.deadline.status === "cancelled") return
    root.dashFieldKind = "grade"
    root.dashFieldStart = row.deadline.grade
    root.dashWhenText = row.deadline.grade
    root.dashWhenFor = { deadline: row.deadline }
  }

  // `t`: the one place in the dashboard that takes words instead of keys,
  // because a date is quicker said than picked — and it is read by the
  // note's own parser, so "friday" means here what it means there.
  function startDashWhen(of) {
    var t = of || root.focusedLine()
    if (!t) {
      var row = root.taskRows[root.taskFocus]
      if (row && row.kind === "deadline" && row.deadline.status === "open")
        root.showHint("not in a note yet — Enter writes it into today's note")
      return
    }
    // The day it has, to change: an empty field hid it (2026-11-27).
    if (of && root.dashWhenFor) { root.dashWhenFor = null; root.dashWhenText = "" }
    root.dashFieldKind = "when"
    root.dashFieldStart = t.when ? Qt.formatDate(new Date(Say.taskMs({ when: t.when })), "d MMM") : ""
    root.dashWhenText = root.dashFieldStart
    root.dashWhenFor = t
  }

  // Shift+T: the day to work on it taken off again (Todoist's key), the
  // other half of `t`. A deadline's own date is not this: it is changed
  // where it was given, in the note.
  function noDateFocused(of) {
    var t = of || root.focusedLine()
    if (!t) return
    if (!t.when) { root.showHint("no day to work on it: " + root.keyName("dashWhen") + " gives it one"); return }
    root.rememberUndo({ field: "when", task: t, arg: t.when, say: "taking the day off “" + Say.taskTitle(t) + "”" })
    root.editTask(t, "when", "")
    root.showHint("its day is off · " + root.keyName("dashUndo") + " puts it back")
    root.used("when", "removed")
  }

  // Ctrl+E or F2: the task's words, rewritten on its row (Todoist's key for it).
  // The second place the dashboard takes typed words, beside `t`; the
  // details stay in the note, under the line. A deadline the agent wrote
  // and no line holds yet is where a person writes over the agent's words.
  function startDashRename(of) {
    var row = of ? { kind: "task", task: of } : root.taskRows[root.taskFocus]
    if (!row) return
    var target = null, words = ""
    if (row.kind === "task") { target = row.task; words = Task.wordsOf(row.task.text) }
    else if (row.kind === "deadline" && row.deadline.status !== "cancelled") {
      var t = root.lineTaskOf(row.deadline)
      if (t && t.text !== "") { target = t; words = Task.wordsOf(t.text) }
      else if (!t) { target = { deadline: row.deadline }; words = row.deadline.title }
      else { target = t; words = row.deadline.title }
    }
    if (!target) return
    if (of && root.dashWhenFor) { root.dashWhenFor = null; root.dashWhenText = "" }
    root.dashFieldKind = "rename"
    root.dashFieldStart = words
    root.dashWhenText = words
    root.dashWhenFor = target
  }

  function commitDashRename() {
    var t = root.dashWhenFor
    var words = root.dashWhenText.replace(/\s+/g, " ").trim()
    root.dashWhenFor = null
    root.dashWhenText = ""
    if (!t || words === "" || words === root.dashFieldStart) return
    if (t.deadline) {
      root.rememberUndo({ retitle: t.deadline.id, arg: t.deadline.title, say: "renaming “" + t.deadline.title + "”" })
      dl.set(t.deadline.id, ["--title", words])
    } else {
      var line = Task.setWords("- [ ] " + t.text, words)
      root.authorRenamed(t.date, "- [ ] " + t.text, line)
      // Its words are its key: the cursor follows them to the row renamed.
      var renamed = Object.assign({}, t, { text: line.replace(/^- \[ \] /, "") })
      if (root.focusedTask() === t || root.focusedLine() === t) {
        var row = root.taskRows[root.taskFocus]
        if (row && row.kind === "task") root.taskFocusKey = "t" + root.taskKey(t.date, Task.wordsOf(renamed.text))
      }
      root.rememberUndo({ field: "rename", task: renamed, arg: root.dashFieldStart, say: "renaming “" + root.dashFieldStart + "”" })
      root.editTask(t, "rename", words)
    }
    root.used("rename")
  }

  // Q on the dashboard (2026-12-09, Todoist's quick add): a box written into
  // today's note, where a step's line goes (addToToday). The note is where a
  // task lives (docs/tasks.md), so it is the person's line, and nothing
  // else holds it. Narrowed to one course, the box is that course's.
  function startDashAdd() {
    if (root.dashWhenFor) { root.dashWhenFor = null; root.dashWhenText = "" }
    root.dashFieldKind = "add"
    root.dashFieldStart = ""
    root.dashWhenText = ""
    root.dashWhenFor = { add: true }
  }
  function commitDashAdd() {
    var words = root.dashWhenText.replace(/\s+/g, " ").trim()
    root.dashWhenFor = null
    root.dashWhenText = ""
    if (words === "") return
    var tag = root.dashLens.length === 1 ? String(root.dashLens[0]).replace(/^#/, "") : ""
    if (!/^[\w\/-]+$/.test(tag)) tag = ""
    var line = "- [ ] " + words + (tag !== "" && !/(^|\s)#[\w\/-]/.test(words) ? " #" + tag : "")
    root.addToToday(line, tag)
    Qt.callLater(root.refreshTasks)
    root.showHint("written into today's note" + (tag !== "" ? ", under #" + tag : ""))
    root.used("dash-add")
  }
  // ----------------------------------------- moving a card (2026-12-10)
  // A card on the board carried to another day, by the mouse (WeekBoard.qml)
  // or by Shift and the arrows (docs/tasks.md, "Moving a card"). A card is
  // its line in the note it was written in, so a move changes one fact on
  // it, ⏳, the day to work on it, and nothing else: not its words, its
  // box, its project or its note, and never a deadline's own date (📅).
  // Inside a day a card stays where it was put (Pedro's pick A): the order
  // is the page's, kept beside the notes as a view is (`dayOrder`, in
  // page.json), never written into them.
  property var dayOrder: ({})          // "yyyy-MM-dd" or "none" -> [Next.keyOf], as put by hand
  property var movedWhen: ({})         // key -> ⏳: a move drawn at once, before the list is read again
  property string carrying: ""         // the card Shift is carrying: its steps are one Ctrl+Z
  Timer { id: movedLetGo; interval: 6000; onTriggered: root.movedWhen = ({}) }
  function movesRead() {
    // A move the list has read now needs no drawing of its own.
    var keys = Object.keys(root.movedWhen)
    if (keys.length === 0) return
    var left = {}, n = 0
    keys.forEach(function (k) {
      var t = root.tasks.find(function (x) { return Next.keyOf({ kind: "task", task: x }) === k })
      if (t && String(t.when || "") !== root.movedWhen[k]) { left[k] = root.movedWhen[k]; n++ }
    })
    if (n !== keys.length) root.movedWhen = left
  }
  function withMoves(tasks) {
    var m = root.movedWhen
    if (Object.keys(m).length === 0) return tasks
    return tasks.map(function (t) {
      var w = m[Next.keyOf({ kind: "task", task: t })]
      return w === undefined || String(t.when || "") === w ? t : Object.assign({}, t, { when: w })
    })
  }
  // Only what is still to come is kept: a day gone by takes its order.
  function keptDayOrder() {
    var today = Qt.formatDate(new Date(), "yyyy-MM-dd"), out = {}, any = false
    for (var k in root.dayOrder) if (k === "none" || k >= today) { out[k] = root.dayOrder[k]; any = true }
    return any ? out : undefined
  }
  // The board's columns as the rows have them: Unplanned, the days, After;
  // each with its rows (indices in taskRows) and the keys of its open cards.
  function boardCols() {
    var out = [], cur = null, rows = root.taskRows
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (r.kind === "band") {
        var b = String(r.id)
        var id = b === "none" ? "none" : b === "later" ? "later" : /^d\d+$/.test(b) ? Qt.formatDate(new Date(r.ms), "yyyy-MM-dd") : ""
        cur = id ? { id: id, rows: [], keys: [] } : null
        if (cur) out.push(cur)
        continue
      }
      if (r.kind === "head") { cur = null; continue }
      if (!cur || r.nested || (r.kind !== "task" && r.kind !== "deadline")) continue
      cur.rows.push(i)
      if (!root.rowShut(r)) cur.keys.push(Next.keyOf(r))
    }
    return out
  }
  function dayWords(iso) {
    var today = Qt.formatDate(new Date(), "yyyy-MM-dd")
    if (iso === today) return "today"
    var d = new Date(Say.taskMs({ when: iso }))
    var tomorrow = new Date(); tomorrow.setDate(tomorrow.getDate() + 1)
    if (iso === Qt.formatDate(tomorrow, "yyyy-MM-dd")) return "tomorrow"
    return Qt.formatDate(d, "ddd d") + (Say.taskMs({ when: iso }) - new Date().getTime() > 6 * 864e5 ? " " + Qt.formatDate(d, "MMM") : "")
  }
  // What a card moved to a column (`col`: "none", "later", or a day) would
  // write, or why it cannot go: { t, when, word, late } | { ask } | { no }.
  function moveTarget(row, col) {
    if (!row || (row.kind !== "task" && row.kind !== "deadline") || row.nested) return { no: "" }
    if (row.kind === "task" && row.task.ghost) return { no: "" }
    if (root.rowShut(row)) return { no: "a closed task stays where it was closed" }
    // A deadline's line as last moved, not as last read (a move in flight).
    var t = row.kind === "task" ? row.task : root.withMoves([root.lineTaskOf(row.deadline)].filter(Boolean))[0]
    if (!t) return { no: "not in a note yet: " + root.keyName("dashOpen") + " writes it into today's note" }
    // A day it is owed: a deadline's, or a 📅 on a box not bound yet. It
    // keeps that day, so it never goes to Unplanned, and on that day it
    // needs no ⏳ of its own.
    var due = row.kind === "deadline" ? Qt.formatDate(new Date(row.deadline.due * 1000), "yyyy-MM-dd") : String(t.due || "").slice(0, 10)
    if (col === "none") return due !== "" ? { no: "a deadline keeps its day: its date changes on its line, or " + root.keyName("cardDue") + " on its card" }
                                          : { t: t, when: "", word: "no day" }
    if (col === "later") return { t: t, ask: true, word: "which day?" }
    if (due !== "" && col === due) return { t: t, when: "", word: "on its due day" }
    return { t: t, when: col, word: col === Qt.formatDate(new Date(), "yyyy-MM-dd") ? "do today" : "do " + root.dayWords(col),
             late: due !== "" && col > due, due: due }
  }
  // The move itself: its ⏳ written (drawn at once), its place in the day
  // kept, one step for Ctrl+Z. `at` is its place among the open cards of
  // `col`; `how` is "drag" or "key" (Shift held: one step for all of it).
  function moveCard(row, col, at, how) {
    var v = root.moveTarget(row, col)
    if (v.no !== undefined) { if (v.no !== "") root.showHint(v.no); return false }
    // The card's key orders its day; its line's key draws its ⏳ at once
    // (a deadline's card is its number, its line a box).
    var key = Next.keyOf(row), tkey = Next.keyOf({ kind: "task", task: v.t })
    if (v.ask) { root.askMoveDay(v.t); return true }
    var target = root.boardCols().find(function (c) { return c.id === col })
    var was = target ? target.keys.indexOf(key) : -1
    var keys = target ? target.keys.filter(function (k) { return k !== key }) : []
    if (at < 0 || at > keys.length) at = keys.length
    var changes = String(v.t.when || "") !== v.when
    if (!changes && was === at) return false
    keys.splice(at, 0, key)
    var grouped = how === "key" && root.carrying === key
    if (!grouped)
      root.rememberUndo({ move: { task: v.t, key: key, tkey: tkey, when: String(v.t.when || ""), order: root.dayOrder },
                          say: "moving “" + Say.taskTitle(v.t) + "”" })
    root.carrying = how === "key" ? key : ""
    if (target && col !== "later") {
      var o = Object.assign({}, root.dayOrder)
      o[col] = keys
      root.dayOrder = o
    }
    if (changes) {
      var m = Object.assign({}, root.movedWhen)
      m[tkey] = v.when
      root.movedWhen = m
      movedLetGo.restart()
      root.editTask(v.t, "when", v.when)
    }
    root.savePageState()
    var back = root.keyName("dashUndo") + (grouped ? " takes the whole carry back" : " takes it back")
    root.showHint((!changes ? "its place in " + (col === "none" ? "Unplanned" : root.dayWords(col)) + " is kept (not in the note)"
                  : v.word === "no day" ? "no day now" + (dash && !dash.boardRail && root.dashOrder === "board" ? ", in Unplanned (" + root.keyName("dashRail") + " shows it)" : "")
                  : v.word === "on its due day" ? "back on its due day, " + root.dayWords(col)
                  : v.word + (v.late ? ", after it is due " + root.dayWords(v.due) : ""))
                  + " · " + back)
    root.used("move", how + (changes ? "" : "-order"))
    return true
  }
  // Dropped past the week: which day, in the field `t` opens, the day after
  // the week offered (Enter takes it; words like "next friday" too).
  property bool dashWhenOffer: false
  function askMoveDay(t) {
    root.startDashWhen(t)
    var after = new Date(); after.setHours(0, 0, 0, 0); after.setDate(after.getDate() + 7)
    root.dashFieldStart = Qt.formatDate(after, "d MMM")
    root.dashWhenText = root.dashFieldStart
    root.dashWhenOffer = true
    root.showHint("which day? " + root.keyName("dashOpen") + " takes " + Qt.formatDate(after, "ddd d MMM") + " · words like “next friday” too · Esc puts it back")
  }
  // Shift and the arrows on the board: the card the cursor is on carried a
  // day earlier or later, or up and down its day.
  function carryKey(e) {
    if (root.dashOrder !== "board") return false
    var dx = Sc.hit(e, "dashFoldAll") ? -1 : Sc.hit(e, "dashUnfoldAll") ? 1 : 0
    var dy = Sc.hit(e, "dashCarryUp") ? -1 : Sc.hit(e, "dashCarryDown") ? 1 : 0
    if (dx === 0 && dy === 0) { root.carrying = ""; return false }
    var row = root.taskRows[root.taskFocus]
    if (!row || (row.kind !== "task" && row.kind !== "deadline") || row.nested) {
      root.showHint("Shift and the arrows carry a task; this is not one")
      return true
    }
    if (root.rowShut(row)) { root.showHint("a closed task stays where it was closed"); return true }
    var key = Next.keyOf(row), cols = root.boardCols()
    var col = cols.find(function (c) { return c.rows.indexOf(root.taskFocus) >= 0 })
    if (!col) return true
    var pos = col.keys.indexOf(key)
    if (dy !== 0) {
      if (col.id === "later") { root.showHint("after the week, tasks stay in date order"); return true }
      if (pos + dy < 0 || pos + dy >= col.keys.length) return true
      root.boardTakeOff(key)
      root.moveCard(row, col.id, pos + dy, "key")
      return true
    }
    var today = Qt.formatDate(new Date(), "yyyy-MM-dd"), to = ""
    var t = row.kind === "task" ? row.task : root.withMoves([root.lineTaskOf(row.deadline)].filter(Boolean))[0]
    if (col.id === "none") { if (dx < 0) return true; to = today }
    else {
      var base = col.id !== "later" ? col.id
        : String((t && t.when) || "").slice(0, 10) || (row.kind === "deadline" ? Qt.formatDate(new Date(row.deadline.due * 1000), "yyyy-MM-dd") : String((t && t.due) || "").slice(0, 10))
      var d = new Date(Say.taskMs({ when: base }))
      d.setDate(d.getDate() + dx)
      to = Qt.formatDate(d, "yyyy-MM-dd")
      if (to < today) to = "none"
    }
    root.boardTakeOff(key)
    root.moveCard(row, to, Math.max(0, pos), "key")
    return true
  }
  // The card about to move lifts off where it is, and flies to where the
  // move puts it (WeekBoard.qml), so the eye follows it.
  function boardTakeOff(key) {
    if (root.dashOrder === "board" && root.dashOpen && dash && dash.weekBoardRef) dash.weekBoardRef.takeOff(key)
  }

  // Every do-on day gone by, on the rows shown, to today, in one step that
  // one Ctrl+Z takes back (2026-12-09, for a week that got away). A
  // deadline's own date is not moved: it is the store's, changed on its line.
  function lateToToday() {
    var now = new Date(), today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    var iso = Qt.formatDate(now, "yyyy-MM-dd")
    var seen = {}, moved = []
    root.taskRows.forEach(function (r) {
      var t = r.kind === "task" ? r.task : r.kind === "deadline" ? root.lineTaskOf(r.deadline) : null
      if (!t || !t.when || t.done || t.cancelled || t.ghost || Say.taskMs({ when: t.when }) >= today) return
      var k = root.rowKey({ kind: "task", task: t })
      if (seen[k]) return
      seen[k] = true
      moved.push({ task: t, arg: t.when })
    })
    if (moved.length === 0) { root.showHint("nothing late to bring to today"); return }
    root.rememberUndo({ batch: moved, say: "bringing " + moved.length + (moved.length === 1 ? " task" : " tasks") + " to today" })
    moved.forEach(function (m) { root.editTask(m.task, "when", iso) })
    root.showHint(moved.length + (moved.length === 1 ? " late task is" : " late tasks are") + " on today now · "
      + root.keyName("dashUndo") + " takes them back")
    root.used("late-to-today", String(moved.length))
  }

  function commitDashWhen() {
    if (root.dashFieldKind === "add") { root.commitDashAdd(); return }
    if (root.dashFieldKind === "rename") { root.commitDashRename(); return }
    if (root.dashFieldKind === "due") { root.commitCardDue(); return }
    if (root.dashFieldKind === "under") { root.commitCardLine(); return }
    if (root.dashFieldKind === "link") { root.commitCardLink(); return }
    if (root.dashFieldKind === "grade") {
      var g = root.dashWhenFor
      var mark = root.dashWhenText.replace(/\s+/g, " ").trim()
      root.dashWhenFor = null
      root.dashWhenText = ""
      if (g && g.deadline && mark !== root.dashFieldStart) {
        root.rememberUndo({ regrade: g.deadline.id, arg: root.dashFieldStart, say: "the grade of “" + g.deadline.title + "”" })
        dl.grade(g.deadline.id, mark)
        root.used("grade")
      }
      return
    }
    var t = root.dashWhenFor
    var phrase = root.dashWhenText.trim()
    if (!t || phrase === "" || (phrase === root.dashFieldStart && !root.dashWhenOffer)) {
      // Emptied, on one with a day: the day stays — taking it off is its
      // own key, said here rather than done by an Enter in passing.
      if (t && phrase === "" && t.when) root.showHint("its day stays · " + root.keyName("dashNoDate") + " takes it off")
      root.dashWhenFor = null
      root.dashWhenText = ""
      return
    }
    var read = Dates.read(phrase, new Date())
    // Not a date: the field stays open with the words, and its preview
    // says so in place (the line under the list is the field's while it
    // is open).
    if (!read) { root.dashWhenError = "no date in “" + phrase + "”"; return }
    root.dashWhenFor = null
    root.dashWhenText = ""
    // A do-date is a day, not a moment: the time a deadline carries is the
    // hour something is owed, and a day you mean to work on it has none.
    var day = read.iso.split(" ")[0]
    root.rememberUndo({ field: "when", task: t, arg: t.when || "", say: "the day of “" + Say.taskTitle(t) + "”" })
    root.editTask(t, "when", day)
    root.showHint("do on " + Qt.formatDate(new Date(read.ms), "ddd d MMM") + " · " + root.keyName("dashUndo") + " takes it back")
    root.used("when")
  }

  // The one edit path. Today's note is live in the editor; any other day is
  // rewritten on disk, one line at a time, found by its words because the
  // note may have moved on since the list was read.
  function editTask(t, how, arg) {
    if (how === "undone" || how === "undrop")
      root.unmarkTicked([root.rowKey({ kind: "task", task: t })].concat(t.anchor > 0 ? ["d" + t.anchor] : []))
    if (t.date === svc.noteDate) {
      // By its tag when it has one: it survives any change of words or
      // state (a cancelled `[-]` line still holds it).
      var r = root.rowOfTask(t)
      if (!r) {
        root.showHint("“" + Say.taskTitle(t) + "” is not in the note as it was — nothing changed")
        Qt.callLater(root.refreshTasks)
        return
      }
      if (how === "remove") {
        // Only a line the agent wrote is ever removed (undoing its steps).
        editor.snapshot(true)
        root.quiet = true
        var end = Math.min(editor.text.length, r.start + r.raw.length + 1)
        editor.remove(r.start, end)
        root.quiet = false
        Qt.callLater(root.flush)
        Qt.callLater(root.refreshTasks)
        return
      }
      if (how === "tid") {
        // An internal id nobody typed: never a Ctrl+Z step, and flushed
        // right away so the task's space reads its new hash from disk.
        root.catchUp(r, root.applyEdit(r.raw, how, arg))
        root.flush()
      } else {
        root.writeLine(r, root.applyEdit(r.raw, how, arg))
      }
      Qt.callLater(root.refreshTasks)
      if (t.anchor > 0) root.scheduleCheck()
      return
    }
    editFile.add(t, how, arg)
  }

  // The facts the page may change on a line, and nothing else on it
  // (principle 2: never the words).
  function applyEdit(line, how, arg) {
    if (how === "drop") return Task.setField(Task.setField(Task.setState(line, "-"), "✅", ""), "❌", Qt.formatDate(new Date(), "yyyy-MM-dd"))
    if (how === "undrop") return Task.setField(Task.setState(line, " "), "❌", "")
    if (how === "prio") return Task.setPriority(line, arg)
    if (how === "when") return Task.setField(line, "⏳", arg)
    if (how === "due") return Task.setField(line, "📅", arg)
    if (how === "state") return Task.setState(line, arg)
    if (how === "done") return Task.setField(Task.setField(Task.setState(line, "x"), "❌", ""), "✅", Qt.formatDate(new Date(), "yyyy-MM-dd"))
    if (how === "undone") return Task.setField(Task.setState(line, " "), "✅", "")
    if (how === "rename") return Task.setWords(line, arg)
    if (how === "ticked") return Bound.ticked(line, arg, Qt.formatDate(new Date(), "yyyy-MM-dd"))
    if (how === "tid") return Task.withTaskId(line, arg)
    // Steps under a box: new boxes, one level in.
    if (how === "steps") return line + arg.map(function (x) { return "\n" + root.leadOf(line) + "  - [ ] " + x }).join("")
    return line
  }

  // Every key the dashboard takes, in one function so it can be driven
  // without a keyboard (tests/page/run.py).
  function dashKey(e) {
    var k = e.key
    if (root.dashWhenFor) {
      if (k === Qt.Key_Escape) { root.dashWhenFor = null; root.dashWhenText = ""; return true }
      if (k === Qt.Key_Return || k === Qt.Key_Enter) { root.commitDashWhen(); return true }
      return false
    }
    // Words selected in an answer beside the dashboard: Ctrl+C copies them
    // (2026-11-25, the mouse pass). Ctrl+R stays the dashboard's own plan.
    if (root.copyChatSelection(e, null)) return true
    if (root.stripAt >= 0) return root.stripKey(e)
    if (Sc.hit(e, "menu")) { root.menuKey(); return true }
    if (root.askPeek && Sc.hit(e, "dashBack")) { root.askPeek = false; return true }
    if (root.dashOrder === "board" && root.isAsk(root.taskRows[root.taskFocus]) && Sc.hit(e, "dashFollow")) {
      root.askPeek = !root.askPeek
      return true
    }
    // Esc backs out one step, as in the files and the PDF: the words
    // typed first, then the dashboard itself (the courses picked are kept
    // on purpose, and 0 shows all).
    if (Sc.hit(e, "dashBack")) {
      if (root.dashQuery !== "") { root.dashQuery = ""; root.showHint("search cleared · " + root.keyName("dashBack") + " again goes back to the note") }
      else root.toggleDash()
      return true
    }
    if (Sc.hit(e, "dashSearch")) { root.enterStrip(0); return true }
    if (Sc.hit(e, "dashCheckin")) { root.openCheckin(true); return true }
    if (Sc.hit(e, "dashStrip")) { root.enterStrip(root.lensChip()); return true }
    if (Sc.hit(e, "dashCourse")) { root.lensDigit(e); return true }
    if (Sc.hit(e, "dashAll")) { root.setLens([]); root.dashQuery = ""; return true }
    if (Sc.hit(e, "dashWeek")) { root.setOrder("week"); return true }
    if (Sc.hit(e, "dashBoard")) { root.setOrder("board"); return true }
    if (Sc.hit(e, "dashOrder")) { root.cycleOrder(); return true }
    if (Sc.hit(e, "dashRail") && root.jumpBand("none")) return true
    if (Sc.hit(e, "dashAfter") && root.jumpBand("later")) return true
    if (Sc.hit(e, "dayPrev")) { root.stepDay(-1); return true }
    if (Sc.hit(e, "dayNext")) { root.stepDay(1); return true }
    if (root.carryKey(e)) return true
    if (root.weekKey(e)) return true
    if (Sc.hit(e, "dashUp")) {
      // Up from the first row: onto the strip, on the course shown.
      var was = root.taskFocus
      root.moveTaskFocus(-1)
      if (root.taskFocus === was) root.enterStrip(root.lensChip())
      return true
    }
    if (Sc.hit(e, "dashDown")) { root.moveTaskFocus(1); return true }
    if (Sc.hit(e, "dashFold")) { root.foldLeft(); return true }
    if (Sc.hit(e, "dashUnfold")) { root.foldRight(); return true }
    if (Sc.hit(e, "dashFoldAll")) { root.foldAll(false); return true }
    if (Sc.hit(e, "dashUnfoldAll")) { root.foldAll(true); return true }
    if (Sc.hit(e, "dashFirst")) {
      if (root.dashOrder === "board") {
        var fc = root.weekColumns().filter(function (x) { return x.length > 0 })[0]
        if (fc) root.taskFocus = fc[0]
      } else { root.taskFocus = 0; root.moveTaskFocus(0) }
      return true
    }
    if (Sc.hit(e, "dashLast")) {
      if (root.dashOrder === "board") {
        var nonEmpty = root.weekColumns().filter(function (x) { return x.length > 0 })
        if (nonEmpty.length > 0) { var lc = nonEmpty[nonEmpty.length - 1]; root.taskFocus = lc[lc.length - 1] }
      } else { root.taskFocus = root.taskRows.length; root.moveTaskFocus(-1) }
      return true
    }
    if (Sc.hit(e, "dashPageUp")) { dash.pageStep(-1); return true }
    if (Sc.hit(e, "dashPageDown")) { dash.pageStep(1); return true }
    // Enter goes to it, everywhere in the page; Ctrl+Enter is the act that
    // settles it. Decided 2026-10-15, and it ends Enter meaning "done" in
    // the deadline popup and "go to it" here.
    if (Sc.hit(e, "dashDone")) { root.tickFocused(); return true }
    if (Sc.hit(e, "dashLine")) { root.activateTask(); return true }
    if (Sc.hit(e, "dashOpen")) { root.openFocused(); return true }
    if (Sc.hit(e, "dashFollow")) { root.followRowLink(); return true }
    if (Sc.hit(e, "dashDrop")) { root.dropFocused(); return true }
    if (Sc.hit(e, "dashUndo")) { root.untickLast(); return true }
    if (Sc.hit(e, "dashPriority")) { root.cyclePriorityFocused(); return true }
    if (Sc.hit(e, "dashWhen")) { root.startDashWhen(); return true }
    if (Sc.hit(e, "dashNoDate")) { root.noDateFocused(); return true }
    if (Sc.hit(e, "dashAdd")) { root.startDashAdd(); return true }
    if (Sc.hit(e, "dashLateToday")) { root.lateToToday(); return true }
    if (Sc.hit(e, "dashRename")) { root.startDashRename(); return true }
    if (Sc.hit(e, "dashShelve")) { root.shelveFocused(); return true }
    if (Sc.hit(e, "dashKeep")) { root.keepFocused(); return true }
    if (Sc.hit(e, "dashGrade")) { root.startDashGrade(); return true }
    if (Sc.hit(e, "dashPlan")) { root.runPlan(true); return true }
    if (Sc.hit(e, "dashTalk")) { root.talkFocused(true); return true }
    if (Sc.hit(e, "dashExport")) { root.exportFocused(); return true }
    if (Sc.hit(e, "dashNextAsk")) { root.focusAsk(1); return true }
    if (Sc.hit(e, "dashPrevAsk")) { root.focusAsk(-1); return true }
    if (Sc.hit(e, "keysHere")) { root.toggleKeys(); return true }
    return false
  }

  // ------------------------------------------------- the course strip

  function setLens(tags, pinned) {
    root.dashLens = tags
    root.stripPinned = !!pinned && tags.length > 0
    root.savePageState()
    root.taskFocus = 0
    root.moveTaskFocus(0)
  }
  function cycleOrder() {
    root.setOrder(root.dashOrders[(root.dashOrders.indexOf(root.dashOrder) + 1) % root.dashOrders.length])
  }
  function setOrder(order) {
    root.dashOrder = order
    root.savePageState()
    root.taskFocus = 0
    root.moveTaskFocus(0)
    root.used("dash-order", root.dashOrder)
  }
  // The chip of the course shown, when one is; else All.
  function lensChip() {
    if (root.dashLens.length === 0) return 1
    for (var i = 0; i < root.stripChips.length; i++) if (root.stripChips[i].tag === root.dashLens[0]) return i + 2
    return 1
  }
  function enterStrip(at) {
    root.stripAt = Math.max(0, Math.min(root.stripEnd, at))
    root.stripOpen = false
    root.stripCameWith = root.dashLens.slice()
    root.used("strip", at === 0 ? "search" : "chips")
  }
  // The courses shown when the strip was climbed onto: ⌕ and the order
  // show them again, so walking across the chips to reach either no longer
  // leaves the last chip passed as the lens (2026-11-27: #thesis, then ←
  // to ⌕, searched All).
  property var stripCameWith: []
  function leaveStrip() {
    root.stripAt = -1
    root.stripOpen = false
    root.stripPinned = false
    root.taskFocus = 0
    root.moveTaskFocus(0)
  }
  // 1–9: the strip's first course, second…; on the strip, its cursor goes
  // there too.
  function lensDigit(e) {
    var n = Sc.digitOf(e)
    var chip = root.stripChips[n - 1]
    if (!chip) { root.showHint("the strip has " + root.stripChips.length + " courses"); return }
    root.setLens([chip.tag])
    if (root.stripOpen) root.stripPick = n
    else if (root.stripAt >= 0) root.stripAt = n + 1
  }
  // Where the strip's cursor is, as the list would show it: All, or a
  // course's chip, picks; ⌕ and the order leave the lens as it is.
  function stripMoved() {
    if (root.stripPinned) return
    if (root.stripAt === 1) root.setLens([])
    else if (root.stripAt >= 2 && root.stripAt < root.stripEnd) root.setLens([root.stripChips[root.stripAt - 2].tag])
    else if (String(root.dashLens) !== String(root.stripCameWith)) root.setLens(root.stripCameWith.slice())
  }
  function toggleLens(tag) {
    var on = root.dashLens.indexOf(tag) >= 0
    root.setLens(on ? root.dashLens.filter(function (t) { return t !== tag }) : root.dashLens.concat([tag]), true)
  }
  // What a key types into ⌕, the sidebar's find or a paper's list: what
  // it prints (an emoji whole), with no Ctrl or Alt. These read keys, not
  // an input method, so a dead key (´ ` ^ ~ ¨ ¸ …) is kept here and put on
  // the next letter, as a text field would: "Álgebra" lost its Á
  // (2026-12-09, the review).
  property string deadMark: ""
  readonly property var deadMarks: {
    var m = {}
    m[Qt.Key_Dead_Grave] = "\u0300"; m[Qt.Key_Dead_Acute] = "\u0301"; m[Qt.Key_Dead_Circumflex] = "\u0302"
    m[Qt.Key_Dead_Tilde] = "\u0303"; m[Qt.Key_Dead_Macron] = "\u0304"; m[Qt.Key_Dead_Breve] = "\u0306"
    m[Qt.Key_Dead_Abovedot] = "\u0307"; m[Qt.Key_Dead_Diaeresis] = "\u0308"; m[Qt.Key_Dead_Abovering] = "\u030a"
    m[Qt.Key_Dead_Doubleacute] = "\u030b"; m[Qt.Key_Dead_Caron] = "\u030c"; m[Qt.Key_Dead_Cedilla] = "\u0327"
    m[Qt.Key_Dead_Ogonek] = "\u0328"
    return m
  }
  function typedChar(e) {
    if (Sc.lone[e.key]) return ""            // Shift on its way to the letter keeps the accent
    var mark = root.deadMark
    root.deadMark = ""
    if (root.deadMarks[e.key] !== undefined && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
      root.deadMark = root.deadMarks[e.key]
      return ""
    }
    if (!root.typing(e)) return ""
    var t = e.text || ""
    if (t === "" || t < " " || t === "\u007f") return ""
    var c = mark !== "" ? (t + mark).normalize("NFC") : t
    return c.length === t.length ? c : t
  }
  // A string less its last character, an emoji whole.
  function lessOne(s) { return s.replace(/(?:[\uD800-\uDBFF][\uDC00-\uDFFF]|[\s\S])$/, "") }
  // A key that types (2026-11-25): no Ctrl, Alt or Super — or Ctrl and Alt
  // together with a letter to show, which is AltGr on a Windows keyboard
  // (@, \, [, { on a German one; measured on the ThinkPad), and on a Mac
  // Option with one (2026-11-29). The page's own Ctrl+Alt keys
  // (Ctrl+Alt+P) are read before anything types (Sc.types).
  function typing(e) { return Sc.types(e) }
  // ⌕'s line of text (Dashboard.qml, 2026-11-13): what it holds is shown
  // at once, and the list narrowed to it a moment later, so the frame with
  // the letter is drawn before the list is worked out — the first letter
  // waited on the whole list to be narrowed before it was seen. Letters
  // typed quicker than that are taken together.
  property bool dashSearchPending: false
  property string dashSearchTyped: ""
  // After the frame that shows the letter (the timer only in case no frame
  // comes, the window hidden): a fixed delay was sometimes shorter than the
  // wait for the next frame, and the letter waited on the list again.
  Timer { id: dashSearchApply; interval: 60; onTriggered: root.applyDashSearch() }
  // A frame synchronised since the letter came holds it; once that one is
  // on screen, the list.
  property bool dashSearchSynced: false
  Connections {
    target: root.Window.window
    enabled: root.dashSearchPending
    function onAfterSynchronizing() { root.dashSearchSynced = true }
    function onFrameSwapped() { if (root.dashSearchSynced) Qt.callLater(root.applyDashSearch) }
  }
  function dashSearchEdited(text) {
    root.dashSearchTyped = text
    if (!root.dashSearchPending) root.dashSearchSynced = false
    root.dashSearchPending = true
    if (!dashSearchApply.running) dashSearchApply.start()
  }
  function applyDashSearch() {
    if (!root.dashSearchPending) return
    dashSearchApply.stop()
    root.dashSearchPending = false
    if (root.dashQuery === root.dashSearchTyped) return
    root.dashQuery = root.dashSearchTyped
    root.taskFocus = 0
    root.moveTaskFocus(0)
  }
  // A key in ⌕'s line before the line has it: the page's own keys, and the
  // strip's — Esc clears, then gives the list back; ↓ or Enter goes down
  // to the list; → past the last letter goes on to All. True when taken.
  function dashSearchKey(e, field) {
    if (root.anywhereKey(e)) return true
    var k = e.key, plain = !(e.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
    if (Sc.hit(e, "stripClear")) {
      root.applyDashSearch()
      if (root.dashQuery !== "") root.dashQuery = ""
      else root.leaveStrip()
      return true
    }
    if (k === Qt.Key_Down || k === Qt.Key_Return || k === Qt.Key_Enter) { root.applyDashSearch(); root.leaveStrip(); return true }
    if (k === Qt.Key_Right && plain && field.selectedText === "" && field.cursorPosition === field.text.length) {
      root.applyDashSearch()
      root.stripAt = 1
      root.stripMoved()
      return true
    }
    return false
  }
  function typeInto(e) {
    // Cmd+Backspace on a Mac: the whole line, as in every Mac text.
    if (Sc.onMac && e.key === Qt.Key_Backspace && (e.modifiers & Qt.ControlModifier) && !(e.modifiers & Qt.AltModifier)) {
      root.dashQuery = ""
      return true
    }
    // Ctrl+Backspace takes the word before the cursor, as in the note
    // (2026-11-13: it took a letter, so a search went letter by letter).
    if (e.key === Qt.Key_Backspace && (e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
      root.dashQuery = root.dashQuery.replace(/\S+\s*$|\s+$/, "")
      return true
    }
    if (e.key === Qt.Key_Backspace) { root.dashQuery = root.lessOne(root.dashQuery); return true }
    var t = root.typedChar(e)
    if (t === "") return false
    root.dashQuery += t
    root.taskFocus = 0
    root.moveTaskFocus(0)
    return true
  }

  // The strip's keys, folded and unfolded. Everything else waits: the
  // list's own keys (Space, T, Del…) are not for a row nobody is on.
  function stripKey(e) {
    if (root.stripOpen) return root.unfoldedKey(e)
    var at = root.stripAt
    if (at === 0) {
      if (Sc.hit(e, "stripClear")) { if (root.dashQuery !== "") root.dashQuery = ""; else root.leaveStrip(); return true }
      if (Sc.hit(e, "stripUnfold") || Sc.hit(e, "stripDown")) { root.leaveStrip(); return true }
      if (Sc.hit(e, "stripNext")) { root.stripAt = 1; root.stripMoved(); return true }
      if (root.typeInto(e)) return true
      return true
    }
    if (Sc.hit(e, "keysHere")) { root.toggleKeys(); return true }
    if (Sc.hit(e, "stripPrev")) { root.stripAt = Math.max(0, at - 1); root.stripMoved(); return true }
    if (Sc.hit(e, "stripNext")) { root.stripAt = Math.min(root.stripEnd, at + 1); root.stripMoved(); return true }
    if (Sc.hit(e, "stripDown")) { root.leaveStrip(); return true }
    if (Sc.hit(e, "stripAdd")) {
      if (at === 1) root.setLens([])
      else if (at === root.stripEnd) root.cycleOrder()
      else {
        // The course shown already: Space keeps it, and the next adds.
        var tag = root.stripChips[at - 2].tag
        if (!root.stripPinned && root.dashLens.length === 1 && root.dashLens[0] === tag) root.stripPinned = true
        else root.toggleLens(tag)
      }
      return true
    }
    if (Sc.hit(e, "stripUnfold")) {
      root.stripOpen = true
      root.stripPick = at === root.stripEnd ? root.stripChips.length + 1 + root.dashOrders.indexOf(root.dashOrder)
        : at >= 2 ? at - 1 : 1
      root.used("strip", "unfold")
      return true
    }
    if (Sc.hit(e, "stripClear")) {
      if (root.dashQuery !== "") root.dashQuery = ""
      else if (root.dashLens.length > 0) { root.setLens([]); root.stripAt = 1 }
      else root.leaveStrip()
      return true
    }
    if (Sc.hit(e, "dashSearch")) { root.stripAt = 0; return true }
    if (Sc.hit(e, "dashCourse")) { root.lensDigit(e); return true }
    if (Sc.hit(e, "dashAll")) { root.setLens([]); root.stripAt = 1; return true }
    if (Sc.hit(e, "dashWeek")) { root.setOrder("week"); return true }
    if (Sc.hit(e, "dashBoard")) { root.setOrder("board"); return true }
    if (Sc.hit(e, "dashOrder")) { root.cycleOrder(); return true }
    return true
  }

  // Unfolded: ⌕ at the top, a row per course, the three orders. Typing
  // anywhere in it goes into ⌕.
  function unfoldedKey(e) {
    var n = root.stripChips.length, last = n + root.dashOrders.length
    var p = root.stripPick
    if (Sc.hit(e, "stripClear")) { root.stripOpen = false; return true }
    // W, B, O, as their rows say beside them: pick the view, the cursor with it.
    if (p > 0 && Sc.hit(e, "dashWeek")) { root.setOrder("week"); root.stripPick = n + 1 + root.dashOrders.indexOf(root.dashOrder); return true }
    if (p > 0 && Sc.hit(e, "dashBoard")) { root.setOrder("board"); root.stripPick = n + 1 + root.dashOrders.indexOf(root.dashOrder); return true }
    if (p > 0 && Sc.hit(e, "dashOrder")) { root.cycleOrder(); root.stripPick = n + 1 + root.dashOrders.indexOf(root.dashOrder); return true }
    if (Sc.hit(e, "stripUp")) { root.stripPick = Math.max(0, p - 1); return true }
    if (Sc.hit(e, "stripDown")) { root.stripPick = Math.min(last, p + 1); return true }
    if (p > 0 && Sc.hit(e, "dashCourse")) { root.lensDigit(e); return true }
    if (p > 0 && Sc.hit(e, "dashAll")) { root.setLens([]); return true }
    var add = Sc.hit(e, "stripAdd"), only = !add && Sc.hit(e, "stripUnfold")
    if ((add || only) && p >= 1 && p <= n) {
      var tag = root.stripChips[p - 1].tag
      if (add) root.toggleLens(tag)
      else { root.setLens([tag]); root.stripOpen = false; root.stripAt = p + 1 }
      return true
    }
    if ((add || only) && p > n) {
      root.setOrder(root.dashOrders[p - n - 1])
      if (only) root.stripOpen = false
      return true
    }
    if (only && p === 0) { root.stripOpen = false; root.leaveStrip(); return true }
    // Typing goes into ⌕ itself, folded, its line of text with every key a
    // line has (2026-11-27: unfolded, it was letters drawn, and Backspace
    // stopped once the cursor was on a course).
    var ch = root.typedChar(e)
    if (ch !== "" || (p === 0 && e.key === Qt.Key_Backspace)) {
      root.stripOpen = false
      root.stripAt = 0
      if (ch !== "") root.dashQuery += ch
      else root.dashQuery = root.lessOne(root.dashQuery)
      return true
    }
    return true
  }
  // A press outside the strip unfolded folds it, as Esc does.
  function foldStrip() { if (root.stripOpen) root.stripOpen = false }

  // A chip clicked: the strip's cursor there, and what it picks.
  // A course clicked is shown alone, and the keys go back to the list
  // (2026-11-27: they stayed on the strip, where the list's keys did
  // nothing, and with a course kept by Space a click picked nothing at
  // all). All shows everything, the words typed too.
  function clickChip(at) {
    dash.dashKeysRef.forceActiveFocus()
    if (at === root.stripEnd) { root.cycleOrder(); return }
    if (at === 0) { root.enterStrip(0); return }
    if (at === 1) { root.dashQuery = ""; root.setLens([]) }
    else if (at >= 2 && at < root.stripEnd) root.setLens([root.stripChips[at - 2].tag])
    root.stripAt = -1
    root.stripOpen = false
    root.stripPinned = false
  }

  // The next thing the agent asks of you, past the cursor and round again:
  // processing the queue without walking to it (2026-10-23).
  function focusAsk(dir) {
    var rows = root.taskRows
    for (var n = 1; n <= rows.length; n++) {
      var i = ((root.taskFocus + dir * n) % rows.length + rows.length) % rows.length
      var k = rows[i].kind
      if (k !== "proposal" && k !== "question" && k !== "told") continue
      if (root.dashOrder === "board") {
        var cols = root.weekColumns()
        var shown = cols.some(function (c) { return c.indexOf(i) >= 0 })
        if (!shown) {
          var band = ""
          for (var b = i - 1; b >= 0; b--) {
            if (rows[b].kind === "band") { band = String(rows[b].id); break }
            if (rows[b].kind === "head") { band = "head"; break }
          }
          // Under From the agent: in the rail on the board (2026-12-09).
          if ((band === "none" || band === "head") && dash && !dash.boardRail) root.toggleRail(true)
          else if (band === "") {
            root.dashOrder = "week"
            root.savePageState()
            root.showHint("week view: this item is under From the agent")
          }
        }
      }
      root.taskFocus = i
      return
    }
    root.showHint(root.planning ? "nothing from the agent yet — it is planning" : "nothing from the agent to settle")
  }

  function tickFocused() {
    var row = root.taskRows[root.taskFocus]
    if (row && (row.kind === "proposal" || row.kind === "question" || row.kind === "told")) {
      if (row.item.kind !== "file") root.rememberSettled(row.item, row.kind === "told" ? "let stand" : row.kind === "question" ? "answered" : "accepted")
      root.acceptPlanned(row)
      return
    }
    if (row && row.kind === "task") root.tickTask(row.task)
    if (row && row.kind === "deadline") {
      var d = row.deadline
      // Space again while its tick is still being drawn: not done after
      // all (2026-11-27: the second press ticked it a second time, from
      // the list as it was before the first).
      if (root.tickPending[d.id]) { root.cancelPendingTick(d.id); root.dropUndo(function (u) { return u.deadline === d.id }); return }
      if (root.doneNow["d" + d.id]) {
        root.unmarkTicked(["d" + d.id])
        dl.reopen(d.id)
        root.tickBoundLine(d.id, false)
        return
      }
      if (d.status === "open") {
        // The store written once the tick has been seen: its change would
        // rebuild the list mid-tick. Kept for Ctrl+Z at once, so a Ctrl+Z
        // meanwhile takes back this tick, not the one before it.
        root.markTicked(root.rowKey(row))
        root.closeFromHere(root.rowKey(row))
        var p = Object.assign({}, root.tickPending)
        p[d.id] = true
        root.tickPending = p
        root.rememberUndo({ deadline: d.id, say: "ticking “" + d.title + "”" })
        root.afterTick = root.afterTick.concat([function () {
          if (!root.tickPending[d.id]) return
          root.cancelPendingTick(d.id, true)
          root.tickDeadline(d, true)
        }])
        tickSettle.restart()
      } else {
        root.tickDeadline(d)
      }
    }
  }
  property var tickPending: ({})   // a deadline's id -> true while its tick is drawn and the store not yet written
  // A tick not yet written, let go (`kept`: written now, so the row stays done).
  function cancelPendingTick(id, kept) {
    var p = Object.assign({}, root.tickPending)
    delete p[id]
    root.tickPending = p
    if (kept) return
    var d = Object.assign({}, root.doneNow)
    delete d["d" + id]
    root.doneNow = d
    if (root.justTicked === "d" + id) root.justTicked = ""
  }
  // The newest change kept for Ctrl+Z that `match`es, taken out.
  function dropUndo(match) {
    for (var i = root.tickHistory.length - 1; i >= 0; i--) {
      if (!match(root.tickHistory[i])) continue
      root.tickHistory = root.tickHistory.slice(0, i).concat(root.tickHistory.slice(i + 1))
      return
    }
  }

  // Done, or open again: from the dashboard and the sidebar's list alike,
  // the line that stands for it ticked to match (`kept`: Ctrl+Z has it
  // already).
  function tickDeadline(d, kept) {
    if (d.status === "open" && (kept || !root.doneNow["d" + d.id])) {
      if (!kept) root.markTicked("d" + d.id)
      dl.markDone(d.id)
      if (!kept) root.rememberUndo({ deadline: d.id, say: "ticking “" + d.title + "”" })
      root.tickBoundLine(d.id, true)
    } else {
      root.unmarkTicked(["d" + d.id])
      dl.reopen(d.id)
      root.tickBoundLine(d.id, false)
    }
  }

  // A deadline's line in the sheet, ticked or unticked to match (lines in
  // other notes catch up when those are opened).
  function deadlineRowText(d) {
    var at = new Date(d.due * 1000)
    var when = Qt.formatDateTime(at, "ddd d MMM") + (at.getHours() === 23 && at.getMinutes() === 59 ? "" : " " + Qt.formatTime(at, "HH:mm"))
    return (d.status === "open" ? "○ " : "✓ ") + d.title + "   " + when + (d.project ? " · " + d.project : "")
  }

  function deadlineColor(d) {
    if (d.status !== "open") return root.dim
    return d.due * 1000 < Date.now() ? root.urgent : root.foreground
  }

  // With the day it was done, or without it, as every tick in the page.
  // A line in another day's note is written there now, as a box's tick
  // from the dashboard is (editFile): until 2026-12-02 it waited for the
  // next check, minutes away, and the box's card, read from the task list,
  // said open all that time while its row said done.
  function tickBoundLine(id, done) {
    var r = root.rowByDeadline(id)
    if (r) { root.writeLine(r, Bound.ticked(r.raw, done, Qt.formatDate(new Date(), "yyyy-MM-dd"))); return }
    var t = root.taskOfAnchor(id)
    if (t && t.file && t.date !== svc.noteDate && !!t.done !== done) editFile.add(t, "ticked", done)
  }

  // A deadline no line stands for gets one in today's note, where a step's
  // would go (Bound.placeAt).
  property var pendingWrite: null
  function writeIntoToday(d) {
    root.pendingWrite = d
    root.toNote()
    if (svc.isToday && svc.ready) root.doPendingWrite()
    else root.openNote(svc.todayStamp())
  }

  function doPendingWrite() {
    var d = root.pendingWrite
    if (!d || !svc.isToday || !svc.ready) return
    root.pendingWrite = null
    // Never written until now: the agent's, which the check is told (it
    // writes that down only if it ran while the deadline waited).
    root.wroteIn = root.wroteIn.concat([String(d.id)])
    // Where a step's line goes, not at the end: the end of a note is inside
    // its last section, which then claims the line (2026-11-03).
    root.placeLine(Bound.lineFor(d), d.project)
    root.bound = Bound.anchors(editor.text)
    Qt.callLater(root.flush)
    dl.set(d.id, ["--link", Bound.link(svc.noteDate, d.id)])
    root.pendingGoto = d.id
    root.landOnGoto()
  }

  // Enter: to the task's own line, on any day — its note opens and the
  // cursor lands at the end of its words. (Until 2026-10-17 another day only
  // unfolded a preview, so a task written on an earlier day could not be
  // reached; see docs/tasks.md.)
  // The note under a PDF is still the one loaded: openNote puts it back in
  // the middle (2026-11-28, the sidebar pass: the cursor moved in the
  // hidden note and the PDF kept the keys).
  function goToTask(t) {
    root.pendingTask = { text: t.text, line: t.line }
    var here = t.date === svc.noteDate && svc.ready
    // On this same day too: Ctrl+[ comes back from its line (openNote
    // keeps the step only when the day changes).
    if (here) root.remember()
    root.openNote(t.date)
    root.toNote()
    if (here) root.landOnTask()
  }

  function landOnTask() {
    var p = root.pendingTask
    if (!p || !svc.ready) return
    root.pendingTask = null
    var r = root.rowByWords(p.text, p.line)
    if (r) editor.setCursor(r.start + r.raw.length, true)
  }

  // The one way a line is found again, here and in every other note: by its
  // words, whatever facts it now carries (Task.sameWords) — where it was,
  // else wherever it is now.
  function rowByWords(text, hint) {
    var rows = editor.rows
    if (hint >= 0 && hint < rows.length && Task.sameWords(rows[hint].raw, text)) return rows[hint]
    for (var i = 0; i < rows.length; i++) if (Task.sameWords(rows[i].raw, text)) return rows[i]
    return null
  }

  function untickLast() {
    if (root.tickHistory.length === 0) { root.showHint("nothing to take back here"); return }
    var t = root.tickHistory[root.tickHistory.length - 1]
    root.tickHistory = root.tickHistory.slice(0, -1)
    var said = "took back " + (t.say || "the last tick")
    if (t.settled) {
      root.showHint(t.say + " stays: it cannot be taken back here · " + root.keyName("dashUndo") + " again for what came before")
      return
    }
    root.showHint(said)
    if (t.deadline) {
      if (root.tickPending[t.deadline]) { root.cancelPendingTick(t.deadline); return }
      root.unmarkTicked(["d" + t.deadline]); dl.reopen(t.deadline); root.tickBoundLine(t.deadline, false); return
    }
    if (t.drop) { root.editTask(t.drop, "undrop", ""); return }
    if (t.uncancel) { root.unmarkTicked(["d" + t.uncancel]); dl.reopen(t.uncancel); return }
    if (t.unfile) { root.unfile(t.unfile); return }
    if (t.box) { root.touchBox(t.box, t.how); return }
    if (t.field) { root.editTask(t.task, t.field, t.arg); return }
    if (t.batch) { t.batch.forEach(function (b) { root.editTask(b.task, "when", b.arg) }); return }
    if (t.move) {
      // Back where it was: its day, drawn at once, and the day's order.
      var mv = root.taskRows.map(function (r) { return r.kind === "task" ? r.task : r.kind === "deadline" ? root.lineTaskOf(r.deadline) : null })
        .find(function (x) { return x && Next.keyOf({ kind: "task", task: x }) === t.move.tkey })
      root.boardTakeOff(t.move.key)
      if (!mv || String(mv.when || "") !== t.move.when) {
        var m = Object.assign({}, root.movedWhen)
        m[t.move.tkey] = t.move.when
        root.movedWhen = m
        movedLetGo.restart()
        root.editTask(t.move.task, "when", t.move.when)
      }
      root.dayOrder = t.move.order
      root.carrying = ""
      root.savePageState()
      return
    }
    if (t.retitle) { dl.set(t.retitle, ["--title", t.arg]); return }
    if (t.regrade) { dl.grade(t.regrade, t.arg); return }
    if (t.shelfRestore) { root.restoreRemovedDoc(t.shelfRestore); return }
    if (t.archive) {
      var pr = root.allProjects.find(function (p) { return p.tag === t.archive })
      if (pr) root.setArchived(pr, t.was, true)
      root.archiveUndoHint = ""
      return
    }
    root.editTask(t.tick || t, "undone", "")
  }
  // A document filed — from its row, or asked for in a chat — moved back
  // where it came from by the runner; it is not proposed again.
  property var unfiled: ({})
  function unfile(id) {
    if (root.unfiled[id]) return
    var u = Object.assign({}, root.unfiled)
    u[id] = true
    root.unfiled = u
    root.proposalQueue = root.proposalQueue.concat([[svc.runner, "proposal", "undo", "--id", String(id)]])
    root.nextProposal()
    root.used("proposal", "unfile")
    root.showHint("put back where it was")
    Qt.callLater(root.refreshProjects)
  }

  // Tick in the original note, through the one edit path, with the day it
  // was done (`✅`, as Obsidian Tasks writes it; the note draws it quietly),
  // which is how a box done today stays in the dashboard until tomorrow.
  // Ticked again: open again, the day taken off.
  function tickTask(t) {
    var key = root.rowKey({ kind: "task", task: t })
    // As its line is now, when the note is the open one: the list can be a
    // read behind it (2026-12-07: a drop taken back with Ctrl+Z, then Space
    // before the list was read again, "brought back" a box already open and
    // ticked nothing; Ctrl+Z after it took back the step before; Windows
    // CI, where a read is slow, most runs).
    var line = t.date === svc.noteDate ? root.rowOfTask(t) : null
    var box = line ? Task.parse(line.raw) : null
    var cancelled = box ? box.cancelled : t.cancelled
    var done = box ? box.done : t.done
    // Dropped: Space brings it back, open, rather than ticking what was
    // decided against.
    if (cancelled) { root.editTask(t, "undrop", ""); root.showHint("back: open again"); return }
    // Done, or ticked a moment ago and the list not read again yet (Space
    // twice, quickly: the second is "not done").
    if (done || root.doneNow[key]) {
      if (root.doneNow[key]) {
        var d = Object.assign({}, root.doneNow)
        delete d[key]
        root.doneNow = d
        if (root.justTicked === key) root.justTicked = ""
        root.dropUndo(function (u) { return u.tick && root.rowKey({ kind: "task", task: u.tick }) === key })
      }
      root.editTask(t, "undone", "")
      return
    }
    root.markTicked(key)
    root.closeFromHere(key)
    root.rememberUndo({ tick: t, say: "ticking “" + Say.taskTitle(t) + "”" })
    root.editTask(t, "done", "")
    root.used("tick")
  }

  // ------------------------------------------------------------ deadlines

  property var bound: ({})          // id -> { line, checked }: bound lines as last seen
  property bool quiet: false        // the page is writing (binding, catching up): not the student
  property var declined: ({})       // raw lines whose date stays words (Backspace, Ctrl+D, Ctrl+Z)
  property var autoBound: null      // { id, raw, made }: the line the page just bound as it was left
  // Deadlines whose lines an edit in the page took away: only these can
  // Ctrl+Z bring back. A line gone in Obsidian, or in a note not open here,
  // is said without that promise.
  property var goneHere: ({})
  property var unmade: []           // deadlines the page made for a line and took back (Ctrl+Z, the line gone)
  property int lastLine: -1
  property bool reconcilePending: false
  property var pendingAccept: null  // { hash, index }: an agent proposal accepted, its line to bind
  property var whenFor: null        // the line Ctrl+D is asking "when?" about: { raw, id }

  function rowByRaw(raw, kindOk) {
    var rows = editor.rows
    for (var i = 0; i < rows.length; i++) if (rows[i].raw === raw) return rows[i]
    return null
  }

  function rowByDeadline(id) {
    var rows = editor.rows
    for (var i = 0; i < rows.length; i++) if (rows[i].deadline === id) return rows[i]
    return null
  }

  // Replace a whole line as the page, not the student, because they asked
  // (a binding, a tick or a date from the dashboard): an undo step of its
  // own, so Ctrl+Z takes it back alone, never together with the edit
  // before or after it — an undo that silently unbinds a line cancels its
  // deadline (docs/tasks.md).
  function writeLine(r, raw) {
    if (!r || raw === r.raw) return
    editor.snapshot(true)
    root.putLine(r, raw)
  }

  // A line caught up with the store, or tidied, which nobody asked for:
  // the undo states that hold it as it was get it too, so no Ctrl+Z takes
  // it back.
  function catchUp(r, raw) {
    if (!r || raw === r.raw) return
    editor.rebase(r.raw, raw)
    root.putLine(r, raw)
  }

  // `keep`: only what differs is written, so a cursor in the line's words
  // stays where it is (the line is being written on).
  function putLine(r, raw, keep) {
    root.quiet = true
    if (keep) editor.replaceLine(r, raw)
    else editor.replace(r.start, r.start + r.raw.length, raw)
    root.quiet = false
    root.bound = Bound.anchors(editor.text)
    root.tickedCount = Queue.countTicked(editor.text)
    Qt.callLater(root.flush)
  }

  // Give a line its deadline: the words it keeps (`head`), then the tail.
  // The store learns where the line is. Like every binding, an undo step
  // of its own (writeLine). `auto`: bound because it was left with a date
  // at its end, so Ctrl+Z also takes back the deadline it made, and the
  // line stays words (boundEdited); `made`: the deadline was added for it.
  function writeBinding(raw, head, ms, id, auto, made) {
    var r = root.rowByRaw(raw)
    if (!r || r.kind !== "task" || r.deadline > 0) return
    if (auto) root.autoBound = { id: id, raw: raw, made: !!made }
    root.writeLine(r, r.raw.substring(0, r.prefixLen) + head.replace(/\s+$/, "") + (r.marks || "") + Bound.tail(ms, id, r.tid))
    if (editor.typedRaw === raw) editor.typedRaw = ""
    dl.set(id, ["--link", Bound.link(svc.noteDate, id)])
    root.used("bound")
  }

  // A checkbox's date (`w`, as Dates.read gives it) becomes its deadline.
  // The store is handed the exact day and time, never the words.
  function bindCue(raw, c, w, auto) {
    if (root.bindTwin(raw, c.head, c.project, w.iso, w.ms, auto)) return
    var stem = svc.noteDate
    dl.add(c.title, c.project, w.iso, function (id) {
      if (id > 0 && svc.noteDate === stem) root.writeBinding(raw, c.head, w.ms, id, auto, true)
    })
  }

  function decline(raw) {
    var d = Object.assign({}, root.declined)
    d[raw] = true
    root.declined = d
  }

  function undecline(raw) {
    if (!root.declined[raw]) return
    var d = Object.assign({}, root.declined)
    delete d[raw]
    root.declined = d
  }

  // An open deadline with these words (or mostly) on that day that no line
  // holds yet — the agent's proposal for this same line, accepted a moment
  // before — becomes the line's, rather than a second one being added. It
  // takes the line's date and, if it has none, the line's #tag.
  function bindTwin(raw, head, project, phrase, ms, auto) {
    var d = root.twinOf(head, project, phrase, ms)
    if (!d) return false
    root.writeBinding(raw, head, ms, d.id, auto, false)
    return true
  }

  // That deadline, given the line's date (and its #tag if it has none); null
  // when there is none.
  function twinOf(head, project, phrase, ms) {
    var d = Bound.twin(dl.items, head, ms)
    if (!d) return null
    var args = dl.words(phrase)
    if (project !== "" && d.project === "") args = ["--project", project].concat(args)
    dl.set(d.id, args)
    return d
  }

  // Tab on a date lit up as it is typed (2026-10-27, the student's): it
  // becomes the deadline there and then, and the cursor stays in the words
  // to go on writing, as in Todoist. Enter is still a new line, and binds
  // as the line is left. The store answers a moment later with the
  // deadline's number, and the typing does not wait for it: the line takes
  // its date at once, as a plain `📅 date` tail — out of the words, so
  // typing in them leaves it alone and Enter steps over it — and the
  // number is added at its end when it comes. Like every binding, an undo
  // step of its own: Ctrl+Z gives the words back and the deadline goes.
  property var binding: []          // [{ stem, raw, written, ms, line }]: lines Tab bound, their number on its way

  function acceptCue() {
    var i = root.lineIndexAt(editor.cursorPosition)
    var it = editor.rowItem(i)
    var r = editor.rows[i]
    if (!it || !it.pending || !r || editor.spanning || !svc.ready || root.quiet || !root.dayNote || r.priv) return false
    var c = Bound.cue(r.body)
    var w = c ? Dates.read(c.phrase) : null
    if (!w) return false
    var words = c.head.replace(/\s+$/, "")
    // A space after the words, for the next ones; the tail keeps its own.
    // The marks the line had (a priority, the day to work on it) stay in
    // front of the date, as the Tasks order has them.
    var written = r.raw.substring(0, r.prefixLen) + words + " " + (r.marks || "") + Bound.tail(w.ms, 0, r.tid)
    var rec = { stem: svc.noteDate, raw: r.raw, written: written, ms: w.ms, line: i }
    editor.typedRaw = ""
    root.writeLine(r, written)
    editor.setCursor(r.start + r.prefixLen + words.length + 1, true)
    root.used("cue", "tab")
    var d = root.twinOf(c.head, c.project, w.iso, w.ms)
    if (d) { root.numberLine(rec, d.id, false); return true }
    root.setBinding(root.binding.concat([rec]))
    dl.add(c.title, c.project, w.iso, function (id) { root.numberLine(rec, id, true) })
    return true
  }

  function setBinding(list) {
    root.binding = list
    var at = {}
    for (var i = 0; i < list.length; i++) at[Math.floor(list[i].ms / 60000)] = true
    editor.bindingAt = at
  }

  // The store's number reaches the line Tab bound: ` ^dN` at its end,
  // after the cursor, so whatever is being typed in the words goes on.
  // Nobody asked for it as a step: every undo state that holds the line as
  // Tab wrote it gets the number too. The line gone meanwhile (deleted,
  // Ctrl+Z, another note opened): the deadline made for it goes too.
  function numberLine(rec, id, made) {
    root.setBinding(root.binding.filter(function (x) { return x !== rec }))
    if (id <= 0) return
    var i = svc.noteDate === rec.stem ? Bound.tabBound(editor.rows, rec) : -1
    var r = editor.rows[i]
    if (!r) {
      if (made) root.unmake(id)
      root.decline(rec.raw)
      return
    }
    editor.rebase(rec.written, rec.written.replace(/\s+$/, "") + " ^d" + id)
    // Left already (Enter came first): tidied as leftLine tidies a bound
    // line. (The new tag sets off the check, which carries the words.)
    var next = Bound.numbered(r, id, root.lineIndexAt(editor.cursorPosition) !== i)
    editor.rebase(r.raw, next)
    root.putLine(r, next, true)
    root.autoBound = { id: id, raw: rec.raw, made: made }
    dl.set(id, ["--link", Bound.link(rec.stem, id)])
    root.used("bound")
  }

  // A deadline the page made for a line, taken back: removed from the
  // store, and remembered, because a check already running can bring it
  // back. It reads the open note from disk, where the line may still carry
  // the tag until the undo's save lands, and the store after the removal:
  // a tag with no deadline behind it is one made on another machine, and
  // the check adopts it; the next check finds its line gone and cancels it
  // (2026-11-25, the live page test on GitHub's Windows machine: "Ctrl+Z:
  // the words are back and the deadline it made is gone", the deadline
  // left cancelled). The page knows better: what it took back it removes
  // again (checkDone).
  function unmake(id) {
    if (root.unmade.indexOf(id) < 0) root.unmade = root.unmade.concat([id]).slice(-20)
    dl.remove(id)
  }

  // What changed among bound lines with the last edit. A line gone, back,
  // ticked or cancelled is the check's to carry to the store (one rule:
  // a deadline is cancelled exactly while no note holds its tag, and the
  // person is told, never asked — docs/tasks.md). The one exception is the
  // page's own binding taken back with Ctrl+Z: the words are back, the
  // deadline it made for them goes, and the line stays words.
  function boundEdited(was, now) {
    var e = Bound.edits(was, now)
    var changed = e.changed
    for (var i = 0; i < e.gone.length; i++) {
      var ab = root.autoBound
      // (The text, not editor.rows: they catch up after this signal.)
      if (ab && ab.id === e.gone[i] && editor.text.split("\n").indexOf(ab.raw) >= 0) {
        root.autoBound = null
        if (ab.made) root.unmake(ab.id)
        else dl.set(ab.id, ["--link", ""])
        root.decline(ab.raw)
        root.used("bound", "undone")
        continue
      }
      var g = Object.assign({}, root.goneHere)
      g[String(e.gone[i])] = true
      root.goneHere = g
      changed = true
    }
    if (changed) root.scheduleCheck()
  }

  // The cursor left line `i`: a bound line's words and #tag go to the
  // store; a checkbox just written with a date at its end becomes a
  // deadline, without asking — its date was lit up while it was typed, and
  // Backspace, Ctrl+D or Ctrl+Z keep it words. Only a line typed in: moving
  // through an old note never turns its "by friday" into this Friday.
  function leftLine(i) {
    var typed = editor.typedRaw
    var r = editor.rows[i]
    // A box in a private block never becomes a deadline: the deadline list is
    // what the agent reads (2026-10-27, the student's call).
    if (!r || r.kind !== "task" || !svc.ready || root.quiet || !root.dayNote || r.priv) return
    if (r.deadline > 0) {
      // Spaces left at the end of its words would sit unseen before the
      // date, where the cursor wanders into them: a left line has none.
      if (/\s$/.test(r.body)) root.catchUp(r, r.raw.substring(0, r.prefixLen) + r.body.replace(/\s+$/, "") + r.suffix)
      // Its words and its project (the line's tag, else its heading's) are
      // the line's: the check carries them to the store.
      var d = dl.byId[r.deadline]
      if (d && Bound.titleOf(r.body) !== d.title) root.scheduleCheck()
      return
    }
    if (r.raw !== typed || r.cueAt < 0 || root.declined[r.raw]) return
    var c = Bound.cue(r.body)
    var w = c ? Dates.read(c.phrase) : null
    if (w) root.bindCue(r.raw, c, w, true)
    // A date meant but not read: said as the line is left, never in silence.
    else if (c) root.showHint("“" + c.phrase + "” did not read as a date: the line stays words · " + root.keyName("deadline") + " asks for one")
  }

  function trackLine() {
    var line = root.lineIndexAt(editor.cursorPosition)
    if (line === root.lastLine) return
    var prev = root.lastLine
    root.lastLine = line
    if (prev >= 0) root.leftLine(prev)
    var r = editor.rows[prev]
    if (!r || r.raw !== editor.typedRaw || r.deadline > 0 || r.cueAt < 0 || root.declined[r.raw]) editor.typedRaw = ""
  }

  // Ctrl+D: make the line under the cursor a deadline, reschedule it, or
  // (date cleared) unbind it.
  function deadlineKey() {
    root.used("ctrl-d")
    var i = root.lineIndexAt(editor.cursorPosition)
    var r = editor.rows[i]
    if (!r) return
    if (r.kind !== "task") {
      if (r.kind !== "plain" && r.kind !== "bullet" && r.kind !== "ordered" && r.kind !== "blank") return
      editor.toggleCheckbox(i)
      r = editor.rows[i]
    }
    if (r.deadline > 0) {
      var d = dl.byId[r.deadline]
      var at = d ? new Date(d.due * 1000) : null
      var timed = at && !(at.getHours() === 23 && at.getMinutes() === 59)
      root.openWhen(r.raw, r.deadline, at ? Qt.formatDateTime(at, timed ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd") : "")
      return
    }
    var c = Bound.cue(r.body)
    if (c) {
      var w = Dates.read(c.phrase)
      // A date that did not read: asked for, its words in the box to put
      // right; the date given takes their place on the line.
      if (!w) { root.openWhen(r.raw, 0, c.phrase, c.head); return }
      // Lit up while being written: Ctrl+D keeps it words. Otherwise (an
      // old line, or one kept as words): it becomes the deadline now.
      // Said (2026-12-09: the pill went, and nothing said why).
      if (r.raw === editor.typedRaw && !root.declined[r.raw]) {
        root.decline(r.raw); root.used("cue", "kept")
        root.showHint("kept as words · " + root.keyName("deadline") + " again makes it the deadline")
        return
      }
      root.undecline(r.raw)
      root.bindCue(r.raw, c, w, false)
      return
    }
    root.openWhen(r.raw, 0, "")
  }

  // A day to work on a box (⏳), asked under its line (2026-11-27): a click
  // on the day drawn at its end, as the dashboard's `t` asks "do on?".
  // Empty takes the day off. Never the words: only the ⏳ field changes.
  function openDoOn(r) {
    root.whenFor = { raw: r.raw, id: 0, doOn: true }
    whenField.text = r.doDay
    whenField.forceActiveFocus()
    whenField.selectAll()
  }

  // Ctrl+D in "due?" asks "do on?" for the same box, and back (2026-12-09):
  // once a box had a deadline, nothing in the note reached its ⏳ day.
  // Only where a day to do it can be: a deadline, or a ⏳ already there.
  readonly property bool whenFlips: {
    var a = root.whenFor
    if (!a || a.doOn || a.id > 0) return !!a
    var r = root.rowByRaw(a.raw)
    return !!r && r.doDay !== ""
  }
  function flipWhen() {
    var a = root.whenFor
    if (!root.whenFlips) return
    var r = a.id > 0 ? root.rowByDeadline(a.id) : root.rowByRaw(a.raw)
    if (!r) return
    if (!a.doOn) { root.openDoOn(r); return }
    var d = r.deadline > 0 ? dl.byId[r.deadline] : null
    var at = d ? new Date(d.due * 1000) : null
    var timed = at && !(at.getHours() === 23 && at.getMinutes() === 59)
    root.openWhen(r.raw, r.deadline > 0 ? r.deadline : 0, at ? Qt.formatDateTime(at, timed ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd") : "")
  }

  function openWhen(raw, id, text, head) {
    root.whenFor = { raw: raw, id: id, head: head || "" }
    whenField.text = text
    whenField.forceActiveFocus()
    whenField.selectAll()
  }

  function closeWhen() {
    root.whenFor = null
    editor.focusNote()
  }

  // ------------------------------------------------------ making a project

  // A new project (2026-10-22, agent/projects.py), made by the runner and
  // only ever by the person: from the note, a `#tag` or `@name` nothing
  // goes by yet — its name asked under the line, then the tag written where
  // it was typed (Shift+Enter on `@` at a line's start writes its heading);
  // from the sidebar, a field for the name and, when not the name's words,
  // its #tag.
  property var newProject: null       // the note's "name?": { start, end, tag, heading }
  property bool addingProject: false  // the sidebar's field is open

  function askProjectName(a) {
    root.newProject = a
    nameField.text = ""
    nameField.forceActiveFocus()
  }

  function closeProjectName() {
    root.newProject = null
    editor.focusNote()
  }

  function submitProjectName() {
    var a = root.newProject
    if (!a) return
    var name = nameField.text.replace(/\s+/g, " ").trim() || a.tag
    root.newProject = null
    var text = a.heading ? "# " + name + " #" + a.tag : "#" + a.tag + " "
    editor.snapshot(true)
    editor.replace(a.start, a.end, text)
    editor.setCursor(a.start + text.length, true)
    root.makeProject(name, a.tag)
    root.used("project", "note")
  }

  function openSidebarProject(name) {
    root.addingProject = true
    Qt.callLater(function () {
      if (name) sidebar.projectFieldRef.text = name
      sidebar.projectFieldRef.forceActiveFocus()
    })
  }

  function closeSidebarProject() {
    root.addingProject = false
    if (root.sidebarOpen) sidebar.sidebarKeysRef.forceActiveFocus()
  }

  function submitSidebarProject(text) {
    var f = Tags.fromField(text, root.allProjects)
    if (f.tag === "") { root.showHint("a name, and its #tag when not the name's words"); return }
    if (f.taken) { root.showHint("#" + f.tag + " is a project already"); return }
    if (newProjectProc.running) { root.showHint("still making the last one"); return }
    root.makeProject(f.name, f.tag)
    // Its words, given back if it cannot be made; the keys go to it once it is.
    newProjectProc.typed = text
    newProjectProc.fromSidebar = true
    root.used("project", "sidebar")
    root.closeSidebarProject()
  }

  function makeProject(name, tag) {
    if (newProjectProc.running) { root.showHint("still making the last one"); return }
    newProjectProc.typed = ""
    newProjectProc.fromSidebar = false
    newProjectProc.made = tag
    newProjectProc.command = [svc.runner, "project", "--tag", tag, "--name", name]
    newProjectProc.running = true
  }
  // The runner makes the project's file; the list is read again for it.
  Process {
    id: newProjectProc
    property string made: ""
    property string typed: ""
    property bool fromSidebar: false
    stdout: StdioCollector {
      onStreamFinished: if (text.trim() !== "") {
        root.showHint("#" + newProjectProc.made + " is a project now")
        if (newProjectProc.fromSidebar) root.projectToFocus = newProjectProc.made
        root.refreshProjects()
      }
    }
    stderr: StdioCollector {
      onStreamFinished: if (text.trim() !== "") {
        root.showHint(text.trim().replace(/^longhand-agent: /, ""))
        if (newProjectProc.fromSidebar && newProjectProc.typed !== "" && root.sidebarOpen) root.openSidebarProject(newProjectProc.typed)
        root.refreshProjects()
      }
    }
  }

  function submitWhen() {
    var a = root.whenFor
    var text = whenField.text.trim()
    if (!a) { root.closeWhen(); return }
    if (a.doOn) {
      var on = root.rowByRaw(a.raw)
      if (!on) { root.closeWhen(); return }
      var read = text === "" ? null : Dates.read(text, new Date())
      if (text !== "" && !read) { root.showHint("that date did not read: " + text); return }
      root.closeWhen()
      root.writeLine(on, Task.setField(on.raw, "⏳", read ? read.iso.split(" ")[0] : ""))
      root.used("when", read ? "note" : "removed")
      Qt.callLater(root.refreshTasks)
      return
    }
    if (a.id > 0) {
      var r = root.rowByDeadline(a.id)
      if (!r) { root.closeWhen(); return }
      if (text === "") {
        root.closeWhen()
        // Unbound by hand: the date goes, and the deadline is asked about
        // like a deleted line's.
        editor.snapshot(true)
        editor.replace(r.bodyEnd + (r.marks || "").length, r.start + r.raw.length, r.tid ? " ^t" + r.tid : "")
        return
      }
      var w = Dates.read(text, new Date())
      if (!w) { root.showHint("that date did not read: " + text); return }
      root.closeWhen()
      dl.set(a.id, dl.words(w.iso))
      var now = root.rowByDeadline(a.id)
      if (now) root.writeLine(now, now.raw.slice(0, now.raw.length - (now.dateTail || "").length) + Bound.tail(w.ms, a.id, now.tid))
      return
    }
    if (text === "") { root.closeWhen(); return }
    var row = root.rowByRaw(a.raw)
    if (!row) { root.closeWhen(); return }
    // The words before a date that did not read, when it was asked for one.
    var head = a.head && row.body.indexOf(a.head) === 0 ? a.head : row.body
    var title = Bound.titleOf(head)
    if (title === "") { root.closeWhen(); root.showHint("write what it is first, then " + root.keyName("deadline")); return }
    var w2 = Dates.read(text, new Date())
    if (!w2) { root.showHint("that date did not read: " + text); return }
    root.closeWhen()
    var project = Bound.projectOf(row.body)
    if (root.bindTwin(a.raw, head, project, w2.iso, w2.ms)) return
    var stem = svc.noteDate
    dl.add(title, project, w2.iso, function (id) {
      if (id > 0 && svc.noteDate === stem) root.writeBinding(a.raw, head, w2.ms, id)
    })
  }

  // Opening a note: its bound lines catch up with the store — ticked or
  // unticked as the deadline is done or open, the date as the store has
  // it, and a line whose deadline is gone keeps its date but not its
  // anchor. Not while a check is still to come, even one only scheduled:
  // the store it answers to is behind the note, and catching the note up
  // with it would undo the edit that scheduled the check — Ctrl+Z on a
  // dropped deadline, pressed before the store's reload arrived, was put
  // back to cancelled (2026-10-28).
  function reconcile() {
    if (!root.reconcilePending || !dl.loaded || !svc.ready || root.checking || root.checkWanted || checkTimer.running) return
    root.reconcilePending = false
    var a = root.dayNote ? Bound.anchors(editor.text) : ({})
    for (var id in a) {
      var r = editor.rows[a[id].line]
      if (!r || r.deadline !== parseInt(id, 10)) continue
      root.catchUp(r, Bound.caughtUp(r, dl.byId[id]))
    }
    root.bound = Bound.anchors(editor.text)
    root.landOnGoto()
    root.landOnTask()
    root.landOnSection()
    root.landOnFocus()
    root.landOnLine()
    root.landOnLink()
    root.doPendingWrite()
    root.writeClass()
  }

  // An agent proposal was accepted: once the store has the deadline, the
  // unbound checkbox it is about becomes its line — by its words or its
  // date (Bound.matchLine), looked for across the whole submission (a list
  // is one, each item its own block). A lone checkbox answered with a lone
  // proposal is its line whatever the words; otherwise no match, no line —
  // the deadline waits in the store rather than taking another line's place.
  function checkAccept() {
    var pa = root.pendingAccept
    if (!pa) return
    var rec = agent.record(pa.hash)
    var p = rec && rec.proposals ? rec.proposals[pa.index] : null
    var id = p && p.accepted ? p.accepted.id : 0
    if (!id || !dl.byId[id]) return
    root.pendingAccept = null
    var hashes = rec.group && rec.group.indexOf(pa.hash) >= 0 ? rec.group : [pa.hash]
    var free = []
    for (var k = 0; k < hashes.length; k++) {
      var b = root.blockBounds(hashes[k])
      if (!b) continue
      for (var i = b.start; i < b.end; i++) {
        var r = editor.rows[i]
        if (r && r.kind === "task" && r.deadline <= 0) free.push(r)
      }
    }
    var heads = free.map(function (r) { var c = Bound.cue(r.body); return c ? c.head : r.body })
    var at = Bound.matchLine(p.title || "", dl.byId[id].due * 1000, free.map(function (r) { return r.body }))
    var dated = rec.proposals.filter(function (q) { return q.kind === "deadline" })
    if (at < 0 && free.length === 1 && dated.length === 1) at = 0
    if (at < 0) return
    root.writeBinding(free[at].raw, heads[at], dl.byId[id].due * 1000, id)
  }

  // ------------------------------------------------------------ the check

  // One copy of a task (docs/tasks.md). `longhand-check` brings the store,
  // the ledger and every other note's lines in line with what the notes
  // say. It runs when a note is loaded and a moment after an edit takes a
  // tagged line away, brings one back or changes one. It reads the note in
  // the editor from disk, so it starts once the save has landed, and never
  // writes it: the page brings that one in line itself (reconcile), after.
  readonly property var editQueueState: ({ busy: editFile.busy, queue: editFile.queue.length, path: String(editFile.path) })
  property bool checkWanted: false
  property bool checking: false
  property var wroteIn: []           // deadlines written in from "not in a note yet", for the next check
  property var checkTold: []         // …those the running check was told
  // ------------------------------------------------------------ who made it
  //
  // docs/agent.md, "Who made it": for each box and bullet, the person's,
  // the agent's, or made together — kept in the layer (authors.json), by
  // the line's words, and carried through every edit the page sees
  // (Authorship.js). A deadline's line needs no record: the ledger already
  // knows which deadlines the agent proposed, and whether its words were
  // rewritten since (`origins`).
  property var authorsStore: ({})   // stem -> [{ id, author }], as authors.json keeps it
  property var authorLines: []      // the open note's lines, as authorship last saw them
  property var authorMap: ({})      // the open note: line index -> "agent" | "together"

  // What the note draws: the records, and the agent's deadlines by the
  // ledger.
  readonly property var shownAuthors: {
    var out = {}
    for (var k in root.authorMap) out[k] = root.authorMap[k]
    var rows = editor.rows
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].deadline > 0) {
        var a = root.anchoredAuthor(rows[i].deadline, Task.parse(rows[i].raw))
        if (a) out[i] = a
      }
    }
    return out
  }

  // A deadline's line, by the ledger: the agent's while its words are the
  // agent's first ones, made together once the person rewrote them.
  function anchoredAuthor(id, task) {
    var o = root.origins[String(id)]
    if (!o || o.origin !== "agent") return ""
    if (o.rewritten) return "together"
    return task && o.firstTitle && task.title !== o.firstTitle ? "together" : "agent"
  }

  // The note just read: its records laid on its lines.
  function restoreAuthors(text) {
    root.authorLines = String(text).split("\n")
    root.authorMap = Authorship.restore(root.dayNote ? root.authorsStore[svc.noteDate] || [] : [], root.authorLines)
  }

  // An edit in the page: who made each line, carried.
  function carryAuthors(text) {
    var lines = String(text).split("\n")
    root.authorMap = Authorship.carry(root.authorLines, lines, root.authorMap)
    root.authorLines = lines
    root.keepAuthors()
  }

  // A sent block's conversation, on its lines (Threads.js): restored with
  // the note, carried through every edit, pinned when a reply arrives, and
  // kept by the lines' words in threads.json beside authors.json.
  property var threadsStore: ({})
  property var threadMap: ({})
  property var threadLines: []
  function restoreThreads(text) {
    root.threadLines = String(text).split("\n")
    root.threadMap = Threads.restore(root.dayNote ? root.threadsStore[svc.noteDate] || [] : [], root.threadLines)
    Qt.callLater(root.pinThreads)
  }
  function carryThreads(text) {
    var lines = String(text).split("\n")
    root.threadMap = Threads.carry(root.threadLines, lines, root.threadMap)
    root.threadLines = lines
    root.keepThreads()
  }
  function pinThreads() {
    if (!svc.ready || !root.dayNote) return
    var blocks = Blocks.split(editor.text)
    var m = {}
    for (var k in root.threadMap) m[k] = root.threadMap[k]
    var changed = false
    for (var i = 0; i < blocks.length; i++) {
      var b = blocks[i]
      var h = Queue.answered(agent.record(b.hash)) ? b.hash : (root.recordKeys[Blocks.fnv1a(Task.identity(b.text))] || "")
      if (h !== "" && Threads.pin(m, b, h)) changed = true
    }
    if (!changed) return
    root.threadMap = m
    root.keepThreads()
  }
  function keepThreads() {
    var stem = svc.noteDate
    if (!stem) return
    var recs = Threads.serialize(root.threadMap, root.threadLines)
    var was = root.threadsStore[stem] || []
    if (JSON.stringify(recs) === JSON.stringify(was)) return
    var st = {}
    for (var k in root.threadsStore) st[k] = root.threadsStore[k]
    if (recs.length > 0) st[stem] = recs
    else delete st[stem]
    root.threadsStore = st
    threadsSave.restart()
  }

  // The open note's records, into the store and (soon) the file.
  function keepAuthors() {
    var stem = svc.noteDate
    if (!stem) return
    var recs = Authorship.serialize(root.authorMap, root.authorLines)
    var was = root.authorsStore[stem] || []
    if (JSON.stringify(recs) === JSON.stringify(was)) return
    var st = {}
    for (var k in root.authorsStore) st[k] = root.authorsStore[k]
    if (recs.length > 0) st[stem] = recs
    else delete st[stem]
    root.authorsStore = st
    authorsSave.restart()
  }

  // Who made a line of the open note says so: the agent wrote it (slice 2
  // calls this when one of its proposals is written in), or it was made
  // together (a rewording of the person's line, accepted).
  function markAuthor(lineIndex, author) {
    var m = {}
    for (var k in root.authorMap) m[k] = root.authorMap[k]
    if (author) m[lineIndex] = author
    else delete m[lineIndex]
    root.authorMap = m
    root.keepAuthors()
  }

  // A line of another day renamed from the dashboard: the agent's becomes
  // made together.
  function authorRenamed(stem, oldRaw, newRaw) {
    if (stem === svc.noteDate) return            // the open note carries its own
    var recs = (root.authorsStore[stem] || []).slice()
    var id = Authorship.key(oldRaw)
    for (var i = 0; i < recs.length; i++) {
      if (recs[i].id !== id) continue
      recs[i] = { id: Authorship.key(newRaw), author: Authorship.edited(recs[i].author) }
      var st = {}
      for (var k in root.authorsStore) st[k] = root.authorsStore[k]
      st[stem] = recs
      root.authorsStore = st
      authorsSave.restart()
      return
    }
  }

  // A dashboard row's maker: by the ledger for a deadline, by the records
  // of its day for a box.
  function rowAuthor(row) {
    if (!row) return ""
    if (row.kind === "proposal" || row.kind === "question" || row.kind === "told") return "agent"
    if (row.kind === "deadline") {
      var lt = root.lineTaskOf(row.deadline)
      return root.anchoredAuthor(row.deadline.id, lt && lt.text ? Task.parse("- [ ] " + lt.text) : { title: row.deadline.title })
    }
    if (row.kind !== "task") return ""
    var t = row.task
    if (t.anchor > 0) return root.anchoredAuthor(t.anchor, t)
    var recs = root.authorsStore[t.date] || []
    var id = Authorship.key("- [ ] " + t.text)
    for (var i = 0; i < recs.length; i++) if (recs[i].id === id) return recs[i].author
    return ""
  }

  property var origins: ({})        // id -> { origin, firstTitle, rewritten }: the agent's deadlines
  property var dueDates: ({})       // id -> { firstDue, moves, later }: deadlines whose date has moved
  readonly property string checkPath: (svc.config && svc.config.check) || (Quickshell.env("HOME") + "/.local/bin/longhand-check")

  function scheduleCheck() { checkTimer.restart() }

  // What another machine changed comes through the vault (the deadline and
  // proposal logs, other days' notes) while the page stays open: a window
  // on a Mac or Windows is kept for days, and until 2026-11-30 it only
  // looked again when a note was loaded or edited, so a deadline made on
  // xmg never showed on the Mac. Now also when the window comes to the
  // front and every few minutes while the page is showing — at most once
  // a half-minute, and never over a check already under way.
  property double checkedAt: 0
  function lookAgain() {
    if (!svc.ready || !root.dayNote || Date.now() - root.checkedAt < 30000) return
    root.startCheck()
    if (root.dashOpen) { root.refreshTasks(); root.refreshProposals() }
  }
  onWindowActiveChanged: if (root.windowActive) root.lookAgain()
  Timer { interval: 300000; repeat: true; running: root.showing; onTriggered: root.lookAgain() }

  function startCheck() {
    checkTimer.stop()
    if (!root.dayNote) return
    root.checkedAt = Date.now()
    root.checkWanted = true
    root.flush()
    root.runCheck()
  }

  function runCheck() {
    // Not while the page's own writes to the store are on their way: the
    // check read the store before a deadline the page was removing (Ctrl+Z
    // right after a binding) was gone, found its line gone, and cancelled
    // it after the removal, bringing it back as cancelled (2026-11-25, on
    // GitHub's Windows machine). It runs when they have landed (dl idle).
    if (!root.checkWanted || root.checking || !svc.ready || svc.saving || svc.pending || !root.dayNote || dl.busy) return
    root.checkWanted = false
    root.checking = true
    checkGuard.restart()
    root.checkTold = root.wroteIn
    checkProc.command = [root.checkPath, "--json", "--open", svc.noteDate].concat(
      [].concat.apply([], root.wroteIn.map(function (id) { return ["--waiting", id] })))
    checkProc.running = true
  }

  function checkDone(text) {
    if (!root.checking) return
    root.checking = false
    checkGuard.stop()
    var out = null
    try { out = JSON.parse(text) } catch (e) { out = null }
    if (out) {
      var told = root.checkTold
      root.wroteIn = root.wroteIn.filter(function (id) { return told.indexOf(id) < 0 })
      root.origins = out.origins || ({})
      root.dueDates = out.dates || ({})
      root.sayChecked(out)
      // A deadline the page took back, adopted again from a tag still on
      // disk (unmake): removed again, before any other check can start —
      // unless the note in the page holds its tag again, which is then
      // the person's to keep.
      var adopted = out.adopted || []
      for (var a = 0; a < adopted.length; a++) {
        var aid = adopted[a].id
        if (root.unmade.indexOf(aid) >= 0 && root.bound[String(aid)] === undefined) dl.remove(aid)
      }
    }
    // The store as the check left it, then the open note in line with it
    // (reconcile runs when the store's items arrive).
    root.reconcilePending = true
    dl.reload()
    // The check may have ticked lines in other notes (the bar popup, pomo).
    root.refreshDated()
    if (root.checkWanted) root.runCheck()
  }

  // What the check did, said in the status line, waiting for nothing.
  function sayChecked(out) {
    var gone = out.cancelled || [], back = out.restored || [], moved = out.renumbered || []
    // Ctrl+Z is offered only when this page's own edit took every line away.
    var here = gone.length > 0 && gone.every(function (c) { return !!root.goneHere[String(c.id)] })
    // Only what this check answered for is let go: a check already running
    // when the page took a line away reads the note from before, and once
    // cleared everything, so the check after it, which found the line
    // gone, no longer knew the page had taken it and offered no Ctrl+Z
    // (2026-11-28, the Mac's slower start of a Python).
    var left = Object.assign({}, root.goneHere)
    gone.concat(back).forEach(function (c) { delete left[String(c.id)] })
    root.goneHere = left
    var undo = here ? " · " + root.keyName("undo") + " brings it back" : ""
    if (moved.length === 1) root.showHint("“" + moved[0].title + "” and “" + moved[0].kept + "” had one number from two machines: each has its own now")
    else if (moved.length > 1) root.showHint(moved.length + " deadlines had another's number from another machine: each has its own now")
    else if (gone.length === 1) root.showHint("“" + gone[0].title + "” cancelled: " + (here ? "its line is gone" : "no note holds its line now") + undo)
    else if (gone.length > 1) root.showHint(gone.length + " deadlines cancelled with their lines" + undo.replace(" it ", " them "))
    else if (back.length === 1) root.showHint("“" + back[0].title + "” is back")
    else if (back.length > 1) root.showHint(back.length + " deadlines are back")
    else if ((out.hidden || []).length === 1) root.showHint("“" + out.hidden[0].title + "” stepped aside, a fortnight past its date")
    else if ((out.hidden || []).length > 1) root.showHint(out.hidden.length + " deadlines stepped aside, a fortnight past their dates")
  }

  Timer {
    id: checkTimer
    interval: 500
    onTriggered: root.startCheck()
  }

  // A check that never answers (not installed, stuck) must not hold the
  // note back from its own catch-up.
  Timer {
    id: checkGuard
    interval: 8000
    onTriggered: { if (root.checking) { console.warn("longhand.page: longhand-check did not answer"); root.checkDone("") } }
  }

  Process {
    id: checkProc
    stdout: StdioCollector { id: checkOut; onStreamFinished: root.checkDone(checkOut.text) }
    stderr: StdioCollector { id: checkErr; onStreamFinished: if (checkErr.text.trim() !== "") console.warn("longhand.page " + checkErr.text.trim()) }
  }

  // ------------------------------------------------------------ sidebar

  // The seal in the header, clicked: counted apart from the key, so the
  // stats can say whether the mark is found.
  // The seal: home ↔ the dashboard (2026-12-02). Over the note it opens
  // the dashboard, on the dashboard it takes you back, as Ctrl+2 does in
  // the middle. The agent's pane has its own door at the line's right end
  // (PaneIcon), so the seal no longer opens it (it did from 2026-10-21).
  function sealClicked() {
    if (root.inSetup) return
    root.used("seal")
    if (root.dashOpen && !root.keysOpen && !root.settingsOpen) root.toggleDash()
    else root.showDash()
    if (root.here !== "center") root.focusCenter()
  }

  // The date, at the left, is the door to the left sidebar (2026-10-21):
  // a click lands on the side where the thing appears.
  function sideDoorClicked() {
    if (root.inSetup) return
    root.used("side-door")
    root.toggleSidebar()
  }

  function dateClicked() {
    if (root.inSetup) return
    root.used("date")
    // The date clicked asks for the calendar, not the row the keys were on.
    root.sideLast = null
    root.toggleSidebar()
  }

  function toggleSidebar() {
    // Over Settings, which hides it: Settings closes and the sidebar is there.
    if (root.settingsOpen) { root.leaveSettings(); if (root.sidebarOpen) { root.focusPane("left"); return } }
    var was = root.here
    if (!root.sidebarOpen && was !== "left") root.noteFrom("left")
    if (!root.sidebarOpen) root.ensureRoomFor("left")
    root.sidebarOpen = !root.sidebarOpen
    if (root.sidebarOpen) root.used("calendar")
    if (root.sidebarOpen) root.focusSidebar()
    else root.giveBack("left", was, "left")
  }

  // To a deadline's line: its note opened if need be, the cursor at the end
  // of its words. A deadline no line stands for says so.
  function goToDeadline(d) {
    root.used("goto-deadline")
    var l = d ? Bound.parseLink(d.link) : null
    // No line to go to: the keys stay where they are, on its row.
    if (!l) { root.showHint("“" + (d ? d.title : "") + "” is not written in a note yet"); return }
    root.pendingGoto = l.id
    var here = l.stem === svc.noteDate && svc.ready
    root.openNote(l.stem)
    if (here) root.landOnGoto()
    root.showNote()
  }

  function landOnGoto() {
    if (!root.pendingGoto || !svc.ready) return
    var id = root.pendingGoto
    var r = root.rowByDeadline(id)
    root.pendingGoto = 0
    if (r) editor.setCursor(r.bodyEnd, true)
    else if (dl.byId[id]) root.showHint("“" + dl.byId[id].title + "” has no line in this note any more")
  }

  // Into the calendar, its cursor on the day in the sheet.
  function focusSidebar() {
    var p = svc.configured && svc.noteDate !== "" ? Days.parse(svc.noteDate, svc.dailyFormat()) : null
    root.calFocus = p ? p.date : new Date()
    root.dueFocus = -1
    root.projFocus = -1
    root.readToday.at = -1
    root.restoreSide()
    root.refreshProjects()
    sidebar.sidebarKeysRef.forceActiveFocus()
  }

  function moveCalendar(days, months) {
    root.dueFocus = -1
    var d = root.calFocus
    if (months) d = Days.addMonths(d, months)
    if (days) d = Days.addDays(d, days)
    root.calFocus = d
  }

  // Asked while a read is under way: once more when it ends, so a project
  // just made is never missed, and two reads never cut each other short.
  property bool projectsAgain: false
  function refreshProjects() {
    if (projectsProc.running) { root.projectsAgain = true; return }
    // Trusted whole only if every archive asked was written before it began.
    projectsProc.trusted = root.archiveDone === root.archiveAsked
    projectsProc.asked = root.archiveAsked
    projectsProc.command = [svc.runner, "projects"]
    projectsProc.running = true
  }

  // "now · until 12:15 · Gold", "today 13:15 · Gold", "Wed 10:45 ·
  // Bronze", "19 Oct · Design Lab".
  // Reading svc.today ties every label to the day: when it turns, they are
  // said again (and the runner is asked again, onTodayChanged below).
  function sessionLabel(n) {
    svc.today
    return Say.saySession(n, new Date())
  }

  // A new section (once "start the class"; renamed 2026-10-28, Longhand
  // being not only for students): its heading on a new line at the end of
  // today's note, the cursor on the empty line under it. The words are the
  // project's name.
  property var pendingClass: null
  function startClass(p) {
    root.used("class", p.tag)
    root.reached(p.tag)
    root.pendingClass = p
    root.projFocus = -1
    var here = svc.isToday && svc.ready
    root.openNote(svc.todayStamp())
    if (here) root.writeClass()
    root.showNote()
  }

  function writeClass() {
    var p = root.pendingClass
    if (!p || !svc.isToday || !svc.ready) return
    root.pendingClass = null
    var t = editor.text
    var lead = t.replace(/\s+$/, "") === "" ? (t.charAt(t.length - 1) === "\n" || t === "" ? "" : "\n")
      : (/\n\n$/.test(t) ? "" : (/\n$/.test(t) ? "\n" : "\n\n"))
    editor.snapshot(true)
    editor.insert(t.length, lead + "# " + p.name + " #" + p.tag + "\n")
    editor.setCursor(editor.length, true)
  }

  // `#`: just the tag, where the cursor is.
  function insertTag(p) {
    // Into the note in the middle, never one hidden under a PDF or the
    // agent's page shown to read.
    if (!svc.ready || svc.readOnly || root.pdfShown) {
      root.showHint(root.pdfShown ? "a PDF is open: the tag goes into a note" : svc.readOnly ? "this page is the agent's, to read" : "no note open")
      return
    }
    root.used("tag", p.tag)
    root.reached(p.tag)
    root.projFocus = -1
    root.showNote()
    var pos = editor.cursorPosition
    var before = pos > 0 ? editor.text.charAt(pos - 1) : "\n"
    editor.snapshot(true)
    editor.insert(pos, (/\s/.test(before) ? "" : " ") + "#" + p.tag + " ")
  }

  // Today's note, from wherever the keys are: the dashboard and the margin
  // close, the calendar's cursor comes home too.
  function goToday() {
    root.used("today")
    root.calFocus = new Date()
    root.openNote(svc.todayStamp())
    root.toNote()
  }

  // The day before or after the open one that has a note, as Obsidian's
  // previous/next daily note: a day without one has nothing to read. Past
  // the last note, forward goes on to today, which is always there to
  // write in.
  function stepDay(d) {
    if (!svc.configured) return
    var fmt = svc.dailyFormat()
    var cur = Days.parse(svc.noteDate, fmt)
    if (!cur) return
    var best = null
    for (var i = 0; i < root.dayStems.length; i++) {
      var p = Days.parse(root.dayStems[i], fmt)
      if (!p) continue
      var t = p.date - cur.date
      if (d < 0 ? t >= 0 : t <= 0) continue
      if (!best || Math.abs(t) < Math.abs(best.t)) best = { stem: root.dayStems[i], t: t, date: p.date }
    }
    var today = new Date()
    today.setHours(0, 0, 0, 0)
    if (!best && d > 0 && cur.date < today) best = { stem: svc.todayStamp(), date: today }
    if (!best) { root.showHint(d < 0 ? "no note before this day" : "this is the last day"); return }
    root.calFocus = best.date
    root.openNote(best.stem)
    root.toNote()
  }

  function openCalendarDay(d) {
    root.calFocus = d
    var stem = Days.stemFor(d, svc.dailyFormat(), root.dayIndex)
    if (root.toTab(root.dayRel(stem))) return
    root.openNote(stem)
    root.showNote()
  }
  // Alt+Enter, Ctrl+click or a middle click on a day: its note in a tab; a
  // day not written yet has nothing to show there, Enter makes it here.
  function openCalendarDayTab(d) {
    root.calFocus = d
    var stem = Days.stemFor(d, svc.dailyFormat(), root.dayIndex)
    if (!root.dayIndex[Days.key(d)] && stem !== svc.noteDate) { root.showHint("no note that day yet · " + root.keyName("calOpen") + " starts it here"); return }
    root.openInTab(root.dayRel(stem))
  }

  function collectDays() {
    var out = []
    for (var i = 0; i < dayFiles.count; i++) {
      var name = String(dayFiles.get(i, "fileName"))
      if (/\.md$/i.test(name)) out.push(name.slice(0, -3))
    }
    root.dayStems = out
  }

  // Put another day in the sheet. Whatever is typed is written first, to
  // the note it was typed in; a save still in flight is waited for. What
  // belonged to the old day (staging, the prompt, the margin) goes with it.
  function openNote(stamp) {
    if (stamp !== "" && (stamp !== svc.noteDate || root.pdfRel !== "")) { root.remember(); root.middleMoves() }
    if (stamp !== "") { if (pdfPane) pdfPane.keep(); root.pdfRel = "" }
    // Back to the note in the sheet: a day or file still waiting for a
    // save to land is not opened after all.
    if (stamp !== "" && stamp === svc.noteDate) { root.pendingStamp = ""; root.pendingFile = null }
    if (stamp === "" || stamp === svc.noteDate) return
    if (root.searchOpen) root.closeSearch("back")
    root.leftLine(root.lastLine)
    root.flush()
    var p = svc.configured ? Days.parse(stamp, svc.dailyFormat()) : null
    var today = new Date()
    today.setHours(0, 0, 0, 0)
    root.used("day", p ? Math.round((today - p.date) / 86400000) : "")
    root.marginOpen = false
    root.closeTalk(false)
    root.dashOpen = false
    root.marginFocus = -1
    if (svc.saving) { root.pendingStamp = stamp; root.pendingFile = null; root.setAside(); return }
    svc.openDate(stamp)
  }

  // Put a file of the notes in the sheet (the Files space, docs/files.md):
  // yours to edit as a past day is, the agent's only to read. Whatever is
  // typed is written first, as for a day; the agent's pane, open, follows
  // it (middleMoves).
  function openFile(rel, readOnly) {
    if (/\.pdf$/i.test(rel)) { root.openPdf(rel); return }
    if (root.toTab(rel)) return
    if (rel !== "" && (rel !== svc.filePath || root.pdfRel !== "")) { root.remember(); root.middleMoves() }
    if (pdfPane) pdfPane.keep()
    root.pdfRel = ""
    if (rel !== "" && rel === svc.filePath && svc.ready) { root.pendingStamp = ""; root.pendingFile = null }
    if (rel === "" || (rel === svc.filePath && svc.ready)) { root.showNote(); return }
    if (root.searchOpen) root.closeSearch("back")
    root.leftLine(root.lastLine)
    root.flush()
    root.used("file", readOnly ? "agent" : "mine")
    root.marginOpen = false
    root.closeTalk(false)
    root.dashOpen = false
    root.marginFocus = -1
    if (svc.saving) { root.pendingFile = { rel: rel, readOnly: !!readOnly }; root.pendingStamp = ""; root.showNote(); root.setAside(); return }
    svc.openFile(rel, readOnly)
    root.showNote()
  }

  // The day or file asked for while a save was on its way, once it has
  // landed. Words typed while it waited are written first, to the note
  // they were typed in, and waited for in turn (2026-12-09: they were in
  // saveTimer's 300 ms when the next note loaded over them). Not from
  // inside savedNow, which Quickshell's `saved` runs.
  // Another note asked for while the open one's words are refused by the
  // disk, refused again after a retry (2026-12-09): they are kept in a file
  // of Longhand's own (the state folder, not the vault, which may refuse
  // them too) and the person goes on, told where. Before, the page held
  // them on that note until the write landed, however long. A first
  // refusal waits for its retry: on Windows a scanner lets go in a moment.
  property string asidePath: ""
  function setAside() {
    if (root.pendingStamp === "" && !root.pendingFile) return
    if (svc.writeError === "" || svc.refusals < 2 || root.asidePath !== "") return
    root.flush()
    var name = svc.noteDate !== "" ? svc.noteDate : svc.filePath.replace(/^.*\//, "").replace(/\.md$/i, "")
    root.asidePath = (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
      + "/longhand/unsaved " + name.replace(/[\/\\:*?"<>|]/g, "-") + " " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HHmmss") + ".md"
    asideFile.path = root.asidePath
    asideFile.setText(svc.lastWritten)
  }
  function asideDone(ok) {
    var where = root.asidePath
    root.asidePath = ""
    asideFile.path = ""
    if (!ok) { root.showHint("could not save, nor keep its words aside: they stay here, and it is tried again"); return }
    var why = svc.writeError
    console.warn("longhand.page: " + svc.notePath + " refused (" + why + "); its words kept in " + where)
    svc.letGo()
    root.showHint("could not save it (" + why + "): its words are kept in " + where.replace(Quickshell.env("HOME"), "~"))
    Qt.callLater(root.openPending)
  }
  FileView {
    id: asideFile
    atomicWrites: true
    printErrors: false
    onSaved: root.asideDone(true)
    onSaveFailed: root.asideDone(false)
  }

  function openPending() {
    if (root.pendingStamp === "" && !root.pendingFile) return
    root.flush()
    if (svc.saving) return
    if (root.pendingStamp !== "") {
      var s = root.pendingStamp
      root.pendingStamp = ""
      svc.openDate(s)
    } else {
      var f = root.pendingFile
      root.pendingFile = null
      svc.openFile(f.rel, f.readOnly)
    }
  }

  // ------------------------------------------------------------ search

  // Words selected in one line are what is looked for (2026-11-27), as the
  // PDF's find already did.
  function openSearch() {
    if (!root.searchOpen) {
      root.searchFrom = editor.cursorPosition
      root.used("find")
      var sel = editor.selectedSpan()
      var words = sel ? editor.text.slice(sel.a, sel.b) : ""
      if (words.trim() !== "" && words.indexOf("\n") < 0) { root.searchFrom = sel.a; searchField.text = words }
    }
    root.searchOpen = true
    searchField.forceActiveFocus()
    searchField.selectAll()
    root.runSearch()
  }

  property int matchesFolded: 0     // matches in lines folded away (Focus.js), not stepped to
  property int firstFolded: -1      // where the first of them is, for "in folded lines" to go to
  property int matchFrom: -1        // after a replace: the next match is the one from here on

  // Every occurrence in the words as drawn: emphasis markers and a link's
  // hidden address are not in them, so "read chapter" finds `read
  // **chapter 3**` (editor.drawnWords), and a citation is found by what it
  // shows, "Gero 1996", as well as by its key. Case and accents aside
  // (Find.js): "uber" finds "Über". The current match starts as the first
  // one at or after where the search began. With one project's lines
  // shown, those folded away are counted, not stepped to: a match there
  // was scrolled to as a fold's seam, with nothing to see (2026-11-27).
  function runSearch() {
    var q = searchField.text
    var out = []
    var folded = 0, firstFolded = -1
    if (Find.folded(q) !== "") {
      var rows = editor.rows
      for (var i = 0; i < rows.length; i++) {
        var r = rows[i]
        if (r.blank) continue
        var hits = Find.inWords(editor.drawnWords(i) || { text: r.body }, q)
        var base = r.start + r.prefixLen
        for (var h = 0; h < hits.length; h++) {
          if (!editor.isShown(i)) { folded++; if (firstFolded < 0) firstFolded = base + hits[h].a; continue }
          out.push({ start: base + hits[h].a, end: base + hits[h].b })
        }
      }
    }
    var from = root.matchFrom >= 0 ? root.matchFrom : root.searchFrom
    var idx = -1
    for (var k = 0; k < out.length; k++) if (out[k].start >= from) { idx = k; break }
    if (idx < 0 && out.length > 0) idx = 0
    root.matches = out
    root.matchesFolded = folded
    root.firstFolded = firstFolded
    root.matchIndex = idx
    root.revealMatch()
  }

  // "3 in folded lines", clicked: the whole day again, on the first of them.
  function showFolded() {
    var at = root.firstFolded
    if (at < 0) return
    root.unfocus()
    root.matchFrom = at
    root.runSearch()
  }

  // Find and replace (2026-12-09): a second box under find's, what each
  // match becomes. Only a match whose text is the words looked for is
  // replaced (Find.plain): one across a bold word's markers or behind a
  // citation's label is stepped over and said, so a replace never breaks
  // the formatting or a link. Each replace is one step to undo, all of
  // them at once too.
  function openReplace() {
    if (!root.searchOpen) root.openSearch()
    root.replaceOpen = true
    replaceField.forceActiveFocus()
    replaceField.selectAll()
  }
  function replaceOne() {
    if (editor.readOnly) { root.showHint("read only: nothing here is replaced"); return }
    var m = root.matches[root.matchIndex]
    if (!m) return
    var q = searchField.text, w = replaceField.text
    if (!Find.plain(editor.text, m.start, m.end, q)) {
      root.showHint("this one crosses formatting or a link: change it in the note")
      root.stepMatch(1)
      return
    }
    root.used("find", "replace")
    editor.snapshot(true)
    editor.replace(m.start, m.end, w)
    root.matchFrom = m.start + w.length
    root.runSearch()
  }
  function replaceAll() {
    if (editor.readOnly) { root.showHint("read only: nothing here is replaced"); return }
    var q = searchField.text, w = replaceField.text
    var edits = [], left = 0
    for (var k = 0; k < root.matches.length; k++) {
      var m = root.matches[k]
      if (Find.plain(editor.text, m.start, m.end, q)) edits.push({ a: m.start, b: m.end, s: w })
      else left++
    }
    var folded = root.matchesFolded
    if (edits.length === 0) { root.showHint(root.matches.length === 0 ? "no match" : "each one crosses formatting or a link: change them in the note"); return }
    root.used("find", "replace-all")
    editor.snapshot(true)
    editor.applyEdits(edits)
    root.matchFrom = -1
    root.runSearch()
    root.showHint(edits.length + " replaced" + (left > 0 ? " · " + left + " left, across formatting or a link" : "")
      + (folded > 0 ? " · " + folded + " in folded lines left" : "") + " · " + root.keyName("undo") + " takes it back")
  }

  function stepMatch(d) {
    var n = root.matches.length
    if (n === 0) return
    root.matchIndex = (root.matchIndex + d + n) % n
    root.revealMatch()
  }

  function revealMatch() {
    var m = root.matches[root.matchIndex]
    if (!m) return
    var r = editor.rectAt(m.start)
    if (!r) return
    var pad = r.height * 2
    flick.ensureVisible(Qt.rect(r.x, Math.max(0, r.y - pad), r.width, r.height + pad * 2))
  }

  // Ctrl+Enter lands on the match, selected; Esc goes back where it was.
  // `how`: "select" lands on the match selected (Ctrl+Enter), "stay" with
  // the cursor at it (Esc, as browsers and editors leave you), "back" where
  // the search began (Shift+Esc). Without a match every way goes back.
  // "here" leaves the cursor alone: Esc from the note, after a click into
  // it while find was open.
  function closeSearch(how) {
    var m = root.matches[root.matchIndex]
    root.searchOpen = false
    root.replaceOpen = false
    root.matches = []
    root.matchesFolded = 0
    root.firstFolded = -1
    root.matchFrom = -1
    root.matchIndex = -1
    if (how === "here") return
    if (how === "select" && m) editor.select(m.start, m.end)
    else if (how === "stay" && m) editor.setCursor(m.start, true)
    else editor.setCursor(root.searchFrom, true)
  }

  function sendChat() {
    var raw = String(margin.chatFieldRef.text || "")
    if (root.answering && raw.trim() !== "") {
      root.showHint("the agent is still answering · " + root.keyName("marginBack") + " stops it")
      return
    }
    var msg = root.composed("margin", raw)
    if (msg === "" || root.currentHash === "") return
    // A block's reply in the margin: what is written goes to the one chat,
    // the block attached (2026-12-01).
    if (root.marginOpen && !root.talkOpen) { root.aboutToDay(root.currentHash, true); return }
    // Not sent, and not cleared: a private note's chat would wait forever.
    if (!root.agentOn) { root.showHint(root.agentOffWhy("note")); return }
    var savedReplies = root.marginReplies.slice()
    var savedRefs = root.marginRefs.slice()
    var mentions = margin.chatFieldRef.liveMentions.slice()
    var rec = root.currentRecord
    margin.chatFieldRef.text = ""
    root.clearReplies("margin")
    root.pendingChat = { hash: root.currentRec, mark: root.currentHash, text: msg, raw: raw, replies: savedReplies, savedRefs: savedRefs,
                         mentions: mentions, subject: root.marginSubject, base: rec && rec.chat ? rec.chat.length : 0,
                         refs: savedRefs.map(function (r) { return { date: r.date || "", hash: r.hash || "", file: r.file || "", kind: r.kind, head: r.head } }) }
    root.requestChat(root.currentRec, msg, root.currentHash, root.takeMarginRefs())
  }
  // The chips a task's or a block's message carries besides its own
  // thing, as the runner reads them; the box lets go of them.
  function takeMarginRefs() {
    var refs = root.marginRefs.map(function (r) {
      return r.file ? { file: r.file } : r.hash ? { date: r.date, hash: r.hash } : { date: r.date, line: r.line }
    })
    if (refs.length > 0) root.used("chip", "sent-margin-" + refs.length)
    root.marginRefs = []
    return refs
  }
  // In a task's or a block's box: the `@` list's keys, then Backspace in
  // the empty box letting go of the last chip it added. True when taken.
  function marginMentionKey(event) {
    var m = root.dayMention
    if (m && m.margin && m.items.length > 0) {
      if (Sc.hit(event, "mentionUp")) { root.dayMentionFocus = Math.max(0, root.dayMentionFocus - 1); return true }
      if (Sc.hit(event, "mentionDown")) { root.dayMentionFocus = Math.min(m.items.length - 1, root.dayMentionFocus + 1); return true }
      if (Sc.hit(event, "mentionPick") || Sc.hit(event, "mentionClass")) { root.pickDayMention(root.dayMentionFocus); return true }
      if (Sc.hit(event, "mentionClose")) { root.dayMention = null; return true }
    }
    if (root.mentionNothing(event)) return true
    root.unmarkChip("margin", event)
    if (root.chipKey("margin", event, margin.chatFieldRef, root.marginRefs.length, function () {
      var r = root.marginRefs[root.marginRefs.length - 1]
      if (r) margin.chatFieldRef.dropMention(root.refKey(r))
      root.marginRefs = root.marginRefs.slice(0, -1)
      root.used("chip", "removed")
    })) return true
    return false
  }

  // The runner has written the turn the page was holding: let go of it, so
  // the message is never drawn twice.
  function settleChat() {
    var p = root.pendingChat
    if (!p) return
    var rec = agent.record(p.hash)
    var turns = (rec && rec.chat) || []
    for (var i = turns.length - 1; i >= Math.min(p.base || 0, turns.length); i--)
      if (turns[i].role === "student" && turns[i].text === p.text) {
        root.pendingChat = null
        // Its answer with it: the run is only ending, and the block it was
        // asked from (the run's own hash, `mark`) is no longer away.
        var ran = root.runningHash.split(",")
        if (root.running && turns[i + 1] && (ran.indexOf(p.hash) >= 0 || ran.indexOf(p.mark || "") >= 0)) {
          root.runAnswered = true
          root.sending = root.sending.filter(function (h) { return h !== p.mark && h !== p.hash })
          root.scheduleRepaint()
        }
        root.openFromTurn(turns[i + 1])
        return
      }
  }

  // ------------------------------------------------------------ services

  Service {
    id: svc
    onConfiguredChanged: root.afterSetup()
    onNotesMoved: root.notesMoved()
    // A model chosen in Settings after "not now" (it is open only then, not
    // while the page starts): what the agent's side reads at the start, read now.
    onAgentModelChanged: if (agentModel && root.settingsOpen) { agent.reload(); root.loadHorizon() }
    // Another note in the sheet: the whole of it (a project's part is
    // asked for again by openSection, once it has loaded).
    onFilePathChanged: editor.focusTag = ""
    // A new day: yesterday's sessions are behind, so the runner is asked
    // which come next (a page left open overnight, 2026-11-23).
    onTodayChanged: if (root.projectsListed.length > 0) root.refreshProjects()
    onLoaded: { root.applyText(svc.body); root.reconcilePending = true; root.startCheck(); root.reconcile(); root.openPass(); root.datedSeen = root.datedLines(editor.text); root.refreshDated()
                if (root.pendingOpen !== "") Qt.callLater(root.takePendingOpen) }
    // A write that never said it landed, written again (Service.unstick).
    onStall: root.showHint("a save did not land: writing it again")
    // A write the system refused, said once; it is tried again until it lands.
    onWriteFailed: function (why) { root.showHint("could not save (" + why + "): your words stay here, and it is tried again") }
    onRefused: root.setAside()
    onToolWarningChanged: if (toolWarning !== "") root.showHint(toolWarning)
    onExternalChange: function (before) { root.takeOutside(before); root.reconcilePending = true; root.startCheck(); root.reconcile(); root.notesChanged(); root.datedSeen = root.datedLines(editor.text); root.refreshDated() }
    onGoneOutside: root.showHint(svc.readOnly ? "this note was deleted or moved outside the page"
      : "this note was deleted or moved outside the page — its words stay here, and the next one typed writes it back")
    onSavedNow: {
      root.notesChanged()
      root.refreshDatedIfChanged()
      // The list once the save it waited for has landed — and, while the
      // dashboard shows, after any save: one that lands after a read began
      // may hold a line the read did not see (a line written and the
      // dashboard opened at once, missing once in forty runs: plan.md
      // item 17).
      if (root.tasksAfterSave || root.dashOpen) { root.tasksAfterSave = false; root.refreshTasks() }
      if (root.exportAfterSave) { root.exportAfterSave = false; root.listExport() }
      root.runCheck()
      if (root.pendingStamp !== "" || root.pendingFile) Qt.callLater(root.openPending)
      root.launchQueued()
    }
  }

  ThemeColors {
    id: pal
    // On Omarchy, the theme kept for Longhand (or the one Settings' list is
    // on), its colors.toml in the mode it is shown in; empty to follow Omarchy.
    file: root.themesHere ? "" : root.themeFileOf(root.themeShown)
  }
  Paper { id: paperPart; page: root }
  ReadToday { id: readTodayPart; page: root }
  // What was read on each day, for the sidebar's READ list (ReadToday.qml):
  // false while a read is under way, so it is asked again a moment later.
  function readDaysRun() {
    if (readDaysProc.running) return false
    readDaysProc.command = [svc.readBin, "days"]
    readDaysProc.running = true
    return true
  }
  Process {
    id: readDaysProc
    stdout: StdioCollector {
      id: readDaysOut
      onStreamFinished: { try { root.readToday.days = JSON.parse(readDaysOut.text).days || ({}) } catch (e) {} }
    }
  }

  Deadlines {
    id: dl
    onItemsChanged: { root.reconcile(); root.checkAccept(); if (!tickSettle.running) root.settleDoneNow() }
    onChanged: root.scheduleCheck()
    onIdle: {
      var waiting = root.afterWrites
      root.afterWrites = []
      for (var i = 0; i < waiting.length; i++) waiting[i]()
      if (root.checkWanted) root.runCheck()
    }
  }

  AgentState {
    id: agent
    config: svc.config
    date: svc.noteDate
    off: !root.dayNote
    onStateChanged: { root.scheduleRepaint(); root.checkAccept(); root.settleChat(); root.settleDay() }
  }
  // Today's state, for the one chat whatever the middle shows (2026-12-01):
  // read only while the middle is not today's note, which `agent` reads.
  AgentState {
    id: todayAgent
    config: svc.config
    off: root.oneStateShared
    onStateChanged: root.settleDay()
  }

  Process {
    id: runner
    property string said: ""
    // `said` is not emptied here: a run that ends with another waiting
    // starts that one before what it said is read (below, a moment later),
    // and the reason it failed went with it (2026-11-20). Each way out of
    // `onExited` empties it instead.
    onRunningChanged: if (running) root.runnerPhase = ""
    stderr: SplitParser {
      onRead: function (line) {
        var ph = Queue.phase(line)
        if (ph !== "") { root.runnerPhase = ph; return }
        if (line.trim() !== "") {
          runner.said = (runner.said ? runner.said + "\n" : "") + line
          console.warn("longhand.page runner: " + line)
        }
      }
    }
    stdout: StdioCollector {
      onStreamFinished: if (text.trim() !== "") console.log("longhand.page runner: " + text.trim())
    }
    // A run that fails says so. It used to fail in silence: opencode moved
    // its flags under the runner on 2026-10-15 and every pass of that day
    // died unseen, the page looking exactly as it does when the agent has
    // nothing to say. Silence is now only ever an answer, never a fault.
    onExited: function (code, status) {
      root.running = false
      root.runAnswered = false
      root.runnerPhase = ""
      // The day's answer may have proposed: its cards are the dashboard's items.
      if (root.runningHash === "day") { Qt.callLater(root.refreshProposals); Qt.callLater(root.refreshTasks) }
      // …and so may a block's chat: a day or a drop is in the one list.
      else if (runner.command[1] === "chat") Qt.callLater(root.refreshProposals)
      if (root.runningHash.indexOf("note:") === 0) noteTalkFile.reload()
      var ran = root.runningHash
      root.runningHash = ""
      // Stopped on purpose: not a fault, and said already.
      if (root.runnerStopAsked) { root.runnerStopAsked = false; Qt.callLater(function () { runner.said = "" }) }
      else if (code !== 0) Qt.callLater(function () { root.runnerFailed(ran) })
      else Qt.callLater(function () {
        var fb = Queue.fallback(runner.said)
        // An ask the agent had nothing for is said to be so: an ask is
        // never met with silence (2026-11-29).
        var quiet = Queue.quiet(runner.said) ? "the agent has nothing to add to this" : ""
        runner.said = ""
        if (fb !== "" || quiet !== "") root.showHint(quiet !== "" && fb !== "" ? quiet + " (" + fb + ")" : quiet || fb)
      })
      agent.reload()
      root.launchQueued()
      if (!root.running) root.doneSending()
    }
  }

  Process {
    id: acceptProc
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("longhand.page accept: " + text.trim()) }
    // A deadline moved or added in the store: its line follows (the check),
    // and so does the dashboard.
    onExited: function (code, status) {
      agent.reload()
      if (code === 0) root.startCheck()
      if (root.talkThread !== "") {
        root.fetchTalk()
        root.refreshTasks()
      }
    }
  }

  // The list as the runner reads it. A read that fails keeps the list it
  // had, and says why (`tasksError`), rather than showing "nothing open"
  // over boxes it could not read (2026-11-27); until the first read,
  // the dashboard says it is reading (`tasksRead`).
  property bool tasksRead: false
  property string tasksError: ""

  Process {
    id: sectionsProc
    property string tag: ""
    stdout: StdioCollector {
      onStreamFinished: {
        // An answer for a project already left, or another one: not drawn.
        if (!root.projectOpen || sectionsProc.tag !== root.projectTag) return
        var prev = root.sections[root.sectionFocus]
        // A read that failed keeps the list as it was and says so; it
        // emptied it, which looked like a project with nothing in it.
        var got = null
        try { got = JSON.parse(text) } catch (e) { got = null }
        if (!Array.isArray(got)) { if (text.trim() !== "" || root.sections.length > 0) root.showHint("#" + root.projectTag + "'s sections could not be read again"); return }
        root.sections = got
        var at = Say.sameSection(got, prev)
        root.sectionFocus = at >= 0 ? at : Math.min(root.sectionFocus, Math.max(0, got.length - 1))
      }
    }
    onExited: function (code, status) { if (root.sectionsAgain) { root.sectionsAgain = false; Qt.callLater(root.refreshSections) } }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("longhand.page sections: " + text.trim()) }
  }

  // One-line rewrite of another day's note when a task is ticked from
  // the panel. Atomic, and only ever the line the student pointed at.
  // Another day's note, rewritten for the facts the dashboard changes: a
  // tick, a do-date, a priority, a drop. One line, atomic, and never a line the student did not point at.
  FileView {
    id: editFile
    // Edits waiting, in the order asked: { task, how, arg }. One file is
    // open at a time; the edits for it are applied together, and the next
    // file is opened once it is written.
    property var queue: []
    property bool busy: false   // a file open or being written
    property string writing: "" // the edited text, written a tick after it is read
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var mine = editFile.queue.filter(function (q) { return q.task.file === editFile.path })
      if (mine.length === 0) { editFile.nextFile(); return }
      editFile.queue = editFile.queue.filter(function (q) { return q.task.file !== editFile.path })
      var lines = text().split("\n")
      var changed = false
      var missed = []
      for (var k = 0; k < mine.length; k++) {
        var tk = mine[k].task
        if (mine[k].how === "insert") {
          // A new box of the agent's (a deadline found in the writing).
          var ins = root.insertAt(lines, mine[k].arg.tag)
          lines.splice(ins, 0, mine[k].arg.line)
          changed = true
          continue
        }
        var tagged = tk.anchor > 0 ? Bound.anchors(lines.join("\n"))[tk.anchor] : null
        var withTid = tk.tid ? lines.map(function (l, n) { var b = Task.parse(l); return b && b.tid === tk.tid ? n : -1 })
                                       .filter(function (n) { return n >= 0 }) : []
        var at = withTid.length === 1 ? withTid[0]
          : tk.anchor > 0 ? (tagged ? tagged.line : -1) : Task.findWords(lines, tk.line, tk.text)
        // Its line is gone or its words changed since the list was read: said,
        // never done to another line (until 2026-11-27 it was dropped
        // silently, after the tick had been seen and heard).
        if (at < 0) { missed.push(tk); continue }
        if (mine[k].how === "remove") { lines.splice(at, 1); changed = true; continue }
        if (mine[k].how === "under") {
          // A line under the box, after what it has (the card's, 2026-12-01).
          if (/^\s*>/.test(lines[at])) { missed.push(tk); continue }
          var lastAt = root.lastDetailLine(lines, at)
          lines.splice(lastAt + 1, 0, root.underLine(lines, at, lastAt, mine[k].arg))
          changed = true
          continue
        }
        var next = root.applyEdit(lines[at], mine[k].how, mine[k].arg)
        if (next !== lines[at]) { lines[at] = next; changed = true }
      }
      if (missed.length > 0) root.showHint("“" + Say.taskTitle(missed[0]) + "” is not in its note as it was — nothing changed; the list is read again")
      // Written a tick later, and the next file opened once that write has
      // landed. Until 2026-12-09 the write went from in here: Quickshell
      // then lets go of it (its `saved` never comes), and an edit queued
      // meanwhile for the same file read it again while that write was
      // still on its way, and wrote the older text back over it.
      if (!changed) { Qt.callLater(editFile.nextFile); return }
      editFile.writing = lines.join("\n")
      Qt.callLater(editFile.writeOut)
    }
    onSaved: if (editFile.busy) Qt.callLater(editFile.nextFile)
    onSaveFailed: {
      root.showHint("could not write " + String(editFile.path).split("/").pop() + " — nothing changed in it")
      if (editFile.busy) Qt.callLater(editFile.nextFile)
    }
    function writeOut() {
      // Quickshell writes nothing, and says nothing, for the text it holds.
      if (editFile.text() === editFile.writing) { editFile.nextFile(); return }
      setText(editFile.writing)
    }
    onLoadFailed: {
      var lost = editFile.queue.filter(function (q) { return q.task.file === editFile.path })
      editFile.queue = editFile.queue.filter(function (q) { return q.task.file !== editFile.path })
      if (lost.length > 0) root.showHint("could not open " + String(editFile.path).split("/").pop() + " — nothing changed in it")
      editFile.nextFile()
    }

    function add(task, how, arg) {
      editFile.queue = editFile.queue.concat([{ task: task, how: how, arg: arg }])
      if (!editFile.busy) editFile.open(task.file)
    }
    function nextFile() {
      editFile.busy = false
      Qt.callLater(root.refreshTasks)
      if (root.talkThread !== "" && root.talkId < 0) Qt.callLater(root.fetchTalk)
      root.scheduleCheck()
      if (editFile.queue.length > 0) editFile.open(editFile.queue[0].task.file)
    }
    function open(file) {
      editFile.busy = true
      if (editFile.path === file) editFile.reload()
      else editFile.path = file
    }
  }


  // The student's word on a reply: helpful or not (the improvement loop,
  // docs/agent.md). The same word again takes it back. Shown at once, kept
  // by the runner with the prompt and model that made the reply.
  property var ratingNow: ({})   // block hash -> "up" | "down" | "none", until the state says so
  function rateReply(value) {
    var rec = root.currentRecord
    if (!rec || !rec.reply || root.currentRec === "") return
    var was = root.ratingNow[root.currentRec] || (rec.rating ? rec.rating.value : "")
    var v = was === value ? "none" : value
    var m = {}
    for (var k in root.ratingNow) m[k] = root.ratingNow[k]
    m[root.currentRec] = v
    root.ratingNow = m
    root.runInTurn(rateProc, [svc.runner, "rate", v, "--hash", root.currentRec, "--date", svc.noteDate])
    root.used("rate", v)
  }
  // The answers of a block's own chat, each rated on its own turn
  // (`rate --hash --turn`): what the margin draws are the record's own
  // turns, so a turn's place is found among them.
  function marginTurnIndex(t) {
    var rec = root.currentRecord
    return rec && rec.chat && t ? rec.chat.indexOf(t) : -1
  }
  function marginTurnRatable(t) {
    return !!t && t.role === "agent" && !t.error && !!t.text && t.who !== "planner" && !t.elsewhere && root.marginTurnIndex(t) >= 0
  }
  function marginTurnRating(t) {
    var i = root.marginTurnIndex(t)
    if (i < 0) return ""
    var now = root.ratingNow[root.currentRec + "#" + i]
    if (now !== undefined) return now === "none" ? "" : now
    return t.rating ? t.rating.value : ""
  }
  function rateMarginTurn(t, value) {
    if (!root.marginTurnRatable(t)) return
    var i = root.marginTurnIndex(t)
    var v = root.marginTurnRating(t) === value ? "none" : value
    var m = {}
    for (var k in root.ratingNow) m[k] = root.ratingNow[k]
    m[root.currentRec + "#" + i] = v
    root.ratingNow = m
    root.runInTurn(rateProc, [svc.runner, "rate", v, "--hash", root.currentRec, "--turn", String(i), "--date", svc.noteDate])
    root.used("rate", "chat-" + v)
  }
  // The last answer the margin can rate: its chat's last, else the reply.
  readonly property var marginLastAnswer: {
    var rows = root.marginStream
    for (var i = rows.length - 1; i >= 0; i--) if (rows[i].turn && root.marginTurnRatable(rows[i].turn)) return rows[i].turn
    return null
  }
  function rateMarginLast(value) {
    if (root.marginLastAnswer) root.rateMarginTurn(root.marginLastAnswer, value)
    else root.rateReply(value)
  }
  function ratingOf(hash) {
    if (root.ratingNow[hash] !== undefined) return root.ratingNow[hash] === "none" ? "" : root.ratingNow[hash]
    var rec = agent.record(hash)
    return rec && rec.rating ? rec.rating.value : ""
  }
  Process {
    id: rateProc
    property var queue: []
    onExited: function (code, status) { agent.reload(); Qt.callLater(function () { root.nextInTurn(rateProc) }) }
  }

  // Looking at a reply for a moment marks it read — nothing else needs to.
  Process { id: ackProc }
  Timer {
    id: ackTimer
    interval: 1200
    onTriggered: {
      var rec = root.currentRecord
      if (rec && rec.state === "reply" && !rec.read && root.currentRec !== "") {
        ackProc.command = [svc.runner, "ack", "--hash", root.currentRec, "--date", svc.noteDate]
        ackProc.running = true
      }
    }
  }
  // One handler for the cursor's block changing: what the header may offer
  // to send, and the timer that marks a reply read once it has been looked at.
  onCurrentHashChanged: {
    root.refreshRec()
    root.currentTrigger = root.triggerForBlock(root.currentHash)
    ackTimer.restart()
  }

  Timer {
    id: saveTimer
    interval: 300
    onTriggered: root.flush()
  }

  // The daily folder, for the sidebar. Watched, so today's note appears as
  // soon as it is written.
  FolderListModel {
    id: dayFiles
    folder: svc.configured ? Links.fileUrl(svc.config.vault + "/" + svc.config.daily.dir) : ""
    nameFilters: ["*.md"]
    showDirs: false
    showDotAndDotDot: false
    onStatusChanged: if (status === FolderListModel.Ready) root.collectDays()
    onCountChanged: root.collectDays()
  }

  // The sessions move on while the sidebar stays open.
  Timer { interval: 300000; repeat: true; running: root.sidebarOpen && root.showing; onTriggered: root.refreshProjects() }

  Process {
    id: projectsProc
    property bool trusted: true
    property int asked: 0
    stdout: StdioCollector {
      onStreamFinished: {
        // A read cut short (asked again while running) says nothing; it
        // never empties the list under the keys.
        if (text.trim() === "") return
        try { root.projectsListed = root.withArchiveWant(JSON.parse(text) || [], projectsProc.trusted && projectsProc.asked === root.archiveAsked) } catch (e) { return }
        root.orderProjects()
      }
    }
    onExited: function (code, status) {
      // Asked again while it ran (an opening while the last one's fetch was
      // still going): what waits for the opening's fetch waits for that one,
      // not this (2026-11-25: the first pass and the plan went before the
      // fetch the opening asked for had begun). fetchPatience still lets
      // them go after 20 seconds.
      if (root.projectsAgain) { root.projectsAgain = false; Qt.callLater(root.refreshProjects); return }
      root.fetched()
    }
  }
  Timer { interval: 300000; running: root.usageBuf.length > 0; repeat: true; onTriggered: root.flushUsage() }

  // taught.json: which keys the page has named after a click, and how often
  // each came by key (docs/hints.md, C). The machine's state, not a choice.
  FileView {
    id: taughtFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/taught.json"
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try { var o = JSON.parse(text()); if (o && typeof o === "object") root.taught = o } catch (e) { console.warn("longhand.page taught.json: " + e) }
    }
  }

  // pane-widths.json: the agent's pane's two splits per screen width and
  // middle (the pane sized by hand, 2026-11-22). The machine's state.
  FileView {
    id: paneWidthsFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/pane-widths.json"
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try { var o = JSON.parse(text()); if (o && typeof o === "object") root.paneWidths = o } catch (e) { console.warn("longhand.page pane-widths.json: " + e) }
    }
  }

  // projects-used.json: when each project was last reached, four weeks of
  // it (Tags.byUse orders the sidebar's projects by it; plan.md item 19).
  // The machine's state, beside taught.json.
  FileView {
    id: projectUsesFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/projects-used.json"
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try { var o = JSON.parse(text()); if (o && typeof o === "object") { root.projectUses = o; root.orderProjects() } } catch (e) { console.warn("longhand.page projects-used.json: " + e) }
    }
  }

  // mentions-used.json: when each paper and note was last picked with `@`
  // or `[@` (Mention.js ranks by it), four weeks of it. The machine's state.
  FileView {
    id: mentionUsesFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/mentions-used.json"
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try { var o = JSON.parse(text()); if (o && typeof o === "object") root.mentionUses = o } catch (e) { console.warn("longhand.page mentions-used.json: " + e) }
    }
  }

  // keys.json: the keys the student moved (Shortcuts.js). A choice, so
  // beside config.json rather than with the machine's state; written by the
  // keys sheet, and read again when edited by hand.
  FileView {
    id: keysFile
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/longhand/keys.json"
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try {
        Sc.load(JSON.parse(text()))
        root.keysLoadError = ""
      } catch (e) {
        console.warn("longhand.page keys.json: " + e)
        root.keysLoadError = "keys.json could not be read — fix or delete it"
        if (root.keysOpen) root.keysNote = root.keysLoadError
      }
      root.keysVersion++
    }
    onLoadFailed: function (err) {
      if (err === FileViewError.FileNotFound) {
        Sc.load({})
        root.keysLoadError = ""
        root.keysVersion++
      } else {
        root.keysLoadError = "could not read keys.json: " + FileViewError.toString(err)
        if (root.keysOpen) root.keysNote = root.keysLoadError
      }
    }
    onSaveFailed: function (err) {
      root.keysNote = "could not write keys.json: " + FileViewError.toString(err)
      root.showHint(root.keysNote)
    }
    onFileChanged: reload()
  }

  // settings.json: what the Settings sheet set. The page's own file, as
  // keys.json is; the runner reads only the keys it allows from it.
  FileView {
    id: settingsFile
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/longhand/settings.json"
    blockLoading: true
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root.settingsData = root.readSettings()
    atomicWrites: true
    printErrors: false
    onSaved: root.settingsSaved(false)
    onSaveFailed: function (err) {
      root.settingsNote = "could not write settings.json: " + FileViewError.toString(err)
      root.showHint(root.settingsNote)
      root.settingsSaved(true)
    }
  }
  // A write that never says it is done must not hold back what waits on it.
  Timer { id: settingsSaveGuard; interval: 3000; onTriggered: root.settingsSaved(true) }

  // A moment for the keys to settle (a pane opening, the row it lands on)
  // before the pointer follows, so it moves once.
  Timer { id: warpTimer; interval: 40; onTriggered: root.warpNow() }

  // Which Longhand this is, and whether a newer one is out (Updates.qml).
  Updates { id: updater; svc: svc; onStatusRead: root.updatesRead() }

  FileView {
    id: noteTalkFile
    path: root.noteTalkPath
    watchChanges: true
    printErrors: false
    onLoaded: { try { root.noteTalk = JSON.parse(text()) } catch (e) { root.noteTalk = null } ; root.settleDay() }
    onLoadFailed: root.noteTalk = null
    onFileChanged: reload()
  }
  Timer { id: sizeTimer; interval: 40; onTriggered: root.probeSizes() }
  Process {
    id: indexProc
    stdout: StdioCollector {
      onStreamFinished: {
        var cut = String(svc.config.vault).replace(/[\/\\]+$/, "").length + 1   // a trailing slash in `vault` cut a letter off every path
        var paths = String(text).split("\n").filter(function (p) { return p !== "" }).map(function (p) { return p.slice(cut) })
        root.vaultIndex = Links.index(paths)
        root.vaultIndexAt = Date.now()
        root.vaultIndexVersion++
        // `@`'s list, open while the names were read: its notes now.
        if (root.mention && !root.mention.cite) root.updateMention()
        // A link that found nothing in the names read before: once more,
        // with the vault read again (a file added since the page opened).
        var again = root.followAgain
        root.followAgain = null
        if (again) {
          if (again.fromCard) { if (root.cardOpen) root.cardOpenItem(again.item, true) }
          else root.followLink(again.link, again.from, true)
        }
        var step = root.goAgain
        root.goAgain = 0
        if (step !== 0) root.goBack(step, true)
      }
    }
  }
  Process {
    id: autonomyProc
    // Asked while it ran (2026-11-26: a setting changed during a read was
    // never read, on a slow machine): once more when it ends.
    property bool again: false
    onExited: if (autonomyProc.again) { autonomyProc.again = false; Qt.callLater(function () { autonomyProc.running = true }) }
    // A read a change has overtaken (asked again while it ran) is not
    // drawn: it would put the old state back over the one just shown, and
    // the next Space would flip it the wrong way (2026-11-30).
    stdout: StdioCollector { onStreamFinished: { if (autonomyProc.again) return; try { root.autonomyData = JSON.parse(text); root.readFailed("autonomy", false) } catch (e) { root.readFailed("autonomy", true) } } }
  }

  // What Settings says about the agent: which prompts and models have
  // passed their evals, and the latest review.
  property var agentChecks: null
  // Which of Settings' reads did not come back as it should (2026-11-28,
  // the settings pass): said where the setting is, not left blank.
  property var settingsFailed: ({})
  function readFailed(what, failed) {
    if (!!root.settingsFailed[what] === failed) return
    var m = Object.assign({}, root.settingsFailed)
    if (failed) m[what] = true
    else delete m[what]
    root.settingsFailed = m
  }
  // A setting's line while it has no answer yet: being read, or why not.
  function sayUnread(what) {
    if (!svc.configured) return ""
    return root.settingsFailed[what] ? "Could not be read: longhand-agent " + what + " did not answer." : "Reading…"
  }
  // Whether Settings speaks of evals at all: once there are eval cases, or
  // a prompt has been checked against them. Before, "never checked" led
  // The agent's section on day one (2026-11-29).
  readonly property bool evalsKnown: {
    var c = root.agentChecks
    if (!c) return false
    var n = c.cases || {}
    for (var k in n) if (n[k] > 0) return true
    return (c.rows || []).some(function (r) { return r.checked === "passed" || r.checked === "failed" })
  }
  function sayEvalState(job) {
    var c = root.agentChecks
    if (!c) return ""
    var row = c.rows.filter(function (r) { return r.job === job && r.prompts === "installed" })[0]
    if (!row) return ""
    return (job === "margin" ? "Replies" : "Planning") + " · " + row.model + " · "
      + (row.checked === "passed" ? "passed its evals" : row.checked === "failed" ? "failed its last evals" : "not checked yet")
  }

  Process {
    id: talkProc
    property string said: ""
    onRunningChanged: if (running) { talkProc.said = ""; root.talkPhase = "" }
    stdout: StdioCollector {
      // The planner's answer is JSON (`talk`); the margin's is a line
      // (`chat`). Either way the conversation is read again.
      onStreamFinished: {
        try { root.talkAnswered(JSON.parse(text)) } catch (e) { root.refreshProposals() }
        root.fetchTalk()
      }
    }
    stderr: SplitParser {
      onRead: function (line) {
        var ph = Queue.phase(line)
        if (ph !== "") { root.talkPhase = ph; return }
        if (line.trim() !== "") {
          talkProc.said = (talkProc.said ? talkProc.said + "\n" : "") + line
          console.warn("longhand.page talk: " + line)
        }
      }
    }
    onExited: function (code, status) {
      root.talkPhase = ""
      if (root.talkStopAsked) {
        root.talkStopAsked = false
        root.pendingTalk = null
        talkProc.said = ""
        return
      }
      if (code !== 0) {
        var p = root.pendingTalk
        root.pendingTalk = null
        Qt.callLater(function () {
          var first = Queue.failure(talkProc.said)
          talkProc.said = ""
          // What was written, back in the box (or kept with its task's chat).
          var back = false
          if (p && root.talkOpen && p.thread === root.talkThread) back = root.giveBackSent("talk", p)
          else if (p) root.keepMarginDraft("talk:" + p.thread, p)
          root.showHint("the agent could not answer" + (first === "" ? "" : ": " + root.sayPlanError(first))
            + (back ? " · what you wrote is back in the box" : p ? " · what you wrote waits in its chat's box" : ""))
          root.refreshProposals()
        })
        return
      }
      Qt.callLater(function () {
        var fb = Queue.fallback(talkProc.said)
        talkProc.said = ""
        if (fb !== "") root.showHint(fb)
      })
    }
  }

  // authors.json: who made each box and bullet, by day (docs/agent.md). The
  // layer's, beside the deadline store — never in the notes.
  FileView {
    id: authorsFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/authors.json"
    blockLoading: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try { root.authorsStore = JSON.parse(text()) || {} } catch (e) { root.authorsStore = {} }
      if (svc.ready) root.restoreAuthors(editor.text)
    }
  }
  Timer {
    id: authorsSave
    interval: 800
    onTriggered: authorsFile.setText(JSON.stringify(root.authorsStore, null, 1) + "\n")
  }

  FileView {
    id: threadsFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/threads.json"
    blockLoading: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try { root.threadsStore = JSON.parse(text()) || {} } catch (e) { root.threadsStore = {} }
      if (svc.ready) root.restoreThreads(editor.text)
    }
  }
  Timer {
    id: threadsSave
    interval: 800
    onTriggered: threadsFile.setText(JSON.stringify(root.threadsStore, null, 1) + "\n")
  }


  // The sheet stops waiting a little before Hyprland would leave the submap.
  Timer {
    id: hyprListenTimer
    interval: 25000
    onTriggered: if (root.keysListen && root.keysListen.hypr) { root.stopListening(); root.keysNote = "stopped waiting for a key — Enter to try again" }
  }

  // The zoom step and the dashboard's last visit survive restarts. Machine
  // state, not config, and never in the vault.
  FileView {
    id: zoomFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/longhand/page.json"
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try {
        var st = JSON.parse(text())
        var z = Number(st.zoom)
        if (isFinite(z) && z >= 0.5 && z <= 3) root.zoom = z
        if (typeof st.dashSeen === "number") root.dashSeenId = st.dashSeen
        if (st.chatSeen && typeof st.chatSeen === "object") root.chatSeen = st.chatSeen
        if (Array.isArray(st.dashLens)) root.dashLens = st.dashLens.filter(function (t) { return typeof t === "string" })
        // By day and by kind gave way to the week and the board (2026-12-01):
        // a page that used them opens on the week, once (`dashViews`).
        var known = st.dashViews === 1 ? root.dashOrders.concat(["date", "ask"]) : root.dashOrders
        if (known.indexOf(st.dashOrder) >= 0) root.dashOrder = st.dashOrder
        if (st.welcome === true) root.welcome = true     // never put out by a read: only by typing
        root.railBeside = st.railBeside === true
        root.railFolded = st.railFolded === true
        if (st.dayOrder && typeof st.dayOrder === "object") root.dayOrder = st.dayOrder
        if (Array.isArray(st.recent)) root.recentRels = st.recent.filter(function (r) { return typeof r === "string" }).slice(0, 12)
        // A month gone by takes its band's fold with it.
        if (st.dashFolds && typeof st.dashFolds === "object") {
          var folds = {}, month = "m" + Qt.formatDate(new Date(), "yyyy-MM")
          for (var id in st.dashFolds) if (!(/^m\d{4}-\d\d$/.test(id) && id < month)) folds[id] = !!st.dashFolds[id]
          root.dashFolds = folds
        }
      } catch (e) {}
    }
  }

  // The zoom level shows in the header for a moment after it changes.
  Timer { id: zoomHint; interval: 1500 }
  readonly property alias zoomHintRef: zoomHint    // NoteHeader.qml's zoom word

  Timer {
    id: hintTimer
    interval: 6000
    onTriggered: root.hint = ""
  }

  Timer {
    id: tipCool
    interval: 300
    onTriggered: root.tipWarm = false
  }

  Timer {
    id: ctrlWait
    interval: 700
    onTriggered: root.ctrlShow()
  }

  // ------------------------------------------------------------ window

  // The pad (2026-12-10): a layer in the screen's bottom-right corner,
  // the size of the pad, so the windows around it stay in view and take
  // the pointer; the keys stay in it until it is put away.
  PanelWindow {
    id: panel
    visible: root.overlayOpen
    anchors { bottom: true; right: true }
    margins { bottom: root.padGap; right: root.padGap }
    implicitWidth: root.padWidth
    implicitHeight: root.padHeight
    color: "transparent"
    WlrLayershell.namespace: "longhand-page"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    // Where the overlay covers the screen (shim PanelWindow on GNOME, KDE,
    // Sway), around the pad: lightly dimmed, and a click there puts it away.
    Rectangle {
      anchors.fill: parent
      visible: root.padInScreen
      color: Qt.rgba(0, 0, 0, 0.16 * (1 - root.padShift / Math.max(1, root.padWidth + root.padGap * 2)))
      MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }
  }

  // The alongside shape: an ordinary window, tiled and moved with the
  // keys the student already has. Closing it from the compositor closes
  // the page.
  FloatingWindow {
    id: win
    visible: root.windowOpen
    title: root.windowTitle
    color: root.sheetColor
    Behavior on color { ColorAnimation { duration: 240 } }
    // Hyprland tiles it; Windows opens it at this size the first time,
    // wide enough for the note and one pane beside it (2026-11-27: at 680
    // the chat opened over a note at its floor).
    implicitWidth: Style.space((root.onWindows || root.onMac) ? 1100 : 680)
    implicitHeight: Style.space(900)
    minimumSize: Qt.size(Style.space(360), Style.space(300))
    onVisibleChanged: {
      if (visible) Qt.callLater(root.focusPinned)
      else if (root.windowOpen) {
        // Closed from the compositor (a Mac's red button): put away as
        // putAway puts it.
        root.stopListening()
        root.leftLine(root.lastLine)
        root.flush()
        if (pdfPane) pdfPane.keep()
        root.windowOpen = false
      }
    }

    // The sheet is on the overlay for now; it comes back here when that
    // closes.
    Text {
      anchors.centerIn: parent
      visible: root.overlayOpen
      textFormat: Text.PlainText
      text: "on the overlay · " + root.keyName("close") + " brings it back"
      color: root.faint
      font.family: root.fontFamily
      font.styleName: root.fontStyle
      font.pixelSize: root.fs(Style.font.bodySmall)
    }
  }

  // One content tree, whichever window is showing.
  FocusScope {
    id: content
    parent: root.overlayOpen ? panel.contentItem : win.contentItem
    // The pad fills its layer, or stands in the corner of an overlay that
    // covers the screen; it slides in from the right edge (padShift).
    x: root.padInScreen ? parent.width - root.padWidth - root.padGap : 0
    y: root.padInScreen ? parent.height - root.padHeight - root.padGap : 0
    width: root.padInScreen ? root.padWidth : parent ? parent.width : 0
    height: root.padInScreen ? root.padHeight : parent ? parent.height : 0
    z: 1
    transform: Translate { x: root.overlayOpen ? root.padShift : 0 }
    focus: true
    onWidthChanged: if (!root.canBothPanes && root.sidebarOpen && root.rightView !== "") root.ensureRoomFor(root.here === "left" ? "left" : "right")
    // Ctrl let go, wherever the keys are: a release no pane takes comes
    // up to here.
    Keys.onReleased: function (event) { if (event.key === Qt.Key_Control) root.ctrlLetGo() }

    // The keys in no pane at all: Hyprland has the window, but nothing in
    // it was given them (the place they were went away). Then a window
    // coming to the front, or a key pressed, puts them back in the middle,
    // and that key's page-wide meaning still counts (2026-11-17).
    function keysNowhere() {
      var f = content.Window.activeFocusItem
      return !f || f === content || f === content.parent
    }
    Window.onActiveChanged: Qt.callLater(function () {
      // Ctrl's release goes to the window that took the keys (Ctrl+Esc,
      // a click elsewhere): its keys shown would stay on screen; a wait for
      // a Hyprland/Windows key must end too, so the submap/hotkeys never stay stuck.
      if (!content.Window.active) { root.ctrlLetGo(); root.stopListening() }
      else if (content.keysNowhere()) root.focusCenter()
    })
    Keys.onPressed: function (event) {
      if (!content.keysNowhere()) return
      root.focusCenter()
      if (root.anywhereKey(event)) event.accepted = true
      else if (Sc.hit(event, "close")) { root.dismiss(); event.accepted = true }
    }

    // Nothing is dimmed behind the pad (2026-12-10): the scrim that faded
    // the screen behind the overlay went with the overlay's middle.

    // A PDF or a Markdown note dragged from Finder, Explorer or a file
    // manager onto the page: opened as the page opens a file given to it
    // (openGiven). A picture dropped on a note goes into it
    // (attachPicture, 2026-12-09), at the line it was dropped on. Anything
    // else is not taken, and the pointer says so.
    DropArea {
      id: fileDrop
      anchors.fill: parent
      z: 1000
      property string kind: ""
      function kindOf(path) {
        if (/\.(png|jpe?g|gif|webp|bmp|svg|avif)$/i.test(path)) return root.pictureFits() ? "picture" : ""
        return root.givenKind(path)
      }
      function given(drag) {
        var urls = drag.urls || []
        for (var i = 0; i < urls.length; i++) {
          var u = String(urls[i])
          if (u.indexOf("file:") !== 0) continue
          var path = decodeURIComponent(u.replace(/^file:\/\/(localhost)?/, ""))
          if (/^\/[A-Za-z]:\//.test(path)) path = path.slice(1)          // file:///C:/…
          if (fileDrop.kindOf(path) !== "") return path
        }
        return ""
      }
      onEntered: function (drag) {
        var path = fileDrop.given(drag)
        fileDrop.kind = fileDrop.kindOf(path)
        drag.accepted = path !== ""
        if (path !== "") drag.acceptProposedAction()
      }
      onExited: fileDrop.kind = ""
      onDropped: function (drop) {
        var path = fileDrop.given(drop)
        var kind = fileDrop.kindOf(path)
        fileDrop.kind = ""
        if (path === "") return
        drop.acceptProposedAction()
        if (kind !== "picture") { root.openGiven(path); return }
        var p = fileDrop.mapToItem(editor, drop.x, drop.y)
        if (p.y >= 0 && p.y < editor.height) {
          var h = editor.hitTest(p.x, p.y)
          if (editor.rows[h.i]) editor.placeAt(h.i, editor.rows[h.i].body.length)
        }
        root.attachPicture(path)
      }
      Rectangle {
        anchors.fill: parent
        anchors.margins: root.sp(8)
        visible: fileDrop.containsDrag && fileDrop.kind !== ""
        radius: root.overlayRadius
        color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.06)
        border.width: Math.max(1, root.sp(2))
        border.color: root.accent
        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: fileDrop.kind === "pdf" ? "open this PDF" : fileDrop.kind === "picture" ? "put this picture in the note" : "open this note"
          color: root.accent
          font.family: root.fontFamily
          font.styleName: root.fontStyle
          font.pixelSize: root.fs(Style.font.body)
        }
      }
    }

    // A click outside the sheet: on the overlay, outside the cards, it
    // dismisses; between two cards, or in the window beside the column, it
    // goes back to writing. Until 2026-11-27 a click a little short of the
    // sidebar closed the whole overlay (the shape pass).
    MouseArea {
      anchors.fill: parent
      onClicked: function (mouse) {
        if (root.alongside || root.pad || root.amongCards(mouse.x, mouse.y)) root.focusCenter()
        else root.dismiss()
      }
    }

    // The dashboard. It takes the sheet's place rather than sitting beside
    // it: a list is not prose and does not want the note's measure, so
    // it gets the width the window has. (Dashboard.qml)
    Loader { id: dashLoader; active: root.dashOpen; sourceComponent: Component { Dashboard { parent: content; page: root } } }

    // Settings (Ctrl+, or "settings" at the sidebar's foot): drawn like the keys
    // sheet, in the same column: calendars, the agent, sound. (SettingsSheet.qml)
    Loader { id: settingsSheetLoader; active: root.settingsOpen; sourceComponent: Component { SettingsSheet { parent: content; page: root } } }

    // What the agent knows: Settings' second view, in its place. (NotebookSheet.qml)
    Loader { id: notebookSheetLoader; active: root.settingsOpen && root.settingsView === "notebook"; sourceComponent: Component { NotebookSheet { parent: content; page: root } } }

    // What the agent may do: Settings' third view. (AutonomySheet.qml)
    Loader { id: autonomySheetLoader; active: root.settingsOpen && root.settingsView === "autonomy"; sourceComponent: Component { AutonomySheet { parent: content; page: root } } }
    // Which model answers: Settings' view of the first run's model question. (ModelSheet.qml)
    Loader { id: modelSheetLoader; active: root.settingsOpen && (root.settingsView === "model" || root.modelSheetSeen); onLoaded: root.modelSheetSeen = true; sourceComponent: Component { ModelSheet { parent: content; page: root; svc: root.noteService } } }
    // Where the notes are: the first run's folder question, from Settings.
    Loader { id: notesSheetLoader; active: root.settingsOpen && (root.settingsView === "notes" || root.notesSheetSeen); onLoaded: root.notesSheetSeen = true; sourceComponent: Component { ModelSheet { parent: content; page: root; svc: root.noteService; view: "notes" } } }
    // Who answers when the model cannot (2026-11-30, the settings page).
    Loader { id: fallbackSheetLoader; active: root.settingsOpen && (root.settingsView === "fallback" || root.fallbackSheetSeen); onLoaded: root.fallbackSheetSeen = true; sourceComponent: Component { ModelSheet { parent: content; page: root; svc: root.noteService; view: "fallback" } } }
    // How it feels, once a week: Settings' fourth view. (CheckinSheet.qml)
    Loader { id: checkinSheetLoader; active: root.settingsOpen && root.settingsView === "checkin"; sourceComponent: Component { CheckinSheet { parent: content; page: root } } }

    // What the agent may search: Settings' fourth view. (SearchSheet.qml)
    Loader { id: searchSheetLoader; active: root.settingsOpen && root.settingsView === "search"; sourceComponent: Component { SearchSheet { parent: content; page: root } } }

    // The themes, off Omarchy: Settings' list of them, each shown as it
    // is reached. (ThemeSheet.qml)
    Loader { id: themeSheetLoader; active: root.settingsOpen && root.settingsView === "theme"; sourceComponent: Component { ThemeSheet { parent: content; page: root } } }

    // The keys sheet (Ctrl+/, or "keys" at the sidebar's foot): every key the page
    // answers to, under where it works, each one movable. A list, so it
    // takes the dashboard's shape rather than the note's measure. (KeysSheet.qml)
    Loader { id: keysSheetLoader; active: root.keysOpen; sourceComponent: Component { KeysSheet { parent: content; page: root } } }

    // The switcher (Ctrl+O): a project by its letters, over whatever the
    // middle shows. (Switcher.qml)
    Loader { id: switcherLoader; active: root.switcherOpen; sourceComponent: Component { Switcher { parent: content; page: root } } }
    // A press outside it lets the switcher go, as outside a menu: on empty
    // chrome too, where nothing takes the keys from its field. The press
    // goes on to what is under it.
    MouseArea {
      anchors.fill: parent
      z: 89
      visible: root.switcherOpen
      onPressed: function (mouse) { mouse.accepted = false; root.closeSwitcher() }
    }

    // What's new, and the update: a card over the middle, as the switcher
    // is; a press outside it closes it. (WhatsNewSheet.qml)
    Loader { id: whatsNewLoader; active: root.whatsNewOpen; sourceComponent: Component { WhatsNewSheet { parent: content; page: root } } }

    // Adding a paper by its DOI or a link (Alt+N): a card over the middle,
    // as the update card is; a press outside it closes it. (AddPaperCard.qml)
    Loader { id: addPaperLoader; active: root.addOpen; sourceComponent: Component { AddPaperCard { parent: content; page: root } } }
    MouseArea {
      anchors.fill: parent
      z: 89
      visible: root.addOpen
      onPressed: function (mouse) { mouse.accepted = false; root.closeAddPaper() }
    }
    TextEdit { id: citeClip; visible: false; textFormat: TextEdit.PlainText }
    // A Zotero paper's card, while one with no PDF here is picked in the
    // project's list (ZoteroCard.qml): quiet, the keys stay in the list.
    Loader { id: zoteroCardLoader; active: root.zoteroCardPaper !== null; sourceComponent: Component { ZoteroCard { parent: content; page: root } } }

    // A task's card: one window over the darkened page (TaskCard.qml).
    Loader { id: taskCardLoader; active: root.cardOpen; sourceComponent: Component { TaskCard { parent: content; page: root } } }
    MouseArea {
      anchors.fill: parent
      z: 89
      visible: root.whatsNewOpen
      onPressed: function (mouse) { mouse.accepted = false; root.closeWhatsNew() }
    }

    // The sheet beside the note (2A, BesideSheet.qml).
    BesideSheet { id: besideSheet; page: root }

    BorderSurface {
      id: sheet
      visible: !root.dashOpen && !root.keysOpen && !root.settingsOpen && !(root.besidePlace && root.besidePlace.alone && besideSheet.front)
      x: root.sheetX
      y: (root.alongside || root.pad ? 0 : root.sheetMargin) + root.tabsH
      width: root.sheetWidth
      // Recentring for a pane slides, quickly. The width snaps: text
      // reflowing every frame reads as shaking. While the pane's edge is
      // dragged the note follows the hand directly, with no lag behind it.
      Behavior on x { enabled: root.paneLive <= 0; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      height: (root.alongside || root.pad ? content.height : content.height - root.sheetMargin * 2) - root.tabsH
      radius: root.alongside ? 0 : root.overlayRadius
      color: root.sheetColor
      Behavior on color { ColorAnimation { duration: 240 } }
      borderSpec: root.cardSpec
      padding: root.sheetPadding

      // A click on the sheet's margins is the keys into the middle, into
      // whatever shows there: the note sent them to the note even under a
      // PDF or the export, where it is hidden (2026-11-25, the mouse pass).
      MouseArea {
        anchors.fill: parent
        onClicked: root.focusCenter()
      }

      Item {
        anchors.fill: parent
        anchors.topMargin: sheet.contentTopInset
        anchors.rightMargin: sheet.contentRightInset
        anchors.bottomMargin: sheet.contentBottomInset
        anchors.leftMargin: sheet.contentLeftInset

        // The note's header line: the seal, the date, Back, the agent's
        // word and the saved dot. (NoteHeader.qml)
        NoteHeader { id: header; page: root }

        // A newer Longhand, in a quiet line under the date (UpdateLine.qml).
        UpdateLine {
          id: updateLine
          page: root
          anchors.top: header.bottom
          anchors.topMargin: visible ? root.sp(14) : 0
          anchors.left: parent.left
          anchors.right: parent.right
        }

        // The search line: only there while searching.
        Item {
          id: searchBar
          visible: root.searchOpen
          anchors.top: updateLine.bottom
          anchors.topMargin: root.searchOpen ? root.sp(16) : 0
          anchors.left: parent.left
          anchors.right: parent.right
          height: root.searchOpen ? searchField.implicitHeight + (root.replaceOpen ? root.sp(6) + replaceField.implicitHeight : 0) : 0

          TextField {
            FieldMenu { page: root; field: parent }
            id: searchField
            anchors.left: parent.left
            anchors.right: findTools.left
            anchors.rightMargin: root.sp(12)
            placeholderText: svc.filePath !== "" ? "find in this file" : svc.isToday ? "find in today's note" : "find in this day's note"
            font.family: root.fontFamily
            font.styleName: root.fontStyle
            font.pixelSize: root.fs(Style.font.body)
            foreground: root.foreground
            onTextChanged: if (root.searchOpen) { root.matchFrom = -1; root.runSearch() }
            Keys.onPressed: function (event) {
              if (root.anywhereKey(event)) { event.accepted = true; return }
              if (Sc.hit(event, "findGo")) root.closeSearch("select")
              else if (Sc.hit(event, "findNext")) root.stepMatch(1)
              else if (Sc.hit(event, "findPrev")) root.stepMatch(-1)
              else if (Sc.hit(event, "findClose")) root.closeSearch("stay")
              else if (Sc.hit(event, "findBack")) root.closeSearch("back")
              else if (Sc.hit(event, "find")) searchField.selectAll()
              else if (Sc.hit(event, "replace")) root.openReplace()
              else if (event.key === Qt.Key_Tab && root.replaceOpen) replaceField.forceActiveFocus()
              else return
              event.accepted = true
            }
          }

          // The count, and the mouse's ways to do what the keys do: the
          // match before, the next, close (2026-12-09). Each names its key
          // when the hand is on it.
          Row {
            id: findTools
            anchors.right: parent.right
            anchors.verticalCenter: searchField.verticalCenter
            spacing: root.sp(4)
            Text {
              id: searchCount
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: searchField.text === "" ? root.keyName("findNext") + " next · " + root.keyName("findPrev") + " back · " + root.keyName("findGo") + " go"
                : (root.matches.length === 0 ? "no match" : (root.matchIndex + 1) + " / " + root.matches.length)
              color: root.dim
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
            }
            // Matches in the lines folded away: a click shows the whole day,
            // on the first of them.
            Text {
              anchors.verticalCenter: parent.verticalCenter
              visible: searchField.text !== "" && root.matchesFolded > 0
              textFormat: Text.PlainText
              text: "· " + root.matchesFolded + " in folded lines"
              color: foldedArea.containsMouse && root.handOn ? root.accent : root.dim
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
              MouseArea {
                id: foldedArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.showFolded()
                Tip { host: root; shown: parent.containsMouse; text: root.tip("Show the whole day, on the first of them", "focusSection") }
              }
            }
            Item { width: root.sp(4); height: 1 }
            PageButton {
              page: root; quiet: true; small: true
              anchors.verticalCenter: parent.verticalCenter
              visible: root.matches.length > 1
              text: "↑"
              tip: root.tip("Previous match", "findPrev")
              onClicked: root.stepMatch(-1)
            }
            PageButton {
              page: root; quiet: true; small: true
              anchors.verticalCenter: parent.verticalCenter
              visible: root.matches.length > 1
              text: "↓"
              tip: root.tip("Next match", "findNext")
              onClicked: root.stepMatch(1)
            }
            PageButton {
              page: root; quiet: true; small: true
              anchors.verticalCenter: parent.verticalCenter
              text: "×"
              tip: root.tip("Close find, on the match", "findClose")
              onClicked: { root.closeSearch("stay"); root.focusCenter() }
            }
          }

          // What a match becomes (Ctrl+Alt+F): Enter replaces this one and
          // goes on, Ctrl+Alt+Enter every one, each one step to undo.
          TextField {
            FieldMenu { page: root; field: parent }
            id: replaceField
            visible: root.replaceOpen
            anchors.top: searchField.bottom
            anchors.topMargin: root.sp(6)
            anchors.left: parent.left
            anchors.right: replaceTools.left
            anchors.rightMargin: root.sp(12)
            placeholderText: "replace with"
            font.family: root.fontFamily
            font.styleName: root.fontStyle
            font.pixelSize: root.fs(Style.font.body)
            foreground: root.foreground
            Keys.onPressed: function (event) {
              if (root.anywhereKey(event)) { event.accepted = true; return }
              if (Sc.hit(event, "replaceAll")) root.replaceAll()
              else if (Sc.hit(event, "replaceOne")) root.replaceOne()
              else if (Sc.hit(event, "replace")) { root.replaceOpen = false; searchField.forceActiveFocus() }
              else if (Sc.hit(event, "findClose")) root.closeSearch("stay")
              else if (Sc.hit(event, "findBack")) root.closeSearch("back")
              else if (Sc.hit(event, "findPrev")) root.stepMatch(-1)
              else if (Sc.hit(event, "findNext")) root.stepMatch(1)
              else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) searchField.forceActiveFocus()
              else if (Sc.hit(event, "find")) { searchField.forceActiveFocus(); searchField.selectAll() }
              else return
              event.accepted = true
            }
          }
          Row {
            id: replaceTools
            visible: root.replaceOpen
            anchors.right: parent.right
            anchors.verticalCenter: replaceField.verticalCenter
            spacing: root.sp(4)
            PageButton {
              page: root; quiet: true; small: true
              anchors.verticalCenter: parent.verticalCenter
              text: "replace"
              tip: root.tip("Replace this match, and on to the next", "replaceOne")
              onClicked: root.replaceOne()
            }
            PageButton {
              page: root; quiet: true; small: true
              anchors.verticalCenter: parent.verticalCenter
              text: "all"
              tip: root.tip("Replace every match", "replaceAll")
              onClicked: root.replaceAll()
            }
          }
        }

        // Setup / error state: actionable guidance and Esc-dismissible so a
        // missing config.json or bad vault path never traps the overlay.
        FocusScope {
          id: problemCard
          visible: root.problem !== ""
          focus: visible
          anchors.top: searchBar.bottom
          anchors.topMargin: root.sp(24)
          anchors.left: parent.left
          anchors.right: parent.right
          height: problemCol.implicitHeight
          onVisibleChanged: if (visible && root.showing) Qt.callLater(problemCard.forceActiveFocus)
          // The page's own keys work here too (2026-11-25): settings, the
          // keys, the zoom, the window's shape.
          Keys.onPressed: function (event) {
            if (root.anywhereKey(event)) { event.accepted = true; return }
            if (svc.vaultMissing !== "" && Sc.hit(event, "problemNotes")) { root.chooseNotes(); event.accepted = true }
          }
          Keys.onEscapePressed: if (root.overlayOpen) root.dismiss()
          Column {
            id: problemCol
            width: parent.width
            spacing: root.sp(10)
            Text {
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: root.problem
              color: root.urgent
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.body)
            }
            // What to do about it, in the page (2026-12-09: it said to copy
            // config.example.json, a path only a clone has, and to edit
            // JSON). A folder moved or renamed: where it is now, chosen as
            // Settings → Your notes chooses it. Anything else wrong with the
            // config: where it is, and that Settings opens it.
            Text {
              visible: svc.configError !== ""
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: svc.vaultMissing !== "" ? "Moved or renamed? Choose where your notes are now; nothing in them changes."
                : "It is " + svc.configPath + ": Settings → Advanced opens it."
              color: root.dim
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
            }
            PageButton {
              visible: svc.vaultMissing !== ""
              page: root
              primary: true
              text: "Choose notes folder…"
              key: root.keyName("problemNotes")
              onClicked: root.chooseNotes()
            }
            Text {
              visible: root.overlayOpen
              textFormat: Text.PlainText
              text: "Esc closes"
              color: root.faint
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.caption)
            }
          }
        }

        // The first run: no config yet, so where the notes are and which
        // model answers, asked in the note's place (SetupSheet.qml).
        Loader {
          id: setupSheetLoader
          active: svc.needsSetup || root.setupPending || root.setupHeld
          z: item ? item.z : 0
          anchors.top: searchBar.bottom
          anchors.topMargin: root.sp(24)
          // Wider than the note's column by its selection bar's reach, so
          // its words stay in line with the note's (SetupSheet.qml, inset).
          anchors.left: parent.left
          anchors.leftMargin: -root.sp(10)
          anchors.right: parent.right
          anchors.rightMargin: -root.sp(10)
          anchors.bottom: parent.bottom
          sourceComponent: Component {
            SetupSheet {
              anchors.fill: parent
              page: root
              svc: root.noteService
              onShownChanged: {
                if (shown) root.setupHeld = true
                else Qt.callLater(root.releaseSetupHold)   // the page's: the sheet may be gone by then (Later.qml)
              }
              Component.onCompleted: if (shown) root.setupHeld = true
              onDone: root.setupPending = true
            }
          }
        }

        // Export as a PDF, in the note's place too (ExportSheet.qml).
        Loader {
          id: exportSheetLoader
          active: root.exportOpen
          z: item ? item.z : 0
          anchors.top: searchBar.bottom
          anchors.topMargin: root.sp(24)
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          sourceComponent: Component {
            ExportSheet {
              anchors.fill: parent
              page: root
            }
          }
        }

        // A PDF, in the note's place (PdfPane.qml).
        Loader {
          id: pdfPaneLoader
          active: root.pdfShown || root.pdfPaneLoaded
          onLoaded: root.pdfPaneLoaded = true
          z: item ? item.z : 0
          anchors.top: searchBar.bottom
          anchors.topMargin: root.sp(24)
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          sourceComponent: Component {
            PdfPane {
              anchors.fill: parent
              page: root
              rel: root.pdfRel
            }
          }
        }

        // One project's part of the day (Focus.js): which, and the way back
        // to the whole day.
        Item {
          id: focusBand
          visible: editor.focusTag !== "" && root.problem === "" && !root.pdfShown && !root.exportOpen
          anchors.top: searchBar.bottom
          anchors.topMargin: visible ? root.sp(16) : 0
          anchors.left: parent.left
          anchors.right: parent.right
          height: visible ? bandWhat.implicitHeight : 0
          Text {
            id: bandWhat
            anchors.left: parent.left
            anchors.right: bandBack.left
            anchors.rightMargin: root.sp(12)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.focusName + (root.focusName === "#" + editor.focusTag ? "" : "  ·  #" + editor.focusTag) + "  ·  only its part of this day"
            color: root.dim
            font.family: root.fontFamily
            font.styleName: root.fontStyle
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          Text {
            id: bandBack
            anchors.right: parent.right
            anchors.verticalCenter: bandWhat.verticalCenter
            textFormat: Text.PlainText
            text: "the whole day"
            color: bandArea.containsMouse && root.handOn ? root.accent : root.faint
            font.family: root.fontFamily
            font.styleName: root.fontStyle
            font.pixelSize: root.fs(Style.font.bodySmall)
            KeyBadge {
              host: root
              act: "focusSection"
              anchors.top: parent.bottom
              anchors.topMargin: root.sp(6)
              anchors.horizontalCenter: parent.horizontalCenter
            }
            MouseArea {
              id: bandArea
              anchors.fill: parent
              anchors.margins: -root.sp(6)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { root.unfocus(); editor.focusNote() }
              Tip { host: root; act: "focusSection"; shown: parent.containsMouse; text: root.tips([["The whole day again", "close"], ["Again: only this project's part", "focusSection"]]) }
            }
          }
        }

        // The tasks this day is for, written on any day (2026-11-14): a
        // task written on Saturday "for Monday" is seen on Monday's page,
        // counted, and one click from its line. Folded it is one quiet line;
        // the arrow, a click or Ctrl+Shift+T unfolds the list.
        Column {
          id: dayBand
          readonly property int count: root.dayTasks.length
          readonly property int undone: count - root.dayTasksDone
          readonly property bool past: root.noteIso !== "" && root.noteIso < Days.format(new Date(), "YYYY-MM-DD")
          visible: root.dayBandShown
          anchors.top: focusBand.bottom
          anchors.topMargin: visible ? root.sp(16) : 0
          anchors.left: parent.left
          anchors.right: parent.right
          height: visible ? implicitHeight : 0
          spacing: root.sp(4)

          Item {
            width: parent.width
            height: dayWhat.implicitHeight
            Item {
              id: dayMark
              width: Math.round(root.fs(Style.font.bodySmall) * 0.72)
              height: width
              anchors.left: parent.left
              anchors.verticalCenter: dayWhat.verticalCenter
              Shape {
                id: dayArrow
                anchors.fill: parent
                rotation: root.dayTasksOpen ? 90 : 0
                layer.enabled: true
                layer.samples: 8
                readonly property real s: width
                ShapePath {
                  strokeColor: "transparent"
                  fillColor: dayHead.containsMouse && root.handOn ? root.accent : root.faint
                  startX: dayArrow.s * 0.2; startY: dayArrow.s * 0.08
                  PathLine { x: dayArrow.s * 0.88; y: dayArrow.s * 0.5 }
                  PathLine { x: dayArrow.s * 0.2; y: dayArrow.s * 0.92 }
                  PathLine { x: dayArrow.s * 0.2; y: dayArrow.s * 0.08 }
                }
              }
            }
            Text {
              id: dayWhat
              anchors.left: dayMark.right
              anchors.leftMargin: root.sp(8)
              textFormat: Text.PlainText
              // What is left first, what is done after it, and the count of
              // all only once nothing is left ("3 tasks · 0 done · 3 to do"
              // said one thing three times).
              text: (svc.isToday ? "For today" : "For this day") + "  ·  "
                + (dayBand.undone === 0 ? dayBand.count + (dayBand.count === 1 ? " task, done" : " tasks, all done") : "")
              color: root.dim
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
            }
            Text {
              visible: dayBand.undone > 0
              anchors.left: dayWhat.right
              anchors.baseline: dayWhat.baseline
              textFormat: Text.PlainText
              id: dayLeft
              text: dayBand.undone + (dayBand.past ? " still open" : " to do")
              color: dayBand.past ? root.urgent : root.foreground
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
            }
            Text {
              visible: dayBand.undone > 0 && root.dayTasksDone > 0
              anchors.left: dayLeft.right
              anchors.baseline: dayWhat.baseline
              textFormat: Text.PlainText
              text: "  ·  " + root.dayTasksDone + " done"
              color: root.dim
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
            }
            MouseArea {
              id: dayHead
              anchors.fill: parent
              anchors.margins: -root.sp(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.dayTasksOpen = !root.dayTasksOpen
              Tip { host: root; act: "dayTasks"; shown: parent.containsMouse; text: root.tips([[root.dayTasksOpen ? "Fold the list" : "The tasks this day is for, from every note", "dayTasks"]]) }
            }
          }

          // At most six rows high, scrolled inside itself (2026-11-28): the
          // band sits above the note, outside its scroll, so a long list
          // held the note down for as long as it was open.
          ListView {
            id: dayList
            readonly property real rowHeight: dayWhat.implicitHeight + root.sp(4)
            width: parent.width
            height: Math.min(contentHeight, rowHeight * 6)
            visible: root.dayTasksOpen
            model: root.dayTasksOpen ? root.dayTasks : []
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            currentIndex: root.dayTaskAt
            highlightFollowsCurrentItem: false
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            QC.ScrollBar.vertical: ScrollMark { id: dayListBar; page: root }
            delegate: Item {
              id: dayRow
              required property var modelData
              required property int index
              readonly property bool late: !modelData.done && dayBand.past
              readonly property bool lit: root.dayTaskAt === index
              width: dayList.width - dayListBar.lane   // clear of the scroll bar (2026-12-02)
              height: dayList.rowHeight
              Rectangle {
                anchors.fill: parent
                radius: Style.cornerRadius
                color: dayRow.lit ? root.selectedFill : dayRowArea.containsMouse && root.handOn ? root.hoverFill : "transparent"
              }
              Text {
                id: dayRowBox
                anchors.left: parent.left
                anchors.leftMargin: dayMark.width + root.sp(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: dayRow.modelData.done ? "✓" : "○"
                color: dayRow.modelData.done ? root.dim : dayRow.late ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
              Text {
                id: dayRowText
                anchors.left: dayRowBox.right
                anchors.leftMargin: root.sp(8)
                anchors.right: dayRowMeta.left
                anchors.rightMargin: root.sp(12)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: dayRow.modelData.title
                color: dayRow.modelData.done ? root.dim : dayRow.late ? root.urgent : root.foreground
                font.strikeout: dayRow.modelData.done
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
              Text {
                id: dayRowMeta
                anchors.right: parent.right
                anchors.rightMargin: root.sp(4)
                anchors.baseline: dayRowText.baseline
                textFormat: Text.PlainText
                text: {
                  var m = dayRow.modelData, parts = []
                  parts.push(m.how === "due" ? "due" + (m.due.length > 10 ? " " + m.due.slice(11) : "") : "to do")
                  if (m.project) parts.push("#" + m.project)
                  if (m.written !== root.noteIso) {
                    var w = m.written.split("-")
                    parts.push("written " + Qt.formatDate(new Date(+w[0], +w[1] - 1, +w[2]), "ddd d MMM"))
                  }
                  return parts.join("  ·  ")
                }
                color: root.faint
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
              MouseArea {
                id: dayRowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { root.dayTaskAt = -1; root.goToTask(dayRow.modelData) }
                Tip { host: root; shown: parent.containsMouse; text: root.tips([["Go to its line", "dayTaskGo"]]) }
              }
            }
          }
        }

        Flickable {
          acceptedButtons: Qt.NoButton
          QC.ScrollBar.vertical: noteBar     // drawn at the middle's edge, not the note's (below the sheet)
          id: flick
          visible: root.problem === "" && !root.pdfShown && !root.exportOpen
          anchors.top: dayBand.bottom
          anchors.topMargin: root.sp(24)
          anchors.left: parent.left
          anchors.leftMargin: -root.gutter
          anchors.right: parent.right
          // The scroll bar's lane, out in the sheet's margin: the note's
          // words and its date pills keep their width, and the bar never
          // takes a click meant for a pill at a line's end (2026-11-25).
          anchors.rightMargin: -root.barLane
          anchors.bottom: parent.bottom
          clip: true
          contentWidth: width
          contentHeight: editor.height + height * 0.4
          boundsBehavior: Flickable.StopAtBounds

          TouchScroll { flickable: flick }

          // `pad`: room kept above and below, so the line being written
          // never sits on the clipped edge (2026-11-27). A rect taller than
          // the view shows its top.
          function ensureVisible(r, pad) {
            pad = Math.min(pad || 0, height / 4)
            var top = Math.max(0, r.y - pad), bottom = r.y + r.height + pad
            if (contentY > top) contentY = top
            else if (contentY + height < bottom) contentY = Math.max(0, Math.min(top, bottom - height))
          }
          // The cursor's line, and what the page opened under it (the `@`
          // list, "when?", "name?"): their room grows below the line, which
          // never moves the cursor, so it was clipped off at the bottom.
          function keepCursor() {
            var c = editor.cursorRect
            var top = editor.roomRow >= 0 ? Math.min(c.y, editor.roomTop) : c.y
            var r = editor.roomRow >= 0
              ? Qt.rect(c.x, top, c.width, Math.max(c.y + c.height, editor.roomTop + editor.roomHeight) - top) : c
            flick.ensureVisible(r, editor.mouseLed ? 0 : c.height * 1.5)
          }

          // The gutter's marks and the private blocks' paper, under the
          // words. (LineLayer.qml)
          LineLayer { page: root; flick: flick }

          NoteEditor {
            id: editor
            readOnly: svc.readOnly
            cues: root.dayNote
            resolveImage: root.resolveImage
            resolveVersion: root.vaultIndexVersion
            imageSize: root.imageSize
            sizeUnknown: root.sizeUnknown
            sizesVersion: root.imageSizesVersion
            linkColor: pal.blueText
            linkKnown: root.linkKnown
            citeColor: pal.greenText
            citeKnown: root.citeKnown
            citePaper: root.citePaper
            linkLabel: root.linkLabel
            onLinkActivated: function (i, l, how) {
              // A click puts the cursor on its line, just past the link, so
              // the card opens under the line and the link stays drawn
              // (Ctrl and a click opens straight away).
              if (how && !how.ctrl && how.pos !== undefined) editor.setCursor(how.after !== undefined ? how.after : how.pos, true)
              root.peekOrFollow(l, how)
            }
            onFoldClicked: root.scheduleRepaint()
            onFocusTagChanged: root.scheduleRepaint()
            viewTop: flick.contentY - y
            viewBottom: flick.contentY - y + flick.height
            // 0 until the item is on a screen; a picture is decoded for 1 then.
            pixelRatio: Math.max(1, Screen.devicePixelRatio || 1)
            // What the page shows under a line opens room there, so the
            // lines below move down rather than being drawn over.
            roomRow: whenBox.visible || mentionBox.visible || nameBox.visible || peekCard.visible ? root.lineIndexAt(root.newProject ? root.newProject.end : editor.cursorPosition) : -1
            roomHeight: (whenBox.visible ? whenBox.height : mentionBox.visible ? mentionBox.height : nameBox.visible ? nameBox.height : peekCard.visible ? peekCard.height : 0) + root.sp(12)
            boxTip: Component { Item { Tip { host: root; shown: true; text: root.tip("Tick or untick it", "checkbox") } } }
            pillTip: Component { Item { Tip { host: root; shown: true
              text: editor.pillBad ? root.tip("Write its date", "deadline")
                : editor.pillPending ? root.tips([["Its date, to change it", ""], ["Bind it now", "cueAccept"], ["Keep it as words", "deadline"]])
                : editor.pillDoOnly ? root.tip("Another day to do it", "")
                : editor.pillDual ? root.tips([["Its new day", "deadline"], ["On “do”: another day to do it (" + root.keyName("deadline") + " twice)", ""]])
                : root.tip("Its new day", "deadline") } } }
            // A link's hint: where it goes, and how to edit it instead
            // (2026-11-25, the mouse pass: a click always followed it).
            linkTip: Component {
              Item {
                Tip {
                  host: root
                  shown: true
                  text: {
                    var l = parent && parent.parent ? parent.parent.link : null
                    if (!l) return ""
                    if (l.kind === "cite") {
                      var ck = Cites.keyAt(l, l.col !== undefined ? l.col : -1)
                      var cp = root.citeIndex[ck.key]
                      var mod = Sc.onMac ? "Opt" : "Alt"
                      if (root.cites !== null && !cp) return root.tips([["No paper has the key “" + ck.key + "”", ""], ["Edit it (" + mod + "+click)", "citeEdit"]])
                      // The way to open it, for the mouse and its keys
                      // (2026-12-06, Pedro: "the hover also shows the
                      // keyboard shortcuts"), in two lines under its name
                      // (2026-12-07, the review: four were too many).
                      return root.tips([[cp ? cp.label + " · " + cp.title : ck.key, ""],
                                        [cp && cp.state === "here" ? "In a tab (" + (Sc.onMac ? "Cmd" : "Ctrl") + "+click)" : "Show it in Zotero", cp && cp.state === "here" ? "followBeside" : "followLink"],
                                        ["Its card (click) · edit it (" + mod + "+click, " + root.keyName("citeEdit") + ")", "followLink"]])
                    }
                    var to = l.url !== "" ? l.url : l.target !== "" ? l.target + (l.heading ? "#" + l.heading : "") : "#" + l.heading
                    // A note the vault does not have is drawn faint; the
                    // hint says why, rather than offering to open it
                    // (2026-11-27).
                    if (!root.linkKnown(l)) return root.tips([["No note “" + l.target + "” in the vault", ""], ["Edit it: " + (Sc.onMac ? "Opt" : "Alt") + "+click", ""]])
                    return root.tips([["Open " + to, "followLink"], ["Edit it: " + (Sc.onMac ? "Opt" : "Alt") + "+click", ""]])
                  }
                }
              }
            }
            boxBadge: Component { KeyBadge { host: root; act: "checkbox" } }
            handOn: root.handOn
            onBoxTicked: function (lineIndex, done) { if (done) root.tickSound() }
            onBoxClicked: root.mouseDid("checkbox")
            onDatePillClicked: function (i) {
              var r = editor.rows[i]
              if (!r) return
              editor.setCursor(r.start + r.prefixLen + r.body.length, true)
              if (r.deadline <= 0 && r.doDay !== "") { root.openDoOn(r); return }
              root.deadlineKey()
              root.mouseDid("deadline")
            }
            onDoPillClicked: function (i) {
              var r = editor.rows[i]
              if (!r) return
              editor.setCursor(r.start + r.prefixLen + r.body.length, true)
              root.openDoOn(r)
            }
            onCuePillClicked: function (i) {
              var r = editor.rows[i]
              var c = r ? Bound.cue(r.body) : null
              if (!c) return
              editor.setCursor(r.start + r.prefixLen + r.body.length, true)
              root.openWhen(r.raw, 0, c.phrase, c.head)
            }
            authors: root.shownAuthors
            x: root.gutter
            width: flick.width - root.gutter - root.barLane
            height: implicitHeight
            enabled: svc.ready
            fontFamily: root.fontFamily
            fontStyle: root.fontStyle
            codeFamily: root.codeFamily
            textSize: root.textSize
            leading: root.leading
            foreground: root.foreground
            background: root.background
            dim: root.dim
            faint: root.faint
            selectionColor: pal.selection
            cornerRadius: Style.cornerRadius
            accent: root.accent
            urgent: root.urgent
            headingColors: pal.headings
            markColor: Util.alpha(pal.yellow, 0.3)
            currentMarkColor: Util.alpha(pal.orange, 0.55)
            boxColor: pal.dim
            checkColor: pal.greenText
            bulletColor: root.accent
            quoteColor: pal.faint
            privateColor: root.magenta
            codeColor: pal.dim
            marks: root.matches
            currentMark: root.matchIndex
            tabStop: 4 * root.sp(8)
            keyFilter: root.pageKey
            chatKey: root.chatSelectionKey
            firstKey: function (e) {
              if (editMenu.opened && editMenu.key(e)) return true
              root.keysSeen(e)
              return false
            }
            viewport: flick
            onMenuAsked: function (x, y) { root.noteMenu(x, y) }
            onRowMenuAsked: function (i, what, x, y) { root.rowMenu(i, what, x, y) }
            onPictureAsked: root.attachPicture("")
            onCursorRectChanged: flick.keepCursor()
            onRoomHeightChanged: Qt.callLater(flick.keepCursor)
            onRoomTopChanged: Qt.callLater(flick.keepCursor)
            onDeclineCarried: function (was, now) { root.decline(now) }
            onPrivateKept: root.showHint("a private line stays in its block · cut and paste moves it out")
            // Ctrl+B at a bold word's end steps past its hidden `**`, and
            // nothing on the line moves: said, so a second press is not
            // made to see it work (2026-12-09).
            onEmphasisStepped: function (kind, inside) { root.showHint((kind === "strike" ? "strikethrough" : kind) + (inside ? " on" : " off")) }
            // Which line the cursor is on is read once the edit is whole: the
            // editor moves the cursor a moment before its text catches up, and
            // read then, a keystroke at a line's end looked like leaving it.
            onCursorPositionChanged: {
              // The card goes with the line it is under.
              if (root.peek && root.lineIndexAt(cursorPosition) !== root.peek.line) root.peek = null
              root.currentHash = root.hashNearLine(root.lineIndexAt(cursorPosition))
              Qt.callLater(root.trackLine)
              Qt.callLater(root.updateMention)
            }
            onWidthChanged: root.scheduleRepaint()
            onHeightChanged: root.scheduleRepaint()
            showing: root.showing
            onReturnFinished: function (lineIndex, lineText) { root.lineFinished(lineIndex, lineText) }
            onListLeft: function (lineIndex) { root.listLeft(lineIndex) }
            onPrivateUnwrap: root.togglePrivateBlock()
            declined: root.declined
            onCueDismissed: function (raw) { root.decline(raw); root.used("cue", "kept") }
            onTypedRawChanged: if (typedRaw !== "") root.autoBound = null
            onTextChanged: {
              if (root.searchOpen) Qt.callLater(root.runSearch)
              var was = root.bound
              root.bound = Bound.anchors(text)
              if (root.applying) { root.restoreAuthors(text); root.restoreThreads(text); return }
              root.carryAuthors(text)
              root.carryThreads(text)
              root.welcomeSeen()
              svc.markPending(text)
              saveTimer.restart()
              if (root.quiet) return
              root.boundEdited(was, root.bound)
              root.tickedCount = Queue.countTicked(text)
              root.scheduleRepaint()
              root.citeTyped = true
              Qt.callLater(root.updateMention)
            }
          }

          // The first note's welcome (welcomeShown, above): over the empty
          // note's first line and below it, faint, taking no click.
          Column {
            id: welcomeNote
            visible: root.welcomeShown
            // Just past the caret, which blinks where the first letter
            // typed will go: on it, it cut into the W (2026-11-29).
            x: root.gutter + root.sp(4)
            y: editor.y
            width: editor.width - root.sp(4)
            spacing: root.sp(10)
            Text {
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: root.welcomeWrite
              color: root.faint
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.textSize
            }
            Repeater {
              model: [root.welcomeMarks, root.welcomeAsk, root.welcomePrivate, root.welcomeHold, root.welcomeKeys].filter(function (t) { return t !== "" })
              Text {
                required property string modelData
                width: welcomeNote.width
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: modelData
                color: root.faint
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
            }
          }

          // Below the last line: a click goes to the end of the note, so it
          // is still the page to write on — a text cursor, as over the lines.
          MouseArea {
            cursorShape: Qt.IBeamCursor
            y: editor.height
            width: flick.width
            height: Math.max(0, flick.contentHeight - editor.height)
            // The right button too: the note's menu, at the note's end (a
            // short note's blank page took none, 2026-11-25).
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            // Pressed here and dragged up into the lines, it selects from
            // the note's end, as a drag below a document's last line does
            // (2026-11-27: it did nothing).
            preventStealing: true
            onPressed: function (mouse) {
              editor.mouseLed = true
              if (mouse.button === Qt.LeftButton) {
                editor.clearSelection()
                editor.setCursor(editor.length, true)
                return
              }
              if (!editor.hasSelection()) editor.setCursor(editor.length, true)
              var at = mapToItem(editor, mouse.x, mouse.y)
              root.noteMenu(at.x, at.y)
            }
            onPositionChanged: function (mouse) {
              if (!(pressedButtons & Qt.LeftButton)) return
              var at = mapToItem(editor, mouse.x, mouse.y)
              if (at.y >= editor.height) {
                if (editor.spanning) { editor.clearSelection(); editor.setCursor(editor.length, true) }
                return
              }
              var h = editor.hitTest(at.x, Math.max(0, at.y))
              var pos = editor.absOf(h.i, h.col)
              if (pos !== editor.length) editor.selectSpan(editor.length, pos)
            }
          }

          // `@` and `[@`'s list, under the line. (NoteMentionBox.qml)
          NoteMentionBox { id: mentionBox; page: root }

          // The cursor in a citation said nothing under its line until
          // 2026-12-06 (Pedro: "I don't think the keyboard navigation needs
          // this kind of reference … the hover with the mouse needs it"):
          // the mouse's tip (linkTip) says it, floating, the lines left as
          // they are. citeHere is still read (the tests, the peek).
          // The peek: a citation's or a link's card, under its line (1A).
          PeekCard {
            id: peekCard
            page: root
            x: root.gutter
            y: editor.roomRow >= 0 ? editor.roomTop + root.sp(4) : editor.cursorRect.y + editor.cursorRect.height + root.sp(4)
            width: Math.min(editor.width, root.sp(620))
          }

          // Ctrl+D's question: when? Under the line, in the page's own words,
          // in the room the line opens for it.
          Column {
            id: whenBox
            visible: !!root.whenFor
            x: root.gutter
            y: editor.roomRow >= 0 ? editor.roomTop + root.sp(4) : editor.cursorRect.y + editor.cursorRect.height + root.sp(4)
            spacing: root.sp(2)
            z: 3
            Row {
              spacing: root.sp(8)
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.whenFor && root.whenFor.doOn ? "do on?" : "due?"
                color: root.dim
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
              TextField {
                FieldMenu { page: root; field: parent }
                id: whenField
                width: root.sp(220)
                placeholderText: root.whenFor && root.whenFor.doOn ? "empty: no day" : root.whenFor && root.whenFor.id > 0 ? "empty: no deadline" : "fri 17:00 · in 3 days · 20 oct"
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.body)
                foreground: root.foreground
                Keys.onPressed: function (event) {
                  if (root.anywhereKey(event)) { event.accepted = true; return }
                  if (Sc.hit(event, "deadline")) { root.flipWhen(); event.accepted = true; return }
                  if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.submitWhen(); event.accepted = true }
                  else if (event.key === Qt.Key_Escape) { root.closeWhen(); event.accepted = true }
                }
              }
              Text {
                readonly property var parsed: whenField.text.trim() !== "" ? Dates.read(whenField.text.trim(), new Date()) : null
                visible: whenField.text.trim() !== ""
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: {
                  if (!parsed) return "not a date"
                  var d = new Date(parsed.ms)
                  var timed = !(d.getHours() === 23 && d.getMinutes() === 59)
                  // The year, when it is not this one: "12.11" written after
                  // the 12th of November is next year's, and must look it.
                  var other = d.getFullYear() !== new Date().getFullYear()
                  return "→ " + Qt.formatDateTime(d, (other ? "ddd d MMM yyyy" : "ddd d MMM") + (timed ? " HH:mm" : ""))
                }
                color: parsed ? root.dim : root.urgent
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
            }
            // What the keys do here, as "name?" says it.
            Text {
              textFormat: Text.PlainText
              text: !root.whenFor ? ""
                : "Enter " + (root.whenFor.doOn ? "sets the day" : root.whenFor.id > 0 ? "moves it" : "makes it a deadline")
                  + (root.whenFor.id > 0 || root.whenFor.doOn ? " · empty takes it off" : "") + " · Esc leaves it as it is"
                  + (root.whenFlips ? " · " + root.keyName("deadline") + (root.whenFor.doOn ? " due?" : " do on?") : "")
              color: root.faint
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.caption)
            }
          }

          // A new project's name, asked the way Ctrl+D asks "when?": under
          // the line, in the room it opens there.
          Column {
            id: nameBox
            visible: !!root.newProject
            x: root.gutter
            y: editor.roomRow >= 0 ? editor.roomTop + root.sp(4) : editor.cursorRect.y + editor.cursorRect.height + root.sp(4)
            spacing: root.sp(2)
            z: 3
            Row {
              spacing: root.sp(8)
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: "name?"
                color: root.dim
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
              TextField {
                FieldMenu { page: root; field: parent }
                id: nameField
                width: root.sp(260)
                placeholderText: root.newProject ? "empty: " + root.newProject.tag : ""
                font.family: root.fontFamily
                font.styleName: root.fontStyle
                font.pixelSize: root.fs(Style.font.body)
                foreground: root.foreground
                Keys.onPressed: function (event) {
                  if (root.anywhereKey(event)) { event.accepted = true; return }
                  if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.submitProjectName(); event.accepted = true }
                  else if (event.key === Qt.Key_Escape) { root.closeProjectName(); event.accepted = true }
                }
              }
            }
            Text {
              textFormat: Text.PlainText
              text: root.newProject ? "Enter makes #" + root.newProject.tag + " a project · Esc leaves it as written" : ""
              color: root.faint
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.caption)
            }
          }

        }
      }
    }

    // The note's scroll bar, at the edge of the middle (the window's, or the
    // pane's beside it) and not against the words (2026-11-30: beside the
    // column it read as part of the text; Obsidian's and Notion's are at
    // the pane's edge). On the overlay, the card's edge, as before. Here,
    // after the sheet and before the panes: over the note, under a chat
    // drawn over the middle. Qt lays out an attached bar only when its
    // parent is the Flickable, so this one is placed by hand.
    // (Its own `visible` is the ScrollBar's to set: the lane holds it.)
    Item {
      anchors.fill: parent
      visible: flick.visible && sheet.visible
      ScrollMark {
        id: noteBar
        page: root
        x: root.alongside ? content.width - root.edge - root.rightSpace - width
                          : sheet.x + sheet.contentLeftInset + flick.x + flick.width - width
        y: sheet.y + sheet.contentTopInset + flick.y
        height: flick.height
      }
    }
    // The wheel in the middle's empty sides scrolls the note too, as in
    // Obsidian and Notion: before, only the column itself did. Under the
    // sheet, so the note's own Flickable keeps its wheel; a mouse notch is
    // three lines, a touchpad its own pixels.
    Item {
      z: -1
      anchors.fill: parent
      WheelHandler {
        acceptedModifiers: Qt.NoModifier
        target: null
        onWheel: function (ev) {
          var left = root.edge + root.sideSpace, right = content.width - root.edge - root.rightSpace
          if (!flick.visible || !sheet.visible || ev.x < left || ev.x > right) { ev.accepted = false; return }
          var dy = ev.pixelDelta.y !== 0 ? ev.pixelDelta.y : ev.angleDelta.y / 120 * 3 * root.textSize * root.leading
          var most = Math.max(0, flick.contentHeight - flick.height)
          flick.contentY = Math.max(0, Math.min(most, flick.contentY - dy))
        }
      }
    }

    // The sidebar, only while asked for: the calendar, the day's deadlines,
    // the projects, keys and settings at its foot. (Sidebar.qml)
    Loader { id: sidebarLoader; active: root.sidebarOpen || root.sidebarLoaded; onLoaded: root.sidebarLoaded = true; sourceComponent: Component { Sidebar { parent: content; page: root } } }

    // The margin: the agent's side of the page, a narrower sheet beside the
    // note. Shows whatever it has to say about the block under the cursor,
    // and the field to talk back. (Margin.qml)
    Loader { id: marginLoader; active: root.marginOpen || root.talkOpen || root.marginLoaded; onLoaded: root.marginLoaded = true; sourceComponent: Component { Margin { parent: content; page: root } } }

    // The day conversation: the right pane's home. (DayPane.qml)
    Loader { id: dayPaneLoader; active: root.dayOpen || root.dayPaneLoaded; onLoaded: root.dayPaneLoaded = true; sourceComponent: Component { DayPane { parent: content; page: root } } }

    // Tabs above the sheet, over the pane they share. (TabsBar.qml)
    TabsBar { id: tabsBar; page: root }

    // The sidebar's right edge (2026-12-09, the review): dragged, its
    // width as the hand leaves it, kept for this screen; a double click
    // gives back the widths it starts at. Lit under the hand, as the
    // other edges.
    Item {
      id: sidebarEdge
      objectName: "sidebarEdge"
      visible: root.sideSpace > 0 && !!root.sidebar && root.sidebar.visible
      x: root.edge + root.sidebarWidth + Math.round(root.marginGap / 2) - root.sp(5)
      y: root.alongside ? 0 : root.sheetMargin
      width: root.sp(10)
      height: root.alongside ? content.height : content.height - root.sheetMargin * 2
      z: 46
      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.sp(3)
        color: root.accent
        opacity: sidebarEdgeArea.pressed ? 0.9 : sidebarEdgeArea.containsMouse && root.handOn ? 0.6 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
      }
      MouseArea {
        id: sidebarEdgeArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SizeHorCursor
        preventStealing: true
        onPositionChanged: function (mouse) {
          if (!pressed) return
          var pt = mapToItem(content, mouse.x, mouse.y)
          root.dragSidebar(pt.x - root.marginGap / 2)
        }
        onReleased: root.endSidebarDrag()
        onCanceled: root.endSidebarDrag()
        onDoubleClicked: root.keepSidebar(0)
      }
    }

    // The edge between the note and the sheet beside it, side by side:
    // dragged, the note takes what the hand leaves (kept for this screen);
    // a double click gives back the widths they start at. Lit under the
    // hand, as the chat's edge (PaneEdge.qml).
    Item {
      id: besideEdge
      objectName: "besideEdge"
      readonly property var bp: root.besidePlace
      visible: !!bp && !bp.alone && besideSheet.visible
      x: bp && !bp.alone ? bp.x - root.besideGap - root.sp(5) : 0
      y: (root.alongside ? 0 : root.sheetMargin) + root.tabsH
      width: root.besideGap + root.sp(10)
      height: (root.alongside ? content.height : content.height - root.sheetMargin * 2) - root.tabsH
      z: 46
      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.sp(3)
        color: root.accent
        opacity: besideEdgeArea.pressed ? 0.9 : besideEdgeArea.containsMouse && root.handOn ? 0.6 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
      }
      MouseArea {
        id: besideEdgeArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SizeHorCursor
        preventStealing: true
        onPositionChanged: function (mouse) {
          if (!pressed) return
          var pt = mapToItem(content, mouse.x, mouse.y)
          root.dragBeside(pt.x - root.besideGap / 2)
        }
        onReleased: root.endBesideDrag()
        onCanceled: root.endBesideDrag()
        onDoubleClicked: root.keepBeside(0)
      }
    }

    // One at a time (the window too narrow for the middle's least and the
    // pane's side by side): the side not shown waits in a strip at its own
    // edge, named with its key; a click or Alt+Z brings it. The chat's strip
    // carries a dot once an answer came while it waited.
    Repeater {
      model: ["middle", "chat"]
      Rectangle {
        required property string modelData
        readonly property bool chat: modelData === "chat"
        readonly property string off: chat ? "chat" : "middle"
        visible: root.paneAlone && root.paneSizable && root.rightView !== "" && root.paneTucked === chat
        x: chat ? content.width - root.edge - root.paneStrip : root.edge + (root.canBothPanes ? root.sideSpace : 0)
        y: root.alongside ? 0 : root.sheetMargin
        width: chat ? root.paneStrip : root.paneStrip + root.marginGap
        height: root.alongside ? content.height : content.height - root.sheetMargin * 2
        z: 45
        color: root.sunk
        Rectangle { width: 1; height: parent.height; color: root.faint; opacity: 0.5; anchors.left: parent.chat ? parent.left : undefined; anchors.right: parent.chat ? undefined : parent.right }
        Rectangle {
          visible: parent.off === "chat" && root.dayTurns.length > root.paneSeen
          anchors.horizontalCenter: parent.horizontalCenter
          y: root.sp(24)
          width: root.sp(7); height: width; radius: width / 2
          color: root.accent
        }
        // Turned about its corner, its width runs down the strip: placed
        // by x alone (an anchor centred the unturned word, and the turned
        // one fell over the paper beside the strip).
        Text {
          y: root.sp(42)
          rotation: 90
          transformOrigin: Item.TopLeft
          x: parent.width / 2 + implicitHeight / 2
          textFormat: Text.PlainText
          // The chat's own key (Ctrl+3) on its strip; the way back to the
          // middle (Alt+←) on the middle's.
          text: parent.off === "chat" ? "THE CHAT  ·  " + root.keyName("pane3")
            : root.tabsFront === "beside" ? (root.beside && root.beside.kind === "note" ? "THE NOTE" : "THE PAPER") + "  ·  " + root.keyName("paneLeft")
            : (root.paneKind === "paper" ? "THE PAPER" : "THE NOTE") + "  ·  " + root.keyName("paneLeft")
          color: stripArea.containsMouse && root.handOn ? root.accent : root.faint
          font.family: root.fontFamily
          font.styleName: root.fontStyle
          font.pixelSize: root.fs(Style.font.caption)
        }
        // Lit under the hand, as every word that acts (2026-11-25, the mouse pass).
        MouseArea { id: stripArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (parent.chat) root.focusPane("right")
            else if (root.tabsFront === "beside") root.focusPane("beside")
            else root.focusCenter()
          } }
      }
    }

    // Where the keys are (docs/navigation.md): Omarchy's active border, on
    // the side panes, in the theme's own colours for it (its gradient and
    // angle, ThemeColors' activeBorder; the accent when it gives none). Each
    // side pane has a frame of its own, as each window
    // has its border in Hyprland, and the keys moving fade one out while the
    // other fades in, at Hyprland's own pace (Omarchy's `border` animation:
    // speed 5.39, so 539 ms, on easeOutQuint). Nothing travels: until
    // 2026-10-25 one frame slid from pane to pane across the note, which the
    // student did not like. Never around the middle (2026-10-24): there the
    // note's cursor, or the dashboard's lit row, says so already, so no
    // frame on screen means the keys are in the middle.
    Repeater {
      model: ["left", "beside", "right"]
      BorderSurface {
        required property string modelData
        // The paper beside, a column as the panes are (2026-12-06): the
        // same frame, not a line of its own under its head.
        readonly property Item pane: modelData === "beside" ? (root.besideOn ? besideSheet : null) : root.paneItem(modelData)
        visible: !!pane && pane.visible && opacity > 0
        opacity: root.here === modelData ? 1 : 0
        x: pane ? pane.x : 0
        y: pane ? pane.y : 0
        width: pane ? pane.width : 0
        height: pane ? pane.height : 0
        z: 50
        radius: root.alongside ? 0 : root.overlayRadius
        color: "transparent"
        borderSpec: root.frameSpec
        Behavior on opacity {
          NumberAnimation { duration: Style.duration(539); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
        }
      }
    }

    // The split's word pointed at (PaneSplit.qml, 2026-12-02): a dashed
    // line where the other split would put the pane's edge, and the part
    // that would change hands lightly tinted; a click makes it so. Most
    // telling on a narrow window, where discussing takes the note's lines;
    // on a wide one it shows how little moves (the chat stops at what it
    // can use). Never one at a time: there a flip swaps the sides.
    Item {
      id: splitPreview
      readonly property Item pane: root.paneItem("right")
      readonly property real atX: content.width - root.edge - root.paneOtherWidth
      readonly property real nowX: pane ? pane.x : 0
      readonly property bool on: root.splitPeek && !!pane && pane.visible
        && root.paneSizable && !root.paneAlone && Math.abs(atX - nowX) > 1
      opacity: on ? 1 : 0
      visible: opacity > 0
      Behavior on opacity { NumberAnimation { duration: 140 } }
      z: 48
      x: Math.min(atX, nowX)
      width: Math.abs(atX - nowX)
      y: pane ? pane.y : 0
      height: pane ? pane.height : 0
      Rectangle { anchors.fill: parent; color: root.accent; opacity: 0.07 }
      Column {
        x: splitPreview.atX < splitPreview.nowX ? 0 : parent.width - width
        width: Math.max(1, root.sp(1))
        spacing: root.sp(4)
        Repeater {
          model: Math.ceil(splitPreview.height / root.sp(10))
          Rectangle { width: parent.width; height: root.sp(6); color: root.accent }
        }
      }
    }

    // Ctrl held: the block's chat beside the note's cursor, and the strip
    // of what else Ctrl does here, over the foot of the middle.
    KeyBadge {
      host: root
      act: "ask"
      words: "chat about this block"
      place: !!root.caretAt && root.centerView === "note"
      x: root.caretAt ? root.caretAt.x - width : 0
      y: root.caretAt ? root.caretAt.y - height / 2 : 0
    }
    Rectangle {
      id: ctrlStrip
      readonly property Item mid: root.paneItem("center")
      visible: root.ctrlShown && !!mid && root.ctrlStripItems.length > 0
      z: 60
      x: mid ? mid.x : 0
      width: mid ? mid.width : 0
      y: mid ? mid.y + mid.height - height : 0
      height: stripFlow.implicitHeight + root.sp(20)
      color: root.sunk
      Flow {
        id: stripFlow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.sp(28)
        anchors.rightMargin: root.sp(28)
        spacing: root.sp(14)
        Text {
          textFormat: Text.PlainText
          text: Sc.onMac ? "Cmd +" : "Ctrl +"
          color: root.faint
          font.family: root.fontFamily
          font.styleName: root.fontStyle
          font.pixelSize: root.fs(Style.font.bodySmall)
        }
        Repeater {
          model: root.ctrlStripItems
          Row {
            required property var modelData
            spacing: root.sp(5)
            Text {
              textFormat: Text.PlainText
              text: parent.modelData.key
              color: root.accent
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
            }
            Text {
              textFormat: Text.PlainText
              text: parent.modelData.words
              color: root.dim
              font.family: root.fontFamily
              font.styleName: root.fontStyle
              font.pixelSize: root.fs(Style.font.bodySmall)
            }
          }
        }
      }
    }

    // The mouse's menu on words: the note's and the chats' (EditMenu.qml).
    EditMenu { id: editMenu; page: root }

    // The student's own hand on the mouse: the pointer is left alone while
    // it moves, and the hints come back (a warp's own motion is not the
    // hand, nor a row sliding under a still pointer, which only redelivers
    // the same spot).
    HoverHandler {
      id: handHover
      onPointChanged: {
        var p = point.scenePosition
        var moved = Math.abs(p.x - root.handAt.x) + Math.abs(p.y - root.handAt.y) > 2
        root.handAt = p
        if (!moved || Date.now() - root.warpedAt <= 250) return
        root.handMovedAt = Date.now()
        root.handOn = true
        root.ctrlLetGo()
      }
    }
    // A press is the hand too (2026-11-25, the mouse pass): a click on a
    // control the pointer already rested on, just after typing, moved
    // nothing, so a pane the click changed to warped the pointer out from
    // under the hand. Over everything and taking no press, so every click
    // still reaches what it was on.
    Item {
      anchors.fill: parent
      z: 10000
      PointHandler {
        acceptedButtons: Qt.AllButtons
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onActiveChanged: if (active) { root.handMovedAt = Date.now(); root.handOn = true; root.pressedAt(point.scenePosition) }
      }
      // Ctrl and the wheel: the page larger or smaller, as Ctrl+= and
      // Ctrl+- (2026-11-25, the mouse pass), wherever the pointer is. It
      // did three things: the PDF's zoom, the sidebar's spaces, and a plain
      // scroll everywhere else. Over a PDF it sizes the PDF's pages (its
      // own wheel); beside one, the page still (the second pass: with a PDF
      // open it did nothing over the panes).
      WheelHandler {
        id: zoomWheel
        target: null
        acceptedModifiers: Qt.ControlModifier
        property real travel: 0
        onWheel: function (ev) {
          // Over a PDF's pages, the PDF's size; over a box above them (the
          // switcher, the PDF's own find or note), the page's, as everywhere
          // off the pages (the third pass: it sized the PDF under the box).
          if (root.pdfShown && pdfPane && pdfPane.visible) {
            var q = pdfPane.mapFromItem(parent, ev.x, ev.y)
            var sw = switcherBox ? switcherBox.mapFromItem(parent, ev.x, ev.y) : null
            var overSwitcher = !!(switcherBox && switcherBox.visible && sw.x >= 0 && sw.y >= 0 && sw.x < switcherBox.width && sw.y < switcherBox.height)
            if (!overSwitcher && q.x >= 0 && q.y >= 0 && q.x < pdfPane.width && q.y < pdfPane.height && !pdfPane.overBox(q.x, q.y)) {
              pdfPane.wheel(ev); return
            }
          }
          var d = ev.angleDelta.y !== 0 ? ev.angleDelta.y : ev.pixelDelta.y * 4
          if ((d > 0) !== (zoomWheel.travel > 0)) zoomWheel.travel = 0
          zoomWheel.travel += d
          if (Math.abs(zoomWheel.travel) < 120) return
          root.zoomBy(zoomWheel.travel > 0 ? 1 : -1)
          zoomWheel.travel = 0
        }
      }
      // The mouse's own back and forward buttons, as the keys' back and
      // forward (2026-11-25, the mouse pass): in a PDF, back from a jump
      // in it first, as its Alt+← does.
      TapHandler {
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        gesturePolicy: TapHandler.WithinBounds
        onTapped: function (point, button) {
          if (button === Qt.BackButton && root.pdfShown && pdfPane && pdfPane.jumpBack) { pdfPane.jumpReturn(); return }
          root.goBack(button === Qt.BackButton ? -1 : 1)
        }
      }
    }
  }
}
