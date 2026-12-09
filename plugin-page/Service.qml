import QtQuick
import Quickshell
import Quickshell.Io
import "Links.js" as Links

// Today's note: where it is, what it says, and the one place that writes it.
//
// Config comes from ~/.config/longhand/config.json (see
// config.example.json in the repo). The vault path is machine-local and never
// lives in code. The note path is <vault>/<daily.dir>/<date in daily.format>.md,
// the same rule Obsidian's daily-notes plugin uses, so both agree on the file.
//
// Writes: create-if-missing from the template, then whatever the page holds.
// Atomic (temp + rename) so a half-written note never exists on disk, and
// async so a save costs the keystroke nothing. Nothing else in the system may
// write under the daily folder — that rule is what lets the agent say "I never
// touched your prose" and mean it.
Item {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: root

  readonly property string configPath: (Quickshell.env("XDG_CONFIG_HOME")
    || Quickshell.env("HOME") + "/.config") + "/longhand/config.json"

  property var config: ({})
  // The page's own type. `font` is the face the note is written in, `codeFont`
  // the one fenced code and frontmatter keep; empty means the page decides.
  readonly property string pageFont: (config && config.font) || ""
  readonly property string pageCodeFont: (config && config.codeFont) || ""
  readonly property bool configured: !!(config && config.vault && config.daily && config.daily.dir)
  property string configError: ""
  // The folder the config names, when it is not there (preflight): moved,
  // renamed, or on a disk not in. "" otherwise.
  property string vaultMissing: ""
  // No config yet: the first run (SetupSheet.qml) asks where the notes are
  // and writes one; an invalid config is an error to fix instead.
  property bool needsSetup: false
  // `"model": "none"` is the first run's "not now": the page works, the
  // agent is not offered, and the runner refuses its passes.
  readonly property bool agentModel: configured && String(config.model) !== "none"
  property string toolWarning: ""

  // The note currently loaded. `text` mirrors disk after load and after
  // every save; the page compares against it to know if anything is pending.
  //
  // The note's first line, when it is the agent link the template put there,
  // is held apart as `header` and never enters the editor: the page shows a
  // mark for it and writes it back unchanged on every save. `body` is what
  // the student sees and types. A note that does not start with the link has
  // an empty header and the body is the whole file.
  property string notePath: ""
  property string noteDate: ""        // the note's file name: a date in daily.format; "" for a file
  // A file of the notes opened from the Files space (docs/files.md): its
  // path in the vault, and whether it is the agent's (read, never written).
  property string filePath: ""
  property bool readOnly: false
  // The person's notes (`notes` in the config, else the folder the daily
  // notes sit in when nested, else the vault) and the agent's folder's root;
  // the runner's notes_root is the same rule.
  readonly property string notesRoot: !configured ? ""
    : config.notes !== undefined ? String(config.notes).replace(/^\/+|\/+$/g, "")
    : (function (d) { var p = d.split("/"); return p.length > 1 ? p[0] : "" })(String(config.daily.dir).replace(/^\/+|\/+$/g, ""))
  readonly property string agentRoot: configured ? String(config.agentDir || "agents/longhand").replace(/^\/+|\/+$/g, "").split("/")[0] : ""
  // Whether the note in the page is today's — checked against the clock,
  // so a page left open past midnight knows its note became yesterday's.
  property string today: ""
  readonly property bool isToday: noteDate !== "" && noteDate === today
  Timer { interval: 30000; running: true; repeat: true; onTriggered: root.today = root.configured ? root.todayStamp() : "" }
  property bool exists: false         // false: a day with no file yet, written on the first word
  property string text: ""
  property string header: ""
  property string frontmatter: ""     // the note's own `---` block, page-owned like the link line
  property string body: ""
  // A day the student marked private: the runner refuses it whole, so the
  // page must not even offer the agent. One line of frontmatter is the
  // mark, because that is what `longhand-agent` reads (note_is_private).
  readonly property bool notePrivate: /(^|\n)agent:[ \t]*false[ \t]*(\n|$)/.test(frontmatter)
  property bool ready: false
  property bool pending: false
  property bool saving: false
  // One write at a time. A save asked for while one is on its way waits
  // here, the newest text only, and goes when that one lands; `saving`
  // stays true until the last has. Until 2026-11-15 a save started over
  // one in flight, and Quickshell, finishing the older first, said
  // `saved` inside the newer `setText`: `saving` went false while the
  // newer was still on its way, and the check — which waits for the save —
  // read the note a write too early (a line Ctrl+Z had just brought back
  // still read cancelled, and the check cancelled its deadline again).
  property bool queued: false
  property string queuedText: ""
  property string error: ""
  // A write that never says it landed. Quickshell drops a write's `saved`
  // when the `setText` ran inside its own `loadFailed` (2026-11-17: today's
  // note seeded from the template that way, `saving` never went false, and
  // every later save waited behind it in memory for 71 minutes until the
  // shell restarted and the text was gone). `landWait` after a write with no
  // `saved`, the service lets go of it and writes what it holds again;
  // `stalled` says so until a write lands, and the page shows it.
  property int landWait: 4000
  property bool stalled: false
  property int stalls: 0
  onSavingChanged: if (saving) landWatch.restart(); else landWatch.stop()
  Timer { id: landWatch; interval: root.landWait; onTriggered: root.unstick() }
  // A write the system refused (a file made read-only, a disk full, on
  // Windows a file a virus scanner or the indexer holds): why, until a
  // write lands. Until 2026-12-09 one refusal set `error`, which hid the
  // editor and turned every later save away for good; a day opened then
  // loaded over the words that were never written, and the same note
  // opened again laid the older disk text over them. Now it is a stall:
  // `saving` stays true, so nothing is loaded over the words and the page
  // waits for them as for any write on its way, and the newest text is
  // written again after `retryWait`, twice as long each time it is refused
  // again (up to half a minute), until one lands. The page says so once.
  property string writeError: ""
  property int refusals: 0           // refused writes since one last landed
  property int retryWait: 1000
  Timer { id: retryTimer; interval: root.retryWait; onTriggered: root.reread(root.notePath) }

  signal loaded()
  // The note changed on disk while open: `before` is the body the page
  // last wrote or read, so what changed there can be told from what was
  // typed here and not yet saved (Outside.js).
  signal externalChange(string before)
  // The open note's file went away outside (deleted, or moved in Obsidian):
  // the page keeps its words, and the next one typed writes them back.
  signal goneOutside()
  signal savedNow()
  signal stall()
  signal writeFailed(string why)
  signal refused()                   // every refusal of the open note's write, the first included

  // Where the runner lives and where it writes. The page only reads these.
  readonly property string runner: (config && config.runner) || (Quickshell.env("HOME") + "/.local/bin/longhand-agent")
  readonly property string readBin: (config && config.read) || (Quickshell.env("HOME") + "/.local/bin/longhand-read")
  readonly property string agentDir: configured ? config.vault + "/" + (config.agentDir || "agents/longhand") : ""
  readonly property string statePath: agentDir !== "" && noteDate !== "" ? agentDir + "/daily/" + noteDate + ".json" : ""

  property string lastWritten: ""
  // What the file holds as far as the page knows: the text last read, or
  // last written and landed. A read asked for when the file changed on
  // disk is told from our own write's echo by it.
  property string known: ""
  property string inFlight: ""     // the text of the write on its way
  // The file changed on disk while a write was on its way: Quickshell's
  // write cancels a read under way, and its read waits for nothing while
  // a write is live, so the change was never taken in and the next save
  // wrote over it. Now it is read once that write lands, before the next.
  property bool changedDuring: false
  property bool rereading: false   // a read of the open note asked for by reread(), not back yet
  // The file as it was when it went away outside: while the page's text is
  // still that, nothing writes it back (leaving it flushes); a word typed does.
  property string goneText: ""

  // Obsidian's daily-notes format is a moment.js string; Qt wants its own
  // tokens. Only the tokens a date format plausibly uses are mapped.
  function momentToQt(fmt) {
    return fmt.replace(/YYYY/g, "yyyy").replace(/YY/g, "yy").replace(/DD/g, "dd")
      .replace(/ddd/g, "ddd").replace(/HH/g, "HH").replace(/mm/g, "mm")
  }

  function dailyFormat() {
    return (config.daily && config.daily.format) || "YYYY-MM-DD"
  }

  function todayStamp() {
    return Qt.formatDate(new Date(), momentToQt(dailyFormat()))
  }

  function pathFor(stamp) {
    return config.vault + "/" + config.daily.dir + "/" + stamp + ".md"
  }

  function templatePath() {
    return config.daily && config.daily.template ? config.vault + "/" + config.daily.template + ".md" : ""
  }

  // Obsidian template variables: {{date}}, {{date:FMT}}, {{title}}. Enough
  // for a one-line template; anything else passes through untouched.
  // Split disk text into the page-owned header line and the student's body.
  function splitHeader(t) {
    // Frontmatter first (Obsidian properties, and the agent: false mark),
    // then the agent link line. Neither ever enters the editor; both are
    // written back unchanged unless the page itself changes them.
    var fm = t.match(/^---\n[\s\S]*?\n---\n?/)
    root.frontmatter = fm ? fm[0] : ""
    var rest = fm ? t.substring(fm[0].length) : t
    var m = rest.match(/^(\[\[[^\]\n]*\|agent\]\])\n?/)
    if (!m) { root.header = ""; root.body = rest; return }
    root.header = m[1]
    root.body = rest.substring(m[0].length)
  }

  // Mark the open note private, or take the mark off; the caller saves.
  // Only the `agent:` line is ours: any other property the student (or
  // Obsidian) put there survives, and an otherwise empty block goes rather
  // than being left behind as two bare rules.
  function setPrivate(on) {
    var fm = root.frontmatter
    var body = fm.replace(/^---\n/, "").replace(/\n---\n?$/, "")
    var lines = fm === "" ? [] : body.split("\n").filter(function (l) { return !/^agent:[ \t]*(true|false)[ \t]*$/.test(l) })
    if (on) lines.push("agent: false")
    var kept = lines.filter(function (l) { return l.trim() !== "" })
    root.frontmatter = kept.length === 0 ? "" : "---\n" + kept.join("\n") + "\n---\n"
  }

  // The blank line after the link is what keeps the link its own block for
  // the runner; put it back if the student deleted it.
  function joinHeader(bodyText) {
    var rest = root.header === "" ? bodyText
      : root.header + "\n" + (bodyText.charAt(0) === "\n" ? bodyText : "\n" + bodyText)
    return root.frontmatter + rest
  }

  function renderTemplate(raw, stamp) {
    var now = new Date()
    return raw
      .replace(/\{\{date:([^}]+)\}\}/g, function (_, f) { return Qt.formatDate(now, momentToQt(f)) })
      .replace(/\{\{date\}\}/g, stamp)
      .replace(/\{\{title\}\}/g, stamp)
      .replace(/\{\{time\}\}/g, Qt.formatTime(now, "HH:mm"))
  }

  // Point at a day's file (`stamp` is its name without .md). Same file:
  // re-read it only when nothing is pending or in flight, so an edit made
  // elsewhere while the page was closed shows up, and a save still landing
  // can never be overwritten by its own past. Another file: load fresh. The
  // page must flush, and wait for a save in flight, before switching.
  function openDate(stamp) {
    if (!configured) return
    var p = pathFor(stamp)
    root.today = todayStamp()
    if (p === notePath && ready) {
      if (!saving && !pending) root.reread(p)
      return
    }
    if (root.refusedHere(p)) return
    root.writeQueued()
    root.ready = false
    root.error = ""
    root.noteDate = stamp
    root.filePath = ""
    root.readOnly = false
    root.notePath = p
    root.lastWritten = ""
    root.goneText = ""
    root.known = ""
    root.changedDuring = false
    root.rereading = false
    if (noteFile.path === p) noteFile.reload()
    else noteFile.path = p
  }

  // Point at a file of the notes (vault-relative). It is never created: a
  // file that is not there says so.
  function openFile(rel, readOnly) {
    if (!configured) return
    // A whole path: a note written outside the vault for the page to show
    // (a project's page, 2026-11-16), read-only.
    var p = Links.isAbs(rel) ? rel : config.vault + "/" + rel
    root.today = todayStamp()
    root.readOnly = !!readOnly
    if (p === notePath && ready) {
      if (!saving && !pending) root.reread(p)
      return
    }
    if (root.refusedHere(p)) return
    root.writeQueued()
    root.ready = false
    root.error = ""
    root.noteDate = ""
    root.filePath = rel
    root.notePath = p
    root.lastWritten = ""
    root.goneText = ""
    root.known = ""
    root.changedDuring = false
    root.rereading = false
    if (noteFile.path === p) noteFile.reload()
    else noteFile.path = p
  }

  function openToday() {
    if (configured) root.openDate(todayStamp())
  }

  // Words the system refused to write are this note's alone: another
  // file is not loaded over them. The page holds the day asked for until
  // the write lands (Page.openNote); this is for any other way in.
  function refusedHere(p) {
    if (root.writeError === "" || !root.ready || p === root.notePath) return false
    console.warn("longhand.page: " + root.notePath + " is not written yet (" + root.writeError + "); not opening " + p)
    return true
  }

  // Called by the page with the editor's text (the body). No-ops when nothing
  // changed since the last write, so a save per keystroke never touches disk
  // twice.
  function save(bodyText) {
    if (!ready || error !== "" || root.readOnly) return
    // A day opened from the calendar has no file until something is
    // written in it; looking at it must not create one.
    if (!root.exists && bodyText.trim() === "") { root.pending = false; return }
    var content = root.joinHeader(bodyText)
    if (content === lastWritten || (!root.exists && content === root.goneText)) { root.pending = false; return }
    root.goneText = ""
    root.lastWritten = content
    root.text = content
    root.body = bodyText
    // Behind a write on its way, or a read of a change on disk: that read
    // comes first, so what changed there is taken in, not written over.
    if (root.saving || root.rereading) {
      root.queued = true
      root.queuedText = content
      if (!root.saving) landWatch.restart()
      return
    }
    root.write(content)
  }

  // Before another file is opened: a text still waiting is this file's, and
  // goes now (Quickshell finishes a write before it changes path).
  function writeQueued() {
    if (!root.queued) return
    root.queued = false
    root.inFlight = root.queuedText
    noteFile.setText(root.queuedText)
  }

  // The text that waited, once the write before it has landed.
  function writeLatest() {
    if (!root.queued) return
    root.queued = false
    root.write(root.queuedText)
  }

  // With nothing on its way, Quickshell writes unless the file already
  // holds exactly this — and then says nothing at all: that is landed too.
  function write(content) {
    if (noteFile.text() === content) {
      root.known = content
      root.saving = false
      root.stalled = false
      root.pending = false
      root.savedNow()
      return
    }
    root.saving = true
    root.inFlight = content
    landWatch.restart()
    noteFile.setText(content)
  }

  // Read the open note again, from here, outside any FileView handler:
  // when it changed on disk, after a write it changed during, and before a
  // refused write is tried again. What comes back is told from our own
  // writing by `known` (noteFile's onLoaded).
  function reread(p) {
    if (p !== root.notePath || !root.ready) return
    root.rereading = true
    noteFile.reload()
  }

  // A refused write, tried again with the newest text. Quickshell, after
  // a refusal, holds that text as the file's and would take the same text
  // again for no change, so the file is read first (retryTimer → reread).
  function writeAgain() {
    if (!root.saving || root.writeError === "" || !root.ready || root.readOnly) return
    root.queued = false
    root.inFlight = root.lastWritten
    landWatch.restart()
    noteFile.setText(root.lastWritten)
  }

  function clearRefusal() {
    root.writeError = ""
    root.refusals = 0
    root.stalled = false
    retryTimer.stop()
  }

  // The page has kept the refused words elsewhere (Page.setAside) and the
  // person goes on to another note: this one is no longer written, and the
  // file is left as it is on disk.
  function letGo() {
    root.clearRefusal()
    landWatch.stop()
    root.queued = false
    root.changedDuring = false
    root.rereading = false
    root.saving = false
    root.pending = false
  }

  // A write that never said it landed: let go of it and write the newest
  // text again, from here, outside any FileView handler. `lastWritten` is
  // always the newest text handed in (a queued one included).
  function unstick() {
    // A read asked for before a save never came back: the save goes.
    if (!root.saving) { if (root.rereading && root.queued) { root.rereading = false; root.writeLatest() } return }
    root.rereading = false
    // Another file still loading: its text is not known yet, so wait.
    if (!root.ready) { landWatch.restart(); return }
    console.warn("longhand.page: a write to " + root.notePath + " never said it landed; writing again")
    root.stalls += 1
    root.stalled = true
    root.stall()
    // The file changed on disk meanwhile: read it before writing again.
    if (root.changedDuring && !root.readOnly && root.error === "") {
      root.changedDuring = false
      root.queued = true
      root.queuedText = root.lastWritten
      landWatch.restart()
      root.reread(root.notePath)
      return
    }
    root.saving = false
    root.queued = false
    if (root.readOnly || root.error !== "") return
    root.write(root.lastWritten)
  }

  // Today's note seeded from the template, one tick after `loadFailed`:
  // a `setText` inside that handler lands but never says `saved`. Only if
  // the same file is still open; a save asked for meanwhile is newer and
  // goes instead.
  function seed(p, content) {
    if (noteFile.path !== p || !root.saving) return
    if (root.queued) { root.queued = false; content = root.queuedText }
    root.inFlight = content
    landWatch.restart()
    noteFile.setText(content)
  }

  function markPending(bodyText) {
    root.pending = root.joinHeader(bodyText) !== lastWritten
  }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    printErrors: false
    onLoaded: {
      root.needsSetup = false
      root.vaultMissing = ""
      try {
        var was = root.notesWhere()
        root.config = JSON.parse(text())
        root.configError = root.configured ? "" : "config.json needs vault and daily.dir"
        if (root.configured) root.runPreflight()
        if (was !== "" && root.configured && root.notesWhere() !== was) root.notesMoved()
      } catch (e) {
        root.config = ({})
        root.configError = "config.json is not valid JSON: " + e
      }
    }
    onLoadFailed: function (err) {
      root.config = ({})
      root.configError = "No config at " + root.configPath
      root.needsSetup = true
    }
    onFileChanged: reload()
  }

  // The first run wrote the config: a file that was not there is not
  // watched, so it is read again by hand.
  function reloadConfig() { configFile.reload() }
  // Where the notes are, as the config says: the folder and its daily
  // notes' folder and names. Another, read while the page was set up
  // already (Settings → Your notes), is `notesMoved`: `configured` stays
  // true, so nothing else said so, and the note open, the projects and
  // the files stayed the old folder's until a restart (2026-12-09).
  function notesWhere() {
    var c = root.config
    return c && c.vault && c.daily && c.daily.dir ? [c.vault, c.daily.dir, c.daily.format || ""].join("\n") : ""
  }
  signal notesMoved()

  readonly property string pageFsPy: Links.fromFileUrl(Qt.resolvedUrl("page_fs.py").toString())

  function runPreflight() {
    if (!root.configured) return
    // A config read again while the last look runs (another folder chosen
    // as the page starts): looked at again once it ends, or the folder
    // the look began with was the one said (2026-12-09).
    if (preflightProc.running) { preflightProc.again = true; return }
    var customRunner = !!(root.config && root.config.runner)
    var customRead = !!(root.config && root.config.read)
    preflightProc.command = [
      "python3", root.pageFsPy, "preflight",
      String(root.config.vault || ""), root.runner, root.readBin,
      customRunner ? "1" : "", customRead ? "1" : ""
    ]
    preflightProc.running = true
  }

  Process {
    id: preflightProc
    property bool again: false
    onExited: if (preflightProc.again) { preflightProc.again = false; later.call(root.runPreflight) }
    stdout: StdioCollector {
      onStreamFinished: {
        var s = text.trim()
        if (preflightProc.again) return             // about a config read before this one
        if (s.indexOf("vault:") === 0) {
          // Moved or renamed: the page asks where it is now (Page.qml,
          // the problem's card), as Settings → Your notes does; nobody
          // edits config.json (2026-12-09).
          root.vaultMissing = s.slice(6)
          root.configError = "Your notes folder is not there: " + s.slice(6)
          root.ready = false
        } else if (s.indexOf("missing:") === 0) {
          root.toolWarning = "not installed:" + s.slice(8) + (Qt.platform.os === "windows"
            ? " — `pip install -e windows` (from the repo) makes them beside Longhand's Python"
            : Qt.platform.os === "osx"
              ? " — run `tools/install` (from the repo) to install them into Longhand's Python"
              : " — tools/install links them into ~/.local/bin")
        } else {
          root.toolWarning = ""
        }
      }
    }
  }

  FileView {
    id: templateFile
    path: root.templatePath()
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: noteFile
    atomicWrites: true
    printErrors: false
    // Obsidian (or anything) may write the note while the page has it
    // open: re-read it then, so the next keystroke does not write over what
    // was written there. Our own writes read back as `lastWritten` and are
    // ignored below.
    watchChanges: true
    onFileChanged: if (root.saving) root.changedDuring = true; else root.reread(root.notePath)
    onLoaded: {
      var t = text()
      var asked = root.rereading && root.ready
      root.rereading = false
      var wasSaving = false
      if (asked) {
        // Read again by reread(): the newest text is there (a refused write
        // landed after all, or the echo of our own) …
        if (t === root.lastWritten) {
          root.known = t
          if (!root.saving) return
          root.queued = false
          root.clearRefusal()
          root.saving = false
          root.pending = false
          root.savedNow()
          return
        }
        // … or nothing changed there: what waits is written now.
        if (t === root.known) {
          if (root.writeError !== "") later.call(root.writeAgain)
          else if (root.queued) later.call(root.writeLatest)
          return
        }
        // Changed outside. What waited to be written is in the page's text
        // still, and is laid beside what came (Outside.js), measured from
        // what the file held before.
        wasSaving = root.saving
        root.queued = false
        root.clearRefusal()
        root.saving = false
        root.splitHeader(root.known)
      } else if (root.ready && (root.saving || t === root.lastWritten)) {
        // A load that lands while our own write is in flight, or that reads
        // back exactly what we wrote, carries no news.
        return
      }
      var external = root.ready
      var before = root.body
      root.exists = true
      root.goneText = ""
      root.lastWritten = t
      root.known = t
      root.text = t
      root.splitHeader(t)
      root.ready = true
      root.pending = false
      if (external) root.externalChange(before)
      else root.loaded()
      if (wasSaving) root.savedNow()
    }
    onLoadFailed: function (err) {
      // A read asked for before writing again or before a queued save: no
      // file there, or none readable, the words are written all the same.
      if (root.rereading && root.ready) {
        root.rereading = false
        if (root.writeError !== "") { later.call(root.writeAgain); return }
        if (root.queued) { later.call(root.writeLatest); return }
      }
      root.rereading = false
      // Still gone, and asked for again (the same day opened, the page
      // opened over it): not seeded from the template now either, nor its
      // words taken from the page (2026-12-09: the template came back and
      // the words held were wiped from the editor, undo and all).
      if (err === FileViewError.FileNotFound && root.ready && !root.exists && root.goneText !== "") {
        root.pending = false
        return
      }
      // Gone while open (deleted or moved outside): not seeded again from
      // the template, nor emptied — its words stay in the page, and the next
      // one typed writes them back (2026-11-28: today's note deleted in
      // Obsidian came straight back as the template).
      if (err === FileViewError.FileNotFound && root.ready && root.exists && !root.saving) {
        root.exists = false
        root.goneText = root.lastWritten
        root.lastWritten = ""
        root.pending = false
        root.goneOutside()
        return
      }
      if (err === FileViewError.FileNotFound && root.noteDate !== "") {
        // No note for this day. Today: seed it from the template now, the
        // one create path, as Obsidian would on its side. Any other day:
        // hold the template's header ready but write nothing until the
        // student does.
        var raw = ""
        try { raw = templateFile.text() } catch (e) { raw = "" }
        var seed = raw ? root.renderTemplate(raw, root.noteDate) : ""
        root.text = seed
        root.splitHeader(seed)
        root.ready = true
        root.pending = false
        if (root.noteDate === root.todayStamp()) {
          root.lastWritten = seed
          root.exists = seed !== ""
          // Not from in here (see `seed`): the write goes a tick later,
          // `saving` from now, so a keystroke meanwhile waits behind it.
          if (seed !== "") { root.saving = true; later.call(root.seed, root.notePath, seed) }
        } else {
          root.lastWritten = ""
          root.exists = false
        }
        root.loaded()
        return
      }
      root.error = "Cannot read " + root.notePath + ": " + FileViewError.toString(err)
      root.ready = false
    }
    // Quickshell says `saved` for an atomic write whose last step, the
    // rename over the old file, failed (fileview.cpp: "Atomic commit
    // failed" sets no error; a disk full as the temp file is flushed is
    // one way there). Not checked here: telling that from a change made
    // outside the moment after would cost a read after every save. The
    // watcher's read of the file, which follows nearly every save, is
    // where such a write would show: as the older text, taken for a change
    // made outside.
    onSaved: {
      root.exists = true
      root.known = root.inFlight
      root.clearRefusal()
      // Changed on disk while this was on its way: read before anything
      // more is written (`changedDuring`).
      var again = root.changedDuring
      root.changedDuring = false
      // Not from in here: Quickshell says `saved` while the write that
      // landed still counts as its live one, and a `setText` now would
      // finish it again, say `saved` again, and lose the new write's own.
      if (root.queued) { later.call(again ? root.reread : root.writeLatest, root.notePath); return }
      root.saving = false
      root.pending = false
      root.savedNow()
      if (again) later.call(root.reread, root.notePath)
    }
    onSaveFailed: function (err) {
      var why = FileViewError.toString(err)
      // A write to a file no longer open (finished as another was opened):
      // its words are not in the page any more to write again.
      if (!root.ready || noteFile.path !== root.notePath) {
        console.warn("longhand.page: could not write " + noteFile.path + ": " + why)
        root.writeFailed(why)
        return
      }
      console.warn("longhand.page: could not write " + root.notePath + ": " + why + "; trying again")
      var first = root.writeError === ""
      root.writeError = why
      root.refusals += 1
      root.stalled = true
      root.stalls += 1
      root.changedDuring = false
      landWatch.stop()
      retryTimer.interval = first ? root.retryWait : Math.min(retryTimer.interval * 2, 30000)
      retryTimer.restart()
      if (first) root.writeFailed(why)
      root.refused()
    }
  }
}
