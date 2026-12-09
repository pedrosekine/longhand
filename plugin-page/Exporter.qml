import QtQuick
import Quickshell.Io
import "Shortcuts.js" as Sc
import "Links.js" as Links
import "Where.js" as Where
import "Queue.js" as Queue

// Moved out of Page.qml on 2026-12-09 (the split of the page into its
// parts): what drives the export (ExportSheet.qml; docs/plan.md item 13):
// the runner's two runs, `longhand-agent export --list` and the write, and
// the functions that start, step, answer and stop them. What the export
// is at (exportOpen, exportData, exportPicks, …) stays the page's, which
// the sheet and the tests read; the page keeps a function of the same name
// for each one called from outside (Page.qml, "the export"). `page` is the
// page.
Item {
  id: exporter
  required property Item page
  visible: false
  Later { id: later }   // Qt.callLater that goes with this (Later.qml)

  function openExport() {
    if (!page.noteService.ready || page.pdfShown || page.noteRel === "" || page.pageOutside || page.problem !== "") { page.showHint("nothing here to export"); return }
    // A day not written yet has no file to export (2026-11-28: it said
    // "no note at /home/…/2026-11-29.md").
    if (page.dayNote && !page.noteService.exists && page.editorItem.text.trim() === "") { page.showHint("nothing is written on this day yet"); return }
    var body = page.editorItem.text
    var whole = page.noteService.joinHeader(body)
    var before = whole.substring(0, whole.length - body.length)
    var t = before + body
    var where
    var sel = page.editorItem.selected()              // across lines, or inside one
    if (sel && sel.b > sel.a) {
      // The file's lines (0-based), as Where.at counts them for a path.
      var a = Where.lineAt(t, before.length + sel.a) - 1
      var end = before.length + sel.b
      var b = Where.lineAt(t, end) - 1
      if (b > a && t.charAt(end - 1) === "\n") b--
      where = ["--select", a + ":" + b]
    } else where = ["--line", String(Where.lineAt(t, before.length + page.editorItem.cursorPosition) - 1)]
    if (page.searchOpen) page.closeSearch("back")
    // The block's conversation belongs to the note, which the sheet
    // covers: it closes, as it does for a PDF.
    page.marginFocus = -1
    page.marginOpen = false
    page.exportFromDash = false
    exporter.startExport((page.dayNote ? ["--date", page.noteService.noteDate] : ["--file", page.noteService.filePath]).concat(where),
                     where[0] === "--select" ? "selection" : "section")
  }
  // From a deadline's row on the dashboard (slice 3): its section found
  // among its course's by its name and day, the PDF named after it. A box
  // with a date is a deadline here too; the deadline is never closed.
  function exportFocused() {
    var row = page.taskRows[page.taskFocus]
    var d = row && row.kind === "deadline" ? row.deadline : null
    var t = row && row.kind === "task" ? row.task : null
    var title = d ? d.title : t ? t.title : ""
    var tag = d ? d.project : t ? t.project : ""
    var due = d ? Qt.formatDate(new Date(d.due * 1000), "yyyy-MM-dd") : t ? (t.due || "") : ""
    if (title === "") { page.showHint("a deadline or a task to export for"); return }
    if (!tag) { page.showHint("no course on it (#tag) to find its section in"); return }
    page.closePdf()
    page.toNote()
    page.exportFromDash = true
    exporter.startExport(["--for", title, "--tag", tag].concat(due !== "" ? ["--due", due] : [], ["--pick", "0"]), "deadline")
  }
  function startExport(args, how) {
    page.exportGen++
    page.exportArgs = args
    page.exportFor = page.noteRel
    page.exportData = null
    page.exportPicks = ({})
    page.exportError = ""
    page.exportTitle = ""                  // never the last export's while this one is read
    page.exportFocus = 0
    page.exportWriting = false
    page.exportListing = true
    page.exportOpen = true
    page.used("export", how)
    page.focusCenter()
    page.flush()
    if (page.noteService.saving) page.exportAfterSave = true
    else exporter.listExport()
  }
  function listExport() {
    // One run at a time: one still stopping (the sheet closed and opened
    // again) is let go first, and this list starts as it ends.
    if (exportListProc.running) { exportListProc.again = true; exportListProc.signal(15); return }
    exportListProc.gen = page.exportGen
    exportListProc.command = [page.noteService.runner, "export"].concat(page.exportArgs, ["--list"])
    exportListProc.running = true
  }
  // The section's name for what was written from it: its note, its
  // title row's line and words, and a deadline's name.
  function exportMemoryKey(got) {
    var bl = got && got.blocks ? got.blocks : []
    var head = bl.filter(function (b) { return b.why === "the title" })[0] || bl[0]
    var f = page.exportArgs.indexOf("--for")       // a deadline's: its name too, which titles it
    return (got && got.note || "") + "\n" + (head ? head.start + ":" + head.hash : "") + (f >= 0 ? "\n" + page.exportArgs[f + 1] : "")
  }
  function exportListed(code, out, err) {
    page.exportListing = false
    if (!page.exportOpen) return
    var got = null
    try { got = JSON.parse(out) } catch (e) {}
    if (code !== 0 || !got) { page.exportError = err.trim().replace(/^longhand-agent: /, "") || "the note could not be read"; return }
    var stepping = page.exportData !== null           // ← → to another of a deadline's sections
    // A selection is a new choice: what was written before is not put
    // over it.
    var mem = page.exportArgs.indexOf("--select") < 0 ? page.exportMemory[exporter.exportMemoryKey(got)] : undefined
    var picks = {}
    got.blocks.forEach(function (b) {
      var k = page.exportKeyOf(b)
      var on = mem && mem.picks[k] !== undefined ? mem.picks[k] : b.in
      if (on && b.why !== "the title") picks[k] = true
    })
    page.exportTitle = stepping ? (page.exportTitle !== page.exportData.title ? page.exportTitle : got.title || "")   // a title written over stays
      : mem ? mem.title : got.title || ""
    if (!stepping) page.exportLook = mem ? mem.look : got.look === "omarchy" ? "omarchy" : "minimal"
    if (!stepping) page.exportTo = mem && page.exportKinds.indexOf(mem.to) >= 0 ? mem.to : "pdf"
    page.exportData = got
    page.exportPicks = picks
    page.exportFocus = 0
    page.exportSheet.toTop()
  }
  // The sheet gone without a word: the runs stopped, their answers dropped.
  function dropExport() {
    page.exportGen++
    page.exportOpen = false
    page.exportAfterSave = false
    page.exportListing = false
    page.exportWriting = false
    if (exportProc.running) exportProc.signal(15)
    if (exportListProc.running) exportListProc.signal(15)
  }
  function closeExport() {
    if (!page.exportOpen) return
    exporter.dropExport()
    if (page.exportFromDash) { page.exportFromDash = false; page.showDash() }
    else page.focusCenter()
  }
  // A deadline's other sections (← →): listed again, the picks with it.
  function exportSection(dir) {
    var f = page.exportData && page.exportData.from
    if (!f || page.exportBusy) return
    var k = Math.max(0, Math.min(f.of - 1, f.pick + dir))
    if (k === f.pick) return
    var a = page.exportArgs.slice()
    a[a.indexOf("--pick") + 1] = String(k)
    page.exportArgs = a
    page.exportError = ""
    page.exportListing = true
    page.exportFocus = 0
    exporter.listExport()
  }
  function exportToggle(i) {
    var r = page.exportRows[i]
    if (!r || page.exportWriting) return
    var p = Object.assign({}, page.exportPicks)
    var k = page.exportKeyOf(r)
    if (p[k]) delete p[k]
    else p[k] = true
    page.exportPicks = p
    page.exportError = ""
  }
  // A: every block in, or, with every one in, all out. R: the picks as
  // the section was found (export --list's `in`), what was changed gone.
  function exportAll() {
    if (page.exportWriting || page.exportRows.length === 0) return
    var all = page.exportPickedCount === page.exportRows.length
    var p = {}
    if (!all) page.exportRows.forEach(function (r) { p[page.exportKeyOf(r)] = true })
    page.exportPicks = p
    page.exportError = ""
    page.showHint(all ? "every block out" : "every block in")
  }
  function exportReset() {
    if (page.exportWriting || page.exportRows.length === 0) return
    var p = {}
    page.exportRows.forEach(function (r) { if (r.in) p[page.exportKeyOf(r)] = true })
    page.exportPicks = p
    page.exportError = ""
    page.showHint("the blocks as they were found")
  }
  // The folder the file goes to, opened.
  function exportOpenFolder() {
    var t = page.exportTarget
    if (t === "") return
    page.openFolder(t.replace(/[\\\/][^\\\/]*$/, ""))
  }
  function exportSetLook(look) {
    if (page.exportWriting) return
    page.exportLook = look
  }
  function exportSetTo(to) {
    if (page.exportWriting) return
    page.exportTo = page.exportKinds.indexOf(to) >= 0 ? to : "pdf"
    page.exportError = ""
  }
  function exportEditTitle() {
    if (page.exportWriting || !page.exportData) return
    page.exportSheet.titleRef.forceActiveFocus()
    page.exportSheet.titleRef.selectAll()
  }
  function exportKey(event) {
    if (page.anywhereKey(event)) return true
    var n = page.exportRows.length
    var key = Sc.fromEvent(event)
    if (Sc.hit(event, "exportDown")) page.exportFocus = Math.max(0, Math.min(n - 1, page.exportFocus + 1))
    else if (Sc.hit(event, "exportUp")) page.exportFocus = Math.max(0, page.exportFocus - 1)
    else if (Sc.hit(event, "exportPageDown")) page.exportFocus = Math.max(0, Math.min(n - 1, page.exportFocus + page.exportSheet.pageRows()))
    else if (Sc.hit(event, "exportPageUp")) page.exportFocus = Math.max(0, page.exportFocus - page.exportSheet.pageRows())
    else if (key === "Home") page.exportFocus = 0
    else if (key === "End") page.exportFocus = Math.max(0, n - 1)
    else if (Sc.hit(event, "keysHere")) page.toggleKeys()
    else if (Sc.hit(event, "exportPick")) exporter.exportToggle(page.exportFocus)
    else if (Sc.hit(event, "exportAll")) exporter.exportAll()
    else if (Sc.hit(event, "exportReset")) exporter.exportReset()
    else if (Sc.hit(event, "exportFolder")) exporter.exportOpenFolder()
    else if (Sc.hit(event, "exportPrevSection")) exporter.exportSection(-1)
    else if (Sc.hit(event, "exportNextSection")) exporter.exportSection(1)
    else if (Sc.hit(event, "exportLook")) exporter.exportSetLook(page.exportLook === "omarchy" ? "minimal" : "omarchy")
    else if (Sc.hit(event, "exportFormat")) exporter.exportSetTo(page.exportNextTo())
    else if (Sc.hit(event, "exportTitle")) exporter.exportEditTitle()
    else if (Sc.hit(event, "exportWrite")) exporter.writeExport()
    else if (Sc.hit(event, "exportClose")) exporter.closeExport()
    else return false
    return true
  }
  function writeExport() {
    if (page.exportBusy || !page.exportData) return
    if (page.exportMissing !== "") { page.exportError = page.exportMissing; return }
    var picked = page.exportRows.filter(page.exportPicked).map(page.exportKeyOf)
    if (picked.length === 0) { page.exportError = "nothing is in: " + page.keyName("exportPick") + " puts a block in"; return }
    page.exportError = ""
    page.exportWriting = true
    var cmd = [page.noteService.runner, "export"].concat(page.exportArgs, ["--blocks", picked.join(","),
      "--title=" + (page.exportTitle.trim() || page.exportData.title), "--look", page.exportLook, "--to", page.exportTo]
      // On Omarchy with a theme kept for Longhand: the PDF in that theme, as the page is.
      .concat(page.exportLook === "omarchy" && page.palette.file !== "" ? ["--colors", page.palette.file] : []))
    // One still stopping (the last export's, cancelled): this one as it ends.
    if (exportProc.running) { exportProc.again = cmd; exportProc.signal(15); return }
    exportProc.gen = page.exportGen
    exportProc.command = cmd
    exportProc.running = true
  }
  function exportWritten(code, out, err) {
    page.exportWriting = false
    if (!page.exportOpen) return
    var got = null
    try { got = JSON.parse(out) } catch (e) {}
    if (code !== 0 || !got || !got.pdf) { page.exportError = err.trim().replace(/^longhand-agent: /, "") || page.exportKind.the + " could not be made"; return }
    page.used("export", page.exportLook)
    // What went, for the next export of this section.
    var mem = Object.assign({}, page.exportMemory), picks = {}
    page.exportData.blocks.forEach(function (b) { if (b.why !== "the title") picks[page.exportKeyOf(b)] = page.exportPicked(b) })
    mem[exporter.exportMemoryKey(page.exportData)] = { picks: picks, title: page.exportTitle, look: page.exportLook, to: page.exportTo }
    page.exportMemory = mem
    var back = page.exportFromDash
    page.exportFromDash = false
    var lost = got.cites && got.cites.unknown && got.cites.unknown.length ? " · not found: " + got.cites.unknown.join(", ") : ""
    if (got.to === "overleaf") {
      // The .zip is for Overleaf's New Project → Upload Project: its
      // projects page opened (the person's university's Overleaf when
      // `export.overleaf` names one), the file named to pick there.
      var left = got.left && got.left.length ? " · left out (LaTeX can't place them): " + got.left.join(", ") : ""
      exporter.closeExport()
      if (got.overleaf) Qt.openUrlExternally(got.overleaf)
      page.showHint("written to " + page.homeShort(got.pdf) + " · in Overleaf: New Project → Upload Project" + left + lost)
      return
    }
    if (got.to === "docx") {
      // Word's own file, opened in Word (or what opens it here); the sheet
      // closes as after a PDF.
      exporter.closeExport()
      Qt.openUrlExternally(Links.fileUrl(got.pdf))
      page.showHint("written to " + page.homeShort(got.pdf) + lost)
      return
    }
    page.openPdf(got.pdf)
    page.pdfToDash = back                  // looked at, Esc goes back to the deadline
    page.showHint("written to " + page.homeShort(got.pdf) + lost)
  }
  // The person's name on what is exported, set here rather than in a
  // file (2026-11-28: the byline said "export.author in config.json").
  // Kept in settings.json under `export`, which the runner reads over
  // config.json's export, key by key.
  function setExportAuthor(name) {
    var n = String(name || "").trim()
    var cur = page.readSettings()
    var e = cur.export && typeof cur.export === "object" ? Object.assign({}, cur.export) : {}
    if ((e.author || "") === n && page.exportData && page.exportData.author === n) return
    e.author = n
    cur.export = e
    page.saveSettings(cur)
    if (page.exportData) page.exportData = Object.assign({}, page.exportData, { author: n })
    page.used("export", "author")
  }

  // Export as a PDF: the blocks listed, then the PDF written (openExport).
  Process {
    id: exportListProc
    property int code: 0
    property int gen: 0          // the export it lists for (exportGen)
    property bool again: false   // stopped for a newer list: that one starts as this ends
    stdout: StdioCollector { id: exportListOut }
    stderr: StdioCollector { id: exportListErr }
    onExited: function (code, status) {
      exportListProc.code = code
      var g = exportListProc.gen
      if (exportListProc.again) { exportListProc.again = false; later.call(exporter.listExport); return }
      later.call(function () {
        if (g === page.exportGen) exporter.exportListed(exportListProc.code, exportListOut.text, exportListErr.text)
      })
    }
  }
  Process {
    id: exportProc
    property int code: 0
    property int gen: 0
    property var again: null     // a write asked for while the last one stopped
    property string said: ""     // its stderr, without the `status:` lines
    stdout: StdioCollector { id: exportOut }
    // `status:` lines as they come (engines.py's download, a step a
    // megabyte): the sheet's foot says them; the rest is what went wrong.
    stderr: SplitParser {
      onRead: function (line) {
        var ph = Queue.phase(line)
        if (ph !== "") { page.exportPhase = ph; return }
        exportProc.said = (exportProc.said ? exportProc.said + "\n" : "") + line
      }
    }
    onRunningChanged: if (running) { exportProc.said = ""; page.exportPhase = "" }
    onExited: function (code, status) {
      exportProc.code = code
      var g = exportProc.gen
      if (exportProc.again) {
        var cmd = exportProc.again
        exportProc.again = null
        later.call(function () {
          if (!page.exportWriting) return
          exportProc.gen = page.exportGen
          exportProc.command = cmd
          exportProc.running = true
        })
        return
      }
      later.call(function () {
        if (g === page.exportGen) exporter.exportWritten(exportProc.code, exportOut.text, exportProc.said)
      })
    }
  }
}
