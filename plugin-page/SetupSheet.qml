import QtQuick
import QtQuick.Controls as QC
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Shortcuts.js" as Sc

// The first run (docs/install.md). With no config yet the page asks, in
// the note's place, where the notes are and which model answers beside
// them (and on the way, maybe Obsidian's daily notes; after, maybe the
// keys). `longhand-agent setup detect` says what is already on the
// machine (Obsidian's own list of vaults and their daily-note settings, the
// model programs and their sign-ins); `setup write` writes the config from
// the answers, and the page opens today's note. Nobody edits JSON.
//
// The model question again, later (mode "model", Settings → The agent;
// ModelSheet.qml): `setup model` changes only the config's model, and the
// sheet goes back to Settings. The notes' question again (mode "notes",
// Settings → Your notes, 2026-11-29): `setup vault` changes only the
// folder and its daily notes, the folder used until now left as it is.
// The fallback's (mode "fallback", Settings → The agent, 2026-11-30): the
// same question for the model that answers when the first cannot,
// `setup set --key fallbackModel` changing only that.
//
// Keys: ↑↓ choose, Enter takes it, R looks again (a program installed or
// signed in meanwhile), Esc a step back (and away from the first); C on
// a program's install line copies it; S is "Not now" on the model's
// question.
// In the path: Tab completes it, Ctrl+B opens the system's folder picker
// (a Mac and Windows), and Enter has `setup check` look at it before going
// on. While a sign-in runs, Esc stops it. On a first run only the window's
// own keys reach the page (Page.qml, setupKey): a pane opened over a page
// with no notes yet had nothing to show (2026-11-29, the onboarding pass).
//
// The mouse's way (2026-11-29, the buttons pass: on a Mac nobody found
// Esc): buttons under the list, each with its key on it, so the hand
// learns the key. Back on every step but the first; Not now where a step
// can be left unanswered (the model, Hyprland's keys), in place of the
// list's last row; Continue only where a path is typed, Try again on an
// error, Stop waiting while a sign-in runs. A choice step has no Next: a
// row clicked is the step forward. The buttons stay in reach at any size:
// the list scrolls above them. Obsidian's daily notes keep their two rows
// and no Not now: "Leave Obsidian as it is" is that, and the safe answer
// Enter takes.
//
// opencode signed in with no model of its own (its opencode.json names
// none, as after `opencode auth login`): taking it asks which of its models
// (`setup models`, the providers signed in, the one just signed in first),
// in a list typing narrows. "" ran the agent definition's own model, maybe
// on a provider with no key (2026-11-29). Esc goes back to the model question.
//
// On Omarchy one more question after the config is written, when nothing
// opens the page from anywhere yet: Longhand's Hyprland keys, kept as the
// keys sheet's last row keeps them (hyprkeys.py adopt). macOS and Windows
// register theirs with the install (2026-11-29, the first five minutes).
FocusScope {
  Later { id: soon }   // (not `later`: that is a property here) Qt.callLater that goes with this when it is taken away (Later.qml)
  id: setup
  required property Item page
  required property var svc
  signal done()

  property string mode: "first"         // "first": no config yet; "model": the model alone, from Settings; "notes": the folder alone
  readonly property bool modelOnly: mode === "model" || mode === "fallback"
  readonly property bool fallbackOnly: mode === "fallback"
  readonly property bool notesOnly: mode === "notes"
  readonly property bool later: mode !== "first"     // from Settings: the page's keys as everywhere, no welcome
  // The keys' question comes after the config is written: the sheet stays
  // for it even if the config is read meanwhile. A flag of its own, not
  // the step, which showing the sheet resets.
  property bool keysAsked: false
  property bool shown: svc.needsSetup || keysAsked || writingConfig
  // While `setup write` runs: the config can be read before it has
  // exited, and the sheet, hidden for that moment, came back reset (the
  // vault chosen forgotten) for the keys' question (2026-11-29).
  property bool writingConfig: false
  visible: shown
  focus: visible
  // Over the note's own Flickable, which Page.qml lays after this sheet in
  // the note's place and keeps shown under it: its MouseArea took a click
  // on the right half of the sheet, so a button there (Continue, Not now,
  // Try again) did nothing (2026-11-29, the buttons pass).
  z: 1
  // The system's folder picker (`setup pick`): on a Mac and on Windows,
  // and on a Linux desktop with kdialog or zenity (2026-11-29); its name
  // as `setup detect` says it. Never under Omarchy's shell.
  readonly property string pickerName: setup.found && setup.found.picker ? String(setup.found.picker)
    : page.onMac ? "Finder" : page.onWindows ? "Explorer" : ""
  readonly property bool canPick: setup.pickerName !== ""

  property var found: null              // `setup detect`
  property bool detecting: false
  // notes → (path) → (daily) → agent → writing → (keys); `error` shows what failed.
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
  // Where the keys are (tests/page: a button's click leaves them there).
  readonly property bool pathFocus: pathField.activeFocus
  readonly property bool listFocus: keys.activeFocus
  readonly property bool filterFocus: filterField.activeFocus
  property string errorFrom: ""         // the step Esc goes back to from an error ("detect": none, look again)
  property bool been: false             // Longhand has written in the folder chosen before
  property var checked: null            // `setup check` of the path typed
  property bool checking: false
  property bool binding: false          // the keys' question answered: hyprkeys.py adopt runs
  property var ocModels: null           // `setup models`: {models, providers}; null while it looks
  property var ocBefore: []             // opencode's providers signed in before its sign-in ran
  property alias filterText: filterField.text
  // Hyprland's keys are Longhand's to offer only on Omarchy.
  readonly property bool hyprHere: !page.onMac && !page.onWindows && !page.onLinuxDesktop
  // A word the step says first: a sign-in stopped or failed, a path that
  // will not do. Gone when the pick or the step moves.
  property string hold: ""
  onPickChanged: if (setup.signing === "") setup.hold = ""
  onStepChanged: { setup.hold = ""; flick.contentY = 0 }

  onVisibleChanged: if (visible) { setup.reset(); setup.detect(); soon.call(keys.forceActiveFocus) }
  // Back from a terminal or a browser (a program installed, a sign-in
  // done): looked at again, as R does, without asking for R (2026-11-29).
  Connections {
    target: Qt.application
    function onStateChanged() {
      if (Qt.application.state === Qt.ApplicationActive && setup.visible && setup.signing === "" && !setup.detecting
          && (setup.step === "notes" || setup.step === "agent"))
        setup.detect()
    }
  }
  Component.onCompleted: if (visible) { setup.reset(); setup.detect(); soon.call(keys.forceActiveFocus) }

  function reset() {
    setup.step = setup.modelOnly ? "agent" : "notes"; setup.pick = 0; setup.notes = null; setup.vault = null
    setup.obsidianToo = false; setup.model = "none"; setup.error = ""; setup.matches = []
    setup.errorFrom = ""; setup.been = false; setup.checked = null; setup.checking = false; setup.hold = ""
    setup.binding = false; setup.ocModels = null
  }
  function focusKeys() { (setup.step === "path" ? pathField : setup.step === "models" && filterField.visible ? filterField : keys).forceActiveFocus() }

  // The model in the config now, and its route: what Settings shows as
  // chosen. "" is opencode on its agent definition's own model.
  readonly property string current: setup.fallbackOnly ? String((svc.config && svc.config.fallbackModel) || "none")
    : svc.config && svc.config.model !== undefined ? String(svc.config.model) : ""
  function routeOf(model) {
    return model === "none" ? "none" : model.indexOf("claude-code/") === 0 ? "claude"
      : model.indexOf("codex/") === 0 ? "codex" : model.indexOf("antigravity/") === 0 ? "antigravity" : "opencode"
  }
  // The home said as ~ in what the sheet shows (2026-11-29, the sheet
  // looked at): /home/<you>/Longhand read as a stranger's path. Windows'
  // %USERPROFILE% too, whichever way its slashes lean.
  // Both of Windows' names for the home are tried (firstrun reads HOME
  // first, Obsidian's vaults are under %USERPROFILE%).
  readonly property var homes: [Quickshell.env("HOME") || "", page.onWindows ? Quickshell.env("USERPROFILE") || "" : ""]
    .filter(function (h) { return h !== "" })
  function tilde(p) {
    p = String(p || "")
    var same = page.onWindows ? function (s) { return s.replace(/\\/g, "/").toLowerCase() } : function (s) { return s }
    for (var i = 0; i < setup.homes.length; i++) {
      var h = setup.homes[i].replace(/[\\/]+$/, "")
      if (h === "" || p === "") continue
      var hp = same(h), pp = same(p)
      if (pp === hp) return "~"
      if (pp.indexOf(hp + "/") === 0) return "~" + (page.onWindows ? p.replace(/\\/g, "/") : p).slice(h.length)
    }
    return p
  }

  // The model question starts on the first program ready to answer (signed
  // in), never on one whose Enter opens a sign-in; with none, on no row
  // (-1: Enter does nothing, ↓ the first), "Not now" being a button now.
  function readyPick() {
    var o = setup.options
    for (var i = 0; i < o.length; i++) if (o[i].key === "model" && o[i].m.signedIn !== false) return i
    return -1
  }
  // The row a step starts on: the first, but on a first run's model
  // question the first ready one.
  function firstPick() { return setup.step === "agent" && !setup.modelOnly ? setup.readyPick() : 0 }

  // An install line copied (Enter or C on it), through the note's own
  // clipboard path (Page.qml, copyPath): pasted into a terminal, then R.
  property string copied: ""
  function copyLine(o) {
    page.editorItem.copyText(o.detail)
    setup.copied = o.detail
    setup.hold = ""
  }
  // The sign-in's address, when no browser opened (2026-12-09: it was
  // words in the explanation, to be typed out by hand): a click opens it,
  // C copies it.
  readonly property string signUrl: setup.signing !== "" && setup.signing !== "opencode" ? loginProc.url : ""
  function copyUrl() {
    if (setup.signUrl === "") return
    page.editorItem.copyText(setup.signUrl)
    setup.copied = setup.signUrl
  }

  // "1 of 3" beside the question: only the steps this run shows. Obsidian's
  // daily notes count while a vault that asks about them is picked (or
  // chosen); the keys while nothing opens the page from anywhere yet.
  readonly property string stepMark: {
    if (setup.later) return ""
    var at = setup.step === "notes" || setup.step === "path" || setup.step === "missing" ? "notes"
      : setup.step === "models" ? "agent" : setup.step
    var picked = setup.step === "notes" ? setup.options[setup.pick] : null
    var daily = setup.vault ? setup.vault.daily.changed.length > 0
      : picked && picked.key === "vault" ? picked.vault.daily.changed.length > 0 : false
    var steps = ["notes"].concat(daily ? ["daily"] : [], ["agent"], setup.keysAsked || setup.asksKeys() ? ["keys"] : [])
    var n = steps.indexOf(at)
    return n < 0 ? "" : (n + 1) + " of " + steps.length
  }

  function labelOf(route) { return route === "claude" ? "Claude Code" : route === "codex" ? "Codex" : route === "opencode" ? "opencode" : route }

  function detect() {
    if (detectProc.running) return
    setup.detecting = true
    detectProc.command = [svc.runner, "setup", "detect"]
    detectProc.running = true
    // Whether anything opens the page from anywhere yet, for the keys'
    // question after the config (hyprkeys.py state, read as the keys sheet
    // reads it).
    if (!setup.later && setup.hyprHere) page.hypr(["state"])
  }

  // Hyprland's keys for the page, as hyprkeys.py says them: one of the six
  // by its id, and whether the keys' question is worth asking. Not when
  // the page has a key already (the person's own line, or the keys sheet
  // keeps them), nor with no bindings.lua to load them from.
  function hyprAction(id) {
    var st = page.hyprKeys
    var a = st && st.actions ? st.actions.filter(function (x) { return x.id === id })[0] : null
    return a || null
  }
  function ownKey(id) {
    var a = setup.hyprAction(id)
    return a && a.own && a.own[0] ? Sc.show(a.own[0]) : ""
  }
  function asksKeys() {
    var st = page.hyprKeys, a = setup.hyprAction("page")
    return setup.hyprHere && !setup.later && !!st && !st.owned && st.bindings !== "" && !!a && (a.keys || []).length === 0
  }

  // What is missing of the three model programs, and the one line that
  // installs each on this system, run in a terminal (2026-11-29: "install
  // one" said no how). The native installers where they have one, npm's
  // where not; Codex's is npm's everywhere.
  readonly property var missing: {
    var f = setup.found
    if (!f || setup.step !== "agent") return []
    var have = f.models.map(function (m) { return m.route })
    var all = [
      { route: "claude", label: "Claude Code", line: page.onWindows ? "irm https://claude.ai/install.ps1 | iex" : "curl -fsSL https://claude.ai/install.sh | bash" },
      { route: "codex", label: "Codex", line: "npm install -g @openai/codex" },
      { route: "opencode", label: "opencode", line: page.onWindows ? "npm install -g opencode-ai" : "curl -fsSL https://opencode.ai/install | bash" }
    ]
    return all.filter(function (p) { return have.indexOf(p.route) < 0 })
  }

  // What each step offers: {key, title, detail}.
  readonly property var options: {
    var f = setup.found, out = []
    if (setup.step === "notes") {
      var vaults = f ? f.vaults : []
      for (var i = 0; i < vaults.length; i++) {
        var now = setup.notesOnly && setup.sameFolder(vaults[i].path, setup.currentVault)
        out.push({ key: "vault", vault: vaults[i], current: now, title: "Your Obsidian vault “" + vaults[i].name + "”",
                   detail: setup.tilde(vaults[i].path) + (now ? " · your notes now" : " · daily notes in " + vaults[i].daily.dir + "/"
                     + (vaults[i].longhand ? " · Longhand's notes already there, kept" : "")) })
      }
      out.push({ key: "new", title: "A new notes folder", detail: f ? setup.tilde(f.newFolder) : "~/Longhand" })
      out.push({ key: "path", title: "Another folder", detail: "type its path" })
    } else if (setup.step === "missing") {
      // "Another folder" (type its path again) was Back by another name:
      // the button says it now.
      out.push({ key: "make", title: "Make the folder", detail: "" })
    } else if (setup.step === "daily") {
      // Obsidian left as it is comes first: another program's settings
      // change only when asked (2026-11-29, the sheet looked at).
      var dd = setup.vault ? setup.vault.daily : null
      out.push({ key: "leave", title: "Leave Obsidian as it is",
                 detail: "Obsidian's daily-note button goes on making its own notes" })
      out.push({ key: "point", title: "Change Obsidian's setting to match",
                 detail: "its daily-note button opens the same note" + (dd && dd.changed.indexOf("folder") >= 0 ? ", in " + dd.dir + "/" : "")
                   + "; the old setting is kept, as daily-notes.json.bak" })
    } else if (setup.step === "path" && setup.canPick) {
      out.push({ key: "pick", title: "Choose it in " + setup.pickerName + "…", detail: Sc.label("setupPick") })
    } else if (setup.step === "agent") {
      var models = f ? f.models : []
      var now = setup.modelOnly ? setup.routeOf(setup.current) : ""
      for (var j = 0; j < models.length; j++) {
        var m = models[j]
        out.push({ key: "model", m: m, current: m.route === now, title: m.label + ", on " + m.plan,
                   detail: m.route === now ? "answering now" + (setup.current !== "" ? " (" + setup.current + ")" : "")
                       + (m.needsModel ? "; Enter picks another of its models" : "")
                     : m.needsModel ? "signed in; Enter picks which model"
                     : m.signedIn === false
                     ? (m.signIn === "terminal" ? "not signed in yet: Enter opens a terminal for `" + m.signInCommand + "`, where you pick your provider"
                        : m.route === "codex" ? "not signed in yet: Enter signs in (Longhand keeps its own Codex sign-in)"
                        : "not signed in yet: Enter signs in, in your browser")
                     : "ready" })
      }
      // From Settings "No model" (or "No fallback") is an answer, kept as a
      // row; on a first run it is the Not now button (`skip`), not the
      // list's last row.
      if (setup.fallbackOnly)
        out.push({ key: "none", current: now === "none", title: "No fallback",
                   detail: now === "none" ? "none now: a pass the model cannot answer waits for it" : "a pass the model cannot answer waits for it" })
      else if (setup.modelOnly)
        out.push({ key: "none", current: now === "none", title: "No model",
                   detail: now === "none" ? "the agent is off now; the page works without it" : "the page works without it; the agent is off until you choose one again" })
      // The programs not installed, each with the line that installs it
      // here: picked as the rows are, Enter or C copies the line.
      var miss = setup.missing
      for (var x = 0; x < miss.length; x++)
        out.push({ key: "install", first: x === 0, route: miss[x].route, title: miss[x].label, detail: miss[x].line })
    } else if (setup.step === "models" && setup.ocModels) {
      // Every word typed is in the id, in any order.
      var ids = setup.ocModels.models
      var words = setup.filterText.toLowerCase().split(/\s+/).filter(function (w) { return w !== "" })
      if (ids.length === 0)
        out.push({ key: "default", id: "", current: setup.modelOnly && setup.current === "", title: "Use opencode's own default",
                   detail: "the model Longhand's agent names for opencode, whichever provider that is" })
      for (var q = 0; q < ids.length; q++) {
        var low = ids[q].toLowerCase()
        if (words.every(function (w) { return low.indexOf(w) >= 0 })) {
          var cur = setup.modelOnly && ids[q] === setup.current
          out.push({ key: "ocmodel", id: ids[q], current: cur, title: ids[q], detail: cur ? "answering now" : "" })
        }
      }
    } else if (setup.step === "keys") {
      var alongside = setup.ownKey("alongside")
      var hk = page.hyprKeys
      out.push({ key: "keep", title: "Use these keys",
                 detail: setup.ownKey("page") + " today's note" + (alongside !== "" ? ", " + alongside + " as a window" : "")
                   + ", and the timer's and the deadlines' keys. Written to ~/.config/hypr/longhand.lua, loaded by one line"
                   + " added to bindings.lua (backed up first)"
                   + (hk && hk.lines > 0 ? "; your own lines for them are commented out, not deleted" : "") })
    }
    return out
  }

  readonly property string question: setup.step === "notes" ? "Where are your notes?"
    : setup.step === "path" ? "Which folder?"
    : setup.step === "missing" ? "No folder there yet"
    : setup.step === "daily" ? "Where should the daily notes go?"
    : setup.step === "agent" ? (setup.fallbackOnly ? "Who answers when the model cannot?" : "Who answers when you ask?")
    : setup.step === "models" ? "Which of opencode's models?"
    : setup.step === "keys" ? "Open Longhand from anywhere with " + setup.ownKey("page") + "?"
    : setup.step === "writing" ? (setup.fallbackOnly ? "Changing the fallback…" : setup.modelOnly ? "Changing the model…" : setup.notesOnly ? "Changing the folder…" : "Setting up…")
    : setup.step === "error" ? "That did not work" : ""

  readonly property string explain: {
    if (setup.step === "notes")
      return setup.detecting && !setup.found ? "Looking for your Obsidian vaults…"
        : setup.notesOnly && svc.vaultMissing !== "" ? "Your notes were in " + setup.tilde(setup.currentVault)
          + ", which is not there now. Choose where they are; Obsidian is left as it is unless you ask."
        : setup.notesOnly ? "Your notes are in " + setup.tilde(setup.currentVault) + ". From another folder on, Longhand writes each day's note there; "
          + "nothing in this one is moved or removed, and Obsidian is left as it is unless you ask."
        : "Longhand writes a note for each day, as Markdown files in a folder of yours. An Obsidian vault works as it is."
    if (setup.step === "path" && setup.checking) return "Looking at it…"
    if (setup.step === "missing")
      return "Nothing is at " + (setup.checked ? setup.tilde(setup.checked.path) : "that path") + " yet. Longhand can make the folder and keep each day's note in it."
    if (setup.step === "path")
      return "Type the folder's whole path" + (setup.canPick ? ", or choose it in " + setup.pickerName : "") + "."
    if (setup.step === "daily") {
      var d = setup.vault ? setup.vault.daily : null, o = setup.vault ? setup.vault.obsidian : null, said = []
      if (d && d.changed.indexOf("folder") >= 0)
        said.push("Obsidian puts them loose in the vault; Longhand keeps them in " + d.dir + "/.")
      if (d && d.changed.indexOf("format") >= 0 && o)
        said.push("Obsidian names each one " + o.format + "; Longhand names it by its date, as "
          + (d.format === "YYYY-MM-DD" ? Qt.formatDate(new Date(), "yyyy-MM-dd") : d.format) + ".")
      return said.join(" ")
    }
    if (setup.step === "agent") {
      if (setup.signing === "opencode")
        return "Signing in to opencode in the terminal that opened: pick your provider there. This page checks again when it is done."
      if (setup.signing !== "")
        return "Signing in to " + setup.labelOf(setup.signing) + " in your browser. Come back here when it says you are signed in."
          + (loginProc.url !== "" ? " No browser opened? Click the address below, or C copies it." : "")
      if (setup.fallbackOnly)
        return "When the model cannot answer (a usage limit, a sign-in gone, a run dropped for breaking the agent's rule), "
          + "this one answers in its place, and the first is passed over for half an hour. It is sent what the first would be."
      var before = !setup.modelOnly && setup.been
        ? "Longhand has written in this folder before (on another computer, perhaps): its notes and the agent's are kept as they are. " : ""
      // What goes to the program, said plainly (agent/longhand-agent: the
      // margin's payload and the open pass): today's note without its
      // private parts, open to-dos, calendars, the agent's own notes.
      return before + (setup.found && setup.found.models.length === 0
        ? "Longhand's agent answers beside your note through Claude Code, Codex or opencode, on your own plan; none of them is here yet. "
          + "The page works without one."
        : "The agent answers beside your note through a program you already use, on your own plan. When you ask, and when the page opens, "
          + "that program is sent today's note (not its private parts), your open to-dos, your calendars and what the agent has noted about you. "
          + "Nothing goes anywhere else.")
    }
    if (setup.step === "models") {
      var r = setup.ocModels
      if (!r) return "Looking for the models opencode can run…"
      if (r.models.length === 0) return "opencode lists no models for the providers you are signed in to."
      if (setup.options.length === 0) return "No model's name has “" + setup.filterText.trim() + "” in it."
      var n = r.models.length + (r.models.length === 1 ? " model" : " models")
      var matched = r.models.some(function (id) { return r.providers.indexOf(id.split("/")[0]) >= 0 })
      return matched ? "Signed in to " + r.providers.join(", ") + " · " + n
        : "All of opencode's models (none matched your sign-in) · " + n
    }
    if (setup.step === "keys") {
      if (setup.binding) return "Writing the keys, and reloading Hyprland…"
      // What the list's "Later" row said, now that Not now is a button.
      return "Not now: the keys sheet's last row (" + Sc.label("keys") + ") adds them any time."
    }
    if (setup.step === "error") return setup.error
    return ""
  }

  function back() {
    if (setup.signing !== "") { setup.stopSignIn(); return }
    if (setup.step === "models") { setup.backToAgent(); return }
    if (setup.modelOnly) {
      if (setup.step === "error") { setup.step = "agent"; setup.pick = 0 }
      else if (setup.step === "agent") page.closeModel()
      return
    }
    if (setup.notesOnly && setup.step === "notes") { page.closeNotes(); return }
    if (setup.checking || setup.binding) return
    // The config is written by now: Esc on the keys' question is "not now".
    if (setup.step === "keys") { setup.keysLater(); return }
    // One step back each time, the typed path kept: an error and the daily
    // question went back to the start (2026-11-29).
    var to = ""
    if (setup.step === "agent") to = setup.vault && setup.vault.daily.changed.length ? "daily" : setup.notes && setup.notes.typed ? "path" : "notes"
    else if (setup.step === "daily") to = setup.notes && setup.notes.typed ? "path" : "notes"
    else if (setup.step === "missing") to = "path"
    else if (setup.step === "path") to = "notes"
    else if (setup.step === "error") to = setup.errorFrom === "" || setup.errorFrom === "detect" ? "notes" : setup.errorFrom
    else if (page.overlayOpen) { page.dismiss(); return }
    if (to === "") return
    setup.step = to
    setup.pick = setup.firstPick()
    if (to === "path") soon.call(pathField.forceActiveFocus)
    else keys.forceActiveFocus()
  }

  function take(i) {
    var o = setup.options[i]
    if (!o) return
    if (setup.step === "notes") {
      // Another folder: Obsidian's daily notes are asked about again, for
      // that one. "Change Obsidian's setting" answered for a vault, then
      // Back and "A new notes folder", wrote .obsidian/ there (2026-12-09).
      setup.vault = null
      setup.obsidianToo = false
      setup.been = o.key === "vault" && !!o.vault.longhand
      if (o.key === "vault") {
        setup.vault = o.vault
        if (setup.notesOnly && o.current) { setup.done(); return }      // as it is: nothing to change
        setup.notes = { path: o.vault.path, create: false, daily: o.vault.daily }
        if (o.vault.daily.changed.length) setup.step = "daily"
        else { setup.notesTaken(); return }
      } else if (o.key === "new") {
        setup.notes = { path: setup.found ? setup.found.newFolder : "", create: true, daily: null }
        setup.notesTaken()
        return
      } else {
        setup.step = "path"
        soon.call(pathField.forceActiveFocus)
        return
      }
    } else if (setup.step === "missing") {
      if (o.key === "other") { setup.step = "path"; soon.call(pathField.forceActiveFocus); return }
      setup.obsidianToo = false
      setup.notes ={ path: setup.checked.path, create: true, daily: null, typed: true }
      setup.notesTaken()
      return
    } else if (setup.step === "daily") {
      setup.obsidianToo = o.key === "point"
      setup.notesTaken()
      return
    } else if (setup.step === "agent") {
      if (o.key === "install") { setup.copyLine(o); return }
      // opencode with no model of its own: which of its models, first.
      if (o.key === "model" && o.m.needsModel) { setup.askModels([]); return }
      if (setup.modelOnly && o.current) { setup.done(); return }      // as it is: nothing to change
      if (o.key === "model" && o.m.signedIn === false && (o.m.signIn === "login" || o.m.signIn === "terminal")) {
        setup.signIn(o.m.route)
        return
      }
      setup.choose(o.key === "model" ? o.m.model : "none")
      return
    } else if (setup.step === "models") {
      if (setup.modelOnly && o.current) { setup.done(); return }
      setup.choose(o.id)                    // "": opencode's own default, the agent definition's model
      return
    } else if (setup.step === "path" && o.key === "pick") {
      setup.pickFolder()
      return
    } else if (setup.step === "keys") {
      if (o.key === "keep") setup.keepKeys()
      else setup.keysLater()
      return
    }
    setup.pick = setup.firstPick()
  }

  // The config written: the page opens on today's note (Page.qml,
  // afterSetup). The config is read again by hand, as a file that was not
  // there is not watched.
  function finish() {
    setup.step = "writing"
    setup.keysAsked = false
    setup.writingConfig = false
    setup.done()
    svc.reloadConfig()
  }

  // The keys' question: kept, through the page's own call (Page.qml, hypr),
  // which answers in keysAdopted; or left for the keys sheet's last row.
  function keepKeys() {
    setup.hold = ""
    setup.binding = true
    page.hypr(["adopt"])
    page.used("setup-keys", "kept")
  }
  function keysLater() {
    page.used("setup-keys", "later")
    setup.finish()
  }
  function keysAdopted(st) {
    setup.binding = false
    if (st && !st.error && st.owned) { setup.finish(); return }
    setup.hold = (st && st.error ? st.error : "Hyprland's keys could not be reached") + ". Enter tries again; Not now leaves them."
  }

  // The model taken: the whole config written on a first run, the model
  // alone in it from Settings.
  function choose(model) {
    setup.model = model
    if (setup.modelOnly) setup.setModel()
    else setup.write()
  }

  // Which of opencode's models (`setup models`): the providers in `first`
  // (just signed in) listed first. The filter starts empty, and has the
  // keys once the list is there.
  function askModels(first) {
    setup.step = "models"
    setup.pick = 0
    setup.ocModels = null
    filterField.text = ""
    keys.forceActiveFocus()
    if (modelsProc.running) return
    modelsProc.command = [svc.runner, "setup", "models", "--route", "opencode"].concat(first.length ? ["--first", first.join(",")] : [])
    modelsProc.running = true
  }
  function modelsFound(r) {
    setup.ocModels = r && r.models ? r : { models: [], providers: [] }
    if (setup.step !== "models") return
    setup.pick = 0
    // From Settings: the model answering now picked, when it is listed.
    for (var i = 0; i < setup.options.length; i++) if (setup.options[i].current) { setup.pick = i; break }
    soon.call(setup.focusKeys)
  }
  // Esc from opencode's models: the model question, opencode's row picked.
  function backToAgent() {
    setup.step = "agent"
    setup.pick = 0
    for (var i = 0; i < setup.options.length; i++)
      if (setup.options[i].key === "model" && setup.options[i].m.route === "opencode") { setup.pick = i; break }
    keys.forceActiveFocus()
  }

  // A model program's sign-in (`setup login`): Codex and Claude Code in the
  // browser, opencode in a terminal; then what is there is found again, and
  // the model taken if it is now signed in (opencode's: which of its
  // models, the provider just signed in first).
  function signIn(route) {
    setup.hold = ""
    var was = setup.found ? setup.found.models.filter(function (m) { return m.route === route })[0] : null
    setup.ocBefore = was && was.providers ? was.providers : []
    loginProc.stopped = false
    loginProc.lastLine = ""
    loginProc.url = ""
    setup.signing = route
    loginProc.command = [svc.runner, "setup", "login", "--route", route]
    loginProc.running = true
  }
  readonly property bool loginRunning: loginProc.running
  function stopSignIn() {
    loginProc.route = ""                  // not taken when it comes back
    loginProc.stopped = true
    loginProc.running = false             // the runner stops the program with it (firstrun._stoppable)
    setup.signing = ""
    setup.hold = "Sign-in stopped. Enter starts it again."
    setup.detect()
  }

  function setModel() {
    setup.step = "writing"
    modelProc.command = setup.fallbackOnly ? [svc.runner, "setup", "set", "--key", "fallbackModel", "--value", setup.model]
      : [svc.runner, "setup", "model", "--model", setup.model]
    modelProc.running = true
  }

  // Tab in the path: the folders it could go on to (`setup complete`).
  function completePath() {
    if (completeProc.running) return
    completeProc.asked = pathField.text
    completeProc.command = [svc.runner, "setup", "complete", "--path", pathField.text]
    completeProc.running = true
  }
  // Finder's or Explorer's own picker, as a program of the runner's (Qt
  // Quick's FolderDialog stopped the page on both hosts).
  function pickFolder() {
    if (!setup.canPick || pickProc.running) return
    pickProc.command = [svc.runner, "setup", "pick"]
    pickProc.running = true
  }

  // Enter in the path: looked at first (`setup check`). A typo was found
  // only after the model's question, as an error (2026-11-29).
  function takePath() {
    var p = pathField.text.trim()
    if (p === "" || setup.checking) return
    setup.matches = []
    setup.hold = ""
    setup.checking = true
    checkProc.command = [svc.runner, "setup", "check", "--vault", p]
    checkProc.running = true
  }
  function typePath(t) { pathField.text = t; setup.takePath() }   // tests/page

  // What `setup check` said: not there, offered to be made; a file or a
  // relative path, said at once; an Obsidian vault, asked about as a
  // listed one is.
  function pathChecked(c) {
    setup.checking = false
    if (!c) { setup.hold = "Longhand could not look at that folder. Try again, or another one."; return }
    if (!c.exists && c.canMake) {
      setup.checked = c
      setup.step = "missing"
      setup.pick = 0
      keys.forceActiveFocus()
      return
    }
    if (c.problem || !c.isDir) {
      setup.hold = "That will not do: " + (c.problem || "no folder there") + "."
      soon.call(pathField.forceActiveFocus)
      return
    }
    setup.vault = c.obsidian ? { daily: c.daily, obsidian: c.obsidianDaily, longhand: c.longhand } : null
    setup.obsidianToo = false
    setup.been = !!c.longhand
    setup.notes = { path: c.path, create: false, daily: c.obsidian ? c.daily : null, typed: true }
    keys.forceActiveFocus()
    if (setup.vault && setup.vault.daily.changed.length) { setup.step = "daily"; setup.pick = setup.firstPick() }
    else setup.notesTaken()
  }

  // The folder answered: on a first run the model's question comes next;
  // from Settings, the folder alone is written (`setup vault`).
  function notesTaken() {
    if (setup.notesOnly) { setup.setVault(); return }
    setup.step = "agent"
    setup.pick = setup.firstPick()
  }
  function setVault() {
    var n = setup.notes
    var cmd = [svc.runner, "setup", "vault", "--vault", n.path]
    if (n.create) cmd.push("--create")
    if (n.daily) cmd.push("--daily-dir", n.daily.dir, "--format", n.daily.format, "--template", n.daily.template)
    if (setup.obsidianToo) cmd.push("--obsidian")
    setup.step = "writing"
    vaultProc.command = cmd
    vaultProc.running = true
  }
  // The vault the config names now: marked in the list from Settings.
  readonly property string currentVault: svc.config && svc.config.vault ? String(svc.config.vault) : ""
  function sameFolder(a, b) {
    var f = function (x) { x = String(x || "").replace(/\\/g, "/").replace(/\/+$/, ""); return page.onWindows || page.onMac ? x.toLowerCase() : x }
    return a !== "" && f(a) === f(b)
  }

  function fail(text, from) {
    setup.error = text
    setup.errorFrom = from
    setup.step = "error"
  }

  function write() {
    var n = setup.notes
    var cmd = [svc.runner, "setup", "write", "--vault", n.path, "--model", setup.model]
    if (n.create) cmd.push("--create")
    if (n.daily) cmd.push("--daily-dir", n.daily.dir, "--format", n.daily.format, "--template", n.daily.template)
    if (setup.obsidianToo) cmd.push("--obsidian")
    setup.step = "writing"
    setup.writingConfig = true
    writeProc.command = cmd
    writeProc.running = true
  }

  // An error's Enter, and its Try again: what failed, once more.
  function retry() {
    if (setup.step !== "error") return
    if (setup.errorFrom === "detect") { setup.step = setup.modelOnly ? "agent" : "notes"; setup.pick = 0; setup.detect() }
    else if (setup.modelOnly) setup.setModel()
    else if (setup.notesOnly && setup.notes) setup.setVault()
    else if (setup.notes) setup.write()
    else { setup.step = "notes"; setup.pick = 0; setup.detect() }
  }

  // The buttons (the buttons pass, 2026-11-29): which this step shows.
  // Back on every step but a first run's first (where Esc closes only the
  // overlay); never once the config is written (the keys' question), nor
  // while a sign-in runs (Stop waiting is its Esc).
  readonly property bool canBack: setup.signing === "" && setup.step !== "writing" && setup.step !== "keys"
    && !(setup.step === "notes" && !setup.later)
  // Not now: the model on a first run, and Hyprland's keys (Esc there,
  // the config being written already: nothing to go back to).
  readonly property bool canSkip: !setup.later && setup.signing === "" && (setup.step === "agent" || setup.step === "keys")
  function skip() {
    if (setup.step === "agent") setup.choose("none")
    else if (setup.step === "keys" && !setup.binding) setup.keysLater()
  }
  // Each button's action, by its name: a click, and tests/page.
  function press(name) {
    if (name === "back") setup.back()
    else if (name === "skip") setup.skip()
    else if (name === "continue") setup.takePath()
    else if (name === "retry") setup.retry()
    else if (name === "stop") setup.stopSignIn()
  }

  // The path's own keys; the rest are the field's.
  function pathKey(event) {
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { setup.takePath(); return true }
    if (event.key === Qt.Key_Escape) { setup.back(); return true }
    if (setup.later ? page.anywhereKey(event) : page.setupKey(event)) return true
    if (Sc.hit(event, "setupComplete")) { setup.completePath(); return true }
    if (setup.canPick && Sc.hit(event, "setupPick")) { setup.pickFolder(); return true }
    return false
  }

  // The models' filter: the list's keys are the sheet's, the rest type.
  function filterKey(event) {
    if (setup.later ? page.anywhereKey(event) : page.setupKey(event)) return true
    var k = event.key
    if (k === Qt.Key_Up || k === Qt.Key_Down || k === Qt.Key_PageUp || k === Qt.Key_PageDown || k === Qt.Key_Home
        || k === Qt.Key_End || k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Escape || k === Qt.Key_Tab
        || k === Qt.Key_Backtab)
      return setup.key(event)
    return false
  }

  function key(event) {
    if (setup.signing !== "" && event.key === Qt.Key_Escape) { setup.stopSignIn(); return true }
    if (setup.signUrl !== "" && event.key === Qt.Key_C && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
      setup.copyUrl()
      return true
    }
    if (setup.step === "writing" || setup.signing !== "" || setup.checking || setup.binding) return event.key === Qt.Key_Escape
    var n = setup.options.length
    if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) { if (n) setup.pick = (setup.pick + 1) % n; return true }
    if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) { if (n) setup.pick = setup.pick < 0 ? n - 1 : (setup.pick + n - 1) % n; return true }
    // opencode's models can be a hundred: a page of them at a time, or the ends.
    if (setup.step === "models" && n) {
      var pageRows = Math.max(1, Math.floor(flick.height / Math.max(1, page.sp(36))))
      if (event.key === Qt.Key_PageDown) { setup.pick = Math.min(n - 1, setup.pick + pageRows); return true }
      if (event.key === Qt.Key_PageUp) { setup.pick = Math.max(0, setup.pick - pageRows); return true }
      if (event.key === Qt.Key_Home) { setup.pick = 0; return true }
      if (event.key === Qt.Key_End) { setup.pick = n - 1; return true }
    }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (setup.step === "error") { setup.retry(); return true }
      setup.take(setup.pick); return true
    }
    if (event.key === Qt.Key_Escape) { setup.back(); return true }
    // S: Not now, as its button says.
    if (event.key === Qt.Key_S && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
        && setup.canSkip && setup.step === "agent") {
      setup.skip()
      return true
    }
    // R: look again, for a program installed or signed in meanwhile.
    if (event.key === Qt.Key_R && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
        && (setup.step === "notes" || setup.step === "agent")) {
      setup.hold = ""
      setup.detect()
      return true
    }
    // C: the picked install line copied, as Enter does.
    var o = setup.options[setup.pick]
    if (event.key === Qt.Key_C && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) && o && o.key === "install") {
      setup.copyLine(o)
      return true
    }
    return false
  }

  Process {
    id: detectProc
    stdout: StdioCollector {
      onStreamFinished: {
        setup.detecting = false
        var had = setup.found ? setup.found.models.map(function (m) { return m.route }) : null
        try { setup.found = JSON.parse(text) } catch (e) { setup.found = { vaults: [], models: [], newFolder: "" } }
        // Back from installing one (its line copied, run in a terminal):
        // the program just found is the row picked, its Enter the next
        // step (2026-12-09: the pick stayed where it was, on a row the new
        // one had moved).
        if (setup.step === "agent" && had !== null && setup.signing === "" && loginProc.route === "")
          for (var n = 0; n < setup.options.length; n++) {
            var o = setup.options[n]
            if (o.key === "model" && had.indexOf(o.m.route) < 0) { setup.pick = n; setup.copied = ""; break }
          }
        // After a sign-in: the model just signed in, if it now is.
        if (setup.step === "agent" && setup.signing === "" && loginProc.route !== "") {
          var ms = setup.found.models
          for (var i = 0; i < ms.length; i++)
            if (ms[i].route === loginProc.route && ms[i].signedIn) {
              loginProc.route = ""
              if (ms[i].needsModel)
                setup.askModels((ms[i].providers || []).filter(function (p) { return setup.ocBefore.indexOf(p) < 0 }))
              else setup.choose(ms[i].model)
              return
            }
          loginProc.route = ""
        }
        // From Settings: the row of the model answering now picked, or
        // of the folder the notes are in.
        if ((setup.modelOnly && setup.step === "agent") || (setup.notesOnly && setup.step === "notes"))
          for (var k = 0; k < setup.options.length; k++) if (setup.options[k].current) { setup.pick = k; break }
      }
    }
    onExited: function (code) {
      if (code !== 0) {
        setup.detecting = false
        setup.found = { vaults: [], models: [], newFolder: "" }
        setup.fail("Longhand's commands were not found (" + svc.runner + "). Run tools/install from Longhand's folder, "
          + "then try again.", "detect")
      }
    }
  }

  Process {
    id: loginProc
    property string route: ""
    property bool stopped: false
    property string lastLine: ""
    property string url: ""               // the sign-in's address, for when no browser opened
    function heard(line) {
      var l = String(line).trim()
      if (l === "") return
      loginProc.lastLine = l
      var u = l.match(/https:\/\/\S+/)
      if (u && loginProc.url === "") loginProc.url = u[0]
    }
    stdout: SplitParser { onRead: function (data) { loginProc.heard(data) } }
    stderr: SplitParser { onRead: function (data) { loginProc.heard(data) } }
    onRunningChanged: if (running) route = setup.signing
    onExited: function (code) {
      var was = setup.signing
      setup.signing = ""
      // A sign-in that did not finish says so, and why when it said why;
      // it used to look again and say nothing.
      if (!loginProc.stopped && code !== 0 && was !== "") {
        loginProc.route = ""
        var said = loginProc.lastLine.replace(/^longhand-agent:\s*/, "")
        setup.hold = setup.labelOf(was) + "'s sign-in did not finish" + (said !== "" ? " (" + said + ")" : "") + ". Enter tries again."
      }
      setup.detect()
    }
  }

  Process {
    id: modelsProc
    stdout: StdioCollector {
      onStreamFinished: {
        var r = null
        try { r = JSON.parse(text) } catch (e) { r = null }
        setup.modelsFound(r)
      }
    }
    onExited: function (code) { if (code !== 0) setup.modelsFound(null) }
  }

  Process {
    id: checkProc
    stdout: StdioCollector {
      onStreamFinished: {
        var c = null
        try { c = JSON.parse(text) } catch (e) { c = null }
        setup.pathChecked(c)
      }
    }
    onExited: function (code) { if (code !== 0) setup.pathChecked(null) }
  }

  Process {
    id: modelProc
    stderr: StdioCollector { id: modelErr }
    onExited: function (code) {
      if (code === 0) { svc.reloadConfig(); setup.done(); return }
      var said = modelErr.text.trim().split("\n").filter(function (l) { return l.indexOf("longhand-agent:") === 0 })
      setup.fail((said.length ? said[said.length - 1].replace(/^longhand-agent:\s*/, "") : "the model could not be changed") + ".", "agent")
    }
  }

  Process {
    id: vaultProc
    stderr: StdioCollector { id: vaultErr }
    onExited: function (code) {
      if (code === 0) { svc.reloadConfig(); setup.done(); return }
      var said = vaultErr.text.trim().split("\n").filter(function (l) { return l.indexOf("longhand-agent:") === 0 })
      setup.fail((said.length ? said[said.length - 1].replace(/^longhand-agent:\s*/, "") : "the folder could not be changed") + ".", "notes")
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

  Process {
    id: pickProc
    onExited: if (setup.step === "path") soon.call(setup.focusKeys)
    stdout: StdioCollector {
      onStreamFinished: {
        var r = null
        try { r = JSON.parse(text) } catch (e) { return }
        if (!r.path || setup.step !== "path") return          // closed, or the sheet moved on
        pathField.text = r.path
        setup.takePath()
      }
    }
  }

  Process {
    id: writeProc
    stderr: StdioCollector { id: writeErr }
    onExited: function (code) {
      if (code === 0) {
        // On Omarchy with nothing yet to open the page from anywhere, one
        // more question first; the config is read once it is answered.
        if (setup.asksKeys()) { setup.keysAsked = true; setup.writingConfig = false; setup.step = "keys"; setup.pick = 0; keys.forceActiveFocus(); return }
        setup.finish()
        return
      }
      setup.writingConfig = false
      var said = writeErr.text.trim().split("\n").filter(function (l) { return l.indexOf("longhand-agent:") === 0 })
      setup.fail((said.length ? said[said.length - 1].replace(/^longhand-agent:\s*/, "") : "the config could not be written") + ".", "agent")
    }
  }

  Item {
    id: keys
    focus: true
    Keys.onPressed: function (event) {
      // From Settings the page's keys are as everywhere; on a first run,
      // only the window's.
      if (setup.later ? page.anywhereKey(event) : page.setupKey(event)) { event.accepted = true; return }
      if (setup.key(event)) event.accepted = true
    }
  }

  // A row picked below the fold is scrolled to: four vaults, a large
  // zoom or a short window put "Not now" out of reach (2026-11-29).
  function ensureVisible(item) {
    if (!item) return
    var at = item.mapToItem(col, 0, 0)
    if (at.y < flick.contentY) flick.contentY = Math.max(0, at.y)
    else if (at.y + item.height > flick.contentY + flick.height)
      flick.contentY = Math.min(Math.max(0, col.implicitHeight - flick.height), at.y + item.height - flick.height)
  }

  // The selection bar reaches `inset` past the words on each side, as
  // Settings' rows do (SettingRow.qml), so the sheet is drawn that much
  // wider than its text (Page.qml, ModelSheet.qml): clipped by the
  // Flickable, the bar sat flush against the words (2026-11-29, the sheet
  // looked at). The fields' boxes start where the bar does.
  readonly property int inset: page.sp(10)
  readonly property real colWidth: Math.max(0, Math.min(setup.width - setup.inset * 2 - flickBar.lane, setup.later ? setup.width - flickBar.lane : Math.round(page.measure * 1.2)))

  TextMetrics {
    id: labelWidth
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
    text: "Claude Code"
  }

  Flickable {
    id: flick
    acceptedButtons: Qt.NoButton
    QC.ScrollBar.vertical: ScrollMark { id: flickBar; page: setup.page }
    TouchScroll { flickable: flick }
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    // As tall as what it holds, so the buttons sit just under the list;
    // no taller than leaves them room, so they never scroll out of reach.
    height: Math.max(0, Math.min(setup.height - foot.height, contentHeight))
    clip: true
    contentWidth: width
    contentHeight: col.implicitHeight + page.sp(16)
    boundsBehavior: Flickable.StopAtBounds

    Column {
      id: col
      width: setup.colWidth
      x: Math.round((flick.width - width) / 2)
      spacing: page.sp(10)

      // The seal: Longhand's own mark, small and quiet, over its name
      // (docs/brand/README.md: it identifies Longhand itself).
      LogoMark {
        visible: !setup.later
        width: Math.round(page.fs(Style.font.title) * 1.15)
        height: width
        color: page.faint
      }
      Text {
        visible: !setup.later
        textFormat: Text.PlainText
        text: "Welcome to Longhand"
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.title)
      }
      // On the first question only; how many there are is the step mark's.
      Text {
        visible: !setup.later && setup.step === "notes"
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: "A blank page for each day, yours alone."
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }

      Item { visible: !setup.later; width: 1; height: page.sp(14) }

      Row {
        width: parent.width
        spacing: page.sp(12)
        Text {
          id: questionText
          width: Math.min(implicitWidth, col.width - markText.implicitWidth - page.sp(12))
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: setup.question
          color: setup.step === "error" ? page.urgent : page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }
        // "1 of 3": where this run is, of the steps it shows.
        Text {
          id: markText
          visible: text !== ""
          anchors.baseline: questionText.baseline
          textFormat: Text.PlainText
          text: setup.stepMark
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
      Text {
        visible: text !== ""
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: setup.hold
        color: page.urgent
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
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
      // The sign-in's address, when one was said: a click opens it in the
      // browser, C copies it ("copied" in the accent once it is).
      Row {
        visible: setup.signUrl !== ""
        width: parent.width
        spacing: page.sp(10)
        Text {
          id: urlText
          width: Math.min(implicitWidth, parent.width - (urlCopied.visible ? urlCopied.implicitWidth + parent.spacing : 0))
          textFormat: Text.PlainText
          wrapMode: Text.WrapAnywhere
          text: setup.signUrl
          color: urlArea.containsMouse && page.handOn ? page.accent : page.foreground
          font.family: page.codeFamily
          font.pixelSize: page.fs(Style.font.caption)
          font.underline: urlArea.containsMouse && page.handOn
          MouseArea {
            id: urlArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Qt.openUrlExternally(setup.signUrl)
          }
        }
        Text {
          id: urlCopied
          visible: setup.copied !== "" && setup.copied === setup.signUrl
          anchors.baseline: urlText.baseline
          textFormat: Text.PlainText
          text: "copied"
          color: page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }

      TextField {
        FieldMenu { page: setup.page; field: parent }
        id: pathField
        visible: setup.step === "path"
        x: -setup.inset
        width: parent.width + setup.inset * 2
        placeholderText: Qt.platform.os === "windows" ? "C:/Users/you/Notes" : "~/Notes"
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.body)
        foreground: page.foreground
        onTextEdited: { setup.matches = []; setup.hold = "" }
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function (event) { if (setup.pathKey(event)) event.accepted = true }
      }
      // Tab with more than one folder to go on to: their names, said as such.
      Text {
        visible: setup.step === "path" && setup.matches.length > 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: "Folders there: " + setup.matches.join(" · ")
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }

      // opencode's models, narrowed by what is typed; ↑↓ Enter are the list's.
      TextField {
        FieldMenu { page: setup.page; field: parent }
        id: filterField
        visible: setup.step === "models" && !!setup.ocModels && setup.ocModels.models.length > 0
        x: -setup.inset
        width: parent.width + setup.inset * 2
        placeholderText: "part of a model's name"
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.body)
        foreground: page.foreground
        onTextChanged: if (setup.step === "models") { setup.pick = 0; flick.contentY = 0 }
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function (event) { if (setup.filterKey(event)) event.accepted = true }
      }

      Item { width: 1; height: page.sp(4) }

      Repeater {
        model: setup.options
        Column {
          id: entry
          required property var modelData
          required property int index
          readonly property bool install: modelData.key === "install"
          width: col.width
          // The model programs not installed come after the rows, under
          // one line that says what they are; each is the line that
          // installs it here, in the code face, so it reads as what to type.
          Text {
            visible: entry.install && entry.modelData.first
            width: parent.width
            topPadding: page.sp(6)
            bottomPadding: page.sp(6)
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: (setup.found && setup.found.models.length === 0 ? "Each installs" : "The others install")
              + " with one line in a terminal; R looks again after:"
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Item {
            id: row
            // In the path the keys are the field's: no row is theirs.
            readonly property bool picked: setup.pick === entry.index && setup.step !== "path"
            onPickedChanged: if (picked) soon.call(setup.ensureVisible, row)
            width: col.width
            height: (entry.install ? installLine.implicitHeight + page.sp(8) : rowCol.implicitHeight + page.sp(12))
            Rectangle {
              anchors.fill: parent
              anchors.leftMargin: -setup.inset
              anchors.rightMargin: -setup.inset
              radius: Style.cornerRadius
              color: row.picked ? page.selectedFill : rowArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
            }
            MouseArea {
              id: rowArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              enabled: setup.signing === "" && setup.step !== "writing" && !setup.checking && !setup.binding
              onClicked: { setup.pick = entry.index; keys.forceActiveFocus(); setup.take(entry.index) }
            }
            Column {
              id: rowCol
              visible: !entry.install
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: page.sp(2)
              Text {
                width: parent.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: entry.modelData.title
                color: page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.body)
              }
              Text {
                visible: text !== ""             // opencode's models: a line each
                width: parent.width
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: entry.modelData.detail
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
            }
            // An install line: the program's name in a column of its own
            // width, then the line, then "copied" once it is.
            Row {
              id: installLine
              visible: entry.install
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              Text {
                id: installLabel
                width: Math.round(labelWidth.advanceWidth) + page.sp(18)
                textFormat: Text.PlainText
                text: entry.modelData.title
                color: page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
              Text {
                width: parent.width - installLabel.width - (lineCopied.visible ? lineCopied.width : 0)
                anchors.baseline: installLabel.baseline
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                text: entry.modelData.detail
                color: row.picked || rowArea.containsMouse && page.handOn ? page.dim : page.faint
                font.family: page.codeFamily
                font.pixelSize: page.fs(Style.font.caption)
              }
              // Copied, said in the accent where the eye is (2026-12-09: a
              // faint "copied" at the line's end was missed).
              Text {
                id: lineCopied
                visible: setup.copied !== "" && setup.copied === entry.modelData.detail
                width: implicitWidth + page.sp(10)
                horizontalAlignment: Text.AlignRight
                anchors.baseline: installLabel.baseline
                textFormat: Text.PlainText
                text: "copied"
                color: page.accent
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
            }
          }
        }
      }

      Item { width: 1; height: page.sp(10) }

      Text {
        readonly property var picked: setup.options[setup.pick] || null
        readonly property string choose: setup.options.length > 1 ? "↑↓ choose · " : ""
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        // Only the keys no button names (2026-11-29, the buttons pass):
        // Back's Esc, Continue's and Try again's Enter, Not now's key and
        // Stop waiting's Esc are on the buttons.
        visible: text !== ""
        text: setup.checking || setup.signing !== "" || setup.binding || setup.step === "writing" || setup.step === "error" ? ""
          : setup.step === "path" ? "Tab completes it"
          : setup.step === "keys" ? choose + "Enter takes it"
          : setup.step === "models" ? (filterField.visible ? choose + "type to narrow · Enter takes it" : setup.ocModels ? "Enter takes it" : "")
          : picked && picked.key === "install" ? choose + "Enter or C copies it · R looks again"
          // No row picked (a first run with nothing signed in): Enter has
          // nothing to take, so it is not named; Not now's S is on its button.
          : !picked ? (setup.options.length > 0 ? "↓ chooses · " : "") + "R looks again"
          : choose + "Enter takes it" + (setup.step === "notes" || setup.step === "agent" ? " · R looks again" : "")
            + (setup.step === "notes" && !setup.later && page.overlayOpen ? " · Esc closes" : "")
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
    }
  }

  // The buttons (2026-11-29, the buttons pass): under the list, out of
  // the Flickable, so a short window or a large zoom scrolls the list and
  // never them ("Not now" was out of reach once, as the list's last row).
  // Their boxes reach as far as the selection bar does, their words in
  // line with the list's (the padding is `inset`). Back (or Stop waiting)
  // on the left; the step's way on (Not now, Continue, Try again) on the
  // right, or under Back when the two do not fit side by side. One of
  // each side at most, placed by bindings, not a Row: a Row lays out on
  // the next frame, and a click just after a step changed found Continue
  // where it was not yet.
  Item {
    id: foot
    readonly property real gap: page.sp(10)
    readonly property real pad: page.sp(8)
    readonly property real tall: backButton.implicitHeight
    readonly property var onLeft: setup.buttons.indexOf("back") >= 0 ? backButton : setup.buttons.indexOf("stop") >= 0 ? stopButton : null
    readonly property var onRight: setup.buttons.indexOf("skip") >= 0 ? skipButton : setup.buttons.indexOf("continue") >= 0 ? continueButton
      : setup.buttons.indexOf("retry") >= 0 ? retryButton : null
    readonly property bool fits: !onLeft || !onRight || onLeft.implicitWidth + onRight.implicitWidth + gap <= width
    // From what the step shows, not the buttons' own `visible`, which is
    // false while this is hidden: it was never shown.
    visible: setup.buttons.length > 0
    anchors.top: flick.bottom
    x: Math.round((setup.width - setup.colWidth) / 2) - setup.inset
    width: setup.colWidth + setup.inset * 2
    height: visible ? pad + (fits ? tall : tall * 2 + gap) + pad : 0
    readonly property real rightX: fits ? width - (onRight ? onRight.implicitWidth : 0) : 0
    readonly property real rightY: pad + (fits ? 0 : tall + gap)

    // A hairline over the buttons while the list runs on under them.
    Rectangle {
      visible: flick.contentHeight > flick.height + 1
      width: parent.width
      height: 1
      color: Util.alpha(page.foreground, 0.09)
    }
    SheetButton {
      id: backButton
      objectName: "back"
      host: setup.page
      visible: foot.onLeft === backButton
      y: foot.pad
      on: !setup.checking && !setup.binding
      label: "Back"
      key: "Esc"
      tip: setup.later && (setup.step === "notes" || setup.step === "agent") ? "Back to Settings" : ""
      onHit: setup.press("back")
    }
    SheetButton {
      id: stopButton
      objectName: "stop"
      host: setup.page
      visible: foot.onLeft === stopButton
      y: foot.pad
      label: "Stop waiting"
      key: "Esc"
      onHit: setup.press("stop")
    }
    SheetButton {
      id: skipButton
      objectName: "skip"
      host: setup.page
      visible: foot.onRight === skipButton
      x: foot.rightX
      y: foot.rightY
      on: !setup.binding
      label: "Not now"
      key: setup.step === "keys" ? "Esc" : "S"
      tip: setup.step === "agent" ? "The page works without it; Settings turns the agent on later" : ""
      onHit: setup.press("skip")
    }
    SheetButton {
      id: continueButton
      objectName: "continue"
      host: setup.page
      visible: foot.onRight === continueButton
      x: foot.rightX
      y: foot.rightY
      primary: true
      on: !setup.checking && pathField.text.trim() !== ""
      label: setup.checking ? "Looking…" : "Continue"
      key: "Enter"
      onHit: setup.press("continue")
    }
    SheetButton {
      id: retryButton
      objectName: "retry"
      host: setup.page
      visible: foot.onRight === retryButton
      x: foot.rightX
      y: foot.rightY
      primary: true
      label: "Try again"
      key: "Enter"
      onHit: setup.press("retry")
    }
  }
  // The button behind a name, for tests/page (`setupButtons`, a click).
  function buttonItem(name) {
    return name === "back" ? backButton : name === "stop" ? stopButton : name === "skip" ? skipButton
      : name === "continue" ? continueButton : name === "retry" ? retryButton : null
  }
  readonly property var buttons: (setup.canBack ? ["back"] : []).concat(setup.signing !== "" ? ["stop"] : [],
    setup.canSkip ? ["skip"] : [], setup.step === "path" ? ["continue"] : [], setup.step === "error" ? ["retry"] : [])

  // One of the sheet's buttons: its words and its key on a cap (KeyCaps,
  // as the margin's and the hints' keys are drawn), quiet as the page is;
  // the primary one (the step's way on, where one is typed) in the
  // accent. The hand's marks only while the hand is on the mouse
  // (`handOn`), as the rows'. It never takes the keys: a click acts and
  // the keys stay where they were (the list, or the path).
  component SheetButton: Rectangle {
    id: btn
    required property Item host
    property string label: ""
    property string key: ""
    property string tip: ""
    property bool primary: false
    property bool on: true
    signal hit()
    readonly property bool hot: on && area.containsMouse && host.handOn
    readonly property color ink: primary ? host.accent : host.foreground
    // The words and the cap by bindings, not a Row, for the same reason
    // as the buttons' own places (foot).
    implicitWidth: host.sp(10) + word.implicitWidth + (key !== "" ? host.sp(8) + caps.implicitWidth : 0) + host.sp(10)
    implicitHeight: Math.max(word.implicitHeight + host.sp(10), host.sp(30))
    width: implicitWidth
    height: implicitHeight
    radius: Style.cornerRadius
    opacity: on ? 1 : 0.5
    color: on && area.pressed ? Util.alpha(ink, primary ? 0.30 : 0.16)
      : hot ? Util.alpha(ink, primary ? 0.22 : 0.08)
      : primary ? Util.alpha(ink, 0.12) : "transparent"
    border.width: 1
    border.color: Util.alpha(ink, primary ? (hot ? 0.7 : 0.45) : (hot ? 0.32 : 0.18))
    Text {
      id: word
      x: btn.host.sp(10)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: btn.label
      color: btn.primary ? btn.host.accent : btn.hot ? btn.host.foreground : btn.host.dim
      font.family: btn.host.fontFamily
      font.styleName: btn.host.fontStyle
      font.pixelSize: btn.host.fs(Style.font.bodySmall)
    }
    KeyCaps {
      id: caps
      visible: btn.key !== ""
      x: word.x + word.implicitWidth + btn.host.sp(8)
      anchors.verticalCenter: parent.verticalCenter
      page: btn.host
      key: btn.key
      size: btn.host.fs(Style.font.caption)
    }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: btn.on ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: if (btn.on) btn.hit()
    }
    Tip { host: btn.host; shown: area.containsMouse && btn.tip !== ""; text: btn.tip }
  }
}
