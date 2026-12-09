import QtQuick
import Quickshell
import Quickshell.Io

// Which Longhand this is, and whether a newer one is out (2026-11-29; the
// product owner on a Mac, v0.1.0: "How do I know about a version update of
// the app? How do I know what has changed?"). All of it is asked of
// `longhand version --json` (tools/updates.py), which keeps what GitHub
// said in the state folder; this holds what it answered for the page and
// the host's menu (windows/Main.qml reads page.updates).
//
// When GitHub is asked: once a day at most, and only while Settings →
// Updates has the daily look on — `--if-due` when the page opens and
// every hour while Longhand runs (the hour asks GitHub nothing until a day
// has passed); and when the person asks (look now, Check for Updates…),
// on or off. Nothing else goes out.
Item {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: up
  required property var svc
  visible: false

  // The `longhand` command: Omarchy's links it into ~/.local/bin (cli/longhand),
  // the host's too, or finds it by that name where it did not (qs_io.SCRIPTS).
  readonly property string bin: (svc.config && svc.config.longhand) || (Quickshell.env("HOME") + "/.local/bin/longhand")

  property var status: null
  readonly property string version: status ? String(status.version || "") : ""
  readonly property string base: status ? String(status.base || "") : ""
  readonly property bool newer: !!status && !!status.newer
  readonly property string latest: status ? String(status.latest || "") : ""
  readonly property bool notice: !!status && !!status.notice
  readonly property bool lookOn: !status || status.enabled !== false
  readonly property var lastUpdate: status ? status.lastUpdate : null
  // An update chosen here that did not end well: said under the date until
  // seen (`ack`), with where its log is.
  readonly property bool failed: !!lastUpdate && lastUpdate.ok === false
  // How it updates (2026-12-09, Settings → Updates; tools/updates.py,
  // MODES): "tell", "ready" (got in the background, one restart to
  // finish) or "quit" (got ready, installed when Longhand quits; on
  // Omarchy when the page is put away). `ready`: the newer one, downloaded.
  readonly property string mode: status && status.mode ? String(status.mode) : "tell"
  readonly property var ready: status && status.ready && newer ? status.ready : null
  readonly property bool isReady: !!up.ready && String(up.ready.tag || "") === up.latest
  readonly property bool preparing: prepareProc.running || (!!status && !!status.preparing)
  property string prepareError: ""  // why it could not be got ready: the line says the newer one as before

  property bool looking: false      // a look the person asked for, on its way
  property bool looked: false       // …done: the card says what it found
  property bool updating: false     // the update started: Longhand quits (or the page reloads) when it is done
  property string startError: ""

  signal statusRead()

  property var pendingArgs: null
  // One `longhand version` at a time; what is asked meanwhile goes with the next.
  function run(args) {
    if (versionProc.running) { up.pendingArgs = (up.pendingArgs || []).concat(args); return }
    var a = args.slice()
    if (a.indexOf("--check") >= 0) a = a.filter(function (x) { return x !== "--if-due" })
    var seenAt = -1, flags = []
    for (var i = 0; i < a.length; i++) {
      if (a[i] === "--seen" || a[i] === "--dismiss") { flags.push(a[i], a[i + 1]); i++; continue }
      if (flags.indexOf(a[i]) < 0) flags.push(a[i])
    }
    versionProc.asked = flags
    versionProc.command = [up.bin, "version", "--json"].concat(flags)
    versionProc.running = true
  }
  function refresh() { up.run([]) }
  function due() { up.run(["--if-due"]) }
  function lookNow() { up.looking = true; up.looked = false; up.run(["--check"]) }
  function seen(v) { if (v) up.run(["--seen", v]) }
  function dismiss() { if (up.latest !== "") up.run(["--dismiss", up.latest]) }
  // The line's "not now" (2026-12-09): put away until Longhand starts
  // again or the day turns. It was `--dismiss`, the card's Skip this
  // version, and the line did not come back until a newer one.
  property string notNowOn: ""
  readonly property bool notNow: { up.svc.today; return up.notNowOn !== "" && up.notNowOn === Qt.formatDate(new Date(), "yyyy-MM-dd") }
  function putOff() { up.notNowOn = Qt.formatDate(new Date(), "yyyy-MM-dd") }
  function ack() { up.run(["--ack"]) }

  Process {
    id: versionProc
    property var asked: []
    stdout: StdioCollector {
      onStreamFinished: {
        try { up.status = JSON.parse(text) } catch (e) {}
        if (versionProc.asked.indexOf("--check") >= 0) { up.looking = false; up.looked = true }
        // A good end needs no word: what is new says it. A bad one stays
        // until it is seen.
        if (up.lastUpdate && up.lastUpdate.ok) { up.updating = false; later.call(up.ack) }
        if (up.failed) up.updating = false
        up.statusRead()
        up.prepareIfDue()
      }
    }
    onExited: {
      if (versionProc.asked.indexOf("--check") >= 0 && up.looking) { up.looking = false; up.looked = true }
      if (up.pendingArgs) { var a = up.pendingArgs; up.pendingArgs = null; later.call(function () { up.run(a) }) }
    }
  }

  // Every hour while Longhand runs: GitHub is asked only once a day has passed.
  Timer { interval: 3600 * 1000; running: true; repeat: true; onTriggered: up.due() }
  // While an update runs and the page is still here (Omarchy: nothing is
  // quit), how it ended is looked for.
  Timer { interval: 1500; running: up.updating; repeat: true; onTriggered: up.refresh() }
  Component.onCompleted: up.refresh()

  // Got ready in the background: `longhand update --prepare` (tools/upkeep.py,
  // prepare), once the look has seen a newer one and Settings says "ready"
  // or "quit". Tried again an hour after one that could not be.
  property var prepareTried: ({})     // tag → when it was last tried
  function prepareIfDue() {
    if (!up.status || up.mode === "tell" || !up.newer || up.isReady || up.preparing || up.updating) return
    var at = up.prepareTried[up.latest] || 0
    if (Date.now() - at < 3600 * 1000) return
    var tried = Object.assign({}, up.prepareTried)
    tried[up.latest] = Date.now()
    up.prepareTried = tried
    up.prepareError = ""
    prepareProc.command = [up.bin, "update", "--prepare"]
    prepareProc.running = true
  }
  Process {
    id: prepareProc
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = String(text).trim().split("\n")
        var why = ""
        for (var i = 0; i < lines.length; i++) if (lines[i].indexOf("longhand update: ") === 0) why = lines[i].slice(17)
        up.prepareError = why
      }
    }
    onExited: later.call(up.refresh)
  }

  // The update: `longhand update --from-app`, which starts it in a process
  // of its own and says so at once (tools/upkeep.py, start_app_update).
  function startUpdate() {
    if (updateProc.running || up.updating) return
    up.startError = ""
    updateProc.command = [up.bin, "update", "--from-app"]
    updateProc.running = true
  }
  Process {
    id: updateProc
    stdout: StdioCollector {
      onStreamFinished: {
        var r = null
        try { r = JSON.parse(String(text).trim().split("\n").pop()) } catch (e) {}
        up.begun(r)
      }
    }
  }
  // What `--from-app` said: started, or why not.
  function begun(r) {
    if (r && r.started) {
      // A run before's step and end are not this one's (upkeep took their
      // files away): until the next read, the steps start over rather
      // than flash back from where that one stopped.
      if (up.status) up.status = Object.assign({}, up.status, { progress: null, lastUpdate: null })
      up.updating = true
    } else up.startError = r && r.error ? r.error : "the update did not start"
  }
}
