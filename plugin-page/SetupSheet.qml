import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// The first run (docs/install.md). With no config yet the page asks two
// things in the note's place: where the notes are, and which model answers
// in the margin. `longhand-agent setup detect` says what is already on the
// machine (Obsidian's own list of vaults and their daily-note settings, the
// model programs and their sign-ins); `setup write` writes the config from
// the answers, and the page opens today's note. Nobody edits JSON.
//
// Keys: ↑↓ choose, Enter takes it, Esc a step back (and away from the first).
FocusScope {
  id: setup
  required property Item page
  required property var svc
  signal done()

  visible: svc.needsSetup
  focus: visible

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
  property string signing: ""           // "codex" while its sign-in runs

  onVisibleChanged: if (visible) { setup.reset(); setup.detect(); Qt.callLater(keys.forceActiveFocus) }
  Component.onCompleted: if (visible) { setup.detect(); Qt.callLater(keys.forceActiveFocus) }

  function reset() {
    setup.step = "notes"; setup.pick = 0; setup.notes = null; setup.vault = null
    setup.obsidianToo = false; setup.model = "none"; setup.error = ""
  }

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
    } else if (setup.step === "agent") {
      var models = f ? f.models : []
      for (var j = 0; j < models.length; j++) {
        var m = models[j]
        out.push({ key: "model", m: m, title: m.label + ", on " + m.plan,
                   detail: m.signedIn === false
                     ? (m.signIn === "login" ? "not signed in for Longhand yet: Enter opens the sign-in in your browser"
                        : "not signed in yet: " + m.signIn + ", then it answers")
                     : "ready" })
      }
      out.push({ key: "none", title: "Not now", detail: "the page works without it; the agent stays off until you choose one" })
    }
    return out
  }

  readonly property string question: setup.step === "notes" ? "Where are your notes?"
    : setup.step === "path" ? "Which folder?"
    : setup.step === "daily" ? "Obsidian's daily notes"
    : setup.step === "agent" ? "Which model answers in the margin?"
    : setup.step === "writing" ? "Setting up…"
    : setup.step === "error" ? "That did not work" : ""

  readonly property string explain: {
    if (setup.step === "notes")
      return setup.detecting && !setup.found ? "Looking for your Obsidian vaults…"
        : "Longhand writes a note for each day, as Markdown files in a folder of yours. An Obsidian vault works as it is."
    if (setup.step === "path")
      return "The folder's whole path. Its daily-note settings are read from Obsidian's, when it is a vault."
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
      if (setup.signing !== "") return "Signing in to Codex in your browser. Come back here when it says you are signed in."
      return setup.found && setup.found.models.length === 0
        ? "Longhand's agent answers through Claude Code, Codex or opencode, on your own plan, and none of them is installed. "
          + "The page works without one."
        : "The agent answers in the margin when you ask, through a program you already use, on your own plan. Nothing else is sent anywhere."
    }
    if (setup.step === "error") return setup.error
    return ""
  }

  function back() {
    if (setup.signing !== "") return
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
      if (o.key === "model" && o.m.signedIn === false && o.m.signIn === "login") {
        setup.signing = "codex"
        loginProc.command = [svc.runner, "setup", "login"]
        loginProc.running = true
        return
      }
      setup.model = o.key === "model" ? o.m.model : "none"
      setup.write()
      return
    }
    setup.pick = 0
  }

  function takePath() {
    var p = pathField.text.trim()
    if (p === "") return
    setup.notes = { path: p, create: false, daily: null, typed: true }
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

  function key(event) {
    if (setup.step === "writing" || setup.signing !== "") return event.key === Qt.Key_Escape
    var n = setup.options.length
    if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) { if (n) setup.pick = (setup.pick + 1) % n; return true }
    if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) { if (n) setup.pick = (setup.pick + n - 1) % n; return true }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (setup.step === "error") {
        if (setup.notes) setup.write()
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
            if (ms[i].route === loginProc.route && ms[i].signedIn) { setup.model = ms[i].model; loginProc.route = ""; setup.write(); return }
          loginProc.route = ""
        }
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
      textFormat: Text.PlainText
      text: "Welcome to Longhand"
      color: page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.title)
    }
    Text {
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: "A blank page for each day, yours alone. Two questions, and it is ready."
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    Item { width: 1; height: page.sp(14) }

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
      Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { setup.takePath(); event.accepted = true }
        else if (event.key === Qt.Key_Escape) { setup.back(); keys.forceActiveFocus(); event.accepted = true }
      }
    }

    Item { width: 1; height: page.sp(4) }

    Repeater {
      model: setup.options
      Item {
        id: row
        required property var modelData
        required property int index
        readonly property bool picked: setup.pick === index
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
      text: setup.step === "path" ? "Enter takes it · Esc back"
        : setup.step === "error" ? "Enter tries again · Esc back"
        : setup.step === "writing" || setup.signing !== "" ? ""
        : "↑↓ choose · Enter takes it · Esc " + (setup.step === "notes" ? "closes" : "back")
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
}
