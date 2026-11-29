import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Links.js" as Links
import "Shortcuts.js" as Sc

// The first run (docs/install.md). With no config yet the page asks two
// things in the note's place: where the notes are, and which model answers
// in the margin. `longhand-agent setup detect` says what is already on the
// machine (Obsidian's own list of vaults and their daily-note settings, the
// model programs and their sign-ins); `setup write` writes the config from
// the answers, and the page opens today's note. Nobody edits JSON.
//
// The model question again, later (mode "model", Settings → The agent;
// ModelSheet.qml): `setup model` changes only the config's model, and the
// sheet goes back to Settings.
//
// Keys: ↑↓ choose, Enter takes it, Esc a step back (and away from the first).
// In the path: Tab completes it, Ctrl+B opens the system's folder picker
// (a Mac and Windows). While a sign-in runs, Esc stops waiting for it.
FocusScope {
  id: setup
  required property Item page
  required property var svc
  signal done()

  property string mode: "first"         // "first": no config yet; "model": the model alone, from Settings
  readonly property bool modelOnly: mode === "model"
  property bool shown: svc.needsSetup
  visible: shown
  focus: visible
  // The system's folder picker: on a Mac and on Windows (FolderPick.qml).
  readonly property bool canPick: page.onMac || page.onWindows

  property var found: null              // `setup detect`
  property bool detecting: false
  // notes → (path) → (daily) → agent → writing; `error` shows what failed.
  property string step: "notes"
  property int pick: 0
  // The notes' answer: {path, create, daily} (daily null: worked out from
  // the folder's own Obsidian settings by `setup write`).
  property var notes: null
  property var vault: null              // the detected vault picked, for the daily step
  property bool obsidianToo: false
  property string model: "none"
  property string error: ""
  property string signing: ""           // the route whose sign-in runs: codex, claude or opencode
  property var matches: []              // Tab in the path: the folders it could go on to
  property alias pathText: pathField.text

  onVisibleChanged: if (visible) { setup.reset(); setup.detect(); Qt.callLater(keys.forceActiveFocus) }
  Component.onCompleted: if (visible) { setup.detect(); Qt.callLater(keys.forceActiveFocus) }

  function reset() {
    setup.step = setup.modelOnly ? "agent" : "notes"; setup.pick = 0; setup.notes = null; setup.vault = null
    setup.obsidianToo = false; setup.model = "none"; setup.error = ""; setup.matches = []
  }
  function focusKeys() { (setup.step === "path" ? pathField : keys).forceActiveFocus() }

  // The model in the config now, and its route: what Settings shows as
  // chosen. "" is opencode on its agent definition's own model.
  readonly property string current: svc.config && svc.config.model !== undefined ? String(svc.config.model) : ""
  function routeOf(model) {
    return model === "none" ? "none" : model.indexOf("claude-code/") === 0 ? "claude"
      : model.indexOf("codex/") === 0 ? "codex" : model.indexOf("antigravity/") === 0 ? "antigravity" : "opencode"
  }
  function labelOf(route) { return route === "claude" ? "Claude Code" : route === "codex" ? "Codex" : route === "opencode" ? "opencode" : route }

  function detect() {
    if (detectProc.running) return
    setup.detecting = true
    detectProc.command = [svc.runner, "setup", "detect"]
    detectProc.running = true
  }

  // What each step offers: {key, title, detail}.
  readonly property var options: {
    var f = setup.found, out = []
    if (setup.step === "notes") {
      var vaults = f ? f.vaults : []
      for (var i = 0; i < vaults.length; i++)
        out.push({ key: "vault", vault: vaults[i], title: "Your Obsidian vault “" + vaults[i].name + "”",
                   detail: vaults[i].path + " · daily notes in " + vaults[i].daily.dir + "/" })
      out.push({ key: "new", title: "A new notes folder", detail: f ? f.newFolder : "~/Longhand" })
      out.push({ key: "path", title: "Another folder", detail: "type its path" })
    } else if (setup.step === "daily") {
      out.push({ key: "point", title: "Point Obsidian's daily notes there too",
                 detail: "Obsidian's old setting is kept beside it, as daily-notes.json.bak" })
      out.push({ key: "leave", title: "Leave Obsidian as it is",
                 detail: "Obsidian's daily-note button keeps making its own notes" })
    } else if (setup.step === "path" && setup.canPick) {
      out.push({ key: "pick", title: "Choose it in " + (page.onMac ? "Finder" : "Explorer") + "…", detail: Sc.label("setupPick") })
    } else if (setup.step === "agent") {
      var models = f ? f.models : []
      var now = setup.modelOnly ? setup.routeOf(setup.current) : ""
      for (var j = 0; j < models.length; j++) {
        var m = models[j]
        out.push({ key: "model", m: m, current: m.route === now, title: m.label + ", on " + m.plan,
                   detail: m.route === now ? "answering now" + (setup.current !== "" ? " (" + setup.current + ")" : "")
                     : m.signedIn === false
                     ? (m.signIn === "terminal" ? "not signed in yet: Enter opens a terminal for `" + m.signInCommand + "`, where you pick your provider"
                        : (m.route === "codex" ? "not signed in for Longhand yet" : "not signed in yet") + ": Enter opens the sign-in in your browser")
                     : "ready" })
      }
      out.push(setup.modelOnly
        ? { key: "none", current: now === "none", title: "No model",
            detail: now === "none" ? "the agent is off now; the page works without it" : "the page works without it; the agent is off until you choose one again" }
        : { key: "none", title: "Not now", detail: "the page works without it; the agent stays off until you choose one" })
    }
    return out
  }

  readonly property string question: setup.step === "notes" ? "Where are your notes?"
    : setup.step === "path" ? "Which folder?"
    : setup.step === "daily" ? "Obsidian's daily notes"
    : setup.step === "agent" ? "Which model answers in the margin?"
    : setup.step === "writing" ? (setup.modelOnly ? "Changing the model…" : "Setting up…")
    : setup.step === "error" ? "That did not work" : ""

  readonly property string explain: {
    if (setup.step === "notes")
      return setup.detecting && !setup.found ? "Looking for your Obsidian vaults…"
        : "Longhand writes a note for each day, as Markdown files in a folder of yours. An Obsidian vault works as it is."
    if (setup.step === "path")
      return "The folder's whole path; Tab completes it" + (setup.canPick ? ", or choose it in " + (page.onMac ? "Finder" : "Explorer") : "")
        + ". Its daily-note settings are read from Obsidian's, when it is a vault."
    if (setup.step === "daily") {
      var d = setup.vault ? setup.vault.daily : null, o = setup.vault ? setup.vault.obsidian : null, said = []
      if (d && d.changed.indexOf("folder") >= 0)
        said.push("Obsidian keeps this vault's daily notes at its top. Longhand keeps them in " + d.dir
          + "/, because nothing but you writes in the daily folder, and the agent keeps its own files in the vault.")
      if (d && d.changed.indexOf("format") >= 0)
        said.push("Obsidian names them " + o.format + "; Longhand reads names like 2026-11-29 (" + d.format + ").")
      return said.join(" ")
    }
    if (setup.step === "agent") {
      if (setup.signing === "opencode")
        return "Signing in to opencode in the terminal that opened: pick your provider there. This page checks again when it is done."
      if (setup.signing !== "")
        return "Signing in to " + setup.labelOf(setup.signing) + " in your browser. Come back here when it says you are signed in."
      return setup.found && setup.found.models.length === 0
        ? "Longhand's agent answers through Claude Code, Codex or opencode, on your own plan, and none of them is installed. "
          + "The page works without one."
        : "The agent answers in the margin when you ask, through a program you already use, on your own plan. Nothing else is sent anywhere."
    }
    if (setup.step === "error") return setup.error
    return ""
  }

  function back() {
    if (setup.signing !== "") { setup.stopSignIn(); return }
    if (setup.modelOnly) {
      if (setup.step === "error") { setup.step = "agent"; setup.pick = 0 }
      else if (setup.step === "agent") page.closeModel()
      return
    }
    if (setup.step === "agent") { setup.step = setup.vault && setup.vault.daily.changed.length ? "daily" : setup.notes && setup.notes.typed ? "path" : "notes"; setup.pick = 0 }
    else if (setup.step === "daily" || setup.step === "path" || setup.step === "error") { setup.step = "notes"; setup.pick = 0 }
    else if (page.overlayOpen) page.dismiss()
  }

  function take(i) {
    var o = setup.options[i]
    if (!o) return
    if (setup.step === "notes") {
      setup.vault = null
      if (o.key === "vault") {
        setup.vault = o.vault
        setup.notes = { path: o.vault.path, create: false, daily: o.vault.daily }
        setup.step = o.vault.daily.changed.length ? "daily" : "agent"
      } else if (o.key === "new") {
        setup.notes = { path: setup.found ? setup.found.newFolder : "", create: true, daily: null }
        setup.step = "agent"
      } else {
        setup.step = "path"
        Qt.callLater(pathField.forceActiveFocus)
        return
      }
    } else if (setup.step === "daily") {
      setup.obsidianToo = o.key === "point"
      setup.step = "agent"
    } else if (setup.step === "agent") {
      if (setup.modelOnly && o.current) { setup.done(); return }      // as it is: nothing to change
      if (o.key === "model" && o.m.signedIn === false && (o.m.signIn === "login" || o.m.signIn === "terminal")) {
        setup.signIn(o.m.route)
        return
      }
      setup.choose(o.key === "model" ? o.m.model : "none")
      return
    } else if (setup.step === "path" && o.key === "pick") {
      setup.pickFolder()
      return
    }
    setup.pick = 0
  }

  // The model taken: the whole config written on a first run, the model
  // alone in it from Settings.
  function choose(model) {
    setup.model = model
    if (setup.modelOnly) setup.setModel()
    else setup.write()
  }

  // A model program's sign-in (`setup login`): Codex and Claude Code in the
  // browser, opencode in a terminal; then what is there is found again, and
  // the model taken if it is now signed in.
  function signIn(route) {
    setup.signing = route
    loginProc.command = [svc.runner, "setup", "login", "--route", route]
    loginProc.running = true
  }
  function stopSignIn() {
    loginProc.route = ""                  // not taken when it comes back
    loginProc.running = false
    setup.signing = ""
    setup.detect()
  }

  function setModel() {
    setup.step = "writing"
    modelProc.command = [svc.runner, "setup", "model", "--model", setup.model]
    modelProc.running = true
  }

  // Tab in the path: the folders it could go on to (`setup complete`).
  function completePath() {
    if (completeProc.running) return
    completeProc.asked = pathField.text
    completeProc.command = [svc.runner, "setup", "complete", "--path", pathField.text]
    completeProc.running = true
  }
  // Whether the picker's module is there and its file reads (tests/page:
  // a native dialog opened in a test would wait for a click).
  function pickerLoads() { return Qt.createComponent("FolderPick.qml").status === Component.Ready }
  function pickFolder() {
    if (!setup.canPick) return
    if (!picker.item) { picker.active = true; return }      // opens once it has loaded
    picker.item.open()
  }

  function takePath() {
    var p = pathField.text.trim()
    if (p === "") return
    setup.notes = { path: p, create: false, daily: null, typed: true }
    setup.matches = []
    setup.step = "agent"
    setup.pick = 0
    keys.forceActiveFocus()
  }

  function write() {
    var n = setup.notes
    var cmd = [svc.runner, "setup", "write", "--vault", n.path, "--model", setup.model]
    if (n.create) cmd.push("--create")
    if (n.daily) cmd.push("--daily-dir", n.daily.dir, "--format", n.daily.format, "--template", n.daily.template)
    if (setup.obsidianToo) cmd.push("--obsidian")
    setup.step = "writing"
    writeProc.command = cmd
    writeProc.running = true
  }

  // The path's own keys; the rest are the field's.
  function pathKey(event) {
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { setup.takePath(); return true }
    if (event.key === Qt.Key_Escape) { setup.back(); keys.forceActiveFocus(); return true }
    if (Sc.hit(event, "setupComplete")) { setup.completePath(); return true }
    if (setup.canPick && Sc.hit(event, "setupPick")) { setup.pickFolder(); return true }
    return false
  }

  function key(event) {
    if (setup.signing !== "" && event.key === Qt.Key_Escape) { setup.stopSignIn(); return true }
    if (setup.step === "writing" || setup.signing !== "") return event.key === Qt.Key_Escape
    var n = setup.options.length
    if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) { if (n) setup.pick = (setup.pick + 1) % n; return true }
    if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) { if (n) setup.pick = (setup.pick + n - 1) % n; return true }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (setup.step === "error") {
        if (setup.modelOnly) setup.setModel()
        else if (setup.notes) setup.write()
        else { setup.step = "notes"; setup.pick = 0; setup.detect() }
        return true
      }
      setup.take(setup.pick); return true
    }
    if (event.key === Qt.Key_Escape) { setup.back(); return true }
    return false
  }

  Process {
    id: detectProc
    stdout: StdioCollector {
      onStreamFinished: {
        setup.detecting = false
        try { setup.found = JSON.parse(text) } catch (e) { setup.found = { vaults: [], models: [], newFolder: "" } }
        // After a sign-in: the model just signed in, if it now is.
        if (setup.step === "agent" && setup.signing === "" && loginProc.route !== "") {
          var ms = setup.found.models
          for (var i = 0; i < ms.length; i++)
            if (ms[i].route === loginProc.route && ms[i].signedIn) { loginProc.route = ""; setup.choose(ms[i].model); return }
          loginProc.route = ""
        }
        // From Settings: the row of the model answering now picked.
        if (setup.modelOnly && setup.step === "agent")
          for (var k = 0; k < setup.options.length; k++) if (setup.options[k].current) { setup.pick = k; break }
      }
    }
    onExited: function (code) {
      if (code !== 0) {
        setup.detecting = false
        setup.found = { vaults: [], models: [], newFolder: "" }
        setup.error = "Longhand's commands were not found (" + svc.runner + "). Run tools/install from Longhand's folder, then open the page again."
        setup.step = "error"
      }
    }
  }

  Process {
    id: loginProc
    property string route: ""
    onRunningChanged: if (running) route = setup.signing
    onExited: { setup.signing = ""; setup.detect() }
  }

  Process {
    id: modelProc
    stderr: StdioCollector { id: modelErr }
    onExited: function (code) {
      if (code === 0) { svc.reloadConfig(); setup.done(); return }
      var said = modelErr.text.trim().split("\n").filter(function (l) { return l.indexOf("longhand-agent:") === 0 })
      setup.error = (said.length ? said[said.length - 1].replace(/^longhand-agent:\s*/, "") : "the model could not be changed")
        + ". Enter tries again, Esc goes back."
      setup.step = "error"
    }
  }

  Process {
    id: completeProc
    property string asked: ""
    stdout: StdioCollector {
      onStreamFinished: {
        var r = null
        try { r = JSON.parse(text) } catch (e) { return }
        if (pathField.text !== completeProc.asked) return      // typed on since: the answer is old
        pathField.text = r.text
        pathField.cursorPosition = r.text.length
        setup.matches = r.matches.length > 1 ? r.matches : []
      }
    }
  }

  // The system's folder picker, loaded the first time it is asked for.
  Loader {
    id: picker
    active: false
    source: "FolderPick.qml"
    onLoaded: {
      item.accepted.connect(function () {
        pathField.text = Links.fromFileUrl(item.selectedFolder.toString())
        setup.takePath()
      })
      item.open()
    }
  }

  Process {
    id: writeProc
    stderr: StdioCollector { id: writeErr }
    onExited: function (code) {
      if (code === 0) { setup.done(); svc.reloadConfig(); return }
      var said = writeErr.text.trim().split("\n").filter(function (l) { return l.indexOf("longhand-agent:") === 0 })
      setup.error = (said.length ? said[said.length - 1].replace(/^longhand-agent:\s*/, "") : "the config could not be written")
        + ". Enter tries again, Esc goes back."
      setup.step = "error"
    }
  }

  Item {
    id: keys
    focus: true
    Keys.onPressed: function (event) {
      if (page.anywhereKey(event)) { event.accepted = true; return }
      if (setup.key(event)) event.accepted = true
    }
  }

  Column {
    id: col
    width: Math.min(parent.width, Math.round(page.measure * 1.2))
    x: Math.round((parent.width - width) / 2)
    spacing: page.sp(10)

    Text {
      visible: !setup.modelOnly
      textFormat: Text.PlainText
      text: "Welcome to Longhand"
      color: page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.title)
    }
    Text {
      visible: !setup.modelOnly
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: "A blank page for each day, yours alone. Two questions, and it is ready."
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    Item { visible: !setup.modelOnly; width: 1; height: page.sp(14) }

    Text {
      textFormat: Text.PlainText
      text: setup.question
      color: setup.step === "error" ? page.urgent : page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.body)
    }
    Text {
      visible: text !== ""
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: setup.explain
      color: page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    TextField {
      id: pathField
      visible: setup.step === "path"
      width: parent.width
      placeholderText: Qt.platform.os === "windows" ? "C:/Users/you/Notes" : "~/Notes"
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.body)
      foreground: page.foreground
      onTextEdited: setup.matches = []
      Keys.onPressed: function (event) { if (setup.pathKey(event)) event.accepted = true }
    }
    // Tab with more than one folder to go on to: their names.
    Text {
      visible: setup.step === "path" && setup.matches.length > 0
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: setup.matches.join("   ")
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }

    Item { width: 1; height: page.sp(4) }

    Repeater {
      model: setup.options
      Item {
        id: row
        required property var modelData
        required property int index
        // In the path the keys are the field's: no row is theirs.
        readonly property bool picked: setup.pick === index && setup.step !== "path"
        width: col.width
        height: rowCol.implicitHeight + page.sp(12)
        Rectangle {
          anchors.fill: parent
          anchors.leftMargin: -page.sp(10)
          anchors.rightMargin: -page.sp(10)
          radius: Style.cornerRadius
          color: row.picked ? Style.selectedFill : rowArea.containsMouse && page.handOn ? Style.hoverFill : "transparent"
        }
        MouseArea {
          id: rowArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { setup.pick = row.index; keys.forceActiveFocus(); setup.take(row.index) }
        }
        Column {
          id: rowCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: page.sp(2)
          Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: row.modelData.title
            color: page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.body)
          }
          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: row.modelData.detail
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
        }
      }
    }

    Item { width: 1; height: page.sp(10) }

    Text {
      textFormat: Text.PlainText
      text: setup.step === "path" ? "Tab completes it · Enter takes it · " + (setup.canPick ? Sc.label("setupPick") + " " + (page.onMac ? "Finder" : "Explorer") + " · " : "") + "Esc back"
        : setup.step === "error" ? "Enter tries again · Esc back"
        : setup.signing !== "" ? "Esc stops waiting"
        : setup.step === "writing" ? ""
        : "↑↓ choose · Enter takes it · Esc " + (setup.step === "notes" ? "closes" : "back")
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
}
